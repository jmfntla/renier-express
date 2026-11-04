# Member booking edits: per-leg reschedule and contact changes

Status: in progress. Branch `feature/member-booking-edits`, from `origin/main` at `27c1fc9`.

## What the owner asked for

1. A member reschedules the pickup date and the delivery date separately.
2. Each date can move only until that leg is batched.
3. A member can edit the name and mobile number of the person the rider meets,
   at the pickup and at the delivery. No other booking detail becomes editable.

## Decisions

| Question | Decision | Source |
|---|---|---|
| What locks a leg? | The stop sits on a **confirmed** batch. A draft does not lock it. | Owner |
| When do contact details lock? | Same moment as that leg's date. | Owner |
| A failed delivery still has a batch id. Is it locked? | No. The attempt is over, and the home screen sends the member here to rebook it. | Plan |
| Do admins follow the same lock? | Yes. An admin who needs to override unconfirms the batch or moves the stop. | Plan |
| Old APKs still send `newDate`. | Keep it working, under the new locks. | Plan |
| Status-history row when the status does not change? | None. The timeline renders one row per status, so a repeat would read as a second "Assigned". | Plan |

## The rule: one lock per leg

`getLegEditability(order, pickupStop, deliveryStop, batches)` is the only place
this is decided. Reschedule, contact edits and the booking response all call it.

Both legs are locked with reason `closed` when the status is `order_placed`,
`delivered`, `cancelled`, `returned_to_sender` or `rescheduled`.

Otherwise:

| Leg | Locked when | Reason |
|---|---|---|
| Pickup | stop is completed, or status is `out_for_pickup` or any `POST_PICKUP_STATUSES` | `completed` |
| Pickup | stop is on a confirmed batch | `batched` |
| Delivery | stop is completed, or status is `out_for_delivery` | `completed` |
| Delivery | stop is on a confirmed batch and status is not `failed_attempt` | `batched` |

`completed` is checked before `batched`. A `batchId` whose batch no longer exists
counts as not confirmed.

Delivery therefore stays movable through `out_for_pickup`, `picked_up`,
`in_transit` and `arrived_at_hub`. Today those statuses reject every reschedule.

## Bug this also fixes

Today a delivery-only reschedule of an `assigned` order leaves the pickup on its
confirmed batch but walks the order to `confirmed`. The rider's
`assigned -> out_for_pickup` step then has no legal edge. Status must only be
reset when the order no longer has a stop on a confirmed batch (see below).

## API contract

### `PATCH /bookings/:id/reschedule` (member, admin)

Body: `{ pickupDate?, deliveryDate?, newDate? }`, all optional ISO dates.

- Exactly one form: `newDate` alone, or `pickupDate` and/or `deliveryDate`.
  Mixing them, or sending nothing, is a 400.
- `newDate` is the legacy form. It keeps `rescheduleBooking(user, id, newDate)`
  and its behaviour of pulling an unlocked pickup back to the new delivery date.
  If the pickup is locked and the delivery would land before it, 400.
- The new form never moves a leg the caller did not name, with one exception
  shared with the legacy form: an unlocked pickup left on a past date moves to
  today, because batch generation matches the date exactly and would strand it.
- Naming a locked leg is a 400 that says which leg. Nothing is written.
- `pickupDate` obeys the same earliest-bookable and cutoff rule as a new booking,
  including the simulation exemption. Extract it from `validateBookingDates`.
- Final delivery date must be on or after final pickup date, and not in the past.
- A request that changes no date is a 400.
- Capacity is checked only if the delivery date changes, and through
  `reserveCapacity` inside `unitOfWork.run`, so two members cannot both take the
  last slot. All writes share that one transaction. Notify after it commits.

Only a leg whose date this request changes is touched, judged against the order's
date and not the stop's. Those stops are detached from any draft batch, and that batch's
`stopCount` and `isRouteOptimized` are refreshed, as today. A stop whose date does
not change is not touched.

Status afterwards:

- `failed_attempt`: `rescheduled` then `confirmed`, as today, and reset
  `failedAttemptCount`.
- `confirmed`, `batched` or `assigned` with no open stop left on a confirmed
  batch: `rescheduled` then `confirmed`, as today. A completed stop does not
  count, or a delivery-phase order would sit at `batched`, which is never batched.
- Anything else: status unchanged, no history row.

### `PATCH /bookings/:id/contacts` (member, admin)

Body: `{ pickupContactName?, pickupContactNumber?, deliveryContactName?, deliveryContactNumber? }`.

- Validators match `recipientName` and `recipientContact` in `CreateBookingDto`.
- Members only reach their own bookings; another member's id is a 404.
- At least one field. A locked leg named in the body is a 400 and nothing is written.
- A body that changes nothing is a 400.
- Pickup writes `contactName` / `contactNumber` on the pickup stop.
- Delivery writes the delivery stop **and** `recipientName` / `recipientContact`
  on the order, in one `unitOfWork.run`. Riders read both copies.
- The caller's profile is never touched.
- If an admin edits someone else's booking, its owner gets a notification.
- Returns `getBooking`.

### `GET /bookings/:id`

Adds `editability`:

```json
{ "pickup":   { "locked": true,  "reason": "batched" },
  "delivery": { "locked": false, "reason": null } }
```

## Mobile

- The client never re-derives the lock. It reads `editability`, and a missing
  value means locked, so a new APK on an old API offers nothing that will fail.
- `Reschedule` button shows when either leg is unlocked. It opens a sheet with a
  row per leg. A locked row shows the date and why it cannot change.
- `Edit contact details` button shows on the same condition, and opens a form
  with both legs. A locked leg is read-only with the same reason.
- Delete `_canReschedule`, `_pickupHasHappened` and `_projectedPickupDate`.
- After saving, report what the server returned, not what was requested.
- Member wording never says "batch". Locked text: "A rider is already scheduled
  for this pickup, so it can't be changed." (and the delivery equivalent), and
  "This pickup is already done." / "This delivery is already done."
- Name and mobile fields use the existing `Validators` and `InputFormatters`.

## Acceptance

Backend, each with a test:

1. Neither leg on a batch: both dates move in one request.
2. Pickup on a confirmed batch: moving the pickup is a 400; moving the delivery
   succeeds, the status stays, and the pickup keeps its batch and sequence.
3. Delivery on a confirmed batch: moving the delivery is a 400.
4. Pickup on a draft batch: the pickup moves and leaves the draft, which is refreshed.
5. `picked_up`, `in_transit`, `arrived_at_hub`: delivery moves, status unchanged.
6. `failed_attempt` with a batch id: delivery moves.
7. Delivery before a locked pickup: 400 on both forms.
8. Pickup-only move onto a full delivery date's day succeeds, as capacity is untouched.
9. Pickup earlier than the earliest bookable date: 400.
10. `delivered`, `cancelled`: every edit is a 400.
11. Contact edit: pickup changes the stop only; delivery changes the stop and the
    order; a locked leg writes nothing, including the unlocked half of the body.
12. Another member's booking is a 404 on both endpoints.
13. A rider can complete the pickup after a delivery-only reschedule of an
    `assigned` order (the bug above).
14. A Postgres spec covers 2 and 11, since memory mode cannot catch a dropped write.

`leaves an unmoved pickup stop attached to its batch` puts both stops on a
confirmed batch and expects the delivery to move, which is what the owner has now
ruled out. It is the one existing test that may be rewritten.

Mobile, each with a widget test:

15. Both legs unlocked, one locked, both locked: right buttons and rows.
16. Saving sends only the legs that changed.
17. Contact form rejects a bad number and sends only changed fields.
18. Missing `editability` offers neither action.
19. A rider's route and stop screens show the edited contact (checked on staging).

## Rollout

Deploy the backend first. Old APKs keep working through `newDate`. Then ship the
APK. No migration: every column already exists.

## Status

- [x] Backend slice (acceptance 1 to 14)
- [x] Mobile slice (acceptance 15 to 18)
- [x] Business rules doc updated (section 13.3)
- [ ] Staging and device check, including acceptance 19. Needs the backend deployed.
