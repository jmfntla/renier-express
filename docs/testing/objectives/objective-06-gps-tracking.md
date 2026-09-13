# Objective 6 — Live GPS rider tracking

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-06.csv`](data/objective-06.csv)

> *To implement real-time GPS-based rider tracking that activates when a
> delivery status reaches Out for Delivery, enabling the admin and recipient to
> view the rider's live location until the delivery is completed.*

**Result: 23 of 24 (95.83%) — Met, with one unresolved test.**

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O6-TC-01](#rx-o6-tc-01) | 9 | 9 | 0 | 100.00% | Pass |
| [RX-O6-TC-05](#rx-o6-tc-05) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O6-TC-06](#rx-o6-tc-06) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O6-TC-10](#rx-o6-tc-10) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O6-TC-03](#rx-o6-tc-03) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O6-TC-12](#rx-o6-tc-12) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O6-TC-02](#rx-o6-tc-02) | 4 | 3 | 1 | 75.00% | **Unresolved** |
| **Total** | **24** | **23** | **1** | **95.83%** | |

## What this objective is really about

As much about when tracking is **off** as when it is on. A rider is a person
whose location is being recorded; the objective's own wording bounds that to
the delivery leg, and those bounds are the thing worth proving.

There are two separate gates, and the second is the stronger one:

| Gate | What it controls |
|---|---|
| **Read** | Whether a stored position is shown to anyone |
| **Write** | Whether a position is recorded at all |

Every check is made at the API. A map that does not draw a marker is not a
privacy control — the position is still there for anyone who asks directly.

---

## RX-O6-TC-01

**No rider position is served before the order is out for delivery**

| | |
|---|---|
| Layer | API |
| Results | 9 |
| Writes data | No |
| Source | [`qa/src/cases/o6-gps.ts:36`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** That a rider's position is not exposed early. A parcel sat
at "confirmed" or "assigned" discloses nothing about where anybody is.

**How it works.** Finds one order at each pre-delivery status — confirmed,
batched, assigned, out for pickup, picked up, in transit — and requests each
one's tracking view.

**Pass criteria.** Three separate assertions per status: the view reports
itself unavailable, carries no location, **and discloses no rider identity**.
The third matters independently — naming the rider leaks something even without
coordinates.

**Result.** 9 of 9 across the statuses present in the environment.

---

## RX-O6-TC-05

**Tracking stops once the order reaches a terminal status**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o6-gps.ts:87`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** The "until the delivery is completed" half of the
objective. Tracking that starts correctly but never stops is a different
product from the one described.

**How it works.** Requests the tracking view for orders at each terminal status
available — delivered, cancelled, returned to sender, failed attempt.

**Pass criteria.** Unavailable, with no location, at every terminal status.

**Result.** 4 of 4.

---

## RX-O6-TC-06

**A rider's position is not readable by an unrelated or anonymous caller**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o6-gps.ts:134`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** That "the admin and recipient" in the objective means only
them.

**How it works.** Four attempts:

| Caller | Target |
|---|---|
| A member | Someone else's order tracking view |
| No login at all | Any order's tracking view |
| A member | The admin fleet view |
| A rider | The admin fleet view |

The fleet view is tested separately because it takes an arbitrary rider ID
rather than resolving the rider from an order, which makes it the more
dangerous surface of the two.

**Pass criteria.** The unrelated member gets 403 or 404, the anonymous caller
gets 401, and both non-admins are refused the fleet view with 403.

**Result.** 4 of 4.

---

## RX-O6-TC-10

**A rider with no active delivery cannot record a position at all**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o6-gps.ts:197`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** The strongest privacy property in this objective, and the
one worth leading with in the paper: **a rider's location outside a live
delivery is not merely hidden — it is never collected.**

Hiding data still means holding it. Refusing to record it means there is
nothing to leak, subpoena, or accidentally expose in a future change.

**How it works.** Attempts to post a position as the rider, and asserts on the
outcome appropriate to the environment's state: with a delivery live the
recording must succeed; with none live it must be refused with a message naming
the rule.

**Pass criteria.** Whichever direction the environment supports — both are the
same gate.

**Result.** 1 of 1.

---

## RX-O6-TC-03

**An admin can read the assigned rider's latest position**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | No |
| Source | [`qa/src/cases/o6-gps.ts:326`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** That the fleet view works for the role entitled to it.

**A deliberate difference worth recording.** This endpoint applies **no
out-for-delivery gate of its own**. It serves the last stored position
regardless of whether a delivery is currently live, until the 48-hour retention
sweep removes it.

So the recipient's view stops at delivery, and the admin's does not. That is a
defensible operational choice — a dispatcher may need to know where a rider
last was — but it is a difference between two surfaces the objective describes
in one breath, and the paper should say so rather than implying both stop
together.

**Result.** 1 of 1.

---

## RX-O6-TC-12

**GPS recording additionally requires the batch to be dated today**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | No |
| Source | [`qa/src/cases/o6-gps.ts:370`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** A precondition the objective does not mention and the error
message does not name.

**The finding.** The objective says tracking activates when a delivery reaches
Out for Delivery. The implementation requires more: `hasActiveOutForDelivery`
inspects **only batches dated today**. An order out for delivery on a batch
dated any other day is visible to the recipient, while its rider is refused
with:

> *"Live GPS tracking is recorded only while a delivery is out for delivery"*

— which is not the actual reason, since the delivery *is* out for delivery.

**When this bites.** A delivery worked a day late. Entirely ordinary in a
courier business, and the rider gets a message that describes a condition they
have already satisfied.

**What the test asserts.** Only that a same-day live delivery exists so that
GPS recording is reachable at all. The rest is logged as an observation rather
than failed, because an out-of-date live delivery is a state the test seeding
produces more readily than real operations do.

**This is why the seeding script has a `--same-day` mode.** The daily cutoff
stops members booking for today, so an admin-created booking is the only route
to a same-day batch.

**Result.** 1 of 1.

---

## RX-O6-TC-02

**A position recorded by the rider appears on the recipient's tracking view**

| | |
|---|---|
| Layer | API |
| Results | 4 — **3 passed, 1 failed** |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o6-gps.ts:251`](../../../qa/src/cases/o6-gps.ts) |

**What it proves.** The objective's core claim end to end: a rider moves, and
the recipient sees where they are.

**How it works.** Posts a distinctive position as the rider — coordinates
jittered per run so a match cannot be coincidence — waits, then reads the
owning member's tracking view and compares.

**Pass criteria.** Four assertions: the rider can record during the delivery
leg; the owner's view reports available; the rider's identity is disclosed to
the recipient; and **the position read back is the one posted**.

### The failure — unresolved

| | |
|---|---|
| Posted | `14.794752, 120.880933` |
| Read back | `14.448436, 120.966763` |

A different place entirely — roughly 40 km away. The first three assertions
passed: recording succeeded, the view reported available, and a rider was
named.

**The likely cause is the test rather than the system.** It posts a position as
the seeded rider, then reads whichever of the member's orders is out for
delivery — which may be assigned to a *different* rider. The position read back
would then be that other rider's genuine last-known location, correctly served.

**This has not been confirmed**, and it is not being written up as passing
until it is. The alternative reading — that the tracking view resolves the
wrong rider for an order — would be a real defect worth knowing about.

**Action: diagnose before the paper quotes this objective.** The fix is
probably to make the test post as the rider actually assigned to the order it
then reads.

**Result.** 3 of 4 — cause not yet established.

---

## Conclusion

Objective 6 is met on everything that bounds the tracking.

Position is not served before the delivery leg, not served after it ends, and
not readable by anyone outside the order. The write-side gate is stronger than
the objective requires: a rider's location outside a live delivery is **never
recorded**, which is the result worth leading with.

**Three things the write-up must state.**

The admin fleet view does not stop at delivery completion, unlike the
recipient's view — it serves the last stored position until retention removes
it after 48 hours.

GPS recording additionally requires the batch to be dated today, which the
objective does not mention and the error message misdescribes. A delivery
worked a day late cannot report its position.

One end-to-end test is unresolved, and the objective should not be written up
as fully verified until it is diagnosed.
