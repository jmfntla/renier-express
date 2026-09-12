import argparse
import json
import math
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from ortools.constraint_solver import routing_enums_pb2, pywrapcp
from utils.distance import build_distance_matrix, haversine_km


AVERAGE_SPEED_KMH = 30

# Solve-time budget.
#
# GUIDED_LOCAL_SEARCH has no termination criterion of its own: it keeps
# perturbing the incumbent until something outside it says stop. With only a
# time limit set, every solve costs its whole budget, so a 2-stop route burned
# the same wall clock as a 25-stop one and an admin optimizing ten batches
# waited two and a half minutes on routes that were solved in the first second.
#
# Two things end the search now. The solution limit below is the real exit and
# fires well before the clock. The time limit is only a backstop, and it scales
# with the instance instead of sitting at a flat 15s.
MIN_TIME_LIMIT_SECONDS = 1
MAX_TIME_LIMIT_SECONDS = 15
TIME_LIMIT_SECONDS_PER_STOP = 0.5

# Solution-count stopping: the search ends after this many solutions have been
# accepted, which on these instances is long after the best tour is found.
#
# `improvement_limit_parameters` is the option that reads like the right one -
# stop when the objective stops improving - and it does nothing here. Measured
# on ortools 9.15.6755 at coefficients from 0.001 to 100 and windows of 3, 5,
# 10 and 20: every combination still ran the full time limit and returned the
# identical objective. It is not wired into this solve path, so the working
# exit is the solution count.
#
# The count has to scale, because bigger instances need more accepted solutions
# to reach the same tour. Measured against the full-15s answer over 8 seeded
# instances per size: 20 per stop left one seed in eight 1.1% short at both 25
# and 40 stops, and 40 per stop fixed 25 but not 40. 60 per stop matched the
# full-budget objective exactly at 20, 25 and 40 stops, for 0.8s, 1.6s and 5.9s
# respectively. max_stops_per_batch defaults to 25, so 1.6s is the realistic
# worst case.
MIN_SOLUTION_LIMIT = 200
SOLUTION_LIMIT_PER_STOP = 60


def solution_limit_for_stops(stop_count):
    return max(MIN_SOLUTION_LIMIT, SOLUTION_LIMIT_PER_STOP * stop_count)


def time_limit_for_stops(stop_count):
    """Wall-clock ceiling for an instance of this size.

    A floor so tiny instances still get a moment of local search, and the old
    flat default as the ceiling so nothing gets slower than it was.
    """
    scaled = math.ceil(stop_count * TIME_LIMIT_SECONDS_PER_STOP)
    return int(max(MIN_TIME_LIMIT_SECONDS, min(MAX_TIME_LIMIT_SECONDS, scaled)))


def solve_vrp(payload):
    hub = payload["hub"]
    stops = payload["stops"]
    precedence_pairs = payload.get("precedence_pairs", [])
    # An explicit payload value pins the budget; otherwise it is derived from
    # the instance. The NestJS caller passes one so the number is visible where
    # the request budget is understood.
    override = payload.get("time_limit_seconds")
    time_limit_seconds = (
        int(override) if override is not None else time_limit_for_stops(len(stops))
    )

    if not stops:
        return {"ordered_stop_ids": [], "total_distance_km": 0, "estimated_duration_hours": 0}

    stop_id_to_node = {}
    for i, s in enumerate(stops):
        stop_id_to_node[s["id"]] = i + 1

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

    def cost_callback(from_index, to_index):
        return distance_matrix[manager.IndexToNode(from_index)][manager.IndexToNode(to_index)]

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
    search_parameters.solution_limit = solution_limit_for_stops(len(stops))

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

    # Physical distance along the ordered stops, recomputed rather than read
    # back from GetArcCostForVehicle: the cost matrix is integer metres, and a
    # caller may supply its own distance_matrix that is not haversine at all.
    #
    # This is the OPEN path — hub -> stops, stopping at the last one — while
    # the RoutingModel has a single vehicle at depot 0 and therefore optimises
    # a CLOSED tour. The figure is real kilometres, but it understates the
    # day's travel by the leg home, so do not compare it against a closed-tour
    # baseline. qa/python/test_o4_routing.py pins the relationship.
    #
    # Until 2026-05-10 this comment read that the callback inflated arc costs
    # with time-window penalties. It did, and this recomputation existed to
    # undo them; the penalty was removed and the comment was not.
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
