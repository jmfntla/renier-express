import argparse
import json
import math

import numpy as np
from sklearn.cluster import DBSCAN


def haversine_km(lat1, lon1, lat2, lon2):
    radius_km = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(dlon / 2) ** 2
    )
    return radius_km * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def build_distance_matrix(stops):
    n = len(stops)
    matrix = np.zeros((n, n))
    for i in range(n):
        for j in range(i + 1, n):
            d = haversine_km(
                stops[i]["latitude"],
                stops[i]["longitude"],
                stops[j]["latitude"],
                stops[j]["longitude"],
            )
            matrix[i][j] = d
            matrix[j][i] = d
    return matrix


def _normalized_stop(stop):
    lat = stop.get("lat", stop.get("latitude"))
    lng = stop.get("lng", stop.get("longitude"))
    if lat is None or lng is None:
        raise ValueError(f"Stop {stop.get('id', '<unknown>')} is missing lat/lng")
    return {**stop, "latitude": float(lat), "longitude": float(lng)}


def _compute_centroids(clusters_by_idx, stops):
    """Return (lat, lng) centroid for each cluster."""
    centroids = []
    for cluster in clusters_by_idx:
        lats = [stops[i]["latitude"] for i in cluster]
        lngs = [stops[i]["longitude"] for i in cluster]
        centroids.append((sum(lats) / len(lats), sum(lngs) / len(lngs)))
    return centroids


def _merge_to_target(clusters_by_idx, stops, target_count):
    """
    Repeatedly merge the smallest cluster into its geographically nearest
    neighbour until len(clusters) == target_count.
    """
    clusters = [list(c) for c in clusters_by_idx]  # deep copy

    while len(clusters) > target_count and len(clusters) > 1:
        centroids = _compute_centroids(clusters, stops)

        # Find the smallest cluster (by stop count)
        smallest_idx = min(range(len(clusters)), key=lambda i: len(clusters[i]))

        # Find its nearest centroid neighbour
        s_lat, s_lng = centroids[smallest_idx]
        nearest_idx = min(
            (j for j in range(len(clusters)) if j != smallest_idx),
            key=lambda j: haversine_km(s_lat, s_lng, centroids[j][0], centroids[j][1]),
        )

        clusters[nearest_idx].extend(clusters[smallest_idx])
        clusters.pop(smallest_idx)

    return clusters


def _split_cluster(cluster_idxs, stops):
    """
    Split one cluster into two by finding the pair of stops with the greatest
    distance and using each as a seed, then assigning every stop to the
    nearest seed.  Returns a list of one or two sub-clusters.
    """
    if len(cluster_idxs) < 2:
        return [cluster_idxs]

    max_dist = -1.0
    seed_a, seed_b = cluster_idxs[0], cluster_idxs[1]
    for i in range(len(cluster_idxs)):
        for j in range(i + 1, len(cluster_idxs)):
            d = haversine_km(
                stops[cluster_idxs[i]]["latitude"], stops[cluster_idxs[i]]["longitude"],
                stops[cluster_idxs[j]]["latitude"], stops[cluster_idxs[j]]["longitude"],
            )
            if d > max_dist:
                max_dist = d
                seed_a, seed_b = cluster_idxs[i], cluster_idxs[j]

    grp_a, grp_b = [], []
    for idx in cluster_idxs:
        da = haversine_km(
            stops[idx]["latitude"], stops[idx]["longitude"],
            stops[seed_a]["latitude"], stops[seed_a]["longitude"],
        )
        db = haversine_km(
            stops[idx]["latitude"], stops[idx]["longitude"],
            stops[seed_b]["latitude"], stops[seed_b]["longitude"],
        )
        (grp_a if da <= db else grp_b).append(idx)

    return [grp_a, grp_b] if grp_a and grp_b else [cluster_idxs]


def _split_to_target(clusters_by_idx, stops, target_count):
    """
    Repeatedly split the largest cluster in two until len(clusters) == target_count
    or no cluster can be split further.
    """
    clusters = [list(c) for c in clusters_by_idx]

    while len(clusters) < target_count:
        largest_idx = max(range(len(clusters)), key=lambda i: len(clusters[i]))
        if len(clusters[largest_idx]) < 2:
            break
        parts = _split_cluster(clusters[largest_idx], stops)
        if len(parts) == 1:
            break
        clusters[largest_idx] = parts[0]
        clusters.extend(parts[1:])

    return clusters


def _assign_to_nearest_centroid(idxs, clusters_by_idx, stops, excluded_centroids=None):
    """
    Assign each index in *idxs* to the cluster whose centroid is closest.
    excluded_centroids: dict mapping stop_id -> (lat, lng) centroid to heavily
    penalise — stops that were manually removed from a batch will avoid re-joining
    a geographically identical cluster.
    Mutates clusters_by_idx in place.
    """
    if not clusters_by_idx or not idxs:
        return
    centroids = _compute_centroids(clusters_by_idx, stops)
    for idx in idxs:
        s = stops[idx]
        exc = (excluded_centroids or {}).get(s.get("id", ""))

        def _key(i, _s=s, _exc=exc):
            dist = haversine_km(
                _s["latitude"], _s["longitude"], centroids[i][0], centroids[i][1]
            )
            if _exc and haversine_km(centroids[i][0], centroids[i][1], _exc[0], _exc[1]) < 1.5:
                dist += 500.0  # large penalty — only falls back here if no alternative
            return dist

        nearest = min(range(len(centroids)), key=_key)
        clusters_by_idx[nearest].append(idx)


def _adaptive_epsilon(stops, config_eps_km):
    """
    Scale epsilon based on geographic spread and stop density so the algorithm
    produces meaningful clusters regardless of whether stops are tightly packed
    in a single barangay or spread across the whole metro.

    Formula: eps = clamp(spread_km / sqrt(n) * 1.5, 1.2, config_eps)
    """
    n = len(stops)
    if n < 4:
        return config_eps_km

    spread_km = haversine_km(
        min(s["latitude"] for s in stops),
        min(s["longitude"] for s in stops),
        max(s["latitude"] for s in stops),
        max(s["longitude"] for s in stops),
    )
    adaptive = spread_km / math.sqrt(n) * 1.5
    return max(1.2, min(config_eps_km, adaptive))


def cluster_stops(input_data):
    stops = [_normalized_stop(s) for s in input_data.get("stops", [])]
    params = input_data.get("params") or input_data

    config_eps_km = float(params.get("eps_km", 3.0))
    min_samples = int(params.get("min_samples", 2))
    min_stops = int(params.get("min_stops_per_batch", 2))
    max_stops = int(params.get("max_stops_per_batch", 25))
    # target_batches == 0 means "no target" (let DBSCAN decide freely)
    target_batches = int(params.get("target_batches", 0))
    # excluded_centroids: per-stop centroid positions to avoid — set when the admin
    # manually removed a stop from a batch so it does not rejoin the same cluster
    excluded_centroids = {
        e["stop_id"]: (float(e["lat"]), float(e["lng"]))
        for e in params.get("excluded_centroids", [])
        if "stop_id" in e and "lat" in e and "lng" in e
    }

    if not stops:
        return {"clusters": [], "noise": []}

    # ------------------------------------------------------------------ #
    # Step 1: Adaptive epsilon — tighter for dense data, wider for sparse #
    # ------------------------------------------------------------------ #
    eps_km = _adaptive_epsilon(stops, config_eps_km)

    distance_matrix = build_distance_matrix(stops)

    db = DBSCAN(eps=eps_km, min_samples=min_samples, metric="precomputed")
    labels = db.fit_predict(distance_matrix)

    # ------------------------------------------------------------------ #
    # Step 2: Separate DBSCAN output into clusters and noise              #
    # ------------------------------------------------------------------ #
    grouped = {}
    noise_idxs = []
    for idx, label in enumerate(labels):
        if label == -1:
            noise_idxs.append(idx)
        else:
            grouped.setdefault(int(label), []).append(idx)

    clusters_by_idx = list(grouped.values())

    # ------------------------------------------------------------------ #
    # Step 3: Assign noise to nearest cluster centroid                   #
    # Noise stops are geographic outliers that DBSCAN could not attach    #
    # to any cluster.  Lumping them into a single separate batch creates  #
    # an incoherent route.  Assigning each to its nearest cluster is      #
    # far more economical.                                                 #
    # ------------------------------------------------------------------ #
    if noise_idxs:
        if clusters_by_idx:
            _assign_to_nearest_centroid(noise_idxs, clusters_by_idx, stops, excluded_centroids)
        else:
            # No clusters at all — treat everything as one batch
            clusters_by_idx = [noise_idxs]
        noise_idxs = []

    # ------------------------------------------------------------------ #
    # Step 4: Split oversized clusters; re-absorb any sub-minimum chunks  #
    # ------------------------------------------------------------------ #
    sized_clusters = []
    overflow_idxs = []
    for cluster in clusters_by_idx:
        if len(cluster) > max_stops:
            for start in range(0, len(cluster), max_stops):
                chunk = cluster[start : start + max_stops]
                if len(chunk) >= min_stops:
                    sized_clusters.append(chunk)
                else:
                    overflow_idxs.extend(chunk)
        elif len(cluster) < min_stops:
            overflow_idxs.extend(cluster)
        else:
            sized_clusters.append(cluster)

    # Re-absorb any remnant stops from splitting / min_stops filtering
    if overflow_idxs:
        if sized_clusters:
            _assign_to_nearest_centroid(overflow_idxs, sized_clusters, stops, excluded_centroids)
        else:
            sized_clusters = [overflow_idxs]

    # ------------------------------------------------------------------ #
    # Step 5: Converge toward target_batches in both directions.          #
    # Merge down when there are too many clusters; split up when there    #
    # are too few (the common case when stops are spread across the full  #
    # coverage area and DBSCAN collapses everything into one blob).       #
    # ------------------------------------------------------------------ #
    if target_batches > 0:
        if len(sized_clusters) > target_batches:
            sized_clusters = _merge_to_target(sized_clusters, stops, target_batches)
        elif len(sized_clusters) < target_batches:
            sized_clusters = _split_to_target(sized_clusters, stops, target_batches)

    # ------------------------------------------------------------------ #
    # Step 6: Build output                                                #
    # ------------------------------------------------------------------ #
    result_clusters = [
        {"label": i, "cluster_id": i, "stop_ids": [stops[idx]["id"] for idx in cluster]}
        for i, cluster in enumerate(sized_clusters)
    ]

    return {"clusters": result_clusters, "noise": []}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    args = parser.parse_args()
    with open(args.input, "r", encoding="utf-8-sig") as handle:
        payload = json.load(handle)
    print(json.dumps(cluster_stops(payload)))
