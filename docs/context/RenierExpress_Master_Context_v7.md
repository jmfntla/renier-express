# Renier Express - Master Project Context

**Full Title:** Renier Express: A Mobile-Based Scheduled and Batch Delivery Management Platform for Medium-Scale Delivery Services  
**Project Code Name:** RenRoute  
**Date:** May 7, 2026  
**Version:** 8.0  
**Source of Truth:** The codebase is the implementation baseline. This markdown reflects the current implemented state and intentionally replaces older future-state assumptions.

---

## 0. How To Use This File

Use this file as the short, current-state restore point for the repository.

- If this file conflicts with older planning, design, or prototype markdowns, trust this file.
- If this file conflicts with the code, trust the code.
- Do not use older references to buyer/public-web tracking, WebSocket GPS, AI-gated booking dates, or fully surfaced AI dashboards as implementation truth.

---

## 1. Project Summary

Renier Express is a delivery operations platform for three roles:

- `admin`: approves members, reviews riders, generates and edits batches, confirms assignments, reviews operational metrics
- `member`: registers, creates bookings, tracks bookings, cancels eligible bookings, views notifications and POD details
- `rider`: views assigned route/batches, updates statuses, accepts or declines intraday requests, submits proof of delivery, views earnings and delivery history

Repository layout:

- `backend/`: NestJS API, repository layer, Supabase integration, Python clustering/optimization/AI scripts, SQL artifacts, seed scripts
- `mobile/`: Flutter app for admin/member/rider flows
- `docs/context/`: context and design markdowns plus screenshot references

The app is mobile-only. There is no implemented public web tracking page and no buyer/guest role in the current codebase.

---

## 2. Current Implementation Snapshot

### 2.1 Backend

Implemented NestJS modules:

- `auth`: registration, login, forgot-password, invite codes, Supabase Auth support when `USE_IN_MEMORY_STORE=false`
- `user`: admin member listing, pending queue, approve/reject/suspend/reactivate
- `address`: CRUD for saved backend addresses
- `booking`: member booking creation/list/detail/cancel and admin-created bookings
- `booking/intraday`: same-day request creation plus rider accept/decline flows
- `batch`: batch generation, draft discard, preview summary, detail, eligible stops, assign rider, confirm, split, merge, move stop, delete
- `route`: route optimization plus rider route retrieval
- `status`: 13-status transition service
- `pod`: proof of delivery submission and training-data writeback
- `notification`: in-app notifications, mark-read, mark-all-read, device token registration, optional FCM send
- `gps`: rider location POST plus latest-location lookup
- `rider`: rider admin list, rider profile, earnings, delivery history
- `analytics`: admin dashboard summary data
- `ai`: rule-based capacity check, forecast/status/retrain endpoints, ETA endpoint
- `upload`: Supabase Storage upload proxy for JPEG photos and PNG signatures
- `test-support`: reset endpoints for tagged test data

### 2.2 Mobile

The Flutter app uses one entry point and role-based routing through `GoRouter`.

Implemented mobile flow highlights:

- shared login screen for all roles
- registration requires either DCPH ID upload or invite code
- pending/rejected/suspended account routing is implemented
- member shell, admin shell, and rider shell are implemented
- member booking wizard, booking detail, orders, profile, notifications, and local saved-address management are implemented
- admin dashboard, orders/manage screen, batch-generation flow, batch detail/editor, create-order screen, profile, and notifications are implemented
- rider home, route view, stop execution, POD capture, delivery history, earnings, profile, and notifications are implemented
- Supabase Realtime table subscriptions are wired on mobile for orders, stops, batches, notifications, POD, and rider locations

### 2.3 Persistence Modes

`PERSISTENCE_MODE` selects the backing store:

- `postgres` — **the supported mode.** What staging and production run, and the
  default in `backend/.env.example`. Requires `DATABASE_URL` + `JWT_SECRET`;
  migrations apply on boot.
- `supabase` — legacy repositories plus Supabase Auth. Supabase Storage is still
  used for photos/signatures in every mode.
- `memory` — `AppStore`, retained only for tests. Plaintext passwords, data lost
  on restart, refuses to boot when `NODE_ENV=production`. Not a run mode.

The older `USE_IN_MEMORY_STORE` flag is read only as a fallback when
`PERSISTENCE_MODE` is unset; set `PERSISTENCE_MODE` explicitly.

Repository-backed domains already migrated:

- profiles
- invite links / invite codes
- notifications
- addresses
- orders
- order status history
- stops
- batches
- rider profiles
- proof of delivery
- AI training data

Still effectively backed by `AppStore` state or not fully consumed end-to-end:

- `system_config`
- `rider_locations`
- `device_tokens`

---

## 3. What Is Implemented Today

### 3.1 Auth And Approval

- Registration enforces DCPH ID upload or invite code.
- Invite codes are 10-character, mixed-case, one-time codes with 20-minute expiry.
- Standard registration creates a pending member and notifies the admin.
- Invite-code registration auto-approves the member.
- In Supabase mode, registration creates a Supabase Auth user and the backend returns Supabase session tokens.

### 3.2 Booking

- Members can create bookings with pickup/dropoff coordinates, recipient info, dates, time window, and item description.
- Pickup date must be tomorrow or later in normal mode. Test mode can allow same-day dates.
- Capacity is currently determined by a single rule-based `daily_capacity_limit` from `AppStore system_config`.
- The backend assigns a hub using nearest-hub logic based on dropoff coordinates.
- Creating a booking writes an order, pickup stop, delivery stop, order-status history, and AI training data seed row.
- Members can cancel only while the order is still `order_placed` or `confirmed`.
- Admins can create bookings manually through a dedicated endpoint and screen.

### 3.3 Intraday / Same-Day Requests

- The intraday endpoint exists.
- Proximity currently uses the nearest available rider within a 15 km radius based on latest stored rider location.
- Accept flow creates same-day pickup and delivery stops, attaches them to the rider's batch, confirms the order, and re-optimizes the route.
- Decline flow reschedules the order to tomorrow and notifies sender/admin.

Important current limitation:

- The code does **not** currently enforce the planned 30-minute route-delay simulation rule.
- The code does **not** currently implement a server-side 10-minute auto-decline timeout.

### 3.4 Batch Generation And Routing

- Batch generation filters unbatched stops for a specific date and hub.
- Python `cluster.py` is called through a subprocess. If Python is unavailable, a JS fallback clustering path is used.
- Noise stops are merged into nearby clusters when possible.
- Rider auto-assignment uses coverage-zone heuristics and current confirmed workload scoring.
- Draft routes are seeded immediately after batch generation.
- Route optimization uses Python `optimize.py` with a JS fallback if Python is unavailable.
- Route precedence ensures pickup stops come before same-order delivery stops.
- Admin can assign a rider, confirm, split, merge, move stops, delete draft batches, and reorder draft stop sequence in the batch editor.

### 3.5 Status And POD

Canonical statuses in code:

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

Implemented behavior:

- transitions are validated against `STATUS_TRANSITIONS`
- `picked_up` auto-advances to `in_transit`
- `out_for_delivery` can be applied across all delivery stops in a batch
- `rescheduled` moves the delivery stop to the next day and marks it priority
- POD requires an `out_for_delivery` order plus uploaded photo/signature paths
- successful POD marks the stop completed, updates payment status, transitions the order to `delivered`, notifies stakeholders, and writes AI training data

### 3.6 Notifications

- Notification records are persisted through the notification repository.
- Notification list reads are paginated/limited by default through `GET /notifications?limit&offset`.
- Users can delete a single owned notification or clear all of their notifications.
- FCM is wired through `firebase-admin` and device-token registration exists.
- If Firebase credentials are missing, notification persistence still works and FCM silently disables itself.
- Mobile notifications support mark-read, mark-all-read, swipe-to-delete, clear-all confirmation, and push deep-link routing from notification payloads.

### 3.7 GPS And Tracking

- GPS is implemented as REST location writes plus latest-location reads.
- There is no backend WebSocket gateway in the current codebase.
- Member booking detail shows a tracking card only while the order is `out_for_delivery`.
- Mobile subscribes to `rider_locations` table changes via Supabase Realtime and also polls the latest rider location.

Important current limitation:

- Continuous out-for-delivery GPS streaming is not fully implemented end-to-end. The current rider app records location around POD flow and member detail reads the latest stored location.

### 3.8 Analytics And AI

Implemented backend AI/analytics behaviors:

- `/ai/capacity/:date` is rule-based and does not depend on Prophet
- `/admin/ai/status` reports thresholds, progress, flags, and stored metrics
- `/admin/ai/retrain` calls Python training scripts
- `/ai/forecast` calls Python forecast predict mode when Prophet is enabled
- `/ai/eta/:orderId` exists and falls back to a static default until XGBoost is enabled
- analytics dashboard endpoint aggregates totals, today summary, weekly volume, rider leaderboard, rider activity, recent activity, and batch-efficiency stats

Important current limitations:

- there is no separate, fully surfaced admin AI dashboard on the current admin home screen
- the member booking detail screen does not currently show the ETA returned by `/ai/eta/:orderId`
- capacity overrides by date are not implemented; capacity uses the single default limit in `system_config`
- ETA feature inputs are still placeholder-style defaults in `AiService.getEta()` rather than full live route-derived features

---

## 4. What Has Been Removed Or Is Not In Code

Do not treat these as current features:

- buyer role
- guest/public tracking page
- public tracking link flow
- web dashboard / secondary web frontend
- backend GPS WebSocket gateway
- rider route reorder endpoint from the rider app
- admin capacity-override CRUD
- automated retraining pipeline
- fully surfaced forecast charts and ETA cards across the UI
- system-config management screens in the current mobile app

---

## 5. Seed Data And Local Baselines

### 5.1 In-Memory Seed

`AppStore` seeds baseline users, rider coverage zones, example orders/stops/batches, and one delivered notification for local development flows.

### 5.2 Supabase Seed

Run from `backend/`:

```powershell
npm run seed:supabase
```

This provisions:

- 1 admin
- 1 member
- 6 canonical riders covering the current intended service regions

Other useful scripts:

```powershell
npm run seed:active-delivery
npm run seed:sandbox
```

---

## 6. Current Mobile UX Contracts

- unauthenticated -> `/login`
- suspended -> `/account-status/suspended`
- rejected -> `/account-status/rejected`
- pending member -> `/member` shell with pending-approval content
- approved admin -> `/admin`
- approved rider -> `/rider`
- approved member -> `/member`

Member detail currently surfaces:

- status history
- POD section when available
- rider tracking card during `out_for_delivery`

Admin batch editing currently supports:

- assign rider
- optimize route
- add eligible stops
- remove stops to unassigned pool
- move stops between draft batches
- split batch
- merge batches
- delete batch
- drag-reorder draft stop sequence

Rider current-home capabilities include:

- continue delivery shortcut
- intraday insertion banner with accept/decline
- earnings snapshot
- route access

---

## 7. Documentation Rules Going Forward

- The codebase is the baseline for implementation truth.
- Use screenshot assets as visual references, not behavior contracts.
- Treat several prototype/design markdowns as partially historical. Where they mention buyers, public web pages, AI-gated date picking, or WebSocket GPS, those parts are outdated.
- Do not update paper `.docx` files as part of codebase-context maintenance.

---

## 8. Recommended Files For Future Context Restore

For future coding sessions, the most useful current-state files are:

- this file
- `AGENTS.md`
- `docs/context/RenierExpress_Technical_Specification_v3.md`
- `docs/context/Renier_Express_Operational_Workflows_v3.md`
- `docs/workflow/HANDOFF.md`
- `docs/planning/USER-READY-APPLICATION-PLAN.md`
- `backend/src/app.module.ts`
- `backend/src/repositories/repositories.module.ts`
- `backend/src/store/app.store.ts`
- `mobile/lib/app.dart`
- `mobile/lib/providers/session_provider.dart`

If any of those disagree with the code, trust the code.
