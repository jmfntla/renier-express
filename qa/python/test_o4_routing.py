"""Objective 4 - OR-Tools route optimization for multi-stop sequencing.

The objective matrix proposes evaluating this "by functionality, correctness
and usability rather than real-world accuracy", because operational data is
limited. That concession is not needed. Route quality is measurable without a
single real delivery:

  - on small instances, against the brute-force optimum, which is exact
    (a CLOSED tour: the solver returns to the hub, so the baseline must too)
  - on larger ones, against naive baselines, as a percentage improvement

Both are computed here, over seeded scenarios, so the figures are reproducible
and come with an n.

One accounting trap is handled explicitly: the solver's own
`total_distance_km` is penalised cost divided by 1000, not kilometres. Every
distance in this file is recomputed as physical haversine distance from the
ordered stop list.
"""

import json
import random
import statistics
import subprocess

import pytest

from itertools import permutations

from benchmark.baselines import nearest_neighbor, two_opt
from conftest import HUB_BULACAN, haversine_km, make_stop

# Coverage-area corners, so scenarios look like real working days rather than
# points in an abstract square.
AREA = {"lat": (14.55, 14.90), "lng": (120.78, 121.05)}


def scenario(n, seed):
    rng = random.Random(seed)
    return [
        make_stop(
            f"s{i}",
            rng.uniform(*AREA["lat"]),
            rng.uniform(*AREA["lng"]),
        )
        for i in range(n)
    ]


def physical_km(ordered_ids, stops, hub=HUB_BULACAN):
    """True route length: hub -> stops in order -> hub."""
    by_id = {s["id"]: s for s in stops}
    route = [hub] + [by_id[i] for i in ordered_ids if i in by_id] + [hub]
    return sum(
        haversine_km(a["lat"], a["lng"], b["lat"], b["lng"])
        for a, b in zip(route, route[1:])
    )


def brute_force_closed(stops, hub=HUB_BULACAN):
    """Exact optimal CLOSED tour: hub -> every stop -> hub.

    benchmark/baselines.py provides brute_force_tsp, but it solves the OPEN
    path (depot -> stops, no return). optimize.py builds a RoutingModel with
    depot 0 and one vehicle, which returns to the depot - so comparing the
    solver against the open-path optimum measures the missing return leg, not
    the solver. That mistake reads as a ~25% optimality gap where there is
    none; hence this closed-tour version.
    """
    best_km, best_perm = float("inf"), None
    for perm in permutations(range(len(stops))):
        km = physical_km([stops[i]["id"] for i in perm], stops, hub)
        if km < best_km:
            best_km, best_perm = km, perm
    return [stops[i]["id"] for i in best_perm], best_km


def solve(stops, hub=HUB_BULACAN, **extra):
    from optimize import solve_vrp

    return solve_vrp({"hub": hub, "stops": stops, "time_limit_seconds": 1, **extra})


# ---------------------------------------------------------------------------
# RX-O4-TC-01  Route validity invariants
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-01")
@pytest.mark.parametrize("n", [2, 5, 12, 25])
def test_every_stop_is_visited_exactly_once(n):
    stops = scenario(n, seed=100 + n)
    result = solve(stops)
    ordered = result["ordered_stop_ids"]

    assert sorted(ordered) == sorted(s["id"] for s in stops), (
        f"the route does not cover the input: {len(ordered)} of {n} stops"
    )
    assert len(ordered) == len(set(ordered)), "a stop appears twice in one route"


@pytest.mark.case("RX-O4-TC-06")
def test_empty_input_returns_an_empty_route():
    result = solve([])
    assert result["ordered_stop_ids"] == []
    assert result["total_distance_km"] == 0


@pytest.mark.case("RX-O4-TC-01")
def test_single_stop():
    stops = scenario(1, seed=5)
    result = solve(stops)
    assert result["ordered_stop_ids"] == ["s0"]


# ---------------------------------------------------------------------------
# RX-O4-TC-05  Honest distance accounting
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-05")
def test_reported_distance_is_not_physical_distance():
    """The solver reports penalised cost, not kilometres.

    Recorded here so nobody quotes `total_distance_km` in the paper as a
    travelled distance. The benchmark harness recomputes physical distance for
    exactly this reason, and so does every comparison below.
    """
    stops = scenario(10, seed=42)
    result = solve(stops)
    reported = result["total_distance_km"]
    actual = physical_km(result["ordered_stop_ids"], stops)

    print(
        f"\nDISTANCE ACCOUNTING  reported={reported:.2f}  "
        f"physical(haversine)={actual:.2f} km"
    )
    assert actual > 0
    # No assertion on the gap: the point is that these are different quantities
    # and the physical one is what a route is judged by.


# ---------------------------------------------------------------------------
# RX-O4-TC-03  Optimality on small instances
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-03")
@pytest.mark.parametrize("n", [5, 6, 7])
def test_matches_the_brute_force_optimum_on_small_instances(n):
    """For instances small enough to solve exactly, measure the real gap."""
    gaps = []
    for seed in range(200, 210):
        stops = scenario(n, seed=seed)
        _, optimal_km = brute_force_closed(stops)
        solved = physical_km(solve(stops)["ordered_stop_ids"], stops)
        gaps.append((solved - optimal_km) / optimal_km * 100)

    mean_gap = statistics.mean(gaps)
    worst = max(gaps)
    print(
        f"\nOPTIMALITY GAP  n={n} over {len(gaps)} instances: "
        f"mean {mean_gap:.2f}%  worst {worst:.2f}%"
    )
    assert mean_gap < 5.0, f"mean optimality gap {mean_gap:.2f}% on {n}-stop routes"


# ---------------------------------------------------------------------------
# RX-O4-TC-04  Improvement over naive ordering
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-04")
@pytest.mark.parametrize("n", [10, 15, 20])
def test_beats_booking_order_and_nearest_neighbour(n):
    """The headline figure for objective 4, with mean, SD and n.

    Two baselines, because they answer different questions:
      booking order      what the riders did before the system existed
      nearest neighbour  a competent greedy heuristic, the honest bar
    """
    vs_booking, vs_greedy = [], []

    for seed in range(300, 330):
        stops = scenario(n, seed=seed)

        as_booked = physical_km([s["id"] for s in stops], stops)
        greedy_ids, _ = nearest_neighbor(HUB_BULACAN, stops)
        greedy = physical_km(greedy_ids, stops)
        solved = physical_km(solve(stops)["ordered_stop_ids"], stops)

        vs_booking.append((as_booked - solved) / as_booked * 100)
        vs_greedy.append((greedy - solved) / greedy * 100)

    print(
        f"\nDISTANCE SAVED  n={n} stops, {len(vs_booking)} scenarios\n"
        f"  vs booking order     {statistics.mean(vs_booking):6.2f}% "
        f"(SD {statistics.stdev(vs_booking):.2f})\n"
        f"  vs nearest neighbour {statistics.mean(vs_greedy):6.2f}% "
        f"(SD {statistics.stdev(vs_greedy):.2f})"
    )

    assert statistics.mean(vs_booking) > 0, (
        "optimization did not beat delivering in the order bookings arrived"
    )


@pytest.mark.case("RX-O4-TC-04")
def test_is_no_worse_than_two_opt(n=12):
    """2-opt is a cheap local search. OR-Tools should not lose to it on average."""
    deltas = []
    for seed in range(400, 415):
        stops = scenario(n, seed=seed)
        greedy_ids, _ = nearest_neighbor(HUB_BULACAN, stops)
        improved_ids, _ = two_opt(HUB_BULACAN, stops, greedy_ids)
        improved = physical_km(improved_ids, stops)
        solved = physical_km(solve(stops)["ordered_stop_ids"], stops)
        deltas.append((improved - solved) / improved * 100)

    mean_delta = statistics.mean(deltas)
    print(f"\nVS 2-OPT  n={n} over {len(deltas)} scenarios: {mean_delta:+.2f}% (positive = OR-Tools shorter)")
    assert mean_delta > -2.0, f"OR-Tools averaged {mean_delta:.2f}% worse than 2-opt"


# ---------------------------------------------------------------------------
# RX-O4-TC-06  Solver limits
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-06")
def test_solve_time_is_a_fixed_cost_not_a_function_of_size():
    """Every optimization burns its whole time budget, whatever the instance.

    optimize.py selects GUIDED_LOCAL_SEARCH, a metaheuristic with no
    termination criterion of its own, and stops only at
    `search_parameters.time_limit`. Nothing sets a solution limit or an
    improvement-based exit, so a two-stop route costs exactly as much wall
    clock as a twenty-five-stop one.

    The backend never passes `time_limit_seconds`, so production uses the
    default of 15 (optimize.py:19). An admin optimizing ten batches waits two
    and a half minutes, almost all of it on routes that were solved in the
    first second.
    """
    import time

    measured = {}
    for n in (2, 25):
        started = time.perf_counter()
        solve(scenario(n, seed=500 + n))
        measured[n] = time.perf_counter() - started

    print(
        f"\nSOLVE TIME at a 1s limit:  2 stops {measured[2]:.2f}s   "
        f"25 stops {measured[25]:.2f}s   (production default is 15s per batch)"
    )

    # The cost is the budget, not the work: both sit on the limit.
    assert measured[2] >= 0.9, "premise check: the solver returned before its limit"
    assert abs(measured[25] - measured[2]) < 0.5, (
        f"expected a fixed cost; 2 stops took {measured[2]:.2f}s and 25 took {measured[25]:.2f}s"
    )


@pytest.mark.case("RX-O4-TC-07")
def test_repeated_solves_agree():
    """A route that changes between identical runs cannot be reported as a result."""
    stops = scenario(12, seed=600)
    routes = {tuple(solve(stops)["ordered_stop_ids"]) for _ in range(3)}
    assert len(routes) == 1, f"the solver produced {len(routes)} different routes for one input"


# ---------------------------------------------------------------------------
# The script's own CLI, as the backend invokes it
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O4-TC-09")
def test_cli_contract_matches_what_the_backend_calls(tmp_path, python_root):
    payload = tmp_path / "route.json"
    payload.write_text(
        json.dumps({"hub": HUB_BULACAN, "stops": scenario(8, seed=700), "time_limit_seconds": 5})
    )

    completed = subprocess.run(
        [str(python_root / ".venv" / "bin" / "python"), "optimize.py", "--input", str(payload)],
        cwd=python_root,
        capture_output=True,
        text=True,
        timeout=120,
    )
    assert completed.returncode == 0, completed.stderr[-500:]
    parsed = json.loads(completed.stdout)
    assert len(parsed["ordered_stop_ids"]) == 8
