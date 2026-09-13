# Objective 3 — Batch grouping by geography

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-03.csv`](data/objective-03.csv)

> *To implement geographic clustering using DBSCAN for automated batch delivery
> grouping based on geographic proximity as the primary qualifier, with time
> window compatibility and delivery count constraints as secondary qualifiers.*

**Result: 22 of 22 (100.00%) — Met.** Pass mark 100%.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O3-TC-01](#rx-o3-tc-01) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O3-TC-02](#rx-o3-tc-02) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O3-TC-03](#rx-o3-tc-03) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O3-TC-04](#rx-o3-tc-04) | 6 | 6 | 0 | 100.00% | Pass |
| [RX-O3-TC-06](#rx-o3-tc-06) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O3-TC-07](#rx-o3-tc-07) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O3-TC-08](#rx-o3-tc-08) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O3-TC-09](#rx-o3-tc-09) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O3-TC-10](#rx-o3-tc-10) | 1 | 1 | 0 | 100.00% | Pass |
| **Total** | **22** | **22** | **0** | **100.00%** | **Pass** |

## How this objective is tested

Against [`backend/python/cluster.py`](../../../backend/python/cluster.py)
**directly**, not through the API.

That is deliberate. A layout whose correct answer can be stated *before* the
run is far better evidence than inspecting whatever the live batcher happened
to produce on a given day. It also needs no environment, no seeded data and no
network, which is why this objective runs on every pull request.

Fixture centres are real places inside the live coverage areas — Malolos,
Meycauayan, Makati — so the geometry is not conveniently artificial in a way
the real service never is.

**A note on counting.** These results come from pytest, which reports pass or
fail per test function rather than per assertion. A test that checks thirty
generated layouts arrives here as one result. The counts below are therefore
lower than objective 2's, and are not comparable to them; the scenario counts
live in each test's printed output.

## Live settings under test

Read from `GET /settings` on staging: grouping distance 2 km, minimum 2 points
to form a group, 2 to 25 stops per batch.

---

## RX-O3-TC-01

**Tight groups become separate clusters**

| | |
|---|---|
| Layer | Python |
| Results | 2 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** The core claim: deliveries near each other are grouped
together, and deliveries far apart are not.

**How it works.** Three neighbourhoods, three stops each, tens of kilometres
apart. The correct answer — three batches, each holding one neighbourhood — is
known before the run.

Two assertions: that exactly three batches come out, and that every stop from
one neighbourhood lands with its own peers.

**Pass criteria.** Three batches, each internally whole, and every stop
assigned exactly once.

**Result.** 2 of 2.

---

## RX-O3-TC-02

**A distant outlier is absorbed rather than isolated**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** What actually happens to a stop the algorithm classes as an
outlier. This test records real behaviour rather than asserting a preference.

**How it works.** Adds a stop in San Fernando, Pampanga — inside the coverage
area but 25 km from anything else — to the three-neighbourhood layout.

**What happens.** It joins a batch anyway. `cluster_stops` computes outliers and
then returns an empty outlier list, reassigning each one to the nearest group.
The batch it joined spans **25.7 km against a 2 km grouping distance**.

**Why this is not a defect.** Every parcel has to go on somebody's route.
Leaving a stop unbatched would mean nobody delivers it.

**Why it still matters.** The objective names proximity as the *primary*
qualifier. That is true of the initial grouping and not of the final result, and
the write-up should say so rather than implying every batch is geographically
tight.

**Result.** 1 of 1 — behaviour confirmed and recorded.

---

## RX-O3-TC-03

**Delivery count constraints are respected**

| | |
|---|---|
| Layer | Python |
| Results | 4 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** The secondary qualifier the objective names: no batch
exceeds what a rider can carry.

**How it works.** Twenty-four stops packed into one small area — one group
geographically — run at three different caps (3, 5 and 10). A fourth test
checks the opposite end: that a two-stop day still produces a batch rather than
being dropped for being too small.

**Pass criteria.** No batch exceeds the cap at any setting, and every stop is
still accounted for after the splitting.

**Notes.** This constraint has broken twice during this project, in both
implementations. On the Python side, splitting an oversized group left a
remnant that was reassigned stop by stop with no capacity check — seven stops
at a cap of three came out as 3/3/1 and then 4/3. On the TypeScript side, a
merge loop pushed batches from under a cap of 25 up to 47. Both are fixed; this
test is why the first was found.

**Result.** 4 of 4.

---

## RX-O3-TC-04

**Time window compatibility is applied**

| | |
|---|---|
| Layer | Python |
| Results | 6 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** The other secondary qualifier: a morning delivery and an
evening delivery at the same address do not share a batch.

**How it works.** Six tests pinning the qualifier hierarchy rather than just the
happy path:

- Stops at one address with incompatible windows are split
- Proximity still decides who is near whom — a window never *assembles* a batch from distant stops
- A stop with no window stated is compatible with everything
- Neither the minimum batch size nor a target batch count may be satisfied by mixing windows

**This test used to fail on purpose.** The backend sent `time_window` on every
stop and `cluster.py` never read it — the field crossed the process boundary and
was discarded, so the objective's secondary qualifier was not applied at all.
The test was written red and left red until the qualifier existed.

It now passes. `_partition_by_time_window` divides each geographic group by
window, after the geography is settled and before the size constraints, so a
window can split a neighbourhood but never assemble one. `batch.service.ts`
enforces the same rule on the two paths that bypass the Python partition.

**Result.** 6 of 6.

---

## RX-O3-TC-06

**The same input always produces the same batches**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** That the grouping is reproducible. A result that changes
between runs cannot be reported as a result.

**How it works.** The same layout is grouped five times and the batch membership
compared across all five.

**Pass criteria.** One distinct outcome across five runs.

**Result.** 1 of 1.

---

## RX-O3-TC-07

**Degenerate inputs do not break it**

| | |
|---|---|
| Layer | Python |
| Results | 4 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** That real days that are not the happy path still work.

**How it works.** Four inputs:

| Input | Why it is realistic |
|---|---|
| No stops at all | A quiet day, or a day before any bookings |
| A single stop | A very quiet day |
| Twelve stops at one address | A bulk sender — an entirely normal case |
| A stop with no coordinates | Corrupt or partial data |

**Pass criteria.** The first three produce a clean result with every stop
accounted for and no empty batch. The fourth raises a clear error naming the
missing field rather than failing obscurely later.

**Result.** 4 of 4.

---

## RX-O3-TC-08

**Grouping quality is measured and reported**

| | |
|---|---|
| Layer | Python |
| Results | 2 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** How *good* the grouping is, not merely that it happened.
This is what upgrades objective 3's evidence from "it ran" to a measured
result.

**Measured figures**

| Measure | Value | Reading |
|---|---|---|
| Silhouette score | **0.796** | How well separated the groups are. 1 is perfect |
| Davies–Bouldin index | **0.325** | How much groups overlap. Lower is better |

These are printed rather than pinned to a threshold. They are the figures to
quote, and they must be quoted **with the grouping distance that produced
them** — a result without its parameters is not reproducible.

**The grouping distance adjusts itself.** The second test here exists to make
that unmissable. `_adaptive_epsilon` computes
`clamp(spread ÷ √n × 1.5, 1.2, configured)`, so the configured 2 km is a
*ceiling*:

| Day | Distance actually used |
|---|---|
| Sparse (4 stops) | 2.00 km — the configured value |
| Dense (30 stops) | **1.20 km** — the floor |

Quoting "eps = 2 km" in the paper quotes the ceiling, not the value used on a
busy day. Both figures are printed.

**Result.** 2 of 2.

---

## RX-O3-TC-09

**A full day groups fast enough**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** That grouping is not a bottleneck at realistic volume.

**How it works.** 150 stops across three coverage areas, timed.

**Measured.** **0.01 seconds**, producing 6 batches.

**Pass criteria.** Under 15 seconds — the API's patience. It is three orders of
magnitude inside that.

**Result.** 1 of 1.

---

## RX-O3-TC-10

**The script works the way the backend calls it**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o3_clustering.py`](../../../qa/python/test_o3_clustering.py) |

**What it proves.** That the contract between the backend and the script holds.
Every other test here imports `cluster_stops` as a function; the backend does
not — it runs the script as a separate program and reads its output.

**How it works.** Writes a real input file, runs `cluster.py --input <file>` as
a subprocess exactly as `batch.service.ts` does, and parses stdout as JSON.

**Pass criteria.** Exit code 0 and output carrying both expected keys.

**Notes.** This test caught a real portability bug: it originally invoked a
developer's local Python environment by path, which does not exist on a CI
runner. It now uses whichever interpreter is running the tests.

**Result.** 1 of 1.

---

## Conclusion

Objective 3 is met. Deliveries group by proximity, the delivery count cap holds
at every setting tested, and time window compatibility is applied as a genuine
secondary qualifier. Quality is measured rather than asserted: silhouette 0.796
and Davies–Bouldin 0.325.

**Two things the write-up must state.**

The grouping distance is adaptive. The configured 2 km is a ceiling; a dense
day uses 1.20 km.

Nothing is ever left unbatched. Stops classed as outliers are reassigned to the
nearest group, so proximity governs the initial grouping rather than the final
batch. One observed batch spanned 25.7 km.
