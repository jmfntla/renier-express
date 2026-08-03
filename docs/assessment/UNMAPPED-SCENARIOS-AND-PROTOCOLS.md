# Renier Express: Unmapped Scenarios & Missing Protocols

> This document identifies every operational scenario **not yet handled** by the current system. Each scenario includes: what triggers it, what should happen, prerequisites, constraints, and expected outcomes. Use this as the blueprint for hardening the platform into a production-grade logistics operation.

---

## Table of Contents

1. [Order Lifecycle Gaps](#1-order-lifecycle-gaps)
2. [Rider Disruptions & Continuity](#2-rider-disruptions--continuity)
3. [Batch Operations Edge Cases](#3-batch-operations-edge-cases)
4. [Payment & Financial Handling](#4-payment--financial-handling)
5. [Failed Delivery Escalation](#5-failed-delivery-escalation)
6. [Return Logistics](#6-return-logistics)
7. [Time-Based Rules & Cut-offs](#7-time-based-rules--cut-offs)
8. [Capacity & Surge Management](#8-capacity--surge-management)
9. [Geographic & Coverage Gaps](#9-geographic--coverage-gaps)
10. [Member Behavioral Scenarios](#10-member-behavioral-scenarios)
11. [Rider Accountability & Performance](#11-rider-accountability--performance)
12. [Dispute & Exception Handling](#12-dispute--exception-handling)
13. [Concurrency & Data Integrity](#13-concurrency--data-integrity)
14. [Communication Failures & Offline Scenarios](#14-communication-failures--offline-scenarios)
15. [Multi-Actor Conflicts](#15-multi-actor-conflicts)
16. [Audit, Compliance & Data Retention](#16-audit-compliance--data-retention)
17. [Operational Calendar](#17-operational-calendar)
18. [Hub Operations](#18-hub-operations)

---

## 1. Order Lifecycle Gaps

### 1.1 Member Wants to Change Delivery Address After Booking

**Currently:** No mechanism exists. Address is immutable once the order is created.

**Scenario:** Member realizes they entered the wrong delivery address 10 minutes after booking.

| Phase | Rule |
|-------|------|
| **Prerequisite** | Order status is `order_placed` or `confirmed` (not yet batched) |
| **Constraint** | New address must be within a serviceable coverage zone |
| **Constraint** | New address may change the assigned hub — if hub changes, stop records must be re-created |
| **Constraint** | If order is already `batched`, address change is blocked — member must cancel and rebook |
| **Outcome** | Pickup and/or delivery stop coordinates + formatted address updated; hub re-evaluated; admin notified of the modification |
| **Rejection** | If status is `batched` or beyond: "Your order is already being processed. Please contact support." |

### 1.2 Member Wants to Change the Delivery Date

**Currently:** No mechanism. Only `rescheduled` status (after failed delivery) changes the date.

**Scenario:** Member booked for Friday but now needs Saturday delivery.

| Phase | Rule |
|-------|------|
| **Prerequisite** | Status is `confirmed` (not yet batched) |
| **Constraint** | New delivery date must pass the same capacity check as a fresh booking |
| **Constraint** | New delivery date must be >= pickup date |
| **Constraint** | If the order is `batched`, the stop must be removed from its batch first (batch stop count refreshed) |
| **Outcome** | `preferredDeliveryDate` updated; capacity re-checked; if previously batched, order reverts to `confirmed` |
| **Rejection** | Status `assigned` or beyond: blocked entirely |

### 1.3 Member Wants to Edit Item Description or Recipient Details

**Currently:** No edit endpoint exists post-creation.

| Phase | Rule |
|-------|------|
| **Prerequisite** | Status is `order_placed`, `confirmed`, or `batched` (before physical handling) |
| **Constraint** | Recipient phone/name changes must propagate to the delivery stop's contact fields |
| **Constraint** | Item description changes are cosmetic and don't affect routing |
| **Outcome** | Fields updated; if batched, rider sees updated info on next data refresh |
| **Rejection** | Status `assigned` or beyond: "Rider has already received this order's details." |

### 1.4 Duplicate Booking Detection

**Currently:** No detection. A member can book the exact same pickup→delivery→date combination unlimited times.

| Phase | Rule |
|-------|------|
| **Trigger** | Member submits a booking where pickup address, delivery address, delivery date, and recipient all match an existing non-cancelled order |
| **Constraint** | Match is approximate: same coordinates (within 100m radius) + same date + same recipient phone |
| **Outcome** | Warning shown to member: "You already have a similar booking for this date. Continue anyway?" |
| **Not a block** | Member can override — legitimate scenarios exist (multiple parcels to same person) |

### 1.5 Order Stuck in `confirmed` With No Upcoming Batch Run

**Currently:** Confirmed orders sit indefinitely until an admin runs batch generation for that date.

| Phase | Rule |
|-------|------|
| **Trigger** | Order's `preferredDeliveryDate` is today or past, and no batch exists for that date |
| **Constraint** | System should surface this to admin dashboard as "X orders unbatched for today/overdue dates" |
| **Escalation** | If delivery date has passed and order is still `confirmed`: auto-flag as "overdue — requires admin action" |
| **Outcome** | Admin alert on dashboard; optional: push notification to admin |

### 1.6 Order Placed for a Date Very Far in the Future

**Currently:** No upper bound on booking dates. A member could book for 2028.

| Phase | Rule |
|-------|------|
| **Constraint** | Maximum advance booking window: 30 days from today |
| **Rejection** | "Bookings can only be made up to 30 days in advance." |
| **Rationale** | Prevents stale bookings, capacity gaming, and data clutter |

---

## 2. Rider Disruptions & Continuity

### 2.1 Rider Goes Offline / Unresponsive During Active Batch

**Currently:** No mechanism. Batch stays assigned to the unresponsive rider indefinitely.

| Phase | Rule |
|-------|------|
| **Detection** | Rider's last GPS update is older than 15 minutes while they have an active (incomplete) batch |
| **Alert** | Admin receives "Rider [name] unresponsive — last seen [time] at [location]. Batch [code] has [X] incomplete stops." |
| **Constraint** | System does NOT auto-reassign — admin must make the call (rider may be in a dead zone, not actually absent) |
| **Admin options** | (a) Wait; (b) Reassign batch to another available rider; (c) Split remaining stops to multiple riders |
| **On reassignment** | Original rider's incomplete stops transfer to new rider; completed stops stay attributed to original rider for earnings; new rider gets a fresh route optimization |
| **Notification** | Original rider notified: "Your batch [code] has been reassigned." New rider notified of assignment |

### 2.2 Rider's Vehicle Breaks Down Mid-Route

**Currently:** No vehicle status tracking or breakdown handling.

| Phase | Rule |
|-------|------|
| **Trigger** | Rider reports breakdown (new action in app: "Report Issue" → "Vehicle Problem") |
| **Immediate effect** | Rider status → `unavailable_breakdown`; all incomplete stops in current batch flagged |
| **Admin alert** | "Rider [name] reported vehicle breakdown at [location]. [X] stops remaining in batch [code]." |
| **Constraint** | Completed stops and PODs remain attributed to the original rider |
| **Constraint** | Parcels already picked up but not delivered are physically with the broken-down rider — admin must coordinate physical handoff |
| **Admin options** | (a) Send replacement rider to take over parcels; (b) Reschedule remaining stops to next day |
| **Handoff protocol** | If physical handoff: both riders must be at same location; new rider scans/confirms receipt of parcels; admin confirms transfer in system |

### 2.3 Rider Completes Some Stops, Then Shift Ends (Partial Batch Completion)

**Currently:** No shift system. No concept of "partially done for today, continue tomorrow."

| Phase | Rule |
|-------|------|
| **Trigger** | Rider has completed 12 of 18 stops. Remaining 6 have delivery windows that have passed for today. |
| **Constraint** | Completed stops remain `delivered`. Incomplete stops must not vanish. |
| **Options** | (a) Remaining stops carry over to rider's batch for tomorrow; (b) Admin reassigns remaining stops to another rider for today; (c) Remaining stops return to `confirmed` and re-enter next batch generation |
| **Default behavior** | Remaining stops should carry over as a "continuation batch" assigned to the same rider for the next business day |
| **Notification** | Member notified: "Your delivery has been rescheduled to [tomorrow]. Your rider will complete delivery on the next route." |

### 2.4 Rider Accepts Intraday Insertion Then Goes Offline

**Currently:** No timeout or recovery after acceptance.

| Phase | Rule |
|-------|------|
| **Detection** | Rider accepted intraday order but GPS silent for 15+ minutes, and pickup stop is not yet completed |
| **Escalation** | Admin alert: "Intraday order [ref] accepted by [rider] but no activity for [X] minutes" |
| **Admin action** | Reassign to another nearby available rider, or reschedule to standard delivery |
| **Member notification** | "We're working on your same-day pickup. Updated status shortly." |

### 2.5 No Riders Available for an Entire Hub on a Given Day

**Currently:** Batches are created without riders; admin must manually assign. But no alert exists.

| Phase | Rule |
|-------|------|
| **Detection** | Batch generation completes; one or more batches have no rider assignment and no available riders match the hub |
| **Alert** | Admin notification: "No riders available for [hub] on [date]. [X] batches / [Y] stops unassigned." |
| **Constraint** | Batches cannot be confirmed without riders — they sit as drafts |
| **Escalation** | If delivery date arrives with unassigned batches: flag all affected orders as "at risk" on admin dashboard |

---

## 3. Batch Operations Edge Cases

### 3.1 Concurrent Admins Generating Batches for the Same Date

**Currently:** No locking. Two admins can hit "Generate" simultaneously and create conflicting draft sets.

| Phase | Rule |
|-------|------|
| **Constraint** | Batch generation must acquire a per-date lock before executing |
| **If locked** | Second admin sees: "Batch generation for [date] is already in progress. Please wait." |
| **Lock duration** | Released after generation completes or after 2-minute timeout (guard against crashes) |
| **Outcome** | Only one batch set exists per generation run; no duplicates |

### 3.2 Admin Confirms a Batch, Then Rider Declines (Post-Confirmation Rejection)

**Currently:** Once confirmed, there is no "rider decline" mechanism.

| Phase | Rule |
|-------|------|
| **Trigger** | Rider receives batch notification but cannot fulfill (sick, prior commitment) |
| **Prerequisite** | Batch is confirmed but NO stops have been executed yet (all still `assigned`) |
| **Constraint** | If any stop is `picked_up` or beyond, batch cannot be un-confirmed |
| **Admin action** | "Revoke confirmation" → batch returns to draft; rider unassigned; stops revert to `batched`; new rider can be assigned |
| **Notification** | Affected customers notified: "Your delivery assignment is being updated. No action needed." |

### 3.3 Orphaned Stops That Never Get Batched

**Currently:** Unassigned stops returned from generation but no follow-up mechanism.

| Phase | Rule |
|-------|------|
| **Trigger** | Stops that are noise points too far from any cluster and couldn't be merged |
| **Aging rule** | If a stop has been unbatched for more than 24 hours past its preferred delivery date: escalate |
| **Escalation** | Admin dashboard widget: "X overdue unbatched stops" with order details |
| **Admin options** | (a) Manually create a batch for these stops; (b) Reschedule to a future date; (c) Contact member to negotiate |
| **Auto-action** | After 48 hours overdue: auto-notify member: "Your delivery is delayed. We're working on scheduling." |

### 3.4 Batch With Mixed Pickup and Delivery Dates

**Currently:** All stops in a batch share the same `batchDate`, but pickup and delivery dates on orders can differ.

| Phase | Rule |
|-------|------|
| **Constraint** | A batch should only contain stops whose relevant date (pickup date for pickup stops, delivery date for delivery stops) matches the batch date |
| **Edge case** | If an order has pickup on Monday and delivery on Tuesday, the pickup stop goes into Monday's batch and delivery stop goes into Tuesday's batch |
| **Violation scenario** | If both stops end up in the same batch, rider would need to hold the parcel overnight — this requires hub storage tracking |

### 3.5 Very Large Single-Location Orders (Many Parcels, One Address)

**Currently:** Each booking creates one pickup + one delivery stop. 20 bookings from the same sender = 20 pickup stops at the same address.

| Phase | Rule |
|-------|------|
| **Detection** | DBSCAN clusters co-located pickups together (same address = same cluster, distance ~0) |
| **Optimization** | Multiple pickups at the same address should be consolidated into a single physical stop with multiple parcels |
| **Constraint** | Rider sees "Pickup: 8 parcels at [address]" instead of 8 separate stops |
| **Route effect** | Route optimization treats co-located stops as a single node with extended service time |

---

## 4. Payment & Financial Handling

### 4.1 COD (Cash on Delivery) Amount Tracking

**Currently:** Only `paid`/`unpaid` boolean. No amount field exists.

| Phase | Rule |
|-------|------|
| **Requirement** | Order must have optional `codAmount` field (decimal, nullable) |
| **Constraint** | If `codAmount > 0`, rider must collect exact amount at delivery |
| **POD integration** | POD submission should include `amountCollected` field |
| **Discrepancy** | If `amountCollected != codAmount`: flag for admin review; do not block POD submission |
| **Reconciliation** | Daily report: sum of `codAmount` vs sum of `amountCollected` per rider |

### 4.2 Rider Fails to Collect COD Payment

**Currently:** No handling. Rider can mark `paid` or `unpaid` without consequence.

| Phase | Rule |
|-------|------|
| **Trigger** | POD submitted with `paymentStatus = unpaid` and order has `codAmount > 0` |
| **Constraint** | Order is still marked `delivered` (parcel was handed over) |
| **Escalation** | Admin alerted: "Rider [name] delivered order [ref] without collecting COD payment of PHP [amount]" |
| **Follow-up** | Admin can: (a) Mark as resolved (member paid via other means); (b) Flag rider for collection failure; (c) Create a receivable against the member |

### 4.3 Rider Cash Remittance

**Currently:** No mechanism to track how much cash a rider owes back to the company from COD collections.

| Phase | Rule |
|-------|------|
| **Trigger** | End of rider's shift or end of day |
| **Calculation** | Sum of all `amountCollected` from PODs for that day minus rider earnings |
| **Constraint** | Rider must remit net amount to company/hub |
| **Tracking** | `remittance` record: rider, date, amountDue, amountRemitted, status (pending/completed/discrepancy) |
| **Discrepancy** | If `amountRemitted != amountDue`: flagged for admin review |

### 4.4 Refund for Cancelled Orders

**Currently:** Cancellation sets status to `cancelled` but no financial reversal.

| Phase | Rule |
|-------|------|
| **Trigger** | If the member pre-paid (not COD) and then cancels |
| **Constraint** | Refund only if status was `order_placed` or `confirmed` (no handling or transit occurred) |
| **Outcome** | Refund record created; admin must process manually or auto-refund if payment gateway integrated |
| **No refund** | If cancellation after pickup (parcel already in transit) — no automatic refund; dispute path instead |

### 4.5 Pricing and Service Fees

**Currently:** No pricing model. No service fee, delivery fee, or distance-based pricing.

| Phase | Rule |
|-------|------|
| **Requirement** | Define delivery fee structure: flat rate, distance-based, or zone-based |
| **Calculation point** | At booking creation, after hub and distance are calculated |
| **Display** | Member sees fee before confirming booking |
| **Constraint** | Fee locked at booking time — route changes by admin don't retroactively change the fee |

---

## 5. Failed Delivery Escalation

### 5.1 Repeated Failed Delivery Attempts

**Currently:** `failed_attempt` can cycle to `rescheduled` → `confirmed` → `batched` → `assigned` → `out_for_delivery` → `failed_attempt` indefinitely.

| Phase | Rule |
|-------|------|
| **Constraint** | Track `failedAttemptCount` on each order |
| **Escalation ladder** | Attempt 1: Reschedule automatically. Attempt 2: Reschedule + notify admin. Attempt 3: Auto-transition to `returned_to_sender` + notify member + notify admin |
| **Member notification** | Attempt 1: "Delivery attempt unsuccessful. Rescheduled for [date]." Attempt 2: "Second delivery attempt failed. Please verify your address and availability." Attempt 3: "After 3 attempts, your parcel is being returned to sender." |
| **Override** | Admin can reset the counter and force another attempt if member provides new info |

### 5.2 Failed Delivery Reason Categorization

**Currently:** No structured reason. Only a free-text rider remark.

| Phase | Rule |
|-------|------|
| **Required reasons** | `recipient_unavailable`, `wrong_address`, `refused_by_recipient`, `access_restricted`, `weather_unsafe`, `other` |
| **Constraint** | Rider must select a reason before marking `failed_attempt` |
| **Routing** | `wrong_address` → prompt member for address correction before rescheduling |
| **Routing** | `refused_by_recipient` → escalate to admin (potential dispute) |
| **Routing** | `recipient_unavailable` → standard reschedule with member notification to ensure availability |

### 5.3 Partial Delivery (Multi-Parcel Orders)

**Currently:** No concept of partial delivery. Each order = one parcel.

| Phase | Rule |
|-------|------|
| **Future scenario** | If orders support multiple items/parcels: rider delivers 2 of 3 |
| **Constraint** | POD must record which items were delivered vs. which remain |
| **Status** | `partially_delivered` (new status) — order remains active for remaining items |
| **Earnings** | Rider earns per order, not per item — partial delivery still counts as one delivery if at least one item delivered |

---

## 6. Return Logistics

### 6.1 Return-to-Sender Workflow

**Currently:** `returned_to_sender` is a terminal status with no physical logistics workflow.

| Phase | Rule |
|-------|------|
| **Trigger** | Order transitions to `returned_to_sender` after max failed attempts or admin decision |
| **Physical flow** | Parcel is physically with the rider or at a hub. It must travel back to the original pickup address. |
| **New stop creation** | System creates a return stop: type = `RETURN`, destination = original pickup address, contact = original sender |
| **Batching** | Return stops grouped into return batches (can share a batch with regular pickups heading the same direction) |
| **Completion** | Rider delivers parcel back to sender; POD equivalent for returns: sender signature confirming receipt |
| **Status** | `returned_to_sender` → `return_in_transit` → `return_completed` |
| **Notification** | Member notified at each stage: "Your parcel is being returned." → "Your parcel has been returned to the sender." |

### 6.2 Customer-Initiated Return

**Currently:** No mechanism for a recipient to request a return after successful delivery.

| Phase | Rule |
|-------|------|
| **Trigger** | Member contacts support requesting return (wrong item, damaged, etc.) |
| **Time constraint** | Return request must be within 24 hours of delivery |
| **Prerequisite** | Original order must be in `delivered` status with POD |
| **Admin action** | Admin creates a return order: pickup from the delivery address, delivery to the original pickup address |
| **Linkage** | Return order references original order ID (`returnForOrderId`) |
| **Cost** | Return fee policy: who pays? Member, sender, or waived? (business decision required) |

---

## 7. Time-Based Rules & Cut-offs

### 7.1 Batch Generation Cut-off Time

**Currently:** Admin can generate batches at any time. No deadline enforcement.

| Phase | Rule |
|-------|------|
| **Rule** | Batches for date D should be generated by D-1 at 8:00 PM PHT |
| **Warning** | After 8:00 PM, admin sees: "Late batch generation for [date]. Riders may have limited time to review routes." |
| **Hard cutoff** | On the delivery date itself: batch generation still allowed but flagged as "same-day batch — may cause delays" |
| **Rationale** | Riders need time to review routes; late generation reduces preparation quality |

### 7.2 Batch Confirmation Deadline

**Currently:** No deadline for confirming draft batches.

| Phase | Rule |
|-------|------|
| **Rule** | Draft batches for date D must be confirmed by D at 6:00 AM PHT |
| **Warning** | After 6:00 AM on delivery day: "Unconfirmed batches for today. Riders cannot see their routes." |
| **Escalation** | Auto-notify all admins if unconfirmed batches exist at 6:00 AM |
| **No auto-confirm** | System should never auto-confirm — rider assignment requires human judgment |

### 7.3 Booking Creation Cut-off for Next-Day Delivery

**Currently:** A member can book at 11:59 PM for tomorrow's delivery. No cutoff.

| Phase | Rule |
|-------|------|
| **Rule** | Standard bookings for next-day delivery must be placed by 6:00 PM PHT the day before |
| **After cutoff** | Earliest available delivery date shifts to D+2 |
| **Exception** | Admin-created bookings exempt from cutoff |
| **Display** | UI shows cutoff countdown: "Order in the next [X hours] for tomorrow's delivery" |

### 7.4 Time Window Enforcement During Delivery

**Currently:** Time windows (morning/afternoon/evening) influence route ordering but aren't enforced as SLAs.

| Phase | Rule |
|-------|------|
| **Definition** | Morning: 8:00 AM–12:00 PM; Afternoon: 12:00 PM–5:00 PM; Evening: 5:00 PM–8:00 PM |
| **Soft enforcement** | If rider arrives outside the window: system logs it as a "window breach" but delivery proceeds |
| **Tracking** | `windowBreachCount` per rider per week — feeds into performance metrics |
| **Member visibility** | "Your delivery is expected in the [morning/afternoon/evening]" — not an exact time promise |
| **SLA threshold** | If >20% of deliveries breach windows: admin alert for capacity or routing review |

### 7.5 Operating Hours

**Currently:** No concept of operating hours. Riders could theoretically deliver at midnight.

| Phase | Rule |
|-------|------|
| **Rule** | Operating hours: 7:00 AM – 9:00 PM PHT |
| **Constraint** | Rider app should warn: "Operating hours end in [X minutes]" when approaching 9 PM |
| **Stops after hours** | Remaining incomplete stops carry over to next day |
| **Intraday cutoff** | Intraday insertions not accepted after 5:00 PM PHT |
| **GPS tracking** | Location tracking pauses outside operating hours (privacy) |

---

## 8. Capacity & Surge Management

### 8.1 Capacity Spike — Sudden Volume Exceeding Rider Availability

**Currently:** Capacity is per-date order count (150) but doesn't consider rider availability.

| Phase | Rule |
|-------|------|
| **Gap** | 150 orders could be accepted but only 3 riders available — batches too large |
| **New constraint** | Effective capacity = min(`daily_capacity_limit`, `available_riders * max_stops_per_rider`) |
| **`max_stops_per_rider`** | Configurable; suggested default: 25 stops |
| **Display** | Admin dashboard: "Capacity: 150 orders / Rider capacity: 75 stops (3 riders × 25)" |
| **Warning** | If accepted orders > rider capacity: "Warning: more orders than rider capacity. Consider recruiting additional riders or reducing tomorrow's capacity." |

### 8.2 Surge Pricing or Priority Surcharge

**Currently:** No pricing model at all.

| Phase | Rule |
|-------|------|
| **Trigger** | Daily bookings exceed 80% of capacity |
| **Option** | Surcharge applied to remaining bookings: "High demand surcharge: +PHP [X]" |
| **Constraint** | Member sees surcharge before confirming; opt-in |
| **Alternative** | No surcharge but longer delivery windows displayed |

### 8.3 Waitlist When Capacity Is Full

**Currently:** Capacity full = booking rejected. No alternative offered.

| Phase | Rule |
|-------|------|
| **Trigger** | Member tries to book for a date at capacity |
| **Option** | "This date is full. Would you like to: (a) Book for [next available date] or (b) Join the waitlist for [requested date]?" |
| **Waitlist behavior** | If a cancellation opens a slot: first waitlisted member notified, given 1 hour to confirm |
| **Expiry** | Waitlist position expires at 6:00 PM the day before |

---

## 9. Geographic & Coverage Gaps

### 9.1 Order Placed Outside All Coverage Zones

**Currently:** Hub assignment uses nearest of two hubs. Any coordinate on earth gets assigned to one of them.

| Phase | Rule |
|-------|------|
| **Constraint** | Define a maximum service radius per hub (e.g., 50 km from hub coordinates) |
| **Check** | If both pickup and delivery are within the service radius: accepted |
| **If outside** | Booking rejected: "This address is outside our current service area." |
| **Edge case** | Pickup inside service area, delivery outside: rejected ("We cannot deliver to this location yet") |

### 9.2 Cross-Hub Orders (Pickup in Bulacan, Delivery in Makati)

**Currently:** Hub assigned based on delivery address only. No concept of inter-hub transfer.

| Phase | Rule |
|-------|------|
| **Scenario** | Pickup in Bulacan area, delivery in Makati area |
| **Current behavior** | Both stops assigned to Makati hub (nearest to delivery) — but Bulacan riders won't pick up in their area because the batch belongs to Makati |
| **Proposed flow** | (a) Pickup stop assigned to Bulacan hub, delivery stop assigned to Makati hub; (b) Bulacan rider picks up and drops at Bulacan hub; (c) Inter-hub transfer (logistics coordination); (d) Makati rider picks up from Makati hub and delivers |
| **Status flow** | `picked_up` → `in_transit` → `arrived_at_hub` (Bulacan) → `in_transit` (inter-hub) → `arrived_at_hub` (Makati) → `out_for_delivery` |
| **Constraint** | Adds 1 day minimum transit time for cross-hub orders |

### 9.3 Blacklisted or Restricted Addresses

**Currently:** No address blacklist.

| Phase | Rule |
|-------|------|
| **Trigger** | Repeated failed deliveries to same address; known inaccessible locations; dangerous areas |
| **Storage** | `blacklisted_addresses` table: coordinates, radius (meters), reason, created_by, active |
| **Check** | On booking creation: if pickup or delivery within radius of blacklisted coordinates → reject with reason |
| **Admin management** | Admin can add/remove/update blacklisted zones |
| **Override** | Admin-created bookings can override blacklist with acknowledgment |

---

## 10. Member Behavioral Scenarios

### 10.1 Member Booking Abuse (Excessive Cancellations)

**Currently:** No limit on cancellations. A member could book and cancel repeatedly.

| Phase | Rule |
|-------|------|
| **Tracking** | `cancellationCount` per member per rolling 30-day window |
| **Threshold** | >5 cancellations in 30 days: warning issued |
| **Escalation** | >10 cancellations in 30 days: account flagged for admin review; booking temporarily restricted |
| **Notification** | Warning: "You have cancelled [X] orders recently. Frequent cancellations may result in temporary booking restrictions." |

### 10.2 Member With Repeatedly Unreachable Recipients

**Currently:** No tracking of delivery success rate per member.

| Phase | Rule |
|-------|------|
| **Tracking** | `failedDeliveryRate` per member (failed / total delivered over 30 days) |
| **Threshold** | >30% failure rate: admin flagged |
| **Action** | Admin may contact member to verify addresses/recipients before further bookings |
| **No auto-block** | This is informational — human judgment required |

### 10.3 Member Account Deletion / Data Removal Request

**Currently:** No account deletion mechanism.

| Phase | Rule |
|-------|------|
| **Prerequisite** | No active (in-transit or assigned) orders |
| **Constraint** | All completed orders retained for audit/financial records but PII anonymized |
| **Process** | (a) Cancel any pending/confirmed orders; (b) Anonymize profile (name → "Deleted User", contact → null); (c) Deactivate auth account; (d) Retain order/financial records with anonymized references |
| **Irreversible** | Member must create a new account to return |

### 10.4 Inactive Member Auto-Deactivation

**Currently:** No concept of account dormancy.

| Phase | Rule |
|-------|------|
| **Trigger** | Member has not logged in or created a booking in 180 days |
| **Action** | Status → `dormant` (new status); auth credentials preserved but member appears inactive in admin lists |
| **On next login** | Auto-reactivate; member sees "Welcome back" with any service changes since last activity |
| **No data loss** | Dormant accounts retain all data — this is not deletion |

---

## 11. Rider Accountability & Performance

### 11.1 Rider Performance Scoring

**Currently:** Only delivery count tracked. No quality metrics.

| Metric | Calculation | Weight |
|--------|-------------|--------|
| On-time delivery rate | Deliveries within time window / total deliveries | 30% |
| Failed delivery rate | Failed attempts / total assigned | 25% |
| POD quality score | PODs with clear photo + signature / total PODs | 15% |
| Acceptance rate | Intraday insertions accepted / total offered | 15% |
| Customer complaints | Complaints linked to rider / total deliveries | 15% |

| Score Range | Rating | Action |
|-------------|--------|--------|
| 90-100% | Excellent | Priority for batch assignment |
| 75-89% | Good | Standard assignment |
| 60-74% | Fair | Admin review recommended |
| Below 60% | Poor | Probation; reduced assignments; performance improvement plan |

### 11.2 Rider Probation

**Currently:** No probation mechanism.

| Phase | Rule |
|-------|------|
| **Trigger** | Performance score below 60% for 2 consecutive weeks |
| **Effect** | Rider flagged; receives only supervised batches (smaller routes); admin notified weekly |
| **Recovery** | Score above 70% for 2 consecutive weeks → probation lifted |
| **Escalation** | Score below 50% for 4 weeks → admin must decide: additional training or deactivation |

### 11.3 Rider Deactivation

**Currently:** No deactivation workflow beyond admin removing them.

| Phase | Rule |
|-------|------|
| **Prerequisite** | Rider has NO active (in-progress) batches |
| **Constraint** | If rider has active batches: must reassign all before deactivation |
| **Effect** | `isActive = false`; excluded from all future batch generation; cannot log in |
| **Pending earnings** | All earned amounts must be settled before deactivation |
| **Reversal** | Admin can reactivate; rider retains full history |

### 11.4 Rider Incentive Tiers

**Currently:** Flat PHP 50 per delivery, no bonuses.

| Tier | Threshold | Rate |
|------|-----------|------|
| Standard | 0-15 deliveries/day | PHP 50/delivery |
| Bonus | 16-25 deliveries/day | PHP 60/delivery |
| Surge | 26+ deliveries/day | PHP 75/delivery |
| Weekend bonus | Saturday/Sunday | +PHP 10/delivery |
| Intraday bonus | Same-day insertions | +PHP 25/delivery |

### 11.5 Rider Availability Commitment

**Currently:** Rider toggles `isAvailable` freely with no commitment tracking.

| Phase | Rule |
|-------|------|
| **Tracking** | Log every availability toggle with timestamp |
| **Pattern detection** | If rider goes offline during peak hours (8 AM–5 PM) more than 3 times per week: flag |
| **No penalty** | Informational for admin — riders are independent; no forced availability |
| **Planning use** | Historical availability patterns feed into capacity forecasting (Prophet model) |

---

## 12. Dispute & Exception Handling

### 12.1 Damaged Goods Claim

**Currently:** No damage reporting mechanism.

| Phase | Rule |
|-------|------|
| **Trigger** | Member reports damage within 24 hours of delivery, referencing order ID |
| **Evidence** | Member uploads photo of damaged goods |
| **Admin workflow** | Dispute created → admin reviews POD photo vs. damage photo → decision |
| **Outcomes** | (a) Claim valid: refund/replacement initiated; rider flagged if handling issue; (b) Claim denied: evidence insufficient; member notified with explanation |
| **Constraint** | Claims after 24 hours: still accepted but flagged as "late claim — limited liability" |

### 12.2 Wrong Delivery (Parcel Delivered to Wrong Person)

**Currently:** No wrong-delivery handling. POD signature from wrong person would go undetected.

| Phase | Rule |
|-------|------|
| **Trigger** | Member reports non-receipt despite `delivered` status |
| **Investigation** | Admin reviews: POD location vs. delivery address (distance check); POD signature; rider route |
| **If confirmed wrong delivery** | (a) Rider notified to retrieve parcel if possible; (b) Replacement delivery scheduled; (c) Rider performance flag |
| **Constraint** | GPS coordinates in POD must be within 200m of delivery address — if not, auto-flag at POD submission |

### 12.3 Missing Parcel (Rider Claims Delivered, Member Says Not Received)

**Currently:** No dispute resolution path.

| Phase | Rule |
|-------|------|
| **Trigger** | Member opens dispute: "Not received" |
| **Evidence review** | POD photo, POD signature, POD GPS, rider route history |
| **If POD GPS > 200m from delivery address** | Likely misdelivery → favor member |
| **If POD GPS valid + photo clear** | Likely received → favor rider; suggest member check with household |
| **Escalation** | If unresolved: admin manual investigation; potential rider interview |

### 12.4 Dispute Status Lifecycle

| Status | Meaning |
|--------|---------|
| `opened` | Member or admin created the dispute |
| `under_review` | Admin is investigating |
| `resolved_favor_member` | Outcome in member's favor (refund/redeliver) |
| `resolved_favor_rider` | No rider fault found |
| `closed` | No further action |

---

## 13. Concurrency & Data Integrity

### 13.1 Batch Generation Lock

**Currently:** No locks. Concurrent generation creates duplicates.

| Phase | Rule |
|-------|------|
| **Implementation** | `batch_generation_locks` table with `dateKey` (unique) + `lockedBy` (admin ID) + `lockedAt` (timestamp) |
| **Acquire** | Before generation: insert lock row; fail if already exists |
| **Release** | After generation completes (success or failure): delete lock row |
| **Staleness** | If `lockedAt` > 2 minutes ago: lock is considered stale and can be overridden |

### 13.2 Optimistic Concurrency on Batch Edits

**Currently:** No version tracking. Two admins editing the same batch overwrite each other.

| Phase | Rule |
|-------|------|
| **Implementation** | `version` integer on batch record; incremented on every update |
| **Edit flow** | Admin reads batch (version=3) → edits → submits with version=3 → server checks version still 3 → applies → version=4 |
| **Conflict** | If version mismatch: "This batch was modified by another admin. Please refresh and try again." |

### 13.3 Stop Movement Atomicity

**Currently:** Moving a stop updates multiple records without a transaction boundary.

| Phase | Rule |
|-------|------|
| **Risk** | Partial failure leaves stops in inconsistent state (removed from source batch, not added to target) |
| **Constraint** | Stop move must be atomic: either all records update or none do |
| **Rollback** | On failure: stop remains in original batch; admin notified of failure |

---

## 14. Communication Failures & Offline Scenarios

### 14.1 Rider App Loses Connection During POD Submission

**Currently:** POD submission is a single API call. If it fails, rider must retry manually.

| Phase | Rule |
|-------|------|
| **Constraint** | POD data (photo, signature, coordinates) must be saved locally on device before submission |
| **Retry** | App auto-retries submission when connectivity restored |
| **Indicator** | "POD saved locally — will submit when connected" |
| **Timeout** | If not submitted within 2 hours of capture: admin notified |
| **Idempotency** | Server accepts duplicate submissions gracefully (existing behavior — returns existing POD) |

### 14.2 Member App Shows Stale Data Due to Network Issues

**Currently:** Relies on polling/realtime. No "data freshness" indicator.

| Phase | Rule |
|-------|------|
| **Indicator** | Show "Last updated: [time]" on booking detail and tracking screens |
| **Stale threshold** | If last update > 60 seconds: show "Reconnecting..." banner |
| **Manual refresh** | Pull-to-refresh always available |
| **Offline** | If fully offline: "You're offline. Showing last known status." |

### 14.3 FCM Push Delivery Failure

**Currently:** FCM errors logged but no fallback.

| Phase | Rule |
|-------|------|
| **Fallback** | In-app notification always created (current behavior — good) |
| **Token cleanup** | If FCM returns "token not registered" error: delete that token from database |
| **No SMS fallback** | Current baseline uses the persistent in-app notification when push delivery fails; release requirements must explicitly decide whether an SMS or email fallback is required |

### 14.4 Rider GPS Completely Unavailable

**Currently:** Location recorded if available; no fallback.

| Phase | Rule |
|-------|------|
| **Constraint** | Rider can still execute deliveries without GPS (not blocked) |
| **POD impact** | POD latitude/longitude will be null — admin can review via photo/signature evidence |
| **Tracking impact** | Member tracking shows "GPS unavailable for this rider" instead of map |
| **Admin flag** | If rider has >50% PODs without GPS: flag for app/device troubleshooting |

---

## 15. Multi-Actor Conflicts

### 15.1 Member Cancels While Rider Is En Route

**Currently:** Member cannot cancel once status is `batched` or beyond. But what if they call support?

| Phase | Rule |
|-------|------|
| **Admin-initiated cancellation** | Admin can cancel `batched` or `assigned` orders from the admin panel |
| **If `out_for_delivery`** | Cannot cancel — rider is physically en route with the parcel |
| **Rider notification** | Immediate push: "Order [ref] has been cancelled. Skip this stop." |
| **Route impact** | Stop marked as `cancelled` and removed from active route sequence |
| **Parcel handling** | Rider must return parcel to hub or sender — creates a return stop |

### 15.2 Admin Edits Batch While Rider Is Viewing Route

**Currently:** No mechanism. Rider's view would become stale.

| Phase | Rule |
|-------|------|
| **Constraint** | Confirmed batches are immutable (existing rule — prevents this for active batches) |
| **Draft batches** | Riders should not see draft batches — only confirmed ones |
| **If admin un-confirms** | Rider's batch disappears from their view on next refresh; push notification explains |

### 15.3 Two Riders Accept the Same Intraday Insertion

**Currently:** Intraday insertion is sent to one rider (nearest). No race condition.

| Phase | Rule |
|-------|------|
| **Edge case** | If system is modified to broadcast to multiple nearby riders |
| **Constraint** | First acceptance wins (atomic check-and-set on `intradayAcceptedBy` field) |
| **Loser** | Second rider sees: "This order has already been accepted by another rider." |

### 15.4 Member Creates Booking at Exact Capacity Limit

**Currently:** Capacity check reads count, then creates order. Not atomic.

| Phase | Rule |
|-------|------|
| **Race condition** | Two members simultaneously book the 150th slot |
| **Constraint** | Capacity check + order creation should be atomic |
| **If both succeed** | System accepts 151 orders — admin notified of over-capacity |
| **Tolerance** | Small over-capacity (1-3 orders) is acceptable; alert admin rather than reject |

---

## 16. Audit, Compliance & Data Retention

### 16.1 Admin Action Audit Log

**Currently:** No audit trail for admin actions.

| Action | Should Log |
|--------|-----------|
| Batch generation | Admin ID, date, timestamp, constraints used, result count |
| Batch confirmation | Admin ID, batch ID, rider assigned, timestamp |
| Batch deletion | Admin ID, batch ID, affected order count, timestamp |
| Stop movement | Admin ID, stop ID, from batch, to batch, timestamp |
| Member approval/rejection | Admin ID, member ID, decision, reason, timestamp |
| Member suspension/reactivation | Admin ID, member ID, action, reason, timestamp |
| Capacity override | Admin ID, old value, new value, timestamp |
| Invite code creation | Admin ID, code (masked), timestamp |
| AI model retrain | Admin ID, model target, timestamp |

### 16.2 Data Retention Policy

| Data Type | Retention | After Retention |
|-----------|-----------|-----------------|
| Active orders (non-terminal) | Indefinite | N/A |
| Completed orders + PODs | 2 years | Archive to cold storage; anonymize PII |
| Cancelled orders | 1 year | Delete |
| GPS location history | 90 days | Delete |
| Notifications | 90 days | Delete |
| AI training data | Indefinite | Anonymize after 2 years |
| Audit logs | 3 years | Archive |
| Member profiles (deleted accounts) | 30 days after deletion request | Full purge |

### 16.3 Reporting Exports

**Currently:** No export functionality.

| Report | Frequency | Contents |
|--------|-----------|----------|
| Daily operations summary | Daily, auto-generated at 10 PM | Orders created, completed, failed, capacity usage, rider performance |
| Rider earnings report | Weekly (Monday for prior week) | Per-rider breakdown: deliveries, earnings, COD collected, remittance due |
| Financial reconciliation | Monthly | Total COD collected, total rider earnings, net remittance, discrepancies |
| Member activity | On demand | Bookings, cancellations, disputes per member |

---

## 17. Operational Calendar

### 17.1 Holiday Handling

**Currently:** No holiday awareness. System operates identically every day.

| Phase | Rule |
|-------|------|
| **Holiday calendar** | Admin-configurable list of non-operating dates |
| **Booking constraint** | Members cannot select a holiday as a delivery date |
| **Display** | Calendar picker grays out holidays |
| **Existing bookings** | If a holiday is declared after bookings exist for that date: admin must manually reschedule |
| **Auto-shift** | If delivery date falls on a newly declared holiday: auto-shift to next business day; notify member |

### 17.2 Weekend Operations

**Currently:** No distinction between weekdays and weekends.

| Phase | Rule |
|-------|------|
| **Option A** | Weekends are operating days (current implicit behavior) — no change needed |
| **Option B** | Reduced capacity on weekends: `weekend_capacity_limit` (e.g., 75 instead of 150) |
| **Option C** | Weekends non-operating: same as holidays |
| **Decision required** | Business must choose; implement accordingly |

### 17.3 Weather/Force Majeure Suspension

**Currently:** No mechanism to suspend operations.

| Phase | Rule |
|-------|------|
| **Trigger** | Admin declares "Operations Suspended" for a date or date range |
| **Immediate effect** | All in-progress batches paused; riders notified: "Operations suspended due to [reason]. Secure parcels and await further instructions." |
| **Booking effect** | New bookings for suspended dates blocked: "Operations temporarily suspended for [date]. Please select another date." |
| **Existing bookings** | Auto-rescheduled to first post-suspension operating day |
| **Resumption** | Admin lifts suspension; riders notified; batch generation available for resumed date |

---

## 18. Hub Operations

### 18.1 Hub Capacity

**Currently:** Hubs are just geocoordinates. No physical capacity concept.

| Phase | Rule |
|-------|------|
| **Tracking** | `hub_capacity` (max parcels storable) per hub |
| **Check** | During batch generation: if hub's assigned batches exceed capacity → warn admin |
| **Action** | Admin can redirect overflow to alternate hub or split across dates |

### 18.2 Hub Operating Hours

**Currently:** No hub schedule concept.

| Phase | Rule |
|-------|------|
| **Definition** | Hub receiving hours: 6:00 AM – 8:00 PM PHT |
| **Constraint** | Riders arriving at hub outside hours: "Hub [name] is closed. Hold parcels and return during operating hours." |
| **Pickup hours** | Riders can only initiate pickups during hub hours |
| **After-hours arrivals** | Parcels held by rider until next morning — not ideal; minimize by enforcing operating hours in routing |

### 18.3 Adding New Hubs

**Currently:** Two hardcoded hubs (Bulacan and Makati).

| Phase | Rule |
|-------|------|
| **Requirement** | Hub configuration should be database-driven, not code constants |
| **Fields** | Name, coordinates, abbreviation (for batch codes), capacity, operating hours, active status |
| **Impact** | Booking hub assignment uses all active hubs for nearest-hub calculation |
| **Impact** | DBSCAN groups by hub — new hub = new geographic grouping |
| **Impact** | Rider affinity scoring needs new hub→zone mapping entries |

---

## Scenario Quick-Reference: "What Happens When..."

| # | Scenario | Current State | Recommended Protocol |
|---|----------|---------------|---------------------|
| 1 | Member changes mind about address after booking | No mechanism | Allow edit if pre-batched; block if batched+ |
| 2 | Rider gets sick mid-route with 10 parcels in van | No handling; batch stays assigned | Admin reassigns remaining stops; completed stays with original rider |
| 3 | Same parcel fails delivery 3 times | Infinite retry loop possible | Auto-return-to-sender after 3 attempts |
| 4 | Member says "didn't receive" but POD exists | No dispute path | Open dispute; compare POD GPS vs delivery address |
| 5 | Two admins generate batches simultaneously | Race condition; duplicate batches | Per-date generation lock |
| 6 | Rider accepts intraday then goes dark | No timeout post-acceptance | 15-min no-activity → admin alert |
| 7 | Typhoon hits; all deliveries unsafe | No suspension mechanism | Admin declares ops suspended; auto-reschedule |
| 8 | Member books 50 orders and cancels 48 | No abuse detection | Track cancellation rate; warn at threshold |
| 9 | COD order delivered but rider doesn't collect payment | Only "unpaid" flag; no follow-up | Alert admin; create receivable against member |
| 10 | Rider vehicle breaks down with parcels | No reporting mechanism | Rider reports issue; admin coordinates handoff |
| 11 | Delivery address is in a gated community, rider can't enter | Marked as failed_attempt with free text | Structured reason: "access_restricted"; prompt member for gate code |
| 12 | Member's recipient is at a different address temporarily | No address change post-booking | Allow member to update delivery address if pre-batched |
| 13 | Rider finishes 15 of 20 stops, it's 9 PM | No shift/hours concept | Remaining stops carry over to next day |
| 14 | Hub is physically full, can't receive more parcels | No hub capacity tracking | Admin warned during batch generation |
| 15 | App crashes during POD photo capture | Data lost; retry from scratch | Auto-save photo locally before submission |
| 16 | Admin deletes a batch that contains a same-day intraday order | Stops orphaned; no special handling | Intraday stops should be priority re-batched or rescheduled with member notification |
| 17 | Rider delivers to neighbor because recipient absent | POD signature is neighbor's; member may dispute | Require recipient name on POD; flag if name doesn't match order recipient |
| 18 | Order pickup scheduled Monday, delivery Tuesday — both in Monday batch | Rider would hold parcel overnight | Enforce: pickup stop in pickup-date batch, delivery stop in delivery-date batch |
| 19 | Member tries to book for Dec 25 (Christmas) | No holiday awareness; booking accepted | Reject with "This date is a holiday" |
| 20 | All 5 riders are unavailable, 80 orders confirmed for tomorrow | Batches created with no riders | Dashboard alert: "No riders available for [date]" at batch generation time |
| 21 | Rider marks wrong order as delivered (fat finger) | Terminal status, irreversible | Admin "revert delivery" action (creates investigation record, un-marks as delivered) |
| 22 | Power outage at hub; arrivals not logged | No fallback for hub-side logging | Mobile app works offline for status updates; sync when connection restored |
| 23 | Member books pickup at location A, but parcel is actually at location B | Rider goes to A, nobody there | Rider marks `wrong_address`; system prompts member for correct address before reschedule |
| 24 | Large corporate client sends 100 parcels/day from same address | 100 individual pickup stops at same coords | Consolidate co-located pickups into single physical stop |
| 25 | Rider completes delivery but forgets to submit POD | Order stays `out_for_delivery` indefinitely | After 4 hours OFD without POD: notify rider "Pending POD for order [ref]" |
| 26 | New hub opens in Cavite | Code change required (hardcoded hubs) | Make hubs database-driven; admin can add via dashboard |
| 27 | Member requests scheduled recurring deliveries (weekly) | No recurring booking support | Recurring booking template: auto-creates orders weekly on specified day |
| 28 | Admin accidentally confirms batch with wrong rider | No un-confirm mechanism | "Revoke confirmation" if no stops executed yet |
| 29 | Rider has 2 confirmed batches — which one first? | No multi-batch priority | Batch with earlier time-window stops goes first; or admin sets explicit priority |
| 30 | System generates 0 batches (all stops are noise/outliers) | Returns empty result; no alert | Alert: "No batches could be formed. All [X] stops are geographically isolated. Manual batching required." |

---

*This document covers scenarios not yet implemented. Each scenario should be evaluated for priority based on operational frequency and business impact before implementation.*
