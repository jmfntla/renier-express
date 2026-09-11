# Python layer — objectives 3 and 4

Tests `cluster.py` and `optimize.py` directly, not through the API.

That is deliberate. A synthetic geometry whose correct answer can be stated
before the run is far better evidence than inspecting whatever the live batcher
happened to produce today, and it needs no seeded environment, no deployment,
and no network.

## Running

```bash
cd qa/python
../../backend/python/.venv/bin/python -m pytest -q -s
```

`-s` matters: the measured figures — silhouette, Davies–Bouldin, optimality
gap, percentage distance saved — are printed, not asserted as thresholds.
Those printed lines are what objective 3 and 4 quote in the paper.

The venv is the one `PYTHON_BIN` points at in `backend/.env`. On macOS the
pinned wheels need the Python 3.14 lock file; see `backend/python/README.md`.

## What each file proves

**`test_o3_clustering.py`** — the qualifier hierarchy objective 3 claims:
proximity primary, delivery count and time window secondary. Known-answer
fixtures (three neighbourhoods tens of km apart, plus a deliberate 25 km
outlier), the per-batch cap at several values, determinism over five runs,
degenerate inputs, and cluster quality reported with the epsilon that produced
it.

**`test_o4_routing.py`** — route validity invariants, the optimality gap
against a brute-force optimum on instances small enough to solve exactly, and
the percentage distance saved against two baselines (booking order and nearest
neighbour) over thirty seeded scenarios each, reported as mean ± SD with n.

## Three things these tests found

**Epsilon is adaptive, not the configured value.** `_adaptive_epsilon` computes
`clamp(spread / sqrt(n) * 1.5, 1.2, configured)`, so a dense day clusters at
the 1.2 km floor while the setting says 2 km. Quoting "eps = 2 km" in the paper
quotes the ceiling. The tests print both.

**Nothing is ever left unbatched.** `cluster_stops` computes DBSCAN noise and
then returns `"noise": []`, reassigning every noise point to the nearest
centroid. A stop 25 km from anything else joins a batch spanning 25 km against
a 2 km epsilon. Operationally defensible — every parcel has to go on some
route — but it means proximity governs the initial grouping only, and objective
3's write-up should say so.

**Time window is sent and ignored.** The backend puts `time_window` on every
stop in the cluster payload (`batch.service.ts`); `cluster.py` never reads it.
Objective 3 names time window compatibility as a secondary qualifier, and it is
not applied. `test_time_window_is_not_a_clustering_qualifier` fails on purpose
and should stay red until either the qualifier is implemented or the objective
is restated.

## A distance caveat worth repeating

The solver's own `total_distance_km` is penalised cost divided by 1000, not
kilometres — it embeds time-window penalties. Every distance in these tests is
recomputed as physical haversine distance from the ordered stop list. Do not
quote `total_distance_km` as a travelled distance.
