# Renier Express — 50% System Plan (Capstone 1 Deliverable)

**Authority:** This document is derived from `RenierExpress_Master_Context_v7.md` (Section 8),
`RenierExpress_Technical_Specification_v3.md`, and the four role design files. Where this
document conflicts with any other source, defer to the Master Context.

**Defense date:** May 10, 2026  
**Development window:** April 21 – May 4, 2026  
**Branch:** `main`

---

## 0. Legend

| Symbol | Meaning |
|--------|---------|
| DONE | Implemented and verified working |
| PARTIAL | Exists but incomplete or broken |
| TODO | Not yet started |

---

## 1. What "50%" Means for This Project

Section 8 of the Master Context defines the Capstone 1 deliverable as a **50% working system**
with 17 must-have items. The panel evaluates a demonstrable system with core functionality. All
17 items below must be present, working, and demonstrable on May 10, 2026.

**Not included at 50%:**
- Automated retraining pipeline (manual endpoint only)
- Full Hive offline caching (route display only)
- Admin batch editor drag-to-reorder 
- Export to CSV

---

## 2. Current Build Status

| # | Requirement | Status |
|---|-------------|--------|
| 1 | Auth: DCPH ID upload + invite link | PARTIAL |
| 2 | Admin approval queue | DONE |
| 3 | Member booking flow | DONE |
| 4 | DBSCAN clustering (location-primary) | PARTIAL — haversine-only, no scikit-learn |
| 5 | OR-Tools VRP route optimization | TODO — nearest-neighbor stub only |
| 6 | Rider assignment + route display | PARTIAL — display exists, no active-stop nav |
| 7 | 13-status delivery state machine | DONE |
| 8 | POD: photo + timestamp + e-signature | PARTIAL — broken submission |
| 9 | Real-time GPS tracking at Out for Delivery | TODO |
| 10 | FCM push notifications | TODO |
| 11 | Rider earnings display | TODO |
| 12 | Intra-day insertion with proximity check + rider approval | TODO |
| 13 | Admin analytics dashboard (basic) | TODO |
| 14 | Prophet demand forecasting + cold-start | TODO |
| 15 | XGBoost delivery time estimation + cold-start | TODO |
| 16 | Manual weekly retraining endpoint | TODO |
| 17 | Admin AI status dashboard | TODO |

---

## 3. Build Specifications and Test Criteria

Each item below contains: what to build, which files are involved, and how to verify it works.

---

### ITEM 1 — Auth: DCPH ID Upload + Invite Link

**Status:** PARTIAL

#### What to build

**DCPH ID photo upload at registration:**
- Member registration form includes an optional file picker for a DCPH ID photo.
- On submit, the photo is uploaded to the `dcph-ids` Supabase Storage bucket via
  `POST /upload/image` (bucket=`dcph-ids`) before the registration POST.
- The returned storage object path is sent as `dcph_id_photo_path` in the register payload.
- Backend stores the path in `profiles.dcph_id_photo_path`.
- Admin member detail screen generates a signed URL to display the ID photo during verification.

**Invite link generation (admin):**
- Admin can tap "Generate Invite Link" in the admin member management screen.
- `POST /admin/invites` creates an `invite_links` row with a unique token and 72-hour expiry.
- The generated link is displayed as a copyable string (deep link format:
  `renierexpress://register?token=<token>`).
- Admin copies the link and sends it via Facebook Messenger manually.
- When a user registers via the invite token (`POST /auth/register/invite/:token`), their
  `registration_status` is set to `approved` immediately — no admin review needed.

#### Files involved
- `mobile/lib/screens/auth/register_screen.dart` — add DCPH ID file picker
- `backend/src/modules/auth/auth.service.ts` — handle `dcph_id_photo_path`
- `backend/src/modules/user/user.controller.ts` — admin member detail, signed URL generation
- `mobile/lib/screens/admin/admin_home_screen.dart` — generate invite link button

#### How to test
1. Register a new account with a DCPH ID photo attached.
   - Expected: `profiles.dcph_id_photo_path` is populated in Supabase.
2. Admin views the pending member — DCPH ID photo loads (signed URL).
3. Admin generates an invite link — a copyable token string appears.
4. Register via the invite token URL.
   - Expected: user is immediately `approved`, can book without admin review.

---

### ITEM 2 — Admin Approval Queue

**Status:** DONE

#### Verification checklist
- Pending member appears in admin list with amber status.
- Admin can approve: member status changes to `approved`, member can now book.
- Admin can reject: registration record removed, no notification sent to user.
- FCM notification fires to admin on new registration (see Item 10 for FCM; in-app
  notification record must exist regardless of FCM status).

---

### ITEM 3 — Member Booking Flow

**Status:** DONE

#### Verification checklist
- Approved member can submit a booking with pickup address, dropoff address (via Places
  autocomplete or map pin), recipient name, recipient contact, pickup date (tomorrow minimum),
  preferred delivery date, time window preference, and item description.
- Booking creates: one `orders` row + one pickup `stops` row + one delivery `stops` row +
  one `order_status_history` entry for `confirmed`.
- Capacity check blocks booking on dates that exceed the daily limit.
- Reference code is generated in `RE-YYYYMMDD-NNNN` format.
- Pending member (not yet approved) cannot reach the booking form.

---

### ITEM 4 — DBSCAN Clustering (Location-Primary)

**Status:** PARTIAL

#### What to build

Replace the current haversine-only cluster logic in `backend/python/cluster.py` with proper
**scikit-learn DBSCAN**. The current implementation uses manual distance math and does not use
scikit-learn.

**Clustering rules (from Master Context Section 4.1):**
- Primary qualifier: geographic location (lat/lng of delivery stop).
- Secondary qualifiers: time window preference, delivery count per batch.
- Each batch must have between `system_config.min_stops_per_batch` (default 2) and
  `system_config.max_stops_per_batch` (default 25) stops.
- Single-stop batches are not permitted.
- Outlier stops (DBSCAN noise, label = -1) are folded into the nearest appropriate batch or
  flagged for manual admin assignment.
- Hub pre-filter: Bulacan-hub orders and Makati-hub orders are clustered separately.

**Input JSON (from NestJS BatchService):**
```json
{
  "stops": [
    { "id": "uuid", "lat": 14.5995, "lng": 120.9842, "hub": "bulacan" }
  ],
  "eps_km": 3.0,
  "min_samples": 2,
  "min_stops_per_batch": 2,
  "max_stops_per_batch": 25
}
```

**Output JSON (to NestJS BatchService):**
```json
{
  "clusters": [
    { "label": 0, "stop_ids": ["uuid1", "uuid2"] },
    { "label": 1, "stop_ids": ["uuid3", "uuid4", "uuid5"] },
    { "label": -1, "stop_ids": ["uuid6"] }
  ]
}
```

#### Files involved
- `backend/python/cluster.py` — rewrite to use `sklearn.cluster.DBSCAN`
- `backend/python/requirements.txt` — ensure `scikit-learn` is listed
- `backend/src/modules/batch/batch.service.ts` — verify it handles the noise label `-1`

#### How to test
1. Seed at least 10 delivery stops spread across two geographic clusters plus 1 outlier.
2. Call `POST /admin/batches/generate` with those stops.
3. Expected: two batches created from the two clusters, one noise stop flagged separately.
4. Verify `batches` table has rows with correct `cluster_label` values.
5. Verify noise stop has `batch_id = null` or is placed in a flagged MISC batch.
6. Run `backend/src/modules/batch/batch.service.spec.ts` — all tests must pass.

---

### ITEM 5 — OR-Tools VRP Route Optimization

**Status:** TODO

#### What to build

Replace `backend/python/optimize.py` nearest-neighbor stub with a real **Google OR-Tools**
VRP solver.

**Routing constraints:**
- Route starts and ends at the assigned hub coordinates.
- Minimize total distance.
- Each stop is visited exactly once.
- Time windows are soft constraints only (not enforced, surfaced as warnings).
- Distance matrix: use haversine distance via `backend/python/utils/distance.py`
  (Google Routes API distance matrix is a future upgrade; haversine is acceptable for Capstone 1).

**Input JSON (from NestJS RouteService):**
```json
{
  "hub": { "lat": 14.7969, "lng": 120.8787 },
  "stops": [
    { "id": "uuid", "lat": 14.5995, "lng": 120.9842 }
  ],
  "distance_matrix": [[0, 12.3], [12.3, 0]]
}
```

**Output JSON (to NestJS RouteService):**
```json
{
  "ordered_stop_ids": ["uuid2", "uuid1"],
  "total_distance_km": 24.6,
  "estimated_duration_hours": 1.5
}
```

**NestJS RouteService must:**
- Update `stops.route_sequence_index` for each stop in the batch.
- Set `batches.is_route_optimized = true`.
- Store `total_distance_km` and `estimated_duration_hours` for display on the route screen.

#### Files involved
- `backend/python/optimize.py` — rewrite with `ortools.constraint_solver`
- `backend/python/utils/distance.py` — haversine distance matrix builder
- `backend/python/requirements.txt` — ensure `ortools` is listed
- `backend/src/modules/route/route.service.ts` — call optimize.py, write results to stops
- `backend/src/modules/route/route.controller.ts` — `POST /admin/routes/optimize/:batchId`

#### How to test
1. Create a batch with at least 5 confirmed delivery stops.
2. Call `POST /admin/routes/optimize/:batchId`.
3. Expected: `stops.route_sequence_index` values are set (0, 1, 2…), `batches.is_route_optimized = true`.
4. Verify the route starts and ends at the hub by checking that index 0 is geographically
   near the hub.
5. Run `backend/src/modules/route/` unit tests.

---

### ITEM 6 — Rider Assignment + Route Display

**Status:** PARTIAL

#### What to build

**Admin side — rider assignment:**
- Admin batch detail screen shows a rider assignment dropdown.
- `PATCH /admin/batches/:id` with `{ assigned_rider_id }` updates the batch.
- After assignment, batch status becomes `assigned` and the assigned rider receives an FCM
  push notification (and an in-app notification record regardless of FCM).

**Rider side — "Continue Delivery" navigation:**
- Rider home screen "Continue Route" button must navigate directly to the active delivery
  stop, not to the batch/stops list root.
- Active stop selection logic:
  1. Find today's batch(es) assigned to the authenticated rider.
  2. Within those batches, find the first stop with status `out_for_delivery`.
  3. If no `out_for_delivery` stop, find the first incomplete stop (not `delivered`,
     not `failed_attempt`).
  4. Navigate directly to the Delivery Execution screen for that stop.
- Route view must display numbered stop markers in `route_sequence_index` order on the
  Google Maps widget.
- Completed stops show teal checkmark markers; current stop shows pulsing red marker.

#### Files involved
- `mobile/lib/screens/rider/rider_home_screen.dart` — fix "Continue Route" navigation
- `mobile/lib/screens/rider/rider_route_screen.dart` — ordered stop list, map markers
- `backend/src/modules/batch/batch.controller.ts` — PATCH assign rider
- `backend/src/modules/route/route.controller.ts` — `GET /rider/route/today`

#### How to test
1. Run `npm run seed:active-delivery` to create a seeded active delivery.
2. Log in as `rider@renierexpress.local`.
3. Tap "Continue Route" from the home screen.
   - Expected: navigates directly to the Delivery Execution screen for the active stop,
     not to a list.
4. Verify stop cards are ordered by `route_sequence_index`.
5. Mark a stop as delivered. Expected: stop card shows teal completed state.

---

### ITEM 7 — 13-Status Delivery State Machine

**Status:** DONE

#### Valid transitions (for reference)
```
order_placed      → confirmed
confirmed         → batched | cancelled
batched           → assigned | confirmed (if removed from batch)
assigned          → picked_up
picked_up         → in_transit
in_transit        → arrived_at_hub | out_for_delivery
arrived_at_hub    → out_for_delivery
out_for_delivery  → delivered | failed_attempt
failed_attempt    → rescheduled (if count < 3) | returned_to_sender (if count == 3)
rescheduled       → out_for_delivery
delivered         → (terminal)
returned_to_sender → (terminal)
cancelled         → (terminal)
```

#### Verification checklist
- Invalid transitions return HTTP 422 with a clear error message.
- `order_status_history` records every transition with `changed_by`, `from_status`,
  `to_status`, and timestamp.
- After 3 `failed_attempt` transitions, `orders.current_status` auto-transitions to
  `returned_to_sender` and `failed_attempt_count` equals 3.
- Run `backend/src/modules/status/status.service.spec.ts`.

---

### ITEM 8 — Proof of Delivery: Photo + Timestamp + E-Signature

**Status:** PARTIAL (broken submission)

#### What to build

**Promote POD from modal to a dedicated screen.**

New file: `mobile/lib/screens/rider/delivery_pod_screen.dart`

**Screen sections (per rider design doc Section 6):**

1. **Camera section:** Full-width camera viewfinder using `image_picker` or `camera` package.
   Rear camera default. Large circular capture button. After capture, show photo preview with
   "Retake" option. Photo is required — submit button is disabled until a photo is captured.

2. **E-signature section:** Full-width signature canvas using `signature` package.
   Rider hands phone to recipient to sign. "Clear" button to reset. Signature is required.

3. **Details form:**
   - "Received By" text input (optional)
   - Rider remarks textarea (required, min 5 chars, max 200 chars)
   - Payment status toggle: "Paid" / "Unpaid" (required)
   - Auto-captured metadata displayed read-only: GPS coordinates, device timestamp

4. **Submit button:** "Complete Delivery" (disabled until photo + signature + remarks filled)

**Submission sequence (critical — must execute in this order):**
1. `POST /upload/image` with photo file, `bucket=pod-photos`, `orderId`, `stopId`
   → returns `photo_path`
2. `POST /upload/signature` with signature PNG, `bucket=signatures`, `orderId`, `stopId`
   → returns `signature_path`
3. `POST /orders/:id/pod` with:
   ```json
   {
     "stop_id": "uuid",
     "rider_id": "uuid",
     "photo_path": "pod-photos/...",
     "signature_path": "signatures/...",
     "remarks": "Paid - Cash",
     "payment_status": "paid",
     "captured_at": "2026-04-29T14:30:00Z",
     "latitude": 14.5995,
     "longitude": 120.9842
   }
   ```
4. Backend transitions order status to `delivered`.
5. In-app notification created for member (and FCM push if configured).

**Observable states during submission:**
- Loading: full-screen loading overlay with "Uploading proof of delivery..."
- On step failure: show specific error (e.g., "Photo upload failed. Tap to retry.")
- On success: navigate back to route screen, stop card shows teal completed state with
  "Delivered at [time]"

**Backend `pod.service.ts` must:**
- Verify the order exists and is in `out_for_delivery` status before accepting.
- Create the `proof_of_delivery` row.
- Transition `orders.current_status` to `delivered`.
- Write to `order_status_history`.
- Write to `ai_training_data` with delivery duration (time from `out_for_delivery` to `delivered`).

#### Files involved
- `mobile/lib/screens/rider/delivery_pod_screen.dart` — NEW dedicated screen
- `mobile/lib/screens/rider/rider_route_screen.dart` — remove modal, navigate to POD screen
- `mobile/lib/services/upload_service.dart` — verify multipart upload, add error propagation
- `mobile/lib/services/backend_repository.dart` — `submitPod()` must surface errors
- `mobile/lib/services/api_client.dart` — check `postMultipart` error handling
- `backend/src/modules/pod/pod.service.ts` — verify full submission logic

#### How to test
1. Seed an active delivery (`npm run seed:active-delivery`).
2. Log in as rider, navigate to the active delivery stop.
3. Tap "Capture POD & Complete".
   - Expected: opens `DeliveryPodScreen`, not a modal.
4. Take a photo. Expected: photo preview appears.
5. Draw a signature. Expected: signature canvas shows ink.
6. Fill remarks, select payment status.
7. Tap "Complete Delivery".
   - Expected: loading overlay appears.
   - Expected: `proof_of_delivery` row created in Supabase.
   - Expected: `orders.current_status` = `delivered`.
   - Expected: route screen shows stop as teal/completed.
8. Verify two Storage objects exist: one in `pod-photos`, one in `signatures`.
9. Test error path: disconnect internet before submit.
   - Expected: error message appears, not a silent failure.
10. Run `backend/src/modules/pod/pod.service.spec.ts`.

---

### ITEM 9 — Real-Time GPS Tracking at Out for Delivery

**Status:** TODO

#### What to build

GPS tracking is active only while an order is in `out_for_delivery` status. It is visible to
the admin and to the member who placed that specific order. Tracking deactivates when the
order reaches `delivered` or `failed_attempt`.

**Rider side:**
- When a stop is marked `out_for_delivery`, the rider app begins transmitting GPS coordinates
  to the backend every 5 seconds using Flutter location services.
- GPS transmission: `POST /gps/location` with `{ rider_id, lat, lng, accuracy, heading, speed, recorded_at }`.
  This is a lightweight polling POST, not a WebSocket, to keep the implementation simple for
  Capstone 1.
- Transmission stops when the stop is marked `delivered` or `failed_attempt`.
- Rider sees a "GPS Active" indicator on the delivery execution screen while transmitting.

**Backend GPS module:**
- `POST /gps/location` — authenticated rider only. Inserts to `rider_locations`.
- `GET /gps/rider/:rider_id/latest` — authenticated admin or member only.
  Returns the latest `rider_locations` row for the given rider.
- Rider locations older than 7 days are pruned by a daily scheduled job or Supabase
  Edge Function (can be a manual endpoint for Capstone 1).

**Member side:**
- Order tracking screen shows a Google Maps widget when the order is `out_for_delivery`.
- Map polls `GET /gps/rider/:rider_id/latest` every 10 seconds.
- Blue motorcycle icon represents the rider's current location.
- Red pin represents the dropoff address.
- Member also sees the XGBoost ETA if the model is active, or the rule-based default
  delivery window (60 minutes) during cold-start.

**Admin side:**
- Admin order detail / batch detail map shows rider location for active deliveries.

#### Files involved
- `backend/src/modules/gps/gps.gateway.ts` — or simplify to REST endpoint for Capstone 1
- `backend/src/modules/gps/gps.service.ts` — insert and query `rider_locations`
- `mobile/lib/screens/rider/delivery_execution_screen.dart` — start/stop GPS transmission
- `mobile/lib/screens/member/booking_detail_screen.dart` — map + polling at out_for_delivery

#### How to test
1. Set an order to `out_for_delivery`.
2. Rider app should begin POSTing location records.
   - Verify `rider_locations` rows appear in Supabase.
3. Member booking detail screen shows a map with a moving blue icon.
4. Mark the order `delivered`.
   - Expected: GPS transmission stops, `rider_locations` inserts stop.
5. Confirm `rider_locations` is not visible to unauthenticated requests (RLS).

---

### ITEM 10 — FCM Push Notifications

**Status:** TODO

#### What to build

**Device token registration:**
- On app launch (post-login), Flutter requests FCM permission and registers the device token.
- `POST /notifications/device-token` with `{ token, platform }` upserts to `device_tokens`.

**Notification triggers and recipients:**

| Event | Recipient |
|-------|-----------|
| New member registration submitted | Admin |
| Member approved | Member |
| New booking created | Admin |
| Order batched and assigned to rider | Rider |
| Order out for delivery | Member |
| Delivery completed (delivered) | Member |
| Failed attempt | Member, Admin |
| Intra-day insertion request | Rider |
| Rider declines insertion | Admin |

**Implementation:**
- `notification.service.ts` must: (a) create a `notifications` table row, then (b) look up
  `device_tokens` for the recipient and call FCM via Firebase Admin SDK.
- FCM failure must not fail the primary business operation. Wrap FCM calls in try/catch.
  Log failures but do not throw.
- The `notifications` table row must always be created even if FCM fails, so in-app
  notifications work without push.

**In-app notification screen:**
- Pulls from `GET /notifications` — returns the authenticated user's notification rows,
  ordered by `created_at DESC`.
- "Mark as read" on tap: `PATCH /notifications/:id/read`.
- Admin notifications with `is_persistent_alert = true` show a re-alert badge until read.

#### Files involved
- `backend/src/modules/notification/notification.service.ts` — FCM + table write
- `backend/src/modules/notification/fcm.service.ts` — Firebase Admin SDK wrapper
- `mobile/lib/screens/common/notifications_screen.dart` — pull real data from API
- All status-changing services must call `notificationService.send(...)` at key events

#### How to test
1. Register a new member → admin receives in-app notification.
2. Admin approves member → member receives in-app notification.
3. Member creates booking → admin receives in-app notification.
4. Mark order `out_for_delivery` → member receives in-app notification.
5. Submit POD (delivered) → member receives in-app notification.
6. Verify `notifications` table rows exist for each event above.
7. Open the notification screen on the recipient device — notifications appear.
8. Tap a notification — it is marked as read (`is_read = true`).
9. For FCM: verify a push notification appears on device (requires real Firebase credentials
   and a physical device or Firebase test console).

---

### ITEM 11 — Rider Earnings Display

**Status:** TODO

#### What to build

Rider earnings screen shows:
- Total completed deliveries (all time and today).
- Total earnings calculated as: `completed_delivery_count × 50 PHP`.
- Breakdown by date (last 7 days).

**Backend:**
- `GET /rider/earnings` — authenticated rider only.
- Query: count `stops` where `type = 'delivery'`, `is_completed = true`,
  `batch_id` in batches assigned to this rider.
- Response:
  ```json
  {
    "total_completed": 142,
    "total_earnings_php": 7100,
    "today_completed": 8,
    "today_earnings_php": 400,
    "history": [
      { "date": "2026-04-29", "completed": 8, "earnings_php": 400 }
    ]
  }
  ```

**Mobile:**
- Earnings card on rider home screen ("Completed today: 8 — ₱400").
- Full earnings screen accessible from "View Delivery History" in the bottom nav.

#### Files involved
- `backend/src/modules/rider/rider.controller.ts` — add `GET /rider/earnings`
- `backend/src/modules/rider/rider.service.ts` — earnings calculation query
- `mobile/lib/screens/rider/rider_home_screen.dart` — today's earnings card
- `mobile/lib/screens/rider/` — new earnings/history screen

#### How to test
1. Mark 3 delivery stops as `delivered` for the seeded rider.
2. Call `GET /rider/earnings`.
   - Expected: `today_completed = 3`, `today_earnings_php = 150`.
3. Rider home screen shows "3 deliveries completed today — ₱150".
4. Earnings history shows the date with 3 completed deliveries.

---

### ITEM 12 — Intra-Day Insertion with Proximity Check + Rider Approval

**Status:** TODO

#### What to build

An intra-day insertion is a same-day pickup request submitted by a member after the daily
cutoff. It is only shown to the rider if the system detects the rider is within 30 minutes
of the pickup location. The rider must manually approve it within 10 minutes.

**Member side:**
- Member submits `POST /bookings/intraday` with the standard booking payload.
- Backend checks: is any active rider within 30 minutes of the pickup address?
  - Distance is calculated as haversine distance between the pickup coordinates and the
    rider's latest `rider_locations` entry.
  - 30-minute threshold: assume average speed of 30 km/h → 15 km radius.
  - If no eligible rider: return HTTP 409 "No available rider is close enough. Your pickup
    has been scheduled for tomorrow."
  - If eligible rider found: create the insertion request (orders row with
    `is_intraday_insertion = true`, status `order_placed`) and notify the rider.
- If insertion is approved: order proceeds through the normal status machine.
- If insertion is declined or times out after 10 minutes: order status set to `confirmed`
  with `preferred_pickup_date` moved to tomorrow. Member receives a notification.

**Rider side:**
- Insertion request appears as an amber alert banner on the Today's Batches screen with a
  live 10-minute countdown.
- Rider can Accept or Decline.
- On Accept: a modal shows the insertion details and suggested route position. Rider confirms.
  The order is added to the active batch and the route is re-optimized.
- On Decline: rider selects a reason from a dropdown. Admin is notified.
- Auto-decline at countdown expiry.

**Backend:**
- `POST /bookings/intraday` — member only. Validates proximity, creates insertion record,
  notifies rider.
- `PUT /batches/:id/insertions/:insertion_id/accept` — rider only. Adds order to batch,
  re-runs VRP optimization, updates route_sequence_index.
- `PUT /batches/:id/insertions/:insertion_id/decline` — rider only. Logs reason, notifies admin,
  falls back order to tomorrow.

#### Files involved
- `backend/src/modules/booking/intraday.controller.ts` — new
- `backend/src/modules/booking/intraday.service.ts` — proximity check, insertion lifecycle
- `mobile/lib/screens/rider/rider_home_screen.dart` — insertion alert banner + countdown
- `mobile/lib/screens/rider/` — insertion detail modal
- `mobile/lib/screens/member/create_booking_screen.dart` — intraday toggle/flow

#### How to test
1. Set rider's latest `rider_locations` within 15 km of a pickup address.
2. Submit `POST /bookings/intraday`.
   - Expected: rider receives in-app alert with 10-minute countdown.
3. Rider accepts insertion.
   - Expected: order is added to the batch, route re-optimizes, new stop appears on rider
     route screen.
4. Test decline: rider taps Decline, selects reason.
   - Expected: admin receives notification. Order's `preferred_pickup_date` moves to tomorrow.
5. Test timeout: do not respond for 10 minutes.
   - Expected: auto-decline fires. Order falls back to tomorrow.
6. Test no eligible rider: set rider location > 15 km away.
   - Expected: API returns 409 with fallback message.

---

### ITEM 13 — Admin Analytics Dashboard (Basic)

**Status:** TODO

#### What to build

Admin home screen dashboard cards and a basic analytics endpoint.

**Dashboard cards (already designed in 02-Admin Screens.md):**
- Total Deliveries Today: count of `orders` where `preferred_delivery_date = today`
- Active Batches: count of `batches` where `batch_date = today` and not all stops completed
- Available Riders: count of `rider_profiles` where `is_available = true`
- Pending Bookings: count of `orders` where `current_status = 'confirmed'`
  and no `batch_id` on delivery stop

**Analytics endpoint:**
- `GET /admin/analytics/dashboard` — admin only.
- Returns the four summary counts above plus:
  - `recent_activity`: last 10 `order_status_history` rows with order reference codes
  - `batch_efficiency`: average stop count per batch (last 7 days)
  - `rider_activity`: per-rider completed delivery count (last 7 days)

**Demand forecast section (cold-start state for new system):**
- If `ai_prophet_enabled = false` in `system_config`: show "Forecast unavailable — collecting
  data ([X] of [Y] days needed)". Read `ai_data_collection_count` from `system_config`.
- If `ai_prophet_enabled = true`: show the Prophet forecast chart (see Item 14).

#### Files involved
- `backend/src/modules/analytics/analytics.service.ts` — implement all queries
- `backend/src/modules/analytics/analytics.controller.ts` — `GET /admin/analytics/dashboard`
- `mobile/lib/screens/admin/admin_home_screen.dart` — wire cards to real API data

#### How to test
1. Seed a few orders in various statuses.
2. Call `GET /admin/analytics/dashboard`.
   - Expected: all four counts are non-null and reflect seeded data.
3. Admin home screen shows real numbers, not zeros.
4. Recent activity feed shows the last 10 status changes.

---

### ITEM 14 — Prophet Demand Forecasting + Cold-Start Fallback

**Status:** TODO

#### What to build

**Python script: `backend/python/forecast.py`**

Two modes, passed as a `--mode` argument:

**`--mode train`:**
- Reads historical `ai_training_data` rows (booking dates and counts) from a JSON input file.
- Trains a Prophet model on `ds` (booking_date) and `y` (booking_count_for_date).
- Serializes model to `backend/python/models/prophet_model.pkl` (joblib).
- Outputs MAPE to stdout as JSON.

**`--mode predict`:**
- Loads `backend/python/models/prophet_model.pkl`.
- Predicts daily booking volume for the next 14 days.
- Outputs forecast as JSON to stdout.

**Backend AI module:**

`POST /admin/ai/retrain` — admin only. Triggers the `forecast.py --mode train` subprocess.
Updates `system_config`: `ai_last_retrain_date`, `ai_prophet_mape`, and sets
`ai_prophet_enabled = true` if training succeeds.

`GET /ai/forecast` — admin only. If `ai_prophet_enabled = true`: spawns `forecast.py --mode predict`,
returns 14-day forecast JSON. If `ai_prophet_enabled = false`: returns
`{ available: false, days_collected: X, threshold: 90 }`.

**Cold-start behavior:**
- When the system is new and has fewer than 90 days of booking data, Prophet forecasts are
  unavailable.
- Admin dashboard shows a data collection progress indicator: "Collecting data: [X]/90 days".
- This count is read from `system_config.ai_data_collection_count`, which is incremented
  daily by a backend job or manually via the retrain endpoint.

#### Files involved
- `backend/python/forecast.py` — NEW
- `backend/python/requirements.txt` — ensure `prophet`, `pandas`, `joblib` are listed
- `backend/src/modules/ai/ai.service.ts` — subprocess calls, cold-start logic
- `backend/src/modules/ai/ai.controller.ts` — `GET /ai/forecast`, `POST /admin/ai/retrain`
- `mobile/lib/screens/admin/admin_home_screen.dart` — cold-start state display

#### How to test
1. With `ai_prophet_enabled = false`: call `GET /ai/forecast`.
   - Expected: response `{ available: false, days_collected: 0, threshold: 90 }`.
2. Admin dashboard shows "Collecting data: 0/90 days".
3. Call `POST /admin/ai/retrain` with at least 7 days of synthetic booking data.
   - Expected: `prophet_model.pkl` is created in `backend/python/models/`.
   - Expected: `ai_prophet_enabled = true` in `system_config`.
   - Expected: `ai_prophet_mape` has a non-null value.
4. Call `GET /ai/forecast`.
   - Expected: 14-day forecast array in response.
5. Admin dashboard shows forecast chart (or at minimum the raw forecast data is returned).

---

### ITEM 15 — XGBoost Delivery Time Estimation + Cold-Start Fallback

**Status:** TODO

#### What to build

**Python script: `backend/python/estimate.py`**

Two modes:

**`--mode train`:**
- Reads `ai_training_data` rows with features: `distance_km`, `day_of_week`, `hour_of_day`,
  `area_cluster`, `batch_size`, `stop_sequence_position`, and target
  `actual_delivery_duration_minutes`.
- Trains XGBoost regressor. Serializes to `backend/python/models/xgboost_model.pkl`.
- Outputs MAE and % within 30-minute margin to stdout as JSON.

**`--mode predict`:**
- Loads `backend/python/models/xgboost_model.pkl`.
- Takes a feature vector as input JSON.
- Returns estimated delivery duration in minutes as JSON.

**When XGBoost is triggered:**
- When a stop is marked `out_for_delivery`, the StatusService calls `GET /ai/eta` with the
  stop's feature vector.
- If `ai_xgboost_enabled = true`: returns a predicted delivery window
  (e.g., "Estimated: 2:30 PM – 3:00 PM").
- If `ai_xgboost_enabled = false`: returns the rule-based fallback — current time plus the
  `default_delivery_window_minutes` from `system_config` (default 60 minutes).

**Member side:**
- Booking detail screen for orders in `out_for_delivery` shows:
  "Estimated delivery: [start time] – [end time]"
- Updates each time the member polls (every 60 seconds).

**Data collection:**
- When a delivery is marked `delivered`, write to `ai_training_data`:
  - `distance_km`: haversine from pickup to dropoff
  - `day_of_week`, `hour_of_day`: from `out_for_delivery` timestamp
  - `area_cluster`: from `stops.batch_id → batches.cluster_label`
  - `batch_size`: stop count of the batch
  - `stop_sequence_position`: `stops.route_sequence_index`
  - `actual_delivery_duration_minutes`: time between `out_for_delivery` and `delivered`
    status history entries

#### Files involved
- `backend/python/estimate.py` — NEW
- `backend/python/requirements.txt` — ensure `xgboost`, `scikit-learn`, `numpy` are listed
- `backend/src/modules/ai/ai.service.ts` — `getEta()` method with cold-start fallback
- `backend/src/modules/ai/ai.controller.ts` — `GET /ai/eta`
- `backend/src/modules/status/status.service.ts` — trigger ETA on `out_for_delivery` transition,
  write to `ai_training_data` on `delivered` transition
- `mobile/lib/screens/member/booking_detail_screen.dart` — display ETA

#### How to test
1. Mark an order `out_for_delivery` with `ai_xgboost_enabled = false`.
   - Expected: member booking detail shows rule-based window (current time + 60 min).
2. Call `POST /admin/ai/retrain` with `--target xgboost` and at least 200 synthetic
   training rows (generated from seeded orders).
   - Expected: `xgboost_model.pkl` created, `ai_xgboost_enabled = true`.
3. Mark another order `out_for_delivery`.
   - Expected: ETA comes from model prediction, not rule-based.
4. Mark order `delivered`.
   - Expected: `ai_training_data` row created with the delivery duration.

---

### ITEM 16 — Manual Weekly Retraining Endpoint

**Status:** TODO

#### What to build

A single admin endpoint that triggers both Prophet and XGBoost retraining in sequence.

`POST /admin/ai/retrain`

Request body:
```json
{ "target": "all" | "prophet" | "xgboost" }
```

Execution:
1. Read all `ai_training_data` rows from Supabase.
2. Write training data to a temp JSON file.
3. Spawn `forecast.py --mode train --input /tmp/training.json` (if target includes prophet).
4. Spawn `estimate.py --mode train --input /tmp/training.json` (if target includes xgboost).
5. On success: update `system_config` — `ai_last_retrain_date`, MAPE/MAE, enabled flags.
6. Return:
   ```json
   {
     "prophet": { "success": true, "mape": 0.12 },
     "xgboost": { "success": true, "mae": 18.4, "within_30min_pct": 0.87 }
   }
   ```

This endpoint is called manually by the admin once per week.

#### Files involved
- `backend/src/modules/ai/ai.service.ts` — `retrain()` method
- `backend/src/modules/ai/ai.controller.ts` — POST /admin/ai/retrain
- `backend/python/forecast.py` — must accept `--mode train`
- `backend/python/estimate.py` — must accept `--mode train`

#### How to test
1. Seed at least 10 `ai_training_data` rows with valid feature values.
2. Call `POST /admin/ai/retrain` with `{ "target": "all" }`.
   - Expected: both model pkl files created/updated.
   - Expected: `system_config` rows updated with new MAPE, MAE, retrain date.
   - Expected: both `ai_prophet_enabled` and `ai_xgboost_enabled` set to `true`.
3. Call with insufficient data (< threshold rows).
   - Expected: error response indicating insufficient data, enabled flags remain `false`.

---

### ITEM 17 — Admin AI Status Dashboard

**Status:** TODO

#### What to build

A section on the admin analytics/settings screen showing the current AI model state.

**Backend:**
`GET /admin/ai/status` — admin only. Returns:
```json
{
  "prophet": {
    "enabled": false,
    "phase": "cold_start",
    "days_collected": 12,
    "threshold_days": 90,
    "last_retrain": null,
    "mape": null
  },
  "xgboost": {
    "enabled": false,
    "phase": "cold_start",
    "deliveries_collected": 45,
    "threshold_deliveries": 200,
    "last_retrain": null,
    "mae": null,
    "within_30min_pct": null
  }
}
```

**Mobile (admin settings or analytics screen):**

Prophet card:
- Phase badge: "Cold Start" (gray) / "Active" (teal)
- Progress: "12 / 90 days of data collected" with progress bar
- Last retrain date (or "Never")
- MAPE (or "—")

XGBoost card:
- Phase badge: "Cold Start" (gray) / "Active" (teal)
- Progress: "45 / 200 deliveries collected" with progress bar
- Last retrain date (or "Never")
- MAE and % within 30-min margin (or "—")

"Retrain Models" button (admin only): calls `POST /admin/ai/retrain`, shows loading state.

#### Files involved
- `backend/src/modules/ai/ai.controller.ts` — `GET /admin/ai/status`
- `backend/src/modules/ai/ai.service.ts` — reads from `system_config`
- `mobile/lib/screens/admin/admin_home_screen.dart` — AI status section

#### How to test
1. Fresh system (no training data): call `GET /admin/ai/status`.
   - Expected: both phases are "cold_start", both enabled = false.
2. After retraining: call `GET /admin/ai/status`.
   - Expected: phases update to "active", MAPE/MAE populated.
3. Admin AI dashboard section shows accurate phase badges and progress bars.

---

## 4. Build Order (Priority Sequence)

Execute in this order to unblock the demo path earliest:

**Phase 1 — Fix the broken path (Items 8, 6)**
1. `ITEM 8` — POD screen and submission (blocks the entire delivery demo)
2. `ITEM 6` — "Continue Route" navigation fix (blocks rider UX demo)

**Phase 2 — Replace stubs with real implementations (Items 5, 4)**
3. `ITEM 5` — OR-Tools VRP (replace nearest-neighbor)
4. `ITEM 4` — DBSCAN with scikit-learn (replace haversine-only)

**Phase 3 — Complete the demo flow (Items 9, 10, 11)**
5. `ITEM 9` — GPS tracking at Out for Delivery
6. `ITEM 10` — FCM push notifications + in-app notification records
7. `ITEM 11` — Rider earnings display

**Phase 4 — Panel-required features (Items 12, 13)**
8. `ITEM 12` — Intra-day insertion flow
9. `ITEM 13` — Admin analytics dashboard

**Phase 5 — AI components (Items 14, 15, 16, 17)**
10. `ITEM 14` — Prophet forecast.py + backend integration
11. `ITEM 15` — XGBoost estimate.py + backend integration
12. `ITEM 16` — Manual retraining endpoint
13. `ITEM 17` — Admin AI status dashboard

**Phase 6 — Auth completion (Item 1)**
14. `ITEM 1` — DCPH ID photo upload + invite link generation

---

## 5. Verification Gauntlet (Pre-Defense)

Run these commands before marking any feature complete:

```powershell
# Backend
cd backend
npm run build
npm test -- --runInBand
npm run test:e2e -- --runInBand

# Mobile
cd ../mobile
flutter analyze
flutter test
```

Then run the full manual demo script:

1. Register a new member with DCPH ID photo upload.
2. Admin views pending member, sees DCPH ID photo, approves.
3. Approved member logs in and creates a booking (pickup tomorrow, valid addresses).
4. Admin generates batches for tomorrow's date — DBSCAN clusters appear.
5. Admin runs VRP optimization on a batch.
6. Admin assigns batch to the seeded rider.
7. Rider logs in, sees assigned batch, taps "Continue Route" — lands on first stop.
8. Rider marks pickup → in transit → arrived at hub → out for delivery.
   - Member tracking screen shows GPS map with rider location.
   - Member sees estimated delivery window (rule-based fallback is acceptable).
9. Rider taps "Capture POD & Complete" — POD screen opens (not modal).
10. Rider takes photo, draws signature, fills remarks, sets paid/unpaid.
11. Rider submits — loading overlay → success → route screen shows stop as delivered.
12. Member receives in-app notification "Your order has been delivered".
13. Admin analytics dashboard shows updated delivery count.
14. Rider earnings screen shows 1 completed delivery, ₱50.
15. Admin AI status dashboard shows cold-start state with data progress.

All 15 steps must succeed without manual intervention before the defense.

---

## 6. Seed Commands Reference

```powershell
# Full Supabase seed (admin + member + rider accounts)
cd backend
npm run seed:supabase

# Create an active delivery for immediate rider testing
npm run seed:active-delivery

# Start backend
npm run start:dev
```

**Seeded credentials:**
- Admin: `admin@renierexpress.local` / `admin123`
- Member: `member@renierexpress.local` / `member123`
- Rider: `rider@renierexpress.local` / `rider123`

---

## 7. Files to Create (Net New)

| File | Purpose |
|------|---------|
| `mobile/lib/screens/rider/delivery_pod_screen.dart` | Dedicated POD capture screen (Item 8) |
| `backend/python/forecast.py` | Prophet train + predict (Item 14) |
| `backend/python/estimate.py` | XGBoost train + predict (Item 15) |
| `backend/python/utils/distance.py` | Haversine distance matrix builder (Item 5) |
| `backend/src/modules/gps/gps.service.ts` | GPS location store + query (Item 9) |
| `backend/src/modules/gps/gps.gateway.ts` | GPS REST endpoint (Item 9) |
| `backend/src/modules/booking/intraday.controller.ts` | Intra-day insertion endpoint (Item 12) |
| `backend/src/modules/booking/intraday.service.ts` | Insertion proximity + lifecycle logic (Item 12) |
| `backend/src/modules/rider/rider.service.ts` | Earnings calculation (Item 11) |

---

*Last updated: 2026-04-29*
