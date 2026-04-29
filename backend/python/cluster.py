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

    return {
        **stop,
        "latitude": float(lat),
        "longitude": float(lng),
    }


def cluster_stops(input_data):
    stops = [_normalized_stop(stop) for stop in input_data.get("stops", [])]
    params = input_data.get("params") or input_data
    eps_km = float(params.get("eps_km", 3.0))
    min_samples = int(params.get("min_samples", 2))
    min_stops = int(params.get("min_stops_per_batch", 2))
    max_stops = int(params.get("max_stops_per_batch", 25))

    if not stops:
        return {"clusters": [], "noise": []}

    distance_matrix = build_distance_matrix(stops)

    db = DBSCAN(eps=eps_km, min_samples=min_samples, metric="precomputed")
    labels = db.fit_predict(distance_matrix)

    grouped = {}
    noise = []
    for idx, label in enumerate(labels):
        stop_id = stops[idx]["id"]
        if label == -1:
            noise.append(stop_id)
        else:
            label_int = int(label)
            if label_int not in grouped:
                grouped[label_int] = []
            grouped[label_int].append(stop_id)

    final_clusters = []
    for label_int, stop_ids in grouped.items():
        if len(stop_ids) > max_stops:
            for chunk_start in range(0, len(stop_ids), max_stops):
                chunk = stop_ids[chunk_start : chunk_start + max_stops]
                if len(chunk) >= min_stops:
                    final_clusters.append(chunk)
                else:
                    noise.extend(chunk)
        elif len(stop_ids) < min_stops:
            noise.extend(stop_ids)
        else:
            final_clusters.append(stop_ids)

    result_clusters = []
    for i, stop_ids in enumerate(final_clusters):
        result_clusters.append({"label": i, "cluster_id": i, "stop_ids": stop_ids})

    if noise:
        result_clusters.append({"label": -1, "cluster_id": -1, "stop_ids": noise})

    return {"clusters": result_clusters, "noise": noise}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    args = parser.parse_args()
    with open(args.input, "r", encoding="utf-8-sig") as handle:
        payload = json.load(handle)
    print(json.dumps(cluster_stops(payload)))
