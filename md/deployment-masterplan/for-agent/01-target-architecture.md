# 01 — Target Architecture (GCP)

## Topology (per environment; staging and prod are identical shapes)

```
                            ┌────────────────────────────── GCP project ─┐
 Flutter app (Android)      │                                            │
 ┌─────────────────┐  HTTPS │  ┌─────────────── Cloud Run ────────────┐  │
 │ REST via        │───────►│  │ renier-api (1 container)             │  │
 │ api_client.dart │        │  │  • NestJS 11 (REST, port $PORT)      │  │
 │                 │  WSS   │  │  • Socket.IO gateway (same process)  │  │
 │ socket.io client│───────►│  │  • Python 3.11 subprocesses          │  │
 │ (replaces       │        │  │    (DBSCAN/VRP/Prophet/XGBoost)      │  │
 │  supabase_flutter)       │  └───┬────────────┬───────────┬─────────┘  │
 │                 │        │      │ unix socket│           │            │
 │ firebase_       │        │  ┌───▼──────┐ ┌───▼───────┐ ┌─▼─────────┐  │
 │ messaging (FCM) │◄───────│  │ Cloud SQL│ │    GCS    │ │  Secret   │  │
 └─────────────────┘        │  │ Postgres │ │  bucket   │ │  Manager  │  │
        ▲                   │  │ 15+      │ │ (uploads, │ └───────────┘  │
        │ push              │  └──────────┘ │ ml-models)│                │
 ┌──────┴──────────┐        │               └───────────┘                │
 │ Firebase project│        │  Cloud Logging / Monitoring / Uptime check │
 │  • Auth         │◄──────►│  Artifact Registry (docker images)         │
 │  • FCM          │        │  (optional) Cloud Scheduler → /internal/*  │
 └─────────────────┘        └────────────────────────────────────────────┘
```

## Service inventory

| Component | Product | Config |
|---|---|---|
| API + WS | Cloud Run service `renier-api` | 1 vCPU / 2 GiB (Prophet/XGBoost need RAM), concurrency 40, min 0 / max 3 (staging), min 0–1 / max 5 (prod), timeout 3600s (WS), session affinity ON, gen2 exec env |
| DB | Cloud SQL Postgres 15 Enterprise | staging `db-f1-micro` (stop when idle); prod `db-g1-small` 10 GB SSD, auto-storage-increase, PITR + daily backups, private-ish via connector (no public authorized networks) |
| Objects | GCS bucket `renier-uploads-<env>` | uniform access, not public; prefixes `pod-photos/ signatures/ pickup-photos/ item-photos/ dcph-ids/ avatars/` (mirror bucket ids in `backend/supabase/storage.sql` — **VERIFY** exact list); lifecycle: none initially |
| ML artifacts | GCS bucket `renier-ml-<env>` | `models/prophet_model.pkl`, `models/xgboost_model.pkl` |
| Auth | Firebase Auth (email/password) | same users/UIDs migrated from Supabase (doc 02 §3) |
| Push | FCM | unchanged; firebase-admin creds become ADC (doc 02 §5) |
| Images | Artifact Registry `asia-southeast1-docker.pkg.dev/<proj>/renier/api` | |
| Secrets | Secret Manager | `DATABASE_URL`, `MAPS_*` if server-side, `PLAY_*` none (CI-side) |

## Backend runtime contract

- Listens on `process.env.PORT` (**VERIFY** `backend/src/main.ts`; Cloud Run
  injects PORT, default 8080).
- Health: add `GET /healthz` (no auth) → `{status:'ok', db:'ok'}` with a
  cheap `SELECT 1`; wire as Cloud Run startup/liveness probe + uptime check.
- Stateless except in-process caches (GPS active-check cache, repo read cache
  on mobile). All durable state in Cloud SQL/GCS. In-memory mode
  (`PERSISTENCE_MODE=memory`) remains dev/test-only — **never** on Cloud Run.
- Python subprocesses run inside the same container (`python3` on PATH,
  scripts at `<workdir>/python/`). `ai.service.ts` resolves
  `join(process.cwd(), 'python', script)` — ensure WORKDIR + copied `python/`
  preserve this layout, and models dir logic is replaced by GCS download
  (doc 02 §6).

## Environment variables (Cloud Run service — target state)

```
NODE_ENV=production
PERSISTENCE_MODE=postgres
DATABASE_URL=postgres://renier_api:<pw>@localhost/renier?host=/cloudsql/<proj>:asia-southeast1:renier-sql   (from Secret Manager)
GCS_UPLOADS_BUCKET=renier-uploads-<env>
GCS_ML_BUCKET=renier-ml-<env>
FIREBASE_PROJECT_ID=<firebase proj id>
FIREBASE_WEB_API_KEY=<identity toolkit browser key>        (Secret Manager)
GOOGLE_APPLICATION_CREDENTIALS → NOT SET (use ADC via service account)
HUB_BULACAN_LAT/LNG, HUB_MAKATI_LAT/LNG                    (existing, keep)
ALLOWED_ORIGINS=<none needed for mobile; set if web added>
```

Supabase vars (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, …) are deleted at
cutover; `SupabaseModule` stays compilable until doc 02 removes it.

## Mobile runtime contract

- `--dart-define=API_BASE_URL=https://<cloud-run-url>` per flavor — **VERIFY**
  how `api_client.dart`/`network_discovery.dart` resolve the base URL today
  (LAN discovery for dev must remain, but release builds must pin the define).
- `--dart-define=WS_BASE_URL=...` for the socket.io client (same host).
- Remove `supabase_flutter`; add `socket_io_client`. Keep `firebase_messaging`,
  `google-services.json` per env (staging + prod Firebase apps).

## Realtime design (D7)

Server: `RealtimeGateway` (`@WebSocketGateway({ path:'/ws', cors:false })`),
handshake authenticated with the Firebase ID token (same guard logic as REST).
Emit coarse invalidation events the app already understands conceptually —
`orders_changed`, `batches_changed`, `stops_changed`, `notifications_changed`
(+ payload `{ids?}` optional). Producers: hook the emit into
`StatusService.applyUpdate`, `NotificationService.notify`, batch/stop mutation
paths (grep call sites during implementation). Client:
`realtime_providers.dart` swaps `supabase.channel('public:<table>')` for
socket events with the same provider API so consuming screens don't change.
Existing polling remains as degradation path. Scale note: Socket.IO across >1
instance needs the Redis adapter + Memorystore — **defer**; cap WS-serving
instances via session affinity + low max-instances until needed.

## Security model

- All authZ in NestJS guards (`AuthGuard`, `RolesGuard`) — unchanged. RLS from
  Supabase is dropped (backend used the service-role key anyway, so no
  effective control is lost; the DB user is app-only, no public exposure).
- Cloud SQL: no public IP auth networks; access only via Cloud SQL connector
  from the Cloud Run service account.
- Service accounts: `run-api@` (roles: `cloudsql.client`,
  `secretmanager.secretAccessor`, `storage.objectAdmin` on the two buckets,
  `firebase auth admin` via `firebaseauth.admin`), `deploy@` for CI (doc 04).
- Signed URLs: V4, TTL ≤ 1h — matches existing signed-URL semantics in
  `UploadService`.
