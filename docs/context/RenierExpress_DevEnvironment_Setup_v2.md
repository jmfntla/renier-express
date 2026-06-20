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

- `API_BASE_URL`
- `API_LAN_BASE_URL`
- `API_ANDROID_EMULATOR_BASE_URL`
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `GOOGLE_MAPS_API_KEY`
- `APP_SCHEME`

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

### 5.1 Backend

```powershell
cd backend
npm run start:dev
```

Swagger is exposed at:

- `http://localhost:3000/docs`

### 5.2 Mobile

```powershell
cd mobile
flutter run
```

### 5.3 One-Command Local Start

From the repo root:

```powershell
.\start-local.ps1
```

This script currently:

- copies missing `.env` files from examples
- installs backend dependencies if needed
- starts the Nest backend in a separate PowerShell window
- runs `flutter pub get`
- starts `flutter run`

You can optionally pass a device id:

```powershell
.\start-local.ps1 -Device emulator-5554
```

---

## 6. Persistence Modes

The backend supports two modes.

### 6.1 In-Memory Mode

Default behavior:

- `USE_IN_MEMORY_STORE=true`
- or `USE_IN_MEMORY_STORE` omitted

Use this when:

- you want the simplest local boot
- you do not have live Supabase credentials
- you are working on UI or controller behavior that does not require real Supabase data

### 6.2 Supabase Mode

Set:

```env
USE_IN_MEMORY_STORE=false
```

Use this when:

- you need real Supabase Auth
- you need repository-backed persistence
- you need Storage uploads
- you need mobile Realtime subscriptions against real database rows

Important notes:

- uploads require Supabase mode
- in Supabase mode, auth is handled through Supabase Auth
- some configuration-like values still come from `AppStore system_config`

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

### 8.2 Demo / Active Delivery / Sandbox Seeds

```powershell
npm run seed:demo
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

The current app supports multiple API host candidates through `ApiClient`:

- `API_BASE_URL`
- `API_LAN_BASE_URL`
- `API_ANDROID_EMULATOR_BASE_URL`
- Android emulator fallback: `http://10.0.2.2:3000`
- desktop/mobile localhost fallbacks where applicable

For Android emulator use, this remains the normal local target:

```env
API_ANDROID_EMULATOR_BASE_URL=http://10.0.2.2:3000
```

For a physical device on the same LAN, point `API_BASE_URL` or `API_LAN_BASE_URL` at your machine's local IP.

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
| Mobile cannot reach backend | Wrong host for device/emulator | Use `10.0.2.2` for Android emulator or your LAN IP for a physical device |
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
5. Use `docs/workflow/HANDOFF.md`, `docs/planning/50-PERCENT-PLAN.md`, and the updated context markdowns for current-state reference.

If any markdown disagrees with the code, trust the code and update the markdown.
