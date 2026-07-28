# Handoff — Benign / Overlooked Logistics Features

**Date:** 2026-06-20
**Branch:** `batch-map-tasks-and-docs-reorg`
**Goal:** Audit the app for commonly-overlooked "table-stakes" logistics-app features
(profile editing, personalization, etc.) and implement the genuinely-missing ones in
priority order, checkpointing after each.

---

## 0. Context & method

The existing `docs/assessment/INDUSTRY-STANDARDS-GAP-ANALYSIS.md` (dated 2026-06-09)
is **stale** — the working branch has since built most of what it flagged as missing
(account self-service endpoints, saved addresses, notification prefs, reschedule, order
search, rider availability toggle, configurable pricing, analytics export, real
legal/help content). Statuses below were re-verified against current code, not that doc.

A fresh verification found these **genuinely still-missing** items, grouped into a
priority-ordered build list (the task list driving this work):

| # | Feature | Status |
|---|---------|--------|
| 1 | Ratings & reviews (member rates delivery/rider) | ✅ DONE |
| 2 | Profile photo / avatar across all roles | ✅ DONE |
| 3 | Customer-visible proof of delivery (polish/enhance) | ✅ DONE |
| 4 | Dark mode / theme toggle | ⏳ NEXT |
| 5 | Language / localization (English/Tagalog) | ⬜ TODO |
| 6 | Self-service account deletion / deactivation | ⬜ TODO |
| 7 | Favorite / frequent recipients book | ⬜ TODO |
| 8 | COD reconciliation surface (admin ledger) | ⬜ TODO |
| 9 | COD OTP verification at handoff | ⬜ TODO |
| 10 | In-app chat (rider / dispatch / customer) | ⬜ TODO |
| 11 | Multi-channel notifications (SMS / email) | ⬜ TODO |

---

## 1. Segue: fixed the two pre-existing failing backend suites

Before/around Feature 2 the user asked to fix the long-standing failing specs first.

**Root cause:** `status.service.spec` + `pickup-proof.service.spec` were un-migrated to
the newer `out_for_pickup` status machine. The real rider flow is
`assigned → out_for_pickup → (capture pickup proof) → picked_up → in_transit`, so proof
of pickup is submitted while the order is **`out_for_pickup`**, never directly from
`assigned`.

**Fixes:**
- `backend/src/modules/pickup-proof/pickup-proof.service.ts` — idempotency/retry guard
  referenced the stale pre-pickup status `'assigned'`; changed to `'out_for_pickup'`.
  (Genuine correctness fix: a retry where proof saved but the status update failed now
  correctly re-attempts the transition instead of returning early.)
- `backend/src/modules/status/status.service.spec.ts` — migrated two specs' seed status
  `assigned` → `out_for_pickup`.
- `backend/src/modules/pickup-proof/pickup-proof.service.spec.ts` — same seed migration.

**Result:** full backend suite green — **16 suites / 74 tests** (was 2 failed).

> Still outstanding (out of scope): 3 **Flutter** test files fail to compile because
> `SessionNotifier` now needs 2 ctor args.

---

## 2. Feature 1 — Ratings & reviews ✅

Member rates a delivered booking once (1–5 stars + optional comment); rating is
attributed to the rider who delivered it (via the POD's `riderId`); rider's average
surfaces on their profile.

**Backend**
- `store/types.ts` — new `Rating` entity.
- `store/app.store.ts` — `ratings[]` collection + `createRating` / `getRatingForOrder` /
  `listRatingsForRider`; included in `resetTestRun` cleanup.
- Dual-mode repo: `repositories/rating.repository.ts` (+ `.memory.ts`, `.supabase.ts`),
  registered in `repositories/repositories.module.ts` and `repositories/testing.ts`.
- New `modules/rating/` (module + service + controller + `dto/create-rating.dto.ts`):
  - `POST /bookings/:id/rating` (member, delivered-only, one-per-order)
  - `GET /bookings/:id/rating`
  - `GET /riders/:id/rating-summary` (average + count)
- `modules/booking/booking.service.ts` — `getBooking` now returns `rating` + `canRate`.
- `modules/rider/rider.service.ts` — `getProfile` now returns `ratingAverage` +
  `ratingCount`.
- Registered `RatingModule` in `app.module.ts`.
- Unit tests: `modules/rating/rating.service.spec.ts` (rate-once, delivered-only,
  average updates) — 3 passing.

**Mobile**
- `models/app_models.dart` — `BookingRating` model; `rating` + `canRate` on
  `BookingDetail`; `ratingAverage` + `ratingCount` on `RiderProfileSummary`.
- `services/backend_repository.dart` — `rateBooking()`.
- `screens/member/booking_detail_screen.dart` — interactive star-rating card on
  delivered bookings (`_RateDeliveryCard`) + submitted-rating display
  (`_SubmittedRatingCard`).
- `screens/rider/rider_profile_screen.dart` — rider average shown in header.

**Supabase migration to apply:** `backend/supabase/patches/2026-06-20-ratings.sql`
(table + RLS: sender read/write, rider read, admin all).

---

## 3. Feature 2 — Profile photo / avatar ✅

Tappable avatar on all three profile headers → camera/gallery → upload → save. Uses the
same Supabase-backed upload + signed-URL pipeline as every other photo in the app
(POD/pickup/DCPH). In memory/demo mode it gracefully shows initials (uploads require
Supabase mode, consistent with all existing photos).

**Backend**
- `store/types.ts` — `avatarPath?` on `Profile`.
- `repositories/profile.repository.supabase.ts` — `avatar_path` row/patch/create mapping.
- `modules/upload/dto/upload-image.dto.ts` + `upload.controller.ts` — added `'avatars'`
  bucket to the allowed image buckets.
- `modules/account/dto/update-profile.dto.ts` — fields now optional + new `avatarPath`.
- `modules/account/account.service.ts` — injects `UploadService`; `getMe` and
  `updateMyProfile` return a signed `avatarUrl`; `updateMyProfile` is now a partial patch
  (avatar can be set without re-sending name/contact).
- `modules/account/account.module.ts` — imports `UploadModule`.
- `supabase/storage.sql` — added private `avatars` bucket.

**Mobile**
- `models/app_models.dart` — new `AccountProfile` model (`avatarUrl`).
- `services/backend_repository.dart` — `me()` getter; `updateMyProfile` extended with
  `avatarPath` (and name/contact now optional).
- `widgets/profile_avatar.dart` — **new** reusable `EditableProfileAvatar` (fetch /me,
  show photo or initials, camera badge, pick→upload→save→refresh).
- Wired into member/rider/admin profile headers; removed now-dead `_initials` helpers.

**Supabase migration to apply:** `backend/supabase/patches/2026-06-20-profile-avatar.sql`
(adds `avatar_path` column + `avatars` bucket).

---

## 4. Feature 3 — Customer-visible POD (polish) ✅

Core already existed (booking detail rendered POD photo + signature + amount with signed
URLs). Enhancements:
- **Surfaced the POD GPS geotag** — backend already returned `latitude`/`longitude` (via
  `...pod` spread in `getBooking`) but the mobile `PodSummary` model dropped them. Now
  parsed and shown as a compact lite-mode map (green "Delivered here" marker) + coordinates
  + "Open in Maps". New customer visibility, **no backend change required**.
- **Prominent "Delivered successfully" banner** (teal, check, timestamp) at the top of the
  POD card.

**Files (mobile only):**
- `models/app_models.dart` — `PodSummary` gains `latitude`/`longitude` + `hasLocation`.
- `screens/member/booking_detail_screen.dart` — enhanced `_PodSection` + new
  `_PodLocationPreview` widget.

---

## 5. Verification status

- **Backend:** `cd backend && npx jest` → 16 suites / 74 tests passing.
- **Mobile:** `flutter analyze` clean on all changed files. (Repo-wide analyze still shows
  6 pre-existing infos/warnings in untouched files + the 3 known `SessionNotifier` test
  compile failures.)
- **Type-check:** `npx tsc --noEmit` shows only the pre-existing `booking.service.spec.ts`
  Batch/Stop-shape errors (un-migrated test fixtures, not blocking jest).

### Supabase patches to apply before testing these on a live DB
1. `backend/supabase/patches/2026-06-20-ratings.sql`
2. `backend/supabase/patches/2026-06-20-profile-avatar.sql`
(Both are idempotent; `storage.sql` was also updated with the `avatars` bucket.)

---

## 6. Remaining work (Features 4–11) — plan notes

- **4. Dark mode / theme toggle** — add `themeMode` persisted via `shared_preferences`,
  a dark `ThemeData`, and a toggle in profile settings for all roles. Mobile-only.
- **5. Localization (EN/Tagalog)** — add `flutter_localizations` + `AppLocalizations`
  scaffold + ARB files; language toggle persisted locally. (`intl` already present, used
  only for dates today.)
- **6. Self-service account deletion/deactivation** — `DELETE /me` (or deactivate) with
  password confirm; UI in profile Account Settings. App-store compliance item.
- **7. Favorite / frequent recipients** — reusable recipient contacts (name/phone/address)
  in booking; distinct from the member's own saved addresses. New dual-mode repo + table.
- **8. COD reconciliation ledger** — `cod_reconciliation` record on COD POD (expected vs
  collected, state open/settled/written_off), `PATCH settle`, admin reconciliation list.
- **9. COD OTP at handoff** — generate OTP when COD order goes `out_for_delivery`, notify
  recipient, require matching OTP on POD submit for COD orders.
- **10. In-app chat** — `messages` table + POST/GET endpoints, realtime delivery, chat
  screen reachable from a stop/order.
- **11. Multi-channel notifications (SMS/email)** — channel registry behind a provider
  interface (stub SMS/email), consulting existing notification preferences.

### Conventions to follow (established this session)
- Every new table/entity = dual-mode repo (`*.repository.ts` + `.memory.ts` +
  `.supabase.ts`), registered in `repositories.module.ts` **and** `repositories/testing.ts`,
  plus a `backend/supabase/patches/<date>-*.sql` migration with RLS.
- New service constructor deps must be added to any `*.spec.ts` that wires that service
  via the in-memory testing providers (otherwise Nest DI fails in tests).
- Mobile uploads/photos only function in Supabase persistence mode (memory mode degrades
  gracefully).
