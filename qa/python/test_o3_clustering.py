"""Objective 3 - DBSCAN geographic clustering for batch grouping.

The objective states a qualifier hierarchy: "geographic proximity as the
primary qualifier, with time window compatibility and delivery count
constraints as secondary qualifiers". These tests exercise the hierarchy, not
merely that batches come out the other end.

Every fixture has an answer that can be stated before the run.
"""

import json
import subprocess
import sys

import pytest
from sklearn.metrics import davies_bouldin_score, silhouette_score

from cluster import _adaptive_epsilon, cluster_stops
from conftest import (
    HUB_BULACAN,
    LIVE_PARAMS,
    haversine_km,
    make_stop,
    tight_group,
)


def run(stops, **overrides):
    params = {**LIVE_PARAMS, **overrides}
    return cluster_stops({"stops": stops, "params": params})


def cluster_of(result, stop_id):
    for cluster in result["clusters"]:
        if stop_id in cluster["stop_ids"]:
            return cluster["cluster_id"]
    return None


def max_span_km(stops, stop_ids):
    """Greatest distance between any two stops in one cluster."""
    by_id = {s["id"]: s for s in stops}
    members = [by_id[i] for i in stop_ids if i in by_id]
    return max(
        (
            haversine_km(a["lat"], a["lng"], b["lat"], b["lng"])
            for i, a in enumerate(members)
            for b in members[i + 1 :]
        ),
        default=0.0,
    )


# ---------------------------------------------------------------------------
# RX-O3-TC-01  Known geometry
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-01")
def test_tight_groups_become_separate_clusters(three_neighbourhoods):
    """Three neighbourhoods tens of km apart must not share a batch."""
    result = run(three_neighbourhoods)

    assert len(result["clusters"]) == 3, (
        f"expected three clusters for three neighbourhoods, "
        f"got {len(result['clusters'])}"
    )

    # Every stop from one neighbourhood lands in the same cluster as its peers.
    for prefix in ("malolos", "meycauayan", "makati"):
        ids = [s["id"] for s in three_neighbourhoods if s["id"].startswith(prefix)]
        labels = {cluster_of(result, i) for i in ids}
        assert len(labels) == 1, f"{prefix} was split across clusters {labels}"


@pytest.mark.case("RX-O3-TC-01")
def test_every_stop_is_assigned_exactly_once(three_neighbourhoods):
    result = run(three_neighbourhoods)
    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert sorted(assigned) == sorted(s["id"] for s in three_neighbourhoods)
    assert len(assigned) == len(set(assigned)), "a stop appears in more than one batch"


# ---------------------------------------------------------------------------
# RX-O3-TC-02  Proximity as the primary qualifier
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-02")
def test_distant_outlier_is_absorbed_into_a_cluster(three_neighbourhoods, far_outlier):
    """A stop 25 km from anything else still joins a batch.

    This records real behaviour rather than asserting a wish. `cluster_stops`
    computes DBSCAN noise and then hardcodes `"noise": []` in its output,
    reassigning every noise point to the nearest centroid - so nothing is ever
    left unbatched.

    Operationally that is defensible: every parcel has to go on some route. But
    it means "geographic proximity" governs the initial grouping only, and the
    batch that results can span far more than the configured epsilon. Objective
    3's write-up needs to say so.
    """
    stops = three_neighbourhoods + [far_outlier]
    result = run(stops)

    assert result["noise"] == [], (
        "noise is expected to be empty - if this ever fails, the script started "
        "reporting unbatched stops and this test's premise needs revisiting"
    )

    home = cluster_of(result, far_outlier["id"])
    assert home is not None, "the outlier vanished entirely"

    members = next(c["stop_ids"] for c in result["clusters"] if c["cluster_id"] == home)
    span = max_span_km(stops, members)
    nearest = min(
        haversine_km(far_outlier["lat"], far_outlier["lng"], s["lat"], s["lng"])
        for s in three_neighbourhoods
    )

    assert span > LIVE_PARAMS["eps_km"], (
        "premise check: the outlier's batch should span further than epsilon"
    )
    print(
        f"\nOBSERVATION: outlier {nearest:.1f} km from its nearest neighbour was "
        f"batched anyway; that batch spans {span:.1f} km against an epsilon of "
        f"{LIVE_PARAMS['eps_km']} km."
    )


def windows_per_cluster(result, stops):
    """The set of declared windows in each cluster. Null counts as no window."""
    by_id = {s["id"]: s for s in stops}
    return [
        {
            by_id[i]["time_window"]
            for i in cluster["stop_ids"]
            if i in by_id and by_id[i].get("time_window")
        }
        for cluster in result["clusters"]
    ]


# ---------------------------------------------------------------------------
# RX-O3-TC-04  Time window compatibility as the secondary qualifier
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-04")
def test_incompatible_time_windows_do_not_share_a_cluster():
    """Objective 3 names time window compatibility as a secondary qualifier.

    The backend sends `time_window` per stop (batch.service.ts, in the cluster
    payload). `_partition_by_time_window` divides each DBSCAN cluster by that
    field, so six parcels at one address split along the half of the day they
    were promised for.
    """
    morning = tight_group("m", 14.8433, 120.8114, 3, seed=11)
    evening = tight_group("e", 14.8433, 120.8114, 3, seed=12)
    for stop in morning:
        stop["time_window"] = "morning"
    for stop in evening:
        stop["time_window"] = "evening"
    stops = morning + evening

    result = run(stops)

    mixed = [w for w in windows_per_cluster(result, stops) if len(w) > 1]
    assert not mixed, f"{len(mixed)} cluster(s) mix incompatible time windows {mixed}"

    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert sorted(assigned) == sorted(s["id"] for s in stops), "a stop was dropped"


@pytest.mark.case("RX-O3-TC-04")
def test_proximity_still_outranks_the_window():
    """A shared window must not drag distant stops into one batch.

    The hierarchy only holds if the window divides a geographic cluster and
    never assembles one. Three neighbourhoods tens of km apart, every stop
    tagged `morning`: the answer is still three clusters, not one.
    """
    stops = (
        tight_group("malolos", 14.8433, 120.8114, 3, seed=1)
        + tight_group("meycauayan", 14.7369, 120.9600, 3, seed=2)
        + tight_group("makati", 14.5547, 121.0244, 3, seed=3)
    )
    for stop in stops:
        stop["time_window"] = "morning"

    result = run(stops)

    assert len(result["clusters"]) == 3, (
        f"a shared window changed the geographic answer: "
        f"{len(result['clusters'])} clusters instead of three"
    )


@pytest.mark.case("RX-O3-TC-04")
def test_a_null_window_is_compatible_with_anything():
    """No preference is not a fourth window.

    A stop with `time_window: null` must not be treated as incompatible with
    every other stop - that would shatter every batch containing one. Nulls
    ride along with the largest part of their own geographic cluster.
    """
    stops = tight_group("mixed", 14.8433, 120.8114, 6, seed=13)
    for stop in stops[:4]:
        stop["time_window"] = "afternoon"
    for stop in stops[4:]:
        stop["time_window"] = None

    result = run(stops)

    assert len(result["clusters"]) == 1, (
        f"nulls were treated as their own window: {len(result['clusters'])} clusters"
    )
    assert len(result["clusters"][0]["stop_ids"]) == 6


@pytest.mark.case("RX-O3-TC-04")
def test_a_window_fragment_below_the_minimum_is_not_merged_into_another_window():
    """The three constraints are ranked, and min_stops_per_batch ranks last.

    Partitioning by window produces fragments smaller than
    min_stops_per_batch. Absorbing one into a batch running in the other half
    of the day would trade a commitment made to a recipient for an efficiency
    preference, so the fragment stays undersized instead.
    """
    stops = tight_group("frag", 14.8433, 120.8114, 5, seed=14)
    for stop in stops[:4]:
        stop["time_window"] = "morning"
    stops[4]["time_window"] = "evening"

    result = run(stops, min_stops_per_batch=3)

    mixed = [w for w in windows_per_cluster(result, stops) if len(w) > 1]
    assert not mixed, (
        f"an undersized fragment was merged across windows {mixed}; "
        "min_stops_per_batch is a preference, the window is a commitment"
    )
    assert sorted(len(c["stop_ids"]) for c in result["clusters"]) == [1, 4]


@pytest.mark.case("RX-O3-TC-04")
def test_the_cap_is_never_breached_to_satisfy_the_minimum():
    """Absorbing an undersized fragment must not push a batch over max_stops.

    This is the clustering-side twin of the batch.service.ts bug where blind
    merging took a batch from under the cap to 47 stops against a cap of 25.
    """
    stops = tight_group("cap", 14.8433, 120.8114, 7, seed=15)
    result = run(stops, max_stops_per_batch=3, min_stops_per_batch=3)

    oversized = [c for c in result["clusters"] if len(c["stop_ids"]) > 3]
    assert not oversized, (
        f"cap 3 exceeded by {[(c['cluster_id'], len(c['stop_ids'])) for c in oversized]}"
    )
    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert sorted(assigned) == sorted(s["id"] for s in stops)


@pytest.mark.case("RX-O3-TC-04")
def test_target_batches_is_not_reached_by_mixing_windows():
    """`target_batches` comes from how many riders are on shift - a preference.

    Two windows in one neighbourhood cannot be merged into a single batch just
    because only one rider is available.
    """
    morning = tight_group("tm", 14.8433, 120.8114, 3, seed=16)
    evening = tight_group("te", 14.8433, 120.8114, 3, seed=17)
    for stop in morning:
        stop["time_window"] = "morning"
    for stop in evening:
        stop["time_window"] = "evening"
    stops = morning + evening

    result = run(stops, target_batches=1)

    assert len(result["clusters"]) == 2, (
        f"merging toward a target of one produced {len(result['clusters'])} "
        "cluster(s); it should stop at two rather than mix windows"
    )
    mixed = [w for w in windows_per_cluster(result, stops) if len(w) > 1]
    assert not mixed, f"target convergence mixed windows {mixed}"


# ---------------------------------------------------------------------------
# RX-O3-TC-03  Delivery count constraints
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-03")
@pytest.mark.parametrize("cap", [3, 5, 10])
def test_no_cluster_exceeds_the_configured_cap(cap):
    """A dense group larger than the cap must split, with no batch over it."""
    stops = tight_group("dense", 14.8433, 120.8114, 24, seed=7)
    result = run(stops, max_stops_per_batch=cap)

    oversized = [c for c in result["clusters"] if len(c["stop_ids"]) > cap]
    assert not oversized, (
        f"cap {cap} exceeded by {[(c['cluster_id'], len(c['stop_ids'])) for c in oversized]}"
    )
    assert sum(len(c["stop_ids"]) for c in result["clusters"]) == len(stops)


@pytest.mark.case("RX-O3-TC-03")
def test_small_input_still_produces_a_batch():
    """min_stops_per_batch must not silently drop work."""
    stops = tight_group("pair", 14.8433, 120.8114, 2, seed=8)
    result = run(stops)
    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert sorted(assigned) == sorted(s["id"] for s in stops)


# ---------------------------------------------------------------------------
# RX-O3-TC-06  Determinism
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-06")
def test_same_input_produces_the_same_batches(three_neighbourhoods, far_outlier):
    """Five runs, identical membership. A clustering that drifts is not evidence."""
    stops = three_neighbourhoods + [far_outlier]
    signatures = set()
    for _ in range(5):
        result = run(stops)
        signatures.add(
            json.dumps(sorted(sorted(c["stop_ids"]) for c in result["clusters"]))
        )
    assert len(signatures) == 1, f"clustering was not deterministic: {len(signatures)} distinct outcomes"


# ---------------------------------------------------------------------------
# RX-O3-TC-07  Degenerate inputs
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-07")
def test_no_stops():
    assert cluster_stops({"stops": [], "params": LIVE_PARAMS}) == {"clusters": [], "noise": []}


@pytest.mark.case("RX-O3-TC-07")
def test_single_stop():
    result = run([make_stop("only", 14.8433, 120.8114)])
    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert assigned == ["only"]


@pytest.mark.case("RX-O3-TC-07")
def test_identical_coordinates():
    """Twelve stops at one address - a real case for a bulk sender."""
    stops = [make_stop(f"same-{i}", 14.8433, 120.8114) for i in range(12)]
    result = run(stops)
    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert sorted(assigned) == sorted(s["id"] for s in stops)
    assert all(c["stop_ids"] for c in result["clusters"]), "an empty batch was produced"


@pytest.mark.case("RX-O3-TC-07")
def test_missing_coordinates_are_rejected():
    with pytest.raises(ValueError, match="missing lat/lng"):
        cluster_stops({"stops": [{"id": "broken"}], "params": LIVE_PARAMS})


# ---------------------------------------------------------------------------
# RX-O3-TC-08  Cluster quality, reported
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-08")
def test_cluster_quality_is_reported(three_neighbourhoods, far_outlier):
    """Silhouette and Davies-Bouldin for the parameters actually shipped.

    Not a pass/fail threshold - these are the figures objective 3 should quote,
    printed with the epsilon that produced them. A DBSCAN result without its
    eps is not reproducible.
    """
    stops = three_neighbourhoods + [far_outlier]
    result = run(stops)

    labels, points = [], []
    for cluster in result["clusters"]:
        for stop_id in cluster["stop_ids"]:
            stop = next(s for s in stops if s["id"] == stop_id)
            points.append([stop["lat"], stop["lng"]])
            labels.append(cluster["cluster_id"])

    eps_used = _adaptive_epsilon(
        [{"latitude": s["lat"], "longitude": s["lng"]} for s in stops],
        LIVE_PARAMS["eps_km"],
    )

    if len(set(labels)) > 1:
        silhouette = silhouette_score(points, labels)
        davies_bouldin = davies_bouldin_score(points, labels)
        print(
            f"\nCLUSTER QUALITY  n={len(stops)}  clusters={len(result['clusters'])}  "
            f"eps_configured={LIVE_PARAMS['eps_km']} km  eps_used={eps_used:.2f} km  "
            f"min_samples={LIVE_PARAMS['min_samples']}\n"
            f"  silhouette      {silhouette:.3f}  (higher is better, max 1)\n"
            f"  davies-bouldin  {davies_bouldin:.3f}  (lower is better)"
        )
        assert -1.0 <= silhouette <= 1.0


@pytest.mark.case("RX-O3-TC-08")
def test_adaptive_epsilon_is_reported_not_assumed():
    """The configured epsilon is an upper bound, not the value used.

    _adaptive_epsilon computes clamp(spread / sqrt(n) * 1.5, 1.2, configured),
    so a dense day clusters tighter than the setting suggests. Anyone quoting
    "eps = 2 km" in the paper is quoting the ceiling.
    """
    dense = tight_group("dense", 14.8433, 120.8114, 30, spread_deg=0.01, seed=9)
    sparse = [
        make_stop("a", 14.8433, 120.8114),
        make_stop("b", 14.7369, 120.9600),
        make_stop("c", 14.5547, 121.0244),
        make_stop("d", 15.0343, 120.6840),
    ]
    as_pairs = lambda stops: [{"latitude": s["lat"], "longitude": s["lng"]} for s in stops]

    eps_dense = _adaptive_epsilon(as_pairs(dense), LIVE_PARAMS["eps_km"])
    eps_sparse = _adaptive_epsilon(as_pairs(sparse), LIVE_PARAMS["eps_km"])

    print(f"\nEPSILON  dense(n=30) {eps_dense:.2f} km   sparse(n=4) {eps_sparse:.2f} km   "
          f"configured {LIVE_PARAMS['eps_km']} km")
    assert eps_dense <= LIVE_PARAMS["eps_km"]
    assert eps_dense >= 1.2, "the floor in _adaptive_epsilon is 1.2 km"


# ---------------------------------------------------------------------------
# RX-O3-TC-09  Scale
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-09")
def test_a_full_day_clusters_quickly():
    """150 stops across the coverage area, within the API's patience."""
    import time

    stops = (
        tight_group("a", 14.8433, 120.8114, 50, spread_deg=0.02, seed=21)
        + tight_group("b", 14.7369, 120.9600, 50, spread_deg=0.02, seed=22)
        + tight_group("c", 14.5547, 121.0244, 50, spread_deg=0.02, seed=23)
    )
    started = time.perf_counter()
    result = run(stops)
    elapsed = time.perf_counter() - started

    assigned = [i for c in result["clusters"] for i in c["stop_ids"]]
    assert len(assigned) == 150
    print(f"\nSCALE  150 stops clustered in {elapsed:.2f}s into {len(result['clusters'])} batches")
    assert elapsed < 15, f"clustering 150 stops took {elapsed:.1f}s"


# ---------------------------------------------------------------------------
# The script's own CLI, as the backend invokes it
# ---------------------------------------------------------------------------

@pytest.mark.case("RX-O3-TC-10")
def test_cli_contract_matches_what_the_backend_calls(tmp_path, python_root, three_neighbourhoods):
    """NestJS shells out with --input <file> and parses stdout as JSON."""
    payload = tmp_path / "input.json"
    payload.write_text(json.dumps({"stops": three_neighbourhoods, "params": LIVE_PARAMS}))

    completed = subprocess.run(
        # sys.executable, not the local venv: CI installs into the system
        # interpreter and has no .venv, and the contract under test is "the
        # script runs under whatever Python is driving it" either way.
        [sys.executable, "cluster.py", "--input", str(payload)],
        cwd=python_root,
        capture_output=True,
        text=True,
        timeout=120,
    )
    assert completed.returncode == 0, completed.stderr[-500:]
    parsed = json.loads(completed.stdout)
    assert "clusters" in parsed and "noise" in parsed
