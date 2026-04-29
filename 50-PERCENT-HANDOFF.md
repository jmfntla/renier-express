# Renier Express 50% Plan Handoff

Last updated: 2026-04-30

This handoff is tied to `50-PERCENT-PLAN.md`. Use that plan as the source of truth for scope and test criteria. This document describes the current implementation state, what was recently changed, and what remains to reach the 50% defense demo.

## Ground Rules for the Next Agent

- Always compare mobile screens against the prototype screenshots in `Context Files/screenshots/`.
- For rider work, use `Context Files/screenshots/Rider/` first.
- Keep API contracts stable unless a plan item explicitly requires a contract change.
- Preserve the in-memory default behavior while extending Supabase-backed paths coherently.
- Run the verification commands at the end of this document after any meaningful change.

## Current Verification Baseline

The following passed after the latest work:

```powershell
cd backend
npm run build
npm test -- --runInBand
npm run test:e2e -- --runInBand

cd ../mobile
flutter analyze
flutter test
```

Live smoke note:

- 2026-04-30 user live-test observation: after tapping Submit POD, the rider app still
  freezes and does not proceed. Treat Item 8 as blocked for the defense path until the
  exact failing step is isolated (photo upload, signature upload, POD API call, loading
  overlay/navigation, or backend exception).
- 2026-04-30 user live-test observation: member can create a new order and the row reflects
  in Supabase, but the member "current orders" view does not refresh automatically. The user
  had to log out and log back in before the new order appeared.
- 2026-04-30 user live-test observation: admin and rider screens also do not show live
  updates after database/API changes. These screens need explicit refresh-on-return,
  pull-to-refresh, polling, or Supabase realtime/API invalidation depending on the chosen
  implementation path.
- Before defense, run the active-delivery smoke on Android/emulator against the shared
  Supabase project and verify: POD uploads, `proof_of_delivery`, `orders.current_status =
  delivered`, rider GPS rows, route refresh, notifications, rider earnings, and admin
  analytics.

Known environment issue:

- `backend/python/optimize.py` imports OR-Tools. The local Python environment used during verification did not have `ortools` installed. Run:

```powershell
cd backend
pip install -r python/requirements.txt
```

or install the requirements in the same Python environment used by NestJS subprocess calls.

## Recent Changes Already Done

### Item 8 - POD Screen and Submission

Implemented a dedicated POD screen:

- `mobile/lib/screens/rider/delivery_pod_screen.dart`
- route: `/rider/pod/:orderId/:stopId`

The screen now follows the rider prototype direction from:

- `Context Files/screenshots/Rider/rider-05-pod-capture.png`
- `Context Files/screenshots/Rider/rider-05a-pod-submit-confirmation.png`

Included behavior:

- Loads booking detail.
- Captures a delivery photo with `image_picker`.
- Captures recipient signature with `hand_signature`.
- Captures GPS metadata with `geolocator` when permission is available.
- Shows read-only timestamp/location metadata.
- Validates photo, signature, and remarks length.
- Shows confirmation dialog before submission.
- Uploads photo to `/upload/image` with `bucket=pod-photos`.
- Uploads signature to `/upload/signature`.
- Calls `/orders/:id/pod`.
- Shows full-screen loading overlay.
- Returns to `/rider/route` after success.

Removed the old inline POD capture UI from:

- `mobile/lib/screens/rider/rider_route_screen.dart`

Backend POD had already been extended to:

- require `out_for_delivery`
- require photo/signature paths
- create proof of delivery
- mark stop completed
- transition order to `delivered`
- write `order_status_history`
- attempt `ai_training_data` write
- notify sender/admin

Relevant backend file:

- `backend/src/modules/pod/pod.service.ts`

2026-04-30 follow-up patch after live freeze report:

- `mobile/lib/services/api_client.dart` now has a multipart send timeout and rebuilds
  multipart `FormData`/`MultipartFile` per base URL retry instead of reusing a consumed
  upload body.
- `mobile/lib/services/upload_service.dart` now passes upload file factories for safe retry.
- `mobile/lib/screens/rider/delivery_pod_screen.dart` now shows the exact submit step
  (`Exporting recipient signature`, `Uploading delivery photo`, `Uploading recipient
  signature`, `Completing delivery`) and each step times out after 35 seconds with a visible
  error instead of leaving the rider stuck behind the loading overlay.
- Needs live emulator/device re-test to confirm which step, if any, still fails.

2026-04-30 second follow-up after "Complete Delivery" still appeared stuck:

- The POD screen now dismisses the keyboard before showing the confirmation dialog.
- The confirmation dialog no longer decodes/renders the captured photo preview, reducing UI
  work at the exact tap point.
- Signature export was reduced from `900x360` to `512x256` with `fit: true` to avoid heavy
  PNG work on-device.
- The screen now displays a persistent last-submit-step panel below the POD warning text.
- Each submit step also prints `POD submit step: ...` to the Flutter debug console.
- If it still sticks, record the visible step panel text or the last `POD submit step` log.

2026-04-30 third follow-up after mobile returned `Request failed (500)`:

- `backend/src/modules/pod/pod.service.ts` now treats POD completion as retry-safe. If a
  previous attempt already inserted a `proof_of_delivery` row for the order, a retry reuses
  that POD record and continues stop/order/history completion instead of hitting the unique
  `proof_of_delivery.order_id` constraint again.
- If the order is already `delivered` and a POD row exists, the endpoint returns the existing
  successful POD/order result instead of failing the rider retry path.
- `backend/src/modules/pod/pod.service.spec.ts` now covers the partial previous-attempt retry.
- `mobile/lib/services/api_client.dart` now reads nested backend error messages from the
  global exception filter payload, so future 500s should show the actual backend message
  instead of only `Request failed (500)`.

2026-04-30 fourth follow-up after backend returned
`create pod: could not find the "photo_path" column of "proof_of_delivery" in the schema cache`:

- The live Supabase project appears to have an older `proof_of_delivery` schema than
  `backend/supabase/schema.sql`.
- `backend/src/repositories/proof-of-delivery.repository.supabase.ts` now supports both the
  current `photo_path` / `signature_path` columns and the older `photo_url` /
  `signature_url` columns as a compatibility fallback.
- Added durable SQL patch:
  `backend/supabase/patches/2026-04-30-proof-of-delivery-path-columns.sql`.
- Run that SQL in Supabase to align the shared project permanently, then restart/retry POD.
- Later live schema error showed legacy `photo_url` was still `NOT NULL`; the patch now
  backfills old/new columns both directions and drops `NOT NULL` from legacy URL columns.
  The repository also writes both old and new column shapes while the shared schema catches up.

### 2026-04-30 - Cross-Role Order History and Detail Navigation

Added missing order/detail surfaces inspired by the prototype screenshots:

- Rider delivery history:
  - `backend/src/modules/rider/rider.controller.ts` exposes `GET /rider/deliveries`.
  - `backend/src/modules/rider/rider.service.ts` returns assigned delivery totals and
    completed delivery rows.
  - `mobile/lib/screens/rider/rider_delivery_history_screen.dart` follows
    `Context Files/screenshots/Rider/rider-06-delivery-history.png`.
  - Rider History bottom-nav now opens delivery history, and each completed delivery opens
    shared booking detail via `/rider/bookings/:id`.
- Member order history:
  - `mobile/lib/screens/member/member_orders_screen.dart` follows
    `Context Files/screenshots/Member/member-11-order-history.png`.
  - Member Orders bottom-nav now opens `/member/orders`; cards open `/member/bookings/:id`.
- Admin order management:
  - `mobile/lib/screens/admin/admin_orders_screen.dart` follows the admin list/detail design
    direction from `admin-14-order-management.png` and `admin-15-order-detail.png`.
  - Admin Manage bottom-nav now opens `/admin/orders`; cards open `/admin/bookings/:id`.
- Shared route additions live in `mobile/lib/app.dart`.

Verification run after these changes:

```powershell
cd backend
npm run build
npm test -- --runInBand src/modules/pod/pod.service.spec.ts

cd ../mobile
flutter analyze
flutter test
```

### 2026-04-30 - Admin Manage Workspace + Admin Order Filtering

Expanded the admin `Manage` area from a single order list into a shared tabbed workspace
based on the admin screenshots:

- `mobile/lib/screens/admin/admin_orders_screen.dart`
- screenshot references:
  - `Context Files/screenshots/Admin/admin-03-batch-management.png`
  - `Context Files/screenshots/Admin/admin-09-member-management.png`
  - `Context Files/screenshots/Admin/admin-12-rider-management.png`
  - `Context Files/screenshots/Admin/admin-14-order-management.png`

Implemented mobile behavior:

- Admin Manage now has four sub-tabs inside one screen:
  - `Batches`
  - `Members`
  - `Riders`
  - `Orders`
- Each sub-tab has its own search/filter surface matching the prototype direction.
- The `Orders` sub-tab now includes member-history-style filtering for admin:
  - search
  - status filter
  - date filter
- The route now supports deep-linking to a specific admin manage sub-tab:
  - `/admin/orders?tab=batches`
  - `/admin/orders?tab=members`
  - `/admin/orders?tab=riders`
  - `/admin/orders?tab=orders`
- Batch generation remains available from the Manage workspace FAB when the Batches tab is active.

Added backend/admin summary data to support the Manage workspace:

- `GET /admin/members`
  - `backend/src/modules/user/user.controller.ts`
  - `backend/src/modules/user/user.service.ts`
- `GET /admin/riders`
  - `backend/src/modules/rider/rider.controller.ts`
  - `backend/src/modules/rider/rider.service.ts`
- Enriched `GET /admin/bookings` list shaping:
  - sender name
  - pickup/dropoff addresses
  - batch id
  - `backend/src/modules/booking/booking.service.ts`
- Enriched `GET /admin/batches` list shaping:
  - display-oriented status label
  - delivery count
  - assigned rider name
  - existing route metric passthrough
  - `backend/src/modules/batch/batch.service.ts`

Mobile repository/model additions for this work:

- `mobile/lib/models/app_models.dart`
  - `AdminMemberSummary`
  - `AdminRiderSummary`
  - richer `BookingSummary`
  - richer `BatchSummary`
- `mobile/lib/services/backend_repository.dart`
  - `adminMembers()`
  - `adminRiders()`

Verification run after this change:

```powershell
cd backend
npm run build

cd ../mobile
flutter analyze
```

Current known gap:

- The new admin Manage workspace is list/search/filter complete for the 50% demo path, but
  it is still summary-level UI. It does not yet implement the full member detail, rider
  detail, batch detail/editor, rider assignment dropdown, or admin settings flows shown in
  the deeper prototype screens.

### 2026-04-30 - UI Polish, Detail Cards, and POD Thumbnail

Latest mobile/backend polish after live emulator review:

- POD smoke status:
  - User confirmed POD was successfully submitted after the schema/retry fixes.
  - Remaining POD-related live checks: confirm thumbnail signed URL renders on completed
    booking detail, route/history refreshes, notifications, earnings, and admin analytics.
- Shared confirmation dialogs:
  - Added `AppConfirmationDialog` / `showAppConfirmationDialog` in
    `mobile/lib/widgets/app_ui.dart`.
  - Member/admin/rider sign-out dialogs and POD completion confirmation now use stacked,
    full-width actions so Cancel is no longer misaligned.
- Login polish:
  - Removed the literal `->` from the login button in
    `mobile/lib/screens/auth/login_screen.dart`.
- New order/history screen nav fixes:
  - Member Orders, Admin Orders, and Rider Delivery History bottom nav Profile/Settings
    slot now triggers the same sign-out confirmation behavior as role home screens.
- Booking detail layout:
  - `mobile/lib/screens/member/booking_detail_screen.dart` now forces detail cards to full
    width and uses a cleaner responsive summary layout.
  - Backend booking detail now adds signed POD URLs via `UploadService.createSignedUrl`.
  - Completed booking detail shows a POD photo thumbnail when `pod.photoUrl` is available.
- Admin dashboard layout:
  - `mobile/lib/screens/admin/admin_home_screen.dart` stat cards were tightened and given
    more vertical room to eliminate bottom overflow warnings.

Verification run after latest polish:

```powershell
cd backend
npm run build

cd ../mobile
flutter analyze
flutter test
```

### Item 6 - Continue Delivery Navigation

Updated rider route payload and mobile navigation:

- `backend/src/modules/route/route.service.ts` now includes each route stop's `orderStatus` and `referenceCode`.
- `mobile/lib/models/app_models.dart` includes those fields in `RouteStop`.
- `mobile/lib/screens/rider/rider_home_screen.dart` now checks today's stops and sends an `out_for_delivery` delivery stop directly to the POD screen.
- If no active delivery exists, it still opens the route screen.

Remaining Item 6 gaps are listed below.

2026-04-30 refresh patch:

- Member home, admin home, rider home, and rider route now poll every 15 seconds while mounted.
- Member booking creation pops with a success result and member home refreshes after returning.
- Rider home and rider route refresh after returning from route/POD screens.
- This is polling/refresh behavior, not true Supabase realtime. Live-test whether this is
  acceptable for the 50% defense demo.

### Backend Wiring Fixes

Previously added backend modules were created but not fully mounted. They are now wired:

- `GpsModule` and `RiderModule` are imported in `backend/src/app.module.ts`.
- `IntradayController` and `IntradayService` are mounted in `backend/src/modules/booking/booking.module.ts`.
- `NotificationService` can optionally use `FcmService`, preserving existing unit test construction.
- `backend/src/modules/pod/pod.service.spec.ts` includes the new providers needed by `PodService`.

## Item-by-Item Remaining Work

### Item 1 - Auth: DCPH ID Upload + Invite Link

Status: PARTIAL

Needs:

- Mobile registration file picker for DCPH ID photo.
- Upload to `/upload/image` with `bucket=dcph-ids` before registration.
- Send `dcph_id_photo_path` / compatible DTO field during registration.
- Admin member detail should display signed DCPH ID photo URL.
- Admin UI should expose invite link generation and copyable deep link.
- Register-via-invite flow should be tested end-to-end.

Prototype references:

- Use `Context Files/screenshots/Member/` for registration.
- Use `Context Files/screenshots/Admin/admin-09-member-management.png` and member detail screenshots for admin review UI.

### Item 2 - Admin Approval Queue

Status: DONE per plan, but re-test after Item 1 changes.

Needs:

- Confirm approval/rejection still works after DCPH upload changes.
- Confirm in-app notification still persists.
- FCM behavior depends on Item 10.

### Item 3 - Member Booking Flow

Status: DONE per plan, but MOBILE REFRESH BUG FOUND IN LIVE TEST.

Needs:

- Ensure booking still creates order, pickup stop, delivery stop, and initial history.
- Ensure pending members cannot book.
- Fix current-orders refresh after successful booking creation. On 2026-04-30, the order
  persisted to Supabase but did not appear in the member current orders view until logout/login.
  Check repository caching/session state and refresh behavior after navigation back to member
  home/current orders.

### Item 4 - DBSCAN Clustering

Status: BACKEND PARTIAL/NEEDS VALIDATION

Current:

- `backend/python/cluster.py` uses `sklearn.cluster.DBSCAN`.
- `backend/python/requirements.txt` includes `scikit-learn`.
- Basic manual script sample succeeded.

Needs:

- Verify input/output still fully matches `BatchService`.
- Plan expects cluster output as `{ label, stop_ids }`; current code uses `{ cluster_id, stop_ids }` and `noise`.
- Decide whether to align output to the plan or keep current backend contract. Prefer aligning with the plan if safe.
- Add/adjust unit coverage for noise handling and min/max batch sizes.
- Confirm hub pre-filter remains in `BatchService`.

### Item 5 - OR-Tools VRP Route Optimization

Status: BACKEND PARTIAL/ENV BLOCKED

Current:

- `backend/python/optimize.py` uses OR-Tools.
- `backend/python/utils/distance.py` exists.
- `backend/src/modules/route/route.service.ts` sends `hub` and `stops` to Python and stores `totalDistanceKm` / `estimatedDurationHours`.

Needs:

- Install Python dependencies in the active runtime.
- Run a real `POST /admin/routes/optimize/:batchId` against seeded data.
- Confirm route begins and ends at hub logically.
- Add/adjust route service tests if practical.
- Check Supabase schema/repository persistence for `total_distance_km` and `estimated_duration_hours`.

### Item 6 - Rider Assignment + Route Display

Status: PARTIAL, LIVE REFRESH BUG FOUND

Recently improved:

- "Continue Delivery" can open active POD directly.
- Route payload includes order status/reference code.

Needs:

- Admin Manage workspace now has Batches/Members/Riders/Orders list surfaces, but batch cards
  are still summary-only.
- Admin UI still needs rider assignment dropdown and full batch detail/editor flow.
- `PATCH /admin/batches/:id` assignment path needs manual test.
- Rider route screen still needs closer prototype fidelity:
  - map hero with numbered markers
  - optimized route summary
  - completed stops with teal check state
  - current stop with stronger active treatment
- Continue Delivery should eventually navigate to a dedicated delivery execution screen for non-POD statuses, matching:
  - `Context Files/screenshots/Rider/rider-04-delivery-execution.png`
- Current fallback still opens `/rider/route` for non-POD active stops.
- Fix rider screen refresh after route/order changes. On 2026-04-30, rider views did not
  show live updates after database/API changes without a full session refresh.

### Item 7 - 13-Status Delivery State Machine

Status: DONE per tests

Needs:

- Re-test after delivery execution UI changes.
- Ensure POD completion stays consistent with status transitions.

### Item 8 - POD: Photo + Timestamp + E-Signature

Status: MOBILE DEDICATED SCREEN IMPLEMENTED, LIVE SUBMISSION FREEZE BUG

Recently improved:

- Dedicated screen exists and submits through the required sequence.

Needs:

- Debug live freeze after tapping Submit POD. User observed on 2026-04-30 that the app freezes
  and does not proceed. Instrument/log each step: confirmation dialog return, photo multipart
  upload, signature multipart upload, `/orders/:id/pod`, loading overlay dismissal, route
  navigation, and backend logs.
- Manual device/emulator test with camera permission.
- Manual GPS permission test.
- Test failed photo upload and failed signature upload paths.
- Verify actual Supabase Storage objects are created in `pod-photos` and `signatures`.
- Verify `proof_of_delivery` row in Supabase mode.
- Compare final UI on device with:
  - `rider-05-pod-capture.png`
  - `rider-05a-pod-submit-confirmation.png`

### Item 9 - Real-Time GPS Tracking

Status: BACKEND + RIDER MOBILE PARTIAL

Current:

- `backend/src/modules/gps/` exists.
- `POST /gps/location` and `GET /gps/rider/:riderId/latest` exist.
- `POST /gps/location` derives rider identity from the authenticated user.
- `rider_locations` has in-memory and Supabase repositories, selected by persistence mode.
- `mobile/lib/screens/rider/delivery_pod_screen.dart` posts GPS every 5 seconds while the
  loaded order is `out_for_delivery`, shows a GPS status row, and stops after POD success or
  screen disposal.

Needs:

- Member tracking screen must poll and display rider location.
- Admin map display remains unbuilt.
- Live device/Supabase smoke must verify actual `rider_locations` rows.
- Broader live-update behavior is missing across roles. Decide whether Capstone 1 needs true
  Supabase realtime subscriptions or acceptable polling/manual refresh. At minimum, member,
  admin, and rider screens need deterministic refresh after writes and when returning to a
  screen.

### Item 10 - FCM Push Notifications

Status: BACKEND/MOBILE PARTIAL

Current:

- Device token DTO/repository exists.
- `POST /notifications/device-token` exists.
- `device_tokens` has in-memory and Supabase repositories, selected by persistence mode.
- Mobile requests notification permission after login/register and posts the FCM token to
  `/notifications/device-token` when Firebase is configured.
- `FcmService` sends real Firebase Admin messages when `FIREBASE_PROJECT_ID`,
  `FIREBASE_CLIENT_EMAIL`, and `FIREBASE_PRIVATE_KEY` are valid.
- If Firebase credentials are absent or placeholder/invalid, FCM is disabled without breaking
  local auth, tests, or in-app notification persistence.

Needs:

- Keep in-app notification creation working even if FCM fails.
- Live device/Supabase smoke must verify a real device token row and a real push notification.

### Item 11 - Rider Earnings Display

Status: MOBILE/BACKEND PARTIAL

Current:

- `backend/src/modules/rider/` exists.
- `GET /rider/earnings` exists.
- Calculates PHP 50 per completed delivery stop.
- `mobile/lib/services/backend_repository.dart` calls `/rider/earnings`.
- Rider home shows today's completed deliveries and PHP earnings.
- `mobile/lib/screens/rider/rider_earnings_screen.dart` shows today, all-time, and last-7-days
  earnings history from the bottom-nav History tab.

Needs:

- Verify against seeded delivered stops.

### Item 12 - Intra-Day Insertion

Status: BACKEND PARTIAL

Current:

- `backend/src/modules/booking/intraday.controller.ts`
- `backend/src/modules/booking/intraday.service.ts`
- `backend/src/modules/booking/dto/create-intraday.dto.ts`
- Mounted in `BookingModule`.
- Backend now requires an approved member for intra-day creation.
- Rider accept now verifies the batch is assigned to that rider, rejects stale/non-pending
  insertion requests, prevents duplicate stop attachment, creates pickup/delivery stops, and
  re-runs route optimization after insertion. If optimization fails, the insertion still returns
  as accepted with a failed optimization status for follow-up.
- Rider decline now verifies the rider profile and rejects stale/non-pending requests before
  rescheduling to tomorrow.
- Rider notification data includes a 10-minute `expiresAt` timestamp.
- `mobile/lib/screens/member/create_booking_screen.dart` has a same-day pickup switch that
  submits to `POST /bookings/intraday` and surfaces the proximity/fallback API message.
- `mobile/lib/screens/rider/rider_home_screen.dart` shows an amber same-day insertion banner
  from persistent intraday notifications, displays a live countdown from `expiresAt`, and lets
  riders accept or decline with a reason.

Needs:

- Validate lifecycle correctness against plan.
- Timeout/auto-decline after 10 minutes.
- Compare rider banner/modal UX with:
  - `Context Files/screenshots/Rider/rider-02a-insertion-alert.png`
  - `rider-02b-accept-insertion-modal.png`
  - `rider-02c-decline-insertion-modal.png`
- Live-test accept/decline against seeded active batch and nearby rider location.

### Item 13 - Admin Analytics Dashboard

Status: BACKEND/MOBILE PARTIAL, LIVE REFRESH BUG FOUND

Current:

- `GET /admin/analytics/dashboard` exists.
- Response now includes the plan-shaped fields:
  - `totalDeliveriesToday`
  - `activeBatches`
  - `availableRiders`
  - `pendingBookings`
  - `recentActivity`
  - `batchEfficiency`
  - `riderActivity`
- Existing legacy total/completion fields are still returned for compatibility.
- Admin home cards now use the four plan dashboard counts.

Needs:

- Compare with:
  - `Context Files/screenshots/Admin/admin-18-analytics-dashboard.png`
  - `Context Files/screenshots/Admin/admin-02-dashboard.png`
- Keep the current Manage workspace aligned with analytics/dashboard drill-down paths. The
  dashboard still links into admin management, but deeper drill-down behavior is not built yet.
- Add richer analytics detail UI for recent activity, batch efficiency, and rider activity.
- Verify values against seeded Supabase data.
- Fix admin dashboard/list refresh after database/API changes. On 2026-04-30, admin views did
  not show live updates based on database changes.

### Item 14 - Prophet Forecasting

Status: COLD-START ENDPOINT PARTIAL

Current:

- `GET /ai/forecast` exists for admin users.
- When Prophet is disabled, it returns the required cold-start fallback:
  `{ available: false, days_collected, threshold }`.

Needs:

- `backend/python/forecast.py`
- train/predict modes
- `prophet`, `pandas`, `joblib` dependencies
- backend integration in `AiService`
- cold-start response for insufficient data
- dashboard cold-start UI.

### Item 15 - XGBoost ETA

Status: TODO/POD DATA COLLECTION PARTIAL

Current:

- POD completion writes an `ai_training_data` row with delivery duration features when history has `out_for_delivery` and `delivered`.

Needs:

- `backend/python/estimate.py`
- train/predict modes
- `xgboost` dependency
- `GET /ai/eta` model path
- fallback window from `system_config`
- trigger/update ETA when status becomes `out_for_delivery`
- member booking detail ETA display.

### Item 16 - Manual Weekly Retraining Endpoint

Status: TODO

Needs:

- `POST /admin/ai/retrain`
- target: `all | prophet | xgboost`
- temp JSON training file
- run `forecast.py` and/or `estimate.py`
- update `system_config`
- return training metrics.

### Item 17 - Admin AI Status Dashboard

Status: BACKEND SHAPE PARTIAL

Current:

- `GET /admin/ai/status` returns the plan-shaped nested `prophet` and `xgboost` objects.
- The old flat fields are still returned for the current admin dashboard parser.

Needs:

- Admin UI card/progress display.
- Retrain button that calls Item 16 endpoint.

## Recommended Next Build Order

Continue using `50-PERCENT-PLAN.md` build order, but given the current state, the practical next steps are:

1. Debug the live Submit POD freeze and prove the full POD completion path works end-to-end.
2. Fix cross-role data refresh after writes/database changes:
   - member current orders after creating a booking
   - admin dashboards/lists after database/API updates
   - rider route/home after order, batch, POD, and insertion updates
3. Finish Item 6 delivery execution UX for non-POD statuses using the rider screenshots.
4. Install Python deps and validate Item 5 route optimization end-to-end.
5. Validate Item 4 DBSCAN contract and noise behavior.
6. Add member/admin GPS tracking display.
7. Live-test Item 10 real Firebase send/device token registration.
8. Verify Item 11 against seeded delivered stops.
9. Finish Item 12 intraday lifecycle and mobile banners.
10. Add Item 13 analytics detail UI and verify seeded values.
11. Build Items 14-17 AI scripts, retraining, ETA, and status dashboard.
12. Return to Item 1 auth upload/invite polish.

## Files Most Likely to Matter Next

Backend:

- `backend/src/modules/route/route.service.ts`
- `backend/src/modules/pod/pod.service.ts`
- `backend/src/modules/gps/`
- `backend/src/modules/notification/`
- `backend/src/modules/rider/`
- `backend/src/modules/booking/intraday.*`
- `backend/src/modules/analytics/`
- `backend/src/modules/ai/`
- `backend/python/cluster.py`
- `backend/python/optimize.py`
- `backend/python/requirements.txt`

Mobile:

- `mobile/lib/screens/rider/delivery_pod_screen.dart`
- `mobile/lib/screens/rider/rider_route_screen.dart`
- `mobile/lib/screens/rider/rider_home_screen.dart`
- `mobile/lib/screens/member/booking_detail_screen.dart`
- `mobile/lib/screens/member/create_booking_screen.dart`
- `mobile/lib/screens/admin/admin_home_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/lib/services/backend_repository.dart`
- `mobile/lib/services/upload_service.dart`
- `mobile/lib/services/api_client.dart`

Prototype references:

- `Context Files/screenshots/Rider/`
- `Context Files/screenshots/Member/`
- `Context Files/screenshots/Admin/`

## Definition of Ready for Defense Demo

Before considering the 50% plan ready, complete the manual gauntlet in `50-PERCENT-PLAN.md`, section 5. The most important demo path is:

1. Seed active delivery.
2. Rider logs in.
3. Rider taps Continue Delivery.
4. Rider lands on active stop/POD flow at the correct time.
5. Rider captures photo, signature, remarks, payment status.
6. POD submits successfully.
7. Order becomes `delivered`.
8. Route screen shows completed state.
9. Member/admin notifications exist.
10. Rider earnings and admin analytics reflect the completed delivery.
