import argparse
import json
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from ortools.constraint_solver import routing_enums_pb2, pywrapcp
from utils.distance import build_distance_matrix, haversine_km


AVERAGE_SPEED_KMH = 30

TIME_WINDOW_RANK = {"morning": 0, "afternoon": 1, "evening": 2}


def solve_vrp(payload):
    hub = payload["hub"]
    stops = payload["stops"]
    precedence_pairs = payload.get("precedence_pairs", [])
    time_limit_seconds = int(payload.get("time_limit_seconds", 15))

    if not stops:
        return {"ordered_stop_ids": [], "total_distance_km": 0, "estimated_duration_hours": 0}

    stop_id_to_node = {}
    for i, s in enumerate(stops):
        stop_id_to_node[s["id"]] = i + 1

    node_time_rank = {0: 0}
    for i, s in enumerate(stops):
        tw = s.get("time_window")
        node_time_rank[i + 1] = TIME_WINDOW_RANK.get(tw, 1) if tw else 1

    points = [{"lat": hub["lat"], "lng": hub["lng"]}]
    for s in stops:
        points.append({"lat": s["lat"], "lng": s["lng"]})

    if "distance_matrix" in payload and payload["distance_matrix"]:
        raw = payload["distance_matrix"]
        n = len(raw)
        distance_matrix = [
            [int(round(float(raw[i][j]) * 1000)) for j in range(n)]
            for i in range(n)
        ]
    else:
        distance_matrix = build_distance_matrix(points).tolist()

    manager = pywrapcp.RoutingIndexManager(len(distance_matrix), 1, 0)
    routing = pywrapcp.RoutingModel(manager)

    # Penalty per time-window rank demotion, in meters.
    # Calibrated to ~average inter-stop distance so violations are discouraged
    # but the solver still has freedom to find efficient routes.
    time_penalty_weight = int(payload.get("time_penalty_weight", 800))

    def cost_callback(from_index, to_index):
        from_node = manager.IndexToNode(from_index)
        to_node = manager.IndexToNode(to_index)
        base = distance_matrix[from_node][to_node]
        from_rank = node_time_rank.get(from_node, 1)
        to_rank = node_time_rank.get(to_node, 1)
        if to_rank < from_rank:
            base += time_penalty_weight * (from_rank - to_rank)
        return base

    transit_callback_index = routing.RegisterTransitCallback(cost_callback)
    routing.SetArcCostEvaluatorOfAllVehicles(transit_callback_index)

    routing.AddDimension(
        transit_callback_index,
        0,
        999999999,
        True,
        "Distance",
    )
    distance_dimension = routing.GetDimensionOrDie("Distance")

    for pair in precedence_pairs:
        pickup_id = pair.get("pickupStopId")
        delivery_id = pair.get("deliveryStopId")
        if pickup_id not in stop_id_to_node or delivery_id not in stop_id_to_node:
            continue
        pickup_node = stop_id_to_node[pickup_id]
        delivery_node = stop_id_to_node[delivery_id]
        pickup_index = manager.NodeToIndex(pickup_node)
        delivery_index = manager.NodeToIndex(delivery_node)
        routing.AddPickupAndDelivery(pickup_index, delivery_index)
        routing.solver().Add(
            distance_dimension.CumulVar(pickup_index)
            <= distance_dimension.CumulVar(delivery_index)
        )

    search_parameters = pywrapcp.DefaultRoutingSearchParameters()
    search_parameters.first_solution_strategy = (
        routing_enums_pb2.FirstSolutionStrategy.PATH_CHEAPEST_ARC
    )
    search_parameters.local_search_metaheuristic = (
        routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH
    )
    search_parameters.time_limit.FromSeconds(time_limit_seconds)

    solution = routing.SolveWithParameters(search_parameters)

    if not solution:
        ordered_ids = [s["id"] for s in stops]
        total_km = sum(
            haversine_km(
                points[i]["lat"], points[i]["lng"],
                points[i + 1]["lat"], points[i + 1]["lng"],
            )
            for i in range(len(points) - 1)
        )
        return {
            "ordered_stop_ids": ordered_ids,
            "total_distance_km": round(total_km, 2),
            "estimated_duration_hours": round(total_km / AVERAGE_SPEED_KMH, 2),
        }

    ordered_stop_ids = []
    index = routing.Start(0)
    while not routing.IsEnd(index):
        index = solution.Value(routing.NextVar(index))
        node = manager.IndexToNode(index)
        if node > 0 and not routing.IsEnd(index):
            ordered_stop_ids.append(stops[node - 1]["id"])

    last_node = manager.IndexToNode(index)
    if last_node > 0:
        ordered_stop_ids.append(stops[last_node - 1]["id"])

    # Compute actual physical distance from the ordered stops (not penalised cost).
    # The cost callback inflates arc costs with time-window penalties, so
    # GetArcCostForVehicle does not give true kilometres.
    route_points = [{"lat": hub["lat"], "lng": hub["lng"]}] + [
        next(s for s in stops if s["id"] == sid) for sid in ordered_stop_ids
    ]
    total_km = sum(
        haversine_km(
            route_points[i]["lat"], route_points[i]["lng"],
            route_points[i + 1]["lat"], route_points[i + 1]["lng"],
        )
        for i in range(len(route_points) - 1)
    )

    return {
        "ordered_stop_ids": ordered_stop_ids,
        "total_distance_km": round(total_km, 2),
        "estimated_duration_hours": round(total_km / AVERAGE_SPEED_KMH, 2),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    args = parser.parse_args()

    with open(args.input, "r", encoding="utf-8-sig") as handle:
        payload = json.load(handle)

    result = solve_vrp(payload)
    print(json.dumps(result))
