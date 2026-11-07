# Simulation harness — walkthrough

How to put realistic data into staging, drive it through a day or a week in a
few minutes, and then put the database back exactly as you found it.

This is the tutorial. For why each piece works the way it does, see
[SIMULATION-HARNESS.md](../testing/SIMULATION-HARNESS.md). It supersedes
[TUTORIAL-SEED-SANDBOX.md](TUTORIAL-SEED-SANDBOX.md), which drives the old
Supabase sandbox scripts and does not work against Postgres staging at all.

**Panel:** <https://renier-api-staging.up.railway.app/simulation>
**Sign in as:** `admin@renierexpress.local` / `admin123`

---

## What changed from the old harness

If you used this before, three things are different and the first two are the
reasons you may have thought it was broken.

| Then | Now |
|---|---|
| Seeded orders never appeared in the admin app | Seed with **Visibility: Live** and they appear everywhere |
| Moving the clock changed nothing you could see in the app | The app follows the simulated clock and shows a red banner |
| Teardown by tag was the only undo, and it could not reach anything you did by hand | **Restore points** undo the whole session, hand-made changes included |

---

## The five-minute version

1. Open the panel and sign in as admin.
2. **Restore point** → label it (`demo run`) → **Start simulation**.
   The rail turns red: `RECORDING · 0 change(s)`.
3. **Seed a scenario** → tag `demo-2026-10-04`, Visibility **Live**, untick
   *Dry run* → **Start run**. Watch the run log; a 14-day scenario takes a few
   minutes.
4. Open the mobile app as admin. The seeded orders, batches, riders and
   approvals are all there.
5. Break things. Confirm batches, suspend members, capture proof, move the
   clock, book intra-day insertions.
6. Back in the panel: **Roll back to this point** → type the label to confirm.

Everything from step 2 onward is gone, including the things you did by hand in
step 5. Anything that was in staging before step 2 is untouched.

---

## Step 1 — Open a restore point first

This is the habit to build. A restore point is the only thing that can undo
work you do *through the app*, and it only records changes made after it opens.

```
Restore point ─ the start and end of a simulation
┌──────────────────────────────────────────────────────────┐
│ What this restore point marks                            │
│ [ before the intra-day insertion test              ]     │
│ [ Start simulation ] [ Roll back ] [ Keep changes ]      │
└──────────────────────────────────────────────────────────┘
```

From the terminal instead:

```bash
cd backend
export SIM_API_URL=https://renier-api-staging.up.railway.app
export SIM_ADMIN_EMAIL=admin@renierexpress.local
export SIM_ADMIN_PASSWORD=...

node scripts/simulate.js start --label "before the intra-day insertion test"
```

While it is open, the previous contents of every changed row are recorded — no
matter who changes it. The seeder, the admin screens, a rider's handset,
Swagger, a `psql` session. The rail chip counts the recorded changes so you can
see it working.

Only one restore point can be open at a time. If someone else left one open,
the panel tells you, and you should ask them before touching it.

---

## Step 2 — Choose a visibility, then seed

This is the setting that used to make a successful run look like a failed one.

| | **Live** | **Tagged** |
|---|---|---|
| Shows up in the admin app, Swagger, reports | **yes** | no |
| Removed by *Tear down this tag* | no | yes |
| Removed by rolling the restore point back | yes | yes |
| Needs an open restore point | yes | no |

**Pick Live** when the point is to *look at* the data — a demo, screenshots, a
walkthrough of the admin screens, checking a layout against real volume.

**Pick Tagged** when the point is to exercise the API and then delete the
evidence, and you want teardown rather than a rollback to do it.

Tagged rows are invisible on purpose: every list in the API reads
`test_run_id IS NULL` unless the request sends `X-Test-Run-Id`, and the only
thing that sends that header is the seeder itself. That is why a tagged run
reporting `booked 168 order(s)` sits next to a dashboard reporting none. It is
not a failed seed. The panel's state line now says so explicitly, and the run
log opens with a warning naming the mode.

```bash
node scripts/simulate.js seed --tag demo-2026-10-04 --visibility live
node scripts/simulate.js seed --tag demo-2026-10-04 --dry-run   # plan only
```

### The knobs

| Field | Default | Notes |
|---|---|---|
| Run tag | — | 8–64 chars, lowercase/digits/hyphens. Still required in Live mode; it labels the run in the log |
| Days back | 14 | Simulated days of settled history before "today" |
| Days ahead | 3 | Future bookings, left pending |
| Members | 15 | Most approved, two pending, one rejected, so the approvals queue is not empty |
| Orders/day | 12 | |
| Metro Manila % | 50 | Share of bookings that run Metro Manila to Metro Manila; the rest stay in the provinces |
| PRNG seed | 20260908 | Same tag + seed reproduces the same data exactly |
| Dry run | on | Writes nothing, reports planned counts. **Untick it to actually seed** |

Budget roughly **10–15 seconds per simulated day** — most of it the Python
clustering and route-optimisation subprocesses. The default 14-back/3-ahead
scenario takes a few minutes. Seeding runs in the background; the panel polls
it, so you can close the tab.

### What you get

Six riders spanning every coverage bucket, members with saved addresses, and
orders booked day by day: past days settle completely (delivered, with a
handful returned, cancelled or failed), **today is left deliberately
mid-flight** across `assigned` → `out_for_delivery` so every in-progress screen
has live data, and future days stay pending. About 40% are COD, and roughly one
delivery in twenty comes up short with a recorded shortfall reason so
reconciliation has a real exception to surface.

Seeded logins are the person's name on `@renier.test` (Maria Santos is
`maria.santos@renier.test`) with password `SeedPass123!` —
the **Seeded accounts** table in the panel lists every one. Seeded phone
numbers start `0999000`, so seeded data is recognisable by eye.

---

## Step 3 — Move the clock, and see it in the app

```
Clock
Real now 2026-10-04 08:12    Simulated now 2026-10-07 08:12    Drift +3d 00:00
[+1 hour] [+6 hours] [+1 day] [+3 days] [+7 days] [−1 hour]
[Tick only] [Reset to real time]
Jump to an absolute time (PH) [ 2026-10-10 09:00 ] [Jump]
```

Every jump reports the catch-up work it ran — expiring overdue intra-day
insertion requests, pruning GPS rows past retention — because jumping three
days forward passes thousands of sweep intervals without any of them firing.
**Tick only** runs that work without moving time.

**The app follows along now.** Pull to refresh on any screen and the dates move
with the server: the dashboard's "Today", the order and batch date filters, the
analytics range, every date picker's default, the rider's route day. A red
banner appears on all three role home screens naming the date the app believes
it is. Nothing to rebuild, nothing to configure — the offset rides along on
every API response.

What the clock moves is **business time**: booking cutoffs, batch and scheduled
dates, intra-day expiry, GPS retention, reference-code date keys. It
deliberately does **not** move infrastructure time — JWT expiry, bcrypt,
migrations, database column defaults — so a long jump will not sign you out
mid-test.

The offset is global to the process. If two people are on staging at once, your
`+3d` moves it for both of you; the panel names who moved it and when.

> **Reset the clock when you are done**, even if you are about to roll back.
> A rollback resets it too, but a released window leaves it where you put it.

---

## Step 4 — Do the actual testing

Use the app normally. Everything you do is being recorded.

A few scenarios worth running while the clock is yours:

| Scenario | How |
|---|---|
| Daily cutoff behaviour | Jump past 20:00 PH, then try a same-day booking as a member |
| Intra-day insertion expiry | Create one, then `+1 hour` and watch it auto-decline |
| Day rollover | `+1 day`, then generate batches for the new simulated date |
| GPS retention | `+3 days` and check the pruned-row count in the catch-up report |
| A week of analytics | `+7 days` after a 14-day seed, then open the admin analytics screens |

---

## Step 5 — Roll back, or keep it

### Roll back — undo the whole session

```bash
node scripts/simulate.js rollback
```

Or in the panel, **Roll back to this point**; you have to type the label to
confirm. It replays the journal backwards in one transaction: inserts are
deleted, updates and deletes are restored from their previous contents. The run
log reports what came back:

```
Rolled back to "demo run" — 228 row change(s) reverted

  stops: 41
  orders: 36
  notifications: 37
  order_status_history: 26
  ...
```

Rows that were not changed inside the window are never touched. A member you
suspended by hand comes back approved and active. The clock goes back to where
the window opened, with no restart needed.

### Keep changes & close — stop recording, keep the data

```bash
node scripts/simulate.js release
```

For when the simulation produced something worth keeping — a demo dataset you
want to show tomorrow. The recording is discarded, so **this cannot be rolled
back afterwards**; the panel makes you confirm.

If you seeded in **Tagged** mode you can still use *Tear down this tag*
afterwards, which deletes the seeded world by tag in foreign-key order.
Live-mode rows carry no tag, so teardown will not find them — a rollback is
their only undo, which is why Live mode refuses to start without one.

### What a rollback does not bring back

- **Uploaded files.** Proof-of-delivery photos stay in object storage; the rows
  pointing at them go.
- **Sent email and push notifications.** Already delivered.
- **Reference-code sequences** advance and do not rewind, so codes are never
  reused. The date-keyed counters themselves do revert.
- **Schema migrations.** Deliberately untracked.

---

## Command reference

All from `backend/`, with `SIM_API_URL`, `SIM_ADMIN_EMAIL` and
`SIM_ADMIN_PASSWORD` exported. The CLI holds no logic of its own — it calls the
same endpoints the panel calls, so the two cannot drift apart.

```bash
node scripts/simulate.js start --label "before the insertion test"
node scripts/simulate.js points
node scripts/simulate.js rollback
node scripts/simulate.js release

node scripts/simulate.js seed --tag demo-2026-10-04 --visibility live
node scripts/simulate.js seed --tag demo-2026-10-04 --dry-run
node scripts/simulate.js seed --tag demo-2026-10-04 --days-back 7 --per-day 8
node scripts/simulate.js teardown --tag demo-2026-10-04

node scripts/simulate.js clock
node scripts/simulate.js advance --days 3
node scripts/simulate.js set --at 2026-10-10T09:00:00+08:00
node scripts/simulate.js reset
node scripts/simulate.js tick

node scripts/simulate.js state
node scripts/simulate.js actors
node scripts/simulate.js help
```

---

## When something looks wrong

| What you see | What it is |
|---|---|
| The run says it booked 168 orders, the admin app shows none | A **Tagged** run. The rows exist and are hidden by design. Re-seed with Visibility **Live**, or check the panel's state line — it names the hidden count |
| `Live mode writes untagged rows…` 400 on Start run | No restore point is open. Open one (the panel offers to), or switch to Tagged |
| `A restore point is already open` 409 | Someone else's window, or yours from last week. Check the Restore point table and ask before rolling it back |
| Dates in the app do not match the panel | Pull to refresh — the offset arrives on the next API call. If it still disagrees, the build is pointed at a host with simulation off |
| The app shows a red clock banner you did not expect | Someone left the clock moved. `Reset to real time` in the panel |
| Rollback reports `foreignKeysSuspended: false` | The database role is not a superuser, so the replay ran with foreign keys live. It still reverted what it could — check the result before trusting it |
| `Bookings placed after the daily 20:00 cutoff…` in the run log | The simulated clock was past the cutoff when the run started. Harmless; the run skips those bookings and says so |
| Every `/simulation` route 404s | `SIMULATION_ENABLED` is not `true` on that host. Correct for production, by design |
| `Teardown requires PERSISTENCE_MODE=postgres` | You are on the in-memory store. A restart is the teardown there |

---

## Do not do this on production

`SIMULATION_ENABLED` is `false` everywhere but staging, and with the flag off
the routes do not exist rather than existing and refusing. If you ever find the
panel reachable on a production host, that is the incident — say so rather than
using it.
