# Renier Express - Development Environment Setup

**Date:** May 7, 2026  
**Purpose:** Current local setup guide aligned to the repository as it exists now.

---

## 0. Scope

This guide covers the actual local developer workflow for the current repository.

- It does **not** describe a paper-only target architecture.
- It does **not** require paper `.docx` edits.
- It reflects the current codebase, including dual persistence mode, Supabase integration, Python subprocesses, and the Flutter mobile app.

---

## 1. Required Software

Install these first:

| Tool | Current Baseline |
|------|------------------|
| Git | Current stable |
| Node.js | 20 LTS |
| npm | 10.x |
| Python | 3.11+ |
| Flutter | 3.35.x stable |
| Android Studio | Current stable |
| VS Code | Current stable |

Optional but helpful:

- Firebase project access for push-notification testing
- Supabase project access for live persistence testing

Docker is **not** required for the current local workflow, and there is no committed backend Dockerfile in this repository.

---

## 2. Repository Layout

```text
renier-express/
|- backend/
|  |- src/
|  |- python/
|  |- scripts/
|  |- supabase/
|  `- test/
|- mobile/
|  |- lib/
|  `- test/
|- docs/context/
|- README.md
|- AGENTS.md
|- HANDOFF.md
|- start-local.ps1
|- run-tests.ps1
`- run-e2e.ps1
```

---

## 3. Environment Files

Copy these before local development:

```powershell
Copy-Item backend\.env.example backend\.env
Copy-Item mobile\.env.example mobile\.env
```

### 3.1 Backend `.env`

Important keys in the current backend example:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `GOOGLE_MAPS_API_KEY`
- `FIREBASE_PROJECT_ID`
- `FIREBASE_CLIENT_EMAIL`
- `FIREBASE_PRIVATE_KEY`
- `SUPABASE_STORAGE_DCPH_BUCKET`
- `SUPABASE_STORAGE_ITEM_BUCKET`
- `SUPABASE_STORAGE_POD_BUCKET`
- `SUPABASE_STORAGE_SIGNATURE_BUCKET`
- `SUPABASE_STORAGE_SIGNED_URL_TTL_SECONDS`
- `APP_BASE_URL`
- `MOBILE_APP_SCHEME`
- `HUB_BULACAN_LAT`
- `HUB_BULACAN_LNG`
- `HUB_MAKATI_LAT`
- `HUB_MAKATI_LNG`
- `PORT`
- `USE_IN_MEMORY_STORE`
- `DEV_DATE_OVERRIDE`

### 3.2 Mobile `.env`

Current keys:

- `API_BASE_URL` — always the deployed Railway backend,
  `https://renier-api-staging.up.railway.app`
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `GOOGLE_MAPS_API_KEY`
- `APP_SCHEME`

> **Deprecated and removed.** `API_LAN_BASE_URL` and
> `API_ANDROID_EMULATOR_BASE_URL` no longer exist. The mobile app talks only to
> the deployed backend — there is no LAN, localhost, or `10.0.2.2` fallback.
> Note that `.env` ships inside the APK as a Flutter asset, so treat everything
> in it as public.

---

## 4. Install Dependencies

### 4.1 Backend

```powershell
cd backend
npm install
```

### 4.2 Python

```powershell
cd backend\python
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements.txt
deactivate
```

If you are on macOS/Linux, use the equivalent shell activation command.

### 4.3 Mobile

```powershell
cd mobile
flutter pub get
```

---

## 5. Start The App

### 5.1 The API is already running

The deployed Railway service is the API. Nothing needs to start on your machine
for the app to work:

- `https://renier-api-staging.up.railway.app`
- Swagger: `https://renier-api-staging.up.railway.app/docs`

### 5.2 Mobile

```powershell
cd mobile
flutter run
```

The app reads `API_BASE_URL` from `mobile/.env` and hits the deployed API in
every build — debug, profile, and release alike, on emulator and physical device.

### 5.3 Backend Dev Server

Only when you are changing backend code. Nothing else consumes this server —
the mobile app will not talk to it.

```powershell
.\start-local.ps1
```

The script copies `backend/.env` from the example if missing, installs
dependencies if needed, and runs `npm run start:dev`. Set `DATABASE_URL` and
`JWT_SECRET` first; `backend/.env.example` defaults to
`PERSISTENCE_MODE=postgres`, matching staging and production, and migrations
apply on boot.

---

## 6. Persistence Modes

`PERSISTENCE_MODE` selects the backing store — see
`backend/src/common/utils/persistence-mode.ts`. Three values are valid.

### 6.1 `postgres` — the only supported mode

This is what staging and production run, and what `backend/.env.example`
defaults to.

```env
PERSISTENCE_MODE=postgres
DATABASE_URL=postgresql://...
JWT_SECRET=...
```

`main.ts` aborts boot if either variable is missing, and applies migrations on
startup (`MIGRATE_ON_BOOT=false` opts out). Point `DATABASE_URL` at the Railway
Postgres public connection string, or at a local Postgres if you would rather
not write to staging data.

### 6.2 `supabase` — legacy

Predates the Postgres migration; the repositories still exist. Supabase remains
in use for **Storage** (ID photos, item photos, POD photos, signatures)
regardless of `PERSISTENCE_MODE`, so the `SUPABASE_*` variables still matter.

### 6.3 `memory` — not a supported run mode

Kept only because parts of the test suite depend on it. It holds **plaintext
passwords** and loses all data on restart, and `main.ts` refuses to boot with it
when `NODE_ENV=production`. Do not develop against it and do not default new
work to it.

> The older `USE_IN_MEMORY_STORE` flag is still read as a fallback when
> `PERSISTENCE_MODE` is unset (`false` → `supabase`, anything else → `memory`).
> Set `PERSISTENCE_MODE` explicitly instead; relying on that fallback is how you
> end up on the memory store without meaning to.

---

## 7. Supabase SQL Assets

The committed SQL artifacts live under:

- `backend/supabase/schema.sql`
- `backend/supabase/rls.sql`
- `backend/supabase/seeds.sql`
- `backend/supabase/storage.sql`
- `backend/supabase/patches/`

Important current patch:

- `backend/supabase/patches/2026-05-01-rls-realtime.sql`

Apply the schema and relevant patches to the shared Supabase project before relying on live Realtime behavior.

---

## 8. Seed Scripts

Run these from `backend/`.

### 8.1 Canonical Supabase Seed

```powershell
npm run seed:supabase
```

This ensures:

- 1 admin
- 1 member
- 6 canonical riders

### 8.2 Operational Test and Sandbox Seeds

```powershell
npm run seed:active-delivery
npm run seed:sandbox
```

Sandbox tutorial:

- see `TUTORIAL-SEED-SANDBOX.md`

---

## 9. Testing Commands

### 9.1 Backend

```powershell
cd backend
npm run build
npm test -- --runInBand
npm run test:e2e -- --runInBand
```

### 9.2 Mobile

```powershell
cd mobile
flutter analyze
flutter test
```

### 9.3 Root Helper Scripts

```powershell
.\run-tests.ps1
.\run-e2e.ps1
```

Use the helper scripts when you want the repository's scripted workflow instead of running commands manually.

---

## 10. Mobile Connectivity Notes

`ApiClient` resolves exactly one host, from `API_BASE_URL`:

```env
API_BASE_URL=https://renier-api-staging.up.railway.app
```

Every build — debug, profile, and release, emulator and physical device alike —
hits that deployed backend. If `API_BASE_URL` is missing, `ApiClient` throws a
`StateError` at construction rather than silently failing later.

The previous multi-candidate scheme (`API_LAN_BASE_URL`,
`API_ANDROID_EMULATOR_BASE_URL`, and hardcoded `10.0.2.2` / `127.0.0.1` /
`localhost` fallbacks) has been **removed**, along with the `update-dev-ip.ps1`
script that rewrote the LAN IP. Two reasons it had to go:

1. Those hosts do not resolve on a teammate's phone, so any distributed APK was
   dead on arrival.
2. They are plain `http://`, which Android blocks by default in release builds
   on targetSdk 28+ — calls failed silently rather than erroring visibly.

To point a local run at a different backend, override per-invocation instead of
editing the fallback chain:

```powershell
flutter run --dart-define="API_BASE_URL=http://10.0.2.2:3000"
```

---

## 11. Realtime Notes

The mobile app uses Supabase Realtime table subscriptions in `mobile/lib/providers/realtime_providers.dart`.

Current subscribed tables:

- `orders`
- `order_status_history`
- `stops`
- `batches`
- `notifications`
- `proof_of_delivery`
- `rider_locations`

This requires:

- Supabase client initialization on mobile
- correct RLS + realtime patching on the Supabase project
- authenticated user visibility to matching rows

There is no backend Socket.IO or Nest WebSocket requirement for the current local dev flow.

---

## 12. Push Notifications

Push behavior is optional in local development.

What is currently true:

- notification rows still persist without Firebase credentials
- FCM send is disabled gracefully if credentials are missing
- device-token registration exists in the mobile session flow

If you want to validate live push:

- configure Firebase for backend and app
- log in on a real device or correctly configured emulator
- verify device token registration and push delivery

---

## 13. Common Issues

| Problem | Likely Cause | Current Fix |
|---------|--------------|-------------|
| Backend starts but uploads fail | Running in memory mode | Set `USE_IN_MEMORY_STORE=false` and configure Supabase keys |
| Mobile cannot reach backend | `API_BASE_URL` unset or Railway service down | Confirm `API_BASE_URL` is in `mobile/.env`, then `curl https://renier-api-staging.up.railway.app/health` |
| Realtime subscriptions do not fire | Supabase patch / RLS not applied | Apply `2026-05-01-rls-realtime.sql` and confirm auth visibility |
| Login works in memory mode but not Supabase mode | Missing Supabase Auth credentials | Check `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` |
| Python clustering/optimization fails | Python deps unavailable | Install `backend/python/requirements.txt`; JS fallbacks exist for clustering/route but not all AI workflows |
| Firebase push does nothing | Credentials not configured | Notification persistence still works; configure Firebase only when testing live push |

---

## 14. Recommended Current Workflow

For everyday development:

1. Pull latest changes.
2. Choose whether you need memory mode or Supabase mode.
3. Start backend and mobile.
4. Use the screenshot references in `docs/design/screenshots/` when polishing UI.
5. Use `docs/workflow/HANDOFF.md`, `docs/planning/USER-READY-APPLICATION-PLAN.md`, and the updated context markdowns for current-state reference.

If any markdown disagrees with the code, trust the code and update the markdown.
