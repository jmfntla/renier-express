# Handoff — Supabase Migration (Section B)

**Last session:** 2026-04-29
**Branch:** `main`, several unpushed commits ahead of origin
**Working directory clean** at handoff (modulo this file)

This is a session-scoped scratch doc. Delete it when section B is done.

---

## TL;DR for the next session

Section B is effectively done for the modules consumed by the running code. All
domain entities that the app actually reads or writes now route through
repository abstractions with both in-memory and Supabase implementations.

The user has **still not verified the live Supabase round-trip** (per the
previous handoff). That gate stays the same: populate `backend/.env` with the
real Supabase URL and rotated service-role key, run `npm run seed:supabase`,
boot the backend, and exercise `POST /auth/login` and `GET /notifications`.
After that, exercise `POST /bookings` and `GET /admin/analytics/dashboard` to
confirm the newly-migrated paths.

---

## What's done

### Recent commits on `main` (this session)

```
ae62a9f feat(ai): migrate ai_training_data to Supabase
3d1270e feat(pod): migrate proof_of_delivery to Supabase
090c6d7 feat(batch): migrate batches and rider_profiles to Supabase
b540b8a feat(booking): migrate orders, stops, and order_status_history to Supabase
```

Earlier section-B commits (already on `main`):

```
e65e562 chore: address repository migration (commit message lost)
2c8f645 feat(auth): migrate profiles, invites, and auth to Supabase
151dd44 fix(supabase): rewrite RLS policies for direct mobile-client access
cf5129b feat(notifications): repository abstraction with Supabase implementation
07235d4 chore: onboarding cleanup
```

### Migration coverage

| Entity                | Repository | Notes |
|-----------------------|------------|---|
| Notifications         | done       | fire-and-forget `notify()` preserved |
| Profiles              | done       | used by AuthService, UserService |
| Invite links          | done       | used by AuthService |
| Addresses             | done       | |
| Orders                | done       | `BookingService.transitionOrder` inlines update + history |
| Stops                 | done       | |
| Order status history  | done       | |
| Batches               | done       | `BatchService` no longer touches `AppStore.transitionOrder` |
| Rider profiles        | done       | read-only repo (`list`/`getById`/`getByProfileId`) |
| Proof of delivery     | done       | |
| AI training data      | done       | `BookingService` writes, `AiService`/`AnalyticsService` count |

### Still on `AppStore`

- **`system_config`** — `getSystemConfig<T>(key, fallback)` is sync and called
  inside `BatchService.runCluster`, `AiService.getCapacity`, and
  `BookingService.createBooking`. Migrating means either making those callers
  async (rippling through `runCluster` which is sync today) or pre-loading
  config at boot into a cache. Defaults are static, so this is low priority.
- **`rider_locations`** — table exists in schema, no callers in code.
- **`device_tokens`** — table exists in schema, no callers in code.

When those three are migrated, drop `AppStore` entirely (per AGENTS.md
"don't half-migrate" constraint).

---

## Where to pick up

Two tracks remain.

### Backend

1. **Verify the live Supabase round-trip.** Same gate as last session.
2. (Optional, low value) migrate `system_config`. Either reshape `runCluster`
   to async, or add a boot-time `SystemConfigService.load()` that fills an
   in-memory cache from Supabase.
3. Drop the in-memory branch once `system_config` is done.

### Mobile (DAY10_CLOSEOUT gaps)

The Flutter shell still has thin-slice implementations that need real product
work (per `DAY10_CLOSEOUT.md`):

- **Booking address selection** — currently typed coordinates. Needs a maps
  picker + autocomplete. Decision needed: which provider (Google Maps,
  Mapbox, OpenStreetMap)?
- **POD camera + signature capture** — currently fakes storage paths. Wire
  `image_picker` (or `camera`) for the photo and `signature` for the
  signature pad, then upload to Supabase Storage buckets `pod-photos/` and
  `signatures/`. Service-role uploads happen server-side; the mobile app
  should request a signed URL from the backend (not yet implemented).
- **Rider execution screens** — modals today; pickup, failed-attempt, and POD
  each need a dedicated screen.
- **Profile / Settings / History tabs** — placeholder.

Other DAY10 gaps (no UI yet, backend exists): address CRUD, invite-link
flow, admin member rejection, admin batch detail / rider assignment, admin
route-optimization trigger, admin all-bookings, AI ETA endpoint.

---

## Migration playbook (still applies)

See the previous handoff for the full recipe. Short version: define abstract
repo, add memory + Supabase impls, register both in `RepositoriesModule`,
add a tester provider in `repositories/testing.ts`, update consumers, run
`npm test`, `npm run test:e2e`, `npm run build`. Commit per module.

---

## Open watchouts (carried forward)

- **Windows CRLF noise.** Cosmetic-only diffs may appear in unrelated files;
  drop them with `git checkout HEAD -- <files>` before staging.
- **Lint** still has 16 pre-existing errors in `test/app.e2e-spec.ts`. Out of
  scope for section B.
- **`no-floating-promises` is `warn`.** The fire-and-forget
  `void this.repository.create(...)` pattern in NotificationService is
  intentional and preserves the 17 sync call sites.
- **Schema vs TS type mismatches** flagged previously remain:
  - `Profile.password` has no SQL column (memory-only).
  - `Order` SQL has `is_intraday_insertion`, `insertion_type`,
    `insertion_accepted_by_rider` not in TS.
  - `RiderProfile.coverage_zone` is `jsonb` in SQL, `string[]` in TS — the
    Supabase impl tries both array and object shapes.
  - `Batch.cluster_label` is nullable in SQL, required in TS — Supabase impl
    falls back to `0`.
  - `AiTrainingData` SQL has more columns than the TS type uses; the
    Supabase impl only reads/writes the four fields TS knows about.

---

## Verification commands (the gauntlet)

```bash
cd backend
npm test -- --runInBand           # 6 suites, 7 tests, all green
npm run test:e2e -- --runInBand   # 1 suite, 2 tests, all green
npm run build
```

All three are green at the end of this session.

---

## Key files index

- [backend/src/repositories/](backend/src/repositories/) — all repository abstractions and impls
- [backend/src/repositories/repositories.module.ts](backend/src/repositories/repositories.module.ts) — global DI registration
- [backend/src/repositories/testing.ts](backend/src/repositories/testing.ts) — in-memory providers for spec files
- [backend/src/store/app.store.ts](backend/src/store/app.store.ts) — what's left to remove
- [backend/supabase/schema.sql](backend/supabase/schema.sql) — applied
- [backend/supabase/rls.sql](backend/supabase/rls.sql) — applied
- [AGENTS.md](AGENTS.md) — kept in sync with each migration step
- [DAY10_CLOSEOUT.md](DAY10_CLOSEOUT.md) — mobile shell gap list
