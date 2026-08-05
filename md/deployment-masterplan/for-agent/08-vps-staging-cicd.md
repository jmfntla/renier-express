# 08 — VPS Staging CI/CD (Dokploy / Coolify)

The VPS-path alternative to docs 03–04. This one is **built and verified**: the
image compiles (Node + full Python ML stack), boots, and self-reports `healthy`.
What's committed here is provider-agnostic; you wire it to a specific VPS by
setting two secrets and clicking through the PaaS once.

## Architecture

```
 git push main ──► GitHub Actions ──► build image (Node22 + Py3.11 ML)
   (backend/**)         │                    │
                        │                    └─► push ghcr.io/<owner>/renier-express-backend:staging
                        │                                        │
                        └─► POST deploy webhook ────────────────►│
                                                                 ▼
                                    VPS running Dokploy/Coolify: pull :staging, redeploy
                                    (Traefik gives HTTPS)   backend + postgres containers
```

**Why CI builds the image and the VPS only pulls:** the ML image is ~2–3 GB and
compiling prophet/xgboost/ortools is RAM-heavy. Building it *on* a small VPS
would contend with the running app and can OOM. GitHub's runners build it for
free; the VPS just pulls a ready image. (Both Dokploy and Coolify *can*
build-from-git, but for this image that's the wrong tradeoff.)

## Files in the repo (all present)

| Path | Role |
|---|---|
| `backend/Dockerfile` | Multi-stage Node 22 + Python 3.11 ML runtime. `HEALTHCHECK` on `GET /health`, entry `node dist/main`, `PORT` env (default 3000). Build context = `backend/`. |
| `backend/.dockerignore` | Trims context (no node_modules/dist/specs/models). |
| `deploy/vps/docker-compose.staging.yml` | The staging stack: backend (from GHCR) + postgres. Usable by the PaaS *or* plain `docker compose`. |
| `deploy/vps/.env.staging.example` | Copy → `.env.staging` (gitignored). Image ref + POSTGRES_PASSWORD + the future postgres-mode toggles. |
| `.github/workflows/ci.yml` | PR/main gate: backend `tsc --noEmit` + `jest --ci` (hard); mobile `flutter analyze` (non-blocking until doc 05 P1). |
| `.github/workflows/deploy-staging.yml` | push main → test gate → build → push `:staging` + `:sha` → POST deploy webhook. |

## Verified locally (2026-07-04)

- `docker build backend` → success; all ML wheels resolved (prophet 1.1.6,
  xgboost 2.1.4, ortools 9.15, scikit-learn 1.8, pandas, numpy).
- Container boot in memory mode → Nest starts, Docker health = `healthy`.
- `GET /health` → 200, body `persistence: in_memory`.
- `python3 -c "import prophet, xgboost, sklearn, ortools, pandas, numpy"` → ok
  inside the image.

## GitHub secrets to set (repo → Settings → Secrets → Actions)

| Secret | Value | Needed for |
|---|---|---|
| `GITHUB_TOKEN` | auto-provided | GHCR push (workflow sets `packages: write`) |
| `STAGING_DEPLOY_WEBHOOK` | the per-app deploy webhook URL from Dokploy/Coolify | remote redeploy (workflow no-ops gracefully if unset — image still pushes) |

No cloud service-account keys, no SSH keys in CI. If you prefer SSH-based
deploys instead of the webhook, replace the last workflow step with an
`appleboy/ssh-action` running `docker compose pull && up -d` — but the webhook
is the PaaS-native path.

## One-time VPS + PaaS setup

1. **Provision the VPS** — 8 GB Singapore box recommended (RAM headroom for the
   ML container; see the cost docs). Ubuntu 22.04/24.04 LTS. Lock it down:
   SSH keys only, `ufw` allowing 22/80/443, automatic security updates.
2. **Install the PaaS** — Coolify (`curl … | bash`, more mature/beginner docs)
   or Dokploy (leaner, ~0.4 GB less idle RAM). Either is free self-hosted.
3. **Registry credentials** — the repo is private, so add GHCR pull creds in
   the PaaS: username = your GitHub user, password = a GitHub PAT with
   `read:packages`. (Public repo → skip.)
4. **Create the backend app** as a **Docker Image** resource pointing at
   `ghcr.io/<owner>/renier-express-backend:staging`. Set env vars from
   `.env.staging.example` (hub coords; leave `USE_IN_MEMORY_STORE` unset for
   now). Expose container port 3000; attach a staging subdomain → Traefik mints
   HTTPS.
5. **Copy the app's deploy webhook URL** → GitHub secret `STAGING_DEPLOY_WEBHOOK`.
6. **Postgres** — create a Postgres 15 resource in the PaaS now (or use the
   compose service). It sits idle until the app moves to postgres mode.
7. **Point the mobile staging flavor** at the staging subdomain
   (`--dart-define=API_BASE_URL=https://staging.<domain>`; doc 06 §2).

## Persistence status — the one sequencing caveat

The backend currently ships `memory` and `supabase` modes only
(`resolvePersistenceMode` → env `USE_IN_MEMORY_STORE`, default memory). **This
staging pipeline runs in memory mode**, which resets data on every redeploy.
That is the correct *first* milestone: it proves build → deploy → serve without
blocking on the DB migration.

Real persistence is gated on the **Postgres repository family** (masterplan
doc 02 §1 — 16 `*.repository.postgres.ts` + a `PostgresModule` +
extending `PersistenceMode` to a `'postgres'` tri-state, plus a
`system-config.repository.postgres.ts` so the bootstrap in
`store/system-config-bootstrap.service.ts` persists AI flags/forecast). When
that lands: uncomment `USE_IN_MEMORY_STORE=false` + `DATABASE_URL` in
`.env.staging`, redeploy, run migrations against the compose's postgres.

## Promoting to production later

Clone `deploy-staging.yml` → `deploy-prod.yml`, trigger on tag `v*` with a
required-reviewer GitHub environment, retag the tested `:sha` image to
`:prod` (don't rebuild), and point a second PaaS app (or second VPS) at it.
Same webhook mechanism. Backups: Coolify/Dokploy scheduled `pg_dump` → S3
(Cloudflare R2 free tier) — see the VPS cost discussion.

## First-run checklist

- [ ] VPS provisioned + hardened; PaaS installed
- [ ] GHCR pull creds added to the PaaS (private repo)
- [ ] Backend app created as Docker Image `:staging`, port 3000, HTTPS subdomain
- [ ] `STAGING_DEPLOY_WEBHOOK` + (GHCR handled by `GITHUB_TOKEN`) set in GitHub
- [ ] Push to `main` → Actions green → PaaS shows new deploy → `https://staging.<domain>/health` returns 200
- [ ] Mobile staging flavor points at the subdomain
