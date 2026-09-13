# Objective 4 — Route optimization

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-04.csv`](data/objective-04.csv)

> *To implement route optimization using OR-Tools (VRP) for efficient
> multi-stop delivery sequencing per rider assignment.*

**Result: 18 of 18 (100.00%) — Met.** Pass mark 100%.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O4-TC-01](#rx-o4-tc-01) | 5 | 5 | 0 | 100.00% | Pass |
| [RX-O4-TC-03](#rx-o4-tc-03) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O4-TC-04](#rx-o4-tc-04) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O4-TC-05](#rx-o4-tc-05) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O4-TC-06](#rx-o4-tc-06) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O4-TC-07](#rx-o4-tc-07) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O4-TC-09](#rx-o4-tc-09) | 1 | 1 | 0 | 100.00% | Pass |
| **Total** | **18** | **18** | **0** | **100.00%** | **Pass** |

## The concession this objective does not need

The objective matrix proposed evaluating route optimization "by functionality,
correctness and usability rather than real-world accuracy", because operational
data was limited.

That concession is unnecessary and should be removed from the paper. Route
quality is measurable without a single real delivery:

- On rounds small enough to solve exactly, compare against the **mathematically
  perfect** answer, computed by brute force
- On larger rounds, measure the **percentage saved** against naive baselines
  over thirty generated rounds each

Both are done below, reproducibly, with sample sizes.

## Headline figures

| Measure | Result |
|---|---|
| Difference from the perfect route (5, 6, 7 stops · 10 rounds each) | **0.00%** |
| Distance saved vs. booking order — 10 stops | **46.02%** (SD 7.02, n=30) |
| — 15 stops | **58.54%** (SD 3.95, n=30) |
| — 20 stops | **64.39%** (SD 3.03, n=30) |
| vs. a competent greedy method | 10.69% / 13.46% / 13.66% |
| vs. 2-opt local search | **+4.84%** shorter |

**The optimizer finds the perfect answer** on every round small enough to
verify by hand. That is the strongest single result in this project.

**A note on counting.** pytest reports pass or fail per test function. A test
measuring thirty generated rounds arrives here as one result. The counts are
not comparable with objective 2's.

---

## RX-O4-TC-01

**Route validity invariants**

| | |
|---|---|
| Layer | Python |
| Results | 5 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** That the route is usable before asking whether it is good.
A short route that skips a parcel is worthless.

**How it works.** Rounds of 2, 5, 12 and 25 stops, plus a single-stop round.

**Pass criteria.** Every stop appears exactly once, none is dropped, and none
appears twice.

**Notes.** Checked first and separately because an optimizer that loses stops
would otherwise score *better* on every distance measure below. A shorter route
that omits deliveries is not an improvement.

**Result.** 5 of 5.

---

## RX-O4-TC-03

**The route matches the mathematically perfect route**

| | |
|---|---|
| Layer | Python |
| Results | 3 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** How far from optimal the solver actually is — measured
against exact truth, not against another heuristic.

**How it works.** For rounds of 5, 6 and 7 stops, every possible ordering is
tried by brute force to find the genuinely shortest one, then the solver's
answer is compared. Ten different rounds at each size.

**Measured.** **0.00% difference** at all three sizes, worst case 0.00%.

**Pass criteria.** Mean difference under 5%. The actual figure is zero.

### The measurement trap this test documents

The repository's own baseline library solves the **open** path — depot to
stops, no return journey. `optimize.py` builds a model with one vehicle based
at the hub, which **returns** to it.

Comparing the solver's round trip against an open-path optimum measures the
missing journey home, not the solver. That mistake reads as a **~25%
optimality gap where there is none** — and it was made during this work before
being caught. The test now uses a matching closed-tour baseline, and the answer
is 0.00%.

Anyone repeating this measurement must compare like with like.

**Result.** 3 of 3.

---

## RX-O4-TC-04

**Distance saved against naive ordering**

| | |
|---|---|
| Layer | Python |
| Results | 4 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** The figure the objective actually wants: how much less
distance a rider travels because of optimization.

**How it works.** Thirty generated rounds at each of 10, 15 and 20 stops.
Each round is measured three ways — in the order bookings arrived, by a
nearest-neighbour heuristic, and by the solver — with all three measured
identically as a closed round trip.

**Two baselines, because they answer different questions**

| Baseline | The question it answers |
|---|---|
| Booking order | What riders did before the system existed |
| Nearest neighbour | Whether a simple greedy rule would have been good enough |

**Measured**

| Round size | vs. booking order | vs. nearest neighbour |
|---|---|---|
| 10 stops | **46.02%** (SD 7.02) | 10.69% (SD 7.49) |
| 15 stops | **58.54%** (SD 3.95) | 13.46% (SD 6.79) |
| 20 stops | **64.39%** (SD 3.03) | 13.66% (SD 6.77) |

A fourth test compares against 2-opt local search: the solver is **4.84%
shorter** on average over 15 rounds.

**Pass criteria.** A positive mean saving against booking order, and no worse
than 2% behind 2-opt.

**How to quote this.** As mean ± standard deviation with the sample size —
"46.02% ± 7.02 over 30 rounds of 10 stops" — never as a single best case. The
saving grows with round size, which is itself worth reporting: the busier the
day, the more optimization is worth.

**Result.** 4 of 4.

---

## RX-O4-TC-05

**The reported distance is understood correctly**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** What `total_distance_km` actually measures — so nobody
quotes it as the distance a rider travels.

**Measured** on one round of 10 stops:

| Quantity | Value |
|---|---|
| Reported `total_distance_km` | 81.62 km |
| Out-and-back distance actually driven | **92.76 km** |
| The difference: the journey home | 11.14 km |

The reported figure is honest kilometres — **of the outbound path only**. The
model optimises a round trip that returns to the hub; the number it reports
stops at the last stop.

**Quote it as distance travelled and every route is understated by its final
leg.**

### A correction worth recording

This caveat previously read differently, and the earlier version may already
have been quoted. Until 2026-05-10 (commit `ecdc951`) `optimize.py` genuinely
did inflate costs with a time-window ordering penalty, and `total_distance_km`
genuinely was penalised cost rather than kilometres. The penalty was removed;
the comment explaining it survived another four months, and this test suite
repeated the claim.

Nothing in the product was ever wrong — `route.service.ts` never consumed the
field, recomputing its own distance from the returned order. Only the write-up
was.

**Result.** 1 of 1.

---

## RX-O4-TC-06

**Solver limits and early exit**

| | |
|---|---|
| Layer | Python |
| Results | 3 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** That optimization finishes when it has the answer rather
than when the clock runs out, and that empty input does not break it.

**The problem this test was written for.** `optimize.py` uses a guided local
search, which has no stopping condition of its own — it keeps going until its
time limit. Nothing set a solution limit, and the backend passed no time limit,
so **every route took a flat 15 seconds regardless of size**. A two-stop round
cost the same as a twenty-five-stop one, and an admin optimising ten batches
waited two and a half minutes, almost all of it after the answer was found.

**How it works now.** A solution limit scaled by stop count; the clock is only
a backstop. The test solves a round at its normal ceiling, then solves it again
with **four times** the budget.

**Measured**

| Run | Time |
|---|---|
| 25 stops, 13s ceiling | 1.395s |
| Same 25 stops, 52s ceiling | 1.407s — **1.01×** |

Quadrupling the budget buys nothing. That is precisely the claim: the clock is
no longer what ends the search.

**Why it is measured as a ratio.** This test originally compared wall-clock
time against a fixed fraction of the ceiling, and **failed on a CI runner** at
6.77s of a 13s ceiling — the same work that takes 1.4s on a developer laptop.
It was measuring the hardware. A ratio between two runs on the same machine
cancels that out.

**Result.** 3 of 3.

---

## RX-O4-TC-07

**The same stops always produce the same route**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** Reproducibility. A solver that returns a different route
each run cannot have its savings reported as a figure.

**How it works.** The same round is solved three times and the orderings
compared.

**Pass criteria.** One distinct route across three runs.

**Result.** 1 of 1.

---

## RX-O4-TC-09

**The script works the way the backend calls it**

| | |
|---|---|
| Layer | Python |
| Results | 1 |
| Source | [`qa/python/test_o4_routing.py`](../../../qa/python/test_o4_routing.py) |

**What it proves.** The contract between backend and script. Every other test
imports `solve_vrp` as a function; the backend runs the script as a separate
program.

**How it works.** Writes a real input file, runs `optimize.py --input <file>`
as a subprocess, parses stdout.

**Pass criteria.** Exit code 0 and a route covering all 8 stops.

**Result.** 1 of 1.

---

## Conclusion

Objective 4 is met, with measured figures rather than a demonstration.

The solver produces valid routes, finds the **mathematically perfect** route on
every round small enough to verify, and reduces travelled distance by **46% to
64%** against delivering in booking order — reported as means with standard
deviations over thirty generated rounds at each size.

**Two things the write-up must state.**

`total_distance_km` reports the outbound path only and understates a route by
its journey home. Use the recomputed round-trip distance.

Optimization was previously a fixed 15-second cost per batch regardless of
size. It now exits as soon as the search stops improving.
