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
outlier), the per-batch cap at several values, the ranking between the window
and the two size constraints when they conflict, determinism over five runs,
degenerate inputs, and cluster quality reported with the epsilon that produced
it.

**`test_o4_routing.py`** — route validity invariants, the optimality gap
against a brute-force optimum on instances small enough to solve exactly, the
open-versus-closed relationship between the solver's reported distance and the
route it actually drives, and the percentage distance saved against two
baselines (booking order and nearest neighbour) over thirty seeded scenarios
each, reported as mean ± SD with n.

## Four things these tests found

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

**Time window was sent and ignored — now implemented.** The backend puts
`time_window` on every stop in the cluster payload (`batch.service.ts`) and
`cluster.py` used to carry it across the process boundary and discard it, so
objective 3's secondary qualifier was not applied. `_partition_by_time_window`
now divides each DBSCAN cluster by the field, after the geography is settled
and before the size constraints, so a window can split a neighbourhood but
never assembles one. The RX-O3-TC-04 tests pin the hierarchy: proximity still
decides who is near whom, a null window is compatible with everything, and
neither `min_stops_per_batch` nor `target_batches` may be satisfied by mixing
windows. `batch.service.ts` enforces the same rule on the two paths that skip
the Python partition — the JS fallback and the noise re-attachment — and in the
packer and the min-stops absorption.

**Absorbing a remnant could breach the cap.** Splitting an oversized cluster
left a remnant below `min_stops_per_batch`, which was reassigned stop by stop
to the nearest centroid with no capacity check: seven stops at a cap of three
came out as 3/3/1 and then 4/3. Undersized pieces now move as whole clusters
into a host that has room and shares their window, and one with nowhere legal
to go stays undersized. Same failure mode as the 47-against-25 merge bug on the
TypeScript side.

## A distance caveat worth repeating

The solver's own `total_distance_km` is honest haversine kilometres, but of the
**open** path — hub to the last stop, with no leg home — while the model it
solves has one vehicle at depot 0 and therefore optimises a **closed** tour. On
the n=10 seed-42 scenario it reports 81.62 km against a closed tour of 92.76
km: the missing 11.14 km is the ride back to the hub. Quote it as a travelled
distance and you understate every route by its final leg, and comparing it
against a closed-tour baseline measures that leg rather than the solver. Every
distance in these tests is recomputed as a closed haversine tour from the
ordered stop list instead.

This caveat used to read differently, and the earlier version is worth knowing
about because it may already have been quoted. Until 2026-05-10 (commit
ecdc951) `optimize.py` really did inflate arc costs with a time-window ordering
penalty, and `total_distance_km` really was penalised cost. The penalty was
removed; the comment in `optimize.py` explaining it survived another four
months, and this file repeated it. `route.service.ts` never consumed the field
either way — it recomputes its own `totalDistanceKm` from the returned order —
so nothing in the product was ever wrong, only the write-up.
