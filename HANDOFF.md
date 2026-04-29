# Handoff — Section C: Uploads + Mobile Real-Capture

**Last session:** 2026-04-29
**Branch:** `main`, seven unpushed commits ahead of origin
**Working directory:** dirty: handoff plus mobile POD wire-up files (not committed)

Session-scoped scratch doc. Section C steps 1 and 2 now have local
implementation. The next session should verify live Supabase storage, run a
real device/emulator POD smoke test, then continue with the address picker.
Delete when section C lands fully.

---

## Update from current Codex session - 2026-04-29

Done locally in this session:

- Verified the pre-existing mobile POD wire-up still passes local checks.
- Added Step 3 mobile address picker:
  - `mobile/lib/config/maps_config.dart`
  - `mobile/lib/services/places_service.dart`
  - `mobile/lib/screens/member/address_picker_screen.dart`
  - `CreateBookingScreen` now opens the picker for pickup/dropoff and submits
    selected lat/lng values instead of relying on hidden coordinate text
    controllers.
  - Android Maps key is read from `GOOGLE_MAPS_API_KEY` env or `mobile/.env`
    through a manifest placeholder.
  - iOS Maps key is read from the bundled `.env` before `GMSServices` is
    initialized.
  - Added Android fine/coarse location permissions and iOS location usage text.
- The picker degrades when `GOOGLE_MAPS_API_KEY=maps-key` is still the example
  value: address text can be returned, but Places search/map rendering wait for
  a real key.

Verification run in this session:

```bash
cd backend
npm test -- --runInBand
npm run test:e2e -- --runInBand
npm run build

cd ../mobile
flutter analyze
flutter test
flutter build apk --debug
git diff --check
```

Results:

- Backend unit tests, e2e tests, and build passed.
- Mobile analyze and widget test passed.
- Android debug APK built at `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
- `git diff --check` passed with only existing CRLF warnings.
- After `flutter clean`, `flutter pub get` printed the Windows Developer Mode
  symlink warning because this machine has Windows desktop plugins enabled.
  Android build/test still recovered and passed.

Still not done:

- No live Supabase/storage smoke was run from the agent machine. The handoff's
  service-role safety note still applies.
- No emulator/device POD smoke was run.
- No real Maps-key/device smoke was run for the new address picker.
- Nothing was committed.

---

## TL;DR for the next session

The user confirmed mobile/upload tech-stack decisions are already in
[Context Files/RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md).
Don't re-ask — just build it.

Current order, smallest dependency first:

1. ~~Backend `UploadModule` (the foundation everything else needs).~~ **Done — commit `4f9a231`.**
2. ~~Mobile POD wire-up~~ **Done locally, not committed.**
3. **Live Supabase + mobile POD smoke test.** Still start here.
4. ~~Mobile address picker (Places Autocomplete + map pin).~~ **Done locally,
   needs real Maps key + device smoke.**
5. Mobile rider dedicated screens (split modals).
6. Remaining DAY10 admin UIs (no new infra needed).

## Next Work Outline

1. **Verify Supabase storage setup.**
   - Confirm [backend/supabase/storage.sql](backend/supabase/storage.sql)
     has been applied in the shared Supabase project.
   - In Supabase Storage, verify private buckets exist:
     `dcph-ids`, `item-photos`, `pod-photos`, `signatures`.

2. **Run the live backend smoke test before adding more features.**
   - Confirm `backend/.env` has real Supabase keys and
     `USE_IN_MEMORY_STORE=false`.
   - From `backend/`, run `npm run seed:supabase`.
   - Boot the backend with `npm run start:dev`.
   - Smoke these endpoints: `POST /auth/login`, `GET /notifications`,
     `POST /bookings`, `GET /admin/analytics/dashboard`,
     `POST /upload/image`, and `POST /upload/signature`.

3. **Run the mobile POD path on an emulator or device.**
   - Log in as a rider account.
   - Move an order to `out_for_delivery`.
   - Capture delivery photo, draw signature, submit POD.
   - Verify Supabase Storage receives objects under `pod-photos` and
     `signatures`, and the order transitions to `delivered`.

4. **Fix any upload/device issues found during smoke testing.**
   - Most likely failure points: bucket not applied, service-role key,
     Android/iOS camera permission prompts, MIME type mismatch, or rider-only
     guard on `/upload/signature`.

5. **Commit Section C step 2 after the smoke test.**
   - Suggested commit:
     `feat(mobile): real POD photo and signature upload`.
   - Include the mobile files plus this updated handoff only if desired.

6. **Continue product work.**
   - Smoke Step 3: mobile address picker with a real Maps key on device.
   - Step 4: rider dedicated pickup, failed-attempt, and POD screens.
   - Step 5: remaining DAY10 admin UI gaps.

---

## Status of step 1 — Backend UploadModule (done this session)

Commit: `4f9a231 feat(upload): supabase storage proxy module`

What landed:

- [backend/supabase/storage.sql](backend/supabase/storage.sql) — provisions
  the four private buckets (`dcph-ids`, `item-photos`, `pod-photos`,
  `signatures`). Drops any default public-read/write policies on
  `storage.objects` so anon access stays denied. Service-role key bypasses
  RLS for the backend's writes.
- [backend/src/modules/upload/](backend/src/modules/upload/) —
  `UploadModule` with controller + service + DTOs:
  - `POST /upload/image` — `AuthGuard` (any authenticated role), accepts
    multipart `file`, body `{bucket, orderId?, stopId?}`. Bucket selector
    is one of `dcph-ids | item-photos | pod-photos`. Validates JPEG mime,
    5 MB cap.
  - `POST /upload/signature` — `AuthGuard + RolesGuard('rider')`, multipart
    `file`, body `{orderId?, stopId?}`. Locked to `signatures` bucket,
    PNG mime, 1 MB cap.
  - Both return `{bucket, objectPath, signedUrl}` with a 1-hour TTL signed
    URL minted via service-role client.
  - Object path convention (within bucket): `{orderId}/{stopId}-{ts}.{ext}`,
    falling back to `{orderId}/{ts}.{ext}` or `{ts}.{ext}` if those fields
    are absent.
- [backend/src/modules/upload/multer.d.ts](backend/src/modules/upload/multer.d.ts)
  — local shim for `Express.Multer.File` to avoid pulling `@types/multer`.
- [backend/src/modules/upload/upload.service.spec.ts](backend/src/modules/upload/upload.service.spec.ts)
  — 7 unit tests covering path generation, mime validation, size caps,
  bucket routing, missing-file, and memory-mode `NotImplementedException`.
- [backend/src/app.module.ts](backend/src/app.module.ts) — `UploadModule`
  registered.

Memory mode explicitly throws `NotImplementedException` — uploads have no
in-memory analogue and the spec wires the proxy as Supabase-only.

**Gauntlet at handoff:** `npm test` 14/14 green, `npm run test:e2e` 2/2
green, `npm run build` clean.

### Storage setup and live smoke test

- Apply [backend/supabase/storage.sql](backend/supabase/storage.sql) to the
  shared Supabase project (so the four buckets exist).
- The live round-trip is *still* unverified (carry-over). When the user
  populates `backend/.env` with real keys + `USE_IN_MEMORY_STORE=false`
  and boots the backend, also smoke-test the upload endpoints with a real
  multipart request. A failed upload here can otherwise look like a mobile
  bug.

---

## Step 2 — Mobile POD wire-up (done locally, needs smoke test)

Local implementation is present but not committed.

What changed:

- [mobile/lib/services/api_client.dart](mobile/lib/services/api_client.dart)
  now supports multipart POSTs while preserving the existing base URL
  fallback and backend error handling.
- [mobile/lib/services/upload_service.dart](mobile/lib/services/upload_service.dart)
  wraps `POST /upload/image` and `POST /upload/signature`, returning the
  backend `objectPath`.
- [mobile/lib/providers/session_provider.dart](mobile/lib/providers/session_provider.dart)
  exposes `uploadServiceProvider`.
- [mobile/lib/services/backend_repository.dart](mobile/lib/services/backend_repository.dart)
  no longer generates fake POD object paths. `submitPod` now accepts real
  `photoPath` and `signaturePath` values from the upload service.
- [mobile/lib/screens/rider/rider_route_screen.dart](mobile/lib/screens/rider/rider_route_screen.dart)
  keeps POD capture in the rider action sheet for now:
  camera photo via `image_picker`, signature via `hand_signature`, paid/unpaid
  selector, upload retry without re-capturing.
- [mobile/android/app/src/main/AndroidManifest.xml](mobile/android/app/src/main/AndroidManifest.xml)
  declares `android.permission.CAMERA`.
- [mobile/ios/Runner/Info.plist](mobile/ios/Runner/Info.plist)
  declares `NSCameraUsageDescription`.

Verification already run:

```bash
cd mobile
flutter analyze
flutter test
```

Both passed.

Still needed before commit:

1. Apply/verify `backend/supabase/storage.sql` in the shared Supabase
   project.
2. Run a live backend multipart upload smoke test with
   `USE_IN_MEMORY_STORE=false`.
3. Run the full rider POD flow on emulator/device.
4. Fix any live-storage or permission issues.
5. Commit the mobile POD work.

---

## Step 3 — Mobile address picker

`address_picker_screen.dart` (referenced in spec line 1670). Google Places
Autocomplete + map pin.

Status: **Done locally in current Codex session; not committed.** Still needs a
real `GOOGLE_MAPS_API_KEY` in `mobile/.env` and emulator/device smoke testing.

1. `google_maps_flutter` was already present. Places Autocomplete is implemented
   through the existing `dio` client in `mobile/lib/services/places_service.dart`
   instead of adding another UI wrapper package.
2. API key lives in `mobile/lib/config/maps_config.dart` (spec line 1633).
   The user will provide the key — do not hardcode or commit one.
3. Picker returns `{address, lat, lng}` to the booking flow, replacing the
   typed-coordinate inputs in `CreateBookingScreen`.

---

## Step 4 — Mobile rider dedicated screens

Split the current modal actions into:

- `pickup_screen.dart` — confirm pickup with photo capture (uses upload
  flow from step 2).
- `failed_attempt_screen.dart` — reason picker, photo, status transition
  to `failed_attempt`.
- `delivery_pod_screen.dart` — promote the modal POD flow from step 2 into
  a full screen.

---

## Step 5 — Remaining DAY10 admin UIs

Pure UI on existing API. No infra. List in [DAY10_CLOSEOUT.md](DAY10_CLOSEOUT.md):

- address CRUD
- invite-link create + register-with-invite
- admin member rejection
- admin batch detail + rider assignment update
- admin route-optimization trigger
- admin all-bookings screen
- AI ETA endpoint surfaced in UI

---

## Status of section B (Supabase migration) — done

All entities the running code touches go through repository abstractions
with both in-memory and Supabase implementations. Recent commits:

```
4f9a231 feat(upload): supabase storage proxy module          ← this session
d6d46ba docs: handoff for section C (uploads + mobile real-capture)
cf7b3fa docs: refresh AGENTS and HANDOFF after section B migrations
ae62a9f feat(ai): migrate ai_training_data to Supabase
3d1270e feat(pod): migrate proof_of_delivery to Supabase
090c6d7 feat(batch): migrate batches and rider_profiles to Supabase
b540b8a feat(booking): migrate orders, stops, and order_status_history to Supabase
```

What still lives on `AppStore`:

- `system_config` — sync `getSystemConfig<T>(key, fallback)` called inside
  `BatchService.runCluster`, `AiService.getCapacity`, `BookingService`.
  Static defaults; low priority. Migrating means making those callers
  async or pre-loading at boot.
- `rider_locations`, `device_tokens` — schema exists, no callers in code
  yet.

After those three: drop `AppStore` entirely. Not blocking section C.

**Live Supabase round-trip is still unverified** (carry-over). Gate before
any new server-touching work: the user populates `backend/.env` with real
`SUPABASE_URL`, rotated `SUPABASE_SERVICE_ROLE_KEY`, anon key,
`USE_IN_MEMORY_STORE=false`; runs `npm run seed:supabase`; boots the
backend; hits `POST /auth/login`, `GET /notifications`, `POST /bookings`,
`GET /admin/analytics/dashboard`, **and now also** `POST /upload/image`
with a small JPEG. If any fail, debug before building more.

---

## Tech-stack reference (already decided, do not re-ask)

From [RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md):

| Decision | Choice | Lines |
|---|---|---|
| Maps | Google Maps Platform (Geocoding, Places Autocomplete, Routes, Maps SDK for Flutter) | 80 |
| POD photo | `image_picker` + camera, JPEG, compressed | 100 |
| E-signature | `signature_pad` or `hand_signature`, PNG | 83, 99 |
| Storage | Supabase Storage, four private buckets: `dcph-ids`, `item-photos`, `pod-photos`, `signatures` | 1336–1339 |
| Upload proxy | NestJS `UploadModule`: `POST /upload/image`, `POST /upload/signature` → `{bucket, objectPath, signedUrl}` | 1326–1340 |
| Object paths | `pod-photos/{orderId}/{stopId}-{timestamp}.jpg`, `signatures/{orderId}/{stopId}-{timestamp}.png` | 1389–1390 |

---

## Migration playbook (still applies for any new repos)

Define abstract repo, add memory + Supabase impls, register both in
`RepositoriesModule`, add a tester provider in
`backend/src/repositories/testing.ts`, update consumers, run
`npm test`, `npm run test:e2e`, `npm run build`. Commit per logical unit.

Note: section C does NOT need new repositories — `UploadModule` is
infrastructure (talks to Supabase Storage, not Postgres). Memory mode
explicitly throws; no in-memory analogue.

---

## Open watchouts (carried forward)

- **Windows CRLF noise.** Cosmetic-only diffs may appear on unrelated
  files; drop with `git checkout HEAD -- <files>` before staging. Git
  warned about CRLF on every new upload file this session — harmless.
- **Lint** still has 16 pre-existing errors in `test/app.e2e-spec.ts`. Out
  of scope.
- **`no-floating-promises` is `warn`.** The fire-and-forget
  `void this.repository.create(...)` pattern in `NotificationService` is
  intentional.
- **Schema vs TS type mismatches** still present:
  - `Profile.password` has no SQL column (memory-only).
  - `Order` SQL has `is_intraday_insertion`, `insertion_type`,
    `insertion_accepted_by_rider` not in TS.
  - `RiderProfile.coverage_zone` is `jsonb` in SQL, `string[]` in TS — the
    Supabase impl tries both array and object shapes.
  - `Batch.cluster_label` nullable in SQL, required in TS — Supabase impl
    falls back to `0`.
  - `AiTrainingData` SQL has more columns than the TS type uses; the
    Supabase impl only reads/writes the four fields TS knows.
- **Service-role key safety.** Never echo it, never write it to tracked
  files, never run anything against the user's Supabase from the agent
  machine. Their `.env` may still hold placeholder values.
- **No `@types/multer`.** Local shim in
  [backend/src/modules/upload/multer.d.ts](backend/src/modules/upload/multer.d.ts)
  provides `Express.Multer.File`. If you ever need richer multer typings,
  install `@types/multer` and delete the shim.

---

## Verification commands (the gauntlet)

```bash
cd backend
npm test -- --runInBand           # 7 suites, 14 tests, all green at handoff
npm run test:e2e -- --runInBand   # 1 suite, 2 tests, all green at handoff
npm run build                     # clean

cd ../mobile
flutter analyze
flutter test
```

---

## Key files index

- [backend/src/modules/upload/](backend/src/modules/upload/) — upload proxy (step 1 output)
- [backend/supabase/storage.sql](backend/supabase/storage.sql) — bucket provisioning, **needs live verification**
- [backend/src/repositories/](backend/src/repositories/) — all repository abstractions and impls (section B output)
- [backend/src/repositories/repositories.module.ts](backend/src/repositories/repositories.module.ts) — global DI
- [backend/src/repositories/testing.ts](backend/src/repositories/testing.ts) — in-memory providers for spec files
- [backend/src/store/app.store.ts](backend/src/store/app.store.ts) — what's left to remove (system_config + unused tables)
- [backend/src/supabase/supabase.service.ts](backend/src/supabase/supabase.service.ts) — service-role client
- [backend/src/app.module.ts](backend/src/app.module.ts) — module registration
- [backend/supabase/schema.sql](backend/supabase/schema.sql), [rls.sql](backend/supabase/rls.sql) — applied
- [mobile/lib/services/api_client.dart](mobile/lib/services/api_client.dart) — JSON + multipart API client
- [mobile/lib/services/upload_service.dart](mobile/lib/services/upload_service.dart) — mobile upload wrapper for image/signature endpoints
- [mobile/lib/services/backend_repository.dart](mobile/lib/services/backend_repository.dart) — POD call accepts real uploaded object paths
- [mobile/lib/screens/rider/rider_route_screen.dart](mobile/lib/screens/rider/rider_route_screen.dart) — current modal-based POD capture flow
- [mobile/android/app/src/main/AndroidManifest.xml](mobile/android/app/src/main/AndroidManifest.xml), [mobile/ios/Runner/Info.plist](mobile/ios/Runner/Info.plist) — camera permissions
- [mobile/lib/models/app_models.dart](mobile/lib/models/app_models.dart) — POD model at lines 149-169
- [Context Files/RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md) — single source of truth for tech stack; trust it before asking the user
- [Context Files/RenierExpress_Master_Context_v7.md](Context%20Files/RenierExpress_Master_Context_v7.md) — capstone overview
- [DAY10_CLOSEOUT.md](DAY10_CLOSEOUT.md) — mobile shell gap list
- [AGENTS.md](AGENTS.md) — kept in sync; update when section C lands
