# Renier Express: Definitive Business Rules & Operational Protocols

> This document governs all logistics operations for the Renier Express delivery platform. It defines the rules, constraints, and expected outcomes for every operational scenario across Admin, Member, and Rider roles.

---

## Table of Contents

1. [Roles & Access](#1-roles--access)
2. [Registration & Onboarding](#2-registration--onboarding)
3. [Booking (Order Creation)](#3-booking-order-creation)
4. [Order Status Lifecycle](#4-order-status-lifecycle)
5. [Batch Generation & Clustering](#5-batch-generation--clustering)
6. [Rider Assignment & Scoring](#6-rider-assignment--scoring)
7. [Batch Management (Admin)](#7-batch-management-admin)
8. [Route Optimization](#8-route-optimization)
9. [Rider Delivery Execution](#9-rider-delivery-execution)
10. [Proof of Delivery (POD)](#10-proof-of-delivery-pod)
11. [Intraday Insertion (Same-Day Pickup)](#11-intraday-insertion-same-day-pickup)
12. [Cancellation Rules](#12-cancellation-rules)
13. [Failed Deliveries & Rescheduling](#13-failed-deliveries--rescheduling)
14. [Rider Earnings](#14-rider-earnings)
15. [GPS & Live Tracking](#15-gps--live-tracking)
16. [Notifications](#16-notifications)
17. [Saved Addresses](#17-saved-addresses)
18. [Daily Capacity System](#18-daily-capacity-system)
19. [AI/ML Features](#19-aiml-features)
20. [System Configuration](#20-system-configuration)
21. [Scenario Matrix](#21-scenario-matrix)

---

## 1. Roles & Access

| Role | Can Do | Cannot Do |
|------|--------|-----------|
| **Admin** | Approve/reject/suspend members; generate/edit/confirm/delete batches; assign riders; create bookings for any date; manage invite codes; view analytics; retrain AI models; manage capacity; run sandbox | Create bookings as a member; execute deliveries |
| **Member** | Create bookings (standard + intraday); view booking status & live tracking; cancel bookings before batching; manage saved addresses | Access admin panel; execute deliveries; modify batches |
| **Rider** | View assigned batches; execute deliveries in sequence; submit POD; accept/decline intraday insertions; toggle availability | Create bookings; access admin panel; modify batch assignments |

---

## 2. Registration & Onboarding

### 2.1 Registration Paths

| Path | Requirement | Result | Can Book Immediately? |
|------|-------------|--------|-----------------------|
| **Direct (DCPH ID)** | Upload DCPH ID photo | Status = `pending` | No — must wait for admin approval |
| **Invite Code** | Valid, unused, non-expired code | Status = `approved` | Yes |

### 2.2 Invite Code Rules

- Length: 10 characters (uppercase + lowercase + digits)
- TTL: **20 minutes** from creation
- Single-use: marked with `usedBy` profile ID and `usedAt` timestamp on redemption
- Uniqueness enforced (system retries up to 50 times to generate a unique code)
- Created by admins only

### 2.3 Pending Member Constraints

- **Cannot** create bookings
- **Cannot** access any operational features
- Polls for approval/rejection notification every 15 seconds
- Sees "Registration Submitted" screen with steps: Profile Review → Community Verification → Approval Notice
- If approved → session updates, member proceeds to home
- If rejected → session updates, the admin's rejection reason is displayed (`profile.rejectionReason`, also the notification body)

### 2.4 Registration Rejection & Account Suspension

| Scenario | Trigger | Effect | Recovery |
|----------|---------|--------|----------|
| Admin rejects registration | Admin action with a **required** reason (`POST /admin/members/:id/reject`, `rejectionReason`: trimmed, 1–500 characters) | `registrationStatus = rejected`; reason stored on `profile.rejectionReason` and sent as the notification body; member sees it on the rejected screen | Member reviews the reason and coordinates with the admin team; no in-app resubmission |
| Admin suspends member | Admin action with optional reason | `isActive = false`; login blocked ("Your account is suspended"); persistent alert sent | Admin reactivates → `isActive = true`; reactivation notification sent |

### 2.5 Login Constraints

- Email + password authentication
- Blocked if `isActive = false` (suspended)
- Returns JWT/session token + full profile object
- Password reset: sends email (Supabase mode); no-op in memory mode (prevents email enumeration)

---

## 3. Booking (Order Creation)

### 3.1 Member Booking Rules

**Preconditions:**
- Role = `member`
- Registration status = `approved`
- Account `isActive = true`

**Required Fields:**
- Sender name, sender phone, pickup address (with coordinates)
- Recipient name, recipient phone, delivery address (with coordinates)
- Item description
- Pickup date, delivery date

**Optional Fields:**
- Time window preference (`morning`, `afternoon`, `evening`; defaults to `morning` in UI)
- Delivery remarks

### 3.2 Date Rules

| Mode | Pickup Date | Delivery Date |
|------|-------------|---------------|
| **Standard** | Tomorrow or later (today allowed in test mode) | >= pickup date |
| **Intraday** | Today (auto-set, locked) | Today (auto-set, locked) |

### 3.3 Capacity Check

- System checks `countForDeliveryDate(deliveryDate)` against `daily_capacity_limit` (default: 150)
- If at capacity → booking rejected: "Selected delivery date is at capacity"
- Capacity is per delivery date, not per creation date
- UI shows remaining capacity as "X/Y remaining"

### 3.4 Hub Assignment (Automatic)

- Determined by dropoff coordinates using Haversine distance
- Two hubs:
  - **Bulacan** (14.7946, 120.8799)
  - **Makati** (14.5547, 121.0244)
- Nearest hub assigned to order and both stops (pickup + delivery)

### 3.5 Reference Code Format

`RE-{YYYYMMDD}-{0001}` — zero-padded 4-digit counter per delivery date.

### 3.6 What Happens on Successful Booking

1. Order created with status `order_placed`
2. Two stops created: pickup (`type=PICKUP`) and delivery (`type=DELIVERY`)
3. Hub auto-assigned to order + both stops
4. Status immediately transitions to `confirmed`
5. Status history entry recorded
6. Notification sent to member ("Booking confirmed")
7. Notification sent to admins ("New booking created by [member]")
8. AI training data record created (booking date + daily count)

### 3.7 Admin Booking Override

- Admins can create bookings for **any date including today**
- Capacity check **still applies**
- Optional sender name/contact override (for representing a customer)
- Default item description: "Admin-created delivery"
- Same flow as member booking otherwise

---

## 4. Order Status Lifecycle

### 4.1 Complete State Machine

```
order_placed ──→ confirmed ──→ cancelled (Member/Admin)
                    │
                    ▼
                 batched ──→ cancelled (Admin)
                    │
                    ▼
                 assigned ──→ cancelled (Admin)
                    │
              ┌─────┴─────┐
              ▼            ▼
          picked_up    out_for_delivery
              │            │
              ▼         ┌──┴──┐
          in_transit    │     │
              │         ▼     ▼
              ▼     delivered  failed_attempt
        arrived_at_hub  (terminal)  │
              │              ┌──────┴──────┐
              ▼              ▼             ▼
           batched      rescheduled   returned_to_sender
         (re-enter)         │           (terminal)
                            ▼
                         confirmed
                         (re-enter)
```

### 4.2 Terminal Statuses (No Further Transitions)

- `delivered`
- `cancelled`
- `returned_to_sender`

### 4.3 Status Transition Rules

| From | To | Triggered By | Conditions |
|------|----|-------------|------------|
| `order_placed` | `confirmed` | System (auto) | Immediately after booking creation |
| `confirmed` | `batched` | System | When stop is assigned to a batch |
| `order_placed` | `cancelled` | Member/Admin | Before confirmation |
| `confirmed` | `cancelled` | Member/Admin | Only before batching |
| `batched` | `assigned` | Admin | When batch is confirmed with rider |
| `batched` | `cancelled` | Admin | Only while batch is unconfirmed |
| `assigned` | `picked_up` | Rider | Rider marks pickup complete |
| `assigned` | `out_for_delivery` | Rider | Rider marks delivery in progress |
| `assigned` | `cancelled` | Admin | Exceptional cases only |
| `picked_up` | `in_transit` | Rider/System | After pickup, before hub arrival |
| `in_transit` | `arrived_at_hub` | Rider | Rider marks hub arrival |
| `arrived_at_hub` | `batched` | System | When re-batched for delivery leg |
| `out_for_delivery` | `delivered` | Rider | POD submitted successfully |
| `out_for_delivery` | `failed_attempt` | Rider | Delivery attempt failed |
| `failed_attempt` | `rescheduled` | Rider/Admin | Queued for future delivery |
| `failed_attempt` | `returned_to_sender` | Admin | Permanent failure |
| `rescheduled` | `confirmed` | System | Re-enters booking pipeline |

### 4.4 Status Colors (UI)

| Status | Color |
|--------|-------|
| `delivered` | Teal/Green |
| `cancelled` | Grey |
| `out_for_delivery` | Primary/Blue |
| `failed_attempt` | Red |
| All others | Default/Primary |

---

## 5. Batch Generation & Clustering

### 5.1 Generation Workflow

1. All existing **draft** batches for the date are cleared first
2. Eligible stops filtered: scheduled for date, not yet batched, matching test run context
3. Stops grouped by hub (Bulacan / Makati)
4. DBSCAN clustering runs per hub concurrently
5. Clusters assigned to riders via scoring algorithm
6. Batches created as drafts (`isConfirmed = false`)

### 5.2 DBSCAN Parameters

| Parameter | Default | Effect |
|-----------|---------|--------|
| `eps_km` | 3 | Maximum distance (km) between points in a cluster |
| `min_samples` | 2 | Minimum points to form a core cluster |
| `max_stops_per_batch` | 25 | Clusters exceeding this are split |

### 5.3 Noise Point Handling

- Points with fewer than `min_samples` neighbors are "noise"
- Noise merged into nearest cluster if within `max_noise_merge_distance_km` (1.75x `eps_km` or 4.5 km minimum)
- Remaining noise points returned as unassigned

### 5.4 Post-Clustering Constraints

| Constraint | Behavior |
|------------|----------|
| `minStopsPerBatch` | Batches below threshold merged into nearest same-hub sibling |
| `maxBatches` | Global cap; smallest batches merged into smallest same-hub sibling; never crosses hub boundaries |

### 5.5 Batch Code Format

`RE-{YYYYMMDD}-{HUB}-{SEQ}` — e.g., `RE-20260505-MKT-01`

Hub abbreviations: `BUL` (Bulacan), `MKT` (Makati)

### 5.6 What Cannot Happen

- Batches **cannot** merge stops across different hubs
- Batches **cannot** merge stops across different dates
- A stop that was manually removed during review is excluded from re-clustering into the same area (tracked by centroid coordinates)

---

## 6. Rider Assignment & Scoring

### 6.1 Coverage Zone Mapping

Rider `coverageZone` text strings are parsed into area codes:

| Area | Keywords |
|------|----------|
| **Bulacan** | bulacan, pampanga, nueva ecija |
| **North Metro** | north metro, north, caloocan, valenzuela, malabon, navotas |
| **Central Metro** | central, rizal, manila, quezon, pasig, mandaluyong, san juan, marikina, cainta, taytay, antipolo |
| **Makati/BGC** | makati, bgc, taguig, bonifacio |
| **South Metro** | south metro, south, laguna, pasay, paranaque, muntinlupa, las pinas, pateros, san pedro, binan, santa rosa, cabuyao, calamba, cavite, imus, bacoor, dasmar |

Default if no match: `central_metro`

### 6.2 Backend Scoring (Batch Generation)

| Factor | Points |
|--------|--------|
| Primary area match | +100 |
| Secondary area match | +84 |
| Adjacent area match | +64 to +48 |
| Hub coverage match | +28 |
| Base (no match) | +8 |
| Per confirmed stop in load | -1.5 |
| Per confirmed batch | -12 |
| Per draft stop in load | -2 |
| Per draft batch | -18 |
| New batch penalty | -20 |

### 6.3 Mobile Scoring (Admin Review)

| Factor | Effect |
|--------|--------|
| Rider status = available | Base 0.68 |
| Rider status = on_route | Base 0.42 |
| Rider status = offline | Base 0.18 |
| `isAvailable = true` | +0.06 |
| Geo-zone match (coordinate-based) | +0.18 to +0.30 |
| Per existing batch stop | -0.01 |
| Per remaining stop | -0.006 |

Match percentage displayed as 58%-98% (clamped).

### 6.4 Rider Eligibility for Auto-Assignment

- Only riders with `isAvailable = true` are auto-assigned during generation
- Admin can override by providing an explicit `availableRiderIds` list
- Admin can manually assign any rider during batch review (including unavailable ones)

---

## 7. Batch Management (Admin)

### 7.1 Batch States

| State | Editable? | Stops Mutable? | Can Delete? |
|-------|-----------|----------------|-------------|
| **Draft** (`isConfirmed = false`) | Yes | Yes (split, merge, move) | Yes |
| **Confirmed** (`isConfirmed = true`) | No | No (locked) | No |

### 7.2 Split Batch

**Preconditions:** Batch is draft; selected stops are a subset (at least 1 must remain in original)

**What happens:**
- New batch created with next available cluster label for that hub/date
- Selected stops moved to new batch
- Stop counts refreshed on both batches
- Route optimization flags cleared on both
- Order statuses synced

### 7.3 Merge Batches

**Preconditions:**
- Source and target must have **same `batchDate` AND same `assignedHub`**
- Source must have at least 1 stop

**What happens:**
- All source stops transferred to target batch
- Target rider preference: keeps target's rider; inherits source's rider only if target has none
- Source batch deleted
- Stop counts and order statuses synced

### 7.4 Move Stop Between Batches

**Preconditions:**
- Both batches must be draft (unconfirmed)
- Same date and same hub
- Can also "unassign" (set `batchId = null`)

**Same-day order cascade rule:**
- If a **pickup** stop is moved out of a batch, the corresponding **delivery** stop automatically follows to the new batch
- Reason: a rider cannot deliver what they haven't picked up

**Effects:**
- `routeSequenceIndex` cleared on moved stop (will be re-optimized)
- Stop counts refreshed
- Order statuses synced

### 7.5 Confirm Batch

**Preconditions:**
- Rider must be assigned (either pre-existing or provided in the confirmation update)
- All stops must be accounted for (no unassigned orphans in the generation set)

**What happens:**
- `isConfirmed = true` — stops become immutable
- All orders transition: `batched`/`arrived_at_hub` → `assigned`
- Notification sent to assigned rider
- Notification sent to each order's customer

### 7.6 Delete Draft Batch

**Preconditions:** Batch must be draft (`isConfirmed = false`)

**What happens:**
- All stops have `batchId` cleared (become unassigned)
- Order statuses fall back: `confirmed` (if pickup not completed) or `arrived_at_hub` (if pickup was completed)
- Notification sent to rider if one was assigned

### 7.7 Discard All Drafts

- Removes all unconfirmed batches for a given date
- All affected stops become unassigned
- Order statuses synced to fallback states

---

## 8. Route Optimization

### 8.1 Algorithm

| Engine | When Used | Method |
|--------|-----------|--------|
| **Python (OR-Tools)** | If Python deps installed | CVRP/TSP solver; 30-second timeout |
| **JavaScript fallback** | Python unavailable or timeout | Nearest-neighbor greedy per time window |

### 8.2 Constraints Respected

- **Time window ordering:** Morning stops first → Afternoon → Evening
- **Pickup-before-delivery precedence:** Delivery stop cannot appear in route until its paired pickup has been visited
- **Haversine distance** used for all calculations

### 8.3 Route Seeding

- Called automatically after batch generation
- Populates `routeSequenceIndex` on each stop
- Sets `isRouteOptimized = false` initially (draft preview only)
- Full optimization runs on batch confirmation

### 8.4 Output

- Ordered list of stop IDs
- Total distance (km)
- Estimated duration (hours)

---

## 9. Rider Delivery Execution

### 9.1 Sequence Enforcement

**Critical rule:** A rider **cannot advance any stop** until ALL earlier stops (by `routeSequenceIndex`) in the batch are completed.

Error: "Complete earlier stops in sequence first"

### 9.2 Pickup Stop Flow
Current implementation note:
- The pickup stop is now marked `isCompleted = true` as soon as the rider taps "Mark Picked Up".
- Riders can bulk-update already picked-up orders in the batch to `arrived_at_hub` with one batch-level action instead of reopening each pickup stop one by one.

| Step | Action | Status Transition | Notes |
|------|--------|-------------------|-------|
| 1 | Mark Picked Up | `assigned` → `picked_up` | Rider confirms parcel collected |
| 2 | (Auto) | `picked_up` → `in_transit` | Immediate transition |
| 3 | Mark Arrived at Hub | `in_transit` → `arrived_at_hub` | Marks pickup stop as `isCompleted = true` |

### 9.3 Delivery Stop Flow

| Step | Action | Status Transition | Notes |
|------|--------|-------------------|-------|
| 1 | Mark Out for Delivery | `assigned` → `out_for_delivery` | Rider starts delivery run |
| 2a | Capture POD & Complete | `out_for_delivery` → `delivered` | See [POD section](#10-proof-of-delivery-pod) |
| 2b | Mark Failed Attempt | `out_for_delivery` → `failed_attempt` | See [Failed Deliveries](#13-failed-deliveries--rescheduling) |

### 9.4 Rider Home Priority Queue
Note: the shipped rider flow now opens the first remaining stop in sequence, whether it is a pickup or a delivery, instead of prioritizing deliveries ahead of the actual current stop.

When rider taps "Continue Delivery," the next stop is selected in this priority:

1. Delivery stops not yet marked `out_for_delivery` (need to start)
2. Pickup stops not yet completed (need to collect)
3. Delivery stops already `out_for_delivery` (ready for POD)

### 9.5 Rider Status Determination

| Condition | Status |
|-----------|--------|
| Has active batch with incomplete delivery stops | `on_route` |
| No active route but `isAvailable = true` | `available` |
| `isAvailable = false` | `offline` |

---

## 10. Proof of Delivery (POD)

### 10.1 Requirements

| Field | Required? | Notes |
|-------|-----------|-------|
| Photo (path or URL) | Yes | Photo of delivered parcel |
| Signature (path or URL) | Yes | Recipient signature |
| Payment status | Yes | `paid` or `unpaid` |
| Rider remarks | No | Free text |
| Latitude/Longitude | No | Captured from device GPS |

### 10.2 Preconditions

- Order status must be `out_for_delivery`
- Rider must be authenticated
- Stop must exist and match the order

### 10.3 Effects

1. Order status → `delivered` (terminal)
2. Payment status updated on order record
3. Delivery stop marked `isCompleted = true` with `completedAt` timestamp
4. Status history entry recorded (rider as changer)
5. AI training data written (distance, duration, area, batch size, route position, day/hour)
6. Notifications sent to: order creator, recipient (if different from creator), admin

### 10.4 Idempotency

If POD already exists and order is already `delivered`, the existing POD is returned. No duplicate records created.

---

## 11. Intraday Insertion (Same-Day Pickup)

### 11.1 Member Request

**Preconditions:**
- Approved, active member
- Member location required (for nearest-rider search)

**System finds nearest rider:**
- Must have `isAvailable = true`
- Must have a recorded GPS location
- Must be within **15 km** (Haversine)
- If no rider qualifies → `ConflictException`: "No available rider is close enough. Your pickup has been scheduled for tomorrow."

### 11.2 Rider Notification

- Sent as persistent alert with **10-minute expiry**
- Contains: order ID, pickup address, distance (km), expiry timestamp
- Displayed as amber alert banner on rider home screen
- Shows live countdown timer

### 11.3 Acceptance Flow

| Step | What Happens |
|------|-------------|
| Rider taps Accept | Both pickup + delivery stops created in rider's current batch |
| | Order transitions to `confirmed` |
| | Route optimization attempted on batch |
| | Notifications sent to order creator and rider |

### 11.4 Decline Flow

| Step | What Happens |
|------|-------------|
| Rider taps Decline | Selects reason: "Too far from route" / "Vehicle capacity full" / "Schedule conflict" |
| | Order rescheduled to tomorrow |
| | Status → `confirmed` with remark: "Intra-day insertion declined: {reason}" |
| | Notifications sent to order creator and all admins |

### 11.5 Expiry (No Response)

- Alert disappears after 10 minutes
- Order remains in submitted state (pending server-side auto-decline implementation)
- **TODO:** 10-minute server-side auto-decline not yet implemented

### 11.6 Same-Day Batch Constraint

- A same-day order's pickup and delivery always ride in the same batch
- Moving either stop into a batch brings the other along from wherever it sits, so a delivery removed on its own can be assigned to any draft batch for its date and hub
- The move is refused when the other stop sits in a confirmed batch
- If a pickup is removed from a batch, its delivery in that batch is removed with it; removing a delivery leaves its pickup in place

---

## 12. Cancellation Rules

### 12.1 Who Can Cancel and When

| Status | Member Can Cancel? | Admin Can Cancel? | Notes |
|--------|-------------------|-------------------|-------|
| `order_placed` | Yes | Yes | Pre-confirmation |
| `confirmed` | Yes | Yes | Pre-batching |
| `batched` | No | Yes | Only while batch is draft |
| `assigned` | No | Yes (exceptional) | Batch must be unconfirmed |
| `picked_up` and beyond | No | No | Parcel is in transit |
| `delivered` | No | No | Terminal |
| `cancelled` | N/A | N/A | Already terminal |

### 12.2 Cancellation Effects

- Sets `cancelledAt` timestamp
- Sets `cancelledBy` user ID
- Status → `cancelled` (terminal, no further transitions)
- If stop was in a batch: stop's `batchId` cleared, batch stop count refreshed

---

## 13. Failed Deliveries & Rescheduling

### 13.1 Failed Attempt

**Trigger:** Rider marks delivery as failed (status = `out_for_delivery`)

**Available next actions:**

| Action | Result |
|--------|--------|
| Reschedule | Status → `rescheduled` → eventually `confirmed` (re-enters pipeline for future date) |
| Return to Sender | Status → `returned_to_sender` (terminal) |

### 13.2 Rescheduled Orders

- Status transitions: `failed_attempt` → `rescheduled` → `confirmed`
- Re-enters the booking pipeline as if newly confirmed
- Will be included in the next batch generation for the appropriate date
- Original booking data preserved

### 13.3 Member Reschedules and Contact Edits

A booking has two legs, pickup and delivery, and each locks on its own. The same
lock covers that leg's date and the name and mobile number of the person the
rider meets. `getLegEditability` in `backend/src/modules/booking/booking-edit-rules.ts`
is the single source, and `GET /bookings/:id` returns the result as `editability`.

| Leg | Locked when |
|-----|-------------|
| Pickup | The stop is on a confirmed batch, the rider has set out for it, or it is done |
| Delivery | The stop is on a confirmed batch, it is out for delivery, or it is done |
| Both | The booking is `order_placed`, `delivered`, `cancelled`, `returned_to_sender` or `rescheduled` |

- A draft batch does not lock a leg. Moving a stop takes it out of the draft.
- A failed delivery is not locked by its old batch, so the member can rebook it.
- Admins follow the same lock. To override it, unconfirm the batch or move the stop.
- Delivery can never land before pickup. A new pickup date obeys the same earliest
  date and cutoff as a new booking.
- A booking only returns to `confirmed` when no open stop is left on a confirmed
  batch. Otherwise its status stays where it is, so the rider's route still works.

---

## 14. Rider Earnings

### 14.1 Rate

**Fixed rate: PHP 50 per completed delivery**

- Only completed **delivery** stops count (type = `DELIVERY`, `isCompleted = true`)
- Pickup stops do not earn independently

### 14.2 Tracking

| Metric | Scope |
|--------|-------|
| Today's completed deliveries | Current PH date |
| Today's earnings (PHP) | Completed today x 50 |
| Last 7 days | Rolling window |
| Lifetime total | All-time completed deliveries |
| Lifetime earnings (PHP) | Lifetime x 50 |

### 14.3 Delivery History

- Shows all delivery stops assigned to rider across all batches and dates
- Includes: order reference, addresses, status, batch code, payment status

---

## 15. GPS & Live Tracking

### 15.1 Rider Location Recording

- Accepts: latitude, longitude, accuracy, heading, speed
- Rider posts location every **5 seconds**
- Stored with timestamp per rider

### 15.2 Member Live Tracking

**Visible when:** Order status = `out_for_delivery` AND rider is assigned

**Shows:**
- Google Map with dual markers (rider + destination)
- GPS status pill: "GPS Active" or "Waiting for GPS"
- "Last updated" timestamp when a rider location is available
- Human-readable dropoff destination (no raw coordinates or GPS accuracy)
- Fullscreen map and "Open in Maps" options

**Refresh:** Member polls every **10 seconds** (or real-time via Supabase channel)

### 15.3 Tracking Termination

Live tracking stops when order reaches a terminal status (`delivered`, `cancelled`, `returned_to_sender`).

### 15.4 Map Fallback

If the live map is unavailable (including when Google Maps is not configured):
- The map card shows "Map unavailable" and "Your delivery details are shown below."
- The GPS status pill and dropoff destination remain visible
- "Last updated" remains visible when a rider location is available
- Configuration details, raw coordinates, and GPS accuracy are not shown to members

---

## 16. Notifications

### 16.1 Delivery Mechanism

- In-app records and FCM push respect per-category preferences (`booking`,
  `delivery`, `account`, `marketing`).
- Email is opt-in per category and defaults to `false`, including existing rows
  without an email key. GET/PATCH `/me/notification-preferences` exposes all three
  channels; partial updates preserve other settings.
- Categorized notifications opted into email go through the existing MailService
  after in-app/push work. Only the current confirmed address (`emailVerifiedAt`)
  is eligible; pending addresses and uncategorized calls never receive email.
- Plain text and HTML emails include the notification title, body, and a settings
  reminder. Delivery failures are logged and cannot fail the notification.
- Backend mail configuration: `MAIL_TRANSPORT=brevo` requires `BREVO_API_KEY` and
  `MAIL_FROM_EMAIL`; `MAIL_FROM_NAME` is optional. `MAIL_TRANSPORT=log` captures
  mail for tests. Optional `MEMBER_WEB_BASE_URL` (for example,
  `https://renierexpress.jmtf.dev`) adds a View order link when `data.orderId`
  exists: `/member/bookings/<URL-encoded orderId>`. Without it, mail has no link.
- Async fire-and-forget (errors logged, not thrown)
- Push is skipped silently if no device tokens are registered

### 16.2 Device Token Management

- Tokens stored per profile + platform (android/ios/web)
- Upsert: replaces token if same profile + platform exists

### 16.3 Notification Triggers

| Event | Recipients | Persistent? |
|-------|-----------|-------------|
| New booking created | All admins | No |
| Booking confirmed | Member (creator) | No |
| Batch assigned to rider | Rider | No |
| Batch confirmed | Rider + all order customers | No |
| Batch deleted | Rider (if assigned) | No |
| Intraday insertion request | Nearest rider | Yes (10-min expiry) |
| Intraday accepted | Order creator | No |
| Intraday declined | Order creator + all admins | No |
| POD submitted | Order creator, recipient (if different), admin | No |
| Registration pending | All admins | Yes |
| Registration approved | Member | No |
| Registration rejected | Member (with reason) | No |
| Account suspended | Member | Yes |
| Account reactivated | Member | No |

---

## 17. Saved Addresses

### 17.1 Fields

| Field | Required? | Notes |
|-------|-----------|-------|
| Label | Yes | e.g., "Home", "Office" |
| Formatted address | Yes | Full address string |
| Latitude/Longitude | Yes | Coordinates |
| Place ID | No | Google Places reference |
| Notes | No | Delivery instructions |
| Is Default | No | Boolean flag |

### 17.2 Privacy

- Members can only access their own saved addresses (enforced server-side)

### 17.3 Auto-Detection

- Mobile app auto-detects if current form content matches a saved address
- Shows "Saved" indicator when matched
- One-click apply from saved address picker

---

## 18. Daily Capacity System

### 18.1 Rules

- Default limit: **150 orders per delivery date**
- Configurable by admin via system settings
- Checked on both member and admin bookings
- Count is per `preferredDeliveryDate`, not creation date

### 18.2 UI Indicators

| State | Display |
|-------|---------|
| Available | "X/Y remaining" (green) |
| At Capacity | Warning; booking blocked |
| Over Capacity | Error state (should not occur under normal operation) |

### 18.3 Admin Override

- Admin can increase/decrease `daily_capacity_limit` at any time
- Changes take effect immediately for future bookings
- Existing bookings beyond the new limit are not retroactively cancelled

---

## 19. AI/ML Features

### 19.1 Prophet (Demand Forecasting)

| Attribute | Value |
|-----------|-------|
| Purpose | Predict delivery volume by date |
| Cold start threshold | 90 days of training data |
| Metric | MAPE (Mean Absolute Percentage Error) |
| Toggle | `ai_prophet_enabled` config flag |
| Use case | Admin capacity planning |

### 19.2 XGBoost (ETA Prediction)

| Attribute | Value |
|-----------|-------|
| Purpose | Predict delivery duration per order |
| Cold start threshold | 200 completed deliveries |
| Features | Distance, day-of-week, hour-of-day, area cluster, batch size, route position |
| Metrics | MAE, within-30-minute accuracy % |
| Toggle | `ai_xgboost_enabled` config flag |
| Fallback | Returns 60-minute default window if model disabled or insufficient data |

### 19.3 Training Data Collection

| Trigger | Data Captured |
|---------|---------------|
| Booking created | Booking date, daily booking count |
| POD submitted | Distance (haversine), duration (OFD→delivered), area cluster, batch size, route position, day-of-week, hour-of-day |

### 19.4 Retraining

- Admin-triggered via dashboard
- Targets: `all`, `prophet`, or `xgboost`
- Last retrain date tracked in system config

---

## 20. System Configuration

| Parameter | Default | Description |
|-----------|---------|-------------|
| `daily_capacity_limit` | 150 | Max orders per delivery date |
| `dbscan_eps_km` | 3 | DBSCAN clustering radius (km) |
| `dbscan_min_samples` | 2 | Min points for DBSCAN core cluster |
| `max_stops_per_batch` | 25 | Split clusters exceeding this |
| `min_stops_per_batch` | (configurable) | Merge batches below threshold |
| `default_delivery_window_minutes` | 60 | ETA fallback if model unavailable |
| `ai_prophet_enabled` | Boolean | Toggle Prophet forecasting |
| `ai_xgboost_enabled` | Boolean | Toggle XGBoost ETA |

### Time Handling

- All dates use Philippine Time (PHT = UTC+8)
- Date key format: `YYYY-MM-DD`
- Timestamps: UTC ISO 8601

---

## 21. Scenario Matrix

### 21.1 Booking Scenarios

| Scenario | Outcome |
|----------|---------|
| Member books for tomorrow, capacity available | Booking confirmed; stops created; admin notified |
| Member books for tomorrow, capacity full | Booking rejected: "Selected delivery date is at capacity" |
| Member books for today (standard mode, production) | Rejected: pickup date must be tomorrow or later |
| Member books for today (intraday mode) | Intraday insertion flow triggered; nearest rider searched |
| Member books intraday, no rider within 15 km | Error: "No available rider is close enough. Your pickup has been scheduled for tomorrow." |
| Member books intraday, rider available | Rider notified with 10-min expiry alert |
| Suspended member tries to book | Blocked at login: "Your account is suspended" |
| Pending member tries to book | Blocked: member features inaccessible until approved |
| Admin rejects a registration without a reason (missing, empty or whitespace) | 400: "Give the reason for rejecting this registration"; member stays `pending` |
| Admin books for today | Allowed (admin bypass on date restriction) |
| Admin books, capacity full | Still rejected (capacity applies to admins too) |

### 21.2 Batch Generation Scenarios

| Scenario | Outcome |
|----------|---------|
| 50 stops for Bulacan hub, eps=3km | DBSCAN clusters stops; multiple batches created per geographic cluster |
| Cluster has 30 stops (> max 25) | Cluster split into sub-clusters |
| Cluster has 1 stop (< min_samples) | Noise point; merged into nearest cluster within 4.5km; otherwise unassigned |
| No riders available for hub | Batches created without rider assignment; admin must assign manually |
| Rider covers "Makati, BGC" and batch is in Makati | High affinity score; likely auto-assigned |
| Rider already has 3 confirmed batches | Score penalized (-36 pts for batches, -1.5 per stop); less likely assigned |
| Admin sets maxBatches=5 but generation produces 8 | Smallest batches merged until 5 remain; same-hub constraint respected |

### 21.3 Batch Management Scenarios

| Scenario | Outcome |
|----------|---------|
| Admin tries to merge batches from different hubs | Rejected: same hub required |
| Admin tries to merge batches from different dates | Rejected: same date required |
| Admin moves a pickup stop to another batch | Delivery stop for same order automatically cascades to follow |
| Admin moves a delivery stop without its pickup | Allowed only if pickup is in the target batch or already completed |
| Admin confirms batch without rider | Rejected: rider assignment required |
| Admin deletes confirmed batch | Rejected: only draft batches can be deleted |
| Admin edits stops on confirmed batch | Rejected: confirmed batch stops are immutable |

### 21.4 Delivery Execution Scenarios

| Scenario | Outcome |
|----------|---------|
| Rider tries to execute stop #3 when stop #2 is incomplete | Blocked: "Complete earlier stops in sequence first" |
| Rider marks pickup complete | Status: assigned → picked_up → in_transit → arrived_at_hub (sequence) |
| Rider marks delivery as out-for-delivery | Status: assigned → out_for_delivery; live tracking becomes visible to member |
| Rider submits POD | Status → delivered (terminal); earnings +50 PHP; training data captured |
| Rider submits POD for already-delivered order | Existing POD returned (idempotent, no duplicate) |
| Rider marks delivery as failed | Status → failed_attempt; rider chooses: reschedule or return to sender |
| Rider reschedules failed delivery | Status → rescheduled → confirmed; re-enters pipeline for future date |

### 21.5 Intraday Insertion Scenarios

| Scenario | Outcome |
|----------|---------|
| Rider accepts within 10 minutes | Stops added to current batch; route re-optimized; member notified |
| Rider declines with reason | Order rescheduled to tomorrow; member + admins notified |
| 10 minutes pass, no response | Alert expires on rider's screen; server-side auto-decline pending implementation |
| Multiple available riders within 15km | Closest rider by Haversine distance is selected |
| Rider accepts but has no active batch | New batch created for the stops |

### 21.6 Cancellation Scenarios

| Scenario | Outcome |
|----------|---------|
| Member cancels `order_placed` order | Cancelled immediately |
| Member cancels `confirmed` order | Cancelled immediately |
| Member tries to cancel `batched` order | Rejected: order already in batch processing |
| Member tries to cancel `assigned` order | Rejected: rider already assigned |
| Member tries to cancel `out_for_delivery` order | Rejected: delivery in progress |
| Admin cancels `batched` order (draft batch) | Allowed; stop removed from batch; batch count refreshed |

### 21.7 Edge Cases

| Scenario | Outcome |
|----------|---------|
| Same member books identical addresses twice | Both bookings accepted (no duplicate detection) |
| Rider goes offline during active batch | Batch remains assigned; rider status changes to `offline`; admin may need to reassign |
| GPS unavailable for rider | Without a recorded position, live tracking shows "Waiting for GPS" and the dropoff destination; a retained position shows "GPS Active" with "Last updated" |
| Google Maps key missing | Map features degrade gracefully without configuration instructions; member live tracking keeps the destination and any "Last updated" timestamp; address search uses fallback; batch review keeps the stop sequence |
| Python ML dependencies not installed | DBSCAN falls back to JavaScript; Prophet/XGBoost return defaults |
| Batch generation run twice for same date | First run's drafts cleared; new drafts replace them |
| Two admins generate batches simultaneously | Last write wins; first run's drafts may be overwritten |

---

*Document generated from codebase analysis. All rules reflect the implemented system behavior as of the current codebase state.*
