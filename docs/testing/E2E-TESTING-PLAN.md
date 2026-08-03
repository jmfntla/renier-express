# End-to-End Testing Plan

Live, full-stack UX testing for Renier Express. Drives the real Flutter app against the real NestJS backend against a real Supabase project — no mocks, no in-memory store, and no synthetic data injected past the seam.

This document is the contract for what "tested" means before a release.

---

## 1. Goals & Non-Goals

**Goals**
- Prove the three-role flow (member → admin → rider → member) works end-to-end on real infrastructure.
- Catch regressions the in-memory unit/e2e suite cannot: RLS policies, Supabase Auth, realtime subscriptions, FK cascades, push notifications, native permissions, camera capture, deep links.
- Be re-runnable. A failed run leaves the test project in a clean state.
- Be readable. Anyone on the team should be able to read a flow file and know what user behavior it exercises.

**Non-Goals**
- Replacing the fast in-memory `npm run test:e2e` suite. That stays as the inner loop.
- Load testing. This plan covers correctness, not throughput.
- Full visual regression. Screenshot diffs are out of scope (call out separately if wanted).

---

## 2. Architecture

```
┌──────────────────┐      ┌──────────────────┐      ┌──────────────────┐
│  Flutter app     │─────▶│  NestJS backend  │─────▶│  Supabase (test) │
│  (real build)    │      │  USE_IN_MEMORY=  │      │  dedicated       │
│  driven by       │      │     false        │      │  project/schema  │
│  Maestro         │      │  ENABLE_TEST_    │      │                  │
│                  │      │     RESET=true   │      │                  │
└──────────────────┘      └──────────────────┘      └──────────────────┘
```

**Tooling choices**

| Layer | Tool | Why |
|---|---|---|
| Flow driver | **Maestro** | YAML flows, real builds, native permissions/camera/deep links work out of the box, no Dart instrumentation needed. |
| API smoke (separate script) | **TS + supertest/fetch** | Fast feedback on backend regressions without booting the app. Complements Maestro, doesn't replace it. |
| DB assertions | `@supabase/supabase-js` service-role client inside test helper scripts | Read back rows to confirm what the UI showed actually persisted correctly. |
| Reset | Backend `POST /admin/test/reset` (env-gated) | Single source of truth for "clean state." Avoids each flow shipping its own teardown. |

**Patrol is a viable alternative** if the team wants Dart-side assertions and tighter CI integration; Maestro is the recommended starting point for setup speed.

**If admin is a separate web dashboard** (not the Flutter app), use Playwright for the admin slice and keep Maestro on member+rider. Confirm this before scaffolding.

---

## 3. Prerequisites

Before any flow runs:

- [ ] Dedicated Supabase test project (or `_test` schema) with `schema.sql`, `rls.sql`, `storage.sql` applied.
- [ ] Seed accounts provisioned via `npm run seed:supabase`:
  - `admin@renierexpress.local` / `admin123`
  - `rider@renierexpress.local` / `rider123`
  - `member@renierexpress.local` / `member123`
- [ ] Backend `.env.test` with `USE_IN_MEMORY_STORE=false`, `ENABLE_TEST_RESET=true`, test Supabase URL + service role key.
- [ ] Mobile build with `--dart-define=API_BASE_URL=<test-backend-url>` and `--dart-define=ENV=test`.
- [ ] Maestro CLI installed (`curl -Ls "https://get.maestro.mobile.dev" | bash`).
- [ ] Android emulator or iOS simulator running (or physical device with USB debugging).
- [ ] Critical widgets have `Key()` props (see §7).

---

## 4. Test Run Lifecycle

```
┌─ orchestrator (run-e2e.ps1) ────────────────────────────────────────┐
│                                                                      │
│  1. Start backend pointed at test Supabase                          │
│  2. Wait for /health=ok                                             │
│  3. POST /admin/test/reset?test_run_id=<uuid>                       │
│  4. Build Flutter app with test config                              │
│  5. Boot emulator, install app                                      │
│  6. maestro test flows/ --env TEST_RUN_ID=<uuid>                    │
│  7. Run DB assertion script (verify rows match UI claims)           │
│  8. POST /admin/test/reset (cleanup, even on failure)               │
│  9. Tear down emulator + backend                                    │
│  10. Emit junit.xml + Maestro run artifacts                         │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

Every booking/order created during the run carries the `test_run_id` (in `remarks` or a metadata column) so reset is surgical and parallel runs in CI don't collide.

---

## 5. Flows

Flows are grouped by phase. Each flow is a single Maestro YAML file. Phases run sequentially on one device — the rider/admin/member share a screen by logging out and back in. (Multi-device variants are listed in §6 for cases where simultaneous role action is required.)

### Phase A — Setup & Auth

| # | Flow | What it proves |
|---|---|---|
| A1 | `00-reset.yaml` | Test reset endpoint clears prior state; baseline is known. |
| A2 | `auth-member-register.yaml` | New member can register; lands on pending-approval screen; record exists in `profiles` with `pending` status. |
| A3 | `auth-member-register-duplicate.yaml` | Re-registering with same email shows the right error; no duplicate profile row. |
| A4 | `auth-member-register-validation.yaml` | Empty fields, invalid email, weak password, mismatched contact format all show inline errors and don't submit. |
| A5 | `auth-login-each-role.yaml` | Seeded admin/rider/member can log in; session persists across app restart. |
| A6 | `auth-login-wrong-password.yaml` | Wrong password shows error, no session token stored. |
| A7 | `auth-forgot-password.yaml` | Forgot-password flow sends reset; same UX for unknown email (no enumeration). |
| A8 | `auth-password-reset-complete.yaml` | Reset link → set new password → login with new password works; old password rejected. |
| A9 | `auth-logout.yaml` | Logout clears session, returns to login, back-button can't restore session. |
| A10 | `auth-token-refresh.yaml` | After idle period exceeding access token TTL, app silently refreshes and continues working. |
| A11 | `auth-token-revoked.yaml` | If refresh token is invalidated server-side, app boots back to login gracefully. |

### Phase B — Admin Onboarding & Member Approval

| # | Flow | What it proves |
|---|---|---|
| B1 | `admin-dashboard.yaml` | Admin dashboard renders with metrics, no crash on empty state. |
| B2 | `admin-approve-member.yaml` | Pending member from A2 is visible; approve → member's `registration_status` flips to `approved`; member can now log in. |
| B3 | `admin-reject-member.yaml` | Reject path shows confirmation, persists rejection reason, member sees rejection state on next login. |
| B4 | `admin-search-members.yaml` | Search by name/email returns the right slice; empty result shows the empty state. |
| B5 | `admin-suspend-member.yaml` | Suspended member cannot log in / cannot create bookings. |

### Phase C — Member Profile & Addresses

| # | Flow | What it proves |
|---|---|---|
| C1 | `member-edit-profile.yaml` | Update name/contact persists to DB; reflected on next login. |
| C2 | `member-add-address.yaml` | Add address → appears in list → set as default. |
| C3 | `member-edit-address.yaml` | Edit address persists; default flag transfers correctly when changed. |
| C4 | `member-delete-address.yaml` | Delete confirmation; default address can't be deleted without picking a new default. |
| C5 | `member-address-validation.yaml` | Address outside coverage zone is flagged before save. |

### Phase D — Booking Creation (Member)

| # | Flow | What it proves |
|---|---|---|
| D1 | `member-book-happy-path.yaml` | Three-step booking wizard completes; success screen shows ref code; `orders` row exists with `confirmed` status; `order_status_history` has the initial entry. |
| D2 | `member-book-resume-step.yaml` | Backgrounding mid-wizard preserves form state on return. |
| D3 | `member-book-validation-past-date.yaml` | Past pickup date is rejected with a clear message. |
| D4 | `member-book-validation-out-of-zone.yaml` | Pickup or dropoff outside coverage zone is rejected before submit. |
| D5 | `member-book-validation-recipient.yaml` | Missing recipient contact / invalid format blocks submit. |
| D6 | `member-book-pickup-eq-dropoff.yaml` | Same-address pickup and dropoff is rejected. |
| D7 | `member-book-time-window.yaml` | Each time-window option (morning/afternoon/evening) persists correctly. |
| D8 | `member-book-from-saved-address.yaml` | Picking a saved address auto-fills lat/lng/address fields. |
| D9 | `member-book-multiple-active.yaml` | Member can have multiple active bookings; each appears in the list with the correct status. |

### Phase E — Order Lifecycle (Admin → Rider → Member)

This is the spine of the system. Run as one chained sequence.

| # | Flow | What it proves |
|---|---|---|
| E1 | `admin-batch-generate.yaml` | Admin generates batches for date X; the booking from D1 is included; `batches` and `stops` rows created; clustering ran. |
| E2 | `admin-batch-detail.yaml` | Batch detail shows stop list in route order; map renders. |
| E3 | `admin-batch-assign-rider.yaml` | Batch assignment to a rider creates the link; rider profile shows the assignment. |
| E4 | `admin-batch-reassign.yaml` | Reassigning a batch to a different rider updates everywhere; original rider no longer sees it. |
| E5 | `admin-batch-regenerate.yaml` | Regenerating a date that already has a batch handles existing batches sanely (replace vs. error — depends on product spec, document actual behavior). |
| E6 | `rider-receive-assignment-notification.yaml` | Push notification fires on assignment; tapping it deep-links to today's route. |
| E7 | `rider-route-today.yaml` | Rider sees today's stops in correct order; ETA per stop visible. |
| E8 | `rider-status-picked-up.yaml` | Pickup status update advances order; member's tracking screen reflects it (realtime). |
| E9 | `rider-status-in-transit.yaml` | In-transit transition; member sees rider location update if live tracking is on. |
| E10 | `rider-status-arrived-at-hub.yaml` | Arrived-at-hub status; relevant for cross-hub flows. |
| E11 | `rider-status-out-for-delivery.yaml` | Out-for-delivery transition; member receives notification. |
| E12 | `rider-pod-capture-happy.yaml` | POD: camera permission granted → photo → signature → recipient name → upload to storage → order marked `delivered`. |
| E13 | `rider-pod-camera-permission-denied.yaml` | Permission denied path shows recovery CTA, doesn't crash. |
| E14 | `rider-pod-retry-on-network-failure.yaml` | POD upload fails → retry succeeds → only one POD row in DB. |
| E15 | `rider-pod-failed-delivery.yaml` | Failed delivery path: recipient unavailable, photo + reason → status `delivery_failed` (or whatever the schema defines). |
| E16 | `member-sees-delivered.yaml` | Member opens the order → status `delivered` → full timeline rendered → POD photo viewable. |
| E17 | `member-receives-delivery-notification.yaml` | Notification list includes delivered entry; mark-as-read works; unread count decrements. |

### Phase F — Cancellation & Negative Paths

| # | Flow | What it proves |
|---|---|---|
| F1 | `member-cancel-confirmed.yaml` | Cancel before pickup → status `cancelled`; rider's batch updates if already assigned. |
| F2 | `member-cancel-after-pickup-rejected.yaml` | Cancel button is disabled / errors after pickup; UI explains why. |
| F3 | `member-cancel-double.yaml` | Cancelling an already-cancelled order is a no-op with a clear message. |
| F4 | `admin-cancel-on-behalf.yaml` | Admin can cancel any order with a reason; reason persists in history. |
| F5 | `rider-status-invalid-transition.yaml` | Rider attempting a non-allowed transition (e.g. `delivered` → `picked_up`) is blocked client-side and server-side. |
| F6 | `member-cannot-see-others-orders.yaml` | RLS verification: member A cannot fetch member B's order even with a guessed ID. |
| F7 | `rider-cannot-update-others-batch.yaml` | RLS: rider X cannot mutate orders in rider Y's batch. |
| F8 | `member-book-suspended-account.yaml` | Suspended member cannot create a booking. |

### Phase G — Realtime & Notifications

| # | Flow | What it proves |
|---|---|---|
| G1 | `realtime-status-pushes-to-member.yaml` | With member screen open, rider status update appears within N seconds without manual refresh. |
| G2 | `realtime-rider-location.yaml` | Rider location updates stream to admin dashboard / member tracking. |
| G3 | `notification-tap-deep-link.yaml` | Tapping a push notification opens the correct screen even from cold start. |
| G4 | `notification-mark-all-read.yaml` | Bulk mark-as-read works; badge count clears. |
| G5 | `notification-foreground-banner.yaml` | In-app notification appears as a banner when received in foreground. |

### Phase H — Cross-Cutting Edge Cases

| # | Flow | What it proves |
|---|---|---|
| H1 | `network-offline-booking.yaml` | Booking attempt while offline shows a clear error, no half-saved state. |
| H2 | `network-flaky-pod-upload.yaml` | Toggle airplane mode mid-upload → app retries / queues → eventually succeeds. |
| H3 | `app-killed-during-booking.yaml` | Force-killing the app mid-wizard → reopen → no orphan rows in DB. |
| H4 | `permissions-location-denied.yaml` | Rider denies location permission; app explains impact, doesn't crash. |
| H5 | `permissions-notification-denied.yaml` | Notification permission denied; in-app delivery still works. |
| H6 | `device-time-skew.yaml` | Device clock 1h off → server timestamps still authoritative; UI doesn't show "future" events. |
| H7 | `large-batch.yaml` | Generate batch with 30+ stops → route page renders, no UI freeze, scrolling smooth. |
| H8 | `pagination-orders.yaml` | Member with 50+ orders sees pagination/scroll loading correctly. |
| H9 | `concurrent-status-update.yaml` | Two devices updating same order simultaneously — server resolves consistently, UI converges. |
| H10 | `i18n-long-strings.yaml` | Long names/addresses don't break layout (overflow handled). |

### Phase I — Cleanup

| # | Flow | What it proves |
|---|---|---|
| I1 | `99-cleanup-verify.yaml` | After reset, no rows tagged with `test_run_id` remain in `orders`, `batches`, `stops`, `notifications`, `profiles` (except seeded). |

---

## 6. Multi-Device Variants

A few flows in Phase G genuinely need two devices/sessions live at once (member watching while rider acts). Two options:

1. **Two emulators in parallel**, orchestrated by a wrapper script that runs Maestro on each with synchronization checkpoints (member opens tracking → script signals rider → rider acts → member assertions resume).
2. **Mock the second role via direct API call** while the UI under test is the first role. Simpler, but only tests one side's UX.

Recommend (1) for the realtime flows specifically (G1, G2, G3) and (2) everywhere else.

---

## 7. Implementation Checklist

Before flows can run, the following code changes are needed:

### Backend
- [ ] `POST /admin/test/reset` endpoint, env-gated by `ENABLE_TEST_RESET`. Accepts `test_run_id`, deletes tagged rows across `orders`, `stops`, `batches`, `order_status_history`, `proof_of_delivery`, `notifications`, and any test-tagged profiles.
- [ ] Add `test_run_id` propagation: when present in request header `X-Test-Run-Id`, write it into `remarks` (or a dedicated nullable column) on every row created downstream of that request.
- [ ] Confirm `/admin/batches/generate` is idempotent or document its non-idempotent behavior in flow E5.

### Mobile
- [ ] `Key()` props on: login email/password fields, login submit, register form fields, booking-step-1/2/3 fields, booking submit, order list items, order detail status pill, cancel button, rider stop list items, status update buttons, POD camera button, POD photo confirm, POD signature pad, notification list items, logout button.
- [ ] Read `--dart-define=ENV` and forward `X-Test-Run-Id` header from a known location (env file or shared pref set on first launch) on every API request.
- [ ] Make sure deep links from notifications work from cold start (currently unverified).

### Test infrastructure
- [ ] `flows/` directory at repo root with the YAML files listed in §5.
- [ ] `e2e/helpers/db-assert.ts` — service-role Supabase client wrapper with `expectOrderStatus(orderId, status)`, `expectStopCount(batchId, n)`, etc.
- [ ] `run-e2e.ps1` orchestrator (steps in §4).
- [ ] CI job (separate from the fast suite) that runs nightly + on release branches.

---

## 8. What's Out of Scope (Document, Don't Test)

State explicitly so reviewers don't expect coverage:

- Visual regression / pixel diffs.
- Accessibility audits (TalkBack, VoiceOver) — separate manual pass.
- Load and stress testing.
- iOS-specific flows beyond a single sanity run (covered on Android primary).
- Payment flows (not yet in scope per Sprint 1 baseline).
- Cross-version upgrade scenarios.

---

## 9. Maintenance

A flow is allowed to be flaky **once**. The second failure of the same flow without a real bug behind it triggers either a fix or removal — flaky tests that stay flaky train the team to ignore failures, which is worse than no test.

When a product feature changes:
1. Update the flow in the same PR.
2. If a flow becomes obsolete, delete it; do not skip-mark it.
3. New features land with at least one happy-path flow before merging to `main`.

---

## 10. Open Questions

- Which endpoint assigns a batch to a rider? (Needed for E3.)
- Is the admin role a separate web dashboard or part of the Flutter app? (Determines whether Phase B uses Maestro or Playwright.)
- Failed-delivery state name in schema (E15): `delivery_failed`, `failed`, or different?
- Is `/admin/batches/generate` idempotent for a date with existing batches? (E5.)
- Is there a "rebook" or "reschedule" flow planned? (Not currently covered — add if yes.)
