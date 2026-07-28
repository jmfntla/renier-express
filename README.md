# Renier Express

**Renier Express** is a delivery operations platform for a Philippine last-mile courier. It coordinates the full lifecycle of a delivery — from a member placing a booking, through automated batching and route optimization, to a rider executing the route and capturing proof of delivery — across three roles: **admin**, **member**, and **rider**.

The system pairs a **NestJS** API and a **Flutter** mobile app with **Python** services for geographic clustering, vehicle routing, and machine-learning forecasts. It runs today against an in-memory store for local demos and is wired end-to-end for a **Supabase** (Postgres + Auth + Realtime) production backend.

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
                                   │   Supabase    │        │    Python     │          │  In-memory    │
                                   │  Postgres/    │        │  DBSCAN,      │          │  AppStore     │
                                   │  Auth/Realtime │       │  OR-Tools,    │          │  (demo mode)  │
                                   └──────────────┘        │  Prophet,     │          └──────────────┘
                                                           │  XGBoost      │
                                                           └──────────────┘
```

- **Frontend** is organized by role rather than by page. `app.dart` routes each user to an admin, member, or rider shell based on account role and status. Screens talk to a `BackendRepository` facade, never raw HTTP.
- **Backend** keeps controllers thin and pushes business logic into feature services (auth, booking, batch, route, status, pod, notification, ai, gps). Persistence sits behind repository interfaces so the same logic runs against either the in-memory store or Supabase.
- **Python** handles the heavy math — clustering, route solving, and ML — invoked as subprocesses from NestJS, with JavaScript fallbacks so the system stays functional when Python dependencies are absent.

For the full walkthrough, see [`docs/architecture/SYSTEM_ARCHITECTURE.md`](docs/architecture/SYSTEM_ARCHITECTURE.md).

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| **Mobile** | Flutter 3.35.x / Dart ^3.11.5, Riverpod, GoRouter, Dio, `supabase_flutter` |
| **API** | NestJS 11, TypeScript, class-validator, Swagger, Helmet, Throttler, Socket.IO |
| **Data / Auth** | Supabase (Postgres, Auth, Realtime, Storage) — with an in-memory store for local runs |
| **Algorithms / ML** | Python 3.11+, scikit-learn (DBSCAN), OR-Tools (VRP), Prophet (forecasting), XGBoost (ETA) |
| **Notifications** | Firebase Cloud Messaging (`firebase-admin`) |

---

## Repository Layout

| Path | Contents |
|------|----------|
| `backend/` | NestJS API, Python optimization/ML scripts (`backend/python/`), Supabase schema and RLS SQL (`backend/supabase/`), seed and sandbox scripts |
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

```bash
cd backend
cp .env.example .env      # then edit as needed
npm install
npm run start:dev
```

The API starts on `http://localhost:3000`. Interactive Swagger docs are available at:

```
http://localhost:3000/docs
```

By default the backend runs on the in-memory store (`USE_IN_MEMORY_STORE=true`) and is seeded with demo accounts — no external services required.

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

### Run Everything at Once (Windows)

From the repo root in PowerShell:

```bash
.\start-local.ps1
```

This creates the `.env` files from examples if missing, installs backend dependencies when needed, launches the NestJS API in a separate window, and runs the Flutter app in the current terminal. Target a device with:

```bash
.\start-local.ps1 -Device emulator-5554
```

---

## Configuration

Copy the example env files before running:

- `backend/.env.example` → `backend/.env`
- `mobile/.env.example` → `mobile/.env`

Key backend settings:

| Variable | Default | Purpose |
|----------|---------|---------|
| `USE_IN_MEMORY_STORE` | `true` | `true` runs the seeded in-memory store; set `false` to use Supabase. |
| `SUPABASE_URL` / `SUPABASE_SERVICE_ROLE_KEY` | — | Required when `USE_IN_MEMORY_STORE=false`. |

**Supabase mode setup:** apply the schema and RLS under `backend/supabase/`, then provision baseline accounts with `npm run seed:supabase` (idempotent — one admin, one member, and six canonical rider coverage zones).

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
- **Schema alongside code:** Supabase SQL is committed with application code so the runtime and schema stay aligned. Keep Python script interfaces compatible with the NestJS subprocess calls.
- **PRs should include:** a summary, screenshots for UI changes, test notes, and known gaps.
