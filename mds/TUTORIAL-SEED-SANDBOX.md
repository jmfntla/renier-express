# Sandbox Seed — Usage Guide

Seeds the database with realistic confirmed orders for manual testing of batch generation, DBSCAN clustering, OR-Tools route optimization, and the full rider delivery workflow.

---

## Prerequisites

- Backend `.env` must have `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` set.
- Run all commands from the `backend/` directory.

---

## Commands

### Seed for today
```bash
npm run seed:sandbox
```

### Seed for a specific date
```bash
npm run seed:sandbox -- --date 2026-05-03
```
Use this when you want to generate batches for a future date and test the rider workflow against that date without waiting for it to arrive (see [Date Override](#date-override) below).

### Clean only (wipe without reseeding)
```bash
npm run seed:sandbox -- --clean-only
```
Removes all sandbox data and sandbox-exclusive accounts. Use this when you're done testing and want a clean DB.

---

## What Gets Seeded

### Accounts

| Role | Email | Password |
|------|-------|----------|
| Admin | `admin@renierexpress.local` | `admin123` |
| Rider - North Luzon | `rider.north-luzon@renierexpress.local` | `rider123` |
| Rider - North Metro | `rider.north@renierexpress.local` | `rider123` |
| Rider - Central/East + Rizal | `rider@renierexpress.local` | `rider123` |
| Rider - Makati/BGC | `rider.makati@renierexpress.local` | `rider123` |
| Rider - South Metro/Laguna | `rider.south@renierexpress.local` | `rider123` |
| Rider - Cavite | `rider.cavite@renierexpress.local` | `rider123` |
| Member | `member@renierexpress.local` | `member123` |
| Member | `member.bulk@renierexpress.local` | `member123` |
| Member | `member.west@renierexpress.local` | `member123` |
| Member | `member.collector@renierexpress.local` | `member123` |

The admin, member baseline accounts, and six canonical riders are never deleted by sandbox cleanup. `member.west@` and `member.collector@` are sandbox-exclusive and are removed on every clean.

### Orders

31 confirmed orders, all scheduled for the sandbox date, all with `batch_id = null` (not yet batched):

| Cluster | Hub | Stop count | Area |
|---------|-----|-----------|------|
| A | makati | 11 | Makati CBD — Salcedo/Legazpi/Ayala |
| B | makati | 10 | BGC / Fort Bonifacio |
| C | bulacan | 10 | Marilao–Bocaue corridor |
| Noise | mixed | 4 | Antipolo, Alabang, Dasmarinas, Malolos |

With the default DBSCAN config (`eps_km=3`, `min_samples=2`), batch generation should produce **3 clusters** and leave the 4 noise stops unassigned.

Current behavior note:
- The sandbox seeder has been expanded beyond the original 31-order example above.
- It now seeds `141` total orders and `148` current-day stops across all six rider territories.
- The order mix now includes carry-over deliveries, same-day jobs, pickup-today / deliver-tomorrow jobs, future jobs, and already-completed historical jobs.
- Historical multi-day orders include seeded past batches and status history so their timelines do not skip pickup, transit, hub, or delivery stages.

---

## Testing Workflow

### 1. Seed
```bash
npm run seed:sandbox -- --date 2026-05-04
```

### 2. Generate batches
Log in to Swagger at `http://localhost:3000/docs` or use the admin UI.

**Swagger:** `POST /admin/batches/generate`
```json
{ "date": "2026-05-04" }
```

Expected result: 3 batches (Makati CBD, BGC, Bulacan) + a few unassigned noise stops.

### 3. Optimize routes (optional)
For each batch ID returned from step 2:

**Swagger:** `POST /admin/routes/optimize/{batchId}`

Requires Python deps installed: `pip install -r python/requirements.txt`.

### 4. Assign batches to riders
**Swagger:** `PATCH /admin/batches/{batchId}`
```json
{
  "assignedRiderId": "<rider-profile-id>",
  "isConfirmed": true
}
```

Suggested assignments: Makati batches -> `rider.makati@`, Bulacan batch -> `rider.north-luzon@`.

### 5. Test rider workflow
Log in to the mobile app as the assigned rider and work through the delivery flow:
- Route screen shows stops in optimized sequence
- Progress each stop through the status machine
- Complete a delivery with POD capture

---

## Date Override

For `npm run sandbox:start` and `npm run sandbox:advance`, the backend reads `.sandbox-date` directly, so no `.env` edit or restart is needed.

`DEV_DATE_OVERRIDE` is still supported as a fallback for older/manual flows like `npm run seed:sandbox`, or any case where there is no active sandbox session file. When seeding for a future date in that mode, the rider's "today" route won't show those batches until that date arrives. Override it:

1. Copy the line from `backend/.env.sandbox` (generated automatically by the seed script):
   ```
   DEV_DATE_OVERRIDE=2026-05-04
   ```
2. Paste it into `backend/.env`.
3. Restart the backend.

If `.sandbox-date` is not present, the rider route endpoint now returns batches for `2026-05-04` regardless of the real date.

To revert: remove or blank out `DEV_DATE_OVERRIDE` in `.env` and restart.

---

## Cleanup

The seed is **idempotent** — re-running it always wipes previous sandbox data before inserting fresh data. You never need to manually clean before reseeding.

What gets deleted on every run (and on `--clean-only`):
- All orders with `reference_code` starting with `RE-SANDBOX-`
- All stops, status history, POD records, and AI training data linked to those orders
- All batches generated from sandbox stops
- Sandbox-exclusive user accounts (`member.west@`, `member.collector@`) including their Supabase auth users, notifications, and device tokens

What is **never** deleted:
- Shared accounts (`admin@`, `member@`, `member.bulk@`) and the six canonical riders
- Demo seed data (`RE-DEMO-` prefixed orders) — managed separately by `npm run seed:demo`
