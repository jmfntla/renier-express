# Handoff — Renier Express 50% Demo Stabilization

**Last updated:** 2026-05-04 (session 12)
**Branch:** `justinn`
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

## Latest Session Changes (Session 12)

### Batch ID formatting + coordinate-based rider assignment accuracy

**Backend files:**
- `backend/src/modules/batch/batch.service.ts`

**Mobile files:**
- `mobile/lib/models/app_models.dart`
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/lib/screens/admin/admin_batch_detail_screen.dart`

#### Fix 1 — Human-readable batch codes

Batch IDs were raw UUIDs (e.g. `550e8400-e29b-41d4-a716-446655440000`), which are
unreadable in notifications, batch cards, and rider assignment UI.

- Added private static `batchCodeFor(batch)` helper in `BatchService` that computes
  a human-readable code from existing stored fields: `RE-{YYYYMMDD}-{HUB3}-{NN}`
  - `HUB3` = `MKT` for makati, `BUL` for bulacan
  - `NN` = `clusterLabel + 1` padded to 2 digits (globally unique per date since
    `clusterLabel` is a monotonically increasing counter within a generation run)
  - Example: `RE-20260504-MKT-01`, `RE-20260504-BUL-02`
- **No DB schema change.** The UUID `id` is preserved as the primary key and all
  foreign key references stay intact. `batchCode` is computed at response-build time.
- `batchCode` is now included in all batch list/detail/generate API responses.
- All four notification strings (`notifyAssignedRider`, `notifyBatchConfirmed`,
  member order notification, `notifyBatchDeleted`) now display `batchCode` instead of UUID.
- `toBatchListItem` also computes `centroidLat`/`centroidLng` from stop coordinates
  so the mobile can use them for geographic rider scoring (see Fix 2).
- `BatchSummary` and `BatchDetail` Flutter models now carry `batchCode`, `centroidLat`,
  and `centroidLng` fields. Both have a `displayCode` getter (`batchCode ?? id`) for
  safe fallback during the transition.
- All visible batch ID display sites in `admin_generate_batches_flow_screen.dart` and
  `admin_batch_detail_screen.dart` now use `displayCode`.
- `_AssignmentPreview` and `_SuccessAssignment` data classes gained a `displayCode`
  field so the confirm/success sheets show readable codes without needing the full batch.

#### Fix 2 — Coordinate-based rider assignment

The previous `riderHubScore(rider, hub)` function only received the hub ID
(`makati` or `bulacan`). All Metro Manila clusters — regardless of whether they are
in northern QC, central Manila, or southern Paranaque — scored identically against
the `makati` hub. This caused the load-balance tiebreaker to always assign every
batch to the single highest-scoring rider (the one with 'Makati' in their zone),
which was incorrect for riders with specific sub-area coverage like 'Paranaque' or
'North Metro Manila'.

**Root cause:** `riderHubScore` used the hub name as a proxy for the cluster's real
location. It couldn't differentiate a northern-MM cluster from a southern-MM cluster.

**Fix — backend:**
- Added `riderClusterScore(rider, centroidLat, centroidLng)` that uses the actual
  geographic centroid of a cluster to score riders. Lat-based bands:
  - `> 14.78`: Bulacan / very north → prefers riders with `bulacan`, `pampanga`, `north`
  - `14.68–14.78`: Northern Metro Manila → prefers `north`, `caloocan`, `valenzuela`, `quezon`
  - `14.57–14.68`: Central Metro Manila → prefers `pasig`, `mandaluyong`, `san juan`, `marikina`
  - `≤ 14.57`: Southern MM → prefers `paranaque`, `muntinlupa`, `las pinas`, then `makati`/`bgc`
- `assignClustersToRiders` now accepts cluster centroids (computed in `generate()` via
  haversine-adjacent averaging of stop coordinates) and calls `riderClusterScore`
  instead of `riderHubScore`. `riderHubScore` is still used for the hub-level pool
  filter (`effectiveRiders`), which continues to work correctly.
- `generate()` computes `clustersWithCentroid` (the enriched cluster list) before
  calling `assignClustersToRiders` and passes that to `groupClustersByRider`.

**Fix — mobile:**
- `_riderScore` in the review flow now delegates to `_geoZoneBonus(zones, lat, lng)`
  when `batch.centroidLat` / `centroidLng` are available (populated from the list
  endpoint). Same lat-band logic as backend. Falls back to hub-only scoring if the
  centroid fields are missing (backward compat with older API responses).
- The "Suggested" rider badge in the review picker now correctly highlights the
  geographically closest rider instead of always defaulting to the highest hub-scorer.

#### Verification
- `cd backend && npx tsc --noEmit` — passes
- `cd backend && npx jest --runInBand src/modules/batch/batch.service.spec.ts src/modules/route/route.service.spec.ts` — 6 tests pass
- `cd mobile && flutter analyze` — clean
- `cd mobile && flutter test test/admin_batch_flow_test.dart` — 3 tests pass

---

## Latest Session Changes (Session 11)

### Batch generation performance + rider-aware clustering + manual attention UX
**Backend files:**
- `backend/src/modules/batch/batch.service.ts`

**Mobile files:**
- `mobile/lib/models/app_models.dart`
- `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart`
- `mobile/test/admin_batch_flow_test.dart`

#### Fix 1 — Performance (serial → parallel DB writes)
`generate()` was issuing all stop-update DB writes serially (one `await` per stop), causing 70-stop batches to take 40+ seconds. Three bottlenecks resolved:

- Stop updates inside each cluster now use `Promise.all` — 70 serial round-trips become concurrent writes.
- Route seeding (`seedDraftRoute`) for all created batches now runs in parallel with `Promise.all` instead of a serial `for` loop. Each call can spawn a Python subprocess; running them concurrently cuts total seeding time from N × seed_time to ~1 × seed_time.
- Per-order status sync (`syncDraftOrderStatuses`) now processes all order IDs with `Promise.all` instead of a serial loop.
- `clearDraftBatchesForDate` also parallelizes stop clearing and batch deletion.
- Stop lookups inside `generate()` now use `allStops.find()` (in-memory) instead of `this.stops.getById()` (DB round-trip per stop).

#### Fix 2 — Manual attention stops: criteria documented + UX action added

**Criteria for "manual attention" stops:**
DBSCAN marks a stop as noise when it has fewer than `minSamples - 1` neighbors within `eps_km` radius (defaults: `eps_km = 3`, `minSamples = 2`). A stop with no other stop within 3 km of it cannot form a cluster — it becomes a noise/outlier. Previously these stops had no UX path for the admin to remedy them.

**Changes:**
- Backend: `generate()` now merges noise stops into the nearest geographic cluster using centroid-haversine distance before creating batches. Only stops that remain after rider-aware grouping (i.e., stops in a hub with no available rider at all) end up as truly unassigned.
- Backend: `unassignedStops` in the generate response is now enriched with `referenceCode`, `recipientName`, `pickupAddress`, `dropoffAddress`, `itemDescription` from the linked order — previously returned raw stop objects without order context.
- Mobile model: `BatchGenerationResult.unassignedStopCount: int` replaced with `unassignedStops: List<BatchStopDetail>` plus a `int get unassignedStopCount` getter for backward compat.
- Mobile UI (review step): The amber warning banner now has a **"Manage" button**. Tapping it opens `_ManageUnassignedStopsSheet`, which lists each unassigned stop (address, type, reference code) with a batch dropdown and an "Assign" button. Assigning calls `PATCH /admin/stops/:id/move` (`moveStop()`) and removes the stop from the unassigned list. After the sheet closes, the review batch cards are refreshed.

#### Fix 3 — Rider-aware batch generation

**Algorithm:**
1. All available riders (`isAvailable = true`) are loaded at the start of `generate()`.
2. For each hub, riders are scored against the hub using zone-keyword matching (`riderHubScore`): direct hub keywords (e.g. `makati`, `bulacan`) score 3; broader area keywords score 2; loose area keywords score 1. Falls back to any available rider if none have a positive score for the hub.
3. DBSCAN clusters are post-processed:
   - Noise stops are merged into the nearest cluster by centroid distance (`mergeNoiseIntoNearestCluster`) so no stop is left out before rider assignment.
   - Each cluster is assigned to the best-scoring rider using `assignClustersToRiders`, which also load-balances across riders (each cluster assigned increments that rider's count, penalizing overload).
   - All clusters assigned to the same rider are merged into one batch (`groupClustersByRider`), so the final batch count ≤ number of available riders for that hub.
4. If a merged rider batch exceeds `max_stops_per_batch`, it is chunked into multiple batches for the same rider (unlikely with typical volumes but respects the config).
5. `assignedRiderId` is set on the draft batch at creation time. The admin review step pre-selects this rider in the dropdown (Flutter's `selectedRiders[batch.id] ?? batch.assignedRiderId` logic already handles this). The admin can still override before confirming.

**Key behavioral guarantee:** With 3 available riders, generation produces at most 3 batches (per hub), each pre-assigned to a rider based on territory. Multiple riders in the same area get separate batches, stops balanced by `assignClustersToRiders`.

#### New private helpers in `BatchService`
- `riderHubScore(rider, hub)` — keyword-based zone-to-hub affinity score
- `mergeNoiseIntoNearestCluster(clusterOutput, hubStops)` — folds DBSCAN noise into nearest cluster
- `assignClustersToRiders(clusters, riders, hub)` — assigns each cluster to best rider (hub score + load balance)
- `groupClustersByRider(clusters, riderAssignments)` — merges per-rider clusters into single stop-id lists

#### Verification
- `cd backend && npx tsc --noEmit` — passes
- `cd backend && npx jest --runInBand src/modules/batch/batch.service.spec.ts src/modules/route/route.service.spec.ts` — 6 tests pass
- `cd mobile && flutter analyze` — clean
- `cd mobile && flutter test test/admin_batch_flow_test.dart` — 3 tests pass

---

## Latest Session Changes (Session 10)

### Batch generation 20-second timeout fix
**Mobile files:**
- `mobile/lib/services/api_client.dart`
- `mobile/lib/services/backend_repository.dart`

Batch generation with 70 stops was failing with "Unable to reach the backend server" because the Flutter Dio client has a global 20-second `receiveTimeout`. When processing that many stops takes longer, the timeout fires. Importantly, `receiveTimeout` is included in `_isConnectivityIssue()`, so the client treats it as a network error, retries all base URLs, and ultimately shows the backend-unreachable dialog — even though the backend is reachable and actively processing.

Fix: added an optional `receiveTimeout` parameter to `ApiClient.post()`, threaded it through `_send()` and `_options()` so it sets `Options(receiveTimeout: ...)` on the individual Dio request. The `generateBatches` call in `BackendRepository` passes `const Duration(seconds: 120)`, giving the heavy processing operation 2 minutes while all other endpoints keep the default 20-second timeout.

Note for future sessions: if batch sizes grow further (100+ stops), the backend processing time may exceed 120 seconds. The JS DBSCAN fallback is O(n²) — if Python is available and sklearn DBSCAN is being used, it is much faster. Ensure Python deps are installed (`pip install -r backend/python/requirements.txt`) for large datasets.

---

## Latest Session Changes (Session 9)

### Batch generation "Batch not found" fix
**Backend files:**
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/route/route.service.ts`

Admin batch generation was failing with `NotFoundException: Batch not found` on
every generated batch during the route-preview seeding step. Root cause: after
creating batches via Supabase `INSERT`, subsequent `SELECT` by ID through a
different PostgREST connection could return empty due to read-after-write
inconsistency in Supabase's PgBouncer connection pooling.

Two code paths re-fetched batches unnecessarily:
1. `RouteService.seedDraftRoute(batchId)` called `getById(batchId)` to load the
   batch it was about to process — even though the caller already had the batch
   object from `create()`.
2. The final response assembly in `generate()` re-fetched all created batches
   via `getById` to build the response — if any returned `undefined`, the
   response showed 0 batches despite successful creation.

Fixes applied:
- `RouteService.buildRoutePlan` and `seedDraftRoute` now accept either a batch
  ID (string) or a batch object directly. When a batch object is passed, no
  database re-fetch is needed.
- `BatchService.generate` now passes the batch object (from `create()`) directly
  to `seedDraftRoute` instead of the batch ID.
- The final response in `generate()` returns the `createdBatches` array directly
  instead of re-fetching each batch by ID.

### Python subprocess ENOENT fix on Windows
**Backend files (same as above):**
- `backend/src/modules/batch/batch.service.ts`
- `backend/src/modules/route/route.service.ts`

`execFileSync('python', [...])` was failing with `ENOENT` on Windows because
Node.js `execFileSync` without `shell: true` does not resolve the `python`
command through the system PATH the same way a shell does. Added
`shell: process.platform === 'win32'` to both `execFileSync` calls (DBSCAN
clustering and OR-Tools route optimization) so the Windows shell resolves the
Python executable correctly. Python 3.14 with scikit-learn and ortools is
confirmed installed and working on this machine.

### Verification completed this session
- `npx tsc --noEmit` — passes
- `npx jest --runInBand route.service.spec.ts batch.service.spec.ts` — 6 tests pass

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
| 1 | Auth: DCPH ID upload + invite link | DONE (backend + mobile) |
| 2 | Admin approval queue | DONE |
| 3 | Member booking flow | DONE |
| 4 | DBSCAN clustering | DONE (sklearn DBSCAN in `cluster.py` + JS haversine fallback in `batch.service.ts`) |
| 5 | OR-Tools VRP route optimization | DONE (`optimize.py` with OR-Tools) + JS fallback in `route.service.ts` when Python deps are unavailable |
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
