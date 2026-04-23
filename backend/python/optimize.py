import argparse
import json


def nearest_neighbor(distance_matrix):
    remaining = set(range(1, len(distance_matrix)))
    route = []
    current = 0

    while remaining:
        next_index = min(remaining, key=lambda idx: distance_matrix[current][idx])
        route.append(next_index)
        remaining.remove(next_index)
        current = next_index

    return route


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    args = parser.parse_args()

    with open(args.input, "r", encoding="utf-8") as handle:
        payload = json.load(handle)

    route_indexes = nearest_neighbor(payload["distance_matrix"])
    ordered_stop_ids = [payload["stops"][index - 1]["id"] for index in route_indexes]
    print(json.dumps({"ordered_stop_ids": ordered_stop_ids}))
