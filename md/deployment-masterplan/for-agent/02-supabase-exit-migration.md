# 02 — Supabase Exit: Database, Auth, Storage, Realtime, ML artifacts

Five workstreams. Each is independently shippable behind config; the codebase's
dual-mode repository pattern is the lever. Keep `memory` mode fully working —
it drives the 95-test jest suite and local dev.

---

## §1 Database → Cloud SQL (`PERSISTENCE_MODE=postgres`)

### 1.1 Baseline schema
1. Consolidate `backend/supabase/schema.sql` + all 13 `patches/*.sql` into one
   idempotent baseline: `backend/db/migrations/001_baseline.sql`.
   - Strip Supabase-isms: `auth.users` FKs (replace `auth_id uuid references
     auth.users` with plain `uuid` — it now stores the Firebase UID), RLS
     policies (`rls.sql` — drop entirely), `storage.*` DDL, realtime
     publication statements, any `extensions.` schema refs. Keep
     `pgcrypto`/`uuid-ossp` if used for `gen_random_uuid()`.
   - Include `system_config` table (see §1.4).
2. Adopt `node-pg-migrate` (SQL-file mode) — matches the repo's raw-SQL patch
   culture. Scripts: `"db:migrate": "node-pg-migrate -m backend/db/migrations"`.
   Future schema changes = new migration files; retire the
   `supabase/patches/` convention (leave the dir for history).

### 1.2 Postgres repository family
For each of the 16 entities create `*.repository.postgres.ts` implementing the
same abstract class, using a shared `PgService` (thin `pg.Pool` wrapper):

```ts
// backend/src/postgres/pg.service.ts
@Injectable()
export class PgService implements OnModuleDestroy {
  readonly pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 5 });
  query<T extends QueryResultRow>(text: string, params?: unknown[]) { return this.pool.query<T>(text, params); }
  onModuleDestroy() { return this.pool.end(); }
}
```

Port rules:
- Translate each `.supabase.ts` method 1:1 (`.from('orders').select…` →
  parameterized SQL). The row↔entity mappers (`rowToOrder`, `patchToRow`, …)
  are **reusable as-is** — same column names. Lift them into shared files so
  postgres/supabase impls don't duplicate (or copy then delete supabase later).
- Preserve semantics exactly: `getLatest` ordering, `countForDeliveryDate`,
  `pruneOlderThan` keep-latest-per-rider (can become one window-function
  query: `DELETE … WHERE recorded_at < $1 AND id NOT IN (SELECT DISTINCT ON
  (rider_id) id FROM rider_locations ORDER BY rider_id, recorded_at DESC)`).
- Keep `test_run_id` columns + `getCurrentTestRunId()` propagation (e2e/sandbox
  depends on it).
- Drop the missing-column resilience loops (`stripMissingOptionalColumn` in
  `order.repository.supabase.ts`) — with owned migrations the schema is always
  current; fail loudly instead.
- `repositories.module.ts`: extend `resolvePersistenceMode` to
  `'memory' | 'supabase' | 'postgres'`; factories return the postgres impl.
  Inject `PgService` (new `PostgresModule`, global like `SupabaseModule`).
- Tests: repo specs continue to run against memory impls. Add one integration
  spec gated on `DATABASE_URL_TEST` (skipped otherwise) that round-trips each
  postgres repo against a local/CI Postgres (docker `postgres:15` service in CI).

### 1.3 Transactionality (upgrade, not parity)
Supabase repos couldn't share transactions. Where multi-write consistency
matters — `createBooking` (order + 2 stops + history), `acceptInsertion`,
POD submit — optionally add `PgService.withTransaction(fn)` and thread a client
through. P1, not a cutover blocker (current prod behavior is identical).

### 1.4 `system_config` persistence (P0 — do not skip)
`AppStore.get/setSystemConfig` is in-memory. **VERIFY** whether supabase mode
hydrates it (check `2026-06-13-business-settings.sql` + any bootstrap code).
Target: `system_config(key text primary key, value jsonb, updated_at)`;
`AppStore` hydrates on module init in postgres mode and write-through on
`setSystemConfig`. This carries pricing, cutoff, capacity, AI enablement
flags, MAPE/MAE metrics, and the persisted demand forecast across deploys.
Without it every deploy silently reverts to defaults and disables Prophet.

---

## §2 Data migration (Supabase → Cloud SQL)

```bash
# 1. Dump ONLY public schema data from Supabase (connection string from dashboard)
pg_dump "$SUPABASE_DB_URL" --schema=public --no-owner --no-privileges \
  --exclude-table='*_realtime*' -Fc -f renier_public.dump
# 2. Create DB + run baseline migration against Cloud SQL (via cloud-sql-proxy)
# 3. Data-only restore in dependency order
pg_restore --data-only --no-owner --disable-triggers -d "$CLOUDSQL_URL" renier_public.dump
# 4. Row-count + spot checksums per table; sequences: setval() for any serial/identity cols
```

`profiles.auth_id` values are preserved (they become Firebase UIDs in §3, so
no FK rewrites). Storage object *paths* stored in DB columns
(`photo_path`, `signature_path`, `dcph_id_photo_path`, `avatar_path`, …)
remain valid because §4 keeps identical object keys.

---

## §3 Auth → Firebase Authentication (backend-mediated, D5)

### 3.1 User migration (zero password resets)
Supabase stores bcrypt in `auth.users.encrypted_password`; Firebase
`importUsers` accepts BCRYPT:

```ts
// one-off script: backend/scripts/migrate-auth-to-firebase.ts
const rows = await supabasePg.query(
  `select id, email, encrypted_password, email_confirmed_at from auth.users`);
await admin.auth().importUsers(
  rows.map(r => ({
    uid: r.id,                      // KEEP the Supabase UUID as Firebase UID
    email: r.email,
    emailVerified: !!r.email_confirmed_at,
    passwordHash: Buffer.from(r.encrypted_password),
  })),
  { hash: { algorithm: 'BCRYPT' } },
);
```
`profiles.auth_id` therefore needs **no change**. Validate: count imported ==
count in profiles with auth ids; test-login one migrated account.

### 3.2 Backend swap (`auth.service.ts` + guard)
Replace the GoTrue calls with Identity Platform equivalents behind the same
service methods (the controller/mobile contract — `POST /auth/login →
{accessToken, refreshToken, expiresAt, profile}` — does not change):

| Today (supabase-js) | Target |
|---|---|
| `client.auth.signInWithPassword` (L246, L282) | `POST https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$FIREBASE_WEB_API_KEY` → `{idToken, refreshToken, expiresIn}` |
| token verification in `AuthGuard` | `admin.auth().verifyIdToken(token)` → uid → load profile by `auth_id` (keep the in-memory session path for memory mode) |
| refresh (currently unused by mobile) | `POST https://securetoken.googleapis.com/v1/token?key=…` `grant_type=refresh_token` — expose as `POST /auth/refresh`; mobile interceptor consumes it (doc 05 P0-1) |
| `admin.createUser` (L336) | `admin.auth().createUser({uid?, email, password})` |
| `admin.deleteUser` (L359) | `admin.auth().deleteUser(uid)` |
| `resetPasswordForEmail` (L321) | `POST identitytoolkit …accounts:sendOobCode {requestType:'PASSWORD_RESET'}` (keeps no-enumeration behavior: ignore USER_NOT_FOUND) |
| `account.service.ts` change-password/email (verify current password first) | re-auth via `signInWithPassword`, then `admin.auth().updateUser(uid, {password|email})` |

firebase-admin is **already a dependency** (FCM). Initialize once with ADC
(`admin.initializeApp()` — on Cloud Run the service account provides creds;
locally `GOOGLE_APPLICATION_CREDENTIALS`). **VERIFY** how
`fcm.service.ts` initializes today and unify to a single `FirebaseModule`.
Delete `SupabaseModule`/`supabase.service.ts` only after §1–§4 all land.

### 3.3 Mode note
`memory` mode auth (seeded accounts, plaintext compare) stays untouched for
dev/tests. The `supabase` mode code paths are deleted at the end, not mutated.

---

## §4 Storage → GCS

`UploadService` (backend) is the only writer/signer; mobile posts multipart to
`/upload/*` and stores returned object paths. Swap internals:

- `@google-cloud/storage`; bucket `GCS_UPLOADS_BUCKET`; object key =
  `<bucketName-as-prefix>/<existing path>` e.g. `pod-photos/<orderId>/x.jpg`
  (**VERIFY** current path scheme in `upload.service.ts` and keep byte-for-byte
  so DB paths stay valid).
- `createSignedUrl(bucket, path)` → GCS V4 read signed URL, 15–60 min TTL
  (match current TTL).
- Allowed-buckets validation in `upload-image.dto.ts`/`upload.controller.ts`
  becomes allowed-prefixes — same list, incl. `avatars`.
- **Object migration script** `backend/scripts/migrate-storage-to-gcs.ts`:
  list each Supabase bucket via service key → download → upload to
  `gs://renier-uploads-prod/<bucket>/<path>` → verify counts + a sample of
  signed-URL fetches. Idempotent (skip existing).

---

## §5 Push (FCM) — no move, one cleanup

Same Firebase project now hosts Auth; ensure `google-services.json` in
`mobile/android/app/` corresponds to the **staging/prod Firebase apps** you
create (two Android apps in two Firebase projects, applicationId suffix
`.staging` for the staging flavor — doc 06 §2). Backend switches any
key-file-based init to ADC.

---

## §6 ML artifacts → GCS (D8)

`forecast.py`/`estimate.py` persist `models/*.pkl` beside the scripts —
ephemeral on Cloud Run. Minimal-change fix at the TypeScript boundary
(`ai.service.ts`), not in Python:

- After successful `retrain` → upload `backend/python/models/*.pkl` to
  `gs://$GCS_ML_BUCKET/models/`.
- Before any `predict` (and on first use after boot) → if local `models/`
  missing, download from GCS (cache per instance; cheap existence check).
- Wrap as `MlArtifactStore` with local-FS no-op when `GCS_ML_BUCKET` unset
  (dev parity). Also persist `ai_last_retrain_date` etc. via §1.4 so status
  survives deploys.

---

## §7 Realtime → Socket.IO (D7)

Backend:
- `backend/src/modules/realtime/realtime.gateway.ts` — `@WebSocketGateway`
  on path `/ws`; on connection: validate Firebase ID token from
  `handshake.auth.token`, attach profileId/role; disconnect on failure.
- `RealtimeService.emitChanged(topic: 'orders'|'batches'|'stops'|'notifications')`
  — debounce 250ms per topic. Call sites: `StatusService.applyUpdate`,
  `NotificationService.notify`, batch generate/assign/split/merge, stop
  mutations, intraday accept/decline/expiry. (Grep `history.create(` and
  `batches.update(` for the authoritative list at implementation time.)
- Role scoping v1: admins get everything; members/riders get topic pings only
  (they refetch their own data — identical trust model to today's Supabase
  channels, which broadcast table-wide).

Mobile:
- Remove `supabase_flutter` (pubspec + `main.dart` init + any env keys).
- Add `socket_io_client`; rewrite `realtime_providers.dart` to expose the SAME
  provider surface (`ordersChangesProvider`, `batchesChangesProvider`,
  `notificationsChangesProvider`, `stopsChangesProvider` — **VERIFY** names)
  backed by socket events, with auto-reconnect + exponential backoff.
  Safety-net polling stays.

---

## §8 Deletion checklist (last PR of the migration)

- [ ] `backend/src/supabase/**`, all `*.repository.supabase.ts`, supabase branch of `resolvePersistenceMode`
- [ ] `@supabase/supabase-js` from backend package.json; `supabase_flutter` from pubspec
- [ ] Supabase env vars from `.env*`, CI, Cloud Run
- [ ] `docs/` references updated (`RenierExpress_DevEnvironment_Setup`, seed/sandbox scripts — **VERIFY** `backend/scripts/*.ts` for supabase-js usage; port seeds/sandbox to postgres or memory)
- [ ] Export a final Supabase backup, archive offline, then pause/delete the Supabase project (after 2 clean weeks on prod)
