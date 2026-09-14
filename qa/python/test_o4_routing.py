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
`total_distance_km` is the OPEN path, hub to last stop, while the model it
solves returns to the hub. Every distance in this file is recomputed as a
closed haversine tour from the ordered stop list, so the solver and its
baselines are measured the same way.
"""

import json
import random
import statistics
import subprocess
import sys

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
def test_reported_distance_omits_the_return_leg():
    """`total_distance_km` is real kilometres - of the OPEN path.

    It used to be something else. Until 2026-05-10 (commit ecdc951) the cost
    callback added a time-window ordering penalty, `total_distance_km` was
    penalised cost, and optimize.py recomputed haversine distance to undo it.
    The penalty was deleted; the comment saying so was not, and this suite
    repeated the claim. The figure has been honest kilometres ever since.

    What remains is the open/closed trap `brute_force_closed` documents for
    the baseline, in a second place. optimize.py builds a RoutingModel with one
    vehicle at depot 0, so the solver optimises a tour that comes back to the
    hub - but the figure it reports stops at the last stop. It understates the
    day's travel by exactly the leg home, which is why every comparison in this
    file uses `physical_km` instead.

    So the recomputation in optimize.py is no longer undoing a penalty, but it
    is not redundant either: the cost matrix is integer metres and a caller may
    supply road distances rather than haversine.
    """
    stops = scenario(10, seed=42)
    result = solve(stops)
    reported = result["total_distance_km"]

    by_id = {s["id"]: s for s in stops}
    ordered = [by_id[i] for i in result["ordered_stop_ids"]]
    open_km = sum(
        haversine_km(a["lat"], a["lng"], b["lat"], b["lng"])
        for a, b in zip([HUB_BULACAN] + ordered, ordered)
    )
    closed_km = physical_km(result["ordered_stop_ids"], stops)
    return_leg = haversine_km(
        ordered[-1]["lat"],
        ordered[-1]["lng"],
        HUB_BULACAN["lat"],
        HUB_BULACAN["lng"],
    )

    print(
        f"\nDISTANCE ACCOUNTING  reported={reported:.2f} km  "
        f"open path={open_km:.2f} km  return leg={return_leg:.2f} km  "
        f"closed tour={closed_km:.2f} km"
    )

    # Kilometres, not penalised cost: the reported figure is the open path to
    # the two decimals optimize.py rounds to.
    assert reported == pytest.approx(open_km, abs=0.01), (
        f"reported {reported:.4f} is not the open path {open_km:.4f}; if a "
        "penalty or a non-haversine matrix came back, this premise is stale"
    )
    # And the whole of the difference from a closed tour is the leg home.
    assert closed_km == pytest.approx(open_km + return_leg)
    assert return_leg > 0, "premise check: the last stop is not at the hub"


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
def test_solve_time_tracks_instance_size_and_exits_before_the_clock():
    """Solve time is the work done, not the budget.

    It used to be the budget. optimize.py selects GUIDED_LOCAL_SEARCH, a
    metaheuristic with no termination criterion of its own, and nothing ended
    the search but `search_parameters.time_limit` - so a two-stop route cost
    exactly as much wall clock as a twenty-five-stop one, both sitting on the
    limit. The backend passed no limit either, so production took the script
    default of 15 seconds for every batch and an admin optimizing ten waited
    two and a half minutes on routes solved in the first second.

    optimize.py now sets `solution_limit`, scaled by stop count, and the time
    limit is only a backstop. The measured figures are printed rather than
    pinned to thresholds; what is asserted is the shape - both solves return
    far inside their ceiling, and the larger instance costs more than the
    smaller one.

    `improvement_limit_parameters` would be the more direct way to say "stop
    when it stops improving" and is not used, because on ortools 9.15.6755 it
    has no effect on this solve path at any setting tried (coefficients 0.001
    to 100, windows of 3 to 20: every run still burned the full time limit).
    If a later version wires it up, it is the better exit.
    """
    import time

    from optimize import solve_vrp, time_limit_for_stops

    measured, ceilings = {}, {}
    for n in (2, 25):
        stops = scenario(n, seed=500 + n)
        ceilings[n] = time_limit_for_stops(n)
        started = time.perf_counter()
        # No `time_limit_seconds`: exactly what production sends.
        solve_vrp({"hub": HUB_BULACAN, "stops": stops})
        measured[n] = time.perf_counter() - started

    # Hand the same instance far more clock than it can want. The search stops
    # on `solution_limit`, a count of solutions, so a bigger budget should buy
    # essentially nothing; if the clock were still what ended the search, this
    # run would stretch toward its new ceiling instead.
    generous_ceiling = ceilings[25] * 4
    started = time.perf_counter()
    solve_vrp(
        {
            "hub": HUB_BULACAN,
            "stops": scenario(25, seed=525),
            "time_limit_seconds": generous_ceiling,
        }
    )
    generous = time.perf_counter() - started

    print(
        f"\nSOLVE TIME at production defaults:  "
        f"2 stops {measured[2]:.3f}s (ceiling {ceilings[2]}s)   "
        f"25 stops {measured[25]:.3f}s (ceiling {ceilings[25]}s)   "
        f"(was a flat 15s per batch, whatever the size)\n"
        f"  same 25 stops given a {generous_ceiling}s ceiling: {generous:.3f}s "
        f"({generous / max(measured[25], 1e-9):.2f}x the default run)"
    )

    # Asserted as a ratio between two runs on the SAME machine, not as a
    # fraction of the ceiling. The work is fixed by solution_limit while the
    # wall clock is not: this test used to require `measured < ceiling / 2` and
    # failed on a CI runner at 6.77s of a 13s ceiling that finishes in 1.4s on
    # a developer laptop. That threshold measured the hardware. This ratio
    # cancels it - quadrupling the budget changing nothing is precisely the
    # claim that the clock is no longer the limit.
    assert generous < measured[25] * 2 + 1, (
        f"quadrupling the ceiling to {generous_ceiling}s changed the solve from "
        f"{measured[25]:.2f}s to {generous:.2f}s; the clock is still what ends "
        "the search, so the early exit is not firing"
    )
    for n in (2, 25):
        assert measured[n] < ceilings[n], (
            f"{n} stops took {measured[n]:.2f}s and its ceiling is "
            f"{ceilings[n]}s; the solve ran to the clock"
        )
    assert measured[25] > measured[2], (
        f"solve time still does not track instance size: 2 stops "
        f"{measured[2]:.3f}s, 25 stops {measured[25]:.3f}s"
    )


@pytest.mark.case("RX-O4-TC-06")
def test_the_time_limit_scales_with_size_and_stays_overridable():
    """The backstop is derived from stop count, and a caller can still pin it."""
    from optimize import solve_vrp, time_limit_for_stops

    limits = {n: time_limit_for_stops(n) for n in (0, 1, 2, 10, 25, 30, 60)}
    print(f"\nTIME LIMIT CEILING by stop count: {limits}")

    assert limits[0] == 1, "the floor keeps tiny instances off a zero budget"
    assert limits[2] < limits[10] < limits[25], "the ceiling does not scale"
    assert limits[60] == 15, "the ceiling exceeds the old flat default"

    # An explicit value in the payload still wins over the derived one.
    stops = scenario(8, seed=800)
    pinned = solve_vrp(
        {"hub": HUB_BULACAN, "stops": stops, "time_limit_seconds": 2}
    )
    assert len(pinned["ordered_stop_ids"]) == 8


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
        # sys.executable, not the local venv: CI installs into the system
        # interpreter and has no .venv, and the contract under test is "the
        # script runs under whatever Python is driving it" either way.
        [sys.executable, "optimize.py", "--input", str(payload)],
        cwd=python_root,
        capture_output=True,
        text=True,
        timeout=120,
    )
    assert completed.returncode == 0, completed.stderr[-500:]
    parsed = json.loads(completed.stdout)
    assert len(parsed["ordered_stop_ids"]) == 8
