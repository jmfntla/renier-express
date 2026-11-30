# Renier Express - Technical Specification

**Document Type:** Current implementation baseline for coding agents and maintainers  
**Version:** 4.0  
**Date:** May 7, 2026  
**Authority:** The codebase is the final source of truth. This file documents the current implemented architecture and replaces older future-state assumptions.

---

## 0. Non-Negotiable Current-State Rules

1. The current product is mobile-only. There is no implemented public web tracking frontend.
2. Only three roles exist in code: `admin`, `member`, `rider`.
3. Buyer/guest/public tracking concepts are not part of the current implementation baseline.
4. The backend is NestJS, the mobile app is Flutter, and the route/AI scripts are Python subprocesses.
5. The backend still supports both in-memory mode and Supabase-backed mode.
6. GPS is implemented as REST writes plus latest-location reads, not as a backend WebSocket gateway.
7. Capacity checking is currently rule-based through `daily_capacity_limit` in `AppStore system_config`.
8. AI endpoints exist, but the full AI-first UI described in older docs is not fully surfaced in the current mobile app.

---

## 1. Repository Architecture

```text
renier-express/
|- backend/
|  |- src/
|  |  |- app.module.ts
|  |  |- main.ts
|  |  |- common/
|  |  |- modules/
|  |  |- repositories/
|  |  |- store/
|  |  `- supabase/
|  |- python/
|  |- scripts/
|  |- supabase/
|  `- test/
|- mobile/
|  |- lib/
|  |- test/
|  `- platform folders
`- docs/context/
```

---

## 2. Backend Runtime

### 2.1 App Bootstrap

`backend/src/main.ts` currently does the following:

- creates the Nest app
- enables `helmet()`
- enables CORS
- loads request-scoped `X-Test-Run-Id` into async request context
- enables validation with `whitelist`, `transform`, and `forbidNonWhitelisted`
- registers the HTTP exception filter and transform interceptor
- exposes Swagger at `/docs`

### 2.2 Imported Modules

`AppModule` imports:

- `AuthModule`
- `UserModule`
- `AddressModule`
- `BookingModule`
- `BatchModule`
- `RouteModule`
- `StatusModule`
- `PodModule`
- `NotificationModule`
- `AiModule`
- `AnalyticsModule`
- `UploadModule`
- `GpsModule`
- `RiderModule`
- `TestSupportModule`
- `StoreModule`
- `SupabaseModule`
- `RepositoriesModule`

---

## 3. Persistence Model

### 3.1 Dual Mode

The application resolves persistence mode from `USE_IN_MEMORY_STORE`:

- unset / truthy -> `memory`
- `false`, `0`, `no`, `off` -> `supabase`

### 3.2 Repository Layer

Repositories are provided globally from `backend/src/repositories/repositories.module.ts`.

Current repository abstractions:

- `ProfileRepository`
- `InviteLinkRepository`
- `NotificationRepository`
- `AddressRepository`
- `OrderRepository`
- `StopRepository`
- `OrderStatusHistoryRepository`
- `BatchRepository`
- `RiderProfileRepository`
- `ProofOfDeliveryRepository`
- `AiTrainingDataRepository`
- `RiderLocationRepository`
- `DeviceTokenRepository`

Each selects either:

- an in-memory implementation backed by `AppStore`, or
- a Supabase implementation backed by `SupabaseService`

### 3.3 Current Migration Status

Repository-backed and effectively migrated:

- profiles
- invite links
- notifications
- addresses
- orders
- order status history
- stops
- batches
- rider profiles
- proof of delivery
- AI training data

Still read from `AppStore` synchronously or only partially wired:

- `system_config`
- `rider_locations`
- `device_tokens`

---

## 4. Data And Domain Model

### 4.1 Roles

- `admin`
- `member`
- `rider`

### 4.2 Registration Statuses

- `pending`
- `approved`
- `rejected`

### 4.3 Order Statuses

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

### 4.4 Hub IDs

- `bulacan`
- `makati`

### 4.5 Core Entities In Code

- `Profile`
- `Address`
- `InviteLink`
- `RiderProfile`
- `Order`
- `OrderStatusHistory`
- `Stop`
- `Batch`
- `RiderLocation`
- `DeviceToken`
- `ProofOfDelivery`
- `NotificationRecord`
- `AiTrainingData`

---

## 5. Backend Modules And Actual Behavior

### 5.1 Auth

Routes:

- `POST /auth/register`
- `POST /auth/register/invite/:token`
- `POST /auth/login`
- `POST /auth/forgot-password`
- `POST /admin/invite-codes`
- `POST /admin/invites`
- `GET /invite-codes/:token`
- `GET /invites/:token`

Actual behavior:

- registration requires DCPH ID upload path or invite code
- standard registration creates `pending` member
- invite-code registration auto-approves
- Supabase mode creates auth user and signs in with password
- memory mode uses in-memory password/session behavior

### 5.2 User / Admin Member Management

Routes:

- `GET /admin/members`
- `GET /admin/members/pending`
- `POST /admin/members/:id/verify`
- `POST /admin/members/:id/reject`
- `POST /admin/members/:id/suspend`
- `POST /admin/members/:id/reactivate`

### 5.3 Address

Routes:

- `GET /addresses`
- `POST /addresses`
- `PATCH /addresses/:id`
- `DELETE /addresses/:id`

Important note:

- The member app currently uses local `SharedPreferences` saved-address books heavily. Backend address CRUD exists but is not the only saved-address path in active use.

### 5.4 Booking

Routes:

- `POST /bookings`
- `GET /bookings`
- `GET /bookings/:id`
- `PATCH /bookings/:id/cancel`
- `GET /admin/bookings`
- `POST /admin/bookings`

Actual booking rules:

- approved members only
- pickup date must be tomorrow or later outside test mode
- delivery date cannot be before pickup date
- capacity uses rule-based count vs `daily_capacity_limit`
- booking creates one pickup stop and one delivery stop
- hub assignment uses nearest-hub dropoff comparison

### 5.5 Intraday Booking

Routes:

- `POST /bookings/intraday`
- `PUT /batches/:batchId/insertions/:orderId/accept`
- `PUT /batches/:batchId/insertions/:orderId/decline`

Actual current logic:

- rider proximity uses latest stored rider location within 15 km
- nearest eligible rider is notified
- accept attaches same-day stops to a batch and re-optimizes the route
- decline moves pickup/delivery to tomorrow

Current limitations:

- no server-side timeout scheduler
- no enforced 30-minute route-delay simulation

### 5.6 Batch

Routes:

- `POST /admin/batches/generate`
- `POST /admin/batches/discard-drafts`
- `GET /admin/batches`
- `GET /admin/batches/preview-summary`
- `GET /admin/batches/:id`
- `GET /admin/batches/:id/eligible-stops`
- `PATCH /admin/batches/:id`
- `POST /admin/batches/:id/split`
- `POST /admin/batches/merge`
- `PATCH /admin/stops/:id/move`
- `DELETE /admin/batches/:id`

Actual behavior:

- generates only draft batches for eligible unbatched stops
- uses Python clustering with JS fallback
- auto-assigns riders from coverage-zone scoring
- seeds route order preview after generation
- confirmation transitions eligible orders to `assigned`
- edit actions are restricted to unconfirmed batches

### 5.7 Route

Routes:

- `POST /admin/routes/optimize/:batchId`
- `GET /rider/route/today`

Actual behavior:

- uses Python `optimize.py` with JS fallback
- enforces pickup-before-delivery precedence
- stores `routeSequenceIndex` on stops
- updates batch distance and duration estimates after optimization

There is no implemented rider-side `PATCH /rider/route/reorder` endpoint in the backend.

### 5.8 Status

Route:

- `PATCH /orders/:id/status`

Actual behavior:

- validates allowed transitions from `STATUS_TRANSITIONS`
- auto-advances `picked_up -> in_transit`
- on `rescheduled`, moves delivery stop to the next day and sets priority
- on `out_for_delivery`, can update all delivery orders in the same batch

### 5.9 POD

Route:

- `POST /orders/:id/pod`

Actual behavior:

- requires rider profile
- requires existing delivery stop and order currently `out_for_delivery`
- requires uploaded `photoPath` and `signaturePath`
- marks stop complete
- marks order delivered
- stores payment status and writes training data asynchronously

### 5.10 Notification

Routes:

- `GET /notifications?limit&offset`
- `PATCH /notifications/:id/read`
- `PATCH /notifications/read/all`
- `DELETE /notifications/:id`
- `DELETE /notifications`
- `POST /notifications/device-token`
- `DELETE /notifications/device-token` (body `{ token }`)

Actual behavior:

- in-app notifications always persist first
- list calls default to `limit=20` and `offset=0`; paged list results are newest-first
- the in-memory store preserves legacy unsorted insertion order when `listNotifications(profileId)` is called without pagination options, because backend specs rely on newest-last with `.at(-1)`
- authenticated users can delete one of their own notifications or clear all notifications for their profile
- optional FCM send follows persistence
- FCM disables cleanly if Firebase credentials are not configured
- an FCM token has one active owner: registering it deactivates it for every other profile, because a shared phone keeps one token whoever is signed in
- `DELETE /notifications/device-token` deactivates the token for the caller only; the mobile app calls it on sign-out, best effort
- every push carries `recipientProfileId` in its data; the app drops a foreground push or tap naming a different profile than the one signed in

### 5.11 GPS

Routes:

- `POST /gps/location`
- `GET /gps/rider/:riderId/latest`

Actual behavior:

- rider location rows are stored through repository abstraction
- latest location is queryable by rider profile id
- no backend WebSocket gateway exists

### 5.12 Rider

Routes:

- `GET /admin/riders`
- `GET /rider/profile`
- `GET /rider/earnings`
- `GET /rider/deliveries`

### 5.13 Analytics

Route:

- `GET /admin/analytics/dashboard`

Returned data includes:

- total delivery counts
- active batches
- available riders
- pending bookings
- recent activity
- batch-efficiency summary
- rider activity
- weekly volume
- rider leaderboard

### 5.14 AI

Routes:

- `GET /ai/capacity/:date`
- `GET /ai/eta/:orderId`
- `GET /ai/forecast`
- `GET /admin/ai/status`
- `POST /admin/ai/retrain`

Actual behavior:

- capacity is deterministic and rule-based
- ETA falls back to default minutes until XGBoost is enabled
- forecast returns unavailable until Prophet is enabled
- retrain writes model flags and metrics back into `AppStore system_config`

Current limitations:

- no admin capacity override CRUD routes
- ETA feature input set is still placeholder-style
- forecast and ETA are not fully surfaced across current mobile screens

### 5.15 Upload

Routes:

- `POST /upload/image`
- `POST /upload/signature`

Actual behavior:

- JPEG only for images, 5 MB max
- PNG only for signatures, 1 MB max
- object paths are bucket/key paths returned to the client
- actual upload requires Supabase mode

---

## 6. Python Integration

Scripts currently present:

- `cluster.py`
- `optimize.py`
- `forecast.py`
- `estimate.py`

Invocation model:

- NestJS writes JSON to a temp file
- spawns Python with `execFile` or `execFileSync`
- reads stdout JSON
- falls back in JS for clustering/route optimization when Python fails

Important note:

- There is no separate Python HTTP microservice in this repository. Python is invoked as subprocess work.

---

## 7. Mobile Architecture

### 7.1 App Structure

Current mobile foundations:

- `main.dart`: loads `.env`, attempts Supabase init, attempts Firebase init
- `app.dart`: role-based routing and notification deep-link handling
- `session_provider.dart`: login/register/logout, session persistence, device-token registration
- `backend_repository.dart`: API contract layer with short-lived in-memory response cache
- `realtime_providers.dart`: Supabase Realtime table-change listeners

### 7.2 Routing

Current top-level routes:

- `/login`
- `/register`
- `/account-status/:mode`
- `/member/*`
- `/admin/*`
- `/rider/*`

### 7.3 Current Screen Inventory

Implemented screen groups:

- auth screens
- member home/orders/booking detail/create booking/profile/notifications/address picker
- admin home/orders/create order/generate batches flow/batch detail/profile/notifications
- rider home/route/execution/POD/history/earnings/profile/notifications

### 7.4 Local Storage

Current local storage usage:

- `SessionStorage` for logged-in session
- `SavedAddressStorage` using `SharedPreferences`

Important note:

- Older docs that describe full Hive-based offline route caches as already implemented are ahead of the current code.

---

## 8. Realtime Model

Current realtime strategy:

- backend writes canonical rows to database
- mobile subscribes to Supabase Realtime table changes
- screens also keep safety-net refresh and polling patterns where needed

Current subscribed tables:

- `orders`
- `order_status_history`
- `stops`
- `batches`
- `notifications`
- `proof_of_delivery`
- `rider_locations`

This is the current live-update path. Do not assume Socket.IO or Nest WebSocket gateways are part of the runtime.

---

## 9. Environment Variables In Current Use

### 9.1 Backend `.env.example`

Key variables currently used:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `GOOGLE_MAPS_API_KEY`
- `FIREBASE_PROJECT_ID`
- `FIREBASE_CLIENT_EMAIL`
- `FIREBASE_PRIVATE_KEY`
- `SUPABASE_STORAGE_DCPH_BUCKET`
- `SUPABASE_STORAGE_ITEM_BUCKET`
- `SUPABASE_STORAGE_POD_BUCKET`
- `SUPABASE_STORAGE_SIGNATURE_BUCKET`
- `SUPABASE_STORAGE_SIGNED_URL_TTL_SECONDS`
- `APP_BASE_URL`
- `HUB_BULACAN_LAT`
- `HUB_BULACAN_LNG`
- `HUB_MAKATI_LAT`
- `HUB_MAKATI_LNG`
- `PORT`
- `USE_IN_MEMORY_STORE`
- `DEV_DATE_OVERRIDE`

### 9.2 Mobile `.env.example`

Current keys:

- `API_BASE_URL` — the deployed Railway backend; the only host `ApiClient`
  resolves. `API_LAN_BASE_URL` and `API_ANDROID_EMULATOR_BASE_URL` were removed
  along with all localhost/`10.0.2.2` fallbacks.
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `GOOGLE_MAPS_API_KEY`

---

## 10. Known Mismatches From Older Docs

These older assumptions are no longer accurate as implementation reference:

- web app / web dashboard / public tracking page
- buyer role
- rider phone-only login
- rider route drag-reorder API
- WebSocket GPS gateway
- Prophet controlling booking date availability
- admin capacity overrides already existing
- ETA already visible on member tracking UI
- full AI dashboard already surfaced on admin home
- full offline route-sync queueing already implemented

---

## 11. Recommended Development Baseline

When implementing new work, preserve:

- current DTO and controller contracts where possible
- role routing contract in Flutter
- repository abstraction approach
- Supabase mode and in-memory mode compatibility unless intentionally removing a path
- Python subprocess interfaces used by NestJS

When documenting new work, describe the current code first and planned scope second.
