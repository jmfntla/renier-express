# Renier Express — Workflow Implementation Plan

**Date:** 2026-06-13
**Scope:** Everything required to stand up the dev → test → deploy → CI/CD workflow described in
[`DEV-TEST-DEPLOY-WORKFLOW.md`](../workflow/DEV-TEST-DEPLOY-WORKFLOW.md). This is the build order: every task,
who owns it (coding-agent role vs. you), what "done" means, and what it depends on.

> **How to read this:** Tasks are grouped into phases. Each task has an ID, an **owner**
> (an agent role, or **YOU** for human-only setup), a goal, concrete steps, the files/systems it
> touches, explicit **acceptance criteria**, and **depends-on** links. Agent tasks are written so a
> coding agent can pick one up cold and execute it. Human tasks are things only you can do
> (signups, secrets, approvals, physical devices).

---

## 1. Objective & overall definition of done

The workflow is "working" when **all** of the following are true:

1. Every PR automatically runs static checks + unit + API e2e for backend and mobile, and **cannot
   merge** to `main` unless they pass (branch protection).
2. A written **scenario catalog** exists for the critical flows, and each row is backed by a test
   at the correct layer.
3. A Flutter `integration_test/` harness runs the critical happy + sad **user journeys** against a
   reset-between-runs backend.
4. Merging to `main` **automatically** applies DB migrations, deploys the backend to a staging
   host, and distributes a mobile build to testers.
5. A documented, gated promotion path to **production** exists, and all §8 pre-prod security gates
   from the workflow doc are closed (starting with the public reset endpoint).
6. Secrets live only in GitHub/host secret stores — never in the repo.

---

## 2. Roles

### Coding-agent roles (can be run as separate agents/sessions or one engineer wearing hats)

| Role | Codename | Charter | Primary surface |
|---|---|---|---|
| **R1** | **Backend Test & Hardening Engineer** | Backend unit + API e2e tests, test fixtures, security gates (reset endpoint), OpenAPI export | `backend/src/**`, `backend/test/**` |
| **R2** | **Mobile Test Engineer** | `TestKeys` coverage, widget tests, the `integration_test/` harness + journeys | `mobile/test/**`, `mobile/integration_test/**`, `mobile/lib/**` (keys only) |
| **R3** | **DevOps / CI-CD Engineer** | Dockerfile, GitHub Actions pipelines, Supabase migration automation, deploy + distribution wiring | `.github/**`, `backend/Dockerfile`, infra config |
| **R4** | **QA / Scenario Architect** | Authors the scenario catalog docs that R1/R2 turn into tests; owns coverage tracking | `docs/scenarios/**` |
| **R5** | **Backend Reliability Engineer** *(optional, parallel)* | Fixes the correctness gaps the catalog exposes (JWT refresh, supabase-mode parity) | `backend/src/**`, `mobile/lib/services/**` |

> R4 should go slightly ahead of R1/R2 — the catalog is the test spec. R3 runs in parallel from day
> one (CI doesn't depend on the tests existing; it just runs whatever is there).

### Human role

| Role | Codename | Charter |
|---|---|---|
| **YOU** | **Owner / Operator** | All external-account signups, secret generation + storage, hosting provisioning, manual prod approvals, physical-device verification, and any decision an agent shouldn't make unilaterally. |

---

## 3. Conventions (apply to every agent task)

- **Branch naming:** `r1/<task-id>-short-desc`, `r2/...`, etc. One PR per task where practical.
- **Every PR must:** pass local verification (`npm run build && npm test && npm run test:e2e`;
  `flutter analyze && flutter test`) before requesting review.
- **House rule preserved:** any new table/field ships **both** `*.repository.memory.ts` and
  `*.repository.supabase.ts` plus a `backend/supabase/patches/<YYYY-MM-DD>-<name>.sql`.
- **No placeholder-as-done:** shipping a `_showComingSoon`/stub in place of the task's deliverable
  fails acceptance.
- **Tests run in memory mode** (`USE_IN_MEMORY_STORE` unset/default) unless the task is explicitly a
  Supabase-integration test.
- **Secrets never enter the repo.** Agents reference secret *names*; YOU set the values.

---

## 4. Phase 0 — Foundations & decisions (mostly YOU)

These unblock everything else. Do them first.

### T0.1 — Decide the deployment targets — **YOU**
- **Goal:** Lock the three external choices so R3 can wire the right providers.
- **Decisions to make:**
  - Backend host: **Fly.io** (recommended) / Render / Railway / VPS.
  - Mobile distribution: Firebase App Distribution (recommended for internal) + later Google Play.
  - Error monitoring: Sentry (recommended) / none for now.
- **Acceptance:** choices written down; R3's tasks reference them.
- **Depends-on:** —

### T0.2 — Provision Supabase projects (staging + prod) — **YOU**
- **Goal:** Two isolated managed Supabase projects (never share staging/prod).
- **Steps:** create `renier-staging` and `renier-prod` projects; record for each: project URL,
  `anon` key, `service_role` key, DB connection string, and a Supabase **access token** (account
  level) for CLI migrations.
- **Acceptance:** you hold 2 full credential sets; nothing committed.
- **Depends-on:** —

### T0.3 — Create the backend host account + app shells — **YOU**
- **Goal:** An empty app/service on the chosen host for staging (and later prod), plus a deploy token.
- **Steps (Fly.io example):** install flyctl, `fly launch` (no deploy) to create the app, grab a
  `FLY_API_TOKEN`. (Render: create a Web Service from the repo, copy its deploy hook.)
- **Acceptance:** app exists; you hold the deploy token.
- **Depends-on:** T0.1

### T0.4 — Firebase project for FCM + App Distribution — **YOU**
- **Goal:** Push notifications and tester distribution are possible.
- **Steps:** create/confirm the Firebase project; add the Android app (package id); download
  `google-services.json`; create an FCM **server key / service account**; create an App
  Distribution **tester group** and add testers.
- **Acceptance:** `google-services.json` in hand; FCM credential in hand; tester group exists.
- **Depends-on:** —

### T0.5 — Android signing keystore — **YOU**
- **Goal:** Release APKs are signed with a stable key.
- **Steps:** generate an upload keystore (`keytool`); store the keystore file + passwords securely
  (password manager); base64-encode the keystore for GitHub secret storage.
- **Acceptance:** keystore generated, backed up, and ready to add as secrets. **Losing this key is
  unrecoverable for Play** — back it up in two places.
- **Depends-on:** —

### T0.6 — (Optional) Google Play Console + service account — **YOU**
- **Goal:** Automated upload to Play internal track later.
- **Steps:** pay the one-time Play Console fee; create the app listing shell; create a Google Cloud
  service account with Play permissions; download its JSON for `fastlane supply`.
- **Acceptance:** service-account JSON in hand. *(Can be deferred until you want Play tracks.)*
- **Depends-on:** —

### T0.7 — GitHub repo settings baseline — **YOU**
- **Goal:** The repo can enforce checks and hold secrets.
- **Steps:** ensure the repo is on GitHub; create **Environments** `staging` and `production`
  (production with "required reviewers" = you); confirm `.env*` and keystores are gitignored.
- **Acceptance:** environments exist; secrets UI ready; ignore rules verified.
- **Depends-on:** —

---

## 5. Phase 1 — CI safety net (R3 + YOU) — *do this before writing many tests*

Goal: stop regressions immediately by running whatever checks exist on every PR.

### T1.1 — Backend + mobile PR check workflow — **R3**
- **Goal:** `.github/workflows/ci.yml` runs backend (lint/build/test/test:e2e) and mobile
  (format/analyze/test/build apk --debug) on every PR and push to `main`.
- **Steps:** author the workflow per §7.1 of the workflow doc; pin action versions; cache npm + pub.
- **Files:** `.github/workflows/ci.yml`
- **Acceptance:** a trivial PR triggers both jobs; a deliberately broken test fails the job; caching
  works on the second run.
- **Depends-on:** T0.7

### T1.2 — Branch protection on `main` — **YOU**
- **Goal:** PRs can't merge unless CI is green.
- **Steps:** in GitHub branch protection, require the `backend` and `mobile` status checks + at least
  one review; disallow direct pushes to `main`.
- **Acceptance:** a PR with a failing check is un-mergeable.
- **Depends-on:** T1.1

### T1.3 — Fix any currently-failing tests so CI starts green — **R1**
- **Goal:** Baseline is green so future red = a real regression.
- **Steps:** run `npm test` + `npm run test:e2e`; fix or quarantine (with a tracked TODO) any failing
  spec (e.g. historically-flaky DI specs noted in older handoffs); same for `flutter test`.
- **Files:** failing `*.spec.ts` / `*_test.dart`
- **Acceptance:** `ci.yml` is green on `main` with zero skips that hide real breakage.
- **Depends-on:** T1.1

---

## 6. Phase 2 — Security gates & test fixtures (R1)

These make the system safe to deploy and make tests deterministic.

### T2.1 — Gate the public reset endpoint — **R1** 🔴 priority
- **Goal:** `POST /admin/test/reset` cannot run in production and isn't anonymous elsewhere.
- **Steps:** register `TestSupportModule` only when `NODE_ENV !== 'production'` **and** an explicit
  `ENABLE_TEST_SUPPORT=true` flag is set; additionally guard the controller (admin auth or a shared
  test secret header). Document the flag.
- **Files:** `backend/src/app.module.ts`, `backend/src/modules/test-support/**`
- **Acceptance:** with prod env, the route 404s; in test env with the flag, it works; an e2e test
  asserts both.
- **Depends-on:** —

### T2.2 — Deterministic test-fixture helper — **R1**
- **Goal:** One reusable way for tests to reach a known world state.
- **Steps:** a test bootstrap that (a) boots the Nest app in memory mode, (b) calls reset with a
  `testRunId`, (c) optionally seeds a named scenario (e.g. "active delivery", "pending member").
  Expose seed presets reused from the existing `seed:*`/`sandbox` logic.
- **Files:** `backend/test/helpers/**`
- **Acceptance:** two e2e specs using the helper run independently and repeatably (no cross-test bleed).
- **Depends-on:** T2.1

### T2.3 — Export the OpenAPI/Swagger contract in CI — **R1**
- **Goal:** API contract changes are visible and reviewable.
- **Steps:** add a script that boots the app and writes `openapi.json`; have `ci.yml` upload it as an
  artifact (and optionally diff against the committed copy).
- **Files:** `backend/scripts/export-openapi.ts`, `.github/workflows/ci.yml`
- **Acceptance:** every CI run produces `openapi.json`; a changed endpoint shows in the diff.
- **Depends-on:** T1.1

---

## 7. Phase 3 — Scenario catalog (R4) — *the test spec*

### T3.1 — Catalog format + coverage tracker — **R4**
- **Goal:** A consistent, machine-greppable scenario table format and a coverage index.
- **Steps:** create `docs/scenarios/` with a README defining the row template from §4.2 of the
  workflow doc and a status column (`untested` → `unit` → `api` → `journey`).
- **Files:** `docs/scenarios/README.md`, `docs/scenarios/_coverage.md`
- **Acceptance:** template agreed; index renders the per-feature status.
- **Depends-on:** —

### T3.2 — Catalog: auth & onboarding — **R4**
- **Goal:** Every happy/sad row for register → invite → verify → login → session.
- **Coverage must include:** invite valid/expired/reused; DCPH upload missing/oversize; pending →
  verified → suspended transitions; wrong password; **mid-session token expiry**; role-mismatch authz.
- **Files:** `docs/scenarios/auth.md`
- **Acceptance:** R1/R2 can implement tests directly from rows; no ambiguity in "graceful result".
- **Depends-on:** T3.1

### T3.3 — Catalog: order lifecycle / status machine — **R4**
- **Goal:** Every allowed transition + every disallowed transition + concurrency rows.
- **Coverage:** the full 14-state map from `status-transitions.ts`; terminal states reject all
  moves; wrong-role moves; double-POD race; idempotent retries.
- **Files:** `docs/scenarios/order-lifecycle.md`
- **Acceptance:** one row per allowed and a representative set of disallowed edges, each with the
  exact rejection behavior.
- **Depends-on:** T3.1

### T3.4 — Catalog: booking, batching & intraday — **R4**
- **Goal:** Booking validation, cutoff/capacity rejection, batch generate/split/merge/reassign,
  intraday insertion accept/decline + the missing 10-min auto-decline.
- **Files:** `docs/scenarios/booking-batching.md`
- **Acceptance:** capacity-full and past-cutoff sad paths specified; intraday race specified.
- **Depends-on:** T3.1

### T3.5 — Catalog: POD / COD / money — **R4**
- **Goal:** POD photo+signature requirements, COD amount match/mismatch/unpaid, reconciliation
  expectations, earnings correctness (no double-count on retry).
- **Files:** `docs/scenarios/pod-cod-money.md`
- **Acceptance:** every discrepancy class has a defined detection + (target) settlement behavior.
- **Depends-on:** T3.1

### T3.6 — Catalog: rider ops & cross-cutting UX — **R4**
- **Goal:** Availability toggle (incl. refuse-offline-mid-batch), GPS posting scope, plus the §4.6
  cross-cutting checklist (empty/loading/error/offline/permission/stale) per screen.
- **Files:** `docs/scenarios/rider-ops.md`, `docs/scenarios/cross-cutting.md`
- **Acceptance:** each interactive screen has a cross-cutting row set.
- **Depends-on:** T3.1

---

## 8. Phase 4 — Backend test backfill (R1)

For each catalog file, implement tests at the right layer. One PR per catalog area keeps reviews sane.

### T4.1 — Unit specs for state machine + guards — **R1**
- **Goal:** Pure-logic coverage of allowed/disallowed transitions and role guards.
- **Files:** `backend/src/modules/status/**.spec.ts`
- **Acceptance:** every row in `order-lifecycle.md` tagged `unit` is green; coverage of the
  transitions map is 100%.
- **Depends-on:** T3.3, T2.2

### T4.2 — API e2e: auth & account — **R1**
- **Files:** `backend/test/auth.e2e-spec.ts`, `account.e2e-spec.ts`
- **Acceptance:** all `auth.md` `api` rows green; bad inputs return correct status + error shape.
- **Depends-on:** T3.2, T2.2

### T4.3 — API e2e: booking/batching/intraday — **R1**
- **Files:** `backend/test/booking.e2e-spec.ts`, `batch.e2e-spec.ts`
- **Acceptance:** cutoff/capacity rejections and intraday accept/decline proven; race row covered.
- **Depends-on:** T3.4, T2.2

### T4.4 — API e2e: POD/COD/money + earnings — **R1**
- **Files:** `backend/test/pod.e2e-spec.ts`
- **Acceptance:** idempotent re-POD asserted; discrepancy alerts/records asserted; earnings don't
  double-count.
- **Depends-on:** T3.5, T2.2

### T4.5 — Coverage gate — **R1**
- **Goal:** CI fails if backend line coverage drops below an agreed floor on changed files.
- **Files:** `backend/package.json` (jest coverage thresholds), `ci.yml`
- **Acceptance:** lowering a tested behavior fails CI.
- **Depends-on:** T4.1–T4.4

---

## 9. Phase 5 — Mobile test harness & journeys (R2)

### T5.1 — Finish `TestKeys` coverage on critical screens — **R2**
- **Goal:** Every interactive element + state label on the journey-critical screens has a stable key.
- **Files:** `mobile/lib/config/test_keys.dart`, the screens on the critical journeys.
- **Acceptance:** no journey step relies on text matching or widget position.
- **Depends-on:** —

### T5.2 — Stand up `integration_test/` harness — **R2**
- **Goal:** A runnable harness that points the app at a memory-mode backend and resets per test.
- **Steps:** add `integration_test` dev dep; a harness that sets the API base URL to a local
  backend and calls reset (with `testRunId`) in `setUp`; a documented `flutter test integration_test`
  command + how to boot the backend alongside.
- **Files:** `mobile/integration_test/_harness.dart`, `mobile/pubspec.yaml`
- **Acceptance:** one smoke journey (login → home) passes locally and is repeatable.
- **Depends-on:** T2.2, T5.1

### T5.3 — Happy-path journeys — **R2**
- **Goal:** Member book→track→POD-view; Rider online→run-stops→POD→earnings; Admin verify→batch→
  assign→export.
- **Files:** `mobile/integration_test/member_journey_test.dart`, `rider_journey_test.dart`,
  `admin_journey_test.dart`
- **Acceptance:** all three pass against memory backend; each asserts end-state, not just navigation.
- **Depends-on:** T5.2, T3.2–T3.5

### T5.4 — Sad-path journeys — **R2**
- **Goal:** Book past cutoff (rejected); rider offline mid-batch (refused); expired-session relogin;
  POD missing photo (blocked); offline action (graceful).
- **Files:** `mobile/integration_test/sad_paths_test.dart`
- **Acceptance:** each asserts the *graceful* result (message + retained state), never a crash.
- **Depends-on:** T5.2, T3.6

### T5.5 — Widget tests for state matrix — **R2**
- **Goal:** Loading/empty/error/populated for the heavy screens (orders, batch detail, route, POD).
- **Files:** `mobile/test/**`
- **Acceptance:** each screen's four states render without exception.
- **Depends-on:** T5.1

### T5.6 — Wire mobile e2e into CI (emulator) — **R3 + R2**
- **Goal:** `integration_test` runs on an Android emulator in CI (nightly + on mobile-touching PRs).
- **Files:** `.github/workflows/ci.yml` (the `mobile-e2e` job), a script to boot backend + emulator.
- **Acceptance:** the job runs the journeys headless and reports pass/fail.
- **Depends-on:** T5.3, T5.4, T1.1

---

## 10. Phase 6 — Containerization & deploy (R3 + YOU)

### T6.1 — Backend Dockerfile (node + python) — **R3**
- **Goal:** A reproducible image that includes the Python runtime + `requirements.txt` so OR-Tools/
  Prophet/XGBoost work in-process.
- **Files:** `backend/Dockerfile`, `.dockerignore`
- **Acceptance:** `docker build` succeeds; a local `docker run` boots and `/health` returns ok with
  Python deps importable.
- **Depends-on:** T0.1

### T6.2 — Supabase migration automation — **R3**
- **Goal:** `backend/supabase/patches/*.sql` apply in order via the Supabase CLI in CI.
- **Steps:** confirm/establish patch ordering convention; a `db push`-style step; document the
  "never edit an applied patch, add a new one" rule.
- **Files:** `.github/workflows/deploy.yml` (migrate job), `backend/supabase/README.md`
- **Acceptance:** a fresh staging DB reaches current schema purely from patches; re-running is safe.
- **Depends-on:** T0.2

### T6.3 — Deploy workflow (staging) — **R3**
- **Goal:** Merge to `main` → migrate → deploy backend to staging host → build+distribute APK.
- **Files:** `.github/workflows/deploy.yml`
- **Acceptance:** a merge produces a running staging backend on the new image and an APK in App
  Distribution.
- **Depends-on:** T6.1, T6.2, and the secrets from §12.

### T6.4 — Mobile release build + distribution — **R3**
- **Goal:** Signed `flutter build apk --release` uploaded to Firebase App Distribution (and later
  Play internal via fastlane).
- **Files:** `.github/workflows/deploy.yml` (distribute job), `mobile/android` signing config reading
  from secrets.
- **Acceptance:** testers receive the build; it points at the staging backend URL via build config.
- **Depends-on:** T0.4, T0.5, T6.3

### T6.5 — Production promotion path — **R3 + YOU**
- **Goal:** A gated prod deploy (manual approval) reusing the staging pipeline against prod Supabase
  + prod host.
- **Files:** `.github/workflows/deploy.yml` (prod job using the `production` environment)
- **Acceptance:** prod deploy requires your approval (T0.7 reviewer) and is otherwise identical.
- **Depends-on:** T6.3, all §11 gates closed.

### T6.6 — Environment config wiring — **YOU**
- **Goal:** Each environment runs with the right values, in supabase mode.
- **Steps:** set host env vars for staging/prod: `USE_IN_MEMORY_STORE=false`, Supabase URL +
  service key, JWT secret, FCM key, `NODE_ENV=production`, `ENABLE_TEST_SUPPORT` unset in prod.
- **Acceptance:** staging runs supabase-backed; reset endpoint absent in prod.
- **Depends-on:** T0.2, T2.1, T6.3

---

## 11. Phase 7 — Pre-production gates (R5/R1 + YOU)

Close these before T6.5 prod promotion (mirrors §8 of the workflow doc).

### T7.1 — JWT refresh / session expiry path — **R5**
- **Goal:** Mid-session expiry refreshes-and-retries once, else routes to login with a session
  message — no more misleading "Invalid email or password."
- **Files:** `backend/src/modules/auth/**`, `mobile/lib/services/api_client.dart`
- **Acceptance:** a forced-expiry test passes; only true bad creds show the credentials error.
- **Depends-on:** T3.2

### T7.2 — Supabase-mode parity check — **R1**
- **Goal:** The app behaves identically in supabase mode for the critical journeys (no memory-only
  assumptions).
- **Steps:** run the API e2e suite once with `USE_IN_MEMORY_STORE=false` against a disposable
  Supabase test project/branch.
- **Acceptance:** critical e2e green in supabase mode.
- **Depends-on:** T4.2–T4.4, T0.2

### T7.3 — FCM real-device verification — **YOU**
- **Goal:** Push actually arrives on a physical Android device.
- **Steps:** install a distributed build on a real device; trigger a notifying event; confirm receipt.
- **Acceptance:** a status-change push is observed on-device.
- **Depends-on:** T0.4, T6.4

### T7.4 — Secrets hygiene audit — **R1 + YOU**
- **Goal:** Nothing sensitive is in git history; everything lives in secret stores.
- **Steps:** scan history for keys; rotate anything ever committed; confirm `.env*`/keystore ignored.
- **Acceptance:** clean scan; all runtime secrets sourced from host/GitHub.
- **Depends-on:** —

### T7.5 — (Optional) Error monitoring — **R3 + YOU**
- **Goal:** Backend + mobile crashes/errors are captured (Sentry or equivalent).
- **Acceptance:** a forced error appears in the dashboard.
- **Depends-on:** T0.1

---

## 12. Consolidated human setup checklist (everything only YOU can do)

> Each item notes **where the value ends up**. Agents will reference the secret *names*; you supply values.

**Accounts & projects**
- [ ] Choose backend host, distribution, monitoring (T0.1).
- [ ] Supabase staging + prod projects created (T0.2).
- [ ] Backend host account + staging app + deploy token (T0.3).
- [ ] Firebase project + Android app + `google-services.json` + FCM credential + tester group (T0.4).
- [ ] Android signing keystore generated **and backed up twice** (T0.5).
- [ ] (Optional) Play Console + service-account JSON (T0.6).
- [ ] (Optional) Sentry project (T7.5).

**GitHub configuration**
- [ ] `staging` + `production` environments; production requires your review (T0.7).
- [ ] Branch protection on `main` requiring `backend` + `mobile` checks + 1 review (T1.2).

**GitHub Actions secrets to set** (names R3 will reference):
- [ ] `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_URL` (staging + prod variants)
- [ ] `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` (per env)
- [ ] `JWT_SECRET` (per env)
- [ ] `FCM_SERVER_KEY` / service-account JSON
- [ ] `FLY_API_TOKEN` (or `RENDER_DEPLOY_HOOK`)
- [ ] `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`
- [ ] `FIREBASE_APP_ID` + `FIREBASE_DISTRIBUTION_TOKEN` (or service account)
- [ ] (Optional) `PLAY_SERVICE_ACCOUNT_JSON`, `SENTRY_DSN`

**Host environment variables** (set on Fly/Render per env, T6.6):
- [ ] `NODE_ENV=production`, `USE_IN_MEMORY_STORE=false`
- [ ] `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `JWT_SECRET`, `FCM_SERVER_KEY`
- [ ] `ENABLE_TEST_SUPPORT` **unset** in prod (set only in ephemeral test envs)
- [ ] any Directions/Maps API key the routing/e2e needs

**Manual verifications**
- [ ] FCM on a physical device (T7.3).
- [ ] Approve the first production deploy (T6.5).

---

## 13. Dependency / critical path

```
T0.1 ─┬─ T0.2 ─┬──────────────► T6.2 ─┐
      ├─ T0.3 ─┤                      ├─ T6.3 ─ T6.4 ─ T6.6 ─ T7.* ─ T6.5 (PROD)
      ├─ T0.4 ─┤                      │
      ├─ T0.5 ─┘            T6.1 ─────┘
      └─ T0.7 ─ T1.1 ─ T1.2 ─ T1.3 (green CI)
                      │
                      └─ T2.1 ─ T2.2 ─┬─ T4.* (backend tests)
                                      └─ T5.2 ─ T5.3/T5.4 ─ T5.6 (mobile journeys)
T3.1 ─ T3.2..T3.6 (catalog) ──────────┘ feeds T4.* and T5.*
```

**Critical path to a working staging deploy:** T0.1→T0.2/T0.3→T6.1+T6.2→T6.3→T6.6.
**Critical path to trustworthy merges:** T0.7→T1.1→T1.2→T1.3.
**These two run in parallel.** Tests (T3/T4/T5) layer in continuously and gate prod (T6.5) via T7.

---

## 14. Milestones & acceptance gates

| Milestone | Definition of done | Tasks |
|---|---|---|
| **M1 — Green CI** | Every PR runs checks; `main` can't break | T0.7, T1.1–T1.3 |
| **M2 — Safe & deterministic** | Reset gated; fixtures repeatable; contract exported | T2.1–T2.3 |
| **M3 — Spec'd** | Critical flows have a written scenario catalog | T3.1–T3.6 |
| **M4 — Backend proven** | Catalog rows backed by unit + API e2e; coverage gated | T4.1–T4.5 |
| **M5 — UX proven** | Happy + sad user journeys run on emulator in CI | T5.1–T5.6 |
| **M6 — Staging live** | Merge auto-deploys backend + distributes APK | T6.1–T6.4, T6.6 |
| **M7 — Prod-ready** | All §11 gates closed; gated prod promotion works | T7.1–T7.5, T6.5 |

---

## 15. Risk register

| Risk | Impact | Mitigation |
|---|---|---|
| Public reset endpoint reachable in a deployed env | Data wipe | T2.1 first; prod env omits `ENABLE_TEST_SUPPORT` |
| Python deps missing in image | Routing/ML silently degrade | T6.1 bakes deps; T6.1 acceptance imports them |
| Memory vs supabase behavior drift | Works in tests, breaks in prod | T7.2 parity run before prod |
| Lost Android signing key | Can't update Play app ever | T0.5 double backup |
| Secrets in git history | Credential leak | T7.4 scan + rotate; ignore rules |
| Emulator e2e flakiness slows CI | Devs ignore red | Keep journeys few + critical; run heavy set nightly |
| Catalog drifts from code | False confidence | T3.1 coverage tracker; DoD requires a row per behavior |

---

> Companion docs: [`DEV-TEST-DEPLOY-WORKFLOW.md`](../workflow/DEV-TEST-DEPLOY-WORKFLOW.md) (the how-to this plan
> executes), [`APPLICATION-COMPLETENESS-ASSESSMENT.md`](../assessment/APPLICATION-COMPLETENESS-ASSESSMENT.md) and
> [`INDUSTRY-STANDARDS-GAP-ANALYSIS.md`](../assessment/INDUSTRY-STANDARDS-GAP-ANALYSIS.md) (what to build next, once
> this workflow is carrying the load).
