# Simulation harness

Seeded test data and a movable clock for staging, so time-triggered behaviour
can be tested in seconds instead of waited out — without deleting anything that
was already there.

Three pieces:

| Piece | Where |
|---|---|
| Simulated clock | `backend/src/common/clock/clock.service.ts` |
| Scenario seeder | `backend/src/modules/simulation/scenario.runner.ts` |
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
- **Seed a scenario** — run tag, size knobs, dry-run toggle, teardown.
- **Run log** — live progress of the background seeding job.
- **State** — order counts by status, batches for the simulated day, per-rider
  load, pending approvals, counts by run tag.
- **Seeded accounts** — every seeded login and its password.

The same operations from a terminal:

```bash
export SIM_API_URL=https://renier-api-staging.up.railway.app
export SIM_ADMIN_EMAIL=admin@renierexpress.local
export SIM_ADMIN_PASSWORD=...

node scripts/simulate.js seed --tag sim-2026-09-08-a --dry-run
node scripts/simulate.js seed --tag sim-2026-09-08-a
node scripts/simulate.js advance --days 1
node scripts/simulate.js state
node scripts/simulate.js teardown --tag sim-2026-09-08-a
```

The CLI holds no seeding logic — it calls the same endpoints the panel calls,
so the two cannot drift apart.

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

All logins use the password `SeedPass123!` on the `@seed.renier.test` domain.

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
6. **Reserved namespaces.** Seeded emails end in `@seed.renier.test` and seeded
   phone numbers start `0999000`, so seeded data is recognisable by eye.
7. **Loud clock.** The panel shows a red banner and names who moved the clock
   and when, read from `system_config`.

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
- Teardown requires `PERSISTENCE_MODE=postgres`. In memory mode a restart is the
  teardown.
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
