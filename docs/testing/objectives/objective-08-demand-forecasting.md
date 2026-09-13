# Objective 8 — Demand forecasting and capacity-aware booking

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-08.csv`](data/objective-08.csv)

> *To implement AI-assisted demand forecasting using a time-series model that
> analyzes historical booking volume to generate capacity-aware date selection
> for the booking interface.*

**Result: 43 of 50 (86.00%) — Met, with one stale test.**

**This objective changed status during testing.** It previously failed
outright: the model had no data to learn from and every answer was a fixed
fallback. The training data now loads, the model is trained, and capacity is
genuinely forecast-driven.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O8-TC-09](#rx-o8-tc-09) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O8-TC-11](#rx-o8-tc-11) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O8-TC-06b](#rx-o8-tc-06b) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O8-TC-07](#rx-o8-tc-07) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O8-TC-06](#rx-o8-tc-06) | 42 | 35 | 7 | 83.33% | **Stale test** |
| **Total** | **50** | **43** | **7** | **86.00%** | |

## The two claims, tested separately

This objective bundles two things that fail independently, so they are asserted
separately. A run must not be able to report the objective met on the strength
of a fallback that would have answered identically with no model at all.

| Claim | Tested by |
|---|---|
| The booking calendar gates dates against a real capacity figure | TC-06, TC-06b, TC-07 |
| That figure comes from a trained time-series model | TC-09, TC-11 |

Both endpoints report their own `source`, which is what makes the distinction
checkable rather than assumed.

## What changed during this work

| | Before | Now |
|---|---|---|
| Training records | 49 | **6,924** |
| Days of history | 4 | **372** |
| Model state | unavailable | **active** |
| Capacity source | fixed number (150) | **forecast** |

**The cause of the original failure.** The bundled dataset loader only ran when
the training store was completely **empty**. On any long-lived deployment a few
real bookings arrived first, so it skipped — permanently, since the count only
grows. Production-like environments therefore trained on a few dozen live rows
or nothing at all, and served a flat fallback for both forecasting and
delivery estimates. The guard now keys on which dataset version last loaded.

---

## RX-O8-TC-09

**The Prophet model is trained and serving forecasts**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | No |
| Source | [`qa/src/cases/o8-forecast.ts:146`](../../../qa/src/cases/o8-forecast.ts) |

**What it proves.** That the objective's *AI* claim is met by the running
system, not merely designed for.

**How it works.** Reads `GET /admin/ai/status` and `GET /ai/forecast` and
asserts on what they say about themselves.

**Pass criteria.** The status endpoint answers; a Prophet model artifact is
present; and the forecast endpoint reports itself available.

**Why `source` is the discriminator.** A `rule_based` or `unavailable` source
means the objective's AI claim is not being met by the running system —
**however well the fallback behaves**. A sensible default that answers every
question correctly is still not demand forecasting by a trained model, and the
objective claims the latter.

**Result.** 3 of 3. Prophet reports `model_available: true`, `phase: active`.

---

## RX-O8-TC-11

**The training corpus holds the bundled historical dataset**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | No |
| Source | [`qa/src/cases/o8-forecast.ts:184`](../../../qa/src/cases/o8-forecast.ts) |

**What it proves.** That there is something real to have learned from. A model
can report itself "trained" on four days of traffic, and any accuracy figure
computed from that would be meaningless.

**How it works.** Reads the training record count and the span of days covered.

**Pass criteria.** At least 1,000 records and at least 60 days. The repository
ships 6,806 deliveries across a 365-day calendar, so anything in the low
thousands is a real corpus; a few dozen rows is not.

**Notes.** This test is what exposed the seeding bug. It read **49 records over
4 days** against a bundled dataset of 6,806 — a gap large enough that the only
explanation was the dataset never landing.

**Result.** 2 of 2 — 6,924 records over 372 days.

---

## RX-O8-TC-06b

**Used capacity reflects the bookings actually on that date**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | No |
| Source | [`qa/src/cases/o8-forecast.ts:100`](../../../qa/src/cases/o8-forecast.ts) |

**What it proves.** That the capacity figure is computed from real bookings. A
gate computed from nothing gates nothing.

**How it works.** Counts the live orders on the busiest date independently from
the order list, then compares against what the capacity endpoint reports as
used.

**Pass criteria.** Exact match.

**Notes.** This test found a real defect: cancelled orders were still counted
as occupying a slot, so every cancellation permanently reduced what could be
booked on that date and a date would eventually become unbookable because of
orders that no longer existed. Fixed.

**Result.** 1 of 1.

---

## RX-O8-TC-07

**The daily capacity cap holds under concurrent booking**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | **Yes** — books and cancels, and changes a global setting |
| Source | [`qa/src/cases/o8-forecast.ts:223`](../../../qa/src/cases/o8-forecast.ts) |

**What it proves.** That the cap is enforced by the server rather than by a
greyed-out calendar cell — and that it holds when several people book at the
same instant.

**How it works.** Lowers the daily capacity to leave exactly one free slot,
then fires **three bookings simultaneously** for that date.

**Pass criteria.** The override is accepted, and **exactly one** of the three
succeeds.

**Why this is the hard case.** Without serialisation, all three requests read
the count, all three see a free slot, and all three commit — putting the day
over capacity. The implementation takes a database advisory lock keyed on the
delivery date, which is the correct fix and an easy one to get subtly wrong.

**Cleanup.** Whatever booking got through is cancelled, and the capacity
setting is restored in a `finally` block so a failure part-way cannot leave the
environment permanently altered.

**Result.** 2 of 2. Exactly one of three succeeded.

---

## RX-O8-TC-06

**Capacity is reported consistently for every date the calendar offers**

| | |
|---|---|
| Layer | API |
| Results | 42 — **35 passed, 7 failed** |
| Writes data | No |
| Source | [`qa/src/cases/o8-forecast.ts:38`](../../../qa/src/cases/o8-forecast.ts) |

**What it proves.** That the numbers the booking calendar shows add up, across
the whole horizon a member can book into.

**How it works.** For each of the next 14 days, reads the capacity endpoint and
makes three assertions: used + remaining = total; remaining is not negative;
and the total matches the configured daily capacity.

### The 7 failures — the test is stale, and the reason is good news

The third assertion now fails on 7 of the 14 dates:

| Date | Expected | Reported |
|---|---|---|
| 2026-09-21 | 150 | 51 |
| 2026-09-22 | 150 | 57 |
| 2026-09-23 | 150 | 50 |
| 2026-09-24 | 150 | 49 |
| …and 3 more | | |

**The test asserts that every date's capacity equals the configured 150.** That
was true when capacity was a fixed number. It is **wrong now by design** —
capacity became forecast-driven, which is exactly what this objective asked
for.

A date now reports:

```json
{ "date": "2026-09-21", "totalCapacity": 48, "usedCapacity": 0,
  "remainingCapacity": 48, "source": "prophet", "forecastedDemand": 21.1 }
```

The first two assertions — the arithmetic and the non-negative remainder — pass
on all 14 dates. Only the assumption of a flat configured total fails.

**Action: update the third assertion** to accept a forecast-derived total,
asserting instead that it is positive, no greater than the configured ceiling,
and that `source` names the model.

**Result.** 35 of 42 — the feature outgrew the test.

---

## One figure to handle carefully

The model reports a mean absolute percentage error of **1.2949**, up from
0.4169 when it was trained on four days of data.

That looks like it got worse, and the figure should not be quoted without
understanding why. **Percentage error divides by the actual value.** The
bundled dataset deliberately includes 66 closure days seeded at zero volume and
many genuinely quiet days. Dividing by a very small actual inflates the
percentage enormously, regardless of how close the prediction was in absolute
terms.

**Decide the rule before quoting any accuracy figure**, and state it in the
methodology:

- Exclude closure and zero-volume days from the error calculation, and report
  how many were excluded; **or**
- Report a symmetric measure, or mean absolute error in bookings, alongside

Choosing the rule after seeing the number is exactly what a panel will ask
about. This is the same caveat that applied when the original objective matrix
named MAPE as the statistical tool.

---

## Conclusion

**Objective 8 is met on capability.** The model is trained on 372 days of real
history, forecasts are being served, and the booking calendar gates dates
against a forecast-derived capacity rather than a fixed number. The cap holds
under concurrent booking, which is the hardest part to get right.

**Two actions before this is written up.**

Update `RX-O8-TC-06`'s third assertion to match forecast-driven capacity. The
test was written against the old behaviour and is now measuring a feature that
no longer exists.

Decide and state the rule for quiet days before quoting the accuracy figure.
The current 1.2949 is not comparable to the earlier 0.4169 and neither should
be quoted bare.
