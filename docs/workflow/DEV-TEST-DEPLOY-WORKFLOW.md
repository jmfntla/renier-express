# Renier Express — Dev, Test & Deployment Workflow

**Date:** 2026-06-13
**Purpose:** A practical workflow to (1) build features with confidence, (2) systematically test
every happy *and* sad path of the real user experience, and (3) deploy + CI/CD the platform.
Grounded in the assets that already exist in this repo, not generic advice.

---

## 0. What you already have (and the gaps)

| Asset | State | Use it for |
|---|---|---|
| Backend Jest unit specs (15) | ✅ exists | Service-level logic (state machine, POD, routing, auth) |
| Backend e2e (`test:e2e`, `jest-e2e.json`, 2 specs) | 🟡 thin | Full HTTP request→response flows |
| `POST /admin/test/reset` (test-support) | ⚠️ **ungated** | Deterministic reset between test runs — **but currently public + no auth (must gate, see §8)** |
| Sandbox sessions (`/admin/sandbox/*`, `sandbox:*` scripts) | ✅ strong | Seed realistic demo data, then clean revert |
| Seed scripts (`seed:demo`, `seed:active-delivery`, `seed:sandbox`) | ✅ exists | Pre-built world states for manual + automated runs |
| Dual persistence (`USE_IN_MEMORY_STORE`, default memory) | ✅ exists | Fast deterministic tests (memory) vs. real integration (supabase) |
| `TestKeys` system (23 files) | ✅ good scaffold | Stable selectors for Flutter widget/integration tests |
| Flutter widget tests (5, `mobile/test/`) | 🟡 thin | Screen-level behavior |
| Flutter `integration_test/` | ❌ **missing** | End-to-end on-device user journeys |
| CI/CD (`.github/workflows`) | ❌ **none** | Automated PR checks + deploy |
| Deploy manifests (Dockerfile, compose, host config) | ❌ **none** | Reproducible deployment |

**Takeaway:** the *primitives* for great testing are already here (reset hook, sandbox, TestKeys,
memory mode). What's missing is (a) an `integration_test/` harness for real UX journeys, (b) a
written scenario catalog, and (c) the entire CI/CD + deploy layer.

---

## 1. The test pyramid for this stack

Aim for many fast tests, few slow ones. Map each layer to a concrete tool already in the repo.

```
        /\        E2E user journeys (Flutter integration_test, real backend in memory mode)
       /  \         → 8–15 flows: the critical happy paths + top sad paths, per role
      /____\      API/contract e2e (Jest + supertest, test:e2e, memory mode + /reset)
     /      \       → every endpoint: auth, validation, status guards, error shapes
    /________\    Service unit tests (Jest, 15 today → grow)
   /          \     → state machine, pricing, POD, routing, clustering, reconciliation logic
  /____________\  Static: tsc build, eslint, flutter analyze, dart format
```

**Speed contract:** static + unit + API e2e must run in CI in **< 5 min** (memory mode, no
network). Flutter integration journeys run on an emulator and can take longer — gate them on
PRs that touch mobile, run the full set nightly.

---

## 2. Per-feature dev workflow (the inner loop)

A repeatable loop so every new feature ships testable and tested. Use it for the roadmap items
(payout ledger, ratings, settings store, etc.).

1. **Write the scenario list first** (§4) — happy + sad + edge, before code. This *is* the spec.
2. **Backend slice:**
   - Service logic + **unit spec** (memory repo, no network). Cover each scenario row.
   - Controller endpoint + **API e2e** (supertest): auth required, role enforced, validation
     rejects bad input with the right status, success shape matches contract.
   - If it adds a table/field: write **both** `*.repository.memory.ts` and `*.repository.supabase.ts`
     + a `backend/supabase/patches/<date>-<name>.sql`. (Existing house rule — keep it.)
3. **Mobile slice:**
   - Wire the screen; add `TestKeys` for every interactive element and every state label.
   - **Widget test** for the screen's states (loading / empty / error / populated).
   - Add or extend an **integration_test** journey that exercises it against a memory-mode backend.
4. **Verify locally** (§3 commands) → **open PR** → CI runs the pyramid → review → merge.

**Definition of Done (enforced, not aspirational):**
- [ ] Every scenario row has a passing test at the right layer (unit / api / journey).
- [ ] Sad paths return graceful UX (typed error, friendly message, no crash, state preserved).
- [ ] `npm run build`, `npm test`, `npm run test:e2e`, `flutter analyze`, `flutter test` all green.
- [ ] New tables have memory + supabase repos + a patch file.
- [ ] No new `_showComingSoon`/placeholder shipped as if done.

---

## 3. Local verification commands

```bash
# Backend — fast loop (memory mode is the default)
cd backend
npm run build
npm test                       # unit specs
npm run test:e2e               # HTTP contract tests
npm run lint

# Backend — start with a seeded world for manual/UX testing
npm run start:dev              # memory mode, instant, deterministic
# or against real infra:
USE_IN_MEMORY_STORE=false npm run start:dev   # Supabase-backed

# Seed / sandbox a realistic world (for manual or integration runs)
npm run sandbox:start          # seed 5 members + 108 orders across 6 areas
npm run sandbox:end            # clean revert (timestamp-based)

# Mobile
cd mobile
flutter analyze
flutter test                   # widget tests
flutter test integration_test  # (once §5 harness exists) on a booted emulator
```

---

## 4. The scenario catalog — how to "think of all possibilities"

The goal: a living table where every row is a behavior the system promises, with a test that
proves it. This is how you guarantee happy **and** sad paths are handled gracefully.

### 4.1 The method (per feature)

For each feature, walk these axes and write one row per meaningful combination:

1. **Actor** — member / rider / admin / unauthenticated.
2. **Precondition / state** — what must be true first (order status, availability, capacity, etc.).
3. **Action** — the thing the user does.
4. **Happy outcome** — expected success.
5. **Sad inputs** — invalid / missing / wrong-type / out-of-range / wrong-format data.
6. **Authorization sad paths** — wrong role, not the owner, expired/absent token.
7. **State sad paths** — action invalid for current state (e.g. cancel a delivered order).
8. **Concurrency / race** — two actors act at once; double-submit; stale client data.
9. **Infra sad paths** — network drop mid-action, backend 500, timeout, Python/ML dep absent.
10. **Graceful-handling assertion** — *exactly* what the user sees on each sad path (message,
    retained state, retry affordance) — never a crash, never a silent no-op, never a misleading error.

### 4.2 Reusable row template

| Feature | Actor | Precondition | Action | Expected (happy) | Sad variant | Graceful result | Test layer |
|---|---|---|---|---|---|---|---|

### 4.3 Worked example — the order status machine (highest-risk area)

The transition map is explicit in `status-transitions.ts` (14 states). **Every cell is a test:
allowed transitions succeed, all others are rejected gracefully.**

```
order_placed → confirmed | cancelled
confirmed    → batched | cancelled
batched      → assigned | cancelled
assigned     → out_for_pickup | out_for_delivery | cancelled
out_for_pickup → picked_up | cancelled
picked_up    → in_transit | arrived_at_hub
in_transit   → arrived_at_hub | out_for_delivery | failed_attempt
arrived_at_hub → batched | out_for_delivery
out_for_delivery → delivered | failed_attempt | returned_to_sender
failed_attempt → rescheduled | returned_to_sender
rescheduled  → confirmed | batched
delivered / returned_to_sender / cancelled → (terminal, no transitions)
```

Required tests for this one feature:
- ✅ Each **allowed** edge transitions and writes one history row.
- ❌ Each **disallowed** edge (e.g. `delivered → out_for_delivery`, `cancelled → anything`)
  is rejected with a clear 409/400 — not a silent change.
- ❌ Transition by the **wrong role** (member moving an order to `delivered`) → 403.
- ⚔️ **Concurrency:** two riders POST POD for the same stop simultaneously → exactly one wins,
  the other gets a clean "already completed" (POD is idempotent — assert it).
- 🔌 **Infra:** status PATCH times out mid-flight → mobile keeps the old status, shows a retry,
  and a successful retry is idempotent (no double history row).

### 4.4 Worked example — COD + Proof of Delivery (money path)

| Actor | Precondition | Action | Happy | Sad / edge | Graceful result |
|---|---|---|---|---|---|
| Rider | order `out_for_delivery`, COD | Submit POD (photo+sig+amount) | Marked delivered, amount recorded | Missing photo / signature | Block submit, inline "photo required" |
| Rider | COD order | Submit POD, amount **< expected** | — | Discrepancy detected | Admin alert fires **and** a reconciliation record is created (once §A9 ledger exists) |
| Rider | COD order | Submit POD with amount = 0 / unpaid | — | Unpaid-on-COD | Alert + record; delivery still captured |
| Rider | already-delivered stop | Re-submit POD (retry after flaky network) | Idempotent success | Double submit | One record, no double-count of earnings |
| Member | delivered order | View POD | Sees photo + amount | POD not yet uploaded | "Proof pending" state, not an error |

### 4.5 Worked example — auth & session (trust path)

- Happy: register (DCPH ID + invite) → pending → admin verifies → login → role-correct home.
- Sad: invalid invite / expired invite / reused one-time invite → specific message each.
- Sad: login wrong password → "invalid credentials" (and **only** for real bad creds).
- Sad: **mid-session token expiry** → today this surfaces as "Invalid email or password"
  (misleading). Target behavior: refresh-and-retry once, else route to login with a session
  message. (This is a known gap — make it a scenario row and fix it.)
- Sad: suspended account tries to log in / act → blocked with the right status screen.
- Authz: member hits an `/admin/*` route → 403; rider hits another rider's data → 403.

### 4.6 Cross-cutting sad-path checklist (apply to every screen)

- **Empty state** — no orders / no batches / no notifications renders a friendly empty view.
- **Loading state** — spinner/skeleton, no layout jump, no double-fire on rapid taps.
- **Error state** — backend 500 / timeout → retryable message, input preserved.
- **Offline** — action while disconnected → queued or clearly refused, never a silent drop.
- **Permission** — camera/location denied (POD, GPS) → explains why, offers settings deep-link.
- **Stale data** — acting on a list that changed server-side → reconciled, not a crash.
- **Capacity / cutoff** — booking past cutoff or over daily capacity → rejected with the reason.
- **ML/Python absent** — ETA/forecast degrade to a fallback, never blank or crash.

---

## 5. Streamlining UX testing (the high-value setup)

This is the part that most improves "testing the actual user experience."

### 5.1 Stand up a Flutter `integration_test/` harness (the missing piece)

1. Add `integration_test` + `flutter_test` dev deps; create `mobile/integration_test/`.
2. Point the app at a **memory-mode backend** started fresh per run; call `POST /admin/test/reset`
   (with a `testRunId`) before each journey so runs are deterministic and isolated.
3. Drive journeys via the existing `TestKeys` — extend coverage so **every** interactive element
   and state label has a key (you have 23 files using it; make it the rule for new screens).
4. Author the **critical journeys** (one file each):
   - Member: register → verified → book (COD + prepaid) → track live → view POD → rate (when built).
   - Rider: login → go online → accept batch → run stops → pickup proof → POD → see earnings.
   - Admin: verify a member → generate batches → assign rider → intraday-insert → export CSV.
   - Sad journeys: book past cutoff; rider goes offline mid-batch (must be refused); login with
     expired session; POD with missing photo.

### 5.2 Use the sandbox + reset as your test fixtures

- **Deterministic automated runs:** memory mode + `POST /admin/test/reset?test_run_id=...` before
  each test → identical starting world every time.
- **Realistic manual/exploratory runs:** `npm run sandbox:start` to get 5 personas + 108 orders
  across 6 areas + historical batches, explore by hand, `npm run sandbox:end` to revert clean.
- **Targeted states:** `seed:active-delivery` to land directly in a mid-route state for testing
  the rider/POD/tracking screens without clicking through the whole funnel.

### 5.3 Manual exploratory pass (per release)

Keep a short **role-based smoke checklist** (10–15 taps per role) run against a sandbox world
before each deploy — it catches UX-level issues automated tests miss (copy, layout, latency feel).
Pair it with the §4.6 cross-cutting checklist on any screen that changed.

### 5.4 Make the backend contract self-documenting

Swagger/`@ApiOperation` decorators already exist. Export the OpenAPI spec in CI and diff it on
PRs — a changed contract becomes visible and reviewable, and the mobile client's expectations can
be checked against it.

---

## 6. Deployment architecture (recommended)

You already use Supabase (Postgres + Auth + Storage + Realtime). Build around that.

```
┌─────────────┐     HTTPS      ┌──────────────────┐      ┌─────────────────────┐
│ Flutter app │ ─────────────▶ │  NestJS backend   │ ───▶ │ Supabase (managed)   │
│ (Android)   │   REST + WS    │  (container)      │      │ Postgres · Auth ·    │
└─────────────┘                │  + Python sidecar │      │ Storage · Realtime   │
       ▲                       │  (OR-Tools/ML)    │      └─────────────────────┘
       │ Realtime (Supabase)   └──────────────────┘
       └───────────────────────────────┘
```

**Backend host:** containerize NestJS and run it on a managed container host — **Fly.io** or
**Render** are the lowest-friction (both do Docker, env secrets, health checks, zero-downtime
deploys, and are cheap at this scale). Railway or a small VPS are fine alternatives. The one
real constraint: the image must include the **Python runtime + `requirements.txt`** so OR-Tools /
Prophet / XGBoost work in-process — otherwise routing/forecast silently fall back. Bake them into
the Dockerfile, don't `pip install` at boot.

**Database / auth / storage:** Supabase managed project. Run in **`USE_IN_MEMORY_STORE=false`**
(supabase mode) in every shared environment — memory mode is single-process and resets on
restart, so it cannot serve real concurrent users.

**Schema management:** your `backend/supabase/patches/*.sql` files are already your migration
history. Apply them in order via the Supabase CLI in CI (see §7) — adopt a strict naming +
"never edit an applied patch, always add a new one" rule so prod and dev schemas stay in lockstep.

**Mobile distribution:**
- **Internal testing:** Firebase App Distribution (push signed APKs to testers instantly).
- **Beta / production:** Google Play **internal testing → closed → production** tracks.
- iOS later: TestFlight (needs an Apple Developer account + macOS build runner).

**Environments:** `dev` (local, memory) → `staging` (Fly/Render + a staging Supabase project) →
`production` (separate Supabase project). Never share a Supabase project between staging and prod.

### 6.1 Backend Dockerfile (starter — node + python in one image)

```dockerfile
FROM node:20-slim AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM node:20-slim
# Python runtime for OR-Tools / Prophet / XGBoost
RUN apt-get update && apt-get install -y python3 python3-pip && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/dist ./dist
COPY --from=build /app/node_modules ./node_modules
COPY package*.json ./
COPY python ./python
RUN pip3 install --no-cache-dir -r python/requirements.txt
ENV NODE_ENV=production
EXPOSE 3000
CMD ["node", "dist/main"]
```

---

## 7. CI/CD with GitHub Actions

Two pipelines: **PR checks** (fast, every PR) and **deploy** (on merge to `main`).

### 7.1 `.github/workflows/ci.yml` — PR checks

```yaml
name: CI
on: { pull_request: {}, push: { branches: [main] } }
jobs:
  backend:
    runs-on: ubuntu-latest
    defaults: { run: { working-directory: backend } }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 20, cache: npm, cache-dependency-path: backend/package-lock.json }
      - run: npm ci
      - run: npm run lint
      - run: npm run build
      - run: npm test                 # memory mode = no DB needed, deterministic
      - run: npm run test:e2e

  mobile:
    runs-on: ubuntu-latest
    defaults: { run: { working-directory: mobile } }
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      - run: flutter pub get
      - run: dart format --set-exit-if-changed .
      - run: flutter analyze
      - run: flutter test
      - run: flutter build apk --debug   # proves the app compiles to an artifact

  # Optional but high-value: on-emulator integration journeys (slower — nightly or mobile-PRs only)
  mobile-e2e:
    runs-on: ubuntu-latest
    if: github.event_name == 'push'   # nightly via schedule is even better
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      # start backend in memory mode as a background service, boot an Android emulator,
      # then: flutter test integration_test
```

### 7.2 `.github/workflows/deploy.yml` — deploy on merge

```yaml
name: Deploy
on: { push: { branches: [main] } }
jobs:
  migrate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: supabase/setup-cli@v1
      - run: supabase db push     # applies backend/supabase/patches in order
        env: { SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}, SUPABASE_DB_URL: ${{ secrets.SUPABASE_DB_URL }} }

  deploy-backend:
    needs: migrate
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: superfly/flyctl-actions/setup-flyctl@master   # (or Render deploy hook)
      - run: flyctl deploy --remote-only
        env: { FLY_API_TOKEN: ${{ secrets.FLY_API_TOKEN }} }

  distribute-mobile:
    needs: deploy-backend
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      - run: cd mobile && flutter build apk --release
      # upload to Firebase App Distribution (wzieba/Firebase-Distribution-Github-Action)
      # or fastlane supply → Google Play internal track
```

**Secrets to set in GitHub:** `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_URL`, backend runtime env
(Supabase URL + service key, JWT secret, FCM key), `FLY_API_TOKEN` (or Render hook), and the
Android signing keystore + Firebase/Play credentials. **Never** commit any of these.

**Branch protection:** require the `backend` and `mobile` jobs to pass before merge to `main`.

---

## 8. Pre-production gates (must-fix before real users)

These are correctness/security items that the test workflow should *enforce* before a public deploy:

1. **Gate or remove `POST /admin/test/reset`.** It is currently unauthenticated and registered
   in every environment — a public "wipe the data" endpoint. Register `TestSupportModule` only
   when `NODE_ENV !== 'production'` (or behind admin auth + an explicit env flag). **Top priority.**
2. **Run shared envs in supabase mode** (`USE_IN_MEMORY_STORE=false`) — memory mode can't do
   concurrency or persistence.
3. **Verify FCM on a real device** before claiming push works (currently unverified).
4. **Bake Python deps into the image** so routing/ML don't silently degrade.
5. **Add the JWT refresh/expiry path** (§4.5) so sessions don't dead-end on a misleading error.
6. **Secrets hygiene** — confirm `.env*` is gitignored; rotate anything ever committed.

---

## 9. Suggested rollout order

1. **CI PR checks** (§7.1) + branch protection — stop regressions immediately. *(½ day)*
2. **Gate the reset endpoint** (§8.1) + write the **scenario catalog** for existing critical
   flows (status machine, POD/COD, auth). *(1–2 days)*
3. **Backfill unit + API e2e** to cover those catalog rows on existing features. *(ongoing)*
4. **Stand up `integration_test/`** with the 3 happy + 3 sad journeys (§5.1). *(2–3 days)*
5. **Dockerfile + staging deploy** to Fly/Render with a staging Supabase + migration job (§6–7).
6. **Mobile distribution** via Firebase App Distribution → testers. *(½ day)*
7. **Promote to production** once the §8 gates are all green; adopt the per-feature loop (§2)
   for every roadmap item from here on.

---

> Companion docs: [`APPLICATION-COMPLETENESS-ASSESSMENT.md`](../assessment/APPLICATION-COMPLETENESS-ASSESSMENT.md)
> (where the product stands) and [`INDUSTRY-STANDARDS-GAP-ANALYSIS.md`](../assessment/INDUSTRY-STANDARDS-GAP-ANALYSIS.md)
> (per-feature build specs). This doc is *how to build/test/ship* each of those items.
