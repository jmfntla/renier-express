# RENIER EXPRESS - USER FLOWS & INTERACTIONS (PART 1 of 3)
**Version:** 1.0  
**Part 1 Contains:** Overview, Admin Flows, Member Flows

---

## TABLE OF CONTENTS (Full Document)
**Part 1 (This File):**
1. Overview
2. Admin Flows
3. Member Flows

**Part 2:**
4. Rider Flows
5. Buyer Flows
6. Cross-Role Interactions

**Part 3:**
7. Edge Case Flows
8. Error & Recovery Flows
9. Animation & Transition Specifications

---

## 1. OVERVIEW

### 1.1 Document Purpose
This three-part document maps complete user journeys across all four roles (Admin, Member, Rider, Buyer), documents detailed interaction flows for critical features, defines edge case handling, and specifies animation/transition behaviors for Figma prototyping.

### 1.2 Flow Notation
**Screens:** Represented as `[Screen Name]`  
**Actions:** Represented as → or "User taps/enters/selects"  
**Conditionals:** Represented as (If condition) or ↓ branch  
**API Calls:** Represented as `API: endpoint`  
**Notifications:** Represented as 📧 Email, 📱 Push, 💬 SMS

---

### 1.3 Canonical Delivery Status Rule
Delivery progress follows 13 statuses total:
- Core linear statuses: Order Placed, Confirmed, Batched, Assigned, Picked Up, In Transit, Arrived at Hub, Out for Delivery, Delivered
- Scenario-specific optional statuses: Failed Attempt, Rescheduled, Returned to Sender, Cancelled

Any older references in exploratory flow examples to `Pickup Scheduled`, `Sorted`, `Nearby`, `Arrived`, or `POD Submitted` should be treated as deprecated legacy wording and mapped to the canonical status model above.

## 2. ADMIN FLOWS

### 2.1 FLOW: Daily Evening Batch Generation (Core Admin Workflow)

**Trigger:** Admin wants to generate batches for next day's deliveries (typically runs at 8:00 PM cutoff)

**Steps:**

1. **[Dashboard]** Admin reviews summary cards
   - Checks "Pending Bookings" card → Shows "24 not yet batched"
   - Notes delivery forecast for tomorrow (from R-24 chart)

2. Admin taps "Generate Batches" quick action button OR navigates to Batch Management

3. **[Batch Management]** Admin taps FAB "+" button

4. **[Generate Batches - Step 1: Select Date]**
   - Calendar modal opens
   - Admin taps tomorrow's date (March 22, 2026)
   - Info card updates:
     - "24 pending bookings"
     - "Current capacity: 30 deliveries"
     - Status: "Available" (green)
   - Admin taps "Continue" button

5. **[Generate Batches - Step 2: Processing]**
   - Screen shows:
     - Large spinner (64px)
     - "Generating Batches..." title
     - "Processing 24 orders..." subtitle
     - Progress: "Step 1/3: Filtering orders by hub..."
   - Sequential status messages (1-2 sec each):
     - "Filtering orders by hub..." (2 sec)
     - "Running DBSCAN clustering..." (2 sec)
     - "Optimizing batches..." (1 sec)
     - "Finalizing..." (1 sec)
   - `API: POST /api/batches/generate` with `date=2026-03-22`
   - **Backend Processing:**
     - Filter bookings by hub (Bulacan vs Makati)
     - Run DBSCAN clustering on GPS coordinates
     - Group into batches (parameters: eps=2km, min_samples=3)
     - Assign batch IDs
     - Suggest riders based on coverage zones
   - **Response:** Returns generated batches with metadata
   - Auto-navigate to Step 3 after 6 seconds

6. **[Generate Batches - Step 3: Review]**
   - Screen displays:
     - Header: "Generated 6 batches" + "24 orders grouped"
     - Map view showing all 6 batches color-coded
     - Batch cards list below map
   - Admin reviews each batch card:
     - **Batch 1 (Bulacan Hub):** 5 deliveries, Suggested: Rider 1 (95% match)
     - **Batch 2 (Bulacan Hub):** 4 deliveries, Suggested: Rider 2 (90% match)
     - **Batch 3 (Makati Hub):** 6 deliveries, Suggested: Rider 3 (92% match)
     - **Batch 4 (Makati Hub):** 5 deliveries, Suggested: Rider 4 (88% match)
     - **Batch 5 (Makati Hub):** 3 deliveries, Suggested: Rider 5 (85% match)
     - **MISC Batch (Bulacan Hub):** 1 delivery (unclustered outlier), No suggestion (amber badge)
   - Admin checks MISC batch:
     - Taps MISC batch card to expand
     - Sees: "1 delivery in Pampanga (geographic outlier)"
     - Opens "Assign Rider" dropdown
     - Selects "Rider 2" (covers Bulacan + Pampanga)
   - Admin confirms all other suggested riders (already pre-filled)
   - Admin taps "Confirm & Assign" button

7. **[Confirmation Modal]**
   - Modal displays:
     - "Confirm Batch Assignment"
     - Lists all 6 batch → rider assignments
     - Note: "Riders will be notified immediately"
   - Admin taps "Confirm"

8. **Backend Processing:**
   - `API: POST /api/batches/{id}/assign` for each batch
   - Batch statuses → "Assigned"
   - Order statuses → "Assigned"
   - Notifications sent:
     - 📱 Push to all 5 riders: "You've been assigned to [Batch ID] for Mar 22, 2026. [X] deliveries."
     - 📧 Email to admin: "Batch generation complete. 6 batches assigned."

9. **[Generate Batches - Step 4: Success]**
   - Screen shows:
     - Large green checkmark icon
     - "6 batches created successfully!"
     - "Riders have been notified"
     - Summary cards showing each batch
   - Admin taps "View Batches" button

10. **[Batch Management]** filtered to tomorrow's date
    - Shows 6 batch cards
    - All statuses: "Assigned"
    - Admin can edit individual batches if needed
    - **Flow Complete**

**Duration:** ~2-3 minutes total

**Key Decision Points:**
- Date selection (capacity check prevents overbooking)
- MISC batch manual assignment (requires admin judgment)
- Final confirmation (prevents accidental batch creation)

---

### 2.2 FLOW: Handling Rider Decline (Intra-Day)

**Trigger:** Rider declines an intra-day insertion → Admin needs to reassign

**Steps:**

1. **[Dashboard]** Admin receives notification:
   - 📱 Push: "Rider 3 declined insertion request for REN20260322005"
   - Notification badge appears on Notifications tab

2. Admin taps notification → Navigate to Order Detail

3. **[Order Detail (Admin View)]**
   - Screen shows full order details
   - Current status: "Confirmed" (insertion failed, not batched yet)
   - Alert banner (amber):
     - "⚠️ Rider declined insertion. Reason: Too far from route"
     - Timestamp: "2:15 PM"

4. Admin reviews options:
   - **Option A:** Reassign to another batch (if another rider active nearby)
   - **Option B:** Queue for next day (schedule for tomorrow)
   - **Option C:** Contact rider to understand issue

5. **Admin chooses Option A:** Reassign to another batch
   - Taps "Reassign to Batch" button
   - Modal opens: "Select Batch"
   - Shows active batches for today with proximity info:
     - Batch BATCH-MAK-002 (Rider 4) - "2.1 km from dropoff, 3 stops remaining"
     - Batch BATCH-MAK-003 (Rider 5) - "5.8 km from dropoff, 7 stops remaining"
   - Admin selects Batch BATCH-MAK-002 (closer)
   - Modal shows: "Insert after Stop #?" with dropdown (Stops 1-3)
   - Admin selects "After Stop #2"
   - Admin taps "Reassign" button

6. **Backend Processing:**
   - `API: POST /api/batches/{batchId}/insertions` with orderId + position
   - New insertion request created for Rider 4
   - Timer: 10 minutes

7. **Rider 4 receives notification:**
   - 📱 Push: "New delivery added to your route. Accept before 10 mins."

8. **Admin monitors:**
   - Returns to Dashboard
   - Waits for Rider 4 acceptance
   - If accepted: Order status → "Batched" → "Assigned" to BATCH-MAK-002
   - If declined again: Admin repeats flow with Option B (queue for next day)

**Alternative Path (Option B):**

5b. Admin chooses Option B: Queue for next day
    - Taps "More" menu → "Move to Tomorrow"
    - Confirmation modal: "Reschedule to March 23, 2026?"
    - Admin taps "Confirm"
    - `API: PUT /api/orders/{id}` with `deliveryDate=2026-03-23`
    - Order removed from today's queue
    - Will be included in tomorrow's batch generation
    - 📧 Email + 📱 Push sent to member: "Your delivery has been rescheduled to Mar 23 due to routing constraints."

**Duration:** 2-5 minutes depending on option chosen

---

### 2.3 FLOW: Verifying New Member

**Trigger:** New member registers → Admin must verify DCPH membership

**Steps:**

1. **[Dashboard]** Admin sees alert banner:
   - "⚠️ 1 pending verification"
   - "New member registration awaiting your review"

2. Admin taps "Review Now" → Navigate to Member Management filtered to "Pending Verification"

3. **[Member Management]**
   - List shows one pending member card:
     - Name: Pedro Reyes
     - Phone: +63 919 345 6789
     - Email: pedro@email.com
     - Status: "Pending Verification" (amber badge)
     - "Registered: 2 hours ago"

4. Admin taps member card → Navigate to Member Detail

5. **[Member Detail (Pending Verification)]**
   - Screen shows profile info
   - **Verification Card (Amber):**
     - "⏳ Awaiting Verification"
     - "Registered: 2 hours ago"
     - Facebook Profile: fb.com/pedrorey123 with "View Profile" button
     - **DCPH Membership Check (Unchecked):**
       - ☐ "Member found in group"
       - ☐ "Profile matches details"
     - **Verification Notes:** Empty textarea

6. Admin taps "View Profile" button:
   - Opens Facebook in browser/new tab
   - Admin reviews profile:
     - Checks if member of DCPH group
     - Verifies profile photo matches name
     - Checks recent posts (collectibles-related)

7. Admin returns to app:
   - Checks first checkbox: ☑ "Member found in group"
   - Checks second checkbox: ☑ "Profile matches details"
   - Adds verification note (optional): "Verified via FB profile. Active DCPH member."

8. Admin taps "Approve Member" button

9. **[Confirmation Modal]**
   - Title: "Approve Member?"
   - Message: "Approve Pedro Reyes as verified member? They will receive a notification and can start booking deliveries."
   - Admin taps "Approve"

10. **Backend Processing:**
    - `API: PUT /api/members/{id}/verify`
    - Member status → "Verified"
    - Account fully activated
    - Notifications sent:
      - 📧 Email to Pedro: "Welcome to Renier Express! Your account has been verified. You can now book deliveries."
      - 📱 Push to Pedro (if app installed): "Account verified! Start booking now."
      - 📧 Email to admin: "Member verification complete."

11. **[Member Management]**
    - Screen updates automatically
    - Pedro's card moves from Pending to Verified list
    - Alert banner disappears (no more pending)
    - Toast: "Member approved"

**Alternative Path (Rejection):**

8b. Admin finds profile suspicious or not DCPH member:
    - Admin taps "Reject Registration" button
    - **[Confirmation Modal]**
      - Title: "Reject Registration?"
      - Message: "This will permanently delete this registration. The user will NOT be notified. This cannot be undone."
      - Reason field (optional): Admin types "Not found in DCPH group"
      - Admin taps "Reject"
    - `API: DELETE /api/members/{id}`
    - Account deleted permanently
    - No notification sent to user (security)
    - Toast: "Registration rejected"
    - Navigate back to Member Management

**Duration:** 3-5 minutes per member

---

## 3. MEMBER FLOWS

### 3.1 FLOW: Complete Booking Flow (First-Time User)

**Trigger:** Verified member wants to book first delivery

**Steps:**

1. **[Login]** Member logs in → Navigate to Home

2. **[Home / Booking Hub]**
   - Member sees greeting: "Good afternoon, Juan"
   - Large "Book a Delivery" card (primary CTA)
   - No active orders (first-time user)
   - No recent orders

3. Member taps "Book a Delivery" card

4. **[Booking Form - Step 1: Delivery Details]**
   - Progress: ● ○ ○
   - Form loads with empty fields

5. **Pickup Information:**
   - Member taps "Select Pickup Address" button
   - **[Address Selector Modal]** opens
     - Shows "Saved Addresses" section (empty for first-time)
     - Shows "+ Add New Address" button
   - Member taps "+ Add New Address"
   - **[Google Maps Autocomplete Modal]** opens
     - Search input: "Search for address"
   - Member types: "123 Rizal St, Malolos, Bulacan"
   - Google Autocomplete suggests matching addresses
   - Member taps first result
   - Map preview shows pin at location
   - Address components parsed: Street, City, Province, Postal Code
   - Member taps "Confirm Address" button
   - Modal closes, pickup address field now shows: "123 Rizal St, Malolos, Bulacan 3000" with pin icon
   - Pickup contact auto-filled: "Juan Dela Cruz" + "+63 917 123 4567" (read-only)
   - Member selects pickup time: "Morning (8am-12pm)"

6. **Delivery Information:**
   - Recipient Name: Member types "Maria Santos"
   - Recipient Phone: Member types "+63 918 234 5678"
   - Delivery Address: Member taps "Select Delivery Address"
   - Repeats address search process
   - Member searches: "456 EDSA, Makati"
   - Confirms address
   - Member selects delivery time: "Afternoon (12pm-5pm)"

7. **Item Information:**
   - Item Description: Member types "Hot Wheels 1:64 diecast cars (x5)"
   - Character counter shows: "40/200"

8. All required fields complete → "Continue" button enabled (red, solid)

9. Member taps "Continue"

10. **[Booking Form - Step 2: Select Date & Review]**
    - Progress: ● ● ○
    - Calendar loads for current month (March 2026)
    - **Date Display:**
      - March 20 (today): Grayed out, strikethrough (cutoff passed)
      - March 21 (tomorrow): Available, green dot
      - March 22-31: Available dates show green dots
      - March 25: Amber badge "At Capacity" (disabled)
      - March 28: Red badge "Full" (disabled)
    - Info text: "We process deliveries in daily batches"

11. Member taps March 21 (tomorrow)
    - Date highlights with red border
    - Capacity tooltip appears: "March 21, 2026 | Available: 12 slots | Based on AI forecast"

12. **Booking Summary Card** appears below calendar:
    - Header: "Review Your Booking"
    - Pickup: "123 Rizal St, Malolos, Bulacan" + "Morning" badge
    - Arrow icon
    - Delivery: "456 EDSA, Makati" + "Afternoon" badge
    - Recipient: "Maria Santos +63 918 234 5678"
    - Item: "Hot Wheels 1:64 diecast cars (x5)"
    - Delivery Fee: "₱100" (large text)
    - "Edit" button (secondary, small)

13. Member reviews details → Taps "Continue to Confirmation"

14. **[Booking Form - Step 3: Confirmation]**
    - Progress: ● ● ●
    - Large package icon (red, 64px)
    - Title: "Confirm Your Booking"
    - Full details card displays all info (expanded view)
    - **Important Notes Box (Amber):**
      - "Delivery happens in batches (multiple stops per route)"
      - "Exact delivery time confirmed when rider starts route"
      - "You'll receive SMS/push notifications at each status"
      - "Reference code will be sent after booking"

15. Member taps "Confirm Booking" button

16. **Backend Processing:**
    - Show loading: Button spinner + "Confirming..."
    - `API: POST /api/bookings` with all form data
    - Backend:
      - Creates order record
      - Generates reference code: REN20260321001
      - Generates tracking token: 32-char alphanumeric
      - Sets status: "Confirmed"
      - Checks capacity for March 21 → Still available
      - Notifications triggered:
        - 📧 Email to Juan: "Booking Confirmed - REN20260321001" with full details
        - 📱 Push to Juan: "Booking confirmed! Reference: REN20260321001"
        - 💬 SMS to Maria (buyer): "Renier Express: Your delivery REN20260321001 is confirmed for Mar 21, 2026. Track: [token link]"

17. **[Booking Success]**
    - Large green checkmark
    - "Booking Confirmed!"
    - Reference code card: "REN20260321001" (large, copyable)
    - "Save this code to track your delivery"
    - **Next Steps Card:**
      - "1. We'll batch your delivery with others in the same area"
      - "2. A rider will be assigned (usually by 8:00 PM)"
      - "3. You'll receive pickup confirmation on delivery day"
      - "4. Track your delivery in real-time"
    - Delivery summary: Date, Recipient, Fee
    - Primary button: "Track This Order"
    - Secondary button: "Book Another"
    - Tertiary button: "Back to Home"

18. Member taps "Track This Order"

19. **[Order Tracking]**
    - Status stepper shows:
      - ✓ Order Placed (timestamp)
      - ✓ Confirmed (timestamp)
      - → Batched (upcoming, grayed)
      - ... (remaining 10 statuses grayed)
    - No R-25 ETA yet (too early)
    - No map yet
    - Order details card shows full info
    - Member can now monitor status

**Duration:** 5-8 minutes for first-time booking

**Key Features Demonstrated:**
- Google Maps autocomplete integration
- Capacity-filtered date picker
- Real-time validation
- Multi-channel notifications (email, push, SMS)
- Reference code generation
- Tracking token for buyer

---

### 3.2 FLOW: Tracking Active Order to Delivery

**Trigger:** Member wants to monitor their booked delivery

**Steps:**

1. **Day 1 (March 20, Evening):**
   - Member books delivery for March 21 (previous flow)
   - Status: Confirmed
   - Receives email + push confirmation

2. **Day 1 (8:00 PM - Batch Generation):**
   - Admin generates batches (Admin Flow 2.1)
   - Member's order batched into BATCH-BUL-001
   - Status: Confirmed → Batched
   - 📱 Push to Juan: "Your delivery has been batched for Mar 21"
   - 📧 Email to Juan: "Order Batched" with batch details

3. **Day 1 (8:05 PM - Rider Assignment):**
   - Admin assigns Rider 1 to batch
   - Status: Batched → Assigned
   - 📱 Push to Juan: "Rider 1 has been assigned to your delivery"
   - 📧 Email to Juan: "Rider Assigned" with rider info

4. **Day 2 (March 21, Morning - Member Checks Status):**
   - Member opens app → Home
   - "Active Orders" section shows 1 card:
     - Reference: REN20260321001
     - Recipient: Maria Santos
     - Status: "Assigned" (amber badge)
     - "Track" button
   - Member taps "Track" button

5. **[Order Tracking]**
   - Status stepper:
     - ✓ Order Placed
     - ✓ Confirmed
     - ✓ Batched
     - ✓ Assigned
     - → Pickup Scheduled (current, pulsing red dot)
     - Remaining statuses grayed
   - No R-25 ETA yet (rider hasn't started route)
   - No map yet
   - Order details card visible
   - Member sees current status message: "Pickup Scheduled - Your item will be picked up this morning"

6. **Day 2 (9:30 AM - Rider Picks Up):**
   - Rider marks item as "Picked Up"
   - Status: Pickup Scheduled → Picked Up
   - 📱 Push to Juan: "Your item has been picked up by Rider 1"
   - Member's app refreshes (if active) or shows notification

7. **Day 2 (11:00 AM - Rider Starts Delivery Route):**
   - Rider marks batch as "Out for Delivery"
   - Status: Picked Up → Out for Delivery
   - 📱 Push to Juan: "Your delivery is out for delivery. Estimated arrival: 2:30 PM - 3:00 PM"
   - 💬 SMS to Maria (buyer): "Your delivery REN20260321001 is out for delivery. Estimated: 2:30 PM - 3:00 PM. Track: [link]"

8. **Day 2 (2:00 PM - Member Checks Again):**
   - Member opens app → Taps active order
   - **[Order Tracking]**
     - Status stepper shows: Out for Delivery (current)
     - **R-25 ETA Card appears:**
       - "Estimated Delivery: 2:30 PM - 3:00 PM"
       - "ML-Predicted" badge
       - "This estimate updates as rider progresses"
     - **Route Map appears:**
       - Shows red polyline route
       - Green pin: Rider 1's current pickup locations
       - Red pin: Maria's dropoff address (456 EDSA, Makati)
       - Other stops: Small gray dots
       - Static map (no live rider location)
     - Auto-refresh: Page polls every 60 seconds

9. **Day 2 (2:25 PM - Rider Approaching):**
   - Rider's GPS within 500m of dropoff
   - Rider marks status: "Nearby"
   - Status: Out for Delivery → Nearby
   - 📱 Push to Juan: "Your rider is nearby!"
   - 💬 SMS to Maria: "Renier Express: Your rider is nearby! Delivery REN20260321001 arriving in ~5 minutes. Please be available."
   - Member's tracking page updates: Current status → "Nearby"

10. **Day 2 (2:30 PM - Rider Arrives):**
    - Rider at exact location, marks "Arrived"
    - Status: Nearby → Arrived
    - 📱 Push to Juan: "Rider has arrived at delivery location"

11. **Day 2 (2:35 PM - Delivery Completed):**
    - Rider hands item to Maria
    - Rider captures POD (photo + notes)
    - Status: Arrived → Delivered
    - 📱 Push to Juan: "Your delivery has been completed!"
    - 📧 Email to Juan: "Delivery Completed" with POD link
    - 💬 SMS to Maria: "Delivery REN20260321001 completed. View proof: [link]"

12. **Day 2 (2:40 PM - Member Views POD):**
    - Member receives notification, opens app
    - Taps active order (now shows "Delivered" badge)
    - **[Order Tracking (Delivered View)]**
      - Status stepper: All 12 steps completed (green checkmarks)
      - Final step: POD Submitted (green)
      - **POD Section:**
        - Large photo of delivered item
        - "Delivered on Mar 21, 2026 at 2:35 PM"
        - "Delivered By: Rider 1"
        - "Remarks: Handed to recipient, paid in cash"
        - "Received By: Maria Santos"
        - Metadata (collapsible): GPS, timestamp, device ID
      - Primary button: "Book Another Delivery"
      - Secondary button: "Download POD"

13. Member satisfied → Taps "Book Another Delivery" → Returns to Booking Form

**Duration:** ~6 hours from booking to delivery (typical same-day scenario)

**Total Notifications:**
- Juan (Member): 8 notifications (2 email + 6 push)
- Maria (Buyer): 3 notifications (3 SMS)

---


# RENIER EXPRESS - USER FLOWS & INTERACTIONS (PART 2 of 3)
**Version:** 1.0  
**Part 2 Contains:** Rider Flows, Buyer Flows, Cross-Role Interactions

---

## TABLE OF CONTENTS (Full Document)
**Part 1:**
1. Overview
2. Admin Flows
3. Member Flows

**Part 2 (This File):**
4. Rider Flows
5. Buyer Flows
6. Cross-Role Interactions

**Part 3:**
7. Edge Case Flows
8. Error & Recovery Flows
9. Animation & Transition Specifications

---

## 4. RIDER FLOWS

### 4.1 FLOW: Execute Daily Delivery Route

**Trigger:** Rider assigned to batch, starts delivery day

**Steps:**

1. **Day 1 (Evening - Assignment):**
   - Admin assigns Rider 1 to BATCH-BUL-001 for March 21
   - 📱 Push to Rider 1: "You've been assigned to BATCH-BUL-001 for Mar 21, 2026. 8 deliveries."
   - 📧 Email to Rider 1: "New Batch Assignment" with details

2. **Day 2 (March 21, 7:30 AM - Rider Logs In):**
   - Rider opens app, logs in
   - **[Today's Batches]** loads
     - Date: "Today: Friday, March 21, 2026"
     - One batch card:
       - BATCH-BUL-001
       - 8 deliveries
       - Bulacan Hub
       - "Not Started" status
       - "25.3 km, ~3.5 hrs" (VRP metrics)
       - Primary button: "Start Batch"

3. **Morning (8:00-10:00 AM - Pickup Phase):**
   - Rider navigates to coverage area (North QC, Bulacan)
   - Picks up 8 items from various sellers
   - Returns to sorting hub (Renier's place in Bulacan)

4. **Morning (10:00 AM - Mark Items Picked Up):**
   - Rider taps batch card → Navigate to Route View
   - **[Route View - List Mode]**
     - Batch summary: 8 deliveries, Optimized Route
     - Primary button: "Mark All Picked Up"
   - Rider taps "Mark All Picked Up"
   - **[Confirmation Modal]:**
     - "Mark all 8 items as picked up?"
     - "This confirms all items are loaded on your bike"
     - Cancel / Confirm
   - Rider taps Confirm
   - `API: PUT /api/batches/{id}/status` with `status=picked_up`
   - All 8 orders: Status → Picked Up
   - Batch status → Picked Up
   - Toast: "All items marked as picked up"
   - Stop cards update: Left border → Amber

5. **Midday (11:00 AM - Start Route):**
   - Rider reviews route in List View
   - 8 stop cards numbered 1-8 (VRP sequence)
   - Stop #1: REN20260321001, Maria Santos, 456 EDSA Makati
   - Rider taps "Navigate" on Stop #1 card
   - Opens Google Maps with turn-by-turn to first stop

6. **En Route (11:30 AM - Update to Out for Delivery):**
   - Rider on motorcycle, heading to Makati
   - Rider safely pulls over
   - Opens app → Route View → Stop #1
   - Taps "Update Status" button
   - **[Status Update Modal]:**
     - Current: Picked Up
     - Available: "Out for Delivery" (enabled)
   - Rider taps "Out for Delivery"
   - **[Confirmation Modal]:** "Start delivery route? All items should be loaded."
   - Rider taps Confirm
   - `API: PUT /api/deliveries/{id}/status` with `status=out_for_delivery`
   - Stop #1 status → Out for Delivery
   - Border → Blue
   - All members + buyers notified (8 notifications sent)

7. **Afternoon (2:25 PM - Approaching First Stop):**
   - Rider's GPS within 500m of Stop #1
   - App auto-suggests: "Nearby" button pulses with "Suggested" badge
   - Rider taps "Update Status" → "Nearby"
   - Confirmation: "Are you nearby 456 EDSA, Makati?"
   - Rider confirms
   - Status → Nearby
   - 💬 SMS to Maria: "Your rider is nearby!"

8. **Afternoon (2:30 PM - Arrival):**
   - Rider arrives at exact location
   - GPS at location (±20m)
   - "Arrived" button pulses
   - Rider taps "Arrived"
   - Status → Arrived
   - Rider calls Maria: Taps phone icon on stop card
   - Maria answers, comes down to building lobby

9. **Afternoon (2:35 PM - Delivery Execution):**
   - Rider hands item to Maria
   - Rider taps "Update Status" → "Mark as Delivered"
   - Navigate to POD Capture screen

10. **[POD Capture]:**
    - Camera viewfinder opens (rear camera)
    - Rider frames delivered item in Maria's hands
    - Taps capture button (64px red circle)
    - Photo taken

11. **[POD Review & Submit]:**
    - Photo preview displays
    - Rider taps "Paid - Cash" quick-add button → Auto-fills remarks
    - "Received By" field: Auto-filled "Maria Santos" (matches booking)
    - Auto-metadata displays:
      - GPS: 14.5547, 121.0244
      - Timestamp: Mar 21, 2026 2:35 PM
      - Device: rider-device-001
    - GPS verification: Green (within 20m of expected location)
    - Rider taps "Submit Proof of Delivery"

12. **Backend Processing:**
    - Upload photo to storage (compressed 1MB)
    - `API: POST /api/deliveries/{id}/pod` with photo URL + metadata
    - Status → Delivered → POD Submitted
    - Toast: "Delivery completed!"
    - Navigate back to Route View
    - Stop #1 card: Border → Green, "Delivered" badge, "View POD" button

13. **Afternoon (2:40 PM - Continue Route):**
    - Route View updates:
      - Stop #1: Completed (green)
      - Stop #2: Current (next in sequence)
      - Progress: 1/8 delivered
    - Rider taps "Navigate" on Stop #2
    - Repeats steps 6-12 for remaining 7 stops

14. **Evening (6:00 PM - All Deliveries Complete):**
    - Route View shows: 8/8 delivered
    - All stop cards green
    - Batch status: "Completed"
    - Primary button: "Back to Today's Batches"
    - Rider returns to hub, day complete

**Duration:** ~8-10 hours (pickup + delivery route)

**Total POD Captures:** 8 photos uploaded  
**Total Status Updates:** 40+ (5 statuses × 8 stops)  
**Total Notifications Sent:** 40+ (to members + buyers)

---

### 4.2 FLOW: Accept Intra-Day Insertion

**Trigger:** Admin adds new delivery to rider's active route mid-day

**Steps:**

1. **Context:** Rider 3 is actively delivering BATCH-MAK-002 (6 deliveries)
   - Current progress: 3/6 completed
   - On route to Stop #4

2. **Afternoon (3:00 PM - Admin Creates Insertion):**
   - Admin receives urgent request from member
   - Admin navigates to active batch BATCH-MAK-002
   - Admin adds new order (REN20260321009) to batch
   - `API: POST /api/batches/{id}/insertions` with `orderId=REN20260321009` + `timeout=10`

3. **Afternoon (3:00 PM - Rider Receives Notification):**
   - 📱 Push to Rider 3: "New delivery added to your route. Accept before 10 mins."
   - Push notification appears at top of screen
   - Action buttons: "View" | "Ignore"

4. **Option A: Rider Taps "View" Immediately:**
   - **[Insertion Request Modal]** opens over current screen
   - Title: "New Delivery Request"
   - Urgent badge: "Respond within 10 minutes"
   - **Countdown Timer:** Large "9:45" (red, 48px) with depleting progress ring
   - **Insertion Details Card:**
     - Reference: REN20260321009
     - Recipient: Carlos Reyes, +63 920 111 2222
     - Dropoff: 789 Ayala Ave, Makati
     - Item: "Tomica diecast x3"
     - "View on Map" link
   - **System-Suggested Position:**
     - "We recommend inserting after Stop #4"
     - Route icon: "Adds +1.2 km to your route"
     - Time icon: "~8 mins additional time"
     - Mini diagram: Stop 4 → **New Stop** → Stop 5
   - Rider reviews details

5. **Rider Taps "View on Map":**
   - **[Map Preview Modal]** opens
   - Shows current route with new stop highlighted
   - New stop pin (red, pulsing) between Stop 4 and Stop 5
   - Distance overlay visible
   - Rider sees it's on the way (Ayala Ave)
   - Rider closes map preview

6. **Rider Decides to Accept:**
   - Rider taps "Accept Insertion" button (green, primary)
   - `API: PUT /api/batches/{id}/insertions/{insertionId}/accept` with `position=4`
   - Modal shows loading: "Adding to route..."

7. **Backend Processing:**
   - New stop inserted at position 5 (after current Stop 4)
   - Old Stop 5-6 renumbered to 6-7
   - Route polyline recalculated
   - VRP metrics updated: Distance +1.2km, Time +8 min
   - Order status: Confirmed → Batched → Assigned → Out for Delivery (matches current batch status)

8. **Modal Closes:**
   - Toast: "Delivery added to route"
   - Admin receives notification: "Rider 3 accepted insertion"
   - Member receives push: "Your delivery has been added to active route. ETA: 4:30 PM"

9. **[Route View] Updates:**
   - Stop cards now show 7 total (was 6)
   - New Stop #5 appears:
     - Reference: REN20260321009
     - Carlos Reyes
     - 789 Ayala Ave, Makati
     - Status: "Out for Delivery" (matches current batch)
     - Amber left border (same as other incomplete stops)
   - Map view: Polyline includes new stop
   - Progress: 3/7 delivered (was 3/6)

10. **Rider Continues Route:**
    - Completes current Stop #4
    - Proceeds to new Stop #5 (insertion)
    - Delivers normally (same POD flow)
    - Continues to remaining stops

**Alternative Path: Rider Declines:**

5b. Rider reviews and decides route is too far:
    - Rider taps "Decline Insertion" button (red, danger)
    - **[Decline Reason Modal]:**
      - Title: "Why are you declining?"
      - Radio buttons:
        - ○ Too far from route (selected)
        - ○ Already too many deliveries
        - ○ Time constraints
        - ○ Other
      - Cancel / Submit
    - Rider taps Submit
    - `API: PUT /api/batches/{id}/insertions/{insertionId}/decline` with `reason=too_far`
    - Toast: "Insertion declined"
    - Admin notified immediately: "Rider 3 declined insertion. Reason: Too far from route"
    - Admin reassigns to another batch (Admin Flow 2.2)

**Timeout Path: No Response:**

5c. Rider ignores notification:
    - Countdown timer reaches 0:00
    - Auto-decline with reason: "No response"
    - Toast: "Insertion request timed out"
    - Modal auto-closes
    - Admin notified: "Rider 3 did not respond to insertion"
    - Admin reassigns

**Duration:** 1-2 minutes for accept/decline decision

---

## 5. BUYER FLOWS

### 5.1 FLOW: Track Delivery via SMS Link

**Trigger:** Buyer (Maria) receives SMS with tracking link

**Steps:**

1. **Day 1 (Evening - Booking Confirmed):**
   - Member books delivery to Maria
   - Backend generates:
     - Reference: REN20260321001
     - Tracking token: a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
   - 💬 SMS to Maria (+63 918 234 5678):
     ```
     Renier Express: Your delivery REN20260321001 is confirmed for Mar 21, 2026.
     Track here: https://renierexpress.com/track/a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
     ```

2. **Day 1 (Evening - First Check):**
   - Maria receives SMS on phone
   - Maria taps tracking link in SMS app
   - Link opens in phone browser (Safari/Chrome)
   - Browser navigates to: `https://renierexpress.com/track/{token}`

3. **Backend Validates Token:**
   - `API: GET /api/track/{token}`
   - Token valid → Returns reference code: REN20260321001
   - Redirect to: `https://renierexpress.com/track/results?ref=REN20260321001`

4. **[Tracking Results Page]** loads:
   - **Header Card:**
     - Reference: REN20260321001 (large, monospace, with copy icon)
     - Status badge: "Confirmed" (amber)
     - Expected: "Friday, March 21, 2026"
   - **Status Stepper:**
     - ✓ Order Placed (timestamp)
     - ✓ Confirmed (timestamp)
     - → Batched (current, but not yet completed - actually still pending)
     - ... (remaining grayed)
   - No R-25 ETA (too early)
   - No map (not out for delivery yet)
   - **Delivery Details Card:**
     - Your Address: 456 EDSA, Makati
     - Recipient: Maria Santos, +63 918 234 5678
     - Item: Hot Wheels 1:64 diecast cars (x5)
     - Fee: ₱100 (already paid by sender)
     - Sent by: Juan (verified DCPH member)
     - Note: "This is a scheduled batch delivery..."
   - Page footer: "Track Another Delivery" button

5. Maria reviews, closes browser

6. **Day 2 (March 21, 11:00 AM - Out for Delivery):**
   - Rider marks status: Out for Delivery
   - 💬 SMS to Maria:
     ```
     Renier Express: Your delivery REN20260321001 is out for delivery.
     Estimated arrival: 2:30 PM - 3:00 PM.
     Track: https://renierexpress.com/track/a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
     ```

7. **Day 2 (11:05 AM - Second Check):**
   - Maria taps link again
   - **[Tracking Results]** loads
   - Status stepper updated:
     - ✓ Order Placed
     - ✓ Confirmed
     - ✓ Batched
     - ✓ Assigned
     - ✓ Pickup Scheduled
     - ✓ Picked Up
     - → Out for Delivery (current, pulsing red)
     - ... (remaining grayed)
   - **R-25 ETA Card appears:**
     - Clock icon (teal)
     - "Estimated Delivery: 2:30 PM - 3:00 PM"
     - "ML-Predicted" badge
     - "This estimate updates as rider progresses"
   - **Route Map appears:**
     - Static Google Maps image
     - Red pin: 456 EDSA, Makati (Maria's address)
     - Red polyline: Planned route
     - Gray dots: Other stops (no addresses shown)
   - Auto-refresh: Page polls API every 60 seconds

8. **Day 2 (2:25 PM - Nearby):**
   - Rider updates status: Nearby
   - 💬 SMS to Maria:
     ```
     Renier Express: Your rider is nearby!
     Delivery REN20260321001 arriving in ~5 minutes.
     Please be available to receive.
     ```
   - Maria sees SMS, prepares to receive

9. **Day 2 (2:30 PM - Arrived):**
   - Rider at location
   - Maria's phone if she has browser open: Auto-refresh updates status to "Arrived"
   - Status stepper: → Arrived (current)

10. **Day 2 (2:35 PM - Delivered):**
    - Rider completes delivery, submits POD
    - 💬 SMS to Maria:
      ```
      Renier Express: Delivery REN20260321001 completed.
      View proof of delivery: https://renierexpress.com/track/a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
      ```

11. **Day 2 (2:40 PM - Final Check):**
    - Maria taps link
    - **[Tracking Results - Delivered View]**
    - Status stepper: All 13 steps completed (green checkmarks)
    - **POD Section:**
      - Large photo of delivered item
      - "Delivered on Mar 21, 2026 at 2:35 PM"
      - "Delivered By: Rider 1"
      - "Remarks: Handed to recipient, paid in cash"
      - "Received By: Maria Santos"
      - Metadata (collapsible): GPS coords, timestamp
    - Action buttons:
      - "Track Another Delivery"
      - "Download POD Photo"
    - Maria satisfied, closes browser

**Duration:** ~7 hours from first SMS to delivery

**Total SMS to Buyer:** 4 messages (Confirmed, Out for Delivery, Nearby, Delivered)

**No Account Required:** Maria never registered, logged in, or created account

---

## 6. CROSS-ROLE INTERACTIONS

### 6.1 INTERACTION: Complete End-to-End Delivery Journey

**Full lifecycle across all 4 roles: Member → Admin → Rider → Buyer**

---

### Day 1 (March 20) - Booking & Batching

**2:00 PM - MEMBER (Juan):**
- Opens app → Booking Form
- Enters pickup (Bulacan), delivery (Makati), recipient (Maria), item (Hot Wheels x5)
- Selects date: March 21
- Confirms booking
- **System Actions:**
  - Reference generated: REN20260321001
  - Tracking token generated: a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
  - Status: Order Placed → Confirmed
- **Notifications Sent:**
  - 📧 Email to Juan: "Booking Confirmed - REN20260321001"
  - 📱 Push to Juan: "Booking confirmed! Reference: REN20260321001"

**2:01 PM - BUYER (Maria):**
- Receives SMS on phone:
  ```
  Renier Express: Your delivery REN20260321001 is confirmed for Mar 21, 2026.
  Track: https://renierexpress.com/track/{token}
  ```
- Taps link → Views tracking page
- Status: Confirmed
- Sees delivery details, expected date
- Closes browser

**8:00 PM - ADMIN (Renier):**
- Logs into mobile app
- Dashboard shows: "24 pending bookings" for tomorrow
- Navigates to Batch Management
- Taps "Generate Batches" FAB
- Selects date: March 21, 2026
- **Backend Processing:**
  - DBSCAN clustering runs on 24 orders
  - Groups into 6 batches
  - Juan's order (REN20260321001) → BATCH-BUL-001 (8 deliveries, Bulacan Hub)
  - System suggests: Rider 1 (95% coverage match)
- Admin reviews generated batches on map
- Confirms rider assignments
- Taps "Confirm & Assign"
- **System Actions:**
  - All 6 batches: Status → Assigned
  - Juan's order: Status → Batched → Assigned
  - BATCH-BUL-001 assigned to Rider 1
- **Notifications Sent:**
  - 📱 Push to Rider 1: "You've been assigned to BATCH-BUL-001 for Mar 21. 8 deliveries."
  - 📧 Email to Rider 1: "New Batch Assignment" with details
  - 📱 Push to Juan: "Your delivery has been batched for Mar 21"
  - 📱 Push to Juan (2 mins later): "Rider 1 has been assigned to your delivery"

**8:01 PM - RIDER 1:**
- Phone buzzes with push notification
- Opens app → Today's Batches (shows tomorrow, Mar 21)
- Sees BATCH-BUL-001 card:
  - 8 deliveries
  - Bulacan Hub
  - 25.3 km, ~3.5 hrs
  - Status: Not Started
- Reviews route (taps card → Route View → Map)
- Checks stops, addresses
- Closes app, prepares for tomorrow

**8:02 PM - MEMBER (Juan):**
- Phone receives two push notifications
- Opens app → Order Tracking
- Status stepper shows:
  - ✓ Order Placed
  - ✓ Confirmed
  - ✓ Batched
  - ✓ Assigned
  - → Pickup Scheduled (upcoming)
- Sees: "Rider 1 has been assigned"
- Closes app, satisfied

**8:02 PM - BUYER (Maria):**
- No notification (buyers only notified at: Confirmed, Out for Delivery, Nearby, Delivered)

---

### Day 2 (March 21) - Pickup & Delivery

**9:30 AM - RIDER 1:**
- Completes morning pickups (8 items from coverage area)
- Returns to sorting hub in Bulacan
- Opens app → Route View
- Taps "Mark All Picked Up" button
- Confirmation modal → Taps Confirm
- **System Actions:**
  - Batch status: Not Started → Picked Up
  - All 8 orders: Status → Picked Up
- **Notifications Sent:**
  - 📱 Push to Juan: "Your item has been picked up by Rider 1"
  - 📱 Push to 7 other members

**9:31 AM - MEMBER (Juan):**
- Phone buzzes
- Push notification: "Your item has been picked up"
- Opens app → Order Tracking
- Status: Picked Up (green checkmark)

**11:00 AM - RIDER 1:**
- Loads bike, starts delivery route
- En route to Makati (first stop)
- Safely pulls over
- Opens app → Stop #1 (Maria's delivery)
- Taps "Update Status" → "Out for Delivery"
- Confirms
- **System Actions:**
  - Stop #1 (and all 8 stops): Status → Out for Delivery
  - R-25 model calculates ETA for each stop
- **Notifications Sent:**
  - 📱 Push to Juan: "Your delivery is out for delivery. Estimated: 2:30 PM - 3:00 PM"
  - 💬 SMS to Maria: "Your delivery REN20260321001 is out for delivery. Estimated: 2:30 PM - 3:00 PM. Track: [link]"
  - Similar notifications to 7 other member-buyer pairs

**11:01 AM - MEMBER (Juan):**
- Receives push notification
- Opens app → Order Tracking
- **New elements visible:**
  - R-25 ETA card: "Estimated Delivery: 2:30 PM - 3:00 PM" with ML-Predicted badge
  - Route map: Shows planned route, Maria's location marked
- Status: Out for Delivery (pulsing red dot)

**11:01 AM - BUYER (Maria):**
- Receives SMS with ETA
- Taps link → Tracking page
- Sees updated status: Out for Delivery
- R-25 ETA displayed: 2:30 PM - 3:00 PM
- Route map shows delivery location
- Plans to be home around 2:30 PM

**2:25 PM - RIDER 1:**
- GPS shows within 500m of Maria's address
- App auto-suggests "Nearby" status (button pulses)
- Rider taps "Nearby" → Confirms
- **System Actions:**
  - Stop #1 status: Out for Delivery → Nearby
- **Notifications Sent:**
  - 📱 Push to Juan: "Your rider is nearby!"
  - 💬 SMS to Maria: "Renier Express: Your rider is nearby! Arriving in ~5 minutes. Please be available."

**2:25 PM - BUYER (Maria):**
- Receives SMS
- Goes to building lobby to wait

**2:30 PM - RIDER 1:**
- Arrives at 456 EDSA, Makati
- Taps "Arrived" status
- Calls Maria (taps phone icon on stop card)
- Maria answers, already in lobby
- Meets Maria, hands over item (Hot Wheels x5 package)

**2:35 PM - RIDER 1:**
- Item delivered
- Taps "Mark as Delivered"
- **[POD Capture]** screen opens
- Rear camera viewfinder
- Rider frames delivered item in Maria's hands
- Taps capture button → Photo taken
- **[POD Review]:**
  - Photo preview displayed
  - Rider taps "Paid - Cash" quick button → Remarks auto-filled
  - Received By: Auto-filled "Maria Santos"
  - GPS: 14.5547, 121.0244 (auto-captured)
  - Timestamp: Mar 21, 2026 2:35 PM (auto-captured)
  - Device: rider-device-001 (auto-captured)
  - GPS verification: Green (within 20m)
- Rider taps "Submit Proof of Delivery"
- **System Actions:**
  - Photo uploaded to storage (compressed)
  - Stop #1 status: Arrived → Delivered → POD Submitted
- **Notifications Sent:**
  - 📱 Push to Juan: "Your delivery has been completed!"
  - 📧 Email to Juan: "Delivery Completed - REN20260321001" with POD link
  - 💬 SMS to Maria: "Delivery REN20260321001 completed. View proof: [link]"
- Rider continues to Stop #2 (7 more deliveries)

**2:36 PM - MEMBER (Juan):**
- Receives push + email notification
- Opens app → Order Tracking
- **[Order Tracking - Delivered View]:**
  - Status stepper: All 13 steps completed (green)
  - POD Section visible:
    - Large photo of delivered package
    - "Delivered on Mar 21, 2026 at 2:35 PM"
    - "Delivered By: Rider 1"
    - "Remarks: Handed to recipient, paid in cash"
    - "Received By: Maria Santos"
    - GPS coords, timestamp metadata (collapsible)
- Juan satisfied, closes app

**2:36 PM - BUYER (Maria):**
- Receives SMS with POD link
- Taps link → Tracking page
- **[Tracking Results - Delivered]:**
  - Status: Delivered (all steps green)
  - POD photo displayed (same photo rider captured)
  - Delivery timestamp, rider name, remarks
- Maria confirms delivery complete
- Downloads POD photo for records
- Closes browser

**6:00 PM - RIDER 1:**
- Completes all 8 deliveries
- Route View shows: 8/8 delivered (all green)
- Batch status: Completed
- Returns to hub
- Day complete

**6:05 PM - ADMIN (Renier):**
- Opens app → Dashboard
- Summary card: "8 deliveries completed today" (BATCH-BUL-001)
- Reviews delivery completion rate: 100% (8/8)
- Checks for failed deliveries: None
- Reviews next day forecast (R-24)
- Closes app

---

### END-TO-END SUMMARY

**Timeline:** ~30 hours (Day 1 2:00 PM → Day 2 6:00 PM)

**Status Progression for Order REN20260321001:**
1. Order Placed (2:00 PM Day 1)
2. Confirmed (2:00 PM Day 1)
3. Batched (8:00 PM Day 1)
4. Assigned (8:05 PM Day 1)
5. Picked Up (9:30 AM Day 2)
6. In Transit (9:45 AM Day 2)
7. Arrived at Hub (10:00 AM Day 2)
8. Out for Delivery (11:00 AM Day 2)
9. Delivered (2:35 PM Day 2)

**Scenario-Specific Optional Statuses:**
- Failed Attempt
- Rescheduled
- Returned to Sender
- Cancelled

**Total Notifications:**
- Member (Juan): 8 (3 email + 5 push)
- Buyer (Maria): 4 (4 SMS)
- Rider 1: 2 (1 email + 1 push)
- Admin (Renier): 2 (2 email)
- **Grand Total:** 16 notifications for 1 delivery

**Touchpoints:**
- Member interacted with app: 5 times
- Buyer interacted with web: 4 times
- Rider interacted with app: 6 times
- Admin interacted with app: 2 times

**Key System Events:**
- DBSCAN clustering: 1 run (24 orders)
- VRP optimization: 6 runs (1 per batch)
- R-25 ETA calculation: 8 runs (1 per order when out for delivery)
- POD uploads: 1 (for this order, 8 total for batch)

---



# RENIER EXPRESS - USER FLOWS & INTERACTIONS (PART 3 of 3)
**Version:** 1.0  
**Part 3 Contains:** Edge Case Flows, Error & Recovery Flows, Animation & Transition Specifications

---

## TABLE OF CONTENTS (Full Document)
**Part 1:**
1. Overview
2. Admin Flows
3. Member Flows

**Part 2:**
4. Rider Flows
5. Buyer Flows
6. Cross-Role Interactions

**Part 3 (This File):**
7. Edge Case Flows
8. Error & Recovery Flows
9. Animation & Transition Specifications

---

## 7. EDGE CASE FLOWS

### 7.1 EDGE CASE: Failed Delivery - Recipient Not Home

**Scenario:** Rider arrives, recipient not available

**Steps:**

1. **[Route View]** Rider at Stop #3
2. Rider updates status: Nearby → Arrived
3. Rider calls recipient (taps phone icon)
4. No answer / voicemail
5. Rider waits 2 minutes (best practice)
6. Calls again - still no answer
7. Rider taps "Update Status" → "Failed Delivery"

8. **[Report Failed Delivery Modal]**
   - Title: "Why couldn't you deliver?"
   - Recipient: Carlos Reyes, 789 Ayala Ave
   - **Reason Selection (Radio Buttons):**
     - ○ Recipient not home (rider selects this)
     - ○ Wrong address
     - ○ Recipient refused delivery
     - ○ Access issues (gate/guard)
     - ○ Weather conditions
     - ○ Other (specify)
   - **Attempted Contact Checkbox:**
     - ☑ "I called/messaged the recipient" (checked by default)
   - **Next Steps Selection:**
     - ○ Return item (rider selects this)
     - ○ Leave with guard/neighbor (requires name + photo)
     - ○ Try again later today

9. Rider taps "Submit Failed Delivery" button

10. **Backend Processing:**
    - `API: PUT /api/deliveries/{id}/status` with:
      - `status=failed`
      - `reason=not_home`
      - `nextStep=return`
      - `attemptedContact=true`
    - Order status → Failed (Return to Hub)
    - Order flagged for next-day retry
    - **Notifications Sent:**
      - 📧 Email + 📱 Push to Admin: "Delivery failed: REN20260321003 - Recipient not home"
      - 📧 Email + 📱 Push to Member: "Delivery attempt failed. Reason: Recipient not home. We'll retry tomorrow."
      - 💬 SMS to Buyer: "Delivery attempt unsuccessful. We couldn't reach you. We'll try again tomorrow."

11. **[Route View]** updates:
    - Stop #3 card: Red left border, "Failed" badge
    - Status shows: "Failed - Return to Hub"
    - Stop card moved to bottom of list (deprioritized)

12. Rider continues to next stop (Stop #4)

13. **End of Day:**
    - Rider returns failed item to hub
    - Item stored for next-day retry

14. **Next Day:**
    - Admin includes failed order in batch generation
    - System suggests same rider (familiar with route)
    - Retry delivery attempted

**Alternative Path - Leave with Guard:**

8b. If "Leave with guard/neighbor" selected:
    - **Additional Fields Appear:**
      - Text input: "Received by (name):" required
      - Button: "Take Photo of Receipt" required
      - Helper text: "Photo must show the person who received"
    - Rider types: "Building Guard - Jose"
    - Rider taps "Take Photo of Receipt"
    - Camera opens, rider takes photo of guard with package
    - Photo attached
    - Rider taps "Submit"
    - **Backend Processing:**
      - Status → Delivered (Alternative POD)
      - POD type: "Left with authorized person"
      - Photo uploaded as POD
      - Received by: "Building Guard - Jose"
    - **Notifications:**
      - Member: "Delivered to: Building Guard - Jose"
      - Buyer: "Package left with building guard. Photo available."

**Duration:** 5-8 minutes (including wait time)

---

### 7.2 EDGE CASE: Capacity Exceeded During Booking

**Scenario:** Member tries to book on a date that reaches capacity mid-booking

**Steps:**

1. **[Booking Form - Step 1]** Member fills all details (5 minutes)
2. Member proceeds to Step 2: Select Date
3. **[Booking Form - Step 2]** Calendar loads
   - March 22: Shows green dot (available - capacity 30, current bookings 28)
4. Member reviews summary, doesn't select date yet (spends 2 minutes reading)

5. **Meanwhile (Concurrent Activity):**
   - Another member books delivery for March 22
   - Backend: March 22 capacity now 29/30
   - Another member books (third concurrent user)
   - Backend: March 22 capacity now 30/30 (at capacity)

6. **First Member** (our user) now selects March 22
7. Tap date → Real-time capacity check: `API: GET /api/capacity?date=2026-03-22`
8. Backend responds: `{ available: false, current: 30, max: 30, status: "at_capacity" }`

9. **Client-side handling:**
   - Date badge changes: Green dot → Amber badge "At Capacity"
   - Tooltip appears: "This date is now at capacity due to recent bookings. Please select another date."
   - Selected date border: Red (invalid)
   - "Continue" button: Disabled (grayed out)

10. Member sees amber badge, taps date for tooltip
11. Reads message: "This date reached capacity while you were booking"
12. Member selects March 23 instead (available)
13. `API: GET /api/capacity?date=2026-03-23` → Available
14. Date highlights (green border), "Continue" button enabled
15. Member continues booking normally

**Prevention Mechanism:**
- **Real-time capacity check** on date selection (not just on form load)
- **Pessimistic locking** on final booking submission
- **Race condition handling:** If capacity exceeded between selection and final submit:
  - Backend returns 409 Conflict error
  - Error modal appears: "This date just reached capacity. Please select another date."
  - User returns to Step 2, must select new date

**Duration:** Adds 1-2 minutes to booking flow (re-selection)

---

### 7.3 EDGE CASE: Rider Runs Out of Battery Mid-Route

**Scenario:** Rider's phone battery dies during active delivery

**Steps:**

1. **Context:** Rider delivering BATCH-MAK-002, progress 4/6 completed
2. Phone battery: 5% (rider didn't charge overnight)
3. Phone dies while navigating to Stop #5

4. **Rider's Actions:**
   - Uses backup power bank (recommended practice) OR
   - Borrows charger from recipient at current location OR
   - Navigates using memory/asking directions (knows area well)
   - Completes deliveries offline

5. **App Behavior (While Offline):**
   - Last known status: Out for Delivery (Stop #5)
   - GPS tracking stops updating
   - Admin dashboard shows last known location with timestamp: "Last update: 15 minutes ago"
   - Status updates paused (can't submit POD while offline)

6. **Admin Monitoring:**
   - Dashboard shows Rider 3 status: "On Route" but stale GPS
   - Admin notices 15+ minute gap in updates
   - Admin calls rider via phone (voice call, not in-app)
   - Rider explains battery issue, confirms still on route
   - Admin notes in system: "Rider offline - battery issue, continuing route"

7. **Rider Completes Deliveries Offline:**
   - Stop #5: Delivers item to recipient
   - Cannot capture POD immediately (phone dead)
   - Verbally confirms with recipient, gets verbal acknowledgment
   - Mentally notes delivery completed
   - Continues to Stop #6 using navigation memory

8. **Phone Powers On (30 minutes later):**
   - Rider finds power source, phone boots up
   - App reopens, reconnects to network
   - **[Route View]** shows status still at Stop #5: Out for Delivery
   - **Offline queue detected:** App shows banner "2 deliveries pending sync"

9. **Rider Manually Updates:**
   - **Stop #5:**
     - Taps "Mark as Delivered"
     - Navigate to POD Capture
     - Takes photo (retroactively - photo shows delivered item already at recipient's location)
     - Adds note: "Photo taken after delivery due to device battery issue. Delivered at ~2:45 PM."
     - GPS: Current location (may be slightly different if rider moved)
     - Warning: "GPS location differs from expected dropoff by 120m"
     - Checkbox: "I confirm I'm at the correct location" (rider checks)
     - Submits POD
     - Timestamp: Current time (3:15 PM) but notes say delivered at 2:45 PM
   - **Stop #6:**
     - Already delivered offline
     - Rider captures POD normally
     - GPS validates location
     - Submits

10. **System Handling:**
    - POD accepted with timestamp discrepancy note
    - Admin receives flag: "Retroactive POD for REN20260322005 - Review recommended"
    - Admin reviews POD, sees note about battery issue
    - Admin verifies with member if needed
    - POD approved, delivery marked complete

11. **Notifications (Delayed):**
    - Member + buyer receive notifications 30 minutes late
    - SMS to buyer: "Delivery completed" (sent at 3:15 PM for 2:45 PM delivery)

**Prevention Measures:**
- **Rider Training:** Charge devices overnight, carry power bank
- **App Optimization:** Battery-saving mode during delivery (reduces GPS frequency, dims screen)
- **Offline Queue:** Status updates saved locally, synced when online
- **Visual Indicators:** Amber "Pending sync" badge on stop cards

**Duration:** 30-45 minute delay in status updates + POD submission

---

### 7.4 EDGE CASE: Member Cancels After Batch Generated

**Scenario:** Member wants to cancel delivery after it's been batched and assigned

**Steps:**

1. **Day 1 (8:00 PM):** Member books delivery for March 22
2. **Day 1 (8:30 PM):** Admin generates batches, assigns to Rider 2
3. **Day 2 (7:00 AM):** Member changes mind, wants to cancel

4. Member opens app → Order Tracking
5. Taps "More" menu (three dots) → "Cancel Order"

6. **[Cancellation Policy Check]:**
   - Backend checks current status: "Assigned"
   - Status ≤ Assigned → Cancellation allowed
   - Status ≥ Picked Up → Cancellation not allowed

7. **[Cancellation Modal]** (Status = Assigned, allowed):
   - Title: "Cancel Booking?"
   - Message: "This delivery has already been assigned to a rider. Are you sure you want to cancel?"
   - Warning: "Frequent cancellations may affect your account status"
   - Checkbox: "I understand this may impact my account" (must check to enable button)
   - Cancel / "Yes, Cancel" (danger button)

8. Member checks checkbox, taps "Yes, Cancel"

9. **Backend Processing:**
   - `API: PUT /api/orders/{id}/cancel`
   - Order status → Cancelled
   - Remove from batch BATCH-BUL-002
   - Batch delivery count: 8 → 7
   - VRP re-runs on batch (route optimized without cancelled stop)
   - **Notifications Sent:**
     - 📱 Push to Rider 2: "Delivery REN20260322005 has been cancelled and removed from your route"
     - 📧 Email to Admin: "Order cancelled by member after assignment - REN20260322005"
     - 💬 SMS to Buyer: "Your delivery REN20260322005 has been cancelled by the sender"

10. **[Order Tracking]** updates:
    - Status stepper: All steps grayed except Order Placed → Confirmed → **Cancelled**
    - Gray card background (desaturated)
    - X icon (large, gray)
    - Message: "This delivery has been cancelled"
    - No further actions available
    - "Book Another Delivery" button at bottom

11. Member sees toast: "Booking cancelled"

12. **Rider 2's App Updates:**
    - **[Route View]** refreshes (if open)
    - Stop card for cancelled order removed from list
    - Batch count: 8 → 7 deliveries
    - Route map updates (polyline recalculated without cancelled stop)
    - Distance/time metrics update
    - Toast: "Delivery REN20260322005 removed from your route"

**Cancellation Policy (Enforced):**
- **Allowed:** If status ≤ Assigned (before rider picks up item)
- **Not Allowed:** If status ≥ Picked Up (item already in rider's possession)

**Alternative Path - Cancellation After Pickup Attempted:**

5b. Member attempts to cancel, but status = "Picked Up"
6b. **[Error Modal]:**
    - Title: "Cannot Cancel"
    - Message: "This delivery cannot be cancelled because the rider has already picked up the item. Please contact support if you need assistance."
    - Icon: Alert (red)
    - Action button: "Contact Support" (opens email/chat)
    - Secondary button: "Close"

**Account Impact:**
- **Frequent Cancellations Tracking:**
  - System tracks cancellation rate per member
  - If >3 cancellations in 30 days: Warning email sent
  - If >5 cancellations in 30 days: Account review by admin
  - Potential consequences: Booking privileges suspended temporarily

**Duration:** 1-2 minutes for cancellation flow

---

## 8. ERROR & RECOVERY FLOWS

### 8.1 ERROR: Network Failure During Booking Submission

**Scenario:** Member submits booking but network fails mid-request

**Steps:**

1. **[Booking Form - Step 3: Confirmation]** Member taps "Confirm Booking"
2. Button shows loading: "Confirming..."
3. `API: POST /api/bookings` initiated
4. Network timeout after 10 seconds (WiFi drops, poor signal, server down)

5. **[Error Modal]** appears:
   - Title: "Connection Failed"
   - Message: "We couldn't submit your booking. Please check your internet connection and try again."
   - Icon: WiFi-off (red, 48px)
   - Network status: "No internet connection detected"
   - Action buttons:
     - Primary: "Retry" (green)
     - Secondary: "Cancel" (gray)

6. **Member taps "Retry":**
   - Modal dismisses
   - Button resets to loading: "Confirming..."
   - Request retries with same data
   - **Idempotency Check (Backend):**
     - Server checks for duplicate booking within 5 minutes
     - Same member + same addresses + same date + same item description
     - If duplicate found: Returns existing booking reference instead of creating new
     - Prevents double-booking from retry
   - **Success:** Booking created (or existing one returned)
   - Navigate to Success screen with reference code

**Alternative - Member taps "Cancel":**

6b. Modal dismisses
7b. Returns to Step 3 (Confirmation screen)
8b. Form data preserved (all fields still filled)
9b. Member can review and try again later
10b. Toast: "Booking not submitted. Your information is saved."

**Retry Logic:**
- **Automatic retry:** After 2 seconds if first attempt fails
- **Manual retry:** Via "Retry" button if automatic fails
- **Max retries:** 3 attempts before showing "Contact Support" option
- **Exponential backoff:** 2s, 5s, 10s delays between auto-retries

**Idempotency Protection (Critical):**
- Each booking request includes: `idempotencyKey: UUID` (generated client-side once)
- Backend stores processed requests with keys for 10 minutes
- If duplicate key received: Returns original response, doesn't create new booking
- Prevents: User tapping "Retry" 5 times → 5 bookings created
- Ensures: User tapping "Retry" 5 times → 1 booking created, 4 duplicates ignored

**Duration:** 15-30 seconds including retry attempts

---

### 8.2 ERROR: POD Upload Failure (Offline)

**Scenario:** Rider captures POD but has no internet to upload

**Steps:**

1. **[POD Review & Submit]** Rider taps "Submit Proof of Delivery"
2. Photo upload initiated to cloud storage
3. Network unavailable (underground parking, poor signal area, no data)
4. Upload fails after 10 seconds

5. **[Error Modal]:**
   - Title: "Upload Failed"
   - Message: "Photo couldn't be uploaded. We'll save it and upload automatically when you're back online."
   - Icon: Cloud-off (amber, 48px)
   - Network status: "No internet connection"
   - Action buttons:
     - Primary: "Save Offline" (amber)
     - Secondary: "Retry Now"

6. **Rider taps "Save Offline":**

7. **Offline Storage (Client-Side):**
   - Photo saved to local device storage (app private directory)
   - POD metadata saved to local database:
     - Order ID: REN20260321003
     - Remarks: "Paid - Cash"
     - Received by: "Maria Santos"
     - GPS: 14.5547, 121.0244
     - Timestamp: Mar 21, 2026 2:35 PM
     - Device ID: rider-device-001
     - Photo path: /local/storage/pod_REN20260321003.jpg
   - Item added to sync queue

8. **[Route View]** updates:
   - Stop card status shows: "Delivered (Offline)"
   - Amber badge: "Pending Upload"
   - Small cloud icon with amber color
   - Helper text: "POD will upload when connection restored"

9. Rider continues to next delivery

10. **Background Sync (When Connection Restored):**
    - App detects network connection (WiFi/cellular data available)
    - Auto-retry upload from queue (no user action needed)
    - Progress: Photo upload to storage (may take 10-30 seconds for 1MB photo)
    - `API: POST /api/deliveries/{id}/pod` with:
      - Photo URL (after upload complete)
      - All saved metadata

11. **Upload Success:**
    - Item removed from sync queue
    - Stop card updates: Badge changes to "Synced" (green checkmark)
    - Push notification to rider: "POD uploaded successfully for REN20260321003"
    - Member + buyer notifications sent (delayed from actual delivery time)

12. **Sync Status Visibility:**
    - **[Rider Profile]** shows: "2 PODs pending upload" (if multiple offline)
    - Tap to see list of pending PODs
    - Manual "Retry All" button available

**Sync Retry Logic:**
- **Automatic retry:** Every 30 seconds while app active
- **Background sync:** Every 5 minutes if app backgrounded
- **Persistent queue:** Survives app close/reopen
- **Max queue size:** 50 PODs (prevents storage overflow)

**User Experience Priority:**
- Rider never blocked from continuing deliveries
- Offline POD accepted as "delivered" locally
- Sync happens transparently in background
- Clear visual feedback on sync status

**Duration:** Immediate offline save, sync when online (0 seconds to hours depending on connectivity)

---

### 8.3 ERROR: Invalid Tracking Code Entry (Buyer)

**Scenario:** Buyer enters wrong reference code on tracking page

**Steps:**

1. **[Tracking Landing Page]** Buyer opens `renierexpress.com/track`
2. Input field displays: "Enter reference code"

**Scenario A: Invalid Format (Real-Time Validation)**

3a. Buyer types: "REN2026325001" (12 characters - missing one digit)
4a. **Real-time validation (client-side):**
    - Character count: 12/13
    - Red border appears on input field
    - No green checkmark icon
    - Helper text updates: "Reference codes must be exactly 13 characters"
    - "Track Delivery" button: Disabled (grayed out)

5a. Buyer corrects: Adds missing "0" → "REN20260325001"
6a. **Validation passes:**
    - Character count: 13/13
    - Format check: Matches pattern `REN + 8 digits + 3 digits`
    - Green checkmark icon appears
    - Border color: Green
    - "Track Delivery" button: Enabled (solid red)

7a. Buyer taps "Track Delivery" → Proceeds to validation

**Scenario B: Valid Format But Non-Existent Code**

3b. Buyer types: "REN20260399999" (valid format, doesn't exist in database)
4b. Real-time validation passes (format correct)
5b. Green checkmark shows, button enabled
6b. Buyer taps "Track Delivery"
7b. `API: GET /api/track/order/REN20260399999`
8b. Backend: 404 Not Found

9b. **[Error Card]** displays on same page (doesn't navigate):
    - Red border, light red background (#FADBDD)
    - Alert icon (red, 48px)
    - **Error message:** "We couldn't find that reference code"
    - **Suggestions list:**
      - "Please check your SMS for the correct code"
      - "Reference codes are 13 characters (e.g., REN20260325001)"
      - "Make sure there are no spaces or typos"
      - "Codes are case-sensitive (use all caps)"
    - **Action button:** "Try Again" (clears input, stays on page)

10b. Buyer taps "Try Again"
11b. Error card dismisses, input field cleared, focus restored
12b. Buyer re-enters correct code

**Scenario C: Expired Tracking Token (URL-Based)**

3c. Buyer clicks old SMS link with token: `renierexpress.com/track/{old-token}`
4c. `API: GET /api/track/{token}`
5c. Backend: Token expired (>30 days old) OR token invalid

6c. **[Error Page]** loads (replaces landing page):
    - Amber clock icon (48px)
    - Title: "This tracking link has expired"
    - Message: "Tracking links expire after 30 days for security reasons."
    - **Fallback option:**
      - "Enter your reference code manually:"
      - Reference code input field (same as landing page)
      - "Track Delivery" button
    - Helper text: "You can find your reference code in the original SMS"

7c. Buyer enters reference code manually
8c. Proceeds to tracking results if valid

**Error Prevention (Client-Side):**
- **Format validation:** Regex pattern matching before API call
- **Auto-formatting:** Remove spaces automatically if user pastes "REN 2026 0325 001"
- **Auto-uppercase:** Convert to uppercase automatically
- **Copy detection:** If pasted from clipboard, trim whitespace

**Duration:** 30 seconds - 2 minutes (depending on errors)

---

## 9. ANIMATION & TRANSITION SPECIFICATIONS

### 9.1 Screen Transitions

**Forward Navigation (Drill Down):**
- **Type:** Slide from right
- **Duration:** 300ms
- **Easing:** Ease-out cubic-bezier(0.4, 0.0, 0.2, 1)
- **Z-index:** New screen above current
- **Example:** Dashboard → Batch Detail

**Backward Navigation (Return):**
- **Type:** Slide from left (reverse of forward)
- **Duration:** 250ms
- **Easing:** Ease-in cubic-bezier(0.4, 0.0, 1, 1)
- **Example:** Batch Detail → Dashboard (back button)

**Tab Switch (Bottom Navigation):**
- **Type:** Cross-fade (no slide)
- **Duration:** 200ms
- **Easing:** Linear
- **Pattern:** Current tab fades out (opacity 1→0), new tab fades in (opacity 0→1) simultaneously
- **Example:** Home tab → Orders tab

**Modal Appearance:**
- **Type:** Fade in + scale up
- **Duration:** 250ms
- **Easing:** Ease-out
- **Pattern:**
  - Modal: Scale 0.95 → 1.0 + opacity 0 → 1
  - Backdrop: Opacity 0 → 0.4 (dark overlay)
  - Both animate simultaneously
- **Z-index:** Modal 1000, backdrop 999

**Modal Dismissal:**
- **Type:** Fade out + scale down
- **Duration:** 200ms
- **Easing:** Ease-in
- **Pattern:** Reverse of appearance (scale 1.0 → 0.95, opacity 1 → 0)

---

### 9.2 Component Animations

**Button Press (All Interactive Buttons):**
- **Type:** Scale down
- **Duration:** 100ms press, 150ms release
- **Easing:** Ease-out (press), ease-in (release)
- **Pattern:** Scale 1.0 → 0.97 on press, 0.97 → 1.0 on release
- **Visual feedback:** Subtle shadow reduction

**Card Tap (List Items):**
- **Type:** Background color change
- **Duration:** 150ms
- **Easing:** Ease-in-out
- **Pattern:** Background white (#FFFFFF) → light red tint (#FADBDD 10% opacity)
- **Release:** Fade back to white, 200ms
- **Note:** Color change only, no scale (prevents layout shift)

**Toggle Switch:**
- **Type:** Slide + color change
- **Duration:** 250ms
- **Easing:** Ease-in-out
- **OFF State:** Gray background (#E0D4D4), toggle knob left position
- **ON State:** Teal background (#008474), toggle knob right position
- **Animation:** Knob slides left→right (or reverse), background color morphs simultaneously

**Checkbox Check:**
- **Type:** Checkmark draw-in (SVG path animation)
- **Duration:** 300ms
- **Easing:** Ease-out
- **Pattern:**
  - Step 1 (0-200ms): Background fills (white → #D33F49)
  - Step 2 (100-300ms): Checkmark path draws (stroke-dasharray 0% → 100%)
- **Checkmark:** White color, 2px stroke width

**Loading Spinner:**
- **Type:** Continuous rotation (infinite loop)
- **Duration:** 1000ms per 360° rotation
- **Easing:** Linear (constant speed)
- **Optional:** Subtle opacity pulse (0.7 → 1.0 → 0.7, 1500ms cycle)

---

### 9.3 Status Update Animations

**Status Stepper Progression (Critical Animation):**

**Multi-step sequence (total 600ms):**

1. **Step 1 (0-150ms): Current Step Pulse**
   - Current step icon scales: 1.0 → 1.15 → 1.0
   - Easing: Bounce (slight overshoot)
   - Purpose: Draw attention to changing step

2. **Step 2 (150-350ms): Connecting Line Fill**
   - Connecting line between current and next step
   - Height: 0% → 100% (vertical fill)
   - Color: Gray (#E0D4D4) → Green (#008474)
   - Easing: Ease-out

3. **Step 3 (350-500ms): Next Step Icon Change**
   - Next step icon transforms:
     - Hollow circle (gray) → Filled checkmark (green)
     - Cross-fade transition (200ms)
   - Icon scales: 0.9 → 1.0 (subtle pop-in)

4. **Step 4 (500-600ms): New Current Step**
   - Red pulsing dot appears on new current step
   - Fade in: Opacity 0 → 1 (100ms)
   - Begin continuous pulse animation (scale 1.0 → 1.1 → 1.0, 1500ms loop)

**Visual Result:** Smooth cascade from old current → completed → new current

---

### 9.4 Interactive Element Animations

**Pull-to-Refresh:**

**Trigger:** User pulls down >60px on scrollable list

**Animation sequence:**
1. **Pull 0-40px:**
   - Arrow icon visible
   - Arrow rotation: 0° → 180° (proportional to pull distance)
   - Arrow points down initially

2. **Pull 40-60px:**
   - Arrow continues rotating: 180° → 360°
   - Arrow now points up (ready to refresh)
   - Haptic feedback (light vibration) at 60px threshold

3. **Release at >60px:**
   - Arrow fades out (200ms)
   - Spinner fades in (200ms)
   - Spinner rotates continuously (1000ms/rotation)

4. **Data loads:**
   - Spinner visible during fetch

5. **Refresh complete:**
   - Spinner fades out (200ms)
   - New list items slide down from top (150ms, stagger 50ms per item, max 5 items)
   - Subtle bounce at bottom of pull area

**Swipe-to-Delete (Notification Cards):**

**Trigger:** Swipe left on card

**Animation sequence:**

1. **Swipe 0-40% of card width:**
   - Card slides left proportionally
   - Red delete button revealed behind (fixed position)
   - Delete button opacity: 0 → 1 (proportional)

2. **Swipe >40% (threshold met):**
   - If released: Card continues sliding off-screen left (300ms ease-out)
   - If held: Card stuck at threshold until release

3. **Delete action (tap delete OR swipe past threshold):**
   - Card slides fully left off-screen (200ms)
   - Simultaneously: Card collapses vertically to 0 height (250ms)
   - Cards below move up to fill gap (300ms ease-out)
   - Stagger: 50ms delay per card for cascade effect

**Drag-and-Drop (Re-Arrange Mode - Batch Editor):**

**Trigger:** Long-press on card >500ms

**Animation sequence:**

1. **Long-press detection (0-500ms):**
   - No visual change during press
   - At 500ms: Haptic feedback (medium vibration)

2. **Lift animation (500-700ms):**
   - Card vibrates (subtle shake: ±2px x-axis, 50ms, 3 cycles)
   - Card scales: 1.0 → 1.05 (200ms ease-out)
   - Shadow grows: elevation 2dp → 8dp
   - Z-index increases: +10
   - Background: Slight tint (#FADBDD 20%)

3. **During drag:**
   - Card follows touch position (finger/cursor)
   - Lag: 50ms delay for smooth tracking (prevents jitter)
   - Other cards detect proximity

4. **Drop position indicator:**
   - When dragged card overlaps another card:
     - Other cards shift up/down to show gap (250ms ease-in-out)
     - Gap placeholder appears (dotted border)

5. **Release (drop):**
   - Card animates to final position (300ms ease-out)
   - Scale returns: 1.05 → 1.0 (200ms)
   - Shadow reduces: 8dp → 2dp
   - Background tint fades out
   - Other cards settle into final positions (200ms)

---

### 9.5 Map Animations

**Route Polyline Draw-In:**
- **Type:** SVG stroke animation (stroke-dasharray technique)
- **Duration:** 800ms
- **Easing:** Ease-out
- **Pattern:** Path draws from start point to end point (looks like line is being drawn)
- **Color:** Red (#D33F49), 4px width

**Marker Pop-In (When Map Loads):**
- **Type:** Scale + bounce
- **Duration:** 400ms per marker
- **Easing:** Bounce (cubic-bezier(0.68, -0.55, 0.265, 1.55))
- **Pattern:**
  - Scale: 0 → 1.2 → 1.0 (overshoot then settle)
  - Opacity: 0 → 1 (simultaneous)
- **Stagger:** Each marker delays 50ms from previous (cascade effect, max 10 markers)

**Rider Location Update (Live Tracking - If Implemented):**
- **Type:** Smooth position transition
- **Duration:** 1000ms (matches GPS polling interval)
- **Easing:** Linear (constant speed)
- **Pattern:** Blue dot icon moves from old GPS position to new GPS position
- **Note:** Not implemented in buyer tracking (privacy), only in admin dashboard

---

### 9.6 Toast Notification Animations

**Toast Appearance (Bottom):**
- **Type:** Slide up from bottom + fade in
- **Duration:** 300ms
- **Easing:** Ease-out
- **Start position:** Bottom edge of screen - 20px (off-screen)
- **End position:** Bottom edge of screen - 16px (visible)
- **Opacity:** 0 → 1 (simultaneous with slide)

**Toast Auto-Dismiss:**
- **Display duration:** 3000ms (3 seconds)
- **Dismissal animation:** Fade out + slide down
- **Duration:** 250ms
- **Easing:** Ease-in
- **Pattern:** Reverse of appearance

**Toast Manual Dismiss (Swipe Down):**
- **Type:** Slide down proportional to swipe
- **Threshold:** Swipe >30% of toast height
- **On release >30%:** Continue sliding off-screen (200ms)
- **On release <30%:** Bounce back to original position (300ms, spring easing)

---

### 9.7 Form Validation Animations

**Error State Appearance (Invalid Input):**
- **Type:** Shake + color change
- **Duration:** 400ms total
- **Pattern:**
  - Input field shakes horizontally: 0 → +3px → -3px → +3px → -3px → 0 (4 cycles, 100ms each)
  - Border color morphs: Gray (#E0D4D4) → Red (#D33F49) (200ms)
  - Error message fades in below field (150ms, opacity 0 → 1)
- **Easing:** Linear for shake, ease-in-out for color

**Success State (Valid Input):**
- **Type:** Icon draw-in
- **Duration:** 300ms
- **Pattern:**
  - Green checkmark icon appears on right edge of input field
  - SVG path draws: stroke-dasharray 0% → 100%
  - Border color subtly tints: Gray → Light green (#E0F5F2)
- **Easing:** Ease-out

---

### 9.8 Loading State Transitions

**Skeleton to Content (Progressive Loading):**
- **Type:** Cross-fade
- **Duration:** 300ms
- **Pattern:**
  - Skeleton shimmer fades out: Opacity 1.0 → 0
  - Actual content fades in: Opacity 0 → 1.0
  - Both animate simultaneously (smooth blend, no jarring switch)
- **Easing:** Ease-in-out

**Skeleton Shimmer Animation:**
- **Type:** Gradient sweep (continuous loop)
- **Duration:** 1500ms per cycle
- **Pattern:**
  - Linear gradient moves left to right
  - Gradient: Gray (#E0D4D4) → Light gray (#F5F0F0) → Gray
  - Background position: -100% → 100%
- **Easing:** Ease-in-out

**Infinite Scroll Loading:**
- **Trigger:** User scrolls to within 200px of list bottom
- **Animation:**
  1. Spinner fades in at list bottom (200ms)
  2. New items load (API call)
  3. Spinner fades out (200ms)
  4. New items slide up into view (stagger 50ms each, max 5 items visible at once)
- **Total duration:** ~1-2 seconds per load

---

### 9.9 Micro-Interactions

**Badge Pulse (Notification Count):**
- **Type:** Scale pulse (continuous loop)
- **Duration:** 1500ms per cycle
- **Pattern:** Scale 1.0 → 1.1 → 1.0 (smooth breathing effect)
- **Easing:** Ease-in-out
- **Continues:** Until badge dismissed or viewed

**"Nearby" Status Button Pulse (Rider App):**
- **Type:** Glow + scale pulse
- **Duration:** 1000ms per cycle
- **Pattern:**
  - Button shadow: Blur 0px → 8px → 0px, spread 0px → 4px → 0px
  - Shadow color: Red (#D33F49) with opacity 0.3
  - Button scale: 1.0 → 1.05 → 1.0
- **Easing:** Ease-in-out
- **Continues:** Until rider updates status

**POD Photo Capture Flash:**
- **Type:** Full-screen white overlay flash
- **Duration:** 150ms total
- **Pattern:**
  - White overlay: Opacity 0 → 1.0 (50ms)
  - Hold at full white (50ms)
  - Fade out: Opacity 1.0 → 0 (50ms)
- **Sound:** Camera shutter sound effect (100ms, system sound)
- **Purpose:** Visual + audio feedback for capture

**Card Border Color Morph (Status Change):**
- **Type:** Color transition
- **Duration:** 400ms
- **Easing:** Ease-in-out
- **Examples:**
  - Gray (#E0D4D4) → Amber (#F59E0B): Not Started → Picked Up
  - Amber → Red (#D33F49): Picked Up → Active
  - Red → Green (#008474): Active → Completed
- **Simultaneous:** Badge color + text update with cross-fade (200ms)

---

## ANIMATION TIMING REFERENCE

**Quick Reference for Figma Prototyping:**

| Animation Type | Duration | Easing |
|---|---|---|
| Screen forward navigation | 300ms | Ease-out |
| Screen back navigation | 250ms | Ease-in |
| Tab switch | 200ms | Linear |
| Modal appear | 250ms | Ease-out |
| Modal dismiss | 200ms | Ease-in |
| Button press | 100ms | Ease-out |
| Toggle switch | 250ms | Ease-in-out |
| Checkbox check | 300ms | Ease-out |
| Status stepper (full) | 600ms | Mixed |
| Pull-to-refresh | 200ms | Ease-out |
| Swipe-to-delete | 250ms | Ease-out |
| Drag-and-drop lift | 200ms | Ease-out |
| Toast appear | 300ms | Ease-out |
| Skeleton to content | 300ms | Ease-in-out |
| Form error shake | 400ms | Linear |

---
