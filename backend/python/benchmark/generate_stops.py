"""
Synthetic stop generator for benchmarking.

Produces realistic delivery stops clustered around known barangay/district
centers for the two hubs (Bulacan, Makati). ~8% of stops are injected as
geographic outliers to stress-test noise handling.
"""

import math
import random
from typing import Dict, List, Tuple

HUBS: Dict[str, Dict] = {
    "bulacan": {"lat": 14.7946, "lng": 120.8799, "name": "Bulacan Hub"},
    "makati":  {"lat": 14.5547, "lng": 121.0244, "name": "Makati Hub"},
}

# (name, center_lat, center_lng, (min_stops, max_stops))
_BULACAN_NEIGHBORHOODS = [
    ("Meycauayan",   14.7341, 120.9571, (5,  9)),
    ("Marilao",      14.7592, 120.9489, (4,  8)),
    ("Bocaue",       14.7970, 120.9300, (4,  8)),
    ("Balagtas",     14.8165, 120.9073, (3,  6)),
    ("Malolos",      14.8527, 120.8116, (5,  9)),
    ("Guiguinto",    14.8343, 120.8958, (3,  6)),
    ("Sta_Maria",    14.8196, 121.0000, (3,  7)),
    ("San_Jose_DM",  14.8140, 121.0469, (4,  8)),
]

_MAKATI_NEIGHBORHOODS = [
    ("Makati_CBD",   14.5547, 121.0244, (6, 11)),
    ("BGC_Taguig",   14.5475, 121.0522, (5,  9)),
    ("Pasay",        14.5378, 120.9971, (4,  8)),
    ("Paranaque",    14.4793, 121.0197, (4,  8)),
    ("Muntinlupa",   14.4080, 121.0422, (3,  6)),
    ("Las_Pinas",    14.4494, 120.9822, (3,  6)),
    ("Mandaluyong",  14.5794, 121.0359, (4,  8)),
    ("Pasig",        14.5764, 121.0851, (3,  7)),
]

_TIME_WINDOWS   = ["morning", "afternoon", "evening"]
_TW_WEIGHTS     = [0.35, 0.40, 0.25]

# At ~14.5° latitude: 1° lat ≈ 111 km, 1° lng ≈ 107.8 km
_KM_PER_DEG_LAT = 111.0
_KM_PER_DEG_LNG = 107.8


def _point_in_circle(
    center_lat: float,
    center_lng: float,
    radius_km: float,
    rng: random.Random,
) -> Tuple[float, float]:
    angle = rng.uniform(0, 2 * math.pi)
    r = radius_km * math.sqrt(rng.uniform(0, 1))
    return (
        center_lat + r * math.cos(angle) / _KM_PER_DEG_LAT,
        center_lng + r * math.sin(angle) / _KM_PER_DEG_LNG,
    )


def generate_stops(
    hub: str,
    seed: int = 42,
    scatter_radius_km: float = 0.8,
) -> List[Dict]:
    """
    Generate synthetic delivery stops for a hub.

    Stops cluster around neighborhood centers (scatter_radius_km radius).
    ~8% are outliers spread across the full bounding box to mimic real noise.
    """
    rng = random.Random(seed)
    hoods = _BULACAN_NEIGHBORHOODS if hub == "bulacan" else _MAKATI_NEIGHBORHOODS
    stops: List[Dict] = []
    n = 1

    for name, clat, clng, (lo, hi) in hoods:
        for _ in range(rng.randint(lo, hi)):
            lat, lng = _point_in_circle(clat, clng, scatter_radius_km, rng)
            tw = rng.choices(_TIME_WINDOWS, weights=_TW_WEIGHTS, k=1)[0]
            stops.append({
                "id":           f"{hub}-s{n:03d}",
                "lat":          lat,
                "lng":          lng,
                "latitude":     lat,   # cluster.py accepts both keys
                "longitude":    lng,
                "time_window":  tw,
                "_neighborhood": name,
            })
            n += 1

    # Outliers
    lats = [s["lat"] for s in stops]
    lngs = [s["lng"] for s in stops]
    for _ in range(max(2, int(len(stops) * 0.08))):
        lat = rng.uniform(min(lats), max(lats))
        lng = rng.uniform(min(lngs), max(lngs))
        tw  = rng.choices(_TIME_WINDOWS, weights=_TW_WEIGHTS, k=1)[0]
        stops.append({
            "id":           f"{hub}-s{n:03d}",
            "lat":          lat,
            "lng":          lng,
            "latitude":     lat,
            "longitude":    lng,
            "time_window":  tw,
            "_neighborhood": "OUTLIER",
        })
        n += 1

    return stops
