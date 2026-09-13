# Objective 5 — Status tracking and multi-channel notification

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-05.csv`](data/objective-05.csv)

> *To develop an event-driven delivery status tracking and multi-channel
> notification system covering in-app updates, push notifications, and SMS for
> administrator and recipient visibility.*

**Result: 64 of 65 (98.46%) — NOT MET.**

This is the only objective where the gap is in the product rather than in the
tests. **Three channels are claimed. One works.**

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O5-TC-01](#rx-o5-tc-01) | 57 | 56 | 1 | 98.25% | See below |
| [RX-O5-TC-03](#rx-o5-tc-03) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O5-TC-04](#rx-o5-tc-04) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O5-TC-05](#rx-o5-tc-05) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O5-TC-09](#rx-o5-tc-09) | — | — | — | — | **Not run** |
| [Push delivery](#push-delivery) | — | — | — | — | **Not run** |

## Channel status

| Channel | State | Evidence |
|---|---|---|
| In-app | **Works** | TC-03, TC-04 |
| Push | **Never delivered anything** | Blocked on a missing credential |
| SMS | **Does not exist** | No provider, no send path |

---

## RX-O5-TC-01

**Illegal status transitions are rejected**

| | |
|---|---|
| Layer | API |
| Results | 57 |
| Writes data | No |
| Source | [`qa/src/cases/o5-notifications.ts:51`](../../../qa/src/cases/o5-notifications.ts) |

**What it proves.** That an order cannot jump to a status it has no business
reaching — a delivered parcel cannot go back to "confirmed", an unbatched order
cannot become "out for delivery".

**How it works.** Takes one order at each distinct status present in the
system, then attempts every transition the rules do *not* permit from that
status. 57 attempts across the statuses available.

**Why this is read-only despite writing status changes.** A refused transition
changes nothing. Only the illegal half of the matrix is attempted, so the whole
test runs against live data without moving a single order.

### The one failure — the test is wrong, not the system

It attempted `assigned → batched`, expecting refusal, and got 200.

That transition **is now legal**. It was added deliberately as the undo path
for cancelling a batch confirmation: confirming a batch walks every order to
`assigned`, so unconfirming has to put them back where they came from.

The test holds its own copy of the transition rules, and that copy is stale.
**Action: update the copy in `qa/src/cases/o5-notifications.ts` to match
`backend/src/common/constants/status-transitions.ts`.**

**Result.** 56 of 57 — one stale expectation, no defect.

---

## RX-O5-TC-03

**A status change creates an in-app notification for the order's owner**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o5-notifications.ts:102`](../../../qa/src/cases/o5-notifications.ts) |

**What it proves.** The event-driven half of the objective: that a status
change actually produces a notification, and that it reaches the right person.

**How it works.** Records the member's notifications, moves one of their orders
to out-for-delivery, waits, then reads the list again and looks for a new entry
naming that specific order by reference code.

**Pass criteria.** A new notification appeared; one of them names the order;
and its wording describes the delivery leg rather than being generic.

**Notes.** Matching on the reference code rather than on "a notification
appeared" matters — on a busy system some other event could produce one at the
same moment.

**Result.** 3 of 3.

---

## RX-O5-TC-04

**In-app notifications can be listed and marked read**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o5-notifications.ts:184`](../../../qa/src/cases/o5-notifications.ts) |

**What it proves.** That the in-app channel is usable, not merely that rows are
written. A notification nobody can read or dismiss is not a notification.

**How it works.** Lists the member's notifications, checks each carries a title
and body, marks an unread one as read, and re-reads to confirm it stayed read.

**Pass criteria.** The list answers, every entry is complete, the mark is
accepted, and it persists.

**Result.** 4 of 4.

---

## RX-O5-TC-05

**A device token is registered for the member**

| | |
|---|---|
| Layer | API |
| Results | 1 |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o5-notifications.ts:261`](../../../qa/src/cases/o5-notifications.ts) |

**What it proves.** The registration half of push only — that a device can
enrol to receive notifications. **Whether a push actually arrives is a
different question**, answered on a handset, not here.

**How it works.** Registers a token and confirms the endpoint accepts it.

**Notes.** Registration works and always has. The app registers a real token on
every login — there are **38 real devices** enrolled on staging. That is
precisely why the silence is worth stating: the machinery is complete on both
sides and nothing has ever been sent through it.

**Result.** 1 of 1.

---

## RX-O5-TC-09

**SMS notification channel**

| | |
|---|---|
| Layer | API |
| Results | 0 — always reports **not run** |
| Source | [`qa/src/cases/o5-notifications.ts:239`](../../../qa/src/cases/o5-notifications.ts) |

**This test exists to fail to run, permanently and visibly.**

There is no server-side SMS implementation in the codebase. No provider, no
transport, no send path. The only SMS in the product is a launcher that opens
the handset's own messaging app for a person to type into by hand — which is a
human sending a text, not the system sending a notification.

**Why a test that cannot run.** Because the alternative is that the missing
channel quietly disappears from the record. A row reading "not run: no SMS
transport exists" in every run is harder to overlook than an absence.

**It must never be recorded as a pass.**

**The decision.** Either build the channel, or restate objective 5 as in-app
plus push with SMS as future work. Testing cannot resolve this.

---

## Push delivery

**Verified on a handset, not from a server**

| | |
|---|---|
| Layer | Device (ADB) |
| Source | [`qa/device/push-check.mjs`](../../../qa/device/push-check.mjs) |
| Run with | `cd qa && npm run push:check` |

**What it proves.** Whether a push notification actually reaches a phone.

**Why this cannot be tested from a server.** When Firebase credentials are
absent, the send is a silent no-op — the API still answers 2xx and the in-app
notification is still created. **No server-side response distinguishes "sent"
from "never attempted."** The only witness is the device's own notification
tray.

**How it works.** Backgrounds the app on a connected Android phone, fires a
status change through the API, then polls the notification tray for up to 30
seconds. It reads the in-app notification as a **control**: if that is missing
too, the event never fired and the push result means nothing, so it reports
inconclusive rather than blaming push.

`--state killed` and `--state fore` cover the other two app states, which are
genuinely different code paths.

### Result: no push has ever been delivered

Verified 2026-09-13 on a Samsung SM-A515F, Android 13, notifications permitted:

```
in-app notification created : YES
push arrived on the device  : NO (waited 32s)
```

`GET /admin/notifications/status` on staging reports it plainly:

```
configured: false          disabledReason: "missing_credentials"
activeDeviceTokens: 38     attempted: 0     succeeded: 0
```

**38 devices enrolled. Zero sends ever attempted.**

**The cause is a missing credential, not a defect.** The Firebase service
account key is not set on Railway; locally it is still the example placeholder.
The app registers tokens correctly, the send path exists, and the code detects
its own misconfiguration — it simply has no key.

Generating that key is a step in the Firebase console, which no automated
process can do. `docs/workflow/PUSH-NOTIFICATIONS.md` documents it. A fix is in
progress.

**Until then this row can only honestly read 0.**

---

## Conclusion

**Objective 5 is not met as written.**

The event-driven half works well: status transitions are governed, 56 of 57
illegal transitions refused with the one exception being a stale test, and
in-app notifications are created, routed to the right person, and readable.

The multi-channel half does not. Of the three channels claimed, **one works**.
Push has never delivered a single message despite 38 enrolled devices, blocked
on a credential. SMS does not exist in any form.

**Two actions, and one is not an engineering task.**

Set the Firebase key so push can be tested at all. Then decide whether to build
SMS or restate the objective — that is a scope decision for the team, not
something testing can settle.
