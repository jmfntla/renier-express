# Renier Express

Renier Express is a delivery operations platform for three core roles: admin, member, and rider. This monorepo is being developed toward a complete, production-ready application for real users.

The system pairs a **NestJS** API and a **Flutter** mobile app with **Python** services for geographic clustering, vehicle routing, and machine-learning forecasts. The API is deployed on **Railway** against **Postgres**, and the mobile app talks to that deployed API in every build — there is no local or LAN backend target.

**Staging API:** `https://renier-api-staging.up.railway.app` ([Swagger](https://renier-api-staging.up.railway.app/docs))

> This is a Capstone project. Business rules, algorithms, and workflows are documented in depth under [`docs/`](docs/).

---

## Table of Contents

- [What It Does](#what-it-does)
- [Architecture](#architecture)
- [Tech Stack](#tech-stack)
- [Repository Layout](#repository-layout)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Backend](#backend)
  - [Python Services](#python-services)
  - [Mobile](#mobile)
  - [Run Everything at Once](#run-everything-at-once-windows)
- [Configuration](#configuration)
- [Testing](#testing)
- [Documentation](#documentation)
- [Contributing](#contributing)

---

## What It Does

| Role | Capabilities |
|------|--------------|
| **Admin** | Approve/reject/suspend members, generate and edit delivery batches, assign riders, optimize routes, manage daily capacity and invite codes, view analytics, and retrain AI models. |
| **Member** | Register (via ID verification or invite code), create standard and same-day bookings, track deliveries live on a map, manage saved addresses, and cancel pre-execution orders. |
| **Rider** | View assigned batches, execute stops in optimized sequence, capture proof of delivery (photo + signature), accept or decline same-day insertions, and track earnings. |

**The core delivery pipeline:** a booking becomes an **order**, an order produces pickup and delivery **stops**, stops are clustered into **batches**, and each batch is solved into an optimized **route** for a rider. This separation of customer intent (orders) from operational units (stops) is what makes batching, routing, and proof-of-delivery model cleanly.

Key operational features include a 13-state order lifecycle, DBSCAN-based geographic clustering, OR-Tools route optimization with pickup-before-delivery precedence, automatic hub assignment (Bulacan / Makati), real-time GPS tracking, daily capacity enforcement, and Prophet/XGBoost models for demand forecasting and ETA prediction.

---

## Architecture

```
┌───────────────────────┐      HTTPS / Realtime      ┌───────────────────────────┐
│   Flutter Mobile App   │  ───────────────────────►  │       NestJS API           │
│  (admin/member/rider)  │  ◄───────────────────────  │  (feature modules +        │
│  role-based shells     │                            │   repository interfaces)   │
└───────────────────────┘                            └────────────┬──────────────┘
                                                                   │ subprocess
                                          ┌────────────────────────┼────────────────────────┐
                                          ▼                        ▼                         ▼
                                   ┌──────────────┐        ┌──────────────┐          ┌──────────────┐
                                   │  Postgres     │        │    Python     │          │  In-memory    │
                                   │  + R2 object  │        │  DBSCAN,      │          │  AppStore     │
                                   │    storage    │        │  OR-Tools,    │          │  (demo mode)  │
                                   └──────────────┘        │  Prophet,     │          └──────────────┘
                                                           │  XGBoost      │
                                                           └──────────────┘
```

- **Frontend** is organized by role rather than by page. `app.dart` routes each user to an admin, member, or rider shell based on account role and status. Screens talk to a `BackendRepository` facade, never raw HTTP.
- **Backend** keeps controllers thin and pushes business logic into feature services (auth, booking, batch, route, status, pod, notification, ai, gps). Persistence sits behind repository interfaces so the same logic runs against either Postgres or the in-memory store.
- **Python** handles the heavy math — clustering, route solving, and ML — invoked as subprocesses from NestJS, with JavaScript fallbacks so the system stays functional when Python dependencies are absent.

For the full walkthrough, see [`docs/architecture/SYSTEM_ARCHITECTURE.md`](docs/architecture/SYSTEM_ARCHITECTURE.md).

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| **Mobile** | Flutter 3.35.x / Dart ^3.11.5, Riverpod, GoRouter, Dio, `flutter_secure_storage` |
| **API** | NestJS 11, TypeScript, class-validator, Swagger, Helmet, Throttler, Socket.IO |
| **Data / Auth** | Self-hosted Postgres, bcrypt + HS256 JWT auth, S3-compatible object storage (Cloudflare R2) — with an in-memory store for tests and local demos |
| **Algorithms / ML** | Python 3.11+, scikit-learn (DBSCAN), OR-Tools (VRP), Prophet (forecasting), XGBoost (ETA) |
| **Notifications** | Firebase Cloud Messaging (`firebase-admin`) |

---

## Repository Layout

| Path | Contents |
|------|----------|
| `backend/` | NestJS API, Python optimization/ML scripts (`backend/python/`), Postgres migrations (`backend/db/migrations/`), seed and sandbox scripts |
| `mobile/` | Flutter app — role-based screens, providers, services, and models under `mobile/lib/` |
| `docs/` | Project documentation by topic: `planning/`, `architecture/`, `assessment/`, `workflow/`, `testing/`, `tutorials/`, `fixes/`, `design/`, `context/` |
| `e2e/`, `flows/` | End-to-end test assets and flow definitions |
| `AGENTS.md` | Implementation guidance, key files, and constraints for contributors |

---

## Getting Started

### Prerequisites

Converge on these versions to avoid lockfile and analyzer drift:

- **Node.js 20 LTS** (pinned via `backend/.nvmrc`; run `nvm use` inside `backend/`)
- **npm 10.x** (ships with Node 20)
- **Python 3.11+**
- **Flutter 3.35.x stable** with **Dart ^3.11.5** (verify with `flutter --version`)

### Backend

The API is deployed on Railway and that deployment is the system of record. Browse it at [`https://renier-api-staging.up.railway.app/docs`](https://renier-api-staging.up.railway.app/docs) — you do not need to run anything locally to use the app or to point the mobile client at a working API.

Running it locally is a tool for **writing backend code**, not a way to run the product:

```bash
cd backend
cp .env.example .env      # set DATABASE_URL + JWT_SECRET
npm install
npm run start:dev
```

The template defaults to `PERSISTENCE_MODE=postgres`, the same mode staging and production run. Point `DATABASE_URL` at the Railway Postgres public connection string (or a local Postgres if you do not want to write to staging data). Migrations apply automatically on boot; `MIGRATE_ON_BOOT=false` disables that.

> `PERSISTENCE_MODE=memory` still exists because parts of the test suite depend on it, but it is not a supported way to run the app — it stores plaintext passwords and loses everything on restart, and the server refuses to boot with it when `NODE_ENV=production`.

### Python Services

Route optimization and ML run as subprocesses from NestJS. To enable them, install the Python dependencies (the backend falls back to JavaScript/rule-based logic if they are missing):

```bash
python -m venv backend/python/venv
# activate the venv, then:
pip install -r backend/python/requirements.txt
```

### Mobile

```bash
cd mobile
cp .env.example .env      # then edit as needed
flutter pub get
flutter run
```

Select a specific device with `flutter run -d <device-id>`.

The app always targets the deployed Railway backend via `API_BASE_URL` — there is no LAN, localhost, or emulator (`10.0.2.2`) fallback, so no `adb reverse` tunnel or IP juggling is needed, and nothing has to be running on your machine. Override for a one-off with `flutter run --dart-define="API_BASE_URL=https://some-other-host"`.

To build an APK for testers, see [docs/workflow/APK-DISTRIBUTION.md](docs/workflow/APK-DISTRIBUTION.md).

### Backend Dev Server (Windows)

Only needed when you are changing backend code — the mobile app never talks to it. From the repo root in PowerShell:

```bash
.\start-local.ps1
```

This creates `backend/.env` from the example if missing, installs dependencies when needed, and launches the NestJS API.

---

## Configuration

Copy the example env files before running:

- `backend/.env.example` → `backend/.env`
- `mobile/.env.example` → `mobile/.env`

Key backend settings:

| Variable | Default | Purpose |
|----------|---------|---------|
| `PERSISTENCE_MODE` | `memory` | `postgres` for any real deployment; `memory` is for tests and local demos only. |
| `DATABASE_URL` / `JWT_SECRET` | — | Both required when `PERSISTENCE_MODE=postgres`; the app refuses to boot without them. |
| `S3_BUCKET` and `S3_*` | — | S3-compatible object storage (Cloudflare R2) for photos, signatures, and trained ML models. Uploads fail cleanly when unset. |

**Postgres setup:** migrations under `backend/db/migrations/` are applied forward-only and run automatically at boot (`MIGRATE_ON_BOOT`, default on). Provision baseline accounts with `npm run db:seed`.

**Demo accounts** (in-memory mode):

| Role | Email | Password |
|------|-------|----------|
| Admin | `admin@renierexpress.local` | `admin123` |
| Rider | `rider@renierexpress.local` | `rider123` |
| Member | `member@renierexpress.local` | `member123` |

---

## Testing

**Backend:**

```bash
cd backend
npm run build
npm test -- --runInBand
npm run test:e2e -- --runInBand
```

**Mobile:**

```bash
cd mobile
flutter analyze
flutter test
```

When changing backend business logic, prioritize tests for booking validation, hub assignment, status transitions, batch generation and route ordering, and POD completion.

---

## Documentation

- [System Architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) — how the frontend, backend, and algorithms work
- [Business Rules & Operational Protocols](docs/architecture/BUSINESS-RULES-AND-PROTOCOLS.md) — authoritative rules for every role and scenario
- [Planning](docs/planning/) — scope, milestones, and implementation plans
- [AGENTS.md](AGENTS.md) — contributor guidance, key files, and constraints

---

## Contributing

- **Branch naming:** `feature/<area>`, `fix/<area>`, `docs/<area>`. Branch from `main`, keep changes focused, run the relevant tests, then open a PR into `main`.
- **API-first:** controllers and DTOs are the contract of record. Prefer extending existing modules over adding parallel abstractions.
- **Schema alongside code:** forward-only migrations are committed with application code and applied at boot, so the runtime and schema stay aligned. Keep Python script interfaces compatible with the NestJS subprocess calls.
- **PRs should include:** a summary, screenshots for UI changes, test notes, and known gaps.
