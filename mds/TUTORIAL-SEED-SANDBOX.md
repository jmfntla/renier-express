# Sandbox — Usage Guide

The sandbox is a session-based testing environment. You **start** a session to seed realistic demo data, use the app normally, and **end** the session to wipe everything as if it never happened — including any orders, batches, or status updates you made during the session.

All commands run from the `backend/` directory and require `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` in `backend/.env`.

---

## Commands

| Command | What it does |
|---------|-------------|
| `npm run sandbox:start` | Seeds demo data for today and starts a session |
| `npm run sandbox:start -- --date 2026-05-08` | Seeds demo data for a specific date |
| `npm run sandbox:advance -- --days 3` | Jumps the virtual date forward by N days |
| `npm run sandbox:advance -- --date 2026-05-11` | Jumps to a specific date |
| `npm run sandbox:end` | Wipes everything created during the session |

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

## What Gets Seeded on `start`

108 confirmed orders across 6 rider territories (18 per rider), with a realistic date mix relative to the sandbox date:

| Lifecycle | Count/area | Pickup | Delivery | Pre-seeded batch? |
|-----------|-----------|--------|----------|-------------------|
| `carry_over` | 4 | Yesterday | **Today** | Yes — pickup batch done, order at `arrived_at_hub` |
| `same_day` | 5 | Today | **Today** | No — both stops go into today's batch |
| `next_day_delivery` | 4 | Today | Tomorrow | No — pickup stop goes into today's batch |
| `future` | 2 | Tomorrow | Day+2 | No — not part of today's pool |
| `delivered_history` | 3 | Day-2 | Yesterday | Yes — fully completed with past batches |

**Today's batch pool per rider: ~18 stops** (above the 15-stop minimum for batch generation).

Orders are linked to the sandbox member accounts above. Recipients are realistic Filipino names (not app users).

---

## Basic Workflow

### 1. Start the session

```bash
npm run sandbox:start
```

The backend immediately treats the seeded date as "today" — no restart needed.

### 2. Generate batches

From the **admin panel → Batch Management → Generate**, or via API:

```
POST /admin/batches/generate
{ "date": "2026-05-08" }
```

This runs DBSCAN clustering and creates batches for each rider territory.

### 3. Assign batches to riders

From the admin batch screen, confirm each batch and assign it to the appropriate rider. The rider will receive a push notification.

### 4. Test the rider workflow

Log in as any rider. The Route screen shows their stops for today in optimized sequence. Work through the flow:

1. **Start batch** — rider confirms they are starting
2. **Mark pickup** — at each pickup stop, rider marks it complete
3. **In transit to hub** — rider transits and marks arrival
4. **Out for delivery** — rider starts the delivery run
5. **Mark delivered** — rider captures proof of delivery (photo + signature)

### 5. End the session

```bash
npm run sandbox:end
```

Everything created since `sandbox:start` is deleted — orders, batches, stops, status history, PODs, member accounts, notifications. The database is back to exactly how it was before you started.

---

## Time-Travel / Advancing Dates

Use `sandbox:advance` to simulate future days without waiting for them to arrive. This is useful for testing batches that are scheduled for tomorrow or next week, or for demoing multi-day delivery flows.

### Jump forward N days

```bash
npm run sandbox:advance -- --days 1
```

### Jump to a specific date

```bash
npm run sandbox:advance -- --date 2026-05-11
```

`advance` does three things:
1. Seeds a fresh batch of orders for the new virtual date (~18 stops/rider with carry-over, same-day, and next-day lifecycles)
2. Pre-seeds yesterday's carry-over pickup batches so those orders arrive at `arrived_at_hub` on the new date
3. Updates `.sandbox-date` — the backend reads this file on every rider route request, so the change takes effect **immediately without restarting**

After advancing, generate batches for the new date from the admin panel, then log in as a rider.

### Multi-day demo example

```bash
# Seed Day 0
npm run sandbox:start

# Admin: generate batches for Day 0
# Rider A: completes all pickups and deliveries

npm run sandbox:advance -- --days 1   # now Day 1

# Admin: generate batches for Day 1
# Rider B: works through their Day 1 route

npm run sandbox:advance -- --days 2   # now Day 3 (skip ahead)

# Admin: generate batches for Day 3
# Rider C: tests the carry-over delivery flow

npm run sandbox:end   # clean everything up
```

You can advance as many times as you want within a single session. Each advance only adds new orders — it does not delete the previous days' data, so historical orders remain visible.

---

## How Cleanup Works

`sandbox:end` deletes everything that was **created after** the `sandbox:start` timestamp:

- Orders, stops, batches, `order_status_history`, `proof_of_delivery`, `ai_training_data`
- Notifications
- Sandbox member profiles and their saved addresses
- Sandbox member Supabase auth users

This means anything you did during the session — new bookings, generated batches, status transitions, POD submissions — is also deleted. The rider and admin accounts are untouched.

The session state is tracked in `backend/.sandbox-session.json`. If the backend restarts mid-session, the file persists and `sandbox:end` still works correctly.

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
