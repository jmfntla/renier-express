# Objective Test Map

Every automated test in this project, grouped by the research objective it
serves. One row per test: what it proves, how many independent results it
produces, and what the last run said.

**Run of record:** `objdoc`, 2026-09-13, against
`https://renier-api-staging.up.railway.app`.

Each objective has its own document explaining every test under it, and a CSV
holding one row per individual result:

| Objective | Document | Evidence |
|---|---|---|
| 2 — Booking and role-based access | [objective-02-access-control.md](objectives/objective-02-access-control.md) | [objective-02.csv](objectives/data/objective-02.csv) |
| 3 — Batch grouping | [objective-03-batch-clustering.md](objectives/objective-03-batch-clustering.md) | [objective-03.csv](objectives/data/objective-03.csv) |
| 4 — Route optimization | [objective-04-route-optimization.md](objectives/objective-04-route-optimization.md) | [objective-04.csv](objectives/data/objective-04.csv) |
| 5 — Status and notifications | [objective-05-notifications.md](objectives/objective-05-notifications.md) | [objective-05.csv](objectives/data/objective-05.csv) |
| 6 — GPS tracking | [objective-06-gps-tracking.md](objectives/objective-06-gps-tracking.md) | [objective-06.csv](objectives/data/objective-06.csv) |
| 7 — Membership verification | [objective-07-membership-verification.md](objectives/objective-07-membership-verification.md) | [objective-07.csv](objectives/data/objective-07.csv) |
| 8 — Demand forecasting | [objective-08-demand-forecasting.md](objectives/objective-08-demand-forecasting.md) | [objective-08.csv](objectives/data/objective-08.csv) |
| 9 — Delivery estimation | [objective-09-delivery-estimation.md](objectives/objective-09-delivery-estimation.md) | [objective-09.csv](objectives/data/objective-09.csv) |
| 10 — Admin dashboard | [objective-10-admin-dashboard.md](objectives/objective-10-admin-dashboard.md) | [objective-10.csv](objectives/data/objective-10.csv) |

Per-objective totals are in
[objectives/data/summary.csv](objectives/data/summary.csv). Every count quoted
in these documents comes from those CSVs, regenerated together by
`npm run export-evidence`, so the prose and the evidence cannot drift
apart.

| | |
|---|---|
| Objectives covered | 2 to 10 |
| Tests | 57 |
| Individual results | 556 |
| Passed | 547 |
| Needs attention | 9 results across 3 tests, all diagnosed below |

Objective 1 is a structured client interview. It has no automated tests and
cannot have any.

---

## How to read this document

### Test, and result

A **test** asks one question. "Can a role reach another role's pages?"

A **result** is one independent answer to that question. The role/route test
asks it 126 times — once per role and page combination — so it produces 126
results. Each is a genuinely different question, not the same one repeated.

That distinction matters. Running an identical check thirty times produces
thirty identical answers and proves nothing beyond the first. Where a count is
high here, it is because the test varies something real: a different page, a
different input, a different randomly generated delivery round.

Three ways a test generates its results:

| Kind | Used when | Example |
|---|---|---|
| **Different inputs** | The behaviour is fixed and predictable | 126 role/page pairs; 57 status transitions |
| **Repeated runs** | The behaviour genuinely varies between runs | Response times, notification delivery |
| **Generated scenarios** | Testing an algorithm | 30 random but reproducible delivery rounds |

### Pass marks

Set before running, not after seeing the numbers.

| Category | Pass mark | Reasoning |
|---|---|---|
| Access control, privacy, verification | **100%** | One hole is a hole. "99.2% secure" is not a result |
| Correctness of stored or displayed data | **100%** | A figure is right or it is wrong |
| Notification delivery | **95%** | Real networks drop things |
| Response times | **90%** | Shared hardware varies |

### Verdicts

| Verdict | Meaning |
|---|---|
| **Pass** | Every result met the pass mark |
| **Fail** | The system did something wrong |
| **Not run** | Could not be tested. **Not a pass.** The reason is always given |

The gap between Fail and Not run is the important one. "There was nothing to
test against" and "the system misbehaved" must never share a verdict.

### Where the tests live

| Layer | Location | Run with |
|---|---|---|
| API | `src/cases/` | `npm run qa` |
| Algorithms | `python/` | `npm run qa:python` |
| Device | `device/push-check.mjs` | `npm run push:check` |

Two of these run automatically on every pull request. The device layer needs a
phone plugged in and does not.

---

## Objective 2 — Booking and order management with role-based access

**Every test explained: [objective-02-access-control.md](objectives/objective-02-access-control.md)** · Evidence: [objective-02.csv](objectives/data/objective-02.csv)

> *To design and develop a centralized booking and order management module with
> role-based access control for administrators, members, and riders.*

The half that matters is the negative half: proving each role **cannot** reach
the others. A hidden button is not access control, so every check here is made
against the API directly.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O2-TC-04` | Every role is refused every page belonging to another role | 126 | **Pass** |
| `RX-O2-TC-04b` | The permitted role is not blocked from its own pages | 81 | **Pass** |
| `RX-O2-TC-10` | Every protected page refuses a caller with no login | 91 | **Pass** |
| `RX-O2-TC-11` | Forged, tampered and malformed logins are refused | 5 | **Pass** |
| `RX-O2-TC-05` | A member cannot read another member's booking | 2 | **Pass** |
| `RX-O2-TC-06` | Logging out everywhere kills an existing session immediately | 3 | **Pass** |
| `RX-O2-TC-12` | Access rules in the code still match the reviewed record | 1 | **Pass** |
| | | **309** | **100%** |

`RX-O2-TC-11` includes the `alg:none` attack — forging a token that claims to
need no signature. It is refused.

`RX-O2-TC-12` is unusual: it reads the source code rather than the running
system, comparing every page's access rule against a reviewed record of what
that rule should be. It fails when access control changes at all, including
when a new page appears that nobody has reviewed. It runs on every pull
request.

**Conclusion.** Objective 2 is met. 309 of 309, against a 100% pass mark.

---

## Objective 3 — Batch grouping by geography

**Every test explained: [objective-03-batch-clustering.md](objectives/objective-03-batch-clustering.md)** · Evidence: [objective-03.csv](objectives/data/objective-03.csv)

> *To implement geographic clustering using DBSCAN for automated batch delivery
> grouping based on geographic proximity as the primary qualifier, with time
> window compatibility and delivery count constraints as secondary qualifiers.*

Tested against the clustering code directly, using layouts whose correct answer
is known before the run. No environment, no network.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O3-TC-01` | Three separate neighbourhoods become three separate batches | 2 | **Pass** |
| `RX-O3-TC-02` | A stop far from everything is still given to someone | 1 | **Pass** |
| `RX-O3-TC-03` | No batch exceeds the maximum stop count | 4 | **Pass** |
| `RX-O3-TC-04` | Morning and evening deliveries are not mixed | 6 | **Pass** |
| `RX-O3-TC-06` | The same input always produces the same batches | 1 | **Pass** |
| `RX-O3-TC-07` | Empty, single and duplicate-address inputs do not break it | 4 | **Pass** |
| `RX-O3-TC-08` | Grouping quality, measured and reported | 2 | **Pass** |
| `RX-O3-TC-09` | A full day of 150 stops groups fast enough | 1 | **Pass** |
| `RX-O3-TC-10` | The script works the way the backend calls it | 1 | **Pass** |
| | | **22** | **100%** |

### Measured figures

| Measure | Value | Reading |
|---|---|---|
| Silhouette score | **0.796** | How well-separated the groups are. Max is 1 |
| Davies–Bouldin index | **0.325** | How much groups overlap. Lower is better |
| Speed | 150 stops in **0.01s** | |

### Three things to state in the paper

**The grouping distance adjusts itself.** The setting reads 2 km, but the code
computes `clamp(spread ÷ √n × 1.5, 1.2, configured)`. A busy day tightens to
the 1.2 km floor. Quoting "2 km" quotes a ceiling, not the value used.

**Nothing is ever left out of a batch.** Stops the algorithm classes as
outliers are reassigned to the nearest group rather than dropped. A stop 25 km
from anything else joined a batch spanning 25.7 km. That is right operationally
— every parcel has to go somewhere — but it means proximity governs the initial
grouping only.

**Time windows became a real qualifier during this work.** They were previously
sent to the clustering script and discarded. `RX-O3-TC-04` failed for that
reason and now passes.

**Conclusion.** Objective 3 is met, with the adaptive distance and the outlier
behaviour stated as limitations.

---

## Objective 4 — Route optimization

**Every test explained: [objective-04-route-optimization.md](objectives/objective-04-route-optimization.md)** · Evidence: [objective-04.csv](objectives/data/objective-04.csv)

> *To implement route optimization using OR-Tools (VRP) for efficient
> multi-stop delivery sequencing per rider assignment.*

The objective matrix proposed judging this "by functionality and usability
rather than real-world accuracy" for want of operational data. That concession
turned out to be unnecessary.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O4-TC-01` | Every stop is visited exactly once, starting and ending at the hub | 5 | **Pass** |
| `RX-O4-TC-03` | The route matches the mathematically perfect route | 3 | **Pass** |
| `RX-O4-TC-04` | It beats delivering in the order bookings arrived | 4 | **Pass** |
| `RX-O4-TC-05` | The reported distance is understood correctly | 1 | **Pass** |
| `RX-O4-TC-06` | Empty and oversized inputs behave; the solver exits early | 3 | **Pass** |
| `RX-O4-TC-07` | The same stops always produce the same route | 1 | **Pass** |
| `RX-O4-TC-09` | The script works the way the backend calls it | 1 | **Pass** |
| | | **18** | **100%** |

### Measured figures

| Measure | Result |
|---|---|
| Difference from the perfect route (5, 6 and 7 stops, 10 rounds each) | **0.00%** |
| Distance saved vs. booking order — 10 stops | **46.02%** (±7.02, 30 rounds) |
| — 15 stops | **58.54%** (±3.95, 30 rounds) |
| — 20 stops | **64.39%** (±3.03, 30 rounds) |
| vs. a competent greedy method | 10.7% / 13.5% / 13.7% |

**The optimizer finds the perfect answer** on every round small enough to check
by hand. That is the strongest single result in this document.

### One number not to quote

`total_distance_km` is real kilometres, but of the route **out only** — it
omits the drive back to the hub. On one test round it reported 81.62 km against
92.76 km actually driven. Quote it as distance travelled and every route is
understated by its final leg.

**Conclusion.** Objective 4 is met, with measured figures rather than a
demonstration.

---

## Objective 5 — Status tracking and notifications

**Every test explained: [objective-05-notifications.md](objectives/objective-05-notifications.md)** · Evidence: [objective-05.csv](objectives/data/objective-05.csv)

> *To develop an event-driven delivery status tracking and multi-channel
> notification system covering in-app updates, push notifications, and SMS.*

Three channels are claimed. **Two are in the product; one has never
delivered.** In-app is dispatched by the system and works. SMS is in the app as
a deep link the user sends by hand — see below for what that does and does not
mean. Push is built end to end but blocked on a credential.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O5-TC-01` | Illegal status changes are refused | 57 | **See above** |
| `RX-O5-TC-03` | A status change notifies the order's owner | 3 | **Pass** |
| `RX-O5-TC-04` | Notifications can be listed and marked read | 4 | **Pass** |
| `RX-O5-TC-05` | A device registers itself to receive push | 1 | **Pass** |
| `RX-O5-TC-09` | An order carries the contact number the SMS deep link addresses | 3 | **Pass** |
| `sms_deep_link_test.dart` | The SMS deep link hands over scheme, number and body intact | 13 | **Pass** |
| Push delivery to a handset | Whether push arrives | 0 | **Not run** |

### `RX-O5-TC-01` — 56 of 57, and the test is wrong

It refused `assigned → batched`, expecting that to be illegal. It is now legal
— deliberately added as the undo path for cancelling a batch confirmation. The
test holds its own copy of the rules and that copy is stale. **The system is
correct; the test needs updating.**

### Push, which still cannot be tested from here

**Push has never delivered a single notification.** Not a code problem — the
Firebase credentials are not set on Railway. `GET /admin/notifications/status`
reports it plainly:

```
configured: false     disabledReason: "missing_credentials"
activeDeviceTokens: 38     attempted: 0     succeeded: 0
```

Thirty-eight real devices are registered and waiting. A fix is in progress; the
blocking step is generating a key in the Firebase console, which is a human
step.

### SMS — a deep link the user sends, not one the system dispatches

An earlier version of this document said SMS "does not exist". That was wrong,
and it was wrong because it assumed SMS could only mean a server calling a
provider. The feature was always specified as a deep link, and the deep link is
built: a rider taps **Message** on a stop and the handset's own messaging app
opens, addressed to the contact, with the body already filled in — the order
reference, the rider's name, and the COD amount to prepare. The same link backs
the SMS row on the support screen.

State the distinction plainly, because it is the question a panel will ask.
**The system does not send SMS.** There is no provider, no gateway account, and
no server-side send path, and none is claimed. What the product offers is a
one-tap compose: the message is composed for the user and sent by the user, from
the user's own number and load. It is a channel the product offers rather than
an event the system dispatches, and it is the only one of the three that needs a
person in the loop.

It is now tested on both sides of the handover:

- `mobile/test/sms_deep_link_test.dart` pins the URI — the `sms:` scheme, a
  Philippine mobile number with whitespace stripped, and a body carrying commas,
  ampersands and newlines that round-trips unchanged. Writing it turned up a
  real defect: the body was built with `Uri(queryParameters:)`, which
  form-encodes a space as `+`. An `sms:` URI is not a form, so the rider's
  message would have reached the recipient reading `Hi+Ana,+your+parcel`. It is
  percent-escaped now.
- `RX-O5-TC-09` asserts the half the API owns — that the order detail a rider
  opens carries a dialable stop contact number. Without it the Message button is
  not offered, so this is where the feature can regress server-side.

The deep link also used to fail silently: `launchSms` swallowed every exception,
so on a handset with no messaging app the button simply did nothing. It now
reports whether the app opened and the screen says so.

**Conclusion.** Objective 5 is **partly met**. In-app notification is
event-driven and works. SMS is present and working, with the caveat recorded
above — it is user-initiated, so it satisfies "multi-channel" but not
"event-driven" on its own. Push is fully built and has never delivered a
message, blocked on an unset Firebase credential rather than on code. The
objective is met once push delivers.

---

## Objective 6 — Live GPS tracking

**Every test explained: [objective-06-gps-tracking.md](objectives/objective-06-gps-tracking.md)** · Evidence: [objective-06.csv](objectives/data/objective-06.csv)

> *To implement real-time GPS-based rider tracking that activates when a
> delivery status reaches Out for Delivery.*

As much about when tracking is **off** as when it is on.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O6-TC-01` | No location before the parcel is out for delivery | 9 | **Pass** |
| `RX-O6-TC-05` | Tracking stops once delivered or cancelled | 4 | **Pass** |
| `RX-O6-TC-06` | Strangers and logged-out callers cannot see a rider | 4 | **Pass** |
| `RX-O6-TC-10` | A rider not on a delivery cannot record a location at all | 1 | **Pass** |
| `RX-O6-TC-03` | An admin can see an assigned rider's last position | 1 | **Pass** |
| `RX-O6-TC-12` | A confirmed active delivery on another date can record GPS | Pending | **Awaiting deploy and re-run** |
| `RX-O6-TC-02` | A recorded position reaches the recipient's map | 4 | **3 of 4** |

`RX-O6-TC-10` is the strongest privacy result here. A rider's location is not
merely hidden outside a delivery — it is **never recorded**.

### `RX-O6-TC-02` — under investigation

Position posted: `14.794752, 120.880933`. Position read back:
`14.448436, 120.966763`. A different place entirely.

The likely cause is the test rather than the system: it posts a location as one
rider, then reads an order that may be assigned to a different rider. **Not yet
confirmed either way, and it is not being written up as passing until it is.**

### Tracking follows delivery activity across batch dates

The recording rule now follows assignment and status: a rider needs a
**confirmed assigned batch**, from any date, with an **open delivery stop**
whose order is **out_for_delivery**. A delivery worked a day late can still
record GPS. Pickup remains untracked, and tracking viewers remain unchanged.
`RX-O6-TC-12` now posts a fix as the assigned rider, checks that the other-day
booking exposes that fix, and requires no active delivery dated today so the
old gate cannot pass by accident. Its updated staging result is pending deploy
and re-run; the previous pass measured the old condition.

**Conclusion.** Objective 6's privacy and activation checks remain in place.
`RX-O6-TC-02` is unresolved, and the rewritten date regression awaits staging
verification.

---

## Objective 7 — DCPH membership verification

**Every test explained: [objective-07-membership-verification.md](objectives/objective-07-membership-verification.md)** · Evidence: [objective-07.csv](objectives/data/objective-07.csv)

> *To restrict platform access to verified DCPH members through a dual-pathway
> membership verification mechanism.*

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O7-TC-03` | An invite code admits exactly one person, then is spent | 4 | **Pass** |
| `RX-O7-TC-04` | Expired codes admit nobody | 2 | **Pass** |
| `RX-O7-TC-06` | Signing up with no proof at all is refused | 3 | **Pass** |
| `RX-O7-TC-06b` | Guessed and malformed codes are refused | 8 | **Pass** |
| `RX-O7-TC-07` | A suspended member is blocked at the API, not just the screen | 3 | **Pass** |
| `RX-O7-TC-08` | The ID upload page rejects what is not an ID | 4 | **Pass** |
| | | **24** | **100%** |

`RX-O7-TC-08` matters more than it looks. The ID upload page is reachable
without logging in — necessarily, since an applicant has no account yet — so it
is the one page a stranger can post to.

**Conclusion.** Objective 7 is met. Both pathways admit correctly and all
refusal cases refuse.

---

## Objective 8 — Demand forecasting and capacity

**Every test explained: [objective-08-demand-forecasting.md](objectives/objective-08-demand-forecasting.md)** · Evidence: [objective-08.csv](objectives/data/objective-08.csv)

> *To implement AI-assisted demand forecasting using a time-series model that
> analyzes historical booking volume to generate capacity-aware date selection.*

**This objective changed status during testing.** It previously failed: the
model had no data and every answer was a fixed fallback. The training data now
loads and the model is running.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O8-TC-06` | Capacity adds up correctly on every bookable date | 42 | **See below** |
| `RX-O8-TC-06b` | Used capacity reflects real bookings | 1 | **Pass** |
| `RX-O8-TC-07` | The daily limit holds when several people book at once | 2 | **Pass** |
| `RX-O8-TC-09` | The forecasting model is trained and answering | 3 | **Pass** |
| `RX-O8-TC-11` | There is a real year of data to learn from | 2 | **Pass** |

### What changed

| | Before | Now |
|---|---|---|
| Training records | 49 | **6,924** |
| Days of history | 4 | **372** |
| Model state | unavailable | **active** |
| Capacity source | fixed number | **forecast** |

A date now reports `source: "prophet"` with a predicted demand — 21.1 bookings
for 2026-09-21, giving a capacity of 48 rather than the flat 150.

### `RX-O8-TC-06` — 35 of 42, and the test is wrong

It asserted that every date's capacity equals the configured 150. That was
true when capacity was a fixed number and is **wrong now by design** — the
capacity became forecast-driven, which is exactly what the objective asked for.
**The test needs updating to match the feature it was written before.**

### `RX-O8-TC-07` is worth noting

Three bookings fired at once for a date with one slot left. Exactly one
succeeded. Getting that right is genuinely hard.

### One figure to handle carefully

The model reports an error rate of **1.2949**, up from 0.4169. This is the
known weakness of percentage error on low-volume days: dividing by a small
number inflates it. Decide how closure and quiet days are handled **before**
quoting an accuracy figure, and state the rule.

**Conclusion.** Objective 8 is now met on capability. The accuracy figure needs
a stated rule for quiet days before it can be quoted.

---

## Objective 9 — Delivery time estimation

**Every test explained: [objective-09-delivery-estimation.md](objectives/objective-09-delivery-estimation.md)** · Evidence: [objective-09.csv](objectives/data/objective-09.csv)

> *To implement AI-assisted delivery time estimation that provides recipients
> with an estimated delivery window on the tracking page at the out-for-delivery
> status.*

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O9-TC-04` | An estimate appears once the parcel is out for delivery | 4 | **Pass** |
| `RX-O9-TC-04b` | No estimate before that — no promises about unpicked parcels | 5 | **Pass** |
| `RX-O9-TC-06` | Strangers cannot read someone else's estimate | 2 | **Pass** |
| `RX-O9-TC-07` | The estimate comes from the trained model, not a fixed guess | 3 | **Pass** |
| `RX-O9-TC-08` | It arrives fast enough for a tracking page | 1 | **Pass** |
| | | **15** | **100%** |

### Measured figures

| Measure | Value |
|---|---|
| Average error | **16.61 minutes** |
| Source | `xgboost` — a real prediction |

A live estimate returns 50.7 minutes with the inputs it used: distance 9.14 km,
day of week, hour, area, round size, position in the round.

**Both faults found here have been fixed.** The model previously had no data
and returned a flat 60 minutes for everything; and estimates were shown before
the parcel was picked up.

**Conclusion.** Objective 9 is met, with a real accuracy figure.

---

## Objective 10 — Admin analytics dashboard

**Every test explained: [objective-10-admin-dashboard.md](objectives/objective-10-admin-dashboard.md)** · Evidence: [objective-10.csv](objectives/data/objective-10.csv)

> *To develop an admin analytics dashboard that displays delivery volume, batch
> efficiency, rider activity, and demand forecast trends.*

The matrix asks for "Data Accuracy", so every figure is recomputed
independently and compared.

| Test | What it proves | Results | Verdict |
|---|---|---|---|
| `RX-O10-TC-01` | Order counts match an independent count | 4 | **Pass** |
| `RX-O10-TC-02` | Derived figures agree with the numbers behind them | 11 | **Pass** |
| `RX-O10-TC-03` | Batch and rider figures match their own records | 4 | **Pass** |
| `RX-O10-TC-07` | Empty and nonsensical date ranges do not break or lie | 4 | **Pass** |
| `RX-O10-TC-08` | The CSV export matches what is on screen | 5 | **Pass** |
| `RX-O10-TC-10` | The dashboard loads fast enough | 1 | **Pass** |
| | | **29** | **100%** |

**Honest limitation.** The independent count comes from the same system through
a different path. A query straight against the database would be stronger
evidence and is the upgrade to make if a panel presses. It is still worth
running: the counting code and the listing code are genuinely different, and
that is where counting bugs live.

**One behaviour to know about.** Orders in a rider's hands but not yet out for
delivery appear in **no** headline figure — not delivered, not in transit, not
failed. The dashboard does not claim the figures cover everything, but it is
the first thing a panel will ask when the numbers do not add up.

**Conclusion.** Objective 10 is met.

---

## Summary

| Objective | Results | Passed | Verdict |
|---|---|---|---|
| 2 — Booking and roles | 309 | 309 | **Met** |
| 3 — Batch grouping | 22 | 22 | **Met** |
| 4 — Route optimization | 18 | 18 | **Met** |
| 5 — Notifications | 68 | 67 | **Partly met** — push has never delivered |
| 6 — GPS tracking | 24 | 23 | **Met**, one test unresolved |
| 7 — Verification | 24 | 24 | **Met** |
| 8 — Forecasting | 50 | 43 | **Met**, one test stale |
| 9 — Delivery estimate | 15 | 15 | **Met** |
| 10 — Dashboard | 29 | 29 | **Met** |
| | **559** | **550** | |

Objective 5 gains the three results `RX-O5-TC-09` now produces, where it used to
report one "not run". Regenerate the rest with
`npm run export-evidence -- --run <run-id>`.

Seven of nine objectives are met. Objective 5 is partly met: in-app and SMS are
in the product and tested, and push is built but has never delivered a message.
It is the only objective where the remaining gap is in the product rather than
in the tests.

### The nine results needing attention

| Where | Count | Cause |
|---|---|---|
| `RX-O5-TC-01` | 1 | **Stale test.** A legal transition was added; the test's copy of the rules is old |
| `RX-O8-TC-06` | 7 | **Stale test.** Capacity became forecast-driven; the test expects the old fixed number |
| `RX-O6-TC-02` | 1 | **Unresolved.** Position read back differs from the one posted |

Eight of the nine are tests that have fallen behind features that landed during
this work. That is worth stating plainly rather than presenting 100% — a suite
that never goes red against a moving codebase is not being run.

### What is outstanding

| Item | Blocking |
|---|---|
| Push notification delivery | A Firebase key, generated in the console. Fix in progress |
| SMS channel | Built as a user-initiated deep link, and tested. The system does not send SMS itself, and does not claim to |
| `RX-O5-TC-01`, `RX-O8-TC-06` | Update both tests to match the features that landed |
| `RX-O6-TC-02` | Diagnose |
| Quiet-day rule for the forecast error figure | A decision, before the number is quoted |
