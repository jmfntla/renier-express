# AGENTS.md

## Project Overview

Renier Express is a delivery operations platform with three primary roles:

- `admin`: manages member approvals, batches, routes, and analytics
- `member`: creates and tracks bookings
- `rider`: executes routes, updates statuses, and captures proof of delivery

The active project objective is a complete, production-ready, user-ready application. Intermediate progress snapshots are not delivery targets; all implementation and planning work should close the remaining path to the full product state.

This repository is a monorepo with:

- `backend/`: NestJS API, Python optimization scripts, Postgres migrations (`db/migrations/`)
- `mobile/`: Flutter mobile app shell
- `docs/`: all project documentation, organized by topic — `planning/`, `assessment/`, `architecture/`, `workflow/`, `testing/`, `tutorials/`, `fixes/`, `design/`, `context/`

## Current Implementation State

- Personal data export and versioned terms acceptance are documented in [docs/architecture/TERMS-AND-DATA-EXPORT.md](docs/architecture/TERMS-AND-DATA-EXPORT.md).
- Data retention ships off and is controlled through admin-only settings. It deletes old transient records and storage objects and anonymizes terminal bookings while retaining financial proof rows. See [docs/architecture/DATA-RETENTION.md](docs/architecture/DATA-RETENTION.md).
- Before retention removes personal text from a booking or proof record, it seals the originals in an encrypted archive (`ARCHIVE_ENCRYPTION_KEY`) that admins can unlock per booking with a recorded reason. See [docs/architecture/ENCRYPTED-ARCHIVE.md](docs/architecture/ENCRYPTED-ARCHIVE.md).
- Account deletion is requested by any role and reviewed by another admin; approval anonymizes personal data and retains booking records. See [docs/architecture/ACCOUNT-DELETION.md](docs/architecture/ACCOUNT-DELETION.md).
- The backend has active modules for auth, user approval, addresses, bookings, intraday booking requests, batches, routes, status transitions, POD, notifications, analytics, GPS, uploads, rider data, AI status/retrain/forecast/ETA endpoints, and test-support helpers.
- Persistence runs through repository interfaces under `backend/src/repositories/` (registered in `repositories.module.ts`, marked `@Global()`). Each repository has a Postgres implementation and an in-memory one backed by `AppStore`. The factory picks on `PERSISTENCE_MODE` (`postgres` | `memory`). The Supabase mode was removed; setting it now fails at boot rather than silently falling back to the in-memory store.
- Multi-step writes go through `UnitOfWork` (`repositories/unit-of-work.ts`), which opens a real transaction in postgres mode and is a pass-through in memory mode. `UnitOfWork.lock(key)` takes a Postgres advisory lock for check-then-act sequences such as the daily capacity cap.
- Authentication is self-hosted: bcrypt hashes in `profiles.password_hash`, HS256 JWTs signed with `JWT_SECRET` (`common/auth/jwt.ts`). `profiles.token_version` is carried in the `tv` claim so logout-everywhere, password changes, admin resets, and suspensions revoke issued tokens immediately.
- Password reset, email confirmation and change-email all run on one-time 6-digit codes mailed to the address being proven (`auth_codes`, `modules/auth/auth-code.service.ts`). Codes rather than links: there is no deep-link handling in the app and no web front end for a link to land on. An unconfirmed email does not block login — admin approval is the gate that matters — and change-email parks the new address in `profiles.pending_email` until its code comes back.
- Mail goes through `MailTransport` (`modules/mail/`), picked by `MAIL_TRANSPORT`: `brevo` (its HTTP API, not SMTP) or `log`, which is the default and captures messages in memory for the test suites. When mail cannot be sent, password reset falls back to alerting every admin, who reset it by hand with `POST /admin/members/:id/reset-password`.
- Schema lives in `backend/db/migrations/*.sql`, applied forward-only by `scripts/migrate.js` and run automatically at boot in postgres mode (`MIGRATE_ON_BOOT`, default on). Seed baseline accounts with `npm run db:seed`.
- The sandbox and demo seed scripts under `backend/scripts/` (`sandbox.ts`, `seed-sandbox.ts`, `seed-demo-system.ts`, `seed-active-delivery.ts`) still talk to Supabase directly and have not been ported to Postgres. `@supabase/supabase-js` is kept as a devDependency for them only; it is pruned from the production image.
- The staging simulation harness (`SIMULATION_ENABLED=true`) adds a movable business clock, a scenario seeder and **restore points**: while one is open, Postgres triggers journal the previous contents of every changed row, and rolling it back reverts all of it — including changes made by hand through the app, which teardown-by-tag cannot reach. A seeding run chooses `visibility: 'tagged'` (carries the run tag, removed by teardown, invisible to the admin app) or `'live'` (untagged, visible everywhere, undone by a rollback). The clock reaches the mobile app through the `X-Simulated-Clock-Offset-Ms` response header. See [docs/tutorials/TUTORIAL-SIMULATION-HARNESS.md](docs/tutorials/TUTORIAL-SIMULATION-HARNESS.md) to use it and [docs/testing/SIMULATION-HARNESS.md](docs/testing/SIMULATION-HARNESS.md) for how it works.
- Admins assign riders to the bookable coverage areas, and changes that would leave an area with no active rider are refused under one advisory lock. `GET /admin/coverage` reports the state. See [docs/architecture/RIDER-COVERAGE.md](docs/architecture/RIDER-COVERAGE.md).
- Python subprocess scripts for clustering and route ordering live under `backend/python/`.
- The mobile app is a role-based Flutter app using `BackendRepository` for every flow. It has no Supabase dependency: live updates come from polling via `LiveRefreshMixin` (`mobile/lib/widgets/live_refresh.dart`), and the session token is stored in the platform keystore through `flutter_secure_storage`.

## Key Files

- `backend/src/app.module.ts`
- `backend/src/store/app.store.ts`
- `backend/db/migrations/`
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
- Postgres is the only supported backing store. The in-memory store exists for tests and local demos; do not add a third persistence mode.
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

- port the sandbox and demo seed scripts off Supabase onto Postgres
- add richer admin and rider screens
- deepen AI/GPS/live-push surfacing in the mobile UI
