# AGENTS.md

## Project Overview

Renier Express is a delivery operations platform with three primary roles:

- `admin`: manages member approvals, batches, routes, and analytics
- `member`: creates and tracks bookings
- `rider`: executes routes, updates statuses, and captures proof of delivery

The active project objective is a complete, production-ready, user-ready application. Intermediate progress snapshots are not delivery targets; all implementation and planning work should close the remaining path to the full product state.

This repository is a monorepo with:

- `backend/`: NestJS API, Python optimization scripts, Supabase SQL artifacts
- `mobile/`: Flutter mobile app shell
- `docs/`: all project documentation, organized by topic — `planning/`, `assessment/`, `architecture/`, `workflow/`, `testing/`, `tutorials/`, `fixes/`, `design/`, `context/`

## Current Implementation State

- The backend has active modules for auth, user approval, addresses, bookings, intraday booking requests, batches, routes, status transitions, POD, notifications, analytics, GPS, uploads, rider data, AI status/retrain/forecast/ETA endpoints, and test-support helpers.
- Persistence runs through repository interfaces under `backend/src/repositories/` (registered in `repositories.module.ts`, marked `@Global()`). Each repository has an in-memory implementation backed by `AppStore` and a Supabase implementation. The factory picks based on the `USE_IN_MEMORY_STORE` env flag (default: `true`).
- Migrated so far: notifications, profiles (auth flow + admin approval), invite links, addresses, orders, stops, order status history, batches, rider profiles, proof of delivery, and AI training data. Remaining on `AppStore`: `system_config` (read synchronously from many call sites — needs caller reshape before migration), `rider_locations`, and `device_tokens` (not consumed by the codebase yet).
- Authentication: when `USE_IN_MEMORY_STORE=false`, `AuthService` uses Supabase Auth (`auth.admin.createUser` + `signInWithPassword`) and `AuthGuard` validates tokens via `auth.getUser`. In memory mode it keeps the legacy custom session table.
- Supabase seed users: run `npm run seed:supabase` from `backend/` to provision the permanent live baseline accounts. This includes one admin, one member, and six canonical rider accounts covering Bulacan/Pampanga, North Metro, Central/East Metro + Rizal, Makati/BGC, South Metro + Laguna, and Cavite. Idempotent.
- Supabase-ready schema, seed, and RLS SQL live under `backend/supabase/`. `schema.sql` and the rewritten `rls.sql` have been applied to the shared project.
- Python subprocess scripts for clustering and route ordering live under `backend/python/`.
- The mobile app is a role-based Flutter app using `BackendRepository` for the main flows, with Supabase session attachment and Realtime table subscriptions when configured.

## Key Files

- `backend/src/app.module.ts`
- `backend/src/store/app.store.ts`
- `backend/supabase/schema.sql`
- `backend/python/cluster.py`
- `backend/python/optimize.py`
- `mobile/lib/app.dart`
- `mobile/lib/providers/session_provider.dart`

## Development

The deployed Railway API is the system of record:

- `https://renier-api-staging.up.railway.app`
- Swagger: `https://renier-api-staging.up.railway.app/docs`

### Backend

Run the API locally only to write backend code — nothing else consumes it.

```powershell
cd backend
npm install
npm run build
npm test -- --runInBand
npm run test:e2e -- --runInBand
npm run start:dev
```

`backend/.env.example` defaults to `PERSISTENCE_MODE=postgres` (same as staging
and production) and needs `DATABASE_URL` + `JWT_SECRET`. `PERSISTENCE_MODE=memory`
exists only because parts of the test suite depend on it — do not treat it as a
supported run mode or default new work to it.

### Mobile

```powershell
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run
```

The mobile app resolves exactly one backend host, `API_BASE_URL` from
`mobile/.env`, pointing at the deployed Railway service. `API_LAN_BASE_URL`,
`API_ANDROID_EMULATOR_BASE_URL`, and the hardcoded `10.0.2.2` / `localhost`
fallbacks were removed — do not reintroduce them. Release builds and APK
distribution: [docs/workflow/APK-DISTRIBUTION.md](docs/workflow/APK-DISTRIBUTION.md).

## Environment Files

Copy these before running locally:

- `backend/.env.example` -> `backend/.env`
- `mobile/.env.example` -> `mobile/.env`

Both templates point at deployed infrastructure by default: the backend at the
Railway Postgres database, the mobile app at the Railway API. Neither falls back
to a local or in-memory substitute — a missing `DATABASE_URL` aborts backend boot,
and a missing `API_BASE_URL` throws at `ApiClient` construction. That is
deliberate: silent fallbacks are what let a broken build look like a working one.

Note `mobile/.env` is bundled into the APK as a Flutter asset, so everything in
it is public. Keep the Google Maps key restricted by package name + signing SHA-1.

## Implementation Guidance

- Prefer extending existing backend modules before creating parallel abstractions.
- Keep API contracts aligned with the Sprint 1 scope already scaffolded.
- Preserve the current role-routing contract in Flutter:
  - unauthenticated -> login
  - pending member -> pending approval
  - approved admin -> admin home
  - approved rider -> rider home
  - approved member -> member home
- When moving from in-memory behavior to real services, keep the existing controller and DTO contracts stable where possible.

## Testing Priorities

If you change backend business logic, prioritize:

- booking validation
- hub assignment
- status transition rules
- batch generation and route ordering integration
- POD completion behavior

If you change mobile navigation or shells, prioritize:

- login and registration flow
- role-based redirects
- main role home screens rendering cleanly

## Constraints

- Do not remove `docs/context/`; they are source-of-truth project references.
- Do not replace the current in-memory store with partial Supabase integration unless the full path being introduced is coherent end-to-end.
- Keep Python script interfaces compatible with the NestJS subprocess calls.
- Keep changes ASCII unless the file already requires something else.

## Git Workflow

- Main branch: `main`
- Feature branches:
  - `feature/<area>`
  - `fix/<area>`
  - `docs/<area>`

Preferred flow:

1. Branch from `main`
2. Implement a focused change
3. Run relevant tests
4. Open a PR into `main`

## Good Next Steps

High-value follow-up work includes:

- replace in-memory backend persistence with Supabase-backed repositories
- add richer admin and rider screens
- deepen AI/GPS/live-push surfacing in the mobile UI
