# Handoff — Renier Express 50% Demo Stabilization

**Last updated:** 2026-05-07
**Branch:** `justinn`
**Working directory:** dirty; current local changes are intentional and not committed.

This is the single operational handoff for the 50% defense demo. The full
spec for each item lives in `50-PERCENT-PLAN.md` (build instructions, contracts,
test criteria). This document tracks **state, gaps, and what to do next.**

## Current Reality Check

Use this snapshot before reading the older session logs below.

- The codebase is the source of truth.
- This file contains historical session notes. Some older entries describe target-state AI/GPS/UI work more optimistically than the current surfaced product.
- For current-state context, pair this file with:
  - `Context Files/RenierExpress_Master_Context_v7.md`
  - `Context Files/RenierExpress_Technical_Specification_v3.md`
  - `Context Files/Renier_Express_Operational_Workflows_v3.md`
  - `50-PERCENT-PLAN.md`

Most important current caveats:

- GPS tracking is only partially surfaced end-to-end. REST write/latest-read exists, but continuous live trip streaming is not fully implemented.
- AI backend endpoints exist, but forecast/ETA are not fully surfaced across the current mobile UI.
- Intraday accept/decline exists, but auto-timeout and route-delay threshold enforcement are still missing.

---

## Ground Rules for the Next Agent

- Always compare mobile screens against the prototype screenshots in `Context Files/screenshots/`.
- For rider work, use `Context Files/screenshots/Rider/` first.
- Keep API contracts stable unless a plan item explicitly requires a change.
- Preserve the in-memory default behavior while extending Supabase-backed paths coherently.
- Run the verification commands at the bottom of this document after any meaningful change.

---

## Latest Session Changes (Session 23)

### Registration fix - Supabase profile schema drift for DCPH ID photos

**Backend files:**
- `backend/supabase/patches/2026-05-08-profile-dcph-id-photo-path.sql`
- `backend/src/repositories/profile.repository.supabase.ts`
- `backend/src/repositories/profile.repository.supabase.spec.ts`

**Problem source**

- The registration flow now uploads the DCPH ID photo successfully before auth exists, but member creation still failed in Supabase mode when writing the resulting path into `profiles.dcph_id_photo_path`.
- The repository contract, DTOs, and canonical `backend/supabase/schema.sql` already expect that column.
- The active/live Supabase project is missing the column or serving a stale PostgREST schema cache, so inserts fail with:
  - `Could not find the 'dcph_id_photo_path' column of 'profiles' in the schema cache`

**Approaches considered**

- Ignore/store nothing when the column is missing.
  - Rejected because the user’s chosen DCPH-photo verification method would lose the uploaded proof entirely.
- Make the backend silently retry without `dcph_id_photo_path`.
  - Rejected for the same reason: it would let registration proceed while discarding the verification artifact.
- Add an idempotent live-schema patch and make the backend surface a targeted remediation message when that patch is missing.
  - Chosen because it preserves the intended registration behavior, matches the repo’s existing Supabase patch pattern, and keeps the fix coherent end-to-end.

**Fix implemented**

- Added `backend/supabase/patches/2026-05-08-profile-dcph-id-photo-path.sql`.
  - `ALTER TABLE profiles ADD COLUMN IF NOT EXISTS dcph_id_photo_path TEXT`
  - backfills from a legacy `dcph_id_photo_url` column if one exists
  - `NOTIFY pgrst, 'reload schema'` so PostgREST picks up the new column immediately
- Updated `SupabaseProfileRepository` so create/update operations detect this specific missing-column drift and throw a targeted message:
  - apply `backend/supabase/patches/2026-05-08-profile-dcph-id-photo-path.sql`
  - restart the backend
- Added a regression test proving the repository now reports the actionable patch message instead of leaking the raw schema-cache failure.

**Important operational note**

- This code change prepares the fix, but the live/shared Supabase project still needs the SQL patch applied before DCPH-photo registration will work in Supabase mode.

**Verification completed this session**

- `cd backend && npm test -- --runInBand src/repositories/profile.repository.supabase.spec.ts src/modules/auth/auth.service.supabase.spec.ts`
- `cd backend && npm run build`

---

## Latest Session Changes (Session 22)

### Registration fix - DCPH ID upload no longer fails before auth exists

**Backend files:**
- `backend/src/modules/upload/upload.controller.ts`
- `backend/src/modules/upload/upload.controller.spec.ts`

**Mobile files:**
- `mobile/lib/services/upload_service.dart`
- `mobile/lib/screens/auth/register_screen.dart`

**Problem source**

- Member registration uploads the DCPH ID photo before the account/session exists.
- The register screen was calling the authenticated `/upload/image` endpoint with an empty access token.
- `AuthGuard` correctly rejected that request with `Missing bearer token`, so photo-first registration could never complete.

**Fix implemented**

- Added a dedicated public endpoint: `POST /upload/registration/dcph-id`.
- This route is intentionally narrow:
  - no auth required
  - only accepts the registration photo file
  - always stores into the locked `dcph-ids` bucket through the existing `UploadService` validation path
- Kept the existing authenticated `/upload/image` and `/upload/signature` routes protected with method-level guards, so rider/member operational uploads still require auth.
- Updated the Flutter registration flow to use the dedicated registration upload method instead of calling `/upload/image` with an empty bearer token.

**Why this approach**

- Safer than making `/upload/image` partially anonymous, because it does not widen access to item/POD/pickup uploads.
- Much smaller and lower-risk than redesigning registration into a multipart auth flow.
- Preserves existing registration DTO/controller contracts while fixing the broken DCPH-photo path end-to-end.

**Verification completed this session**

- `cd backend && npm test -- --runInBand src/modules/upload/upload.service.spec.ts src/modules/upload/upload.controller.spec.ts`
- `cd backend && npm run build`
- `cd mobile && flutter analyze lib/screens/auth/register_screen.dart lib/services/upload_service.dart`

---

## Latest Session Changes (Session 21)

### UI clarity pass - delivery wording, stop counts, and header alignment

**Mobile files:**
- `mobile/lib/widgets/app_ui.dart`
- `mobile/lib/screens/member/booking_detail_screen.dart`
- `mobile/lib/screens/rider/delivery_execution_screen.dart`
- `mobile/lib/screens/rider/delivery_pod_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`

**1. Delivery details wording simplified**

- Removed redundant `Ordered by` wording where it duplicated the sender/owner context.
- In booking detail and rider execution ownership sections, the primary label is now `Delivered To`, using the recipient name.
- `Sender` is retained as the secondary ownership/contact label.
- Rider POD summary no longer repeats `Ordered by` under the recipient header.
- Admin batch stop cards now keep `Recipient` + `Sender` without the duplicate `Ordered by` line.

**2. Batch count language corrected**

- Batch cards now use `stops` instead of `deliveries` when showing the total count.
- Added compact pickup/delivery breakdown pills on batch cards so admins can quickly see the split without opening the batch.
- Color treatment follows the current visual language:
  - pickups -> teal/green
  - deliveries -> primary/red
- The same `stops` wording was applied in the batch preview/detail surfaces for consistency.
- Admin batch management cards were then refined again to be more linear and less cluttered:
  - rider name sits directly under the batch code
  - hub/location sits below the rider
  - stop totals now read inline like `19 stops    6 | 13` instead of using two large breakdown pills
  - spacing between the total number and the word `stops` was loosened slightly for readability

**3. Shared header alignment tightened**

- `CenteredTitleBar` was adjusted so the back button sits visually on the far-left edge instead of feeling grouped with the centered title.
- The shared header now reserves side space more deliberately, which keeps long titles centered while leaving cleaner separation from leading/trailing actions.
- Admin batch detail now passes a wider trailing reservation so edit/menu actions do not crowd the centered title.

**UI direction to preserve going forward**

- Prioritize presentable, easy-to-scan mobile screens over cramming extra context into one block.
- Prefer clear labels and obvious indicators instead of duplicate metadata.
- When counts have multiple meanings, show both the total and the important split in a lightweight way.
- Keep headers visually balanced: back/navigation controls should read as navigation, not as part of the title.
- Use color to clarify meaning, but avoid clutter or chip overload.

---

## Latest Session Changes (Session 20)

### Rider UI polish — filter overflow, coverage zones, earnings calendar

**Mobile files:**
- `mobile/lib/screens/rider/rider_delivery_history_screen.dart`
- `mobile/lib/screens/rider/rider_profile_screen.dart`

**1. Filter sheet overflow fixed (`rider_delivery_history_screen.dart`)**

`_showFilterSheet` was using `Column(mainAxisSize: MainAxisSize.min)` with no height bound, causing a "BOTTOM OVERFLOWED" render error when the batch list was long. Fixed by wrapping the options list in `ConstrainedBox(maxHeight: 0.45 × screenHeight)` + `ListView(shrinkWrap: true)`. When items fit, the sheet stays compact; when they overflow, the list scrolls within the cap.

**2. Coverage zones collapsible (`rider_profile_screen.dart`)**

The zone chip wrap now shows only the first 3 zones by default (collapsed). A tappable `+N more` chip expands to show all zones; a `Show less` chip collapses back. Collapse state is local (`_zonesExpanded`). If there are 3 or fewer zones, no toggle is shown. The "Rider since" label placement is unchanged.

**3. Earnings overview redesigned (`rider_profile_screen.dart`)**

Replaced the `ChoiceChip` row + two-stat block with a new `_EarningsOverview` stateful widget. Changes:
- Range tabs are now custom animated pill buttons in a `SingleChildScrollView` row (Day / Week / Month / Year / All)
- A prev/next navigator (`<` / `>`) appears for all range modes except All, allowing the rider to scroll back through historical periods. The `>` button is disabled when already on the current period.
- **Month view**: renders a 7-column calendar grid (Mon–Sun headers, day cells). Days with completed deliveries are highlighted with a teal filled circle; today is highlighted with a light-red tint.
- **Week view**: 7 mini vertical bar columns (Mon–Sun) with height proportional to delivery count per day; today's column label is red.
- **Year view**: 12 monthly mini bars (Jan–Dec) with current month in full teal and past months at 45% opacity.
- **Day / All views**: show only the stat block (no visual chart).
- Stats row at the bottom always shows delivered count + PHP earnings (count × PHP 50 commission, matching prior logic).

### Verification completed this session

- `cd mobile && flutter analyze lib/screens/rider/rider_profile_screen.dart lib/screens/rider/rider_delivery_history_screen.dart` → no issues

---

## Latest Session Changes (Session 19)

### Admin Manage screen — card layout polish

**File changed:** `mobile/lib/screens/admin/admin_orders_screen.dart`

Three targeted UI fixes applied:

**1. Rider Management — status accent color is now explicit**
Added `'available'` as an explicit case in `_statusPalette` (previously fell through to the generic default). Colors remain the same (`surfaceAlt` bg / `textSecondary` accent) but the intent is now documented in code. On-route = teal, offline = amber, available = neutral warm-gray — matching the design spec left-border convention.

**2. Order Management — card layout redesigned**
`_AdminOrderManagementCard` rebuilt without prototype reference:
- **Before:** ref code, then sender→recipient string, then route, then date at bottom, then status pill at bottom (status buried)
- **After:** ref code + status pill on the same top row (most-important info first), route line with route icon, sender→recipient line with person icon, date + batch ID pill in a compact bottom row with calendar icon
- Replaced `->` with `→` in route string

**3. Member Management — card layout redesigned**
`_MemberManagementCard` rebuilt, removing the compact/non-compact branching:
- **Before:** avatar + details column, status + actions column opposite side, booking stats below — two-column layout that was tricky on narrow screens
- **After:** avatar + name + status pill stacked in header row, contact info lines below, booking count + last activity in a single stats row, action buttons (Approve/Reject/Suspend/Reactivate) below a divider — consistent single layout for all widths

---

## Latest Session Changes (Session 18)

### Backend perf: batch generation no longer blocks the event loop during Python calls

**Backend files:**
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/batch/batch.service.spec.ts`
- `backend/src/modules/route/route.service.ts`
- `backend/src/modules/route/route.service.spec.ts`

Four specific bottlenecks were eliminated from `POST /admin/batches/generate`:

1. **Both hub Python clusterings now run in parallel** — replaced `execFileSync` (blocking) with async `execFile` in `batch.service.ts`. The Bulacan and Makati DBSCAN Python processes are now launched concurrently via `Promise.all`. When Python is available, this cuts clustering time roughly in half (two ~1s Python startups in parallel instead of serial).

2. **All batch DB creates now run in parallel** — the old code did `await this.batches.create()` in a sequential `for` loop across both hubs. Batch plans for all hubs are now collected first, then created via `Promise.all`. For a typical 6-batch day this removes ~5 sequential DB round-trips.

3. **Route optimization subprocess is now async** — replaced `execFileSync` with async `execFile` in `route.service.ts` `buildRoutePlan()`. Since `seedDraftRoute` is already called in parallel for all batches (`Promise.all`), the Python OR-Tools processes for multiple batches now truly run concurrently at OS level instead of serializing through the Node.js event loop.

4. **Stop sequence writes inside `seedDraftRoute` and `optimize` are now parallel** — the sequential `for` loop updating each stop's `routeSequenceIndex` was replaced with `Promise.all`. For a 16-stop batch this eliminates 15 serial DB round-trips.

Implementation notes:

- `runClusterFallback` (pure JS DBSCAN) is unchanged — the async path only affects the Python subprocess. When Python is unavailable, the JS fallback runs synchronously inside the Promise wrapper, which is still correct and fast enough.
- Cross-hub rider load tracking is preserved: rider assignment for both hubs still happens sequentially so that bulacan batch assignments correctly factor into makati load scoring.
- `clusterLabel` is now assigned by global plan index (0, 1, 2, ... across both hubs) rather than per-hub offset. Behavior is equivalent — labels are unique within a date.
- A random suffix was added to the temp JSON filename for clustering to prevent any collision when both hub processes write input files simultaneously.
- Both `batch.service.spec.ts` and `route.service.spec.ts` mocks updated: `execFileSync` mock replaced with callback-based `execFile` mock. All 11 tests pass.

### Verification completed this session

- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand src/modules/batch/batch.service.spec.ts src/modules/route/route.service.spec.ts`

---

## Latest Session Changes (Session 17)

### Auth/register update: stricter input validation and DCPH-first verification flow
**Backend files:**
- `backend/src/modules/auth/dto/register.dto.ts`
- `backend/src/modules/auth/auth.service.ts`
- `backend/src/modules/auth/auth.service.spec.ts`
- `backend/src/modules/auth/auth.service.supabase.spec.ts`
- `backend/test/app.e2e-spec.ts`

**Mobile files:**
- `mobile/lib/screens/auth/register_screen.dart`

**Docs updated:**
- `Context Files/Design Files/02-Admin Screens.md`
- `Context Files/Design Files/03-Member Screens.md`
- `Context Files/Design Files/06- User Process Flows.md`
- `Context Files/RenierExpress_Master_Context_v7.md`
- `Context Files/RenierExpress_Technical_Specification_v3.md`
- `50-PERCENT-PLAN.md`

This session tightened the member registration contract and aligned the form
with the latest requested verification flow.

Behavior after this change:

- full name now rejects numbers and only allows letters with standard
  separators such as spaces, apostrophes, and hyphens
- email must be valid before the request is sent
- phone number must be a Philippine mobile number in `09XXXXXXXXX` or
  `+639XXXXXXXXX` format
- password now requires at least 8 characters plus uppercase, lowercase,
  number, and special character; the register screen shows those criteria
- registration now requires one verification path before submit:
  - primary: upload a DCPH ID photo
  - fallback: enter a valid admin invite code if no photo is available
- the register screen now places the DCPH verification section above personal
  information and removes the obsolete Facebook profile field entirely

Implementation notes:

- backend DTO validation now trims and normalizes incoming register payloads
- `AuthService.register()` now rejects requests that have neither a DCPH photo
  nor an invite code
- backend auth E2E now boots with the same global validation pipe as production
  so register validation is covered in the API path
- registration-related context docs were updated so future sessions do not fall
  back to the old Facebook/invite-link guidance

### Verification completed this session

- `cd backend && npm test -- --runInBand src/modules/auth/auth.service.spec.ts src/modules/auth/auth.service.supabase.spec.ts`
- `cd backend && npm run build`
- `cd backend && npx jest --config ./test/jest-e2e.json app.e2e-spec.ts --runInBand`
- `cd mobile && flutter analyze`

---

## Latest Session Changes (Session 16)

### Sandbox seed update: orders now use broader corridor-style geography and mixed pickup/delivery dates
**Backend files:**
- `backend/scripts/seed-sandbox.ts`

This session rewrote the sandbox order generator so the seeded order pool feels
closer to real operations instead of looking like a few artificially tight
geographic clusters.

Behavior after this change:

- sandbox seeding now creates 72 confirmed orders spread across the same six
  rider territories already used by the canonical rider baseline
- each territory now uses multiple pickup and dropoff anchors across a wider
  corridor, with small deterministic coordinate jitter per order so stops do
  not stack on top of one another
- the order date mix is now intentionally split across:
  - carry-over deliveries: pickup yesterday, deliver on the sandbox day
  - same-day jobs: pickup and deliver on the sandbox day
  - next-day jobs: pickup on the sandbox day, deliver tomorrow
- this produces 96 current-day stops total, which yields 16 current-day stops
  per rider territory and keeps the seeded day safely above the requested
  minimum of 15 stops per rider when batches are generated for the sandbox day

Implementation notes:

- `SandboxOrder` now carries explicit `pickupDate` and `deliveryDate` values
  instead of one shared sandbox date
- stop seeding and order-history seeding now honor those distinct pickup and
  delivery dates
- the script summary output now reports same-day vs multi-day order counts and
  the current-day stop pool size

### Verification completed this session

- `cd backend && npm run build`

---

## Latest Session Changes (Session 15)

### Backend fix: daily batch generation now packs rider-assigned clusters into rider-count-led batches
**Backend files:**
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/batch/batch.service.spec.ts`

This session fixes the batching behavior where a single day with dozens of
stops could explode into many tiny 1-3 stop draft batches. The old flow still
used DBSCAN clusters as the direct batch-creation unit, so rider assignment only
changed who owned a cluster, not how many batches were generated.

Behavior after this change:

- DBSCAN and noise normalization still happen first; we still keep geographic
  clustering as the starting point
- rider scoring still prefers the best coverage-zone match and still accounts
  for riders who already have confirmed work that day
- after rider assignment, the service now packs all clusters assigned to the
  same rider into the fewest draft batches allowed by `max_stops_per_batch`
- this makes the generated batch count track available rider capacity much more
  closely instead of mirroring raw cluster count
- if multiple small clusters all belong to one rider and their combined stop
  count still fits within batch capacity, they now become one batch
- if the combined rider workload exceeds `max_stops_per_batch`, the service
  still splits it, but only into the minimum number of batches needed

Implementation notes:

- `assignClustersToRiders()` now includes a stronger penalty when assigning a
  cluster would force an additional draft batch for a rider
- new helper `packClustersIntoBatches()` groups the assigned clusters by rider
  and greedily packs them into capacity-bounded draft batches
- this session intentionally supersedes the older Session 12 behavior that kept
  same-rider clusters as separate batches

Regression coverage added:

- same-rider clusters now verify as one combined batch when capacity allows
- multiple assigned clusters now verify that they collapse to the minimum batch
  count allowed by `max_stops_per_batch`
- the existing north/central/south matching, isolated-noise handling, and
  overload spillover tests still pass

### Verification completed this session

- `cd backend && npm test -- --runInBand src/modules/batch/batch.service.spec.ts`
- `cd backend && npm run build`

---

## Latest Session Changes (Session 14)

### Live Supabase rider baseline expanded to six canonical riders
**Backend and docs files:**
- `backend/scripts/seed-supabase.ts`
- `backend/scripts/seed-demo-system.ts`
- `backend/scripts/seed-sandbox.ts`
- `backend/src/modules/batch/batch.service.ts`
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `AGENTS.md`
- `TUTORIAL-SEED-SANDBOX.md`

`npm run seed:supabase` now upserts six permanent canonical rider accounts in
Supabase Auth, `profiles`, and `rider_profiles`. The script does not delete
extra rider profiles. It reports the active rider count and prints any active
non-canonical riders so a human can decide whether they are real accounts.

Canonical rider logins, all using password `rider123`:

| Area | Email |
|---|---|
| Bulacan/Pampanga | `rider.north-luzon@renierexpress.local` |
| North Metro | `rider.north@renierexpress.local` |
| Central/East Metro + Rizal | `rider@renierexpress.local` |
| Makati/BGC | `rider.makati@renierexpress.local` |
| South Metro + Laguna | `rider.south@renierexpress.local` |
| Cavite | `rider.cavite@renierexpress.local` |

The backend and admin review-screen rider scoring now explicitly recognize
Rizal-side strings (`Rizal`, `Cainta`, `Taytay`, `Antipolo`) and Laguna-side
strings (`Laguna`, `San Pedro`, `Binan`, `Santa Rosa`, `Cabuyao`, `Calamba`).
Pampanga already maps to the Bulacan/north bucket, and Cavite strings continue
to map to south coverage.

`seed-demo-system.ts` and `seed-sandbox.ts` were updated so later demo/sandbox
seeding will not overwrite the canonical rider names and coverage zones. Sandbox
cleanup no longer treats `rider.south@renierexpress.local` as disposable.

Verification for this rider-baseline change:

- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand src/modules/batch/batch.service.spec.ts`
- `cd backend && npm run seed:supabase`

Live Supabase sync result: six canonical active riders were ensured, and the
script reported exactly 6 active rider profiles in the shared database.
`flutter analyze lib/screens/admin/admin_generate_batches_flow_screen.dart`
timed out after 180 seconds in this environment.

### Backend fix: sandbox clean-only now clears rider foreign keys before deleting sandbox-only rider profiles
**Backend files:**
- `backend/scripts/seed-sandbox.ts`

This session fixed the `npm run seed:sandbox -- --clean-only` failure that
could occur after sandbox testing when a sandbox-exclusive rider profile was
still referenced by operational tables.

Behavior after this change:

- cleanup still deletes `RE-SANDBOX-*` operational data first
- before deleting sandbox-exclusive profiles, cleanup now looks up any
  sandbox-exclusive rider profiles
- any `batches.assigned_rider_id` references to those rider profiles are set to
  `null`
- any `rider_locations` rows for those rider profiles are deleted
- rider profile deletion then proceeds without tripping the
  `batches_assigned_rider_id_fkey` constraint during `--clean-only`

Why this matters:

- sandbox seeding and sandbox cleanup are idempotent again for the rider path
- manual sandbox testing can leave rider assignments or location traces behind;
  cleanup now removes those direct rider-profile references before deleting the
  sandbox-only accounts

### Verification completed this session

- `cd backend && npm run build`
- `cd backend && npm run seed:sandbox -- --clean-only`

---

## Latest Session Changes (Session 13)

### Auth/UI change: invite codes replace invite links for the fast-track registration path
**Backend files:**
- `backend/src/modules/auth/auth.service.ts`
- `backend/src/modules/auth/auth.controller.ts`
- `backend/src/modules/auth/dto/register.dto.ts`
- `backend/src/modules/auth/auth.service.spec.ts`
- `backend/test/app.e2e-spec.ts`

**Mobile files:**
- `mobile/lib/services/backend_repository.dart`
- `mobile/lib/providers/session_provider.dart`
- `mobile/lib/screens/auth/register_screen.dart`
- `mobile/lib/screens/admin/admin_home_screen.dart`
- `mobile/lib/app.dart`
- `mobile/lib/config/test_keys.dart`

This session replaced the old invite-link UX with invite codes while preserving
the primary registration path.

Behavior after this change:

- admin now generates a one-time invite code instead of a shareable invite link
- generated invite codes are exactly 10 characters and always include:
  uppercase letters, lowercase letters, and numbers
- invite codes expire after 20 minutes
- invite codes are one-time use; after a successful registration they cannot be
  used again
- normal registration without an invite code still works and still results in
  `pending` approval
- registration with a valid invite code is auto-approved immediately

Implementation notes:

- `POST /admin/invite-codes` is now the primary endpoint used by mobile
- legacy aliases remain in place for compatibility:
  - `POST /admin/invites`
  - `GET /invites/:token`
  - `POST /auth/register/invite/:token`
- the internal storage/table naming is still `invite_links` /
  `invite_link_id` for compatibility; this session changed the behavior and UX,
  not the underlying table name
- register screen now has an optional invite code field; when present it is
  submitted to `/auth/register` as `inviteCode`
- admin home now shows/copies the code itself, not a deep link

What was deliberately preserved:

- DCPH/manual registration path remains intact for pending-member approval flow
- fast-track invite-code registrations do **not** trigger the "new pending
  registration" admin notification
- older backend invite routes were kept as aliases so downstream callers do not
  break immediately

### Regression/verification coverage added

- auth service unit tests now cover:
  - mixed-case 10-character invite code generation
  - 20-minute expiry window
  - auto-approval via valid invite code
  - used-code rejection
  - expired-code rejection
  - invite validation state reporting
- app E2E now covers:
  - admin invite-code generation
  - invite-code validation
  - approved registration via invite code
  - one-time-use enforcement

### Ongoing considerations

- user-facing copy now says "Invite Code", but internal DB/repository names
  still say `invite_links`; this is intentional for compatibility
- if future cleanup work wants to rename the DB artifacts too, that should be a
  separate schema migration task, not bundled with feature work

### Verification completed this session

- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand src/modules/auth/auth.service.spec.ts src/modules/auth/auth.service.supabase.spec.ts src/modules/batch/batch.service.spec.ts src/modules/route/route.service.spec.ts`
- `cd backend && npx jest --config ./test/jest-e2e.json app.e2e-spec.ts --runInBand`
- `cd mobile && flutter analyze`

### Verification note

- `npm run test:e2e -- --runInBand` is currently blocked by an unrelated stale
  assertion in `test/directions-api.e2e-spec.ts`: the test still expects the
  historical 25-point Google Directions request to fail, but Google now returns
  `OK` in this environment. The app E2E suite for auth/registration passed.

---

## Latest Session Changes (Session 12)

### Backend fix: compact rider batches and better south coverage
**Backend files:**
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/batch/batch.service.spec.ts`
- `backend/src/store/app.store.ts`
- `backend/scripts/seed-supabase.ts`
- `backend/scripts/seed-sandbox.ts`
- `backend/scripts/seed-demo-system.ts`

This session fixed the real root cause behind the bad rider suggestion in
Review Batches. The problem was not just the displayed rider label. Batch
generation itself could still create oversized cross-city draft batches in
two ways:

- if DBSCAN returned only noise, the service collapsed all noise stops into
  one synthetic cluster
- after rider scoring, separate geographic clusters assigned to the same rider
  were merged into one rider batch

Behavior after this change:

- isolated noise stops are no longer combined into one giant batch
- a noise stop is only merged into an existing cluster when it is genuinely
  nearby; otherwise it becomes its own single-stop cluster
- separate clusters stay separate batches even when the same rider is assigned
  to both
- south-area inference now explicitly recognizes Cavite / Imus / Bacoor /
  Dasmarinas as south coverage

Why this matters:

- a Makati-hub review batch should no longer stretch from Quezon City or north
  Metro all the way to Imus just because the stops were all "noise" or because
  the same rider was suggested for multiple clusters
- rider suggestion is now based on compact cluster batches rather than
  artificially merged city-spanning work

### Regression coverage added

New batch-service tests now verify:

- isolated north / central / south singleton stops generate separate batches
  instead of one cross-city noise batch
- two distinct clusters assigned to the same rider still remain two separate
  batches
- existing north / central / south rider matching still works
- overload spillover to a nearby lower-load rider still works

### Ongoing considerations

- The mobile Review Batches screen already uses the backend-assigned rider as
  the canonical suggestion. No new mobile code was required for this session.
- If using Supabase mode, rerun `cd backend && npm run seed:supabase` so the
  seeded South Rider coverage includes Cavite/Imus-area strings as well.

### Verification completed this session

- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand src/modules/batch/batch.service.spec.ts src/modules/route/route.service.spec.ts`
- `cd mobile && flutter analyze`

---

## Latest Session Changes (Session 11)

### UI Fixes: map card width, card list widths, Review Batches buttons, label renames
**Mobile files:**
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/screens/member/member_home_screen.dart`
- `mobile/lib/screens/member/member_orders_screen.dart`

**Batch detail map hero card** — wrapped `SurfaceCard` in `SizedBox(width: double.infinity)` and changed `Column` crossAxisAlignment to `stretch` so the map always fills edge-to-edge after save (was shrink-wrapping and leaving a right gap).

**Batch detail title** — `_buildContent()` now uses `_detail!.displayCode` (RE-2026…) instead of `_detail!.id` (UUID).

**Map hero overlay badges removed** — `InfoPill` row showing hub name + status was removed from the `IgnorePointer` overlay inside `_BatchHeroCard`; these are already shown in `_BatchMetaCard` below the date.

**Admin Manage tab card widths** — all four tab builders (`_buildBatchTab`, `_buildOrderTab`, `_buildMemberTab`, `_buildRiderTab`) changed from `CrossAxisAlignment.start` to `CrossAxisAlignment.stretch` so cards fill available width.

**Review Batches buttons** — replaced two `OutlinedButton` with `SizedBox(width:132)` with:
- "Assign Rider": `OutlinedButton.icon` + person icon, turns teal when rider selected; uses `Expanded`
- "View & Edit": `FilledButton.icon` + visibility icon; uses `Expanded`
- Both equal-width, no text wrapping

**Selected batch background** — alpha lightened: tint `0.08→0.04`, border `0.45→0.30`.

**Pluralize fix** — `_pluralize()` in generate_batches_flow_screen now capitalizes and handles "delivery→deliveries" correctly. Pills now show "12 Pickups" / "13 Deliveries".

**Ongoing Orders rename** — member home shows "Ongoing Orders (N)" with N = total active count (not just the 3 displayed). Previously showed `.length` after `.take(3)` which always capped at 3.

**Orders screen** — title changed from "Order History" → "Orders"; filter chip "Active" → "Ongoing".

### Saved Addresses feature (member booking)
**New file:**
- `mobile/lib/services/saved_address_storage.dart`

**Modified files:**
- `mobile/lib/models/app_models.dart` — added `SavedAddress` model with JSON serialization
- `mobile/lib/screens/member/create_booking_screen.dart` — full rewrite to add saved address UX

Feature summary:
- **Sender section** (pickup): always-visible teal chip at top; pre-fills name + phone from session; separate saved-sender address book per user
- **Recipient section** (delivery): same teal chip at top; separate saved-recipient address book
- **`_SavedAddressChip`** has three states: empty (teal outline + "Save… addresses"), has saved (teal outline + count), selected (solid teal + label + preview)
- **After booking**: screen pops first (no setState on disposed widget), then save-address dialogs appear on parent navigator context — this was the fix for the `_dependents.isEmpty` assertion crash
- **`_PendingSaveData`** struct captures form values before any navigation to avoid accessing disposed controllers
- **`SavedAddressStorage`** — SharedPreferences-backed, keyed `saved_addresses.{sender|recipient}.{userId}`, stores label/name/contact/address/lat/lng/remarks
- Each address book is independent (sender vs recipient)

### Verification completed this session

- `cd mobile && dart analyze lib/`

---

## Latest Session Changes (Session 10)

### Optimized stop sequencing with OR-Tools pickup-delivery constraints
**Backend files:**
- `backend/python/optimize.py`
- `backend/src/modules/route/route.service.ts`

The OR-Tools VRP solver was producing suboptimal stop sequences because it
completely ignored the `precedence_pairs` passed in the input payload. This
caused geographically close stops to be separated in the route — forcing the
rider to travel back and forth across the map instead of visiting nearby stops
sequentially.

Changes to `optimize.py`:
- Added a `Distance` dimension to the routing model
- Now reads `precedence_pairs` from the payload and registers them via
  `AddPickupAndDelivery` with cumulative distance constraints so OR-Tools
  natively enforces pickup-before-delivery ordering for same-order stops
- The solver now produces geographically optimal sequences that already satisfy
  precedence, rather than relying on the TypeScript post-hoc `enforcePrecedence`
  pass to fix violations (which disrupted the optimized order)

Changes to `route.service.ts` JS fallback:
- Replaced the simple nearest-neighbor greedy algorithm with nearest-neighbor
  plus 2-opt local search improvement
- The 2-opt pass iterates over all segment reversals, accepting swaps that
  reduce total route distance while still respecting pickup-before-delivery
  precedence for same-order stops
- This eliminates the back-and-forth routing pattern when Python/OR-Tools is
  unavailable

### Road-following polylines via OSRM fallback
**Mobile file:**
- `mobile/lib/services/maps_route_service.dart`

The route preview map was drawing straight lines through buildings and bodies
of water when the Google Maps Directions API key was not configured. The
`GoogleMapsRouteService` now falls back to the free OSRM (Open Source Routing
Machine) public API when no Google API key is available.

Behavior after this change:
- If a Google Maps API key is configured: uses Google Directions API for
  road-following polylines (unchanged)
- If no API key is configured: uses OSRM (`router.project-osrm.org`) to get
  realistic driving-route polylines that follow actual roads
- Both paths use the same polyline decoding, caching, and segment-splitting
  logic
- If both services fail (network error), falls back to straight lines between
  stop points

### Time-window-aware stop sequencing
**Backend files:**
- `backend/python/optimize.py`
- `backend/src/modules/route/route.service.ts`

Stop sequencing now respects the time window preference (morning/afternoon/
evening) as a secondary constraint after geographic proximity.

OR-Tools changes (`optimize.py`):
- Each stop node is assigned a time rank (morning=0, afternoon=1, evening=2)
- The cost callback adds a penalty when routing from a later time window to an
  earlier one, so OR-Tools strongly prefers morning→afternoon→evening ordering
- This is a soft constraint — it won't prevent an optimal route from crossing
  time windows if the geographic savings are significant

JS fallback changes (`route.service.ts`):
- The nearest-neighbor now groups stops by time window (morning first, then
  afternoon, then evening) before applying geographic optimization within each
  group
- The 2-opt local search also rejects swaps that violate time-window ordering

The `time_window` field is now passed from `Stop.timeWindowPreference` through
to the Python payload and the JS fallback `RouteCandidateStop`.

### Batch detail screen UI fixes
**Mobile file:**
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`

Stop card number circles and left bars now reflect stop type:
- Pickup stops: green circle and left bar
- Delivery stops: red circle and left bar (unchanged)
- Completed stops: teal (unchanged)

Save route order button was loading infinitely because it called `moveStop` for
every stop sequentially (22 serial API calls). Changed to `Future.wait` for
parallel execution — all calls fire at once, saving completes in a single
round-trip time.

Reorder mode now auto-updates the map preview as stops are dragged to new
positions. The hero card receives `overrideStops` from the draft list when in
reorder mode with unsaved changes, and uses list position instead of stale
`routeSequenceIndex` values for numbering.

Drag-to-reorder now uses an immediate drag start from the drag handle icon
instead of requiring a long press. The default drag handles are disabled and
replaced with `ReorderableDragStartListener` on the handle icon, making the
reorder feel more responsive.

### Road-following polylines — root cause confirmed via backend test
**Backend file:**
- `backend/test/directions-api.e2e-spec.ts` (new — run with `npx jest --config ./test/jest-e2e.json directions-api --verbose`)

The verification test confirmed that the Google API key returns `REQUEST_DENIED`
for Directions API calls. The key has "API restrictions" in Google Cloud Console
that only allow "Maps SDK for Android / iOS". HTTP requests made by the Flutter
Dio client are treated as server-side and are denied.

**Fix required (one-time, in Google Cloud Console):**
> Credentials → [your key] → API restrictions → Add "Directions API" to the list

Until that is done, the app now automatically falls back to **OSRM**
(`router.project-osrm.org`). The backend test confirmed OSRM returns 883 road-
following points for a Makati→Bulacan leg (47.1 km, 50 min) — real road geometry,
no API key required.

Two additional bugs in the Flutter service were fixed:
- `maxPointsPerRequest` was 25, which causes `MAX_WAYPOINTS_EXCEEDED` for any
  route with more than 9 stops. Reduced to **10** (origin + 8 waypoints +
  destination = Google's per-request limit).
- The static cache was persisting straight-line fallback results. After fixing
  the key restrictions, old cached failures would be served. Cache now only stores
  successful road-following results.

**Fallback chain after this session:**
1. Try Google Directions API (if key is configured)
2. If Google returns any failure → try OSRM (no key needed, real road geometry)
3. If OSRM also fails → straight lines between stop points

### Verification completed this session

- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand src/modules/route/route.service.spec.ts`
- `cd backend && npx jest --config ./test/jest-e2e.json directions-api --verbose`
- `cd mobile && flutter analyze lib/services/maps_route_service.dart lib/widgets/route_preview_map.dart`

---

## Latest Session Changes (Session 9)

### Review Batches map now wins touch gestures inside the preview
**Mobile files:**
- `mobile/lib/widgets/route_preview_map.dart`

The shared interactive route preview map now explicitly owns gestures while the
user's finger is on the map surface. This fixes the Review Batches issue where
vertical drags on the embedded map were being captured by the parent scroll
view instead of panning the map itself.

Behavior after this change:

- dragging on the map pans the map, including vertical movement
- pinching on the map zooms the map
- the surrounding screen still scrolls normally when the gesture starts
  outside the map
- this applies to Review Batches and other screens that use the shared route
  preview widget

Implementation note:

- `GoogleMap.gestureRecognizers` now uses an eager gesture recognizer so map
  interaction is prioritized over ancestor scroll gestures whenever touch input
  begins on the map

### Verification completed this session

- `cd mobile && flutter analyze`

---

## Latest Session Changes (Session 8)

### Admin Review Batches map preview now uses real stop data
**Mobile files:**
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/models/app_models.dart`
- `mobile/lib/services/backend_repository.dart`
- `mobile/test/admin_batch_flow_test.dart`

**Backend files already supporting this flow:**
- `backend/src/modules/batch/batch.controller.ts`
- `backend/src/modules/batch/batch.module.ts`
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/route/route.service.ts`
- `backend/src/modules/route/route.service.spec.ts`
- `backend/src/modules/batch/batch.service.spec.ts`

The Review Batches step is no longer a placeholder summary. It now behaves as
the prototype intended, using actual batch-stop data:

- the top preview is now driven by the currently selected draft batch instead of
  a fake painted map
- tapping a batch card updates the selected batch and refreshes the preview from
  that batch's stop list
- when map view is enabled, selecting a lower batch also scrolls the review
  screen back toward the top preview so the admin can immediately see the map
  change
- batch cards now separate `pickup` and `delivery` counts instead of only
  showing deliveries
- the preview map uses Google Maps when `MapsConfig` is configured, with:
  - numbered markers generated from route order
  - green markers for pickups
  - red markers for deliveries
  - a route polyline connecting the stop sequence
- if a maps key is not configured in the environment, the screen falls back to
  a styled preview card that still exposes the stop order and stop types instead
  of going blank

This is intentionally wired to the same stop-order model that rider routes will
consume later. The preview is not a separate fake route model.

### Stop-based batch preview plumbing and route seeding
Earlier batch-generation work is now important to understand because the review
screen relies on it directly:

- added `GET /admin/batches/preview-summary?date=YYYY-MM-DD`
  - returns stop-based counts for the selected date:
    `stopCount`, `pickupCount`, `deliveryCount`, `orderCount`
  - the generate flow now uses this instead of only counting delivery-date
    bookings
- `BatchSummary` / `BatchPreviewSummary` in Flutter now carry stop-based fields
  so the review step can separate pickups from deliveries without extra ad hoc
  queries
- draft generation now seeds route order immediately through
  `RouteService.seedDraftRoute(batchId)` so step-3 review already has
  `routeSequenceIndex` values available for preview markers and future editing

### Pickup-before-delivery precedence protection
The batch preview is now more tightly aligned with the domain rule that pickup
and delivery are independent dated stops:

- batches are still generated from stops scheduled for the selected date, which
  keeps different-day pickup and delivery phases out of the same daily batch
- if an edge case produces same-day pickup and delivery stops for the same
  order, `route.service.ts` now enforces pickup-before-delivery ordering even if
  the optimizer returns them reversed
- added a route-service regression test proving that a reversed optimizer output
  is corrected before `routeSequenceIndex` is persisted

### Verification completed this session

- `cd mobile && flutter analyze`
- `cd mobile && flutter test test/admin_batch_flow_test.dart test/admin_orders_screen_test.dart`
- `cd backend && npm test -- --runInBand src/modules/route/route.service.spec.ts src/modules/batch/batch.service.spec.ts`
- `cd backend && npm run build`

### Current review-flow caveats after Session 8

- Review Batches now has a real Google Maps preview, but it is still a preview
  surface, not an interactive full route editor. Stop editing remains in the
  batch editor/detail flow.
- If Google Maps is not configured in the local environment, the admin still
  sees a functional fallback preview card rather than a blank map.
- Rider route screens are not yet consuming this exact preview widget, but they
  already share the same persisted `routeSequenceIndex` source of truth.

---

## Latest Session Changes (Session 7)

### Admin review and batch-detail stability fixes
**Mobile files:**
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`
- `mobile/lib/screens/admin/admin_home_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/test/admin_batch_flow_test.dart`
- `mobile/test/admin_orders_screen_test.dart`

This session fixed the admin-side regressions introduced while aligning the
batch flow with the prototype:

- Generate Batches step 2 now uses an unmistakably animated spinner instead of
  a determinate circular fill so the processing state does not look frozen.
- Review Batches and Batch Detail no longer blank out due to infinite-width
  `OutlinedButton` layout failures inside `Row`s. The shared button theme was
  forcing full-width sizing; local admin actions now use finite button sizing
  and safe layouts.
- Admin Home and Manage no longer feel like cold screens every time they open:
  - Manage now loads through the cached path on first open.
  - Admin Home no longer preloads the entire admin dataset bundle on entry.
  - realtime listeners on Admin Home and Manage are registered once per screen
    instance instead of being re-created on every rebuild.

### Admin batch-detail responsiveness and edit-mode fixes
**Primary file:** `mobile/lib/screens/admin/admin_batch_detail_screen.dart`

Batch Detail was further refined for interaction speed and testability:

- `Add Orders` and `Merge with Another Batch` now open their bottom sheets
  immediately and load data inside the sheet with a loading spinner instead of
  blocking for several seconds before the sheet appears.
- Eligible-stop and merge-target results are cached in-memory for the current
  batch-detail session and invalidated after mutations.
- Rider reassignment now shows immediate loading state on the button and updates
  the local rider card as soon as the assignment succeeds, while the detail
  refresh happens in the background instead of blocking the visible update.
- Batch detail reloads are lighter:
  - initial entry uses the cached path
  - subsequent refreshes can reuse already loaded riders unless a rider refresh
    is actually needed
- The edit-mode checkmark is no longer greyed out just because no route reorder
  happened. It now saves when route order changes exist and exits edit mode
  immediately when there are no unsaved reorder changes.

### Draft-batch rollback and pending-booking integrity
**Backend files:**
- `backend/src/modules/batch/batch.controller.ts`
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/analytics/analytics.service.ts`

**Mobile files:**
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/services/backend_repository.dart`

The admin batch-generation workflow was mutating stops and order statuses during
draft generation, before final confirmation. That meant cancelled or failed
generate flows could make bookings appear to vanish from Pending Bookings even
though no usable batch had been confirmed.

This session closed that gap:
- added `POST /admin/batches/discard-drafts` to explicitly delete unconfirmed
  draft batches for a selected date and restore affected orders to the pending
  pool
- batch-generation exit paths now all route through cleanup:
  - leaving from Review Batches prompts to discard drafts
  - Android/system back is intercepted and goes through the same cleanup path
  - cancelling while Processing now queues an automatic discard as soon as the
    in-flight generation request finishes
  - generation failures attempt an immediate rollback before the retry dialog is
    shown
- dashboard analytics now continue counting orders inside unconfirmed draft
  batches as pending bookings, so the card does not misleadingly drop to zero
  while drafts still exist

### Route optimization fallback for missing Python OR-Tools
**Backend files:**
- `backend/src/modules/route/route.service.ts`
- `backend/src/modules/route/route.service.spec.ts`

Admin confirm-and-assign was previously failing after batches were already
confirmed whenever the local Python runtime did not have `ortools` installed.
That created a bad state where orders disappeared from pending but the UI showed
an optimization error.

Route optimization now behaves like batch clustering:
- try Python OR-Tools first
- if Python optimization is unavailable, log a warning and fall back to a JS
  nearest-neighbor route ordering pass
- still persist `routeSequenceIndex`, `isRouteOptimized`,
  `totalDistanceKm`, and `estimatedDurationHours`

This keeps the admin flow operational even on machines that have not yet
installed Python optimization dependencies.

### E2E harness hardening in `run-e2e.ps1`
**File:** `run-e2e.ps1`

The local E2E runner was updated to better support running from VS Code and to
surface real Android issues instead of vague adb errors:

- Android tooling environment initialization now makes sure SDK and emulator
  paths are added before the run proceeds.
- Added `Wait-ForAndroidDeviceReady`:
  - detects connected devices
  - auto-starts the single available AVD when no device is connected
  - waits for `sys.boot_completed=1`
- APK install now targets the detected device explicitly and includes the real
  adb output in failures.
- Fixed two PowerShell bugs introduced during the hardening pass:
  - function invocation order (calling readiness helper before definition)
  - single-device parsing where `emulator-5554` was being treated as the string
    `"emulator-5554"` and indexed as `"e"`

### Current E2E blocker after runner fixes

The current known blocker is no longer adb boot/install; it is the admin member
approval verification step:

- `run-e2e.ps1` reaches the post-registration DB assertion successfully
- the `admin-approve-member.yaml` flow runs
- the next DB assertion fails because the tagged member profile still does not
  show `registration_status=approved`

So the next E2E fix is in the admin approval flow or approval persistence path,
not in Android boot/install.

### Verification completed this session

- `cd mobile && flutter analyze`
- `cd mobile && flutter test test/admin_batch_flow_test.dart test/admin_orders_screen_test.dart`
- `cd backend && npm test -- --runInBand src/modules/route/route.service.spec.ts src/modules/batch/batch.service.spec.ts`
- `cd backend && npm run build`

---

## Current Status (Actual, Verified Against Code)

| # | Requirement | Status |
|---|-------------|--------|
| 1 | Auth: DCPH ID upload + invite code | DONE (backend + mobile) |
| 2 | Admin approval queue | DONE |
| 3 | Member booking flow | DONE |
| 4 | DBSCAN clustering | DONE (sklearn DBSCAN in `cluster.py` + JS haversine fallback in `batch.service.ts`) |
| 5 | OR-Tools VRP route optimization | DONE (`optimize.py` with OR-Tools) + JS fallback in `route.service.ts` when Python deps are unavailable |
| 6 | Rider assignment + route display | DONE (execution screen, route screen, continue delivery) |
| 7 | 13-status delivery state machine | DONE |
| 8 | POD: photo + timestamp + e-signature | DONE (confirmed working by user after schema/retry fixes) |
| 9 | Real-time GPS tracking | PARTIAL (GPS endpoints and member tracking card exist; continuous live trip streaming is not fully implemented) |
| 10 | FCM push notifications | PARTIAL (FCM service exists, in-app notifications work; needs live Firebase device test) |
| 11 | Rider earnings display | DONE (endpoint + home card + history screen) |
| 12 | Intra-day insertion | PARTIAL (request + accept/decline exist; still missing auto-timeout and planned route-delay acceptance rule) |
| 13 | Admin analytics dashboard | DONE (endpoint + stat cards + recent activity) |
| 14 | Prophet forecasting | PARTIAL (backend forecast/status/retrain plumbing exists; not fully surfaced on current admin home UI) |
| 15 | XGBoost ETA | PARTIAL (backend ETA plumbing exists; ETA is not currently shown on the member detail UI) |
| 16 | Manual retraining endpoint | DONE (`POST /admin/ai/retrain`) |
| 17 | Admin AI status dashboard | PARTIAL (status endpoint exists; no fully surfaced dedicated AI dashboard on current admin home UI) |

---

## Latest Session Changes (Session 6)

### Admin batch generation flow + batch editor
**Backend files:**
- `backend/src/modules/batch/batch.controller.ts`
- `backend/src/modules/batch/batch-stop.controller.ts`
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/batch/dto/{merge-batches,move-stop,split-batch}.dto.ts`
- `backend/src/repositories/batch.repository*.ts`
- `backend/src/store/app.store.ts`

**Mobile files:**
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/lib/screens/admin/admin_home_screen.dart`
- `mobile/lib/app.dart`
- `mobile/lib/services/backend_repository.dart`
- `mobile/lib/models/app_models.dart`

Implemented the prototype-aligned admin flow for batch generation:
- Dashboard quick action and Batch Management FAB now open a 4-step flow:
  Select Date -> Processing -> Review Batches -> Success
- Step 3 review supports rider picking per batch plus a real "View and Edit"
  path into the batch editor
- Added admin batch detail/editor behavior for:
  - add orders to batch
  - reorder draft stops and save route order
  - change rider
  - split batch
  - merge batches
  - delete batch
  - manual re-run of VRP optimization

Backend behavior now matches the workflow more closely:
- `generate` clears existing unconfirmed batches for the date before regenerating
- added editable draft-batch operations:
  `GET /admin/batches/:id/eligible-stops`,
  `POST /admin/batches/:id/split`,
  `POST /admin/batches/merge`,
  `PATCH /admin/stops/:id/move`,
  `DELETE /admin/batches/:id`
- draft batch edits keep stop counts synchronized and return removed orders to
  `confirmed` when they fall back to the pending pool

Verification completed this session:
- `cd backend && npm run build`
- `cd backend && npm test -- --runInBand batch.service.spec.ts`
- `cd mobile && flutter analyze`
- `cd mobile && flutter test test/admin_orders_screen_test.dart`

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

`riderToday()` now checks `.sandbox-date` first, then falls back to `process.env.DEV_DATE_OVERRIDE`, then finally the live Philippine date. If the env override is set to a valid `YYYY-MM-DD` string, the rider's today-route endpoint returns batches for that date whenever no active sandbox session file is present.

Use this when seeding for a future date (e.g., testing at 00:38 on May 3 with orders seeded for May 4):
1. Add `DEV_DATE_OVERRIDE=2026-05-04` to `backend/.env`
2. Restart the backend
3. Rider app sees batches for May 4 immediately

The seed script writes a `.env.sandbox` hint file with the correct line pre-filled. For `npm run sandbox:start` and `npm run sandbox:advance`, `.sandbox-date` is the primary mechanism and takes effect without a restart. To revert the env fallback: remove or blank `DEV_DATE_OVERRIDE` from `.env` and restart.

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
  the batch-service DI failure is fixed, `booking.service.spec.ts` still needs follow-up.

---

## What Remains Before Defense

### Must-Do
1. **Install Python deps** in the runtime used by NestJS subprocesses:
   `pip install -r backend/python/requirements.txt`. This is required for OR-Tools
   route optimization (Item 5) and for Prophet/XGBoost (Items 14-16) to run live
   instead of via the cold-start fallback.
2. **Run the full verification gauntlet** from `50-PERCENT-PLAN.md` section 5 on
   the Android emulator against the shared Supabase project.
3. **Fix the current admin-approval E2E blocker** in the flow or persistence path.
   The runner now boots/install correctly, but the tagged member still does not
   become `approved` after `admin-approve-member.yaml`.
4. **Fix remaining pre-existing test failure** in `booking.service.spec.ts`
   (NestJS DI wiring in test module setup).

### Nice-to-Have
- Item 10: Live-test real Firebase push notification with device token.
- Item 12: Add 10-minute auto-decline timeout for intraday insertions.
- Admin pending-member verification UX could use a dedicated larger DCPH ID preview
  plus clearer invite-code fallback indicators.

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
npm test -- --runInBand    # route.service.spec.ts + batch.service.spec.ts pass; booking.service.spec.ts still needs follow-up

cd ../mobile
flutter analyze            # clean
flutter test               # targeted admin batch-flow tests pass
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
   - Confirm registration is blocked when neither a DCPH ID photo nor an invite code is provided.

2. **Invite Code:**
   - Log in as admin → tap "Generate Invite Code" on the admin home screen.
   - Copy the code and verify it is 10 characters with uppercase, lowercase, and numbers.
   - Register using that code in the optional invite-code field.
   - Confirm the user is immediately `approved`.
   - Confirm the same code cannot be used a second time.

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
6. **Admin Batch Detail Responsiveness:**
   - Open a draft batch from Manage > Batches.
   - Enter edit mode and verify the top-right checkmark exits edit mode even
     before a reorder change is made.
   - Tap `Add Orders` and `Merge with Another Batch`; the sheet should appear
     immediately with a loading state if data is still being fetched.
   - Reassign a rider and confirm the rider card updates immediately while the
     refresh finishes in the background.
7. **Admin Generate Cancel Rollback:**
   - Start Generate Batches for a date with confirmed bookings.
   - Back out from Review Batches and confirm discard; the orders should return
     to Pending Bookings and no stray draft batch should remain.
   - Trigger back while Processing is still running; once generation finishes,
     the flow should discard drafts automatically instead of leaving hidden
     batched orders behind.

---

## Per-Item Remaining Work (Drill-Down)

For full build specs/contracts/test criteria, see `50-PERCENT-PLAN.md`.

### Item 1 — Auth: DCPH Upload + Invite Code
Done end-to-end. Re-test admin member detail signed URL display after Item 2 changes.
Registration now requires one verification method before submit: a DCPH ID photo by default, or a valid invite code when no photo is available.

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
Admin Manage now has the full generate/review flow plus a real batch
detail/editor path. Remaining work is mostly polish and wider live validation:
- closer prototype fidelity for the map-heavy batch detail hero
- stronger active treatment for the rider route's current stop
- Supabase-mode smoke testing for split/merge/delete and confirm/optimize flows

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
5. Polish the new Item 6 batch detail/editor experience and live-test it against Supabase.
6. Add member/admin GPS tracking display polish for Item 9.
7. Add richer Item 13 analytics detail UI.
8. Fix the remaining booking-service DI wiring test failure.

---

## Important Files

**Mobile:**
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart` â€” 4-step batch generation workflow
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart` - batch detail + editor + async action-sheet loaders
- `mobile/lib/screens/auth/register_screen.dart` — DCPH ID photo picker
- `mobile/lib/screens/admin/admin_home_screen.dart` — invite code generation, dashboard cards
- `mobile/lib/screens/admin/admin_orders_screen.dart` — Manage workspace (Batches/Members/Riders/Orders tabs)
- `mobile/lib/screens/rider/rider_home_screen.dart` — continue delivery, intraday banner, earnings card
- `mobile/lib/screens/rider/rider_route_screen.dart` — redesigned route cards
- `mobile/lib/screens/rider/delivery_pod_screen.dart` — dedicated POD screen
- `mobile/lib/screens/rider/delivery_execution_screen.dart` — non-POD active stop UX
- `mobile/lib/screens/rider/rider_earnings_screen.dart` — earnings history
- `mobile/lib/screens/rider/rider_delivery_history_screen.dart` — rider assigned order history (current + past) with batch/date, status, and assignment filters
- `mobile/lib/screens/rider/rider_profile_screen.dart` — backend-backed coverage zones + range-filtered earnings overview
- `mobile/lib/screens/member/booking_detail_screen.dart` — POD thumbnail, GPS map, ETA
- `mobile/lib/screens/member/create_booking_screen.dart` — same-day toggle for intraday
- `mobile/lib/services/backend_repository.dart` — API methods (incl. `adminMembers`, `adminRiders`)
- `mobile/lib/services/api_client.dart` — multipart retry, nested error message extraction
- `mobile/lib/services/upload_service.dart` — multipart factories for safe retry
- `mobile/lib/providers/session_provider.dart` — `dcphIdPhotoPath` passthrough
- `mobile/lib/widgets/app_ui.dart` — `AppConfirmationDialog` / `showAppConfirmationDialog`

**Backend:**
- `backend/src/modules/batch/batch-stop.controller.ts` - admin stop move endpoint
- `backend/src/modules/batch/batch.service.ts` — Python+JS DBSCAN
- `backend/src/modules/route/route.service.ts` - OR-Tools subprocess + JS fallback route ordering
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

- `run-e2e.ps1` - local Android emulator/device bootstrap + adb install diagnostics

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

## Item 16 Rider Flow Update

Rider batch and stop flows were aligned with the latest requested behavior.
Batch-facing UI now prefers the formatted batch code over the raw UUID batch ID.
The home screen active batch card is tappable, opens the specific batch route,
and shows a fuller summary including progress, hub, batch date, pickup count,
delivery count, and route metrics when available. Assigned batch cards also
open their specific batch route rather than the generic rider route view.

Route and status progression keep `out_for_delivery` as a per-stop manual
action. Starting one delivery leg no longer auto-promotes later delivery stops
in the same batch to `out_for_delivery`; each delivery stop must be manually
started by the rider when it becomes the active stop. The regression coverage
for this behavior lives in `backend/src/modules/status/status.service.spec.ts`.

The rider stop detail/order detail flow now exposes the pickup date and
delivery date inside the pickup and delivery cards, shows status history inline,
and removes the extra confirmation modal before entering POD capture. POD
submission itself still confirms before final completion, but rider remarks are
now optional instead of required.

Rider history is no longer a completed-deliveries-only view. The rider
deliveries API and the mobile history screen now surface current and past rider
assignments together, grouped by batch/date, with filters for batch/date,
status, and assignment type (pickup vs delivery). Each card makes the rider's
role explicit.

Rider profile now reads coverage zones directly from the rider profile backend
record instead of inferring them from addresses. The profile also includes an
earnings overview that can be filtered by day, week, month, year, or all time,
alongside the delivered-count total for the same selected range.

Updated files:
`backend/src/modules/rider/rider.controller.ts`,
`backend/src/modules/rider/rider.service.ts`,
`backend/src/modules/status/status.service.ts`,
`backend/src/modules/status/status.service.spec.ts`,
`mobile/lib/app.dart`,
`mobile/lib/models/app_models.dart`,
`mobile/lib/services/backend_repository.dart`,
`mobile/lib/screens/rider/rider_home_screen.dart`,
`mobile/lib/screens/rider/rider_route_screen.dart`,
`mobile/lib/screens/rider/rider_delivery_history_screen.dart`,
`mobile/lib/screens/rider/rider_profile_screen.dart`,
`mobile/lib/screens/rider/delivery_execution_screen.dart`,
`mobile/lib/screens/rider/delivery_pod_screen.dart`.

Context files updated to match the shipped behavior:
`Context Files/Design Files/04-Rider Screens.md`,
`Context Files/RenierExpress_Technical_Specification_v3.md`.

## Item 17 Rider Current Stop And Bulk Hub Update

The rider active-batch flow now follows the true current stop in route
sequence instead of locally prioritizing the first delivery stop. The home
screen `Continue Delivery` button now opens the first remaining stop in the
batch after sorting by `sequence`, whether that stop is a pickup or a delivery.
The rider route header also now shows `Current: Pickup stop` or
`Current: Delivery stop` and formats progress as `A / B Stops`, where `A` is
the current stop number and `B` is the total stop count for the batch.

Pickup progression was also changed so the pickup stop itself is completed as
soon as the rider marks the order `picked_up`. The route screen now keeps the
active sequence under `Ongoing Stops` and shows completed items in their own
status sections below, so a completed pickup leaves the ongoing sequence
immediately, advances the current-stop banner/highlight, and still remains
viewable/tappable lower on the screen.

To replace the old one-by-one hub-confirm loop, riders now have a batch-level
action near the `Picked Up` heading on the route screen:
`Mark All as Delivered To Hub`. The header layout now adapts on tighter widths
so the button can drop below the heading instead of compressing into an
undersized touch target. This calls the backend endpoint
`PATCH /batches/:batchId/arrived-at-hub`, which updates every picked-up order
in that rider-assigned batch to `arrived_at_hub` in one action. Individual
pickup execution also still exposes the per-stop `Mark as Delivered To Hub`
action for items opened from the picked-up section, while the order still
auto-advances from `picked_up` to `in_transit`.

Updated files:
`backend/src/modules/status/status.controller.ts`,
`backend/src/modules/status/status.service.ts`,
`backend/src/modules/status/status.service.spec.ts`,
`mobile/lib/services/backend_repository.dart`,
`mobile/lib/screens/rider/rider_home_screen.dart`,
`mobile/lib/screens/rider/rider_route_screen.dart`,
`mobile/lib/screens/rider/delivery_execution_screen.dart`,
`mds/BUSINESS-RULES-AND-PROTOCOLS.md`,
`Context Files/Design Files/04-Rider Screens.md`.

Verification:
- `cd backend && npm test -- --runInBand src/modules/status/status.service.spec.ts src/modules/pod/pod.service.spec.ts src/modules/booking/booking.service.spec.ts`
- `cd backend && npm run build`
- `cd mobile && flutter analyze` (same 6 pre-existing info-level lints remain in unrelated files)
