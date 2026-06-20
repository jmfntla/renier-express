# Renier Express

Renier Express is a delivery operations platform for three core roles: admin, member, and rider. This repository now contains the first working monorepo baseline for the Capstone MVP kickoff sprint.

## Workspace Layout

- `backend/`: NestJS API, Python optimization scripts, Supabase-ready SQL artifacts
- `mobile/`: Flutter mobile shell for admin, member, and rider flows
- `docs/`: all project documentation, organized by topic — `planning/`, `assessment/`, `architecture/`, `workflow/`, `testing/`, `tutorials/`, `fixes/`, `design/`, `context/`

## Toolchain Versions

The whole team must converge on these versions to avoid lockfile and analyzer drift:

- Node.js **20 LTS** (pinned via `backend/.nvmrc`; run `nvm use` inside `backend/`)
- npm **10.x** (ships with Node 20)
- Python **3.11+**
- Flutter **3.35.x stable** with Dart **^3.11.5** (matches `mobile/pubspec.yaml`). Verify with `flutter --version`.

## Local Setup

### Backend

1. Copy `backend/.env.example` to `backend/.env`
2. Install dependencies:
   `cd backend && npm install`
3. Start the API:
   `npm run start:dev`

### Python

1. Create a virtual environment in `backend/python/venv`
2. Install:
   `pip install -r backend/python/requirements.txt`

### Mobile

1. Copy `mobile/.env.example` to `mobile/.env`
2. Install dependencies:
   `cd mobile && flutter pub get`
3. Start the app:
   `flutter run`

### Start Both Together

From the repo root on Windows PowerShell, you can launch both processes with:

`.\start-local.ps1`

What it does:

- creates `backend/.env` and `mobile/.env` from the example files if they are missing
- installs backend dependencies if `backend/node_modules` is missing
- starts the NestJS API in a separate PowerShell window
- runs `flutter pub get` and then `flutter run` in the current terminal

Optional device selection:

`.\start-local.ps1 -Device emulator-5554`

## Service Ownership

- `Auth/User`: registration, login, approval queue, role routing
- `Booking/Address/AI`: booking lifecycle foundation and capacity checks
- `Batch/Route/Python`: clustering and route optimization thin slice
- `Status/POD/Notification`: rider execution flow and delivery completion
- `Flutter`: role-based mobile shells aligned to the API contracts

## Working Agreements

- Branch naming: `feature/<area>`, `fix/<area>`, `docs/<area>`
- PRs should include: summary, screenshots if UI changed, test notes, known gaps
- Backend works API-first. Controllers and DTOs are the contract of record.
- Supabase SQL is committed alongside application code so the runtime and schema stay aligned.
- Git workflow tutorial: see `TUTORIAL-GITHUB.md` for project-specific commands and recovery scenarios.

## Current Defaults

- The backend uses an in-memory store for local thin-slice execution when live service credentials are not yet configured.
- Supabase-ready schema and RLS scripts are included under `backend/supabase/`.
- Python clustering and optimization run locally via subprocesses from NestJS.
