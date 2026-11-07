# Simulation harness

Seeded test data and a movable clock for staging, so time-triggered behaviour
can be tested in seconds instead of waited out — without deleting anything that
was already there.

**Walking through it for the first time?** Start with
[TUTORIAL-SIMULATION-HARNESS.md](../tutorials/TUTORIAL-SIMULATION-HARNESS.md).
This file is the reference: what each piece is and why it works the way it does.

Four pieces:

| Piece | Where |
|---|---|
| Simulated clock | `backend/src/common/clock/clock.service.ts` |
| Scenario seeder | `backend/src/modules/simulation/scenario.runner.ts` |
| Restore points | `backend/src/modules/simulation/restore-point.ts` |
| Control panel | `GET /simulation` (served by the API itself) |

The panel's JavaScript is served separately at `GET /simulation/app.js`. It
cannot be inlined: `app.use(helmet())` sets `script-src 'self'`, which blocks
inline execution, and the failure is silent — the page renders and the buttons
simply do nothing. `test/simulation-enabled.e2e-spec.ts` asserts both that the
page references the external file and that it contains no inline script.

## Enabling it

```bash
SIMULATION_ENABLED=true
```

With the flag off — the default, and the only correct value in production —
the simulation module is never registered, so every `/simulation` route returns
404. That is asserted by `test/simulation-disabled.e2e-spec.ts`, which is the
layer that catches a misconfigured environment variable.

The clock offset is forced to zero whenever the flag is off, so a leftover
`system_config.simulation_offset_ms` row cannot bend time in an environment
where simulation is switched off.

## Using it

Open `https://<host>/simulation`, sign in as an admin, and you get:

- **Clock** — real vs simulated time, drift, one-click `+1h / +6h / +1d / +3d /
  +7d`, absolute jump, reset. Each jump reports what catch-up work ran.
- **Restore point** — start a simulation, roll the whole thing back, or close
  it and keep the changes. See [Restore points](#restore-points).
- **Seed a scenario** — run tag, visibility, size knobs, dry-run toggle,
  teardown. See [Visibility](#visibility-why-seeded-orders-may-not-appear).
- **Run log** — live progress of the background seeding job.
- **State** — order counts by status, batches for the simulated day, per-rider
  load, pending approvals, counts by run tag, and how many orders are hidden
  by a run tag.
- **Seeded accounts** — every seeded login and its password.

The same operations from a terminal:

```bash
export SIM_API_URL=https://renier-api-staging.up.railway.app
export SIM_ADMIN_EMAIL=admin@renierexpress.local
export SIM_ADMIN_PASSWORD=...

node scripts/simulate.js seed --tag sim-2026-09-08-a --dry-run
node scripts/simulate.js seed --tag sim-2026-09-08-a
node scripts/simulate.js seed --tag sim-2026-09-08-a --visibility live
node scripts/simulate.js advance --days 1
node scripts/simulate.js state
node scripts/simulate.js teardown --tag sim-2026-09-08-a

node scripts/simulate.js start --label "before the insertion test"
node scripts/simulate.js points
node scripts/simulate.js rollback
node scripts/simulate.js release
```

The CLI holds no seeding logic — it calls the same endpoints the panel calls,
so the two cannot drift apart.

## Visibility: why seeded orders may not appear

A seeding run has to choose whether its rows carry the run tag, and the choice
decides whether you can see them.

| | `tagged` (API default) | `live` (panel default) |
|---|---|---|
| `orders.test_run_id` | the run tag | `NULL` |
| Visible in the admin app, Swagger, reports | **no** | yes |
| Removed by `teardown --tag` | yes | **no** |
| Undone by rolling a restore point back | yes | yes |

The reason tagged rows are invisible is the scoping that makes teardown
provable in the first place. Every repository list matches `test_run_id IS NULL`
unless the request carries `X-Test-Run-Id`, and the only thing that sends that
header is the seeder itself — plus a mobile build with `TEST_RUN_ID` baked into
`mobile/.env`, which nobody does in practice because the tag changes every run.

So a tagged run reporting `booked 168 order(s)` next to an admin dashboard
reporting none is not a failed seed. It is both halves working as designed and
nothing saying so. Three places now say so: the run log opens with a warning
naming the mode and its consequence, the panel's Visibility selector explains
each option, and `GET /simulation/state` returns `orders.hiddenByTag` which the
panel's state line calls out.

Choose `live` when the point of the exercise is to *look at* the data — a demo,
a screenshot, a walkthrough of the admin screens. Choose `tagged` when the
point is to exercise the API and then delete the evidence. Live mode is refused
unless a restore point is open, since rolling that back is the only undo it
has; the panel offers to open one for you.

## Restore points

Teardown answers "delete the rows the seeder wrote". A restore point answers
the other question: **put the database back the way it was.**

The difference matters because the interesting work in a simulation is usually
done by hand. Confirm a batch, suspend a member, capture proof against an order
that already existed — none of those rows carry a run tag, none ever will, and
no scoped delete can recover their previous contents because nothing recorded
them.

```
POST /simulation/restore-points              { label }
GET  /simulation/restore-points
POST /simulation/restore-points/:id/rollback  { confirmLabel }
POST /simulation/restore-points/:id/release
```

While a restore point is open, an `AFTER ... FOR EACH ROW` trigger on every
operational table writes the previous contents of each changed row into
`simulation_journal`. Rolling back walks that journal backwards and applies the
inverse of each entry: an insert is deleted, an update and a delete are
restored from their before-image. Releasing throws the journal away and keeps
the changes.

Three properties a snapshot-and-restore would not give:

- **It captures writes the harness does not make.** A rider's handset, the
  admin app, Swagger and a `psql` session all go through the same triggers.
- **It touches only rows that actually changed**, so it cannot revert work
  someone else did before the window opened.
- **It needs no tooling in the image** — no `pg_dump`/`pg_restore` — and no
  downtime.

The triggers are attached when a window opens and dropped when it closes, so an
environment with no open restore point carries no overhead at all. At most one
window may be open, enforced by a partial unique index: two overlapping
journals would each hold a partial before-image of the same row and neither
could be applied alone.

### How a rollback stays safe

- **One transaction.** Never a `TRUNCATE`.
- **The window is closed before a single row is touched**, so the undo is not
  journalled into the log it is draining. Closing it is enough: the trigger
  reads the open restore point per row and records nothing once there is none.
  Detaching the triggers happens *after* the commit, deliberately — `DROP
  TRIGGER` takes an `ACCESS EXCLUSIVE` lock on each tracked table, so inside
  the transaction a concurrent writer (a handset posting GPS, the clock's own
  write-through landing a moment late) deadlocks the rollback and takes the
  whole replay with it. The detach is bounded by a 3s `lock_timeout` and safe
  to fail: a trigger with no open window records nothing anyway.
- **Foreign keys suspended** via `session_replication_role = 'replica'`
  (`SET LOCAL`, so it lapses with the transaction). The undo re-creates rows in
  the exact reverse of the order they were removed, which only ever passes
  through states the forward path also passed through — but a per-statement FK
  check cannot know that. Needs superuser; without it the rollback still runs
  and the response says `foreignKeysSuspended: false` so the operator knows to
  check the result.
- **Typed confirmation.** `confirmLabel` must match the label exactly, and the
  panel makes you type it.
- **Tables with no primary key are not tracked.** Every tracked table has one
  today; the guard is for the day one is added without.

### What a rollback does not restore

- **`schema_migrations` is deliberately untracked.** Reverting the bookkeeping
  row for a migration without reverting its DDL would make the runner re-apply
  a migration that has already run.
- **Uploaded files.** Proof-of-delivery photos in object storage stay where
  they are; the rows pointing at them go.
- **Sent email and push notifications.** Already gone.
- **Sequences** advance and do not come back, so reference codes are not
  reused. `reference_code_counters` *is* tracked, so the date-keyed counters do
  revert.

Two tables are cached in the process rather than read per request —
`system_config` and `notification_preferences` — so the rollback rebuilds those
caches from the database afterwards. The simulated clock is additionally set
back from the offset the restore point recorded at open, rather than from the
journal: `setSystemConfig` persists through a fire-and-forget write, so the row
behind a clock move lands moments after the move, and a rollback arriving in
between would never see it. The restore point already knows what the clock
read, which is both simpler and not a race.

### With the flag off

The triggers are schema state, so they outlive the process that attached them.
`SimulationJournalGuardService` is registered by `AppModule`
**unconditionally** — outside `SimulationModule` — and detaches them on any
boot where `SIMULATION_ENABLED` is not `true`, releasing any window that was
left open. Without that, flipping the flag off, promoting staging, or restoring
a dump elsewhere would leave the journal growing forever with nothing able to
turn it off. Same shape as `ClockService` forcing its offset to zero: disabled
has to mean disabled, not merely unreachable.

An open window is *released*, not rolled back. An automatic rollback at boot
would revert real work on the strength of an environment variable, which is not
a decision a process start gets to make.

## What the clock does and does not move

It moves **business time**: booking cutoffs, batch and scheduled dates,
intra-day insertion expiry, GPS retention, reference-code date keys, and the
rider's "today" route.

It deliberately does not move **infrastructure time**: JWT `iat`/`exp`, bcrypt,
migrations, and database column defaults. Jumping token expiry along with the
business date would either sign you out mid-test or mint a token valid for
months.

This is the same split core banking systems draw between a *business date* and
a *system timestamp*.

### Reaching the mobile app

Moving the clock used to change nothing a tester could see in the app, because
the app never asked. Every date on screen came from the handset:
`philippineToday()` fed the admin dashboard's "Today", the order and batch date
filters, the analytics range, every date picker's default and the rider's route
day. An admin could jump the server three days forward, watch the panel report
the new date, and still see the real one everywhere.

So the backend states the drift and the app follows it:

| | |
|---|---|
| `X-Simulated-Clock-Offset-Ms` | on every response, while `SIMULATION_ENABLED=true` |
| `backend/src/common/simulation-request.middleware.ts` | sets it |
| `ApiClient._send` | reads it off every response, success or 4xx |
| `mobile/lib/utils/simulated_clock.dart` | holds it; `SimulatedClock.now()` |
| `philippineNow()` | reads `SimulatedClock.now()`, not `DateTime.now()` |

Nothing to configure and nothing to rebuild: the offset arrives on the next
poll. In production the header is never sent, the offset stays zero, and
`SimulatedClock.now()` is exactly `DateTime.now()`. A missing header is read as
*no drift* rather than *no information*, so the offset cannot survive a switch
to a host where simulation is off.

The same business/infrastructure split applies on the client. Dates, cutoffs,
expiry countdowns and proof-capture timestamps follow the simulated clock;
cache TTLs, local ids, retry backoff and notification ids keep using
`DateTime.now()`, because moving those breaks the mechanics rather than the
scenario.

`SimulatedClockBanner` shows a red banner on all three role home screens
whenever the offset is non-zero, naming the date the app believes it is. A
silently shifted date is worse than a clock that does not move: every date on
screen is confidently wrong with nothing explaining why.

### Catch-up work

Jumping three days forward passes thousands of sweep intervals without any of
them firing. Modules register catch-up handlers with the clock:

| Handler | What it does |
|---|---|
| `intraday.expireOverdueInsertions` | auto-declines timed-out insertion requests |
| `gps.pruneOldLocations` | prunes rider locations past the retention window |

Every advance runs all of them and reports the result. `POST /simulation/tick`
runs them without moving time.

Batch generation is admin-triggered rather than scheduled, so a day rollover has
no hidden effects — the seeder performs those actions explicitly.

## What gets seeded

**Six riders**, spanning all five rider-matching buckets and all seven coverage
areas, three leaning toward each hub:

| Rider | Zones | Bucket |
|---|---|---|
| Ariel Bautista | Bulacan | `bulacan` |
| Noel Villanueva | Bulacan, Pampanga | `bulacan` |
| Dennis Ramos | North Metro, Caloocan, Valenzuela | `north_metro` |
| Joel Mercado | Central Metro, Quezon, Pasig | `central_metro` |
| Ramon Salazar | Makati, BGC, Taguig | `makati_bgc` |
| Elmer Aquino | South Metro, Laguna, Cavite | `south_metro` |

`fixtures/riders.spec.ts` asserts each rider buckets where the roster claims and
that both hubs have a strong candidate, so a keyword-table change that silently
re-buckets a rider fails the build.

**Members** — 15 by default, most approved, two left pending and one rejected so
the approvals queue is not empty. Each gets saved addresses drawn from real
Philippine locations.

**Orders** — booked day by day across the simulated window. Past days settle
completely (delivered, with a handful returned, cancelled or failed). The
current day is left deliberately mid-flight across `assigned` through
`out_for_delivery`. Future days stay as pending bookings. About 40% are COD, and
roughly one delivery in twenty comes up short with a recorded shortfall reason,
so reconciliation has a real exception to surface.

**Where** — `metroSharePercent` (0-100, default 50; panel field **Metro Manila %**,
CLI `--metro-share`) sets the share of bookings that run Metro Manila to Metro
Manila (North Metro, Central Metro, Makati / BGC). The rest stay inside the
provinces (Bulacan, Pampanga, Laguna, Cavite). The split is exact across the
run, not random: after n bookings exactly `floor(n * share / 100)` are Metro,
interleaved with the provincial ones, and within each kind the seeded riders
take turns so every one still gets work. Members' saved addresses lean the same
way. The run counts report `metroOrders` next to `orders`.

Changing the split changed how the PRNG stream is consumed, so a seed number
from before this option no longer reproduces the same data. A database that
still holds old-format accounts (`member01@seed.renier.test`, `r1@...`) has them
reused, with a warning in the run log, rather than duplicated; roll back or
tear down to get name-based logins.

Logins are the person's name on the `@renier.test` domain, first name dot the
rest of the name run together, all with the password `SeedPass123!`:
`maria.santos@renier.test`, `cynthia.delacruz@renier.test`,
`ariel.bautista@renier.test` (rider).

### Determinism

Every run takes a PRNG seed (default `20260908`) and prints it in the run log.
The same tag and seed produce the same data, so a bug someone hit yesterday can
be reproduced exactly.

## Not being destructive

Layered, so no single mistake is enough:

1. **Tagging.** The runner wraps the whole scenario in the request context that
   already carries `test_run_id`, so every row written inherits the tag —
   including rows written by services the runner calls but does not control.
2. **Reachability teardown.** Deletes the seeded *world*, not just rows
   carrying the label — anything belonging to a seeded order, stop, batch or
   rider goes too, however it was created. This matters because the tag comes
   from the `X-Test-Run-Id` header and nothing but the seeder sends it, so
   every action you take through the app against seeded data lands untagged.
   With `proof_of_delivery.order_id` and `orders.sender_id` being `NO ACTION`
   rather than `CASCADE`, a tag-only delete does not merely leave those rows
   behind — it aborts the whole teardown on a foreign key violation. Real rows
   that merely *point at* seeded ones (a real order naming a seeded recipient,
   a real stop in a batch assigned to a seeded rider) are detached, not
   deleted. `profiles` stays strictly tag-scoped: widening it is how a scoped
   delete would reach a real account. All in one transaction, never a
   `TRUNCATE`. See `src/modules/simulation/teardown.ts` and its
   `test/postgres/simulation-teardown.pg-spec.ts`.
3. **Tag floor.** A tag under 8 characters is refused outright. An empty or
   short tag is how a scoped delete turns into a table wipe.
4. **Typed confirmation.** The panel makes you type the tag; the endpoint
   requires `confirmTag` to match `tag`.
5. **Row Level Security** (`0004_simulation_isolation.sql`). A connection that
   sets `renier.test_run_id` can only see and write rows carrying that tag. This
   turns "the repositories are careful" into "the database will not allow it".
   With the setting unset — all ordinary traffic — the policy is a no-op.
6. **Reserved namespaces.** Seeded emails end in `@renier.test` (formerly
   `@seed.renier.test`) and seeded phone numbers start `0999000`, so seeded
   data is recognisable by eye. The domain is generic, so the panel's Seeded
   accounts list requires both the domain and the phone prefix before it
   treats an account as seeded.
7. **Loud clock.** The panel shows a red banner and names who moved the clock
   and when, read from `system_config`; the mobile app shows one too, on every
   role's home screen.
8. **Restore points.** An undo for everything the window covers, including the
   hand-made changes teardown cannot reach. See
   [Restore points](#restore-points).
9. **Gated read scoping.** `X-Test-Run-Id` is only read while
   `SIMULATION_ENABLED` is on. Left ungated it is a way for any caller in
   production to send one header and have every list come back empty, since the
   repositories then match `test_run_id = <tag>` and no real row carries one.

No device tokens are seeded: with Firebase configured, fake tokens would produce
a stream of invalid-registration errors for no benefit.

## Cost

Roughly 10–15 seconds per simulated day, dominated by the Python clustering and
route-optimization subprocesses that batch generation shells out to. The default
14-days-back plus 3-days-ahead scenario therefore takes a few minutes. Seeding
runs in the background and the panel polls it — the request returns immediately.

## Known gaps

- The clock offset is **global to the process**. If two people use staging at
  once, one person's `+3d` moves it for both. The panel names who moved it,
  which makes that survivable but not invisible. Per-object clocks (the Stripe
  test-clock model) would fix it properly and are a much larger change.
- Teardown and restore points require `PERSISTENCE_MODE=postgres`. In memory
  mode a restart is the teardown.
- A restore point is global, like the clock. Two people on staging at once
  share one window, and either can roll it back on the other.
- A long window on a busy environment journals every row change, including GPS
  pings. Nothing prunes it; roll back or release when you are done.
- Runs are tracked in process memory, so the run log for an in-progress seed is
  lost if the API restarts mid-run. The seeded rows are not — they are already
  committed and still carry their tag.

## Replaced

`backend/scripts/sandbox.ts` and `sandbox-gui.ts` are superseded. They talk to
Supabase (so they do not work against Postgres staging at all), and their `end`
command deletes everything created after the session started, including other
people's work. `sandbox.ts` also wrote a `.sandbox-date` file that `RouteService`
read to fake "today" for rider routes and nothing else; that reader is gone,
replaced by the clock, so the file now does nothing.
