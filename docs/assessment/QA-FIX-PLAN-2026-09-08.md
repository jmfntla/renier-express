# Renier Express — Fix Plan, grouped by touchpoint

From the adb device sweep of 2026-09-08 (SM-A515F, app 1.0.2 vc3, staging API).
66 findings. Full report: `https://claude.ai/code/artifact/691cadb0-404c-4631-ad4f-f449a5f245fc`

**This document is ordered for implementation, not by severity.** Findings are grouped by the
file or module they actually touch, and the waves are ordered so that nothing you build in an
early wave gets rewritten by a later one.

---

## How to read this

Each entry is `Fxx [severity] — what to change`. Severity still matters for *whether* you do a
fix; it does not decide *when*. The waves decide when.

The ordering rule is: **anything with more than one consumer gets settled before its
consumers.** Three specific traps this avoids:

| If you do this first… | …you will redo it |
|---|---|
| Add a confirm dialog to Cancel Booking (F60) | The shared dialog's own layout is wrong (F19); you'd add a caller, then change the component under it |
| Patch "Delivered To" on the rider stop screen (F43) | The same wrong field feeds 5 screens (F41, F42, F68); each patch is a separate guess at the same missing data |
| Fix the member booking form's same-day copy (F56) | The rule itself is undecided across 3 code paths (F61, F70); the copy changes again once it's settled |

**Suggested sequence: Wave 0 → 1 → 2 → 3 → 4.** Waves 3 and 4 parallelise freely; within
Wave 3 each file is independent of the others.

---

# Wave 0 — Ship-blockers, no dependencies

Do these first. Neither is coupled to anything else, and the first is the reason the current
APK should not be distributed.

> **Status (2026-09-08, this branch):**
> | | |
> |---|---|
> | **F24** | **Done.** Controllers default to empty in every environment; the demo chips are behind `kDebugMode`, so release AOT drops the branch and the seed passwords are not in `libapp.so` at all. Regression test in `mobile/test/login_screen_test.dart`. |
> | **F3** | **Tooling done, rotation still owed.** `backend/scripts/rotate-seed-passwords.js` + `npm run db:rotate-seed-passwords`. Someone with the staging `DATABASE_URL` has to run it — see below for why re-seeding never would have worked. |
> | **F4** | **Already resolved.** Both were committed in `9d34a90` (merged as #51), after the 1.0.2 APK under test was built. Nothing untracked remains. |
> | **F51** | **Documented, console step owed.** Procedure in `docs/workflow/APK-DISTRIBUTION.md` prerequisite 3. Needs the release keystore, which is not in the repo. |

## `mobile/lib/screens/auth/login_screen.dart`

- **F24 [BLOCKER] — Remove shipped credentials.** Lines 19–29 blank the email/password fields
  only when `RuntimeEnv.env == 'test'`, so debug, staging *and* the release APK all open
  pre-filled with `member@renierexpress.local` / `member123`. Lines 185–214 add three ungated
  `_DemoChip` buttons hardcoding all three roles including **admin** — no `kDebugMode`, no
  feature flag. Delete the chips or gate them behind a debug-only build flag, and default both
  controllers to empty in every non-test environment.
  - Note: this file is touched again in Wave 3 (F26, F65). Doing F24 now is still correct — it
    is a deletion, and it does not conflict with the later layout/flow work.

## `backend` — credentials & deployment (no single file)

- **F3 [MED] — Rotate the staging seed passwords.** `admin123` / `member123` / `rider123` all
  authenticate against `renier-api-staging`. `scripts/seed-postgres.js` already refuses to set
  these on a remote DB, so these rows predate that guard. Rotate them; F24 is only half a fix
  while these still work.
  - **Why the guard was never going to fix this on its own:** `seed-postgres.js` `SELECT`s by
    email and `continue`s on a hit (`= ... already exists, skipping`). It only ever INSERTs.
    Setting `SEED_ADMIN_PASSWORD` on Railway and redeploying is a no-op against a row that is
    already there, so the well-known passwords survive every deploy. Rotation had to be a
    separate UPDATE, and now is: `npm run db:rotate-seed-passwords`. It validates all three
    passwords before opening a connection, refuses the well-known ones and anything under 12
    characters, runs in one transaction, bumps `token_version` (without which every JWT already
    issued against the old password keeps working until it expires), and never prints a password.
  - **Still owed:** running it. It needs the staging `DATABASE_URL`, which is not in the repo.
- **F4 [INFO] — ~~Decide the fate of the simulation module.~~ Resolved before this plan was
  written.** Both `backend/src/modules/simulation/` and
  `db/migrations/0004_simulation_isolation.sql` are tracked as of `9d34a90` (merged as #51) — the
  sweep ran against the 1.0.2 APK, which predates that merge. `scripts/migrate.js` applies `0004`
  automatically on boot (`MIGRATE_ON_BOOT` defaults on), and `app.module.ts:77` only registers
  `SimulationModule` when `SIMULATION_ENABLED === 'true'`. The removal path, if it is ever wanted,
  is `docs/testing/SIMULATION-HARNESS-REMOVAL.md`. No action; F16 can be reasoned about directly.
- **F51 [LOW] — Allowlist the release signing SHA** with Google Play services. Non-fatal
  (`GoogleCertificatesRslt: not allowed` in logcat, Maps still render) but resolve before wider
  distribution.
  - **Root cause confirmed:** `mobile/android/app/google-services.json` has an **empty
    `oauth_client` array** — no `certificate_hash` for any signer, release or debug. Play services
    has nothing to match the APK's certificate against. This is separate from the Maps key
    restriction the docs already cover; that one gates tiles, this one gates Play-services APIs.
  - **Owed:** a console step, not a code change. Add the release SHA-1 + SHA-256 (and the debug
    SHA-1) as fingerprints on the Firebase Android app, re-download `google-services.json`, and
    commit it — the regenerated file should carry an `oauth_client` entry. Written up as
    prerequisite 3 in `docs/workflow/APK-DISTRIBUTION.md`. Needs the release keystore, which is
    deliberately not in the repo.

---

# Wave 1 — Shared components and one shared data model

Every item here has multiple consumers. Fixing these first means the Wave 3 screen work is
additive rather than corrective.

> **Status (2026-09-08, this branch): all six done.**
> | | |
> |---|---|
> | **F19** | **Done.** `AppConfirmationDialog` now lays its actions out as one trailing-aligned row (`AlertDialog`'s own `OverflowBar`, `VerticalDirection.up` so a too-wide pair stacks with confirm on top). Both `dialog.cancel` / `dialog.confirm` keys unchanged. Note: `destructive` resolves to the same fill either way — the palette has no danger token distinct from the brand red — so the flag is documented, not yet visible. |
> | **F23** | **Done.** "Sign Out" everywhere: row label, dialog title, confirm button, all three profiles. Per-role message text, `_logout` method names and `TestKeys.*Logout` unchanged. |
> | **F10** | **Done.** The camera badge's centre is pinned to the circle's outer edge at 45°, so its inner edge sits `radius − badgeDiameter/2` from the centre. The widget occupies a square 4–9px larger than the circle. Clearance to the initials' glyph box went from **−4.4px (overlapping)** to +1.8px at r=22 (admin), and +0.9 → +5.7px at r=32 (rider) — the two radii the sweep reproduced the bug on. |
> | **F41/F42/F43/F68** | **Done, as one piece of work.** See below. |
> | **F38/F30** | **Done.** Both forms now revalidate on user interaction rather than only on submit. `create_booking_screen` uses `AutovalidateMode.onUserInteraction` on the COD amount, item description and the two name fields; `register_screen`'s terms checkbox became a `FormField<bool>` with the same mode, which also moved the terms rule inside `_formKey.validate()` instead of a separate check after it. Validation *rules* are unchanged — COD of 0 is still rejected on the same keystroke, and there is a test for that. |
>
> **The pickup/delivery refactor, concretely.** The stop rows already carried the right data:
> `contact_name` / `contact_number` / `address` are written per leg at booking creation, so a
> pickup stop's contact is the sender at the pickup address and a delivery stop's is the
> recipient at the dropoff address. The screens were ignoring those columns and rendering the
> *order's* endpoints instead. Three things changed:
>
> 1. **One source of truth, in `mobile/lib/models/app_models.dart`:** a `StopKind` enum and a
>    `StopTarget` value type ("where this stop sends the rider, who they meet, and what is at
>    the other end"), exposed as `.kind` / `.target` on `RouteStop`, `BatchStopDetail` and
>    `RiderDeliveryItem`. The rider's next action also moved here — `riderPrimaryAction`,
>    `riderSecondaryAction`, `riderActionLabel` — so the route card and the stop screen read the
>    same map and a card cannot advertise an action the stop screen would not perform (**F41**).
>    `StopKind.collectsCash` is false for a pickup, which is the whole of **F42**.
> 2. **Three payloads filled the gaps:** `route.service.riderToday()` adds `recipientName`,
>    `rider.service.getDeliveries()` adds the stop's own `stopContactName` / `stopContactNumber`
>    / `stopAddress` plus the order's `senderName`, and `RouteStop` now parses `contactNumber`.
> 3. **A real backend bug, found on the way:** `intraday.service.ts` created the **pickup** stop
>    with `contactName: order.recipientName` — the recipient on both legs. Every same-day
>    insertion produced two stops that were genuinely indistinguishable in the data, not just in
>    the UI. It now looks up the sender profile. Regression test in `intraday.service.spec.ts`.
>
> Consumers updated: `admin_batch_detail_screen` (the stop card and both stop pickers — the two
> stops of one order no longer render identically, **F68**), `rider_route_screen`,
> `delivery_execution_screen` (the "Order Ownership → Delivered To" card is now scoped to the
> stop, and the order-status pill is captioned so "Pickup 1" + "Out For Delivery" no longer reads
> as a contradiction), `rider_delivery_history_screen` and `booking_detail_screen` (**F43**).
> Regression tests in `mobile/test/stop_target_test.dart`.
>
> **Note for whoever picks up Wave 3:** F40's dead end is untouched and still blocks POD /
> pickup-proof testing. F41's CTA is now correct, but a pickup stop whose *order* has advanced
> past pickup still offers no action — that mismatch is F40, not F41.

## `mobile/lib/widgets/app_ui.dart` — the shared confirm dialog (`:929–950`)

Used by 10 screens: both rider proof screens, `rider_route_screen`, all three profiles,
`admin_batch_detail_screen`, `admin_orders_screen`, `admin_generate_batches_flow_screen`,
`delivery_execution_screen`.

- **F19 [LOW] — Fix the action layout.** It stacks a right-aligned text "Cancel" *above* a
  full-width filled primary. Move to a standard bottom action row.
- **F23 [LOW] — Settle the verb.** The profile row says "Logout", the dialog title "Sign out",
  its button "Sign Out". Pick one and thread it through.

> **Do this before F60.** F60 adds a *new* caller of this dialog. Fix the component, then add
> the caller.

## `mobile/lib/widgets/profile_avatar.dart` (`:135–189`)

Used by all three profile screens **and** `screens/common/account_settings_screens.dart` — four
consumers, one fix.

- **F10 [MED] — The camera badge covers the initials.** Observed on both "RA" (admin) and "DR"
  (rider). The code already carries a comment acknowledging this and scales `badgeIconSize` /
  `badgePadding` to compensate — the compensation is insufficient at the tested radius. Move
  the badge to the circle's outer edge, or inset the initials.

## Pickup vs delivery semantics — one model, five screens

This is the single highest-leverage refactor in the list. The stop/route payload exposes the
**order's** endpoints, so every consumer renders "From sender → To recipient" regardless of
which leg the stop actually is. Decide once what a stop's *own* target is, then let the screens
read it.

- **F68 [MED] — `admin_batch_detail_screen.dart`:** stops 2 (PICKUP) and 3 (DELIVERY) render
  byte-identical apart from the chip — both "From: Isabel Navarro … To: Liza Mendoza". Neither
  says where the rider goes for *that* stop.
- **F41 [HIGH] — `rider_route_screen.dart`:** a stop labelled `PICKUP` offers **"Capture POD &
  Complete"**. A dedicated `pickup_proof_screen.dart` and `/rider/pickup-proof/:orderId/:stopId`
  route already exist and are simply not reached.
- **F42 [HIGH] — `rider_route_screen.dart`:** the COD badge renders on **pickup** stops as well
  as delivery stops for the same order (₱3,580 twice on order 0008; ₱1,660 twice on 0002). The
  rider does not collect at pickup; this invites collecting twice.
- **F43 [MED] — `delivery_execution_screen.dart`, `rider_delivery_history_screen.dart`,
  `booking_detail_screen.dart`:** a screen titled "Pickup 1" shows a status chip "Out For
  Delivery" and a card headed "Order Ownership → Delivered To". History has a row reading
  "Assigned as Pickup … Out For Delivery". The member's Booking Details leads Route Info with
  "Delivered To" on a booking that has never been picked up.

> Treat F41/F42/F68/F43 as **one** piece of work. Patching them screen-by-screen is five
> guesses at the same absent field.

## Stale validation errors — one pattern, two forms

- **F38 [MED] — `create_booking_screen.dart`:** the COD error "Enter the item amount to collect"
  stays red after a valid `2500` is typed, in the same frame the total correctly recalculates to
  ₱2,600. Also observed on Item Description.
- **F30 [LOW] — `register_screen.dart`:** "You need to accept the terms to continue." stays after
  the checkbox is ticked.

Both are "errors only clear on next submit". Fix the validation-revalidation trigger once and
apply to both forms.

---

# Wave 2 — Backend contracts

These change what the client receives. Settle them before the Wave 3 screens that display it.

> **Status (2026-09-09, this branch): all done.**
> | | |
> |---|---|
> | **F16** | **Done.** One `isInCurrentTestRunScope` / `scopeToCurrentTestRun` helper in `backend/src/common/test-run-scope.ts`, applied to `previewSummary()`, `generate()`, `list()` and `eligibleStops()`, to `AnalyticsService.dashboard()` / `riderDetail()` / `exportOrdersCsv()`, and to `OrderRepository.listPage` in both persistence modes. The dashboard counters and the admin order list now hide exactly what batching hides. |
> | **F67** | **Done.** `BatchService.deriveBatchStatus()` is the single derivation, and both the list and the detail serve `status` (`draft`/`assigned`/`active`/`completed`) plus `statusLabel` (`Unassigned`/`Assigned`/`In Progress`/`Completed`). `BatchDetail`'s flag-derived getter and `admin_orders_screen`'s relabelling switch are gone. |
> | **F55** | **Done.** `parseEntityId()` (`common/pipes/`) validates every deep-linkable path id, with a message a member can act on; SQLSTATE `22P02` maps to a 400 in `PgService.query` as the net under it. `/bookings/not-a-uuid`, `/12345`, `/intraday` and `/%20` return 400; an unknown but well-formed uuid still returns 404. |
> | **F18** | **Done.** `GET /bookings` and its siblings now carry descriptions naming the admin/member counterpart and an explicit `@ApiResponse(403)`. No behaviour change. |
> | **F61** | **Done.** Reschedule moves the delivery leg; an outstanding pickup keeps its date unless it no longer fits (stranded before today, or after the new delivery date). A `failed_attempt` booking was already collected, so its pickup date survives. Only stops whose date actually changes are re-dated and detached, so a pickup that has not moved keeps its batch, route position and completion state. |
> | **F56/F70** | **Done, as one rule.** See below. |
> | **F69** | **Resolved before this pass, plus one residual.** The "357 / 200 deliveries to train" bar under a "Collecting data" chip was deleted in `2869aa3`, which post-dates the 1.0.2 APK the sweep ran against; models now train from the bundled dataset on boot. The residual was that `phaseOf` reported **any** missing artifact as `training`, so a deploy with `AI_BOOTSTRAP=off` or a failed training run still promised the admin a result. `AiService` now tracks runs actually in flight and reports `unavailable` otherwise, and the card explains its own dashes. |
>
> **The same-day rule, settled.** Three paths reached a same-day pickup and disagreed: the member's
> explicit request refused it, reschedule reached it unguarded, and admin manual entry defaulted to
> it. The rule is now: **same-day pickup exists only through the intra-day insertion path, and is
> offered when the request is inside the daily cutoff, pickup and dropoff are in coverage, and a
> rider is genuinely on the road near the pickup.** Concretely:
>
> 1. **The refusal was real, and now says which condition failed.** Neither the cutoff nor coverage
>    was the cause — `createIntraday` requires a rider who is simultaneously available, holds a batch
>    for today, has a `rider_locations` row at all, and is inside 15 km. It now counts riders on
>    route and distinguishes "nobody is out today" from "riders are out, none near you".
> 2. **The cutoff applies to same-day too.** `createIntraday` never checked it, so after 20:00 the
>    regular path pushed pickup to a later day while the same-day path would still take today. It now
>    uses the same `isPastDailyCutoff` / `SettingsService.getCutoffTime()` pair, with the same
>    simulation escape hatch `validateBookingDates` has. This also makes the FAQ's 8 PM claim true
>    (**F64**, Wave 4) rather than something to correct.
> 3. **"Nearby" now means "now".** `riderLocations.getLatest()` has no recency bound, so a fix from
>    days ago qualified a rider who was nowhere near. A 15-minute freshness window bounds it —
>    a trust window on the fix, distinct from the `gps_retention_hours` retention setting.
> 4. **The client stops discarding the reason.** `create_booking_screen` kept a
>    `_isIntradayUnavailable` flag set by substring-matching one sentence, which greyed the toggle out
>    for the rest of the screen's life under generic copy. It now keeps the server's own message as
>    the toggle's subtitle and leaves the control usable, because a rider moving into range or a
>    different pickup address changes the answer.
> 5. **F70 reconciled.** `admin_create_order_screen` keeps today as the default (an admin entering a
>    walk-in order normally is), but its picker no longer accepts backdated pickups — a stop on a past
>    date is never batched — and the info card says what actually happens: the order joins the pending
>    pool for its pickup date and does **not** dispatch a rider the way a member same-day request does.
>
> **Verification:** backend `npm run build` clean, `npx jest` 178/178, `app.e2e-spec` 58/58,
> `flutter analyze` clean, `flutter test` 36/36. `test/directions-api.e2e-spec.ts` fails on this
> machine for an unrelated reason — it calls the live Directions/OSRM endpoints and gets an HTML
> error page back; that file is untouched by this wave.
>
> **Note for whoever picks up Wave 3:** F15's copy fix now has its dependency (F16) landed. F21's
> "218 orders above No orders found" is still the label bug it always was, but the total it prints is
> now test-run scoped, so the two numbers at least come from the same population.

## `backend/src/modules/batch/batch.service.ts`

- **F16 [BLOCKER] — Test-run isolation is applied in exactly one place.** `previewSummary()`
  (`:1496`) filters:
  ```ts
  currentTestRunId ? stop.testRunId === currentTestRunId : !stop.testRunId
  ```
  With no test-run context — which is what the mobile app always sends — it counts only
  **untagged** stops. On staging 200/200 bookings carry `testRunId="sim-20260908-1"`, so preview
  returns 0 for every date. Meanwhile `list()` applies no equivalent filter, and neither does the
  dashboard analytics counter. Result: admin sees "Pending Bookings 37" and "Active Batches 7"
  that batching will never touch.
  **Verified by experiment:** a real untagged booking took `preview-summary` for its date from
  `stopCount:0` to `stopCount:3` immediately. Batching itself is healthy — apply the same filter
  consistently across `previewSummary()`, `list()` and the analytics counter, or scrub the tagged
  rows from staging.
- **F67 [MED] — One batch, three status vocabularies:** "In Progress" in the list, "Assigned" in
  the detail, "Active" after optimisation. Normalise at the source.

## `backend/src/modules/booking/booking.service.ts`

- **F61 [MED] — `rescheduleBooking()` overwrites the pickup date.** Around `:780` it writes
  **both**:
  ```ts
  preferredPickupDate: newDate,
  preferredDeliveryDate: newDate,
  ```
  The client dialog is titled "Select new delivery date" and offers only a delivery date, so a
  booking that was pickup Sep 9 / delivery Sep 10 silently became pickup Sep 15 / delivery
  Sep 15. Decide whether reschedule moves one date or both, and make the dialog say so.

## `backend/src/modules/booking/booking.controller.ts`

- **F55 [MED] — Any malformed booking id returns HTTP 500.** `@Get('bookings/:id')` (`:45`)
  passes the raw param to a uuid column:
  ```
  /bookings/not-a-uuid -> 500    /bookings/12345 -> 500
  /bookings/intraday   -> 500    /bookings/%20   -> 500
  ```
  Validate the param and return 400/404. Matters because `/member|/admin|/rider/bookings/:id` are
  deep-linkable, so a stale notification id yields a 5xx. (`intraday` is POST-only —
  `intraday.controller.ts:16` — which is why it falls through to `:id` at all.)
- **F18 [INFO] — `GET /bookings` returns 403 for admin** (admin must use `/admin/bookings`).
  Not wrong, but it traps anyone reading the Swagger docs.

## Same-day / intraday — settle the rule across three paths

Three code paths reach a same-day pickup+delivery and they disagree:

| Path | Behaviour |
|---|---|
| Member's explicit same-day request | **Refused** (F56) |
| Member reschedule | Reaches it unguarded (F61) |
| Admin New Manual Delivery | **Defaults** to it (F70) |

- **F56 [MED] — The refusal is unexplained, and appears to be wrong.** At 12:26 PM the toggle
  greyed out to "Same-day pickup is currently unavailable for this booking" with no snackbar,
  no dialog and no reason. I checked both plausible causes against the live settings and **both
  clear**:
  - `cutoffTime` is `"20:00"` — the request was 7½ hours inside the cutoff.
  - Pickup (Imus, Cavite) sits inside three coverage hubs, including a dedicated Cavite hub
    (14.3869, 120.8816, r=34 km).

  So this is not a misconfiguration. `intraday.service.ts` *does* throw specific
  `BadRequestException` messages (`:93, :135, :150, :156`) — including a coverage message — so
  **the backend supplies a reason and the client discards it.** Two jobs: surface the real
  message in `create_booking_screen.dart`, and find out why an in-cutoff, in-coverage request is
  refused at all.
- **F70 [MED] — `admin_create_order_screen.dart`** defaults both dates to today and states it
  "bypasses the member booking flow". Reconcile with whatever rule F56 settles on.

## `backend/src/modules/ai/ai.service.ts`

- **F69 [MED] — Threshold met, status still "Collecting data".** The XGBoost/Delivery-ETA card
  shows a 100%-full bar and "357 / 200 deliveries to train" — exceeded by 157 — while the chip
  reads "Collecting data" and both metrics render "—". Either trigger training or correct the
  status/threshold display. (The Prophet card is self-consistent at 19/90 days.)

---

# Wave 3 — Per-screen mobile work

Each file below is independent of the others. Parallelise freely.

> **Status (2026-09-09, this branch): all 38 findings done.**
> Verification for the whole wave: backend `npm run build` clean, `npx jest` **180/180**,
> `app.e2e-spec` **58/58**, `flutter analyze` back at its pre-wave baseline (one
> pre-existing `deprecated_member_use` info), `flutter test` green. `directions-api.e2e-spec`
> still fails on this machine for the unrelated live-endpoint reason recorded in Wave 2.
>
> **F40 was the one with a root cause worth naming.** `assigned -> out_for_delivery` is a
> legal edge in `STATUS_TRANSITIONS`, but `status.service.ts` only closed the pickup stop on
> `picked_up` / `arrived_at_hub`. Any order that took the shortcut — which is exactly what
> the simulation seeder does, since `statusPath()` walks the shortest legal path — left a
> pickup stop that nothing could ever close. That single open row is what made the batch
> counters read "0 of 4 completed / 4 stops remaining" for a batch already out for delivery,
> and what left the stop screen with no action to offer behind a "Continue Pickup" CTA.
> Three changes: `POST_PICKUP_STATUSES` in `common/constants/status-transitions.ts` (one set,
> also replacing `booking.service.ts`'s inline copy from Wave 2's F61); the status service
> closes an outstanding pickup stop on any of them, annotating the stop when it was closed by
> inference rather than by a rider; and migration `0005_close_orphan_pickup_stops.sql`
> backfills the rows already written that way, dating each from its order's own history.
> On the client, `riderStopIdleReason` distinguishes the four situations that used to render
> as one sentence, so a completed pickup reads as complete instead of as a dead end.
>
> **Still open after this wave — the same-order integrity hole F40 sits on.** The transition
> table lets a rider mark a delivery stop `out_for_delivery` on an order that never passed
> through `picked_up`, which also skips the proof-of-pickup requirement that
> `picked_up` enforces. Closing the pickup stop makes the data honest; it does not decide
> whether that path should exist. Every order gets both a pickup and a delivery stop at
> creation, so there is no legitimate no-pickup order in this system — but removing the edge
> changes the seeder and `e2e/helpers/api-driver.ts`, so it is a decision, not a cleanup.
>
> **Verified only headlessly.** Every geometry fix in this wave (F2, F5, F14, F28, F32, F49,
> F66, F7) and the whole of F34's live geocoding need a device: there is no emulator on this
> machine and the Maps key is restricted by package name + signing SHA-1.

## `mobile/lib/screens/admin/admin_home_screen.dart`

- **F1 [MED]** — `:205` hardcodes `'Good afternoon, $firstName'`. Observed at 07:34 and 08:11.
  Same literal at `member_home_screen.dart:150` — **one fix, two files.** The rider home already
  renders "8:21 AM PHT" correctly, so the clock handling is fine; this is purely a string.
- **F2 [MED]** — `_DashboardStatCard` is a `Column` with `Spacer()` + `Flexible` subLabel. When
  the title wraps to two lines ("Pending Bookings"), the Spacer collapses and Flexible squeezes
  the subtitle below one line's height, so "Not yet batched" is cut through the glyphs rather than
  ellipsised. `maxLines`/`overflow` guard horizontal overflow only. Worsened by the device's
  display-size override (density 450 vs physical 420).
- **F15 [LOW]** — Nothing explains the "37 pending / 0 schedulable" gap, and "Status: Available"
  beside "0 stops" reads as a contradiction. Copy fix; depends on F16 landing first.

## `mobile/lib/screens/admin/admin_orders_screen.dart`

- **F21 [HIGH]** — `:606–608` renders `_filteredOrders(data.orders)` but labels it with
  `data.ordersTotal`, the unfiltered server total. Produces "218 orders" directly above
  "No orders found".
- **F5 [HIGH]** — The FAB sits on top of the second batch card's stat row, hiding its stop count
  at every scroll offset. Reserve bottom padding for it.
- **F22 [HIGH]** — Rider cards render a bare UUID over two lines
  (`afeb0822-8a24-4fe5-a15a-74526d3b2282`) with no label. Replace or remove.
- **F6 [MED]** — The stat row truncates "Delivery" → "Delive…" once a count widens.
- **F8 [LOW]** — Region pill and status pill share the same red; red reads as error on an
  in-progress batch.

## `mobile/lib/screens/admin/admin_batch_detail_screen.dart`

- **F66 [HIGH]** — Header text is painted directly onto the map tiles: the reference code runs
  through road lines and place labels, "Demo Rider" collides with the Hub/Pickup/Delivery legend
  chips, and the "Date"/"Stops" labels are near-invisible. **Every one of those values is already
  rendered legibly in the cards below the map** — simplest fix is to delete the overlay.
- (F68 handled in Wave 1.)

## `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`

- **F13 [MED]** — `:1223–1243` (duplicated at `:2780–2796`). Set Min = 10, press Max `+` once:
  Max becomes 1, and `if (v > 0 && _min >= v) _min = v - 1` sets Min to 0, rendering as "Auto".
  The admin's explicit value is discarded with no snackbar and no undo, and the clamp fires on the
  *first* increment. A `warningText` for min ≥ max exists at `:1248` but the clamp pre-empts it,
  making that warning unreachable. **Fix both copies.**
- **F17 [MED]** — The date picker allows past dates (Sep 1–7 selectable on Sep 8). The member
  reschedule picker already greys past dates correctly — **reuse that picker's config.**
- **F14 [LOW]** — The `−` control keeps enabled styling while being a no-op at the "Auto" bound.

## `mobile/lib/screens/admin/admin_profile_screen.dart`

- **F11 [HIGH]** — Links none of `/help-faqs`, `/delivery-guidelines`, `/contact-support`,
  `/privacy-policy`, despite `app.dart` declaring all four "reachable from every role's profile".
  The member profile has the complete block; copy it. **Privacy Policy is unreachable for admin
  and rider — a store-review risk.**
- **F12 [LOW]** — Icon accents follow no rule (teal / red / grey mixed); "Open Analytics
  Dashboard" is the only teal-outlined primary in an otherwise red app.

## `mobile/lib/screens/rider/rider_profile_screen.dart`

- **F11 [HIGH]** — Links `/contact-support` only (surfaced as "Help & Support"). Still missing
  Help & FAQs, Delivery Guidelines, Terms, Privacy Policy.
- **F48 [LOW]** — Coverage zones render raw lowercase enum values: `makati`, `bulacan`.
- **F49 [LOW]** — Earnings period chips overflow the right edge; "All" is clipped with no scroll
  hint.

## `mobile/lib/screens/rider/rider_route_screen.dart` & `rider_home_screen.dart`

- **F44 [MED]** — The route screen shows "1 / 4 Stops" above a bar rendered **100% filled**,
  while the home screen calls the same batch "0 of 4 completed" with an empty bar. Two screens
  disagree on the count, and the bar is bound to neither.
- (F41, F42 handled in Wave 1.)

## `mobile/lib/screens/rider/delivery_execution_screen.dart`

- **F40 [HIGH]** — Dead end. Home advertises "0 of 4 completed / 4 stops remaining" with a
  "Continue Pickup" CTA; following it reaches a note field and **"No further rider action is
  available right now."** The stop's own history shows it already reached *Out For Delivery* at
  06:00 — batch counters read the stop as incomplete while the order has advanced past pickup.
  **This blocks all POD/pickup-proof testing**, so `delivery_pod_screen.dart` and
  `pickup_proof_screen.dart` remain entirely unverified. Fix this first among rider work.

## `mobile/lib/screens/rider/rider_delivery_history_screen.dart`

- **F45 [MED]** — "66 Total / 46 Completed / 12 Failed" — 46 + 12 = 58, leaving 8 in no bucket.
  Laid out as a partition but isn't one.
- **F46 [MED]** — The same status renders in two colours in one list: "Out For Delivery" is a red
  pill on one card and amber on the card directly below.
- **F47 [LOW]** — Rows truncate the destination away: "Governor Halili Ave → …" shows only the
  origin.

## `mobile/lib/screens/member/create_booking_screen.dart`

- **F36 [MED]** — "1 of 3" and three dots in the header on a single-page form ending in "Create
  Booking". The counter never advances; steps 2 and 3 do not exist.
- **F56** — surface the backend's real refusal reason (see Wave 2).
- **F35 [LOW]** — The saved address truncates to two lines with **no ellipsis**, so the value
  looks complete when it isn't.
- **F37 / F71 [LOW]** — The time-window dropdown is the only field with no label. The admin
  manual-delivery form already renders this concept as three labelled icon cards — **reuse it.**
- **F39 [LOW]** — "Save Sender Address?" fires *after* the booking is created, on top of the
  success snackbar.
- (F38 handled in Wave 1.)

## `mobile/lib/screens/member/address_picker_screen.dart`

- **F32 [MED]** — The search field autofocuses, so the map opens half-covered by the keyboard with
  its action buttons off-screen.
- **F33 [MED]** — Opens with bare coordinates as the "Selected address" (`14.40810, 121.04150`) —
  no reverse geocode on the initial pin. Tapping "Use Address" immediately files a booking whose
  pickup address is a coordinate pair.
- **F34 [MED]** — Reverse geocoding returns Plus Codes and mixed locales:
  `H25F+F8R, Valero, Makati, Kalakhang Maynila` — a machine code as the street, and "Kalakhang
  Maynila" where the search path returned "Metro Manila" for the same city. Set an explicit
  language/region on the geocode call and prefer a named result over a Plus Code. **These persist
  into saved addresses** (a saved pickup read `CW5G+WJC, Imus, Cavite`).

## `mobile/lib/screens/member/booking_detail_screen.dart`

- **F60 [HIGH]** — "Cancel Booking" is the filled primary (Reschedule is the outlined secondary)
  and fires **immediately** — no confirmation, no undo — while the fully reversible Sign Out gets
  a dialog. **Do after Wave 1's F19.**
- **F62 [LOW]** — "Cash on Delivery: No" sits beside "Recipient Due: PHP 100.00". One of the two
  is wrong or badly worded.
- **F63 [LOW]** — "Cancelled" renders with the same green timeline dot as "Confirmed".

## Smaller single-file items

| File | Fix |
|---|---|
| `screens/member/member_onboarding_screen.dart` | **F31 [LOW]** — `:315` typo "saved **adresses**" |
| `screens/member/member_orders_screen.dart` | **F59 [LOW]** — filter copy shown under the *All* filter on an account with zero bookings; should read as a first-run state |
| `screens/member/saved_addresses_screen.dart` | **F57 [LOW]** — the card repeats the recipient name as its own label, showing the same name twice with no styling difference |
| `screens/common/notification_preferences_screen.dart` | **F53 [MED]** — an intermittent failure renders "Can't reach the server. Please check your internet connection" on a healthy connection (endpoint returns 200), **with no retry button** — the only exit is to back out. Fix the message and add a retry |
| `screens/auth/register_screen.dart` | **F27 [MED]** ellipsised helper "Contact Renier Express on Facebook for i…"; **F29 [MED]** the consent label names a Privacy Policy that is not linked anywhere on the screen; **F28 [LOW]** dropzone label runs into its dashed border |
| `screens/auth/login_screen.dart` | **F65 [MED]** — "Forgot Password?" fires instantly with no confirmation and no field of its own, using whatever is in the Email box. Combined with F24 the default outcome is a reset against the demo account. Give it its own screen. **F26 [LOW]** — an inline error pushes the Register link below the fold (still scroll-reachable) |
| shell screens (`*_shell_screen.dart`) | **F7 [MED]** — inconsistent app bars across root tabs: Manage shows a back arrow with nothing to go back to; titles differ in alignment |

---

# Wave 4 — Config, content and platform

Independent of everything above.

## `mobile/android/app/src/main/AndroidManifest.xml` + `mobile/.env`

- **F25 [RESOLVED 2026-09-14] — Deep links are not supported; the dead config is gone.**
  The original finding stands as reported: the manifest declared only `MAIN`/`LAUNCHER`, so
  the verification command in the first draft of this plan could never succeed —
  ```
  adb shell am start -a android.intent.action.VIEW -d "renierexpress://register?code=..."
  -> Error: Activity not started, unable to resolve Intent
  ```
  (reconfirmed on a connected SM-A515F). **Do not use that command as a check** — there is no
  `renierexpress://` handler and none is planned.

  Resolved by deleting the config rather than building the feature. `APP_SCHEME` is gone from
  `mobile/.env.example` and `MOBILE_APP_SCHEME` from `backend/.env.example` and both context
  docs' variable lists. Neither was read anywhere: no `lib/`, `android/`, or `backend/src`
  reference existed, there is no `uni_links`/`app_links` dependency, and no
  `CFBundleURLTypes` on iOS. Nothing regressed because nothing consumed them.

  The rationale is that no flow emits a link to open. All three account mails
  (`backend/src/modules/mail/mail.service.ts`) deliver a **6-digit code typed into the app** —
  password reset, email verification, and email change — which is the settled design, not a
  stopgap. A custom scheme only pays off once something mails a URL.

  `app.dart:167` still reads `?code=` / `?token=` into `RegisterScreen.initialInviteCode`.
  That is left in deliberately: it is inert (the only caller is a bare `context.go('/register')`),
  it costs nothing, and it is the half that would be needed first if invite links are ever built.

  **F20 is unchanged by this** — an invite code is still retyped by hand. If that becomes worth
  fixing, the cheaper route is an `https://` App Link on a domain already owned, not a custom
  scheme: it survives being pasted into clients that only linkify `http(s)`, and degrades to a
  web page instead of a dead tap when the app is not installed. That is a product decision,
  scoped separately from this config cleanup.
- **F50 [INFO] — Already fixed in tree, not in the shipped APK.** The manifest sets
  `android:label="Renier Express"` as of `e8c975c`, but the installed 1.0.2 (vc3) predates it and
  the Android permission prompt reads "Allow **renier_express** to access…". Release-gating, not
  a code bug.

## `mobile/lib/screens/common/support_screens.dart`

- **F64 [HIGH] — The FAQ contradicts the app.** Two of the three claims are wrong:
  - **"A rider will be assigned within 30 minutes"** vs the booking form's own toggle: "a nearby
    rider accepts within **10 minutes**". One feature, two published numbers.
  - **"Go to the Bookings tab and tap the + button"** — there is no Bookings tab (the nav is
    Home / Orders / Notifications / Profile) and no `+` button; booking starts from a card on Home.
  - *Correction from the original report:* the **8:00 PM cutoff claim is accurate** —
    `settings.cutoffTime` is `"20:00"`. The FAQ is right and the refusal (F56) is the bug.
- **F58 [LOW] — Placeholder contact details in a release build:** `+63 2 8700 0000`,
  `+63 917 000 0000`, and a `support@renierexpress.com` domain that differs from the app's own.
  The profile row says "Help & Support"; the screen is titled "Contact Support".

## `mobile/lib/app.dart`

- **F52 [MED] — `/rider/earnings` is a dead route.** Registered at `:399`, but the only other
  reference in `lib/` is the API path string in `backend_repository.dart:911`. Nothing calls
  `context.go`/`push` to it — `RiderEarningsScreen` is unreachable code, and the earnings the
  rider actually sees are inlined into the profile. Either wire it up or delete the screen.
- **F11** — the shared-route entry points (see the two profile screens above).

## Invite codes — product decision, not a file

- **F20 [MED]** — Codes are **case-sensitive, mixed-case, single-use and expire in 20 minutes**
  (`9369kuwCYF`, generated 08:01, expired 08:21). Someone has to relay that string and have it
  typed correctly, first time, inside 20 minutes — and F25 is now resolved as *no tappable link*,
  so hand-relaying the code is the only path. Consider a longer TTL or a case-insensitive
  unambiguous alphabet first; a link would mean building `https://` App Links (see F25), which is
  a larger piece of work than either.

## Permissions

- **F54 [MED]** — The location prompt fires while the user is on **Notification Preferences** — a
  screen with no map and no location need. Asking out of context is how you earn a permanent
  denial from someone who would have granted it on the route screen. Request it at the rider
  route/stop screen instead.

---

# Cross-cutting notes

**Layout bugs are invisible to logs.** A full-session capture — 397,753 lines across both passes
— contains **zero** `RenderFlex`/overflow lines and zero `E/flutter` entries, despite F2's
clipping being plainly visible on screen. Release builds swallow those assertions. Anything in
the F2/F5/F6/F49/F66 family is catchable only by eye or in a debug build; add a debug-build pass
or golden tests if you want these caught in CI.

**No crashes.** Those same 397,753 lines contain zero fatal exceptions and zero ANRs for the
package. Every finding here is behavioural or visual — none brought the app down.

**Patterns worth extracting rather than fixing five times:**

| Pattern | Findings | Note |
|---|---|---|
| Content under pinned chrome | F5 | Only one confirmed instance — the manual-delivery form scrolls fine |
| Text truncated with no ellipsis | F6, F27, F35, F47 | Different call sites, same authoring habit |
| The right pattern already exists elsewhere | F17 ← reschedule picker · F37/F71 ← admin time-window cards · F41 ← `pickup_proof_screen.dart` | Reuse, don't reinvent |
| Status vocabulary and colour | F8, F46, F63, F67 | No shared status→(label, colour) mapping |

---

# Still unverified

These could not be tested and are **not** covered by any fix above. Retest after F40 and F16 land.

- **POD and pickup-proof capture** — camera, gallery, signature, recipient name, failed-delivery
  reasons. Blocked by F40.
- **Batch edit mode** (`/admin/batches/:id/edit`) — stop reordering, drag reassignment. Batch
  detail, "Change Rider" and "Optimize Now" are covered; the edit route is not.
- **Admin analytics** (`/admin/analytics`, `/admin/analytics/riders/:id`).
- **The three account-mutation screens** — edit profile, change email, change password.
- **Push notifications** end to end — FCM tray, foreground snackbar, `notification_routes.dart`
  tap routing.
- **Offline behaviour** — no deliberate network-failure pass was run in either sweep. F53 was the
  only unplanned error state observed.
- **Token invalidation** — `token_version` driving logout-everywhere, password change, admin
  reset, suspension.
- **Rotation, font scale, small screens, process death.** Worth prioritising: the device's
  existing density override (450 vs 420) is what surfaced F2.

---

# Confirmed working — do not "fix"

Verified deliberately, including failure paths. Protect these in refactors.

- **Route optimisation works end to end** — "Optimize Now" returned *11.1 km, ~0.9 hrs, 4 stops*,
  cleared the banner and advanced the batch status. The Python optimiser is fine.
- **Duplicate submission is protected** — a rapid double-tap on Create Booking produced exactly
  one booking.
- **Batching is healthy on untagged data** — proven by the F16 experiment.
- Reschedule writes a clean audit trail; the reschedule date picker greys past dates correctly.
- Notification preferences persist instantly (server-side flip on tap).
- Login failure is non-enumerating ("Invalid credentials"); so is forgot-password.
- Password rules render as a live checklist; COD of 0 is rejected; phone validates live.
- Invite Codes screen has real counters, filters and a full audit trail.
- Denying location degrades gracefully — the stop map still renders.
- Privacy Policy and Help & FAQs render real, specific content (accuracy caveats in F64).
- `riderCommissionPhp` is `50`, which is why rider earnings read ₱50/delivery against a ₱100
  delivery fee — **not** a bug.
