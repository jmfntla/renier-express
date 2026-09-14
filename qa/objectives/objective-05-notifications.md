# Objective 5 — Status tracking and multi-channel notification

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-05.csv`](data/objective-05.csv)

> *To develop an event-driven delivery status tracking and multi-channel
> notification system covering in-app updates, push notifications, and SMS for
> administrator and recipient visibility.*

**Result: 67 of 68 (98.53%) at the API layer, plus 13 mobile results — PARTLY MET.**

> The evidence CSVs in `data/` still carry the previous run, where `RX-O5-TC-09`
> reported one "not run" row instead of the three results it now produces.
> Regenerate with `npm run export-evidence -- --run <run-id>` and rebuild the
> workbook once this lands.

This is the only objective where the remaining gap is in the product rather than
in the tests. **Three channels are claimed. Two are in the product; push has
never delivered.**

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O5-TC-01](#rx-o5-tc-01) | 57 | 56 | 1 | 98.25% | See below |
| [RX-O5-TC-03](#rx-o5-tc-03) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O5-TC-04](#rx-o5-tc-04) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O5-TC-05](#rx-o5-tc-05) | 1 | 1 | 0 | 100.00% | Pass |
| [RX-O5-TC-09](#rx-o5-tc-09) | 3 | 3 | 0 | 100.00% | Pass |
| [SMS deep link](#sms-deep-link) (mobile) | 13 | 13 | 0 | 100.00% | Pass |
| [Push delivery](#push-delivery) | — | — | — | — | **Not run** |

## Channel status

| Channel | State | Evidence |
|---|---|---|
| In-app | **Works** | TC-03, TC-04 |
| Push | **Never delivered anything** | Blocked on a missing credential |
| SMS | **Works, user-initiated** | Deep link: RX-O5-TC-09 + `sms_deep_link_test.dart`. The system does not send it |

---

## RX-O5-TC-01

**Illegal status transitions are rejected**

| | |
|---|---|
| Layer | API |
| Results | 57 |
| Writes data | No |
| Source | [`qa/src/cases/o5-notifications.ts:51`](../src/cases/o5-notifications.ts) |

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
| Source | [`qa/src/cases/o5-notifications.ts:102`](../src/cases/o5-notifications.ts) |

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
| Source | [`qa/src/cases/o5-notifications.ts:184`](../src/cases/o5-notifications.ts) |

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
| Source | [`qa/src/cases/o5-notifications.ts:261`](../src/cases/o5-notifications.ts) |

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

**An order detail carries the contact number the SMS deep link needs**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | No |
| Source | [`qa/src/cases/o5-notifications.ts:260`](../src/cases/o5-notifications.ts) |

**A correction to the record.** Until now this case called `needs(...)` so that
it reported "not run: no SMS transport exists" on every run, and this document
said the channel did not exist. That was wrong. It read SMS as necessarily
meaning a server calling a provider, and on that reading concluded the feature
was absent. The feature was specified as a deep link, and the deep link has been
in the app the whole time — untested, which is what made the mistake easy.

**What the feature is.** A rider taps **Message** on a pickup or delivery stop.
The handset's own messaging app opens, addressed to that stop's contact, with
the body already written: who the rider is, the parcel's reference code, the
address, and the peso amount to prepare when it is cash on delivery. The rider
presses send. The support screen uses the same link to open a message to
support.

**What it is not, stated plainly.** The system does not send SMS. There is no
provider, no gateway account, no credentials, and no server-side send path, and
none of that is claimed anywhere. The message leaves the rider's own number and
uses their own load. In the objective's terms, SMS is a channel the product
**offers** rather than one the system **dispatches** — so it counts toward
"multi-channel" and not toward "event-driven". If a panel asks whether the
system sends SMS, the answer is no, and this paragraph is the reason the
distinction is on the record rather than smoothed over.

**Why this case stayed in the API suite.** An API suite cannot exercise a
Flutter deep link, and a case that pretends otherwise is the same failure in a
new direction. The URI moved to the mobile layer, where it can actually be
asserted — see [SMS deep link](#sms-deep-link) below. What remained here is the
half the API genuinely owns: the rider's Message button is only offered when the
stop carries a contact number, and that number comes from the booking detail. If
the API stops returning it the feature disappears from the app silently, so it
is worth a check.

**How it works.** Reads the admin booking list, opens booking details until it
finds one whose pickup or delivery stop carries a contact number, then asserts
the detail exposes its stops, that a stop carries a non-empty contact number,
and that the number holds at least seven digits once punctuation is stripped.

**Result.** 3 of 3.

---

## SMS deep link

**The URI handed to the messaging app**

| | |
|---|---|
| Layer | Mobile (Flutter) |
| Results | 13 |
| Source | [`mobile/test/sms_deep_link_test.dart`](../../mobile/test/sms_deep_link_test.dart) |
| Run with | `cd mobile && flutter test test/sms_deep_link_test.dart` |

**What it proves.** That the handover to the messaging app is correct: the
`sms:` scheme, the right number, and a prefilled body that arrives as written.

**How it works.** `launchSms` was split so the URI it builds is a pure function
that can be asserted without a device, and the test additionally swaps in a
recording `UrlLauncherPlatform` to confirm that the URI reaching the plugin is
the same one. It covers a Philippine mobile number in both the `+63` and `0917`
forms, whitespace stripping, the absence of a query when there is no body, and a
body containing a comma, an ampersand and a newline. It also covers the message
text itself — that a pickup names the rider, parcel and address; that a delivery
names the sender; that a COD delivery states the peso amount and a prepaid one
says nothing about cash.

### The defect it found

The body was built with `Uri(queryParameters: {'body': body})`. That constructor
applies form encoding, which writes a space as `+`:

```
sms:+639171234567?body=Hi+Ana%2C+your+parcel+RX-0001...
```

An `sms:` URI is not a form. RFC 5724 readers take that `+` literally, so the
rider would have opened a compose box reading `Hi+Ana,+your+parcel+RX-0001` and
either sent it that way or retyped it. The body is percent-escaped now, so a
space is `%20` and the text round-trips unchanged. **This is exactly the failure
that goes unnoticed without a test: the scheme was never wrong, so the button
always "worked".**

### The silent failure it closed

`launchSms` wrapped its launch in `try { ... } catch (_) {}` and ignored the
boolean the launcher returns. On a handset with no app registered for `sms:`,
tapping Message did nothing at all — no error, no movement, nothing to report.
It now returns whether the app opened and the delivery screen shows a message
when it did not. `launchCall` and `launchEmail` still swallow failures the same
way; that is untouched here and worth the same treatment.

**Result.** 13 of 13.

---

## Push delivery

**Verified on a handset, not from a server**

| | |
|---|---|
| Layer | Device (ADB) |
| Source | [`qa/device/push-check.mjs`](../device/push-check.mjs) |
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

The multi-channel half is two-thirds there. Of the three channels claimed, in-app
and SMS are in the product and tested; **push has never delivered a single
message** despite 38 enrolled devices, blocked on an unset Firebase credential
rather than on anything in the code.

SMS needs its qualification carried into any summary rather than left here. It
is a deep link the rider sends by hand, so it is a channel the product offers
and not an event the system dispatches. The team's position is that this is what
the requirement meant, and on that reading the channel is delivered — but the
objective's own words are "event-driven ... multi-channel", and only in-app
satisfies both halves today. Saying so costs nothing and is much cheaper than
being asked.

**One action, and it is not really an engineering task.**

Set the Firebase key so push can be tested at all. That is a step in the
Firebase console, and it is the only thing standing between this objective and
being met.
