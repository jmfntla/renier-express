# 07 — Cutover Runbook & Operations

## §1 Pre-cutover gates

- [ ] G1: full end-to-end flow green on staging with `PERSISTENCE_MODE=postgres`,
      Supabase env absent from the staging service (register → admin approve →
      book → generate batches → assign → rider run incl. intraday →
      POD w/ photo+signature → rating → notifications → live GPS at OFD →
      offline cache banner when airplane-moded).
- [ ] E2E suite (`e2e/`, `flows/` — **VERIFY** how they target a base URL) run
      against staging; sandbox seed/purge scripts ported off supabase-js.
- [ ] Load sanity: `hey -z 60s -c 20` against `/healthz` + one authed list
      endpoint; zero 5xx; p95 < 500ms warm.
- [ ] Backup/restore drill on staging Cloud SQL (take backup → restore to
      fresh instance → row counts match).
- [ ] Monitoring alerts fire (kill the service once on purpose).

## §2 What actually cuts over

The user base is a closed community currently on a pre-production dev setup. The
realistic cutover is **small-N data migration + coordinated switch**, not a
zero-downtime dance. Announce a maintenance window (e.g. Sunday 22:00 PH, low
delivery activity).

## §3 Cutover sequence (prod)

```
T-7d   Prod project fully provisioned (doc 03), prod Firebase apps live,
       closed-test AAB already pointing at prod URL (testers ARE prod users)
T-1d   Freeze Supabase writes for migration rehearsal; run §4 scripts against
       a scratch DB; verify counts; discard
T-0    1. Announce freeze in DCPH chat (bookings pause ~1h)
       2. Final pg_dump from Supabase → restore into prod Cloud SQL (doc 02 §2)
       3. Storage object migration script (doc 02 §4) — delta run
       4. Auth import script (doc 02 §3.1) — idempotent, uid-preserving
       5. Seed/verify: admin login, one member login (migrated password!),
          rider login, one signed URL renders an old POD photo
       6. Cloud Run already deployed with prod image (traffic was 0 users);
          flip the mobile release channel: closed-test build vX.Y.Z already
          targets prod URL — users just update via Play
       7. Smoke: create booking → batch → assign → status → notification
T+2h   Watch dashboards; error budget = zero 5xx sustained
T+2wk  Final Supabase export archived → pause/delete Supabase project
```

Note: because testers install from Play and the app pins the prod URL at
build time, "cutover" for users = installing the closed-test build. There is
no DNS/traffic switching. If old sideloaded APKs pointing at Supabase-era
backends exist, they die naturally — comms in the group chat.

## §4 Rollback plans (per layer)

| Layer | Rollback |
|---|---|
| Cloud Run bad deploy | `gcloud run services update-traffic renier-api --to-revisions=<prev>=100` (< 1 min) |
| Bad migration | Restore Cloud SQL PITR to pre-migration timestamp (PITR enabled in doc 03 §3); redeploy previous revision (schema discipline in doc 04 §5 keeps them compatible) |
| Bad app release | Play staged rollout: halt; users on previous version unaffected. Never raise `minSdk`/break API compat within a staged rollout |
| Catastrophic (abandon GCP cutover) | Supabase project still paused, not deleted, for 2 weeks — reactivate, ship an internal-track build pointing back. After the 2-week archive point this option expires |

## §5 Incident quick-reference (agent-facing)

1. `gcloud run services logs read renier-api --project=$P --region=$REGION --limit=100`
   or Logs Explorer `severity>=ERROR resource.labels.service_name="renier-api"`.
2. 5xx spike + `ECONNREFUSED /cloudsql` → Cloud SQL down/patching or
   activation-policy NEVER (staging habit leaking to prod).
3. `too many connections` → pool max (5) × instance count exceeded tier budget
   → cap max-instances or raise tier.
4. Cold-start latency complaints → `--min-instances=1` on prod (₱ decision —
   ask owner).
5. Python/ML failures are non-fatal by design (`ai.service.ts` falls back to
   rule-based; route optimizer has JS fallback) — check logs for
   `XGBoost ETA failed` / `Prophet forecast refresh failed`, verify GCS model
   artifacts exist, re-run retrain.
6. WS flakiness → clients fall back to polling by design; check session
   affinity + instance churn before suspecting the gateway.

## §6 Recurring ops (calendar these)

| Cadence | Task |
|---|---|
| Weekly | Play vitals (crash-free > 99%), error-log review, billing check, `npm audit`/Dependabot triage |
| Weekly (during ML ramp) | Owner-triggered `POST /admin/ai/retrain` per the paper's manual weekly schedule; verify MAPE/MAE in `/admin/ai/status` |
| Monthly | Restore-drill (staging), dependency minor bumps, review Cloud SQL storage growth |
| Quarterly | **Prod restore drill**, key rotation (Play SA JSON, DB password), review IAM for drift |
| Every Aug | Target-API bump (36 → 37…), Flutter/AGP upgrade window |

## §7 Deliverables checklist for this whole masterplan

- [ ] `infra/gcp/*.sh` provisioning scripts (docs 03) committed
- [ ] `backend/Dockerfile` + `.dockerignore` (doc 04 §1)
- [ ] `backend/db/migrations/001_baseline.sql` + node-pg-migrate wiring (doc 02 §1)
- [ ] 16 × `*.repository.postgres.ts` + `PostgresModule` + mode switch (doc 02 §1.2)
- [ ] Firebase auth swap + `/auth/refresh` + user-import script (doc 02 §3)
- [ ] GCS `UploadService` + storage migration script (doc 02 §4)
- [ ] `MlArtifactStore` GCS persistence (doc 02 §6)
- [ ] `RealtimeGateway` + mobile socket client + `supabase_flutter` removal (doc 02 §7)
- [ ] CI (`ci.yml`) + staging deploy + prod deploy + android release workflows (docs 04, 06)
- [ ] P0 hardening items 1–7 (doc 05)
- [ ] `/healthz`, uptime check, alerts, budgets (docs 01, 03 §8)
- [ ] Privacy policy page + Data Safety mapping + reviewer accounts (doc 06 §7)
- [ ] Cutover executed per §3; Supabase archived; §8 deletion checklist of doc 02 done
