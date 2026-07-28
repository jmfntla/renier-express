# 00 — Mission Brief (read first)

**Mission:** migrate Renier Express off Supabase onto GCP, productionize the
backend, and ship the Flutter app to Google Play (closed testing → production).

**Repo:** `E:\repo\renier-express` — monorepo: `backend/` (NestJS 11, Node,
TypeScript, jest), `mobile/` (Flutter 3, Riverpod, go_router), `backend/python/`
(DBSCAN/OR-Tools/Prophet/XGBoost scripts invoked via `execFileSync`),
`docs/`, `e2e/`, `flows/`.

## Decision record (fixed — do not relitigate)

| # | Decision | Rationale |
|---|---|---|
| D1 | GCP, region `asia-southeast1` | FCM/firebase-admin already integrated; Play synergy; Cloud Run scale-to-zero fits bursty PH traffic; App Runner in maintenance mode; ACA close second but no ecosystem synergy |
| D2 | Compute: Cloud Run (single service `renier-api`) | One container already hosts REST + would host WS gateway; Python subprocess model preserved |
| D3 | DB: Cloud SQL for PostgreSQL 15+ | Supabase is Postgres; `pg_dump` migration; keep hand-written repo pattern |
| D4 | New repo family `*.repository.postgres.ts` using `pg` (node-postgres), selected via `PERSISTENCE_MODE=postgres` | Matches existing dual-mode architecture (`resolvePersistenceMode` factories in `backend/src/repositories/repositories.module.ts`); no ORM introduction |
| D5 | Auth: Firebase Authentication, **backend-mediated** (Identity Toolkit REST for password sign-in; `firebase-admin` for verify/admin ops) | Preserves existing mobile contract (`POST /auth/login` → tokens); mirrors current GoTrue usage in `auth.service.ts`; users importable with bcrypt hashes |
| D6 | Storage: GCS, one bucket per env with per-kind prefixes; V4 signed URLs | All uploads already flow through backend (`/upload/*` multipart — `mobile/lib/services/upload_service.dart`); mobile untouched |
| D7 | Realtime: NestJS Socket.IO gateway (deps `@nestjs/websockets` + `@nestjs/platform-socket.io` already in package.json) replacing `supabase_flutter` channels in `mobile/lib/providers/realtime_providers.dart` | Existing safety-net polling remains the fallback; no Redis until >1 WS instance needed |
| D8 | ML model artifacts persisted to GCS (`models/` prefix) | Cloud Run FS is ephemeral; current code saves `backend/python/models/*.pkl` locally — would vanish per instance |
| D9 | CI/CD: GitHub Actions + Workload Identity Federation (no JSON key secrets for GCP), Artifact Registry, auto-deploy staging, gated prod | |
| D10 | Android: `targetSdk 36` (Aug 31 2026 Play deadline lands mid-rollout), AAB + Play App Signing, closed track first (12 testers × 14 days — personal account) | |
| D11 | Two GCP projects: `renier-express-staging`, `renier-express-prod`; dev stays `PERSISTENCE_MODE=memory` | |
| D12 | Out of scope: SMS integration (manual per owner), public buyer tracking page (buyers install app), payments, iOS | Owner rulings 2026-07-04 |

## Current-state facts you must respect (verified against code)

1. **Persistence switching**: every entity has an abstract repo + `.memory.ts`
   + `.supabase.ts`, bound in `repositories.module.ts` via per-repo factory
   providers calling `resolvePersistenceMode(config)`. Specs use in-memory
   providers from `repositories/testing.ts`. Entities: profiles, invite_links,
   rider_profiles, orders, order_status_history, stops, batches,
   rider_locations, device_tokens, proof_of_delivery, proof_of_pickup,
   addresses, notifications (+ prefs), ai_training_data, ratings.
2. **Schema source of truth**: `backend/supabase/schema.sql` + `rls.sql` +
   `storage.sql` + `seeds.sql` + 13 patch files in `backend/supabase/patches/`
   (through `2026-07-04-intraday-expiry.sql`). These must be consolidated into
   a baseline migration (doc 02).
3. **Auth today**: `auth.service.ts` calls Supabase GoTrue
   (`signInWithPassword` L246/L282, `resetPasswordForEmail` L321,
   `admin.createUser` L336, `admin.deleteUser` L359). Guards validate the
   Supabase JWT / in-memory session token. Mobile only talks to backend auth
   endpoints (no `supabase_flutter` auth usage).
4. **Mobile Supabase surface**: exactly one — realtime channels in
   `realtime_providers.dart` (`supabase_flutter: ^2.12.4` in pubspec). Plus
   whatever `main.dart` does to initialize Supabase. Removing the package is
   part of D7.
5. **Python runtime**: `backend/python/{cluster,optimize,forecast,estimate}.py`
   + `requirements.txt` (prophet, xgboost, ortools, etc.). Called with
   `python`/`python3` from CWD-relative `python/` dir (`ai.service.ts`,
   `route.service.ts`, batch generation). Debian bookworm's Python 3.11
   matches the paper's spec.
6. **AppStore `systemConfig`** holds business settings, AI flags
   (`ai_prophet_enabled`, `ai_demand_forecast`, …), pricing. Patch
   `2026-06-13-business-settings.sql` exists — **verify** how/if systemConfig
   hydrates from DB in supabase mode; in postgres mode it MUST be DB-backed
   (`system_config` table, hydrate on boot, write-through). Flags resetting on
   deploy would silently disable trained models. Treat as a P0 migration item.
7. **Background timers** now exist in `IntradayService` (60s expiry sweep) and
   `GpsService` (hourly retention) via `setInterval` (+`.unref()`, skipped
   under jest). On Cloud Run these only run while an instance is warm —
   acceptable (they self-heal on next wake; accept-time guards cover gaps).
   Optionally add Cloud Scheduler → authenticated `POST /internal/sweeps` for
   determinism (doc 03 §7).
8. **Tests**: backend `npx jest` = 20 suites / 95 tests green; `npx tsc
   --noEmit` clean. Keep it that way — new repos need spec coverage via the
   existing in-memory providers. 3 known-broken Flutter test files
   (`SessionNotifier` ctor) predate this work.
9. **Known hardening debts** (doc 05): no mobile refresh-and-retry on 401
   (`api_client.dart` ~L263), notification fan-out picks first admin only in
   places, full-table scans in rider/earnings paths, no rate limiting, no
   helmet/CORS tightening, GPS/PII retention documented but not in a policy doc.

## Execution order

```
Phase A (staging):   03 §1–5 (infra) ─┬─ 04 §1–2 (Dockerfile, CI build)
                     02 (Supabase exit: postgres repos, auth, storage, realtime)
                     04 §3 (deploy staging) → E2E vs staging → owner gate G1
Phase B (hardening): 05 backlog (P0 items pre-launch, P1 during closed test)
Phase C (release):   06 (Android pipeline, closed testing AAB) → 14-day window
Phase D (prod):      03 prod project ── 07 (data migration, cutover, ops)
```

Work in feature branches; PRs into `main`; never commit secrets. When a doc
says **VERIFY**, read the code first — these docs were written 2026-07-04 and
the repo moves fast.
