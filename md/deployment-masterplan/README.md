# Renier Express — Public Launch Masterplan

**Date:** 2026-07-04
**Goal:** Take Renier Express from its current Supabase-backed implementation to a
publicly available product: backend on a cloud-native platform, Android app on
the Google Play Store.

**Platform verdict:** **Google Cloud Platform (GCP)** — Cloud Run + Cloud SQL +
Cloud Storage + Firebase (Auth + FCM). The full comparison against AWS and
Azure is in each doc set.

---

## How these documents are organized

| Folder | Audience | Style |
|---|---|---|
| [`for-you/`](for-you/) | You — the project owner, no cloud experience assumed | Plain language, checklists, costs, what to click |
| [`for-agent/`](for-agent/) | A coding agent (Claude Code or similar) executing the migration | Technical spec: exact files, commands, schemas, pipelines |

### Reading order — for you

1. [01-start-here.md](for-you/01-start-here.md) — the big picture and the words you'll keep hearing
2. [02-choosing-the-cloud.md](for-you/02-choosing-the-cloud.md) — AWS vs Azure vs Google Cloud, and why Google wins for you
3. [03-accounts-and-costs.md](for-you/03-accounts-and-costs.md) — what to sign up for and what it costs
4. [04-the-roadmap.md](for-you/04-the-roadmap.md) — the four phases from today to public launch
5. [05-play-store-guide.md](for-you/05-play-store-guide.md) — publishing on Google Play, step by step
6. [06-running-your-app.md](for-you/06-running-your-app.md) — life after launch: dashboards, bills, emergencies

### Execution order — for the agent

0. [00-mission-brief.md](for-agent/00-mission-brief.md) — context, constraints, decision record, execution order
1. [01-target-architecture.md](for-agent/01-target-architecture.md) — the target GCP architecture
2. [02-supabase-exit-migration.md](for-agent/02-supabase-exit-migration.md) — replacing Supabase (DB, auth, storage, realtime)
3. [03-gcp-infrastructure.md](for-agent/03-gcp-infrastructure.md) — projects, Cloud SQL, GCS, secrets, IAM
4. [04-containerization-and-cicd.md](for-agent/04-containerization-and-cicd.md) — Dockerfile, GitHub Actions, deploys
5. [05-backend-production-hardening.md](for-agent/05-backend-production-hardening.md) — codebase-specific hardening backlog
6. [06-android-release-pipeline.md](for-agent/06-android-release-pipeline.md) — signing, AAB, Play tracks, store listing
7. [07-cutover-runbook-and-ops.md](for-agent/07-cutover-runbook-and-ops.md) — data migration, go-live, monitoring, rollback
8. [08-vps-staging-cicd.md](for-agent/08-vps-staging-cicd.md) — **VPS alternative** (Dokploy/Coolify): built & verified staging CI/CD, replaces docs 03–04 if you self-host instead of GCP
9. [09-railway-staging-cicd.md](for-agent/09-railway-staging-cicd.md) — **Railway alternative** (managed PaaS, matches paper Ch 3.5): `railway.json` + test-gated CLI deploy, or native auto-deploy

---

## Decisions already made (both sets assume these)

- **Cloud:** Google Cloud, region `asia-southeast1` (Singapore — closest to PH; no provider has a Philippine region).
- **Compute:** Cloud Run (scale-to-zero containers) running the existing NestJS + Python image.
- **Database:** Cloud SQL for PostgreSQL (direct replacement — Supabase *is* Postgres underneath).
- **Auth:** Firebase Authentication (drop-in for Supabase Auth; existing users migrate with their passwords).
- **Files:** Google Cloud Storage (replaces Supabase Storage buckets; backend-only change).
- **Realtime:** Socket.IO gateway in the existing NestJS backend (replaces Supabase realtime channels).
- **Push:** Firebase Cloud Messaging — already integrated, nothing moves.
- **Distribution:** Google Play, closed testing first (12 testers × 14 days is mandatory for new personal accounts), then production with staged rollout.
