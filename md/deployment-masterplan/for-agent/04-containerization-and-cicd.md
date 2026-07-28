# 04 — Containerization & CI/CD

## §1 Dockerfile (`backend/Dockerfile`)

The image must carry Node (Nest 11 → Node 20+; use 22 LTS) **and** Python 3.11
with the ML stack (`ai.service.ts`/`route.service.ts` shell out via
`execFileSync('python3', [join(process.cwd(),'python',…)])`). Debian bookworm
ships Python 3.11 — matches the paper's spec exactly.

```dockerfile
# ---- build stage ----
FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY backend/package*.json ./
RUN npm ci
COPY backend/tsconfig*.json backend/nest-cli.json ./
COPY backend/src ./src
RUN npm run build && npm prune --omit=dev

# ---- python deps stage ----
FROM python:3.11-slim-bookworm AS pydeps
COPY backend/python/requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir --prefix=/pyroot -r /tmp/requirements.txt

# ---- runtime ----
FROM node:22-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 python3-distutils libgomp1 && rm -rf /var/lib/apt/lists/*
# libgomp1: OpenMP runtime for xgboost/ortools wheels
COPY --from=pydeps /pyroot /usr/local
ENV PYTHONPATH=/usr/local/lib/python3.11/site-packages
WORKDIR /app
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY backend/python ./python
ENV NODE_ENV=production
EXPOSE 8080
CMD ["node", "dist/main"]
```

Verification gates for this file:
- **VERIFY** `process.cwd()` at runtime is `/app` so `python/` resolves; if
  `nest build` output nests differently (`dist/main.js` vs `dist/src/main.js`),
  fix CMD accordingly.
- Debian's `python3` = 3.11 on bookworm; wheels from the pydeps stage are
  cp311 — ABI matches. If prophet/cmdstan gives wheel trouble, fall back to a
  single-stage `python:3.11-slim` base + NodeSource Node 22 install.
- Image will be large (~2–3 GB, prophet/ortools) — fine for Cloud Run/AR.
- Local smoke: `docker build`, run with `PERSISTENCE_MODE=memory`, hit
  `/healthz`, then `POST /admin/ai/retrain` with seeded data to prove the
  Python path works inside the container.

`.dockerignore`: `node_modules`, `dist`, `tmp`, `python/__pycache__`,
`python/models`, `.env*`.

## §2 CI — quality gates (`.github/workflows/ci.yml`)

On every PR + push to `main`:

```yaml
jobs:
  backend:
    runs-on: ubuntu-latest
    defaults: { run: { working-directory: backend } }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 22, cache: npm, cache-dependency-path: backend/package-lock.json }
      - run: npm ci
      - run: npx tsc --noEmit
      - run: npx jest --ci
  backend-pg-integration:            # doc 02 §1.2 integration specs
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:15
        env: { POSTGRES_PASSWORD: test, POSTGRES_DB: renier_test }
        ports: ['5432:5432']
        options: >-
          --health-cmd "pg_isready" --health-interval 5s --health-retries 10
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 22, cache: npm, cache-dependency-path: backend/package-lock.json }
      - run: npm ci && npm run db:migrate && npx jest --ci --testPathPattern=postgres
        working-directory: backend
        env: { DATABASE_URL_TEST: 'postgres://postgres:test@localhost:5432/renier_test' }
  mobile:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      - run: flutter pub get && flutter analyze
        working-directory: mobile
      # `flutter test` once the 3 known-broken SessionNotifier test files are fixed (doc 05 P1)
```

Current baseline to protect: 20 suites / 95 tests, `tsc --noEmit` clean.

## §3 CD — staging auto-deploy (`.github/workflows/deploy-staging.yml`)

Trigger: push to `main` (after CI). Uses WIF from doc 03 §2.

```yaml
permissions: { contents: read, id-token: write }
env:
  PROJECT: renier-express-staging
  REGION: asia-southeast1
  IMAGE: asia-southeast1-docker.pkg.dev/renier-express-staging/renier/api
jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - uses: actions/checkout@v4
      - uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: projects/<NUM>/locations/global/workloadIdentityPools/github/providers/github-oidc
          service_account: gh-deploy@renier-express-staging.iam.gserviceaccount.com
      - uses: google-github-actions/setup-gcloud@v2
      - run: gcloud auth configure-docker $REGION-docker.pkg.dev -q
      - run: docker build -f backend/Dockerfile -t $IMAGE:${{ github.sha }} .
      - run: docker push $IMAGE:${{ github.sha }}
      - name: Run DB migrations
        run: |
          curl -sLo cloud-sql-proxy https://storage.googleapis.com/cloud-sql-connectors/cloud-sql-proxy/v2.14.0/cloud-sql-proxy.linux.amd64 && chmod +x cloud-sql-proxy
          ./cloud-sql-proxy $PROJECT:$REGION:renier-sql --port 5432 &
          sleep 5
          (cd backend && npm ci && DATABASE_URL="$STAGING_MIGRATE_URL" npm run db:migrate)
        env: { STAGING_MIGRATE_URL: ${{ secrets.STAGING_MIGRATE_URL }} }   # tcp-form URL via proxy
      - run: |
          gcloud run deploy renier-api --project=$PROJECT --region=$REGION \
            --image=$IMAGE:${{ github.sha }} --quiet
      - name: Smoke test
        run: |
          URL=$(gcloud run services describe renier-api --project=$PROJECT --region=$REGION --format='value(status.url)')
          curl -fsS $URL/healthz
```

## §4 CD — production (`deploy-prod.yml`)

Trigger: git tag `v*` **and** GitHub environment `production` with required
reviewer (the owner clicks approve). Steps identical with prod project vars,
plus: image is **retagged from the staging digest** (deploy what was tested,
don't rebuild), and post-deploy smoke + a canary window note:

```yaml
- run: |
    gcloud container images add-tag $STG_IMAGE@$DIGEST $PROD_IMAGE:${GITHUB_REF_NAME} -q
```

Rollback = `gcloud run services update-traffic renier-api
--to-revisions=<prev-revision>=100` (documented in doc 07 §5; Cloud Run keeps
revisions immutable — instant rollback, no rebuild).

## §5 Release conventions

- `main` = always deployable to staging; staging is continuously current.
- Prod releases: annotated tags `vX.Y.Z`; CHANGELOG entry; the tag that built
  mobile `versionName` should match the backend tag deployed (single version
  train while the API has no versioning — add `/v1` prefix only if/when a web
  client appears).
- DB migrations are backward-compatible with the previous app revision
  (expand→migrate→contract discipline) so rollback never fights the schema.
