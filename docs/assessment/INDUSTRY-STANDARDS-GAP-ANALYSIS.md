# Renier Express — Industry-Standard Feature Gap Analysis

> Benchmarks the current platform (member / rider / admin) against industry-standard
> last-mile delivery & courier-dispatch software. Date: 2026-06-09.
>
> **Legend:** ✅ Present & sound · 🟡 Partial / half-implemented · ❌ Missing or below standard

---

## How the benchmark was built

Industry-standard feature sets were drawn from current (2025–2026) last-mile and
courier-dispatch software guides and product feature lists (Onfleet, DispatchTrack,
Elite EXTRA, Track-POD, Detrack, PTV Logistics, plus COD/OTP and ratings references —
see **Sources** at the end). The current system was assessed by reading the Flutter
screens and the NestJS controllers/services directly — a feature only counts as
"present" when there is a real wired endpoint behind it, not just UI.

The reference platforms converge on the same baseline, grouped below into:
**Customer**, **Driver/Rider**, **Admin/Dispatcher**, and **Cross-cutting**.

---

## 1. Customer (Member) features

| # | Industry-standard feature | Status | Notes on current system |
|---|---|---|---|
| C1 | Place / book a delivery | ✅ | Full booking flow, COD + delivery-fee capture, address picker. |
| C2 | Real-time order tracking on a live map with ETA | 🟡 | Live GPS exists (rider posts ~5s, member polls ~10s) + realtime providers. ETA model (XGBoost) exists in code but depends on Python deps at runtime; ETA not consistently surfaced. |
| C3 | Status-change notifications (push/SMS/email) | 🟡 | In-app notifications + FCM service exist; **FCM unverified on device**, **no SMS/email channel**, no branded tracking link. |
| C4 | Order history with filtering | ✅ | Orders screen with All/Ongoing/Delivered/Cancelled filters. |
| C5 | Order **search** | ❌ | Search icon is decorative — it calls `_refresh()`, no text search. |
| C6 | Cancel an order | ✅ | `PATCH /bookings/:id/cancel` wired. |
| C7 | **Reschedule** a delivery | ❌ | Status machine supports `rescheduled`, but no member-facing action. |
| C8 | Saved addresses management | ❌ | **Backend fully built** (`/addresses` CRUD) but profile screen shows a placeholder — never wired to a management screen. Quick win. |
| C9 | Rate / review the delivery or rider | ❌ | No rating concept anywhere in backend or app. Standard post-delivery feature. |
| C10 | Proof-of-delivery visible to customer | 🟡 | POD (photo + signature) is captured; customer-side visibility of it is limited. |
| C11 | In-app support / chat / help center | ❌ | Help & FAQs, Contact Support, Delivery Guidelines all placeholders. |
| C12 | COD with OTP verification at handoff | 🟡 | COD amount captured & reconcilable in POD; **no OTP verification** of recipient (SE-Asia standard). |
| C13 | Edit profile / change email / change password | ❌ | All placeholders; no backend endpoints (see X1). |
| C14 | Terms / Privacy / legal content | ❌ | Terms screen is **Lorem ipsum**; no Privacy Policy. |

---

## 2. Driver / Rider features

| # | Industry-standard feature | Status | Notes on current system |
|---|---|---|---|
| R1 | Assigned route / stop list for the day | ✅ | Route screen + today's stops, batch detail. |
| R2 | Optimized route sequence | ✅ | OR-Tools VRP + DBSCAN clustering (Python with JS fallback). |
| R3 | Turn-by-turn navigation / map handoff | 🟡 | Route preview + map; relies on external maps, not full in-app turn-by-turn. |
| R4 | Electronic Proof of Delivery (photo + signature + GPS timestamp) | ✅ | Strong: delivery POD + pickup proof, retry-safe, geotagged. |
| R5 | Status updates per stop (13-status machine) | ✅ | Full state machine incl. out-for-pickup, picked_up, failed_attempt, etc. |
| R6 | **Availability / go online–offline toggle** | ❌ | `isAvailable` is **hardcoded `true`**; no endpoint to change it — yet admin assignment filters on it. Functional gap, not just missing UI. |
| R7 | Earnings / commission visibility | ✅ | Earnings overview with day/week/month/year/all + calendar. (₱50/delivery hardcoded — see X4.) |
| R8 | Notifications (new assignment, intraday insertion) | 🟡 | In-app + intraday insertion handling present; push delivery unverified; no 10-min server-side auto-decline. |
| R9 | In-app chat with dispatch / customer | ❌ | None. Industry baseline for driver apps. |
| R10 | Edit profile / change email / change password | ❌ | All placeholders; no endpoints. |
| R11 | Coverage-zone visibility / request change | 🟡 | Display-only; rider cannot request or change zones. |
| R12 | Help & support | ❌ | Placeholder. |

---

## 3. Admin / Dispatcher features

| # | Industry-standard feature | Status | Notes on current system |
|---|---|---|---|
| A1 | Central order management dashboard | ✅ | Orders + batches + riders + members tabs, dashboard stat cards. |
| A2 | Bulk / auto batch generation & assignment | ✅ | Generate batches flow, assign rider, confirm. |
| A3 | Mid-route intervention (insert / resequence / reassign / split / merge) | ✅ | Batch split, merge, delete, eligible-stops, intraday insertion. Strong. |
| A4 | Manual order creation on behalf of customer | ✅ | `POST /admin/bookings`. |
| A5 | Member verification / approval queue | ✅ | Verify / reject / suspend / reactivate + DCPH photo signed URL. |
| A6 | Performance analytics & reporting | 🟡 | Rich data computed (leaderboard, rider activity, weekly volume, completion rate) but **one endpoint**, no date range, no drilldown screen — "Open Analytics" just routes home. |
| A7 | **Data export (CSV/report)** | ❌ | "Export All Data" is a placeholder; no export endpoint. |
| A8 | Configurable business rules (cutoff time, delivery fee, capacity) | 🟡 | Only **Daily Capacity** works. Cutoff Time & Delivery Fee are hardcoded placeholders. |
| A9 | COD reconciliation view | ❌ | `amountCollected` captured at POD but no admin reconciliation/report surface. |
| A10 | Rider/fleet performance drilldown | 🟡 | Leaderboard computed server-side; no dedicated admin screen. |
| A11 | Notification / broadcast preferences | ❌ | Push Preferences placeholder. |
| A12 | Invite-based onboarding | ✅ | One-time invite codes with expiry. |
| A13 | Sandbox / seed tooling | ✅ | Session-based sandbox (non-standard but a genuine project strength). |

---

## 4. Cross-cutting (all roles)

| # | Industry-standard feature | Status | Notes |
|---|---|---|---|
| X1 | Authenticated **change password** | ❌ | No endpoint for any role. Only `forgot-password` (unauthenticated) exists. Security baseline miss. |
| X2 | **Change email** | ❌ | No endpoint for any role; placeholder in all 3. |
| X3 | **Edit own profile** | ❌ | Profile repo has `update()` but **no controller** exposes self-service edit. |
| X4 | Single source of truth for pricing/commission | ❌ | Delivery fee (₱100, admin label) and rider commission (₱50, mobile const) hardcoded in two disconnected places. |
| X5 | Push notification preferences (opt-in/out per type) | ❌ | Placeholder in all roles; notifications are all-or-nothing. |
| X6 | Multi-channel notifications (push + SMS + email) | 🟡 | In-app + FCM only; no SMS/email — important where push isn't reliable. |
| X7 | Static legal/help content | ❌ | Terms = Lorem ipsum; no Privacy, FAQ, Guidelines. |
| X8 | Profile photo / avatar | ❌ | Initials only across all roles. |
| X9 | Real-time data sync | ✅ | Supabase realtime + safety-net polling. Solid. |
| X10 | Role-based access control | ✅ | AuthGuard + RolesGuard throughout. |

---

## 5. What the system already does well (above or at standard)

- **Routing intelligence** — DBSCAN clustering + OR-Tools VRP is more sophisticated than
  many off-the-shelf products (R2). This is the platform's standout strength.
- **Proof of delivery** — photo + signature + GPS, retry-safe, plus separate pickup proof (R4).
- **Batch lifecycle management** — generate/split/merge/reassign/intraday-insert is genuinely
  dispatcher-grade (A2, A3).
- **13-status state machine** with enforced transitions (R5).
- **Real-time tracking pipeline** (C2, X9) and **RBAC** (X10).
- **Invite-based onboarding + member verification queue** with ID photo (A5, A12).
- **AI layer** — Prophet demand forecasting + XGBoost ETA + admin AI status dashboard
  (above standard for a courier app; gated on runtime Python deps).

---

## 6. Biggest gaps vs. industry standard (consolidated)

**Functional / correctness**
1. Rider availability toggle (R6) — the field that drives assignment can't be set by riders.
2. Authenticated change password (X1) — security baseline missing entirely.

**Standard customer-facing features that are simply absent**
3. Ratings & reviews (C9).
4. In-app support / chat / help center (C11, R9).
5. Reschedule (C7) and real order search (C5).
6. Saved-addresses management screen (C8) — backend done, just unwired.

**Operational completeness for admin**
7. Analytics drilldown + date range + **data export** (A6, A7, A10).
8. Configurable cutoff time & delivery fee; single pricing source (A8, X4).
9. COD reconciliation view (A9), and COD OTP at handoff (C12).

**Trust / polish**
10. Real Terms & Privacy content (C14, X7), edit-profile/change-email (X2, X3),
    push preferences (X5), multi-channel notifications (X6).

---

## 7. Suggested priority order

**Tier 1 — correctness & security**
- Rider availability toggle (R6)
- Authenticated change password + change email (X1, X2)
- Edit own profile endpoint + shared UI (X3)
- Saved Addresses screen (C8 — fastest win, backend exists)

**Tier 2 — standard expectations and release credibility**
- Ratings/reviews (C9)
- Analytics drilldown + export, date range (A6, A7)
- Configurable pricing as single source (A8, X4)
- Real Terms/Privacy/Help content (C14, X7, C11)
- Notification preferences (X5)

**Tier 3 — value-adds toward parity**
- In-app chat dispatch↔rider↔customer (R9, C11)
- Reschedule flow (C7) + real order search (C5)
- COD reconciliation (A9) + COD OTP (C12)
- SMS/email notification channel (X6)

---

## 8. Quality of *existing* implementations (non-standard / leaves more to be desired)

These features **exist and work**, but are implemented in ways that diverge from
how production delivery platforms build them. Ordered by severity.

### Money & earnings — recomputed, never recorded
- **No payout ledger.** Rider earnings are computed as `completedStops × ₱50` on the
  fly ([rider.service.ts:14,171-180](backend/src/modules/rider/rider.service.ts)).
  There is no immutable record of what was earned or paid — change the rate and **all
  historical earnings silently change**. Standard practice is an append-only earnings/
  payout record per delivery with a `pending/paid` state.
- **Rate hardcoded in 3 disconnected places:** `RATE_PER_DELIVERY_PHP = 50` (backend),
  `_commissionPerDeliveryPhp = 50` (rider_profile screen), and admin "Delivery Fee"
  shows ₱100. No single source of truth; the two ₱50s and the ₱100 aren't related in code.
- **Two independent earnings calculations on the client.** `rider_home` uses the server
  `/rider/earnings` endpoint, but `rider_profile` **recomputes earnings locally** from the
  deliveries list. They can diverge — the same number derived two different ways.

### Backend scalability — full-table scans + N+1
- **Analytics recomputes everything per request.** `dashboard()` calls `orders.list()`
  **twice** and then fetches status history **per order in a `Promise.all` loop** (a classic
  N+1) ([analytics.service.ts:42-50](backend/src/modules/analytics/analytics.service.ts)).
  No caching, no pagination, no date-range scoping — every load rescans all orders/stops/batches.
- **Rider services repeatedly `stops.list()` the entire table** then filter in memory
  (earnings, deliveries, adminList). Fine at low volume; will not scale.

### GPS tracking — unbounded and unscoped
- **Every 5s = one new row, forever.** `recordLocation` just inserts
  ([gps.service.ts:23-32](backend/src/modules/gps/gps.service.ts)) — no downsampling, no
  retention/TTL, no server-side throttle. An 8-hour shift ≈ 5,700 rows/rider/day with no cleanup.
- **No authorization scoping on writes** — it doesn't check the rider is on an active
  batch/route; a rider can post locations anytime.
- **Latest-point only, no trail.** `getLatest` returns one point; there's no route
  history, no road-snapping, no staleness indicator for the customer map.

### Realtime — coarse, refetch-storm prone
- Each provider subscribes to an **entire table** (`channel('public:orders')`) and emits a
  bare "something changed" → the screen **refetches everything**
  ([realtime_providers.dart:52-81](mobile/lib/providers/realtime_providers.dart)). Every row
  change platform-wide wakes every subscribed client to do a full reload. Scoping relies
  entirely on RLS; there's no row-level targeting and several channels open per screen.

### Auth / session — no expiry handling
- **No JWT refresh flow.** The client holds only an access token; there's no refresh or
  auto-logout. A mid-session token expiry surfaces through the generic 401 path as
  *"Invalid email or password."* ([api_client.dart:242-244](mobile/lib/services/api_client.dart))
  — misleading, and the app is silently broken until manual re-login.
- **Credential management is thin overall:** `forgot-password` returns a success message
  unconditionally, and there is no authenticated change-password/change-email (see §X1–X2).

### Notifications — hand-rolled fan-out
- POD notifications look up **"the first admin"** via `profiles.list().find(role==='admin')`
  ([pod.service.ts:155-157](backend/src/modules/pod/pod.service.ts)) — assumes a single admin,
  breaks with more than one, and full-scans profiles each time. No templating or queue;
  every notification is assembled inline at the call site.

### COD reconciliation — detection without settlement
- POD **detects** discrepancies well (unpaid-on-COD and amount-mismatch both fire admin
  alerts — a genuine strength). But the outcome is **a notification, not a tracked record**:
  there's no reconciliation state to resolve or settle, and `amountCollected` is never
  rolled up into a report. It flags the problem but can't close the loop.

### What's actually well-built (for balance)
- **POD flow** ([pod.service.ts](backend/src/modules/pod/pod.service.ts)) is solid:
  idempotent on re-submit, enforces status preconditions, requires photo+signature,
  validates COD amount, notifies sender/recipient/admin, and writes ML training data.
- **GPS write contract** (accuracy/heading/speed/recordedAt) and **status-transition
  guards** are clean. The issues above are about scale and lifecycle, not correctness.

---

## 9. Implementation Guide (how to build each item correctly)

> Format per item: **Data** (schema/state) · **Backend** (endpoint + service) ·
> **Mobile** (screen wiring) · **Done when** (acceptance). File paths reference the
> current codebase. Repositories follow the dual-mode pattern (`*.repository.memory.ts`
> + `*.repository.supabase.ts`); every new table/field needs both plus a Supabase patch
> under `backend/supabase/patches/`.

### 9.0 Shared building blocks (build these once, reuse everywhere)

Several items below depend on the same primitives. Build these first.

- **B1 — Self-service account endpoints.** New `AccountController` (`/me`) guarded by
  `AuthGuard` (all roles):
  - `GET /me` → returns the caller's profile.
  - `PATCH /me/profile` → `fullName`, `contactNumber`, `avatarPath`; reuse the existing
    `ProfileRepository.update()` (already implemented, just unexposed).
  - `POST /me/change-password` → `{ currentPassword, newPassword }`; verify current hash
    in `AuthService`, then update. Re-issue token.
  - `POST /me/change-email` → `{ newEmail, currentPassword }`; uniqueness check + (ideally)
    a verification step.
  - **Mobile:** one shared `AccountSettingsSection` widget consumed by all three profile
    screens, replacing every `_showPlaceholder` for Edit Profile / Change Email / Change
    Password. (Covers **X1, X2, X3, C13, R10**.)
- **B2 — Settings/config store.** A `settings` table (key/value, admin-writable) +
  `SettingsService` with typed getters. Seed `delivery_fee_php`, `rider_commission_php`,
  `cutoff_time`, `daily_capacity`. Replaces every hardcoded money/time constant.
  (Covers **A8, X4**, feeds **§8 money fixes**.)
- **B3 — Notification preferences + multi-channel dispatch.** `notification_preferences`
  table (per profile, per type: push/sms/email/in_app booleans). Refactor
  `NotificationService.notify()` to consult prefs and dispatch to a channel registry
  (in-app always; push via existing FCM; SMS/email behind a provider interface, stubbed
  until a vendor is chosen). (Covers **X5, X6, A11, R8 partial**.)
- **B4 — Static content delivery.** `GET /content/:slug` returning markdown
  (`terms`, `privacy`, `faq`, `delivery-guidelines`), admin-editable later. One shared
  `ContentScreen` renders it. (Covers **C14, X7, C11 partial, R12, member Help/Guidelines**.)
- **B5 — Money as recorded events.** See §9.5 (payout ledger) — referenced by R7/A8.

---

### 9.1 Customer (Member)

- **C2 — Live ETA on tracking map.** *Data:* none new. *Backend:* expose XGBoost ETA via
  `GET /bookings/:id/eta` (falls back to haversine/avg-speed when Python deps absent so it
  never blanks). *Mobile:* show ETA + "updated Xs ago" on `booking_detail` map. *Done when:*
  member sees a live countdown that degrades gracefully without the ML service.
- **C3 — Status notifications.** Use **B3**. Ensure every status transition in
  `status.service`/`pod.service` calls `notify()` with a typed event. Add a branded
  tracking deep-link in the payload. *Done when:* each transition reaches the member on
  their enabled channels.
- **C5 — Order search.** *Mobile only:* make the magnifying glass in
  [member_orders_screen.dart:79](mobile/lib/screens/member/member_orders_screen.dart) open a
  search field filtering the already-loaded list by reference code / recipient / address.
  *Done when:* typing filters results; no fake refresh.
- **C7 — Reschedule.** *Backend:* `PATCH /bookings/:id/reschedule { newDate }` →
  `bookingService.reschedule()`, allowed only from `confirmed`/`failed_attempt`, writes
  `rescheduled` history then back to `confirmed`, respecting cutoff + capacity (B2).
  *Mobile:* "Reschedule" action on `booking_detail` with a date picker. *Done when:* a
  rescheduled order re-enters batching for the new date.
- **C8 — Saved addresses (quick win).** Backend is **done** (`/addresses` CRUD). *Mobile:*
  new `SavedAddressesScreen` (list/add/edit/delete) wired to the existing repo methods;
  link it from the member profile placeholder and reuse `address_picker_screen`. *Done
  when:* CRUD works and booking can select a saved address.
- **C9 — Ratings & reviews.** *Data:* `ratings` table (`orderId`, `riderId`, `byProfileId`,
  `stars 1-5`, `comment`, `createdAt`). *Backend:* `POST /bookings/:id/rating` (member,
  only when `delivered`, one per order); `GET /rider/:id/rating-summary` (avg + count).
  *Mobile:* rating prompt on delivered `booking_detail`; show rider avg on track screen.
  *Done when:* a delivered order can be rated once and the rider's average updates.
- **C10 — Customer-visible POD.** *Backend:* include signed photo/signature URLs in
  `GET /bookings/:id` for the sender/recipient. *Mobile:* "View proof of delivery" on a
  delivered booking. *Done when:* member can see the POD photo + collected amount.
- **C11 — Support / help.** Use **B4** for content. For contact, start with a `mailto:`/
  deep-link CTA; upgrade to chat via **R9** later. *Done when:* Help/FAQ/Contact open real
  content instead of snackbars.
- **C12 — COD OTP at handoff.** *Data:* `orders.codOtp`, `codOtpVerifiedAt`. *Backend:*
  generate OTP when COD order goes `out_for_delivery` (notify recipient via B3); POD
  submit requires matching OTP for COD orders. *Mobile:* OTP entry field in `delivery_pod`
  flow. *Done when:* a COD delivery can't be completed without the recipient's OTP.
- **C13 — Account management.** Use **B1**.
- **C14 — Terms/Privacy.** Use **B4**; delete the Lorem ipsum in
  [terms_of_service_screen.dart](mobile/lib/screens/common/terms_of_service_screen.dart).

### 9.2 Rider

- **R3 — Navigation.** Keep external-maps handoff but pass the full ordered stop list as
  waypoints (Google Maps URL or `maps_route_service`). *Done when:* "Navigate" opens the
  optimized sequence, not just the next pin.
- **R6 — Availability toggle (Tier 1).** *Data:* add `availabilityUpdatedAt` to
  `rider_profiles`. *Backend:* `PATCH /rider/availability { isAvailable }` in
  [rider.controller.ts](backend/src/modules/rider/rider.controller.ts); reject going
  offline mid-active-batch. *Mobile:* replace hardcoded `isAvailable: true` in
  [rider_profile_screen.dart:58](mobile/lib/screens/rider/rider_profile_screen.dart) with a
  real toggle (optimistic, revert on error). *Done when:* offline removes the rider from
  `batch.service` candidates and admin list shows `offline`.
- **R8 — Assignment push + 10-min auto-decline.** Use **B3** for push. *Backend:* a
  scheduled check (or timestamp-on-read) that auto-declines an unaccepted intraday
  insertion after 10 min and reassigns. *Done when:* an ignored insertion frees itself.
- **R9 — In-app chat.** *Data:* `messages` (`threadId`, `orderId?`, `fromId`, `toId`,
  `body`, `createdAt`, `readAt`). *Backend:* `POST /messages`, `GET /messages?thread=`;
  push via B3; reuse Supabase realtime for live delivery. *Mobile:* chat screen reachable
  from a stop (rider↔dispatch, rider↔customer). *Done when:* messages deliver live both ways.
- **R10 — Account management.** Use **B1**.
- **R11 — Coverage zones.** *Backend:* `GET /rider/coverage` + admin-side `PATCH
  /admin/riders/:id/coverage`. Rider view stays read-only; add a "request change" that
  notifies admin (B3). *Done when:* admin can edit zones and the rider sees the result.
- **R12 — Help & support.** Use **B4**.

### 9.3 Admin

- **A6 — Analytics drilldown + date range.** *Backend:* extend
  [analytics.controller.ts](backend/src/modules/analytics/analytics.controller.ts) with
  `GET /admin/analytics/dashboard?from&to` and `GET /admin/analytics/riders/:id`. Fix the
  N+1 (see §9.5 A6-perf). *Mobile:* date-range picker + a rider drilldown screen surfacing
  the already-computed leaderboard/activity. *Done when:* admin can scope by date and tap a
  rider for detail.
- **A7 — Data export.** *Backend:* `GET /admin/export/orders.csv?from&to` (and batches)
  streaming CSV. *Mobile:* wire the "Export All Data" placeholder to download/share. *Done
  when:* a real CSV is produced for a date range.
- **A8 — Configurable business rules.** Use **B2**. Wire Cutoff Time + Delivery Fee
  placeholders in [admin_profile_screen.dart](mobile/lib/screens/admin/admin_profile_screen.dart)
  to `settings`. Capacity already works — move it into the same store. *Done when:* changing
  the fee/cutoff affects booking + batching with no code change.
- **A9 — COD reconciliation.** See §9.5 (COD ledger). *Mobile:* an admin reconciliation
  list (per rider/day: expected vs collected, discrepancy state, mark-settled). *Done when:*
  discrepancies are resolvable records, not just alerts.
- **A10 — Rider performance drilldown.** Covered by A6 (`/admin/analytics/riders/:id`).
- **A11 — Broadcast / notification prefs.** Use **B3**; add `POST /admin/broadcast` to
  notify a segment (all members / all riders). *Done when:* admin can send a broadcast and
  users' prefs are respected.

### 9.4 Cross-cutting

- **X1 change password / X2 change email / X3 edit profile** → **B1**.
- **X4 pricing source of truth** → **B2** (+ §9.5 money fixes).
- **X5 push prefs / X6 multi-channel** → **B3**.
- **X7 legal/help content** → **B4**.
- **X8 — Avatar.** *Data:* `profiles.avatarPath`. *Backend:* reuse `upload` module for the
  image; set via `PATCH /me/profile` (B1) with a signed-URL getter. *Mobile:* image picker
  on the profile header (currently initials-only in all three roles). *Done when:* a chosen
  photo replaces initials everywhere the avatar renders.

### 9.5 Architecture fixes for existing features (§8 remediation)

- **Payout ledger (R7, X4, §8 money).** *Data:* `delivery_earnings` (append-only:
  `riderId`, `stopId`, `orderId`, `amountPhp` snapshotted at completion, `payoutStatus
  pending|paid`, `createdAt`). *Backend:* write one row in `pod.service.create()` using the
  **B2** commission value at that moment; `GET /rider/earnings` then **sums recorded rows**
  instead of `count × const`. *Mobile:* delete the local recompute in `rider_profile`; use
  the server summary only. *Done when:* changing the rate never alters past earnings, and
  server/client show one identical number.
- **A6-perf — analytics N+1 + caching.** Replace per-order history fetches with a single
  `history.listAll()` grouped in memory; call `orders.list()` once; add a short-TTL cache
  (e.g. 30–60s) on the dashboard payload. *Done when:* one dashboard load issues O(1)
  repository reads, not O(orders).
- **GPS lifecycle.** Add server-side throttle (ignore writes <Ns apart per rider), a
  retention job (delete `rider_locations` older than N days or downsample to 1/min after a
  shift), and **scope writes to an active batch** (reject if the rider has no in-progress
  route). Add `GET /gps/rider/:id/trail?since=` for the customer map. *Done when:* row
  growth is bounded and only on-route positions are stored.
- **Realtime scoping.** Replace blanket `channel('public:<table>')` subscriptions with
  filtered channels (e.g. `filter: senderId=eq.<me>` / `assignedRiderId=eq.<me>`), and
  consolidate the several per-screen channels into one multiplexed subscription. *Done
  when:* a client only wakes for rows it owns, and refetches are targeted.
- **JWT refresh / session.** Issue an access+refresh pair; add a Dio interceptor in
  [api_client.dart](mobile/lib/services/api_client.dart) that, on 401, refreshes once and
  retries, else routes to login. Stop mapping mid-session 401s to "Invalid email or
  password." *Done when:* an expired token refreshes transparently and only true bad
  credentials show the credentials error.
- **Notification fan-out.** Replace `profiles.list().find(role==='admin')` in
  [pod.service.ts:155](backend/src/modules/pod/pod.service.ts) with a
  `notifyRole('admin', ...)` helper that targets **all** admins via a repository query.
  *Done when:* multiple admins all receive POD/discrepancy alerts.
- **COD reconciliation ledger (A9).** *Data:* `cod_reconciliation` (`orderId`, `riderId`,
  `expectedPhp`, `collectedPhp`, `state open|settled|written_off`, `resolvedBy`,
  `resolvedAt`). *Backend:* create a row on COD POD instead of (or alongside) the alert;
  `PATCH /admin/cod/:id/settle`. *Done when:* every COD delivery has a closeable
  reconciliation record and a per-rider outstanding total.

### Suggested build order (dependency-aware)

1. **B2, B1, B5/payout ledger** — unblock pricing, accounts, and money correctness.
2. **R6** (availability) — standalone correctness fix.
3. **B3, B4** — unblock notifications/prefs and all static content.
4. **C8** (saved addresses) — fastest user-visible win.
5. Feature tier: **C9, C7, C5, A6/A7, A9 + COD ledger**.
6. Architecture: **analytics perf, GPS lifecycle, realtime scoping, JWT refresh, notify-role**.
7. Value-adds: **R9 chat, C12 OTP, X8 avatar, R3 nav, R8 auto-decline**.

---

## Sources

- [PTV Logistics — What to look for in a last-mile delivery app](https://blog.ptvlogistics.com/en/transport-logistics/what-to-look-for-in-a-last-mile-delivery-app/)
- [Elite EXTRA — 9 Last-Mile Delivery App Features to Look for in 2025](https://eliteextra.com/9-last-mile-delivery-app-features-to-look-for-in-2025/)
- [Elite EXTRA — Top 15 Last Mile Delivery Software in 2025](https://eliteextra.com/top-15-last-mile-delivery-software-in-2025-a-comprehensive-comparison-guide/)
- [DispatchTrack — The Ultimate Delivery Driver App: Must-Have Features](https://www.dispatchtrack.com/blog/delivery-driver-app)
- [Onfleet — Best Courier Dispatch Software for 2026: Buyer's Guide](https://onfleet.com/blog/courier-dispatch-software/)
- [Track-POD — Courier Software & Proof of Delivery](https://www.track-pod.com/courier-software/)
- [Detrack — Delivery Management Software](https://www.detrack.com/)
- [Spoke — Best Proof of Delivery Apps for Courier Companies](https://spoke.com/dispatch/blog/proof-of-delivery-app)
- [iCoderz — Food Delivery App Features for 2026 (ratings, support, COD/OTP)](https://www.icoderzsolutions.com/blog/food-delivery-app-features/)
- [Shopify App Store — COD OTP Verification (Hillteck)](https://apps.shopify.com/order-verification-by-call-1)
