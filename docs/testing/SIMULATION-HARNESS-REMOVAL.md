# Simulation harness — inventory and removal

Everything the simulation harness added, what each piece touches, and how to
take it back out. Written so production can be made safe without deleting
anything, and so a full removal can be done mechanically rather than by
guesswork.

Companion to [SIMULATION-HARNESS.md](SIMULATION-HARNESS.md), which covers usage.

---

## 1. Production safety needs no code removal

The harness is off unless `SIMULATION_ENABLED=true`. With the flag unset:

- `SimulationModule` is **never registered** — `app.module.ts` spreads it into
  the imports array conditionally, evaluated once at module load. The
  controllers, the runner and the panel do not exist in the route table. All 11
  routes return 404, asserted by `test/simulation-disabled.e2e-spec.ts`.
- `ClockService.offsetMs` returns a hard `0`, regardless of what is stored in
  `system_config`. A leftover `simulation_offset_ms` row from a previous
  environment cannot bend time in an environment with the flag off.
- `ClockService.now()` returns `new Date()` when the offset is 0 — the same
  object the code constructed before, with one property read in front of it.
- `scripts/simulate.js` is a standalone CLI. It is never imported by the app.

**So: do not set `SIMULATION_ENABLED` in production and the harness is inert.**
Everything below is for when you want the code gone as well, or when you want
to know exactly what was touched.

The one thing that is *not* controlled by the flag is migration `0004`, which
changed the database. See §5.

---

## 2. Inventory

### Tier A — new files

Everything under `modules/simulation/`, plus the CLI, tests and docs, is
self-contained: nothing outside it imports it except the one conditional line in
`app.module.ts`. Delete those freely.

The two `common/clock/` files are the exception — the nine services in §Tier C
import `ClockService` directly, so removing them means doing Tier C as well
(Level 2 below). They are marked accordingly.

| Path | Purpose |
|---|---|
| `backend/src/common/clock/clock.service.ts` | the simulated clock — **imported by 9 services** |
| `backend/src/common/clock/clock.module.ts` | global module for it — **referenced by `app.module.ts`** |
| `backend/src/modules/simulation/simulation.module.ts` | harness module |
| `backend/src/modules/simulation/simulation.controller.ts` | endpoints + panel route |
| `backend/src/modules/simulation/scenario.runner.ts` | the seeder |
| `backend/src/modules/simulation/status-path.ts` | transition pathfinding |
| `backend/src/modules/simulation/teardown.ts` | reachability teardown SQL |
| `backend/test/postgres/simulation-teardown.pg-spec.ts` | teardown regression tests (CI Postgres job) |
| `backend/src/modules/simulation/status-path.spec.ts` | its tests |
| `backend/src/modules/simulation/dto/simulation.dto.ts` | request DTOs |
| `backend/src/modules/simulation/fixtures/geo.ts` | seed locations |
| `backend/src/modules/simulation/fixtures/geo.spec.ts` | coverage assertions |
| `backend/src/modules/simulation/fixtures/riders.ts` | the 6-rider roster |
| `backend/src/modules/simulation/fixtures/riders.spec.ts` | bucket assertions |
| `backend/src/modules/simulation/public/index.html` | control panel markup |
| `backend/src/modules/simulation/public/app.js` | control panel behaviour (separate file because helmet's CSP blocks inline scripts) |
| `backend/scripts/simulate.js` | CLI |
| `backend/test/simulation-disabled.e2e-spec.ts` | asserts 404 when off |
| `backend/test/simulation-enabled.e2e-spec.ts` | asserts registered + guarded |
| `backend/test/simulation-runner.e2e-spec.ts` | seeder integration test |
| `backend/db/migrations/0004_simulation_isolation.sql` | **see §5 — deleting the file does not undo it** |
| `docs/testing/SIMULATION-HARNESS.md` | usage runbook |
| `docs/testing/SIMULATION-HARNESS-REMOVAL.md` | this file |

### Tier B — wiring edits in existing files

Small and mechanical. Line counts are additions.

| File | Change | Lines |
|---|---|---|
| `src/app.module.ts` | imports `ClockModule` + conditional `SimulationModule` | +7 |
| `nest-cli.json` | `assets` block copying `public/**` into `dist` | +8 |
| `package.json` | five `sim:*` scripts | +6 |
| `.env.example` | documents `SIMULATION_ENABLED`, `SIM_*`; drops the dead `DEV_DATE_OVERRIDE` | +19 |
| `src/modules/pod/pod.module.ts` | `exports: [PodService]` | +1 |
| `src/modules/pickup-proof/pickup-proof.module.ts` | `exports: [PickupProofService]` | +1 |
| `scripts/sandbox.ts` | deprecation banner only, no behaviour change | +16 |

The two `exports:` lines exist so the runner can inject those services. They are
harmless to leave — an unused export changes nothing at runtime.

### Tier C — clock injection across nine services

This is the only change that reaches into normal request paths. Each service
gained a `ClockService` constructor parameter and had bare `new Date()` /
no-argument date helpers swapped for clock reads.

| File | Call sites |
|---|---|
| `src/modules/booking/booking.service.ts` | 7 |
| `src/modules/booking/intraday.service.ts` | 7 (incl. 1 `onAdvance` registration) |
| `src/modules/ai/ai.service.ts` | 6 |
| `src/modules/gps/gps.service.ts` | 4 (incl. 1 `onAdvance` registration) |
| `src/modules/pod/pod.service.ts` | 2 |
| `src/modules/settings/settings.service.ts` | 2 |
| `src/modules/status/status.service.ts` | 1 |
| `src/modules/pickup-proof/pickup-proof.service.ts` | 1 |
| `src/modules/route/route.service.ts` | 1 |

Twelve `*.spec.ts` files gained `ClockService` in their testing-module
providers. No test assertions changed.

`route.service.ts` also **lost** code: a `.sandbox-date` file override that
faked "today" for rider routes and nothing else. See §4.

### Tier D — not simulation-specific, keep these

These fix gaps that existed independently of the harness. Removing the harness
should not remove them.

| Change | Why it stands alone |
|---|---|
| `RiderProfileRepository.create()` (+ memory, postgres, `AppStore.createRiderProfile`) | riders could not be created anywhere in the API; only the boot seed script's raw SQL made one |
| `RiderProfileRepository.updateCoverageZone()` (+ both impls, `AppStore.updateRiderCoverageZone`) | `coverage_zone` was read in three places and written in none |
| `PATCH /admin/riders/:id/coverage-zone` (`rider.controller.ts`, `rider.service.ts`, `dto/set-coverage-zone.dto.ts`) | admins had no way to configure which areas a rider serves |

---

## 3. Removal levels

### Level 0 — disable (the default; nothing to do)

Leave `SIMULATION_ENABLED` unset in production. Confirm with:

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://<host>/simulation
```

`404` means the module is not registered. Anything else means the flag is on.

Also confirm no offset is stored, which would matter if the flag were ever
turned on later:

```sql
SELECT value FROM system_config WHERE key = 'simulation_offset_ms';
```

### Level 1 — remove the harness, keep the clock

Removes the seeder, endpoints, panel and CLI. Leaves clock injection in place,
which is inert at offset 0 and is a normal, testable design regardless.

```bash
cd backend
rm -rf src/modules/simulation test/simulation-*.e2e-spec.ts \
       test/postgres/simulation-teardown.pg-spec.ts scripts/simulate.js
```

Then:

1. `src/app.module.ts` — delete the `SimulationModule` import and the
   `...(process.env.SIMULATION_ENABLED === 'true' ? [SimulationModule] : [])`
   line. Keep `ClockModule`.
2. `nest-cli.json` — remove the `assets` and `watchAssets` entries.
3. `package.json` — remove the five `sim:*` scripts.
4. `.env.example` — remove the simulation block.
5. `pod.module.ts` / `pickup-proof.module.ts` — optionally drop the `exports:`
   lines added for the runner.
6. §5 for the database.

Then `npm run build && npx jest && npx jest --config ./test/jest-e2e.json`.

### Level 2 — full removal including the clock

Everything in Level 1, plus:

```bash
rm -rf src/common/clock
```

Then in each of the nine services in Tier C:

- remove the `ClockService` import and the constructor parameter
- `this.clock.now()` → `new Date()`
- `philippineDateKey(this.clock.now())` → `philippineDateKey()`
- `philippineDayOfWeek(this.clock.now())` → `philippineDayOfWeek()`
- `philippineHourOfDay(this.clock.now())` → `philippineHourOfDay()`
- `isPastDailyCutoff(cutoffTime, this.clock.now())` → `isPastDailyCutoff(cutoffTime)`
- `earliestBookablePickupDate(cutoffTime, this.clock.now())` → `earliestBookablePickupDate(cutoffTime)`
- `this.clock.now().getTime()` → `Date.now()`
- delete the two `this.clock.onAdvance(...)` registrations in `gps.service.ts`
  and `intraday.service.ts` (the `setInterval` sweeps beside them stay)

Then remove `ClockService` from the twelve spec providers arrays, and
`ClockModule` from `app.module.ts`.

The date helpers in `common/utils/philippine-time.ts` and `booking-cutoff.ts`
already defaulted their `now` parameter to `new Date()` before this work, so
they need no changes at either level.

To find every remaining site:

```bash
grep -rn "clock" backend/src --include="*.ts" | grep -v node_modules
```

---

## 4. `route.service.ts` — code that was deleted, not added

`RouteService.riderToday()` previously read a `.sandbox-date` file from the
working directory, falling back to a `DEV_DATE_OVERRIDE` env var, to decide what
"today" meant — for rider routes only. Every other date-aware surface in the
system disagreed with it. It was replaced by:

```ts
const today = philippineDateKey(this.clock.now());
```

If you go to Level 2, use the clock-free form rather than restoring the file
hack:

```ts
const today = philippineDateKey();
```

`DEV_DATE_OVERRIDE` was removed from `.env.example` at the same time. Nothing
reads it any more. The old `scripts/sandbox.ts` still *writes* `.sandbox-date`;
it has a deprecation banner explaining that the file is now inert.

---

## 5. The database change — the part a file deletion does not undo

`db/migrations/0004_simulation_isolation.sql` adds:

- a partial index `profiles_test_run_id_lookup_idx`
- a function `renier_current_test_run_id()`
- `ENABLE`/`FORCE ROW LEVEL SECURITY` plus one policy per tagged table on 13
  tables

### Deleting the migration file does nothing

`scripts/migrate.js` is **forward-only** and tracks applied files in
`schema_migrations`. Once `0004` has run on a database, removing the file leaves
the policies in place and the row in `schema_migrations`.

### Do not create `0005_*.sql` as a rollback unless you intend it to run

`main.ts` runs migrations at boot unless `MIGRATE_ON_BOOT=false`, and
`migrate.js` applies every `.sql` in the directory in sorted order. Dropping a
rollback file into `db/migrations/` means it executes on the next deploy of
**every** environment, including ones where you wanted RLS kept.

### If `0004` was never applied to production

Nothing to undo. Delete the file and confirm:

```sql
SELECT name FROM schema_migrations WHERE name LIKE '0004%';
```

No rows means it never ran there.

### If it was applied and you want it gone

Run this by hand against that database, or commit it as a numbered migration
only once you have decided every environment should get it:

```sql
BEGIN;

DO $$
DECLARE
  target TEXT;
  tagged_tables TEXT[] := ARRAY[
    'orders', 'stops', 'batches', 'order_status_history',
    'proof_of_delivery', 'proof_of_pickup', 'ratings', 'notifications',
    'device_tokens', 'rider_locations', 'ai_training_data', 'remittances',
    'profiles'
  ];
BEGIN
  FOREACH target IN ARRAY tagged_tables LOOP
    IF to_regclass(target) IS NULL THEN CONTINUE; END IF;
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I',
                   target || '_test_run_scope', target);
    EXECUTE format('ALTER TABLE %I NO FORCE ROW LEVEL SECURITY', target);
    EXECUTE format('ALTER TABLE %I DISABLE ROW LEVEL SECURITY', target);
  END LOOP;
END
$$;

DROP FUNCTION IF EXISTS renier_current_test_run_id();
DROP INDEX IF EXISTS profiles_test_run_id_lookup_idx;

DELETE FROM schema_migrations WHERE name = '0004_simulation_isolation.sql';

COMMIT;
```

Deleting the `schema_migrations` row is what lets a future re-application work.
Leave it in place if you are removing the policies permanently.

### Why it is safe to leave applied

The policy is permissive by design: it is a no-op unless a connection sets
`renier.test_run_id`. Nothing in the application sets that setting today — the
tag travels through `AsyncLocalStorage`, not a Postgres GUC. The policies are
therefore dormant infrastructure that a future scoped-read feature can switch
on. Leaving them costs nothing at runtime.

Confirm what a database currently has:

```sql
SELECT tablename, rowsecurity FROM pg_tables
 WHERE schemaname = 'public' AND rowsecurity = true;

SELECT tablename, policyname FROM pg_policies WHERE schemaname = 'public';
```

---

## 6. Seeded data is separate from the code

Removing the harness does not remove rows it wrote. Tear those down **before**
removing the code, while the endpoint still exists:

```bash
node scripts/simulate.js teardown --tag <run-tag>
```

If the code is already gone, delete by tag directly. Note this is the *tag-only* form. It is enough when nobody used the seeded data
by hand; if they did, use the reachability SQL in
`src/modules/simulation/teardown.ts` instead, or a foreign key violation will
abort the transaction. Children before parents; `profiles` last, because
`addresses` and `rider_profiles` cascade from it:

```sql
BEGIN;
DELETE FROM ratings              WHERE test_run_id = 'your-tag';
DELETE FROM proof_of_delivery    WHERE test_run_id = 'your-tag';
DELETE FROM proof_of_pickup      WHERE test_run_id = 'your-tag';
DELETE FROM remittances          WHERE test_run_id = 'your-tag';
DELETE FROM ai_training_data     WHERE test_run_id = 'your-tag';
DELETE FROM notifications        WHERE test_run_id = 'your-tag';
DELETE FROM device_tokens        WHERE test_run_id = 'your-tag';
DELETE FROM rider_locations      WHERE test_run_id = 'your-tag';
DELETE FROM order_status_history WHERE test_run_id = 'your-tag';
DELETE FROM stops                WHERE test_run_id = 'your-tag';
DELETE FROM batches              WHERE test_run_id = 'your-tag';
DELETE FROM orders               WHERE test_run_id = 'your-tag';
DELETE FROM profiles             WHERE test_run_id = 'your-tag';
COMMIT;
```

Find what exists first:

```sql
SELECT test_run_id, count(*) FROM orders GROUP BY 1 ORDER BY 2 DESC;
SELECT test_run_id, count(*) FROM profiles WHERE test_run_id IS NOT NULL GROUP BY 1;
SELECT email FROM profiles
 WHERE email LIKE '%@renier.test' OR email LIKE '%@seed.renier.test';
```

Seeded accounts are always `*@renier.test` (`*@seed.renier.test` before the
seeder switched to name-based logins) with contact numbers starting
`0999000`, so they are identifiable even if a tag is lost.

`rider_profiles` and `addresses` have no `test_run_id` column; both cascade from
`profiles`.

Also clear the clock offset if the harness was ever enabled on that database:

```sql
DELETE FROM system_config
 WHERE key IN ('simulation_offset_ms', 'simulation_offset_by', 'simulation_offset_at');
```

---

## 7. Pre-existing issue, not introduced here

While wiring the run tag through, I found this in `HEAD` — it predates this
work and is unrelated to whether the harness is installed.

`main.ts` reads an `X-Test-Run-Id` request header from **any** caller,
unauthenticated, in every environment. `BookingService.validateBookingDates()`
then relaxes the earliest bookable pickup date when a tag is present:

```ts
const minimumPickupDate = getCurrentTestRunId()
  ? today
  : earliestBookablePickupDate(cutoffTime, this.clock.now());
```

So any client that sends `X-Test-Run-Id: anything` can book same-day and bypass
the daily cutoff in production, and their rows are written tagged. Worth
deciding on separately — the fix is to gate the header on an admin role or an
environment flag. I have not changed it, because changing it would alter
production booking behaviour, which is outside what you asked for here.

---

## 8. Verification after any removal level

```bash
cd backend
npm run build
npx jest
npx jest --config ./test/jest-e2e.json --runInBand
```

Baseline as of this work: **142 unit tests pass**, and e2e is **69 passing with
3 failures**, all three in `directions-api.e2e-spec.ts`, which calls the live
Google Directions API and the public OSRM server. Those three were failing
before this work and are unrelated to it.

At Level 1 and above, `test/simulation-*.e2e-spec.ts` are deleted, so expect the
e2e count to drop by 27.
