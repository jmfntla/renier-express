# Handoff — Renier Express 50% Demo Stabilization

**Last updated:** 2026-05-03 (session 5)
**Branch:** `main`
**Working directory:** dirty; current local changes are intentional and not committed.

This is the single operational handoff for the 50% defense demo. The full
spec for each item lives in `50-PERCENT-PLAN.md` (build instructions, contracts,
test criteria). This document tracks **state, gaps, and what to do next.**

---

## Ground Rules for the Next Agent

- Always compare mobile screens against the prototype screenshots in `Context Files/screenshots/`.
- For rider work, use `Context Files/screenshots/Rider/` first.
- Keep API contracts stable unless a plan item explicitly requires a change.
- Preserve the in-memory default behavior while extending Supabase-backed paths coherently.
- Run the verification commands at the bottom of this document after any meaningful change.

---

## Current Status (Actual, Verified Against Code)

| # | Requirement | Status |
|---|-------------|--------|
| 1 | Auth: DCPH ID upload + invite link | DONE (backend + mobile) |
| 2 | Admin approval queue | DONE |
| 3 | Member booking flow | DONE |
| 4 | DBSCAN clustering | DONE (sklearn DBSCAN in `cluster.py` + JS haversine fallback in `batch.service.ts`) |
| 5 | OR-Tools VRP route optimization | DONE (`optimize.py` with OR-Tools) — needs Python deps installed in NestJS subprocess runtime |
| 6 | Rider assignment + route display | DONE (execution screen, route screen, continue delivery) |
| 7 | 13-status delivery state machine | DONE |
| 8 | POD: photo + timestamp + e-signature | DONE (confirmed working by user after schema/retry fixes) |
| 9 | Real-time GPS tracking | DONE (rider posts GPS, member map + polling) |
| 10 | FCM push notifications | PARTIAL (FCM service exists, in-app notifications work; needs live Firebase device test) |
| 11 | Rider earnings display | DONE (endpoint + home card + history screen) |
| 12 | Intra-day insertion | PARTIAL (backend + mobile banners exist; needs 10-min auto-decline timeout) |
| 13 | Admin analytics dashboard | DONE (endpoint + stat cards + recent activity) |
| 14 | Prophet forecasting | DONE (`forecast.py` + backend integration + cold-start fallback) |
| 15 | XGBoost ETA | DONE (`estimate.py` + backend integration + cold-start fallback) |
| 16 | Manual retraining endpoint | DONE (`POST /admin/ai/retrain`) |
| 17 | Admin AI status dashboard | DONE (progress bars, phase badges, retrain button) |

---

## Latest Session Changes (Session 5)

### Sandbox seed script — `seed-sandbox.ts`
**File:** `backend/scripts/seed-sandbox.ts`
**npm script:** `npm run seed:sandbox`

New idempotent seed for manual sandbox testing (separate from `seed:demo`). Run it once before testing; re-run at any time to wipe and start fresh.

What it creates:
- 3 riders: `rider@`, `rider.north@`, `rider.south@renierexpress.local` / `rider123`
- 4 members: `member@`, `member.bulk@`, `member.west@`, `member.collector@renierexpress.local` / `member123`
- 31 confirmed orders with no batch assigned — 11 in Makati CBD, 10 in BGC/Taguig, 10 in Bulacan corridor, 4 noise stops far outside clusters

All orders have `current_status = confirmed`, `batch_id = null`, `scheduled_date = <sandbox date>`, ready for `POST /admin/batches/generate`.

```bash
npm run seed:sandbox                        # seeds for today
npm run seed:sandbox -- --date 2026-05-04   # seeds for a specific date
npm run seed:sandbox -- --clean-only        # wipe sandbox data without reseeding
```

Cleanup is automatic on every reseed — all `RE-SANDBOX-` prefixed orders, stops, history, and generated batches are deleted before inserting fresh data. User accounts are kept (shared with demo seed).

### Date override for rider testing — `DEV_DATE_OVERRIDE`
**File:** `backend/src/modules/route/route.service.ts` (line 130)

`riderToday()` now reads `process.env.DEV_DATE_OVERRIDE` before falling back to `new Date()`. If set to a valid `YYYY-MM-DD` string, the rider's today-route endpoint returns batches for that date regardless of the real system time.

Use this when seeding for a future date (e.g., testing at 00:38 on May 3 with orders seeded for May 4):
1. Add `DEV_DATE_OVERRIDE=2026-05-04` to `backend/.env`
2. Restart the backend
3. Rider app sees batches for May 4 immediately

The seed script writes a `.env.sandbox` hint file with the correct line pre-filled. To revert: remove or blank `DEV_DATE_OVERRIDE` from `.env` and restart.

---

## Latest Session Changes (Session 4)

### Analytics — `pendingBookings` date filter fix
**File:** `backend/src/modules/analytics/analytics.service.ts` (line 118–127)

Previously, `pendingBookings` counted every confirmed order with no batchId on its
delivery stop — including all-time historical orders, which inflated the admin
dashboard count. Fixed by adding a date guard so only today-or-future confirmed
orders are counted:

```typescript
const pendingBookings = orders.filter((order) => {
  if (order.currentStatus !== 'confirmed') return false;
  if (order.preferredDeliveryDate < today) return false;   // ← added
  const deliveryStop = deliveryStopByOrderId.get(order.id);
  return !deliveryStop?.batchId;
}).length;
```

### Admin home screen stat card fixes
**File:** `mobile/lib/screens/admin/admin_home_screen.dart`

Four display bugs fixed:
- "Good afternoon" greeting was showing the wrong date (off-by-one from session 3).
- "Active Batches" sub-label now reads `$unassignedBatchCount unassigned` (was static text).
- "Available Riders" sub-label now reads `$ridersOnRoute in transit today` (was `N on route`).
- "Pending Bookings" sub-label now reads `Not yet batched` (was wrong copy).

### E2E flow fix
**File:** `mobile/integration_test/flows/member-receives-delivery-notification.yaml`

The `assertText` step was checking for `"Notifications"` but the screen title is
`"Member Notifications"`. Updated to match the actual widget label.

### In-memory AppStore demo seed data
**File:** `backend/src/store/app.store.ts`

The AppStore constructor (memory mode) previously only seeded 3 accounts with no
orders. Added 6 demo orders (o1–o6), 1 batch, 8 stops, and 1 notification so
`PERSISTENCE_MODE=memory` has realistic dashboard data on every restart without
manual booking.

> **Note:** The in-memory seeds currently use a simplified same-day model
> (pickupDate = deliveryDate, `in_transit`/`out_for_delivery` on same day). They
> work for basic smoke testing but do not match the multi-day domain model below.
> Correct them before using memory mode for domain-accuracy testing.

### seed-demo-system.ts — complete domain model rewrite
**File:** `backend/scripts/seed-demo-system.ts` (compiled to `backend/dist/scripts/seed-demo-system.js`)

The previous seed had three fundamental domain model violations:
1. **Status inconsistency** — `assigned` and `out_for_delivery` orders in the same batch,
   which is impossible (a batch executes sequentially by rider status).
2. **Route sequence violation** — stops 3 and 5 were `isCompleted=true` while stop 0 was not,
   violating the invariant that completed stops must have lower sequence indices.
3. **Wrong same-day model** — `out_for_delivery` with `arrived_at_hub` history for orders
   whose `pickupDate === deliveryDate`, which contradicts the multi-day hub-staging model.

The rewrite replaces all order specs, batch assignment logic, and stop seeding with
a correctly modelled scenario based on `Context Files/Renier_Express_Operational_Workflows_v3.md`:

**9 seeded orders across two days:**

| Reference Code | Pickup | Delivery | Status | Notes |
|---|---|---|---|---|
| `DELIVERY-DONE-001` | yesterday | today | `delivered` | Completed route stop |
| `DELIVERY-OFD-001` | yesterday | today | `out_for_delivery` | Active stop in today's batch |
| `DELIVERY-FAILED-001` | yesterday | today | `failed_attempt` | Failed stop, after `arrived_at_hub` |
| `PICKUP-TRANSIT-001` | today | tomorrow | `in_transit` | Pickup completed, in transit to hub |
| `PICKUP-NEW-001` | today | tomorrow | `assigned` | Pickup stop pending in today's batch |
| `BULACAN-001` | today | tomorrow | `assigned` | Bulacan pickup, separate batch |
| `MAKATI-CONF-001` | tomorrow | day+2 | `confirmed` | Future booking, not yet batched |
| `BULACAN-CONF-001` | tomorrow | day+2 | `confirmed` | Future booking, not yet batched |
| `CANCELLED-001` | today | tomorrow | `cancelled` | Cancelled order |

**Stop route sequence for today's Makati batch** (all stops in ascending seq, completed before uncompleted):
- seq 0 → `DELIVERY-DONE-001` delivery stop — `isCompleted=true`
- seq 1 → `PICKUP-TRANSIT-001` pickup stop — `isCompleted=true`
- seq 2 → `DELIVERY-FAILED-001` delivery stop — `isCompleted=true` (failed attempt recorded)
- seq 3 → `DELIVERY-OFD-001` delivery stop — `isCompleted=false` (rider is currently here)
- seq 4 → `PICKUP-NEW-001` pickup stop — `isCompleted=false`

Each stop is assigned to the batch matching **its own scheduled date** (not the order date).
Pickup stops go into the pickup-date batch; delivery stops go into the delivery-date batch.

**How to run the seed against Supabase:**
```bash
cd backend
npx tsc
node -e "require('dotenv').config(); require('./dist/scripts/seed-demo-system.js')"
```
The `require('dotenv').config()` wrapper is required because the compiled script does
not auto-load `.env`.

---

## Latest Session Changes (Session 3)

- **Supabase realtime migration wired locally** (`REALTIME-MIGRATION-PLAN.md`):
  - Backend login now returns `refreshToken` and `expiresAt` for Supabase sessions.
  - Added `backend/supabase/patches/2026-05-01-rls-realtime.sql`; this still must be applied manually in the Supabase SQL editor before realtime subscriptions will emit authorized rows.
  - Mobile initializes Supabase, attaches the Supabase session after backend login, and signs out Supabase on app logout.
  - Added table-change stream providers in `mobile/lib/providers/realtime_providers.dart`.
  - Removed 15-second polling from member orders, admin manage/orders, booking detail, and rider route.
  - Member home, admin home, and rider home now keep only a 60-second safety-net poll.

- **Batch generation JS fallback** added to `backend/src/modules/batch/batch.service.ts`.
  `runCluster()` tries Python first; if unavailable it falls back to a TypeScript
  DBSCAN implementation using haversine distances. Admin batch generation now works
  even without Python/scikit-learn installed.

- **Admin dashboard cleanup** (`mobile/lib/screens/admin/admin_home_screen.dart`):
  - Removed `_AiModelCard` widgets (Prophet Demand Forecast + XGBoost ETA)
  - Removed "Retrain Models" button
  - Removed `aiStatus` API call from dashboard data load
  - Added full-width "View All Orders" and "Generate Invite Link" outlined buttons under
    quick actions (matching prototype `admin-02-dashboard.png`)
  - Updated stat card sub-labels: "2 unassigned", "N on route", "Not yet batched"

- **Verification baseline:** `npm build` passes; `flutter analyze` clean;
  22 unit tests pass, 2 pre-existing DI wiring failures remain.

---

## What Remains Before Defense

### Must-Do
1. **Install Python deps** in the runtime used by NestJS subprocesses:
   `pip install -r backend/python/requirements.txt`. This is required for OR-Tools
   route optimization (Item 5) and for Prophet/XGBoost (Items 14–16) to run live
   instead of via the cold-start fallback.
2. **Run the full verification gauntlet** from `50-PERCENT-PLAN.md` section 5 on
   the Android emulator against the shared Supabase project.
3. **Fix 2 pre-existing test failures** in `batch.service.spec.ts` and
   `booking.service.spec.ts` (NestJS DI wiring in test module setup).

### Nice-to-Have
- Item 10: Live-test real Firebase push notification with device token.
- Item 12: Add 10-minute auto-decline timeout for intraday insertions.
- Admin batch detail screen with rider assignment dropdown (currently summary-only).
- Facebook profile field submission during registration (field exists in form
  but the value is not sent to backend).

---

## Live-Test Observations Worth Knowing

These were caught during 2026-04-30 emulator runs and addressed but should be
re-verified end-to-end before defense:

- **Refresh behavior is now Supabase realtime plus safety-net polling.** Member home,
  admin home, and rider home keep a 60-second safety-net poll while mounted.
  Member orders, admin manage/orders, booking detail, and rider route now refresh
  from Supabase table-change providers. Apply
  `backend/supabase/patches/2026-05-01-rls-realtime.sql` and run the SQL sanity
  checks before trusting realtime on a device.
- **POD historically froze on submit.** Sequence of fixes that landed:
  - Multipart upload retry now rebuilds the form body each retry (was reusing a
    consumed body) — `mobile/lib/services/api_client.dart`,
    `mobile/lib/services/upload_service.dart`.
  - POD screen shows the exact submit step with a 35s per-step timeout and prints
    `POD submit step:` to debug console.
  - Signature export reduced from 900x360 to 512x256 with `fit: true`.
  - Confirmation dialog no longer renders the captured photo preview.
  - Backend POD now retry-safe: a re-submit reuses an existing `proof_of_delivery`
    row instead of hitting the unique constraint
    (`backend/src/modules/pod/pod.service.ts`).
  - **Schema patch required:** if the live Supabase project has the older
    `proof_of_delivery` schema (legacy `photo_url`/`signature_url` NOT NULL columns),
    apply `backend/supabase/patches/2026-04-30-proof-of-delivery-path-columns.sql`.
    The repository writes both old and new column shapes for compatibility.
- **Newly registered pending users** are not issued a usable access token and
  are expected to log in again after admin approval.

---

## Verification Baseline

```powershell
cd backend
npm run build              # passes
npm test -- --runInBand    # 22 pass, 2 fail (pre-existing DI wiring)

cd ../mobile
flutter analyze            # clean
flutter test
```

Known environment gap: `backend/python/optimize.py` and `forecast.py`/`estimate.py`
require Python deps from `backend/python/requirements.txt` in the runtime used by
NestJS subprocess calls. Without them, batch generation falls back to JS DBSCAN
and AI endpoints return cold-start responses.

---

## What To Test Next On Emulator

1. **DCPH ID Upload:**
   - Register a new member and pick a DCPH ID photo from gallery.
   - Confirm `profiles.dcph_id_photo_path` is populated in Supabase.
   - Confirm registration still works without picking a photo (optional).

2. **Invite Link:**
   - Log in as admin → tap "Generate Invite Link" on the admin home screen.
   - Copy the link and verify the format.
   - Register using the invite token URL.
   - Confirm the user is immediately `approved`.

3. **Rider Route:**
   - Log in as rider, open route screen, verify the route summary card shows progress.
   - Confirm completed stops show teal check badges.
   - Confirm active stop is highlighted with action button.

4. **Cross-Role Realtime Refresh:**
   - Member creates a booking -> admin home and admin Manage > Orders update in under 1 second.
   - Member: create a booking, return to home — order should appear without logout/login.
   - Admin: trigger a status change, verify dashboard/list reflects it in under 1 second.
   - Rider: complete a stop, verify route screen and home update through realtime.
   - Kill/recover emulator networking and confirm home screens recover within the 60-second safety-net poll.

5. **Full Demo Path:** Follow the 15-step gauntlet in `50-PERCENT-PLAN.md` section 5.

---

## Per-Item Remaining Work (Drill-Down)

For full build specs/contracts/test criteria, see `50-PERCENT-PLAN.md`.

### Item 1 — Auth: DCPH Upload + Invite Link
Done end-to-end. Re-test admin member detail signed URL display after Item 2 changes.
Facebook profile field is captured in the registration form but not sent to backend.

### Item 4 — DBSCAN
Plan expects cluster output as `{ label, stop_ids }`. Current Python returns
`{ cluster_id, stop_ids }` plus `noise`; JS fallback uses `{ label, stop_ids }`.
Decide whether to align Python output to plan or keep current dual contract.
Confirm hub pre-filter remains in `BatchService`.

### Item 5 — OR-Tools VRP
Install Python deps in the runtime used by NestJS subprocesses. Run a real
`POST /admin/routes/optimize/:batchId` against seeded data. Confirm route begins
and ends at hub. Verify `total_distance_km` and `estimated_duration_hours`
persist via the Supabase repository.

### Item 6 — Rider Assignment + Route Display
Admin Manage workspace has Batches/Members/Riders/Orders list surfaces but batch
cards are summary-only. Still needed: rider assignment dropdown, full batch
detail/editor flow, closer prototype fidelity on rider route (map hero with
numbered markers, optimized route summary, stronger active treatment for current
stop). Manually test `PATCH /admin/batches/:id` assignment path.

### Item 8 — POD
Confirmed working after the schema/retry fixes. Remaining live checks: thumbnail
signed URL renders on completed booking detail, route/history refreshes,
notifications, earnings, and admin analytics.

### Item 9 — GPS
Rider posts every 5s while `out_for_delivery`; member map polls every 10s.
Admin map display remains unbuilt. Verify actual `rider_locations` rows appear
in Supabase during a live device smoke.

### Item 10 — FCM
`FcmService` sends real Firebase Admin messages when `FIREBASE_PROJECT_ID`,
`FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY` are valid. If absent/invalid,
FCM is disabled without breaking auth/tests/in-app notifications. Live device
smoke required to verify a real device token row and a real push.

### Item 12 — Intraday Insertion
Backend rejects stale/non-pending requests, prevents duplicate stops, re-runs
optimization after accept. Mobile has same-day toggle on member create-booking
and amber banner with countdown on rider home. Still needed: server-side
auto-decline at 10-min expiry (currently relies on rider action only). Compare
with `Context Files/screenshots/Rider/rider-02a-insertion-alert.png`,
`rider-02b-accept-insertion-modal.png`, `rider-02c-decline-insertion-modal.png`.

### Item 13 — Admin Analytics
Endpoint returns plan-shaped fields. Admin home cards consume them. Add richer
analytics detail UI for recent activity, batch efficiency, and rider activity
when time permits. Verify against seeded Supabase data.

---

## Recommended Next Build Order

1. Install Python deps; validate Item 5 route optimization end-to-end.
2. Re-run full demo gauntlet with focus on cross-role refresh after writes
   (member current orders, admin lists, rider route/home).
3. Add 10-minute server-side auto-decline for Item 12 intraday insertions.
4. Live-test Item 10 real Firebase device-token registration + push send.
5. Build admin batch detail/editor + rider assignment dropdown for Item 6.
6. Add member/admin GPS tracking display polish for Item 9.
7. Add richer Item 13 analytics detail UI.
8. Fix 2 pre-existing DI wiring test failures.

---

## Important Files

**Mobile:**
- `mobile/lib/screens/auth/register_screen.dart` — DCPH ID photo picker
- `mobile/lib/screens/admin/admin_home_screen.dart` — invite link generation, dashboard cards
- `mobile/lib/screens/admin/admin_orders_screen.dart` — Manage workspace (Batches/Members/Riders/Orders tabs)
- `mobile/lib/screens/rider/rider_home_screen.dart` — continue delivery, intraday banner, earnings card
- `mobile/lib/screens/rider/rider_route_screen.dart` — redesigned route cards
- `mobile/lib/screens/rider/delivery_pod_screen.dart` — dedicated POD screen
- `mobile/lib/screens/rider/delivery_execution_screen.dart` — non-POD active stop UX
- `mobile/lib/screens/rider/rider_earnings_screen.dart` — earnings history
- `mobile/lib/screens/rider/rider_delivery_history_screen.dart` — completed deliveries
- `mobile/lib/screens/member/booking_detail_screen.dart` — POD thumbnail, GPS map, ETA
- `mobile/lib/screens/member/create_booking_screen.dart` — same-day toggle for intraday
- `mobile/lib/services/backend_repository.dart` — API methods (incl. `adminMembers`, `adminRiders`)
- `mobile/lib/services/api_client.dart` — multipart retry, nested error message extraction
- `mobile/lib/services/upload_service.dart` — multipart factories for safe retry
- `mobile/lib/providers/session_provider.dart` — `dcphIdPhotoPath` passthrough
- `mobile/lib/widgets/app_ui.dart` — `AppConfirmationDialog` / `showAppConfirmationDialog`

**Backend:**
- `backend/src/modules/batch/batch.service.ts` — Python+JS DBSCAN
- `backend/src/modules/route/route.service.ts` — OR-Tools subprocess
- `backend/src/modules/pod/pod.service.ts` — retry-safe POD completion
- `backend/src/modules/gps/` — REST GPS tracking
- `backend/src/modules/notification/` — in-app + optional FCM
- `backend/src/modules/rider/` — earnings, deliveries, riders list
- `backend/src/modules/booking/intraday.*` — same-day insertion
- `backend/src/modules/analytics/` — dashboard endpoint
- `backend/src/modules/ai/` — Prophet/XGBoost subprocess + retrain + status
- `backend/src/repositories/proof-of-delivery.repository.supabase.ts` — dual old/new column shape
- `backend/scripts/seed-sandbox.ts` — idempotent sandbox seed (31 orders, 3 clusters, date override)
- `backend/python/cluster.py`, `optimize.py`, `forecast.py`, `estimate.py`, `requirements.txt`
- `backend/supabase/patches/2026-04-30-proof-of-delivery-path-columns.sql` — apply if live schema is older

**Prototype references:** `Context Files/screenshots/{Rider,Member,Admin}/`

---

## Definition of Ready for Defense

Complete the 15-step manual gauntlet in `50-PERCENT-PLAN.md` section 5. Critical
path: seed active delivery → rider continue delivery → POD capture → POD submits
→ order `delivered` → route shows completed → member/admin notifications fire
→ rider earnings and admin analytics reflect the completion.
## Item 14 Delivery Update

Registration now returns a real authenticated session on the backend, including
access token, refresh token, expiry, and `nextStep: 'pending_approval'`.
Mobile registration consumes and stores that session immediately, then routes
the member into the member shell instead of leaving them signed in without API
access.

Pending members are now feature-locked inside the member shell. The navbar
shows Home and Profile only — Home displays the pending approval experience
while Profile remains fully accessible. The Notifications tab is hidden for
pending users; the route guard blocks `/member/notifications` and redirects
to `/member`. The pending screen listens for notification changes through
Supabase Realtime and also polls notifications every 15 seconds so approval
or rejection updates can promote the stored session state without requiring
a manual logout/login cycle.

Profile state now reflects pending versus approved membership correctly.
Updated files: `backend/src/modules/auth/auth.service.ts`,
`backend/src/modules/auth/auth.service.spec.ts`,
`backend/src/modules/auth/auth.service.supabase.spec.ts`,
`mobile/lib/app.dart`, `mobile/lib/providers/session_provider.dart`,
`mobile/lib/services/backend_repository.dart`,
`mobile/lib/services/notification_routes.dart`,
`mobile/lib/screens/auth/register_screen.dart`,
`mobile/lib/screens/auth/pending_approval_screen.dart`,
`mobile/lib/screens/member/member_shell_screen.dart`,
`mobile/lib/screens/member/member_profile_screen.dart`.

## Item 15 Bugfix Update

Address picker Google Map no longer keeps or reuses a parent-owned
`GoogleMapController` after the widget refreshes. Controller ownership now lives
inside the private `_MapPreview` widget so search-based recentering and GPS
recenter actions animate only through the currently mounted map instance.

The pin interaction model was also changed for the member address picker:
- The draggable marker was removed.
- The map now renders a fixed center-pin overlay.
- Users reposition the address by moving the map underneath the fixed pin.
- On camera idle, the picker reverse-geocodes the map center and stores that
  center point as the selected latitude and longitude.
- A small equality guard skips the reverse-geocode/update cycle when the camera
  center has not meaningfully changed, which prevents redundant refreshes after
  programmatic camera moves.
- The embedded `GoogleMap` now uses an eager gesture recognizer so drag
  gestures inside the 300px map are claimed by the map instead of bubbling up
  to the parent `ListView`. This specifically fixes emulator mouse-drag
  behavior where the screen used to scroll instead of panning the map.
- The map is also wrapped in a pointer-signal `Listener` so mouse-wheel
  scrolling while the cursor is over the map zooms the map in and out in
  0.5-step increments, clamped to a safe 2x–20x zoom range. This was added
  for emulator mouse use and should not affect real-device pinch zoom because
  touch gestures do not travel through the pointer-signal path.

Updated file: `mobile/lib/screens/member/address_picker_screen.dart`.
Verification:
- `flutter analyze lib/screens/member/address_picker_screen.dart lib/screens/member/create_booking_screen.dart`
- `flutter analyze`
