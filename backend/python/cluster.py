import argparse
import json
import math
from collections import defaultdict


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


def cluster_stops(input_data):
    stops = input_data.get("stops", [])
    eps_km = float(input_data.get("params", {}).get("eps_km", 3.0))
    min_samples = int(input_data.get("params", {}).get("min_samples", 2))

    if not stops:
        return {"clusters": [], "noise": []}

    labels = {}
    cluster_id = 0

    for stop in stops:
        if stop["id"] in labels:
            continue

        neighbors = [
            candidate
            for candidate in stops
            if haversine_km(
                stop["latitude"],
                stop["longitude"],
                candidate["latitude"],
                candidate["longitude"],
            )
            <= eps_km
        ]

        if len(neighbors) < min_samples:
            labels[stop["id"]] = -1
            continue

        stack = [neighbor["id"] for neighbor in neighbors]
        labels[stop["id"]] = cluster_id

        while stack:
            current_id = stack.pop()
            if labels.get(current_id) == -1:
                labels[current_id] = cluster_id
            if current_id in labels:
                continue

            labels[current_id] = cluster_id
            current_stop = next(item for item in stops if item["id"] == current_id)
            current_neighbors = [
                candidate
                for candidate in stops
                if haversine_km(
                    current_stop["latitude"],
                    current_stop["longitude"],
                    candidate["latitude"],
                    candidate["longitude"],
                )
                <= eps_km
            ]
            if len(current_neighbors) >= min_samples:
                stack.extend(
                    neighbor["id"]
                    for neighbor in current_neighbors
                    if neighbor["id"] not in labels
                )

        cluster_id += 1

    grouped = defaultdict(list)
    noise = []
    for stop in stops:
        label = labels.get(stop["id"], -1)
        if label == -1:
            noise.append(stop["id"])
        else:
            grouped[label].append(stop["id"])

    return {
        "clusters": [
            {"cluster_id": int(cluster), "stop_ids": stop_ids}
            for cluster, stop_ids in grouped.items()
        ],
        "noise": noise,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    args = parser.parse_args()
    with open(args.input, "r", encoding="utf-8") as handle:
      payload = json.load(handle)
    print(json.dumps(cluster_stops(payload)))
