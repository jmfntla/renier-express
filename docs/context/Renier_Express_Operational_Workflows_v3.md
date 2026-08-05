# Renier Express - Operational Workflows

**Project:** Renier Express  
**Date:** May 7, 2026  
**Version:** 4.0  
**Purpose:** Current operational behavior as implemented in the codebase.

---

## 1. Scope

This document describes the current implemented workflows for:

- admin
- member
- rider

It intentionally removes older buyer/public-web assumptions.

If this document conflicts with older design files, trust this document. If it conflicts with the code, trust the code.

---

## 2. Role Model

### 2.1 Admin

The admin currently uses the Flutter mobile app to:

- review pending members
- approve, reject, suspend, or reactivate members
- generate invite codes
- review bookings
- generate draft batches
- assign riders and confirm batches
- edit draft batches
- view dashboard stats and rider/member/order management screens

### 2.2 Member

Members currently use the mobile app to:

- register with DCPH ID upload or invite code
- log in
- create standard bookings
- request intraday bookings
- view their bookings
- open booking detail
- cancel eligible bookings
- manage local saved addresses
- read notifications

### 2.3 Rider

Riders currently use the mobile app to:

- view assigned route/batches
- continue delivery flow
- update statuses
- submit proof of delivery
- accept or decline intraday insertion requests
- read notifications
- view delivery history and earnings

---

## 3. Member Registration And Access

### 3.1 Registration

Current registration rules:

1. User fills out full name, email, contact number, and password.
2. User must provide one verification path:
   - upload DCPH ID photo, or
   - enter a valid admin invite code
3. Backend validates input.
4. Standard registration creates a `pending` member profile and notifies the admin.
5. Invite-code registration creates an `approved` member immediately.

### 3.2 Login

Current login behavior:

- all roles use the same email/password login flow
- in memory mode, backend validates against seeded profile passwords
- in Supabase mode, backend signs in through Supabase Auth and returns Supabase session tokens

### 3.3 Routing After Auth

Current mobile routing contract:

- unauthenticated -> login
- suspended -> suspended account screen
- rejected -> rejected account screen
- pending member -> member shell with pending approval screen
- approved admin -> admin shell
- approved rider -> rider shell
- approved member -> member shell

---

## 4. Standard Booking Workflow

### 4.1 Member Creates A Booking

Current implemented flow:

1. Member opens the booking screen.
2. Member enters pickup and dropoff addresses with coordinates.
3. Member enters recipient name, recipient contact, item description, and optional time window.
4. Member selects pickup and delivery dates.
5. Mobile calls `GET /ai/capacity/:date` for the selected delivery date.
6. Backend checks current delivery count for that date against `daily_capacity_limit`.
7. If capacity is available, member submits booking.
8. Backend:
   - validates approved-member status
   - validates pickup/delivery date order
   - assigns nearest hub from dropoff coordinates
   - generates a reference code
   - creates the order
   - creates one pickup stop and one delivery stop
   - records order-status history
   - seeds AI training data
   - notifies admin and member
9. The order transitions to `confirmed`.

### 4.2 Booking Detail

Current member booking detail shows:

- summary information
- status history
- POD section when available
- tracking card only while status is `out_for_delivery`

### 4.3 Booking Cancellation

Current cancellation rules:

- members can cancel only while the order is still `order_placed` or `confirmed`
- once batched or beyond, cancellation is rejected

---

## 5. Intraday / Same-Day Workflow

### 5.1 Request Creation

Current implemented flow:

1. Member chooses the same-day request path in the booking screen.
2. Mobile submits `POST /bookings/intraday`.
3. Backend looks for the nearest available rider with a latest stored location within 15 km.
4. If none is found, backend rejects the request and the member must use the normal future-date booking path.
5. If a rider is found, backend creates an order in `order_placed` state and notifies the rider.

### 5.2 Rider Accept

Current accept flow:

1. Rider accepts from the rider home screen notification/banner flow.
2. Backend verifies the rider owns the target batch.
3. Backend creates same-day pickup and delivery stops attached to the batch.
4. Backend confirms the order.
5. Backend increments batch stop count and re-runs route optimization.
6. Sender is notified that the pickup was accepted.

### 5.3 Rider Decline

Current decline flow:

1. Rider submits a decline reason.
2. Backend moves pickup and delivery dates to tomorrow.
3. Backend transitions the order to `confirmed`.
4. Sender is notified of rescheduling.
5. Admin is notified that the rider declined the insertion.

### 5.4 Current Limitations

Not yet implemented in code:

- server-side 10-minute timeout auto-decline
- explicit route-delay simulation using a 30-minute threshold

---

## 6. Batch Generation Workflow

### 6.1 Draft Batch Generation

Current admin flow:

1. Admin selects a date from the batch-generation flow.
2. Backend clears existing draft batches for that date.
3. Backend gathers eligible unbatched stops for that date.
4. Stops are grouped per hub.
5. Python `cluster.py` is run for each hub with configured DBSCAN parameters.
6. If Python clustering fails, JS fallback clustering is used.
7. Noise stops are merged into nearby clusters when possible.
8. Rider auto-assignment scores clusters against rider coverage areas and current workload.
9. Batch plans are packed against `max_stops_per_batch`.
10. Draft batches are created and stops are attached.
11. Draft route previews are seeded through route planning.
12. Orders with newly batched stops transition to `batched`.

### 6.2 Admin Draft Editing

Current admin edit actions on draft batches:

- assign rider
- confirm batch
- optimize route
- add eligible unbatched stops
- remove a stop back to the unassigned pool
- move a stop to another draft batch
- split a draft batch
- merge draft batches from the same date and hub
- delete a draft batch
- drag-reorder stop sequence locally in the batch editor and persist sequence changes through stop moves/updates

### 6.3 Batch Confirmation

Current confirmation behavior:

- batch must have an assigned rider before confirmation
- eligible orders in `batched` or `arrived_at_hub` are transitioned to `assigned`
- rider is notified
- related members are notified that the order is assigned to a batch

---

## 7. Rider Route Workflow

### 7.1 Route Retrieval

Current rider route flow:

1. Rider opens home or route screen.
2. Mobile calls `GET /rider/route/today`.
3. Backend returns today's rider batches with ordered stops and batch metadata.
4. Mobile shows:
   - route summary
   - route preview map
   - ordered stop cards

### 7.2 Route Optimization

Current backend route behavior:

- Python `optimize.py` is preferred
- JS fallback is used if Python optimization fails
- pickup-before-delivery precedence is enforced
- distance and duration are recalculated and stored on the batch

### 7.3 Current Limitation

The rider app does **not** currently implement a separate backend route-reorder endpoint. Rider route viewing is implemented, but rider-side manual reorder persistence is not a current backend contract.

---

## 8. Status Workflow

### 8.1 Canonical Statuses

Current statuses:

- `order_placed`
- `confirmed`
- `batched`
- `assigned`
- `picked_up`
- `in_transit`
- `arrived_at_hub`
- `out_for_delivery`
- `delivered`
- `failed_attempt`
- `rescheduled`
- `returned_to_sender`
- `cancelled`

### 8.2 Current Status Rules

- transition validation is enforced centrally
- `picked_up` auto-advances to `in_transit`
- `rescheduled` moves the delivery stop to the next day and sets `isPriority=true`
- setting `out_for_delivery` can affect all delivery orders in the same batch
- notifications are created for sender and, for escalation statuses, for admin

The current code does **not** automatically force `returned_to_sender` on the third failed attempt. The status model supports that destination, but the hard auto-return rule is not implemented as a dedicated automatic transition.

---

## 9. Proof Of Delivery Workflow

### 9.1 Rider Submission

Current POD flow:

1. Rider opens POD screen for an `out_for_delivery` order.
2. Mobile captures:
   - JPEG photo
   - PNG signature
   - payment status
   - optional remarks
   - current location when available
3. Mobile uploads files through backend upload endpoints.
4. Mobile submits `POST /orders/:id/pod` with storage object paths.
5. Backend:
   - verifies rider profile and order state
   - creates POD if missing
   - marks the delivery stop completed
   - transitions the order to `delivered`
   - stores payment status
   - records history
   - writes AI training data asynchronously
   - notifies member, optional recipient profile, and admin

### 9.2 Storage Requirement

Uploads require Supabase mode because the upload service proxies to Supabase Storage.

---

## 10. Notification Workflow

### 10.1 Backend Behavior

Current notification flow:

1. Business action happens.
2. Notification row is persisted.
3. Mobile lists notifications through `GET /notifications?limit&offset`, defaulting to 20 newest-first items.
4. Optional FCM send is attempted afterward if configured.

### 10.2 Mobile Behavior

Current mobile behavior:

- shows in-app notifications per role
- loads notifications in pages of 20 and exposes a load-more action when another page is likely available
- supports mark-one and mark-all-read
- supports swipe-to-delete for individual notifications
- supports clear-all with confirmation
- deep-links to relevant booking/batch/notifications destinations from push payloads

### 10.3 Current Limitation

FCM infrastructure is wired, but live push depends on real Firebase credentials and device-token registration in the active environment.

---

## 11. GPS And Tracking Workflow

### 11.1 Current Backend Pattern

The current backend GPS pattern is:

- rider POSTs location rows to `/gps/location`
- member fetches latest rider location from `/gps/rider/:riderId/latest`
- mobile also subscribes to `rider_locations` table changes through Supabase Realtime

### 11.2 Current Member Tracking Behavior

Tracking card appears only when:

- the viewer is allowed to see the booking
- the booking status is `out_for_delivery`
- an assigned rider id exists

### 11.3 Current Limitation

The current app does not yet provide continuous, explicit out-for-delivery GPS streaming from rider execution start through delivery completion. The present behavior is latest-location based rather than a full live-trip stream.

---

## 12. AI And Capacity Workflow

### 12.1 Capacity

Current implemented capacity behavior:

- `GET /ai/capacity/:date` is deterministic
- capacity comes from `daily_capacity_limit` in `AppStore system_config`
- used capacity is current order count for that delivery date
- there is no date-specific override CRUD in the current code

### 12.2 Forecast And ETA

Current backend AI surface:

- `GET /admin/ai/status`
- `POST /admin/ai/retrain`
- `GET /ai/forecast`
- `GET /ai/eta/:orderId`

Current important reality:

- backend training/retrain/forecast plumbing exists
- member detail currently does not render ETA from `/ai/eta/:orderId`
- admin home currently focuses on analytics cards, not a fully surfaced AI dashboard

---

## 13. What To Ignore From Older Workflow Docs

Do not use the following as current workflow truth:

- buyer/public-web flows
- SMS gateway assumptions
- WebSocket GPS gateway assumptions
- Prophet deciding booking-date availability
- date-specific capacity override admin flows
- rider-side route reorder persistence flows
- fully surfaced ETA card and forecast chart flows across current screens

This document is the operational baseline until the code changes again.
