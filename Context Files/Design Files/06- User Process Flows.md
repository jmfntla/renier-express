# RENIER EXPRESS - USER PROCESS FLOWS
**Version:** 2.0  
**Status:** Current implementation baseline  
**Last Verified Against Code:** May 7, 2026

## 1. Purpose

This document replaces the older prototype flow file that mixed current behavior with planned or deprecated concepts.

Use this file for process truth when reviewing the current codebase. For deeper detail, cross-check:

- `Context Files/RenierExpress_Master_Context_v7.md`
- `Context Files/RenierExpress_Technical_Specification_v3.md`
- `Context Files/Renier_Express_Operational_Workflows_v3.md`
- `backend/src/modules/**`
- `mobile/lib/screens/**`

## 2. Active Roles

The current implementation supports exactly three active product roles:

- `admin`
- `member`
- `rider`

The current implementation does not include:

- a buyer role
- a guest/non-member tracking role
- a public tracking website
- a separate web dashboard frontend

## 3. Canonical Delivery Status Model

The runtime status model is:

1. `order_placed`
2. `confirmed`
3. `batched`
4. `assigned`
5. `picked_up`
6. `in_transit`
7. `at_hub`
8. `out_for_delivery`
9. `delivered`
10. `failed_attempt`
11. `rescheduled`
12. `returned_to_sender`
13. `cancelled`

Important implementation rules:

- `picked_up` auto-advances into `in_transit`
- `out_for_delivery` can be applied across delivery orders in the same batch
- `rescheduled` moves the delivery stop to the next day and marks it priority
- proof of delivery requires the order to already be `out_for_delivery`

Older prototype labels such as `Pickup Scheduled`, `Sorted`, `Nearby`, `Arrived`, and `POD Submitted` are not canonical runtime statuses.

## 4. Authentication And Approval Flows

### 4.1 Standard Member Registration

1. A new user opens the mobile app and submits the registration form.
2. The backend validates the payload and creates the auth/profile records.
3. Without a valid invite code, the new member is created in `pending` approval state.
4. The mobile app routes that user to the pending-approval experience until an admin changes approval status.

Current notes:

- the codebase supports DCPH-ID or invite-driven registration flows
- the user is not treated as approved immediately unless the invite path applies
- approval updates are surfaced through persisted notifications, with push when FCM/device token setup is active

### 4.2 Invite-Code Registration

1. An admin creates an invite link/code for a target user.
2. The invite code is one-time use and expires after the configured short TTL.
3. A registrant using that invite path is created as approved instead of pending.

### 4.3 Login And Role Routing

After successful login, the mobile shell routes as follows:

- unauthenticated -> login
- pending member -> pending approval
- approved admin -> admin home
- approved rider -> rider home
- approved member -> member home

## 5. Member Flows

### 5.1 Standard Booking Flow

1. A member opens the booking screen in the mobile app.
2. The member enters pickup address, dropoff address, recipient name/contact, delivery date, and item details.
3. The app can query `GET /ai/capacity/:date` to show remaining daily capacity.
4. On submit, the backend:
   - creates the order
   - creates pickup and delivery stops
   - generates the reference code
   - sets the initial status progression through `order_placed` to `confirmed`
   - assigns the nearest hub based on dropoff coordinates
   - writes AI training seed data for the booking
5. Notifications are created for the admin and booking member.

Current notes:

- booking-date capacity is rule-based through `daily_capacity_limit`
- this is not currently forecast-gated by Prophet
- recipient details are stored on the order, but that does not create a public tracking role

### 5.2 Same-Day / Intraday Booking Flow

1. A member can submit an intraday delivery request.
2. The backend checks for a nearby available rider using the latest stored rider locations and a 15 km proximity rule.
3. If a rider is found, the rider receives an intraday alert in the mobile app.
4. The rider can accept or decline.
5. On accept:
   - the order is attached to the rider's same-day batch
   - stops are inserted
   - route ordering is recalculated
6. On decline:
   - the order is rescheduled to the next day
   - member/admin notifications are written

Current notes:

- the codebase supports the accept and decline path
- the earlier prototype timeout/escalation story is not fully implemented
- the rider-facing alert copy in the mobile app mentions a 10-minute response window, but there is not a fully enforced auto-timeout workflow in the backend

### 5.3 Member Tracking Flow

1. A member opens an active booking from the home or history views.
2. The booking detail screen shows:
   - current order status
   - status history
   - booking details
   - proof-of-delivery details when available
3. While the order is `out_for_delivery`, the mobile app can show the latest rider location for the assigned rider.
4. The member can continue receiving notification updates for status changes.

Current notes:

- the codebase does not currently expose a public share-tracking link flow
- the member app does not currently surface an ETA card from `/ai/eta/:orderId`
- live tracking is latest-location based, not a backend WebSocket trip stream

## 6. Admin Flows

### 6.1 Pending Member Approval

1. An admin reviews pending users.
2. The admin approves or rejects the profile.
3. The backend updates approval state and writes member notifications.

### 6.2 Batch Generation

1. An admin opens batch management for a target date.
2. The backend gathers eligible orders.
3. Clustering runs through the Python batch script, with a JavaScript fallback path if needed.
4. Draft batches are created with rider assignment heuristics based on area coverage and workload.
5. The admin reviews the draft output.

### 6.3 Batch Editing

The admin can currently:

- assign a rider to a draft batch
- confirm a draft batch
- split a draft batch
- merge draft batches
- move stops between draft batches
- remove stops from draft batches
- delete draft batches
- reorder draft stop sequence from the admin batch detail flow

Current note:

- the current reorder support is admin-side draft-batch sequencing, not a rider-side route reorder feature

### 6.4 Route Optimization

1. Route ordering uses the Python optimizer when available.
2. A JavaScript fallback is used if the Python subprocess path fails.
3. Pickup-before-delivery precedence is enforced for the same order.

## 7. Rider Flows

### 7.1 Daily Batch Execution

1. A rider logs in and opens the rider home flow.
2. The rider reviews assigned work and active route details.
3. As the route progresses, the rider updates order or stop states through the allowed transitions.

### 7.2 Intraday Insertion Response

1. A rider receives the intraday request alert.
2. The rider accepts or declines from the rider home experience.
3. Accepting inserts the additional order into the same-day work.
4. Declining reschedules the order to the next day.

### 7.3 Proof Of Delivery

1. The rider reaches the final delivery step.
2. The rider uploads the required delivery evidence.
3. The backend validates that the order is already `out_for_delivery`.
4. POD is stored and the order is marked `delivered`.
5. AI training data is written asynchronously.
6. Notifications are written for the sender and, if applicable, a registered recipient profile.

Current notes:

- POD requires image/signature path fields
- the current recipient notification path only applies if `recipientId` is a registered profile in the system

## 8. Exception Flows

### 8.1 Failed Attempt

When a rider or admin marks an order `failed_attempt`:

- the status history is updated
- the sender is notified
- an admin notification is also written when the acting user is not that admin

### 8.2 Reschedule

When an order is marked `rescheduled`:

- the delivery stop is moved to the next day
- the stop is marked priority for follow-up work
- notifications are written through the standard status path

### 8.3 Returned To Sender

The runtime status exists and can be applied through the status service, but the older prototype rule that automatically returns to sender after a third failed attempt is not explicitly implemented in the current code.

### 8.4 Cancellation

`cancelled` is part of the canonical status model. Any UX language that implies a broader public cancellation workflow should be treated as prototype-only unless confirmed in the code currently being shipped.

## 9. Notifications And Live Data

### 9.1 Notifications

The current notification stack is:

- persisted in-app notifications for supported events
- optional push delivery through FCM when credentials and device tokens are configured

The current implementation does not provide a guaranteed SMS or email notification pipeline for the flows described in older prototypes.

### 9.2 Rider Location Data

The current rider-location path is:

1. Rider app posts location through REST.
2. Backend stores latest rider location data.
3. Mobile clients can read the latest known rider location.
4. Supabase realtime subscriptions are used on the mobile side for table-change updates when available.

Current notes:

- there is no backend Nest WebSocket or Socket.IO gateway for GPS
- this is not a full public live-map flow

## 10. AI-Related Flows

### 10.1 Capacity

- `GET /ai/capacity/:date` is active
- it is rule-based
- it uses `daily_capacity_limit`

### 10.2 ETA

- `GET /ai/eta/:orderId` exists
- it falls back to a default delivery-window value unless XGBoost is enabled
- the current member booking detail UI does not prominently surface this ETA response

### 10.3 Forecast And Model Status

- forecast, retrain, and status endpoints exist
- the admin UI currently focuses on operational analytics rather than a fully surfaced dedicated AI dashboard

## 11. Explicitly Deprecated Prototype Assumptions

Do not use the older version of this file as proof that the current product includes:

- buyer or guest roles
- public tracking URLs
- buyer SMS campaigns
- `Nearby` as a canonical runtime status
- backend WebSocket GPS streaming
- Prophet directly deciding booking-date eligibility
- a rider-side route reorder API
- a fully surfaced ETA card or full AI dashboard already present in the current mobile admin/member UI

## 12. Practical Source-Of-Truth Rule

When this document conflicts with implementation detail, prefer:

1. backend controller and service behavior
2. repository-backed persistence behavior
3. current mobile screen behavior
4. this markdown file

This file should now be treated as the current process reference for the codebase rather than a future-state storyboard.
