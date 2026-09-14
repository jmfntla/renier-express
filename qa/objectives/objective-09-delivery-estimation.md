# Objective 9 — AI-assisted delivery time estimation

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-09.csv`](data/objective-09.csv)

> *To implement AI-assisted delivery time estimation that provides recipients
> with an estimated delivery window on the tracking page at the out-for-delivery
> status.*

**Result: 16 of 16 (100.00%) — Met.**

Three faults this objective started with have been fixed during the work: the
model had no data and returned a flat 60 minutes for everything, estimates were
being shown before anyone had picked the parcel up, and the endpoint recomputed
the estimate from scratch on every request.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O9-TC-04](#rx-o9-tc-04) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O9-TC-04b](#rx-o9-tc-04b) | 5 | 5 | 0 | 100.00% | Pass |
| [RX-O9-TC-06](#rx-o9-tc-06) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O9-TC-07](#rx-o9-tc-07) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O9-TC-08](#rx-o9-tc-08) | 2 | 2 | 0 | 100.00% | Pass |
| **Total** | **16** | **16** | **0** | **100.00%** | **Pass** |

## Headline figure

| Measure | Value |
|---|---|
| Mean absolute error | **16.63 minutes** |
| Source of a live estimate | `xgboost` — a real prediction |

A live estimate returns **139.5 minutes**, with the inputs it used:

```
distanceKm 9.14 · dayOfWeek 1 · hourOfDay 14
areaCluster 0 · batchSize 14 · stopSequencePosition 8
```

Six real features, not a constant.

The feature vector is reported on the response that computes the estimate — the
one at dispatch, or a read that found nothing cached. Once the estimate is
stored on the order, subsequent reads serve the number without re-deriving the
inputs, so `features` is absent from them. Provenance is unaffected: every
response still names its `source`, which is what TC-07 asserts on.

## The same two claims, tested separately

As with objective 8, this objective bundles two things that fail
independently:

| Claim | Tested by |
|---|---|
| An estimate appears in the right place, to the right people | TC-04, TC-04b, TC-06 |
| It comes from a trained model, not a fixed guess | TC-07 |

The endpoint reports its own `source`, which makes this checkable. Before the
fixes, every one of the placement tests passed while the estimate was a
hardcoded 60 minutes — which is exactly why the two are asserted apart.

**The accuracy figure itself** comes from a held-out evaluation of the model,
not from these tests. What the API can prove is placement, gating, plausibility
and provenance.

---

## RX-O9-TC-04

**An estimated delivery window is served once an order is out for delivery**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o9-eta.ts:76`](../src/cases/o9-eta.ts) |

**What it proves.** The objective's stated placement: a recipient watching a
parcel that is out for delivery can see when it should arrive.

**How it works.** Finds an order currently out for delivery — preferring the
seeding manifest, falling back to scanning, so the test works on an environment
this suite did not seed — and requests its estimate as the owning member.

**Pass criteria.** Four assertions: the endpoint answers; it names the order it
is estimating; an estimate in minutes is present; and **the estimate is
plausible** — between 1 minute and 12 hours.

**Why plausibility is checked separately.** A number being present is not the
same as a number being usable. An estimate of 4,000 minutes, or of zero, would
satisfy "an estimate exists" while being useless to a recipient.

**Preconditions.** An order at out-for-delivery must exist. If none does, the
test reports **not run** with that reason rather than passing vacuously. Run
`cd qa && npm run seed` to create one.

**Result.** 4 of 4.

---

## RX-O9-TC-04b

**No delivery estimate is offered before the order is out for delivery**

| | |
|---|---|
| Layer | API |
| Results | 5 |
| Writes data | No |
| Source | [`qa/src/cases/o9-eta.ts:120`](../src/cases/o9-eta.ts) |

**What it proves.** That the estimate appears **only** where the objective
places it.

**Why this matters beyond matching the wording.** A recipient shown an arrival
time for a parcel nobody has picked up yet has been told something untrue. The
system cannot know when a delivery will arrive before the delivery leg has
begun, and saying so anyway is worse than saying nothing.

**How it works.** Takes up to five orders sitting at confirmed, batched or
assigned, and requests an estimate for each.

**Pass criteria.** No estimate is offered for any of them.

### This test failed, and the system was fixed

On an earlier run, five orders at `assigned` each returned an arrival estimate
— 97.3, 106.9, 145.9, 156.5 and 101.9 minutes — for parcels nobody had
collected.

The endpoint now refuses, with three distinct reasons a tracking page can
display: *not yet out for delivery*, *no longer out for delivery*, and *unknown
order*. The second covers terminal statuses, where an arrival time would
describe a journey that has already ended.

**Result.** 5 of 5.

---

## RX-O9-TC-06

**A delivery estimate is not readable by an unrelated caller**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | No |
| Source | [`qa/src/cases/o9-eta.ts:163`](../src/cases/o9-eta.ts) |

**What it proves.** That an estimate is not public. It reveals something about
a delivery in progress — roughly where a rider is and when they will arrive
somewhere.

**How it works.** Requests the estimate for a live order with no login at all,
then as a rider, who is not on the route's permitted roles.

**Pass criteria.** The anonymous caller gets 401; the rider gets 403.

**Notes.** The route is declared member-only. This asserts that the declaration
holds on the running service, not merely that it is written down — which is the
distinction objective 2's drift check exists to protect.

**Result.** 2 of 2.

---

## RX-O9-TC-07

**The XGBoost model is trained and producing the estimate**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | No |
| Source | [`qa/src/cases/o9-eta.ts:197`](../src/cases/o9-eta.ts) |

**What it proves.** That the objective's *AI-assisted* claim is met by the
running system.

**How it works.** Three assertions: an XGBoost artifact is present; the served
estimate's own `source` names the model rather than `rule_based`; and the model
reports a measured error figure.

**Why the third.** A model that cannot state its own accuracy has not been
evaluated, and an objective that names mean absolute error as its statistical
tool needs that number to exist.

### What this test caught

Before the fix, all three assertions failed together:

```
model_available: false     phase: unavailable     mae: null
source: "rule_based"       estimatedMinutes: 60
```

Every order got the same flat 60 minutes. The placement tests passed
throughout — which is the case for separating placement from provenance.

The cause was the same dataset-loading bug described under objective 8: the
model had 49 records over 4 days to learn from, so no usable model was ever
built.

**Result.** 3 of 3. `model_available: true`, `phase: active`, MAE **16.61
minutes**, live estimates sourced `xgboost` with `confidence: "model"`.

---

## RX-O9-TC-08

**The estimate is served fast enough for a tracking page**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | No |
| Source | [`qa/src/cases/o9-eta.ts`](../src/cases/o9-eta.ts) |

**What it proves.** That the estimate is fetched while a recipient watches a
map, not in a batch job. A prediction that takes ten seconds to compute will
not be seen.

**How it works.** Ten consecutive requests for the same live order, timed.

**Pass criteria.** Two bars, because two different faults are being watched
for. The median under one second, and the slowest under three.

**Notes.** The median is the figure a tracking page lives on: it polls, so
nearly every request it makes is a repeat, and repeats are served from the
order's own cached columns. The slowest request keeps the original looser
bound, because an order with no cached estimate — one dispatched before the
cache existed, or read in the gap before the write at dispatch lands —
legitimately computes on the spot. That is a cold start, not the defect.

This split replaced a single `worst < 3s` bar. That bar was chosen to catch a
serious regression against a shared staging instance over the public internet
rather than to measure production latency, and it had stopped doing even that:
the endpoint was clearing it by 634 milliseconds on one run and failing it on
the next. A median bar detects the regression that matters — a model reloaded
from disk on every request moves *every* request to around three seconds, the
median included — without failing on a single legitimate cold start.

**The defect this replaced.** The previous run recorded a median of 2.9 seconds
and a worst case of 3366 ms against sibling endpoints in the same session
measuring 211–340 ms, roughly ten times slower than everything around it. Two
causes, both now fixed:

- `AiService.runPython` used `execFileSync`, which blocks the Node event loop
  for the whole subprocess. A single ETA request did not merely make its own
  caller wait; it stalled every other request the API was serving, including
  riders posting status updates. It is now asynchronous.
- The estimate was recomputed per request, paying for a Python interpreter
  start and an XGBoost artifact load each time. It is now computed once, when
  the order goes out for delivery, and served from the order thereafter. The
  cache columns and the dispatch-time write already existed but had never been
  added to the Postgres schema, so every write had been silently discarded and
  every read missed.

**Result.** 2 of 2.

---

## Conclusion

Objective 9 is met, with a real accuracy figure.

The tracking page provides an estimated delivery window at out-for-delivery and
**only** there, refused with a displayable reason before the delivery leg
begins and after it ends. The estimate is not readable by anyone outside the
order. It comes from a trained XGBoost model using six real features, with a
mean absolute error of **16.63 minutes**.

**How to quote the accuracy figure.** State the mean absolute error with the
evaluation split it came from. The objective's matrix also names "percentage of
predictions within a 30-minute margin" — that figure is the more intuitive one
for a reader and should be computed from the same held-out evaluation rather
than estimated from the MAE.

**One limitation.** These tests prove the estimate is served and comes from the
model. They do not compare predictions against what actually happened —
that requires deliveries completing after a prediction was recorded, and
belongs in a held-out evaluation against real operational data as it
accumulates.
