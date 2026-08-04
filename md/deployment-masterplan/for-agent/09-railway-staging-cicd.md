# 09 — Railway Staging CI/CD

The Railway path: managed PaaS (no VPS/OS/PaaS install, managed Postgres with
backups), and the target named in the original architecture document (Ch 3.5). Uses the **same
verified `backend/Dockerfile`**. This doc leads with the **CLI-controlled**
pipeline (explicit test→deploy gate); the native auto-deploy alternative is in
§ Option B.

> Verified against Railway docs (docs.railway.com) 2026-07-04:
> CLI auth/tokens, `railway up` flags, config-as-code schema, monorepo Root
> Directory. Notable: **`railway up --ci` no longer exists** (use plain
> `railway up`); **`numReplicas` moved under `deploy.multiRegionConfig`**;
> **the Railway config file does not follow Root Directory** (native path must
> point at the absolute `backend/railway.json`).

## Architecture (Option A — CLI, chosen)

```
 git push main ──► GitHub Actions (deploy-staging-railway.yml)
   (backend/**)         │
                        ├─ test gate: tsc --noEmit + jest --ci      (GH runner)
                        └─ if green ─► railway up  (from backend/)   (Railway builds
                                        RAILWAY_TOKEN=staging          the Dockerfile,
                                                                       health-checks /health)
     Railway project → staging environment:
       • renier-api (this backend)   • Postgres (managed, backups)
```

`railway up` runs from `backend/`, so it uploads `backend/` as the build
context (matches the Dockerfile's relative `COPY`s) and `backend/railway.json`
sits at the upload root where Railway reads it — this **sidesteps the
Root-Directory config-file caveat** entirely.

## Files in the repo

| Path | Role |
|---|---|
| `backend/railway.json` | Config as code: `build.builder=DOCKERFILE`, `dockerfilePath=Dockerfile`, `deploy.healthcheckPath=/health` (Railway only promotes a healthy deploy), `healthcheckTimeout=300`, `restartPolicyType=ON_FAILURE`. |
| `.github/workflows/deploy-staging-railway.yml` | push main → test → `railway up --service renier-api`. |
| `.github/workflows/ci.yml` | (shared) PR/main quality gate. |
| `backend/Dockerfile`, `.dockerignore` | (shared, **verified** — builds, boots, health `healthy`, ML libs import). |

> Enable **either** this workflow **or** `deploy-staging.yml` (VPS), not both.

## One-time setup (Option A)

### 1. Install + authenticate the CLI (locally, to bootstrap)
```bash
npm i -g @railway/cli        # or: curl -fsSL agents.railway.com | sh
railway login                # browser; use --browserless over SSH
```

### 2. Create the project + service
Dashboard → **New Project → Empty Project** (no GitHub link → no auto-deploy to
fight the workflow). Then **+ New → Empty Service**, rename it **`renier-api`**
(must match the workflow's `--service`).

### 3. Add Postgres
Project → **+ New → Database → PostgreSQL**. Railway exposes `DATABASE_URL` as a
service variable. It's unused until the app leaves memory mode (doc 02 §1);
provisioned now so the flip is config-only.

### 4. Region + environment
- Service → **Settings → Region → Singapore** (Southeast Asia) for PH latency.
- Top bar → environment switcher → **New Environment → `staging`**. Put
  `renier-api` + Postgres in it.

### 5. Environment variables (staging → renier-api → Variables)

Full postgres mode is now implemented (the Supabase→Postgres/JWT/R2 migration
landed). Set:
```
# PORT is injected by Railway automatically — do NOT set it.
PERSISTENCE_MODE=postgres
DATABASE_URL=${{ Postgres.DATABASE_URL }}    # reference the Postgres service var
JWT_SECRET=<64+ random chars>                # self-hosted auth signing key
# Object storage (Cloudflare R2 — POD photos, signatures, avatars, DCPH IDs)
S3_ENDPOINT=https://<accountid>.r2.cloudflarestorage.com
S3_BUCKET=renier-staging
S3_ACCESS_KEY_ID=<r2 access key>
S3_SECRET_ACCESS_KEY=<r2 secret>
S3_REGION=auto
# Hub coordinates
HUB_BULACAN_LAT=14.7946
HUB_BULACAN_LNG=120.8799
HUB_MAKATI_LAT=14.5547
HUB_MAKATI_LNG=121.0244
```

To stay on the memory-mode milestone instead, simply omit `PERSISTENCE_MODE`
(data resets per deploy). `USE_IN_MEMORY_STORE=false` still selects legacy
supabase mode if ever needed.

### 5a. Migrate + seed the database (once, after Postgres is attached)
```bash
railway run --service renier-api npm run db:migrate   # applies db/migrations/*.sql
railway run --service renier-api npm run db:seed       # admin/rider/member with bcrypt logins
```
Seed logins: `admin@renierexpress.local / admin123`, `rider@…/rider123`,
`member@…/member123`. Re-runnable (idempotent).

### 5b. Cloudflare R2 (one time)
Cloudflare dashboard → R2 → Create bucket `renier-staging` → R2 → Manage API
Tokens → create a token scoped to that bucket → copy the **Access Key ID**,
**Secret**, and the account **S3 endpoint** into the vars above. Free tier
(10 GB + free egress) covers a pilot.

### 6. Staging project token → GitHub secret
Project → **Settings → Tokens → New Token**, **scoped to the `staging`
environment**. Copy into GitHub → repo **Settings → Secrets and variables →
Actions → New secret** named **`RAILWAY_STAGING_TOKEN`**.
(`RAILWAY_TOKEN` = project-level/deploys; `RAILWAY_API_TOKEN` = account-level —
we use the project token.)

### 7. First deploy + domain
- Bootstrap once locally to confirm: `cd backend && RAILWAY_TOKEN=<token> railway up --service renier-api`.
- Service → **Settings → Networking → Generate Domain** → `…up.railway.app`.
- Thereafter, pushes to `main` deploy via the workflow.

### 8. Guardrail
Project → **Settings → Usage → set a hard limit** (e.g. $30) so metered billing
can't run away.

### 9. Mobile
Point the staging flavor at the domain:
`--dart-define=API_BASE_URL=https://<domain>` (doc 06 §2).

## GitHub secret

| Secret | Value |
|---|---|
| `RAILWAY_STAGING_TOKEN` | staging-scoped Railway **project token** (step 6) |

## Persistence (postgres mode — implemented)

The Supabase→Postgres migration is done: 16 `*.repository.postgres.ts` +
`PgService`/`PostgresModule`, `PERSISTENCE_MODE=postgres` tri-state, consolidated
`db/migrations/0001_baseline.sql` + runner, self-hosted **JWT + bcrypt** auth
(`password_hash` column; no Supabase Auth), and **S3/R2** object storage. Set
the §5 vars, run §5a migrate+seed, deploy. Data persists across deploys.

Realtime: the mobile app degrades gracefully to polling when Supabase isn't
configured (already shipped), so live screens work without instant updates. The
Socket.IO replacement (doc 02 §7) remains a later enhancement, not a blocker.

## Option B — Railway-native auto-deploy (fewer parts, softer gate)

1. New Project → **Deploy from GitHub repo** → select `renier-express`.
2. Service → Settings → **Root Directory = `backend`**.
3. **Config file caveat:** the config file does *not* follow Root Directory —
   set the service's config path to the absolute **`backend/railway.json`**.
4. Add `build.watchPatterns` (in railway.json) if you want pushes that only
   touch mobile/docs to skip a rebuild.
5. Railway auto-builds + deploys on push to the environment's branch. The test
   gate is **branch protection requiring the `ci.yml` check** before merge —
   softer than Option A (a direct push to `main` would deploy untested).
6. If you use Option B, delete `deploy-staging-railway.yml` (no double deploys).

Trade-off (per the control discussion): Option A guarantees test-before-deploy
in code + a per-deploy Actions audit trail, at the cost of a token and keeping
auto-deploy off. Option B is lower-touch but its gate depends on branch
protection. Runtime/build debugging (logs, healthcheck, metrics) lives in the
Railway dashboard either way.

## Promote to production later

`production` environment already exists; add a `prod`-scoped token, clone the
workflow to trigger on tag `v*` behind a required-reviewer GitHub environment,
reference the prod Postgres. Railway keeps deploy history → one-click rollback.
