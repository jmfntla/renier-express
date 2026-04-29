# Handoff — Section C: Uploads + Mobile Real-Capture

**Last session:** 2026-04-29
**Branch:** `main`, six unpushed commits ahead of origin
**Working directory:** clean (modulo this file)

Session-scoped scratch doc. Section B (Supabase migration) is effectively
done; this picks up the next track. Delete when section C lands.

---

## TL;DR for the next session

The user confirmed mobile/upload tech-stack decisions are already in
[Context Files/RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md).
Don't re-ask — just build it.

Concrete order, smallest dependency first:

1. Backend `UploadModule` (the foundation everything else needs).
2. Mobile POD wire-up (camera + signature → upload → POD endpoint).
3. Mobile address picker (Places Autocomplete + map pin).
4. Mobile rider dedicated screens (split modals).
5. Remaining DAY10 admin UIs (no new infra needed).

The user wanted to start at step 1.

---

## Status of section B (Supabase migration) — done

All entities the running code touches go through repository abstractions
with both in-memory and Supabase implementations. Six commits this session:

```
cf7b3fa docs: refresh AGENTS and HANDOFF after section B migrations
ae62a9f feat(ai): migrate ai_training_data to Supabase
3d1270e feat(pod): migrate proof_of_delivery to Supabase
090c6d7 feat(batch): migrate batches and rider_profiles to Supabase
b540b8a feat(booking): migrate orders, stops, and order_status_history to Supabase
```

What still lives on `AppStore`:

- `system_config` — sync `getSystemConfig<T>(key, fallback)` called inside
  `BatchService.runCluster`, `AiService.getCapacity`, `BookingService`. Static
  defaults; low priority. Migrating means making those callers async or
  pre-loading at boot.
- `rider_locations`, `device_tokens` — schema exists, no callers in code yet.

After those three: drop `AppStore` entirely.

**Live Supabase round-trip is still unverified** (carry-over from prior
handoff). Gate before any new server-touching work: the user populates
`backend/.env` with real `SUPABASE_URL`, rotated `SUPABASE_SERVICE_ROLE_KEY`,
anon key, `USE_IN_MEMORY_STORE=false`; runs `npm run seed:supabase`; boots
the backend; hits `POST /auth/login`, `GET /notifications`, `POST /bookings`,
`GET /admin/analytics/dashboard`. If that fails, debug before building more.

---

## Section C — what to build

### Tech-stack reference (already decided, do not re-ask)

From [RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md):

| Decision | Choice | Lines |
|---|---|---|
| Maps | Google Maps Platform (Geocoding, Places Autocomplete, Routes, Maps SDK for Flutter) | 80 |
| POD photo | `image_picker` + camera, JPEG, compressed | 100 |
| E-signature | `signature_pad` or `hand_signature`, PNG | 83, 99 |
| Storage | Supabase Storage, four private buckets: `dcph-ids`, `item-photos`, `pod-photos`, `signatures` | 1336–1339 |
| Upload proxy | NestJS `UploadModule`: `POST /upload/image`, `POST /upload/signature` → `{bucket, objectPath, signedUrl}` | 1326–1340 |
| Object paths | `pod-photos/{orderId}/{stopId}-{timestamp}.jpg`, `signatures/{orderId}/{stopId}-{timestamp}.png` | 1389–1390 |

### Step 1 — Backend UploadModule (start here)

**Goal.** Flutter clients send a multipart file to NestJS; NestJS validates,
writes to Supabase Storage with the service-role key, returns bucket +
object path + signed URL.

Concrete tasks:

1. **Storage bucket setup.** Add a new SQL artifact (e.g.
   `backend/supabase/storage.sql`) that creates the four private buckets and
   any required RLS / policy rows for the storage schema. Apply it to the
   shared project. Buckets: `dcph-ids`, `item-photos`, `pod-photos`,
   `signatures`. All private.
2. **`UploadModule` skeleton.** New module under
   `backend/src/modules/upload/` with controller + service. Inject
   `SupabaseService`. Wire it into `app.module.ts`.
3. **Endpoints.**
   - `POST /upload/image` (Bearer, any role) — body: bucket selector
     (`dcph-ids` | `item-photos` | `pod-photos`), file. Validates
     content-type (JPEG, max 5 MB per spec line 1344), generates object path,
     uploads via `supabase.storage.from(bucket).upload()`, requests a signed
     URL (TTL ~1 hour), returns `{bucket, objectPath, signedUrl}`.
   - `POST /upload/signature` (Bearer, rider only) — same shape but locked
     to PNG and the `signatures` bucket.
4. **Object-path generation.** Match the spec conventions exactly. The
   client passes `orderId` and `stopId` in form fields; the server appends
   `{timestamp}.{ext}`.
5. **Supabase impl path only.** Memory mode can return a fake path or a
   `NotImplementedException` — the upload flow is Supabase-specific by
   nature. Don't add a memory branch that pretends to upload.
6. **Specs.** Service-level unit test that mocks `SupabaseService` and
   verifies path generation + bucket selection. No e2e — the e2e suite
   doesn't talk to real Supabase.
7. **Gauntlet.** `npm test`, `npm run test:e2e`, `npm run build`. Then
   commit as `feat(upload): supabase storage proxy module`.

Watchouts:

- The spec wants the Flutter client to upload to the NestJS endpoint, not
  directly to Supabase. Don't shortcut by issuing presigned upload URLs —
  the proxy is intentional so the backend can validate and stamp the path.
- `@nestjs/platform-express` ships `FileInterceptor`. Use it.
- Service-role key is the only way to write to private buckets. The
  controller must require `AuthGuard` so only authenticated users can hit
  it, but the upload itself uses service role.

### Step 2 — Mobile POD wire-up

The current POD screen sends fake `photoPath` / `signaturePath` strings.
After step 1 lands:

1. Replace the photo stub with `image_picker` (camera source). Compress to
   ~1024px max dimension, JPEG 80%. The Dart package is already on most
   Flutter projects; add to `mobile/pubspec.yaml` if missing.
2. Replace the signature stub with `signature_pad` (or `hand_signature` —
   spec mentions both). Capture as PNG bytes.
3. Add an `UploadService` in `mobile/lib/services/` that POSTs multipart to
   `/upload/image` and `/upload/signature` with the bearer token from
   `SessionProvider`. Returns the `objectPath`.
4. POD submission then becomes: capture photo → upload → capture signature
   → upload → POST `/orders/:id/pod` with the two returned object paths.
5. Errors at each upload step should not lose the captured bytes — keep
   them in screen state and let the user retry.

### Step 3 — Mobile address picker

`address_picker_screen.dart` (referenced in spec line 1670). Google Places
Autocomplete + map pin.

1. Add `google_maps_flutter` and `google_places_flutter` (or
   `flutter_google_places`) to `pubspec.yaml`.
2. API key lives in `mobile/lib/config/maps_config.dart` (spec line 1633).
   The user will provide the key — do not hardcode or commit one.
3. Picker returns `{address, lat, lng}` to the booking flow, replacing the
   typed-coordinate inputs in `CreateBookingScreen`.

### Step 4 — Mobile rider dedicated screens

Split the current modal actions into:

- `pickup_screen.dart` — confirm pickup with photo capture (uses upload flow
  from step 1).
- `failed_attempt_screen.dart` — reason picker, photo, status transition to
  `failed_attempt`.
- `delivery_pod_screen.dart` — already partially exists; gets the real
  capture flow from step 2.

### Step 5 — Remaining DAY10 admin UIs

Pure UI on existing API. No infra. List in [DAY10_CLOSEOUT.md](DAY10_CLOSEOUT.md):

- address CRUD
- invite-link create + register-with-invite
- admin member rejection
- admin batch detail + rider assignment update
- admin route-optimization trigger
- admin all-bookings screen
- AI ETA endpoint surfaced in UI

---

## Migration playbook (still applies for any new repos)

Define abstract repo, add memory + Supabase impls, register both in
`RepositoriesModule`, add a tester provider in
`backend/src/repositories/testing.ts`, update consumers, run
`npm test`, `npm run test:e2e`, `npm run build`. Commit per logical unit.

Note: section C does NOT need new repositories — `UploadModule` is
infrastructure (talks to Supabase Storage, not Postgres). Memory mode
should explicitly throw or return a stub; uploads have no in-memory
analogue.

---

## Open watchouts (carried forward)

- **Windows CRLF noise.** Cosmetic-only diffs may appear on unrelated files;
  drop with `git checkout HEAD -- <files>` before staging.
- **Lint** still has 16 pre-existing errors in `test/app.e2e-spec.ts`. Out of
  scope.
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

---

## Verification commands (the gauntlet)

```bash
cd backend
npm test -- --runInBand           # 6 suites, 7 tests, all green at handoff
npm run test:e2e -- --runInBand   # 1 suite, 2 tests, all green at handoff
npm run build                     # clean

cd ../mobile
flutter analyze
flutter test
```

---

## Key files index

- [backend/src/repositories/](backend/src/repositories/) — all repository abstractions and impls (section B output)
- [backend/src/repositories/repositories.module.ts](backend/src/repositories/repositories.module.ts) — global DI
- [backend/src/repositories/testing.ts](backend/src/repositories/testing.ts) — in-memory providers for spec files
- [backend/src/store/app.store.ts](backend/src/store/app.store.ts) — what's left to remove (system_config + unused tables)
- [backend/src/supabase/supabase.service.ts](backend/src/supabase/supabase.service.ts) — service-role client, used by UploadModule
- [backend/src/app.module.ts](backend/src/app.module.ts) — register UploadModule here
- [backend/supabase/schema.sql](backend/supabase/schema.sql), [rls.sql](backend/supabase/rls.sql) — applied
- [Context Files/RenierExpress_Technical_Specification_v3.md](Context%20Files/RenierExpress_Technical_Specification_v3.md) — single source of truth for tech stack; trust it before asking the user
- [Context Files/RenierExpress_Master_Context_v7.md](Context%20Files/RenierExpress_Master_Context_v7.md) — capstone overview
- [DAY10_CLOSEOUT.md](DAY10_CLOSEOUT.md) — mobile shell gap list
- [AGENTS.md](AGENTS.md) — kept in sync; update when section C lands
