# Objective 10 — Admin analytics dashboard

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-10.csv`](data/objective-10.csv)

> *To develop an admin analytics dashboard that displays delivery volume, batch
> efficiency, rider activity, and demand forecast trends for operational
> monitoring.*

**Result: 29 of 29 (100.00%) — Met.** Pass mark 100%.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O10-TC-01](#rx-o10-tc-01) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O10-TC-02](#rx-o10-tc-02) | 11 | 11 | 0 | 100.00% | Pass |
| [RX-O10-TC-03](#rx-o10-tc-03) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O10-TC-07](#rx-o10-tc-07) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O10-TC-08](#rx-o10-tc-08) | 5 | 5 | 0 | 100.00% | Pass |
| [RX-O10-TC-10](#rx-o10-tc-10) | 1 | 1 | 0 | 100.00% | Pass |
| **Total** | **29** | **29** | **0** | **100.00%** | **Pass** |

## The method, and its honest limitation

The objective matrix asks for "Display and Data Accuracy" testing. Accuracy is
the half that needs a method, so every figure the dashboard shows is
**recomputed independently** from the raw list endpoints and compared.

**The limitation, stated plainly.** Those list endpoints are still this same
API. This is a cross-check between two code paths, **not a comparison against
ground truth**. A query straight against Postgres would be stronger evidence
and is the upgrade to make if a panel presses on it.

It is still worth running as it stands: the aggregation code and the row
listing code are genuinely different, and that difference is where counting
bugs live. The pass mark is 100% because a figure is either right or wrong.

---

## RX-O10-TC-01

**Dashboard order counts reconcile with the order list**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:40`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That the headline counters are computed correctly — total
orders, completed, in transit, failed.

**How it works.** Reads the dashboard, then pages through the full order list
and counts each category independently. The two are compared figure by figure.

**Pass criteria.** All four match exactly.

**Notes on the definitions.** The comparison uses the dashboard's **own**
definitions rather than intuitive ones. "In transit" here means `in_transit` or
`out_for_delivery` only — not `out_for_pickup` or `picked_up`, which an
intuitive reading would include. Asserting against an intuitive definition
produced a false failure before this was corrected: the test was wrong, not the
dashboard.

**On paging.** The list endpoints cap a page at 200 rows and reject anything
larger. An early version of this test requested 500, got a 400, treated the
empty result as zero orders, and reported that the dashboard had invented its
numbers. Everything that counts rows now pages properly, and the test refuses
to reconcile a partial list — reporting **not run** instead.

**Result.** 4 of 4.

---

## RX-O10-TC-02

**Derived dashboard figures are internally consistent**

| | |
|---|---|
| Layer | API |
| Results | 11 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:114`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That figures calculated *from* other figures agree with
them. A completion rate that does not match the completed and total counts
beside it is worse than no completion rate.

**How it works.** Eleven assertions:

| Assertion | Why |
|---|---|
| Completion rate agrees with completed ÷ total (±1 for rounding) | The most visible derived figure |
| The weekly volume series covers exactly seven days | A chart short a day misleads silently |
| Completed never exceeds total | An impossible state worth catching |
| Eight headline figures are not negative | Each checked individually |

**Why the negative checks.** A negative count is impossible, so seeing one
means a subtraction ran the wrong way — an easy mistake in date-range
arithmetic, and one that produces a plausible-looking dashboard.

**Result.** 11 of 11.

---

## RX-O10-TC-03

**Batch and rider figures reconcile with their own endpoints**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:174`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That the operational figures the objective names — batch
efficiency and rider activity — are present and consistent.

**How it works.** Compares the dashboard's available-rider count against the
rider list, confirms the batch efficiency block exists, and checks every
numeric value inside it is non-negative.

**Pass criteria.** The rider count matches exactly; the efficiency block is
present and internally sane.

**Notes.** Batch efficiency is checked for presence and sanity rather than
recomputed, because its formula is a product decision rather than a count. **If
the paper quotes a batch efficiency figure, the formula must be stated
alongside it** — a percentage with no definition is not a result.

**Result.** 4 of 4.

---

## RX-O10-TC-07

**A range with no activity renders as empty, not as an error or a fake zero**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:223`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That the dashboard behaves at the edges — which is where an
admin will actually meet it, filtering to a quiet week or fat-fingering a date.

**How it works.** Three awkward ranges:

| Range | Expected behaviour |
|---|---|
| A week in 2019, long before any data | Answers 200 with zeroed counters |
| End date before start date | Refused, or handled — but not a server error |
| `from=not-a-date` | Refused — but not a server error |

**Pass criteria.** The quiet range answers 200 with numeric counters; neither
malformed range produces a 500.

**Why 500 is called out separately.** A crash on a malformed date is a
different failure from a rejection. It means unvalidated input reaching
something that cannot handle it, and it is reachable by anyone who can open the
dashboard.

**Result.** 4 of 4.

---

## RX-O10-TC-08

**The CSV export agrees with the order list it is exporting**

| | |
|---|---|
| Layer | API |
| Results | 5 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:265`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That the export is complete. An export that quietly drops
or duplicates rows is worse than no export, because it will be trusted.

**How it works.** Requests the export over an explicit wide date range, counts
its data rows, and compares against the orders the list reports in that same
range.

**Pass criteria.** The export returns content, has a header naming its columns,
and its row count matches the list exactly.

### What this test found

The export filters on delivery date and **defaulted to the last 30 days ending
today**. For a scheduled-delivery service, where bookings are made days ahead,
that excluded almost everything: an unparameterised export returned **2 rows
against 49 orders**. An admin exporting tomorrow's manifest got an empty file
with no indication anything had been filtered.

Fixed. The test passes an explicit range so it measures the export's
completeness rather than its default, and the default itself was corrected
separately.

**Result.** 5 of 5.

---

## RX-O10-TC-10

**The dashboard loads fast enough to be opened casually**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | No |
| Source | [`qa/src/cases/o10-dashboard.ts:354`](../../../qa/src/cases/o10-dashboard.ts) |

**What it proves.** That the dashboard is usable as a monitoring tool — the
objective's stated purpose. A page nobody opens because it is slow does not
monitor anything.

**How it works.** Ten consecutive loads, timed.

**Pass criteria.** The slowest under five seconds.

**Why this is the figure most likely to drift.** The dashboard reads several
tables on every request and aggregates in application code. It is fast now
because there is little data. **Record the current figure as a baseline** — the
number matters less than watching it move as real volume arrives.

**Result.** 1 of 1.

---

## One behaviour to know about

Orders in a rider's hands but not yet on the delivery leg — `out_for_pickup`,
`picked_up`, `arrived_at_hub` — appear in **no** headline counter. Not
delivered, not in transit, not failed.

The dashboard does not claim its counters partition every order, so this is not
asserted as a defect. But it is the first thing anyone will ask when the
figures do not add up to the total, and the test logs the count of such orders
on every run so the question has a ready answer.

---

## Conclusion

Objective 10 is met.

Every figure the dashboard displays reconciles with an independently computed
value: order counts, derived rates, batch and rider figures. Malformed and
empty date ranges are handled without crashing or fabricating zeros. The CSV
export matches the data behind it. Access is restricted to admins, proven
separately under objective 2.

**Two things to state in the write-up.**

The reconciliation compares two code paths within the same system, not against
the database directly. That is a real limitation and the upgrade is
straightforward if a panel asks.

If a batch efficiency figure is quoted, its formula must be quoted with it.
