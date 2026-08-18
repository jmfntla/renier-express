# Handoff — Supabase → Postgres migration + Railway deployment

**Date:** 2026-08-05
**Outcome:** Backend fully migrated **off Supabase** onto **Postgres + self-hosted
auth + Cloudflare R2**, with a **Railway** staging CI/CD pipeline. Live-verified
against a real Postgres. All work is merged to `main`.

> This document is the durable record of what this session actually built and
> decided. For the full rationale/roadmap see `md/deployment-masterplan/`
> (`for-you/` = non-technical, `for-agent/` = execution spec; the Railway path
> is `for-agent/09-railway-staging-cicd.md`).

---

## 0. Current state (TL;DR)

- The app runs in three persistence modes: **`memory`** (dev/tests, default),
  **`supabase`** (legacy, still compiles), **`postgres`** (new — Railway/prod).
- Postgres mode is **complete and live-verified**: migrate + seed + boot +
  bcrypt login → JWT + JWT-guarded requests + booking writes all confirmed
  against Postgres 15.
- `tsc --noEmit` clean; **backend jest = 102 tests green**; `flutter analyze
  --no-fatal-infos` exits 0.
- Everything is on `main` (via PR #26 → dev → main, then the fix PR
  `fix/notification-markread-and-boot-migrate` → dev → main).
- **What's left:** set the staging env vars on Railway + redeploy `main` (the
  app auto-migrates and, with `SEED_ON_BOOT=true`, auto-seeds on boot). See §9.

---

## 1. Key decisions (locked this session)

| Decision | Choice | Why |
|---|---|---|
| Host | **Railway** (Hobby, Singapore) | Least-ops managed PaaS; matches the paper's Ch 3.5; usage-billed ~$10–18/mo for this spiky/low-traffic app. Explored GCP vs AWS vs VPS(Dokploy/Coolify) first — see masterplan. |
| Database | **Postgres** (Railway managed) | Supabase *is* Postgres; direct port via hand-written repos (no ORM introduced). |
| Auth | **Self-hosted: bcrypt + backend JWT** | Drops Supabase Auth with no new managed service. Passwords in `profiles.password_hash`; HS256 JWT, 30-day. |
| Object storage | **Cloudflare R2** (S3-compatible) | Free egress + 10 GB free tier; POD photos/signatures/avatars/DCPH IDs. |
| Realtime | **Polling fallback (for now)** | Mobile degrades gracefully when Supabase absent; Socket.IO replacement deferred (non-blocking). |
| Migrations | **Auto-run on boot** (postgres mode) | The app runs inside Railway where the internal `DATABASE_URL` is reachable, so no manual step. Plain-JS scripts so they work in the pruned prod image. |

---

## 2. Persistence architecture

- **Mode resolver:** `backend/src/common/utils/persistence-mode.ts` →
  `resolvePersistenceMode()` returns `'memory' | 'supabase' | 'postgres'`.
  Reads `PERSISTENCE_MODE` first; backward-compatible fallback:
  `USE_IN_MEMORY_STORE=false` → `supabase`, unset/other → `memory`.
- **Pool:** `backend/src/postgres/pg.service.ts` (`PgService`) — lazy `pg.Pool`
  (inert unless a Postgres repo queries), `withTransaction()` helper, a global
  NUMERIC (OID 1700) → `Number` type parser (money columns come back as numbers).
  Provided by the global `PostgresModule` (`backend/src/postgres/postgres.module.ts`).
- **Repositories:** 16 `backend/src/repositories/*.repository.postgres.ts`
  (profile, invite-link, notification, address, order, stop,
  order-status-history, batch, rider-profile, proof-of-delivery,
  proof-of-pickup, ai-training-data, rider-location, device-token, rating,
  system-config). Parameterized SQL; row mappers copied from the `.supabase.ts`
  versions; DATE columns normalized via `toDateKey` (`src/postgres/pg-helpers.ts`),
  dynamic updates via `buildSet`.
- **DI wiring:** `backend/src/repositories/repositories.module.ts` uses a
  `repoProvider(token, {postgres, supabase, memory})` helper that switches on
  the resolved mode.
- **Schema:** consolidated baseline at `backend/db/migrations/0001_baseline.sql`
  (= old `supabase/schema.sql` + portable patch columns folded in + new
  `password_hash`, minus RLS/storage/auth-FK Supabase-isms). Future changes =
  new numbered `.sql` files in that dir.

### Migrations & seed
- Runner: `backend/scripts/migrate.js` — plain CommonJS, forward-only, tracks
  applied files in `schema_migrations`, each in a transaction. `npm run db:migrate`.
- Seed: `backend/scripts/seed-postgres.js` — idempotent; creates admin/rider/
  member with bcrypt passwords. `npm run db:seed`.
- **Both are plain `.js`** on purpose so they run in the pruned production image
  (no ts-node). The Dockerfile copies `db/` + these two scripts.
- **Boot behavior** (`backend/src/main.ts` → `runStartupDbTasks()`): in postgres
  mode, runs `migrate.js` before app start (disable with `MIGRATE_ON_BOOT=false`);
  runs `seed-postgres.js` when `SEED_ON_BOOT=true`. A migration failure aborts
  boot by design.

### Test/seed accounts (memory seed AND postgres seed)
`admin@renierexpress.local / admin123`, `rider@renierexpress.local / rider123`,
`member@renierexpress.local / member123`.

---

## 3. Self-hosted auth (postgres mode)

- **JWT helper:** `backend/src/common/auth/jwt.ts` — `signAuthToken(profileId)` /
  `verifyAuthToken(token)`, HS256 over `JWT_SECRET`, 30-day default
  (`JWT_EXPIRES_SECONDS` override). No DI (used by service + guard).
- **Column:** `profiles.password_hash` (bcrypt). The hash is **never returned to
  clients** — `Profile` responses set `password: ''` and don't carry the hash;
  a dedicated `ProfileRepository.getByEmailWithHash()` / `setPasswordHash()`
  serve login/password-change only.
- **Service:** `auth.service.ts` — `loginPostgres` (bcrypt compare → JWT),
  register hashes with bcrypt, `createRegistrationSession` issues a JWT.
- **Guard:** `common/guards/auth.guard.ts` — postgres branch verifies the JWT →
  loads profile by id.
- **Account:** `account.service.ts` — `changePasswordPostgres` /
  `changeEmailPostgres` (bcrypt verify → update).
- **Boot guard:** `main.ts` `assertRequiredConfig()` refuses to start in postgres
  mode without `DATABASE_URL` + `JWT_SECRET`.

---

## 4. Object storage (R2 / S3)

- `backend/src/modules/upload/upload.service.ts` — uses S3 (via `@aws-sdk/client-s3`
  + presigner) **when `S3_BUCKET` is set**; else supabase; else degrades (memory).
  The logical bucket (e.g. `pod-photos`) becomes the S3 **key prefix** inside the
  single configured bucket, so stored object paths in the DB are unchanged.
  V4 signed URLs, ~1h TTL. `forcePathStyle` on (R2/MinIO friendly).
- Env: `S3_ENDPOINT`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`,
  `S3_REGION=auto`, `S3_FORCE_PATH_STYLE` (default true).

---

## 5. Container + CI/CD

- **Dockerfile** (`backend/Dockerfile`): multi-stage, Node 22 + Python 3.11 ML
  stack (prophet/xgboost/ortools/sklearn), copies `dist` + `python/` + `db/` +
  the two migration scripts, `CMD node dist/main`, `HEALTHCHECK` on `/health`.
  Build context = `backend/`. Verified: builds, boots, ML libs import.
- **railway.json** (`backend/railway.json`): `builder: DOCKERFILE`,
  `healthcheckPath: /health`, `restartPolicyType: ON_FAILURE`.
- **Workflows** (`.github/workflows/`):
  - `ci.yml` — backend `tsc --noEmit` + `jest --ci` (hard gate); mobile
    `flutter analyze --no-fatal-infos` (`continue-on-error`, creates an empty
    `.env` for the flutter_dotenv asset).
  - `deploy-staging-railway.yml` — push `main` → test gate → `railway up
    --service renier-api` (secret `RAILWAY_STAGING_TOKEN`). **This is the active
    deploy path.**
  - `deploy-staging.yml` — the **VPS/GHCR alternative** (Dokploy/Coolify webhook).
    Redundant now that Railway is chosen; safe to delete.
- **VPS alternative** (unused but kept): `deploy/vps/docker-compose.staging.yml`
  + `.env.staging.example`; guide in `md/deployment-masterplan/for-agent/08-*`.

---

## 6. Cross-cutting fixes made for postgres mode

- `intraday.service.ts`: replaced `store.listProfiles()` → `profiles.list()`
  (the in-memory store is empty in postgres mode) and reference-code generation
  now uses the repository count (avoids collisions).
- `system_config` durability: already handled via `SystemConfigBootstrapService`
  (hydrate on boot + write-through) — a `system-config.repository.postgres.ts`
  was added so AI flags / persisted forecast / business settings survive deploys.
- `pod.service.ts`: training rows use Philippine wall-clock for day/hour.

---

## 7. Mobile changes

- `services/api_client.dart` honors `--dart-define=API_BASE_URL=...` (first in
  the base-URL list; release builds must pass it).
- `providers/realtime_providers.dart` **degrades to polling** when Supabase is
  not initialized (so a Railway-only build doesn't crash on live-update screens).
- Offline route cache: `services/offline_cache_storage.dart` + `widgets/offline_banner.dart`
  (rider today-route + booking detail re-served from a snapshot when offline).
- `widgets/rider_location_broadcaster.dart` in the rider shell broadcasts GPS
  every 30 s only while a delivery is out-for-delivery.
- Analyze fixes: removed dead `_FilterDropdown.compact`; `(_, _)` wildcard.

---

## 8. Verification performed (this session)

- `docker build backend` → success (all ML wheels); container boots, Docker
  health `healthy`, `/health`→200, `python3 -c "import prophet,xgboost,…"` ok.
- Local Postgres 15 (Docker): `db:migrate` applied baseline; `db:seed` created
  3 accounts; booted with `PERSISTENCE_MODE=postgres` → `/health` reports
  `persistence: postgres`; admin login (bcrypt) → JWT; JWT-guarded `GET /me`;
  wrong password rejected; registration inserted a profile with a `$2a$10$…`
  bcrypt hash (not plaintext); a booking wrote order + 2 stops + 1 history row.
- `tsc --noEmit` clean; `jest` 102/102; `flutter analyze --no-fatal-infos`
  exit 0.

---

## 9. To finish staging on Railway (remaining checklist)

1. Set env vars on `renier-api` (staging): `PERSISTENCE_MODE=postgres`,
   `DATABASE_URL=${{ Postgres.DATABASE_URL }}`, `JWT_SECRET`, `S3_ENDPOINT`,
   `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION=auto`,
   hub coords, and **`SEED_ON_BOOT=true`** (one-time).
2. Deploy `main` (GitHub Action if `RAILWAY_STAGING_TOKEN` is set; or GitHub-
   connected auto-deploy; or `railway up --service renier-api` from `backend/`).
3. Deploy logs should show `[boot] applying database migrations… done` and
   `[boot] seeding database… + seeded admin…`.
4. `GET /health` → `persistence: postgres`; log into the app as the admin;
   confirm a booking survives a redeploy.
5. Remove `SEED_ON_BOOT` (or leave — idempotent).
- **Gotcha:** `${{ Postgres.DATABASE_URL }}` only resolves if the Postgres DB is
  in the **same** environment as `renier-api`. Boot-migration uses the
  **internal** URL (works inside Railway); running migrate from a laptop needs
  the **public** URL from the Postgres service's Connect tab.

---

## 10. Deferred / known items (non-blocking)

- **Socket.IO realtime** (replace Supabase channels) — polling works now.
  Masterplan `for-agent/02` §7.
- **Mobile JWT refresh-and-retry** — 30-day token covers a pilot; `api_client`
  still maps 401 to a literal error. Masterplan `for-agent/05` P0-1.
- **`onReorder` deprecation** info in `admin_batch_detail_screen.dart` — non-fatal;
  switching to `onReorderItem` changes the drag index math (left as-is).
- **Delete `deploy-staging.yml`** (redundant VPS workflow).
- **ML training** awaits the client's historical dataset → import via
  `POST /admin/ai/training-data/import`, then `POST /admin/ai/retrain`.
- **Rotate the staging DB password and `JWT_SECRET` before prod** (both were
  exposed in chat during setup). Do not reuse the staging `JWT_SECRET` for prod.
- The Supabase `*.repository.supabase.ts` + `SupabaseModule` remain (compile
  cleanly, unused in postgres mode) — can be deleted once fully off Supabase.

---

## 11. Scope-gap features also implemented earlier this session

(Against the capstone paper Ch 1.4; owner rulings: SMS stays manual, no public
buyer tracking page.) — all in the backend/mobile, tests green:
- Auto **Returned-to-Sender** after 3 failed attempts (`status.service.ts`).
- **Daily cutoff** enforcement (`common/utils/booking-cutoff.ts`; settings expose
  `earliestBookablePickupDate`/`isPastCutoff`; mobile date picker consumes it).
- **Intra-day insertion 10-min expiry** (`intradayExpiresAt` + 60 s sweep in
  `intraday.service.ts`).
- **ML wiring**: Prophet forecast persisted + feeds per-date capacity; real
  XGBoost ETA features; training-data import endpoint. (Models activate once the
  dataset is imported + retrained.)
- **Rider offline route cache** + **GPS scoped to out-for-delivery** with
  retention pruning.

---

## 12. Git / PR history

- **PR #26** `feat/railway-postgres-staging` → `dev` → `main` (#27): the full
  migration + pipeline + docs.
- A `dev` merge left `markRead(id, recipientId)` half-migrated (abstract + the
  Postgres repo were still 1-arg; `NotFoundException` unimported) → broke `tsc`
  on main.
- **Fix PR** `fix/notification-markread-and-boot-migrate` → `dev` → `main`:
  aligned `markRead` to `(id, recipientId)` (scoped `WHERE recipient_id`),
  restored the import, **cherry-picked the boot-migration commit**, and cleared
  the mobile analyze warnings. Now on `main`, green.

---

## Key files at a glance

```
backend/
  Dockerfile, .dockerignore, railway.json
  db/migrations/0001_baseline.sql
  scripts/migrate.js, scripts/seed-postgres.js
  src/postgres/{pg.service,postgres.module,pg-helpers}.ts
  src/repositories/*.repository.postgres.ts        (16 files) + repositories.module.ts
  src/common/auth/jwt.ts
  src/common/utils/persistence-mode.ts, booking-cutoff.ts
  src/main.ts                                       (assertRequiredConfig + runStartupDbTasks)
  src/modules/upload/upload.service.ts             (S3/R2)
mobile/lib/
  services/{api_client,offline_cache_storage}.dart
  providers/realtime_providers.dart
  widgets/{offline_banner,rider_location_broadcaster}.dart
.github/workflows/{ci,deploy-staging-railway,deploy-staging}.yml
md/deployment-masterplan/                           (for-you/ + for-agent/ doc sets)
```
