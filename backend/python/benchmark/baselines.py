"""
Routing baselines for benchmarking OR-Tools output.

  nearest_neighbor  — greedy O(n²) open-path TSP
  two_opt           — 2-opt local search improvement on top of NN
  brute_force_tsp   — exact optimal via full permutation (≤10 stops only)

All functions accept/return the same (ordered_ids, total_km) shape so they
can be swapped in/out of the benchmark loop.
"""

import sys
import os
from itertools import permutations
from typing import Dict, List, Tuple

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from cluster import haversine_km


def _dist(a: Dict, b: Dict) -> float:
    return haversine_km(a["lat"], a["lng"], b["lat"], b["lng"])


def _path_km(route: List[Dict]) -> float:
    return sum(_dist(route[i], route[i + 1]) for i in range(len(route) - 1))


def nearest_neighbor(depot: Dict, stops: List[Dict]) -> Tuple[List[str], float]:
    """Greedy nearest-neighbor open-path TSP starting from depot."""
    if not stops:
        return [], 0.0
    route = [depot] + [dict(s) for s in stops]
    n = len(route)
    visited = [False] * n
    visited[0] = True
    ordered = [0]

    for _ in range(n - 1):
        cur = ordered[-1]
        nxt = min(
            (j for j in range(1, n) if not visited[j]),
            key=lambda j: _dist(route[cur], route[j]),
        )
        ordered.append(nxt)
        visited[nxt] = True

    path = [route[i] for i in ordered]
    ids  = [stops[i - 1]["id"] for i in ordered[1:]]
    return ids, _path_km(path)


def two_opt(
    depot: Dict,
    stops: List[Dict],
    initial_ids: List[str] = None,
) -> Tuple[List[str], float]:
    """2-opt local search improvement for open-path TSP."""
    if not stops:
        return [], 0.0
    if initial_ids is None:
        initial_ids, _ = nearest_neighbor(depot, stops)

    stop_map = {s["id"]: s for s in stops}
    route = [depot] + [stop_map[sid] for sid in initial_ids]
    n = len(route)

    improved = True
    while improved:
        improved = False
        best = _path_km(route)
        for i in range(0, n - 2):
            for j in range(i + 2, n):
                candidate = route[: i + 1] + route[i + 1 : j + 1][::-1] + route[j + 1 :]
                d = _path_km(candidate)
                if d < best - 1e-9:
                    route = candidate
                    best = d
                    improved = True
                    break
            if improved:
                break

    ids = [p["id"] for p in route[1:]]
    return ids, _path_km(route)


def brute_force_tsp(depot: Dict, stops: List[Dict]) -> Tuple[List[str], float]:
    """Exact optimal open-path TSP via brute-force permutation. Only for ≤10 stops."""
    if len(stops) > 10:
        raise ValueError("brute_force_tsp is only safe for ≤10 stops")
    if not stops:
        return [], 0.0

    best_km   = float("inf")
    best_perm = None

    for perm in permutations(range(len(stops))):
        route = [depot] + [stops[i] for i in perm]
        km = _path_km(route)
        if km < best_km:
            best_km   = km
            best_perm = perm

    ids = [stops[i]["id"] for i in best_perm]
    return ids, best_km
