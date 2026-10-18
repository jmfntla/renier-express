# Sandbox — Usage Guide

> **Superseded.** These scripts talk to Supabase directly, so they do not work
> against Postgres staging at all, and `sandbox:end` deletes everything created
> after the session started — including other people's work. Use
> [TUTORIAL-SIMULATION-HARNESS.md](TUTORIAL-SIMULATION-HARNESS.md) instead:
> same idea, scoped undo, and it runs against the deployed API. Kept for
> reference until the seed scripts are ported off Supabase.

The sandbox is a session-based testing environment. You **start** a session to seed realistic sample data, use the app normally, and **end** the session to wipe everything as if it never happened — including any orders, batches, status updates, new registrations, or profile changes you made during the session.

All commands run from the `backend/` directory and require `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` in `backend/.env`.

---

## Commands

| Command | What it does |
|---------|-------------|
| ` ` | Seeds sample data for today and starts a session |
| `npm run sandbox:start -- --date 2026-05-08` | Seeds sample data for a specific date |
| `npm run sandbox:advance -- --days 3` | Moves the virtual date forward by N days (date only, no seeding) |
| `npm run sandbox:advance -- --date 2026-05-11` | Moves the virtual date to a specific date (no seeding) |
| `npm run sandbox:seed` | Seeds orders for the current virtual date |
| `npm run sandbox:seed -- --date 2026-05-11` | Seeds orders for a specific date |
| `npm run sandbox:end` | Wipes everything created during the session and restores all pre-existing data to its original state |

---

## Login Credentials

### Admin

| Email | Password |
|-------|----------|
| `admin@renierexpress.local` | `admin123` |

### Riders

| Rider | Email | Password | Coverage |
|-------|-------|----------|----------|
| North Luzon | `rider.north-luzon@renierexpress.local` | `rider123` | Bulacan, Pampanga |
| North Metro | `rider.north@renierexpress.local` | `rider123` | Caloocan, Valenzuela, North QC |
| Central/East | `rider@renierexpress.local` | `rider123` | Manila, Pasig, Marikina, Rizal |
| Makati/BGC | `rider.makati@renierexpress.local` | `rider123` | Makati, BGC, Taguig |
| South Metro/Laguna | `rider.south@renierexpress.local` | `rider123` | Parañaque, Las Piñas, Muntinlupa, Laguna |
| Cavite | `rider.cavite@renierexpress.local` | `rider123` | Bacoor, Imus, Dasmariñas, Cavite |

Rider accounts are **pre-existing** and are never deleted by the sandbox.

### Members (created fresh on each `sandbox:start`, deleted on `sandbox:end`)

| Name | Email | Password | Saved addresses |
|------|-------|----------|-----------------|
| Maria Santos | `sbx.maria@renierexpress.local` | `member123` | Home (Marikina), Office (Eastwood QC) |
| Rafael Cruz | `sbx.rafael@renierexpress.local` | `member123` | Home (Makati), Bodega (Taguig) |
| Anna Gonzales | `sbx.anna@renierexpress.local` | `member123` | Home (Tondo), Tita Nena (Novaliches) |
| Benjamin Ocampo | `sbx.benjamin@renierexpress.local` | `member123` | Home (BF Parañaque), Warehouse (Las Piñas) |
| Cynthia Dela Cruz | `sbx.cynthia@renierexpress.local` | `member123` | Home (Imus), Office (BGC) |

---

## What Gets Created on `start`

`start` only creates member accounts and sets the virtual date — **no orders are seeded**. Run `sandbox:seed` separately to populate orders whenever you need them.

| Created | Details |
|---------|---------|
| 5 member accounts | `sbx.*@renierexpress.local` / `member123`, each with 2 saved addresses |
| `.sandbox-date` | Virtual date file — backend reads this on every request, no restart needed |
| `.sandbox-session.json` | Session state (startedAt, member IDs) used by `end` for cleanup |
| `.sandbox-snapshot.json` | Full dump of all existing profiles and rider_profiles for restore on `end` |

## What Gets Seeded on `sandbox:seed`

Each `seed` run creates ~18 stops/rider across 6 territories for the target date:

| Lifecycle | Count/area | Pickup | Delivery | Pre-seeded batch? |
|-----------|-----------|--------|----------|-------------------|
| `carry_over` | 4 | Yesterday | **Target date** | Yes — pickup batch done, order at `arrived_at_hub` |
| `same_day` | 5 | Target date | **Target date** | No — both stops go into today's batch |
| `next_day_delivery` | 4 | Target date | Tomorrow | No — pickup stop goes into today's batch |

**Stop pool per rider: ~18 stops** (above the 15-stop minimum for batch generation).

Orders are linked to the sandbox member accounts. Recipients are realistic Filipino names (not app users).

---

## Basic Workflow

### 1. Start the session

```bash
npm run sandbox:start
```

Creates the 5 member accounts and sets the virtual date. No orders yet.

### 2. Seed orders

```bash
npm run sandbox:seed
```

Populates ~18 stops/rider for today. Run again after each `advance` when you want orders for the new date.

### 3. Generate batches

From the **admin panel → Batch Management → Generate**, or via API:

```
POST /admin/batches/generate
{ "date": "2026-05-08" }
```

This runs DBSCAN clustering and creates batches for each rider territory.

### 4. Assign batches to riders

From the admin batch screen, confirm each batch and assign it to the appropriate rider. The rider will receive a push notification.

### 5. Test the rider workflow

Log in as any rider. The Route screen shows their stops for today in optimized sequence. Work through the flow:

1. **Start batch** — rider confirms they are starting
2. **Mark pickup** — at each pickup stop, rider marks it complete
3. **In transit to hub** — rider transits and marks arrival
4. **Out for delivery** — rider starts the delivery run
5. **Mark delivered** — rider captures proof of delivery (photo + signature)

### 6. End the session

```bash
npm run sandbox:end
```

Everything created since `sandbox:start` is deleted and all pre-existing data is restored to its original state. See [How Cleanup Works](#how-cleanup-works) below.

---

## Time-Travel / Advancing Dates

Use `sandbox:advance` and `sandbox:seed` together to simulate future days without waiting for them to arrive. This is useful for testing batches that are scheduled for tomorrow or next week, or for previewing multi-day delivery flows.

### Move the virtual date

`advance` **only** updates `.sandbox-date` — it does not touch any orders or data.

```bash
npm run sandbox:advance -- --days 1       # move forward 1 day
npm run sandbox:advance -- --date 2026-05-11   # jump to a specific date
```

The backend reads `.sandbox-date` on every rider route request, so the change takes effect **immediately without restarting**.

### Seed orders for the new date

After advancing, run `seed` to populate orders for that day:

```bash
npm run sandbox:seed                      # seeds for current virtual date
npm run sandbox:seed -- --date 2026-05-11 # or explicitly name the date
```

`seed` creates the same order mix as `start` (~18 stops/rider: carry_over + same_day + next_day_delivery), then pre-seeds yesterday's carry-over pickup batches so those orders arrive at `arrived_at_hub` on the target date.

After seeding, generate batches for the new date from the admin panel, then log in as a rider.

### Multi-day example

```bash
# Day 0 — start session
npm run sandbox:start

# Admin: generate batches for Day 0
# Rider A: completes all pickups and deliveries

npm run sandbox:advance -- --days 1   # move to Day 1
npm run sandbox:seed                  # populate Day 1 orders

# Admin: generate batches for Day 1
# Rider B: works through their Day 1 route

npm run sandbox:advance -- --days 2   # skip to Day 3
npm run sandbox:seed                  # populate Day 3 orders

# Admin: generate batches for Day 3
# Rider C: tests the carry-over delivery flow

npm run sandbox:end   # clean everything up
```

You can advance and seed as many times as you want within a single session. `seed` only adds new orders — it does not delete anything, so historical orders remain visible.

---

## How Cleanup Works

`sandbox:end` performs a complete 4-step rollback:

### Step 1 — Orders, stops, and batches

All batches, orders, stops, `order_status_history`, `proof_of_delivery`, and `ai_training_data` created during the session are deleted. If any pre-existing orders (created before the session) were assigned to a sandbox batch, their `current_status` is reset from `batched` back to `confirmed` so they aren't left in a broken state.

### Step 2 — All records created during the session (timestamp-based)

Every table with a `created_at` column is scrubbed for the session window. This catches **anything created through normal app usage** — not just the seeded data:

- `profiles` (new registrations, including pending members waiting for approval)
- `rider_profiles`
- `addresses`
- `device_tokens`
- `notifications`
- `rider_locations`
- `invite_links`

### Step 3 — Auth users created during the session

All Supabase auth users with `created_at >= session start` are deleted. This handles new sign-ups made through the app during the session that are not in the original seeded list.

### Step 4 — Snapshot restore (revert in-place updates)

At `sandbox:start`, a full snapshot of all `profiles` and `rider_profiles` rows is saved to `.sandbox-snapshot.json`. On `sandbox:end`, those rows are upserted back to their original values. This reverts:

- Admin approvals / rejections of pre-existing member registrations
- Profile field edits (email, phone, name)
- Rider availability changes (`is_available` toggled during the session)

After cleanup, the database is in exactly the state it was before `sandbox:start` ran.

The session state is tracked in `backend/.sandbox-session.json` and the snapshot in `backend/.sandbox-snapshot.json`. If the backend restarts mid-session, these files persist and `sandbox:end` still works correctly.

---

## Troubleshooting

**"A sandbox session is already active"**
A previous session wasn't ended cleanly. Run `npm run sandbox:end` to clean it up, then start a new one.

**Rider sees no route / empty today screen**
Batches have not been generated yet for the current virtual date. Generate them from the admin panel first.

**Date override not working**
Check that `backend/.sandbox-date` exists and contains the correct date. The file is written automatically by `start` and `advance`. If it's missing, re-run `sandbox:advance -- --days 0` (or just restart the session).

**`sandbox:end` says "No active sandbox session"**
`backend/.sandbox-session.json` was deleted manually. The DB data from the session is now orphaned. You can clean it up manually by deleting orders with `reference_code` starting with `RE-SANDBOX-` and profiles with emails starting with `sbx.`.

**New member registration persists after `sandbox:end`**
This was fixed in the CRUD tracking overhaul. All profiles and auth users with `created_at >= session start` are now deleted in Steps 2 and 3 — not just the originally seeded accounts.
