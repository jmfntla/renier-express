# RENIER EXPRESS - RIDER SCREENS
**Version:** 1.0  
**User Role:** Rider (Delivery Team)  
**Platform Access:** Mobile App ONLY (No Web Access)

> Current implementation override (May 7, 2026)
>
> Use the codebase as the source of truth. This file contains valuable UI ideas, but some behavior assumptions are ahead of the current implementation.
>
> Important corrections for this file:
> - riders currently use the shared email/password auth flow, not a separate phone-number rider portal
> - rider route viewing is implemented, but a dedicated rider-side reorder API is not part of the current backend contract
> - current GPS behavior is latest-location based through REST writes and reads plus Supabase Realtime table subscriptions; the old "fully live GPS trip stream" wording should be treated as target-state, not current-state
> - there is no implemented "Hub Stop" action in the current rider app
> - current payout handling is a manual paid/unpaid POD field, not a broader COD workflow

---

## TABLE OF CONTENTS
1. [Rider Overview](#1-rider-overview)
2. [Login & Authentication](#2-login--authentication)
3. [Today's Batches](#3-todays-batches)
4. [Route View](#4-route-view)
5. [Delivery Execution](#5-delivery-execution)
6. [POD Capture](#6-pod-capture)
7. [Intra-Day Insertion Handling](#7-intra-day-insertion-handling)
8. [Delivery History](#8-delivery-history)
9. [Notifications](#9-notifications)
10. [Navigation](#10-navigation)

---

## 1. RIDER OVERVIEW

### 1.1 User Profile
**Definition:** Motorcycle-based delivery personnel responsible for executing assigned delivery routes  
**Employment:** Recruited by Renier, commission-based (more deliveries = more earnings)  
**Primary Device:** Mobile smartphone (personal device)  
**Key Constraint:** Mobile-only, no web access

### 1.2 Core Responsibilities
**Daily:** Check assigned batches, execute deliveries in optimized sequence, update status at each stop, capture POD photos, handle intra-day insertion requests  
**Critical:** Maintain delivery schedule, follow VRP-optimized route (or self-managed sequence), ensure item safety, collect payments (if COD)

### 1.3 Coverage Zones
**Assignment:** Each rider has permanent coverage areas (e.g., North QC + Bulacan)  
**Examples:**
- Rider 1: North Quezon City, Bulacan
- Rider 2: South QC, Marikina
- Rider 3: Makati, BGC, Taguig, Parañaque, Las Piñas, Laguna (goes home to Laguna)

### 1.4 Access Permissions
**Can:** View assigned batches, update delivery status, capture POD, accept/decline insertions, view delivery history  
**Cannot:** Create batches, assign themselves, access admin functions, view other riders' data, modify batch composition

### 1.5 Device Requirements
**Must Have:** GPS enabled, camera functional, stable internet (mobile data), push notification permissions  
**Offline Handling:** Can view cached route, cannot update status without connection (shows warning + retry)

---

## 2. LOGIN & AUTHENTICATION

### 2.1 Screen: Rider Login

**Purpose:** Secure rider-only authentication

**Layout:**
- **Top:** Renier Express logo, "Rider Portal" subtitle
- **Center:** 
  - Phone number input with +63 prefix (riders login via phone, not email)
  - Password input with show/hide toggle
- **Below inputs:** "Forgot Password?" link (right-aligned)
- **Bottom:** Primary button "Login" with arrow icon
- **Footer:** "Not a rider? Contact Renier" (small, gray)

**Field Specifications:**
- **Phone:** Type=tel, +63 prefix locked, 10-digit input, number keyboard on mobile
- **Password:** Type=password, toggleable, autocomplete enabled

**Validation:**
- Phone required + format check (10 digits after +63)
- Password required
- Error display: Red border + error banner below button

**Error Messages:**
- Invalid credentials: "Invalid phone number or password"
- Account inactive: "Your rider account is inactive. Contact Renier."
- Network error: "Connection failed. Check your internet."

**States:**
- **Loading:** Button spinner + "Logging in...", fields disabled
- **Success:** Toast "Login successful" → Navigate to Today's Batches screen

**Auto-Login:** "Remember me" checkbox (stays logged in for 30 days)

**GPS Check (Post-Login):**
- If GPS disabled: Warning modal "GPS is required for delivery tracking. Please enable location services." with "Open Settings" button

---

## 3. TODAY'S BATCHES

### 3.1 Screen: Today's Batches (Home)

**Navigation:** Default landing after login

**Top App Bar:** 
- Renier Express logo (left), rider name (center), notification bell icon with badge (right)

**Date Header:**
- Large display: "Today: Thursday, March 21, 2026"
- Current time (live clock): "2:45 PM"

**Scrollable Content:**

**Section 1: Active Batch Card (If rider has active batch)**
- Large prominent card (red gradient background, white text, 16px padding)
- Header: "Active Batch"
- **Batch Code:** Large text (20px bold), e.g., "BATCH-BUL-001"
- **Batch Date:** Small supporting label below code
- **Hub:** Badge or short label
- **Progress:** "[X] of [Y] delivered" with progress bar (white bg, 80% opacity)
- **Remaining stops:** Large number (32px) + "stops left"
- **Stop mix:** Pickup count + delivery count
- **Route metrics:** Distance + estimated duration when available
- **Primary Button:** "Continue Route" (white bg, red text, full-width)
- Tap card or primary button: Navigate to Route View for that specific active batch

**Section 2: Assigned Batches (If rider has non-active batches)**
- Header: "Assigned Batches ([X])" 
- Vertical list of batch cards

**Batch Card Design:**
- White background, border, shadow, 12px padding
- 3px colored left border (amber=pending pickup, gray=ready, red=active)
- **Header row:** Batch code (14px semibold) + Status badge (Pending/Ready/Active)
- **Batch date:** Small supporting label
- **Delivery count:** Large number (28px bold, red) + "deliveries"
- **Pickup count:** Small supporting stat
- **Hub badge:** Small colored pill (Bulacan/Makati)
- **Route metrics:** Route icon + "[X] km, ~[Y] hrs"
- **Pickup window:** Clock icon + "Pickup: 8:00 AM - 10:00 AM"
- **Primary Button:** "View Route" (if Ready) or "Start Route" (if Pending)
- Tap card: Navigate to Route View (that batch)

**Section 3: Intra-Day Insertion Alert (Conditional)**
- Visible only if rider has pending insertion request
- Amber card, alert icon, pulsing red badge
- Message: "New delivery insertion request for BATCH-BUL-001"
- Countdown timer: "Respond in: 9:45" (10 min total)
- Two buttons side-by-side:
  - "Decline" (secondary, outlined)
  - "Accept" (primary, amber)
- Tap Accept/Decline: Opens confirmation modal, then executes action

**Section 4: Completed Today**
- Small card showing:
  - Green checkmark icon
  - "[X] deliveries completed today"
  - "Total earnings: ₱[Y]" (commission-based, calculated)
- Tap: Navigate to Delivery History

**Section 5: Quick Actions**
- "View Delivery History" button (secondary)
- "Report Issue" button (tertiary, opens support contact)

**Bottom Navigation:** Batches | History | Profile | Notifications

**Pull-to-Refresh:** Supported (refreshes batch list, checks for insertions)

**Real-Time Updates:**
- Polls for new batches/insertions every 30 seconds
- Push notifications for new assignments and insertions trigger immediate refresh

**Empty State (No batches assigned):**
- Motorcycle icon (64px, gray)
- "No batches assigned yet"
- "Check back later or contact Renier"
- Current time + date still displayed

---

## 4. ROUTE VIEW

### 4.1 Screen: Route View (Batch Detail)

**Navigation:** Today's Batches → Tap batch card or "View Route"

**Top App Bar:** Back arrow, batch code as title, More menu (three dots)

**More Menu Options:**
- View on Full-Screen Map
- Contact Admin (opens phone dialer to Renier)
- Report Issue
- Export Route (future feature, not v1)

**Content (Scrollable):**

**Section 1: Route Map**
- Google Maps container (280px height, full-width)
- **Map Elements:**
  - Red polyline showing optimized route
  - Numbered stop markers (1, 2, 3... 12) in sequence
  - Hub marker (star icon, amber)
  - Completed stops: Green checkmark markers instead of numbers
  - Current stop: Pulsing red marker with larger size
  - Rider's current location: Blue motorcycle icon (live GPS tracking)
- **Map Interaction:**
  - Tap marker: Info window with stop #, address (truncated), recipient name
  - Tap info window: Navigate to Delivery Execution screen for that stop
- **Map Controls:**
  - Center on my location button (bottom-right)
  - Zoom controls

**Section 2: Route Optimization Status Card**

**If VRP-Optimized (Default):**
- Lock icon + "Optimized Route" label (green text)
- Metrics row:
  - Distance icon + "[X] km"
  - Clock icon + "~[Y] hrs"
  - Package icon + "[Z] stops"
- Helper text: "Route optimized by system for efficiency"
- Secondary button: "Re-Arrange Stops" (opens re-arrange mode)

**If Manually Re-Arranged:**
- Edit icon + "Manual Route" label (amber text)
- Metrics with comparison:
  - Distance: "[X] km (+[Y] km vs. optimized)" in red
  - Time: "~[X] hrs (+[Y] min)" in red
- Warning banner (amber background):
  - Alert icon + "Manual changes may affect your schedule"
- Tertiary button: "Restore Optimized Route" with undo icon
- Primary button: "Save Changes" (if unsaved changes exist)

**Section 3: Batch Summary Info**
- Hub badge
- Delivery Date
- Total deliveries
- Completed: [X] of [Y]

**Section 4: Deliveries List (Numbered Sequence)**
- Header: "Delivery Stops ([X])"
- Vertical list of stop cards in sequence order

**Stop Card Design:**
- White background, border, 12px padding
- **Left:** Large number badge (32px circle, red bg, white text) showing sequence #
- **Right Content:**
  - Reference code (monospace, 13px, gray)
  - "From: [Pickup address]" (truncated 1 line)
  - "To: [Delivery address]" (truncated 1 line, bold)
  - Recipient: Name + phone (tappable to call)
  - Time preference badge (Morning/Afternoon/Evening) if specified
  - Item description (truncated 1 line)
- **Status Indicator (3px left border):**
  - Gray: Pending
  - Amber: En Route (current or upcoming)
  - Teal: Delivered
  - Red: Failed
- **Action Buttons (Bottom):**
  - If Pending/En Route: "Update Status" button (primary, small)
  - If at current stop: "Mark Picked Up", "Mark In Transit", "Mark Arrived at Hub", "Mark Out for Delivery", or "Capture POD & Complete" depending on current status
  - If Delivered: "View POD" button (secondary, small)
- **Completed Cards:**
  - Teal left border, subtle teal background tint
  - Green checkmark overlay (top-right corner)
  - Timestamp: "Delivered at 2:15 PM"
- **Time Conflict Warning (If present):**
  - Amber banner above card: "⚠️ Prefers Morning delivery but routed for PM"

**Tap Stop Card:** Navigate to Delivery Execution screen for that specific stop

**Drag-to-Reorder Mode (If "Re-Arrange Stops" tapped):**

**Re-Arrange Mode Activated:**
- Banner at top: "Re-Arrange Mode" with toggle switch (ON), "Done" button (right)
- Stop cards show drag handles (grip vertical icon, left edge)
- **Interaction:**
  - Long-press + drag to reorder
  - Drop position shows placeholder gap
  - Card lifts with shadow during drag
  - Real-time distance/time recalculation on each reorder
- **Warning Modal (On first re-arrange):**
  - Title: "Override Optimized Route?"
  - Message: "Manual changes may increase distance and delay deliveries. The route was optimized for efficiency. Continue?"
  - Checkbox: "Don't show this again"
  - Cancel / Continue buttons
- **Save Changes:**
  - "Done" button or "Save Changes" primary button appears when order changed
  - Tap: PUT /api/batches/{id}/route-order → Toast "Route updated" → Map polyline updates to new sequence
- **Restore Optimization:**
  - Tap "Restore Optimized Route" → Confirmation modal → Resets to original VRP sequence → Toast "Route restored"

**"Mark All Picked Up" Button (Top of List, If all stops status = Pending):**
Current implementation note:
- The ongoing batch header now shows the current stop, not the next-stop label.
- Progress is shown as `[current stop number] / [total stops] Stops`.
- Completed pickup stops leave the live ongoing sequence immediately after pickup and remain visible under a finished-stops section.
- A batch-level action lets the rider mark all already picked-up items as delivered to hub in one step.
- Secondary button, full-width
- Text: "Mark All Picked Up"
- Action: Confirmation modal → Updates all stops to "Picked Up" status in batch → Toast "All pickups confirmed"

---

## 5. DELIVERY EXECUTION

### 5.1 Screen: Delivery Execution (Single Stop)

**Navigation:** Route View → Tap stop card

**Top App Bar:** Back arrow, "Delivery [Stop #]" title, reference code (small, gray)

**Content:**

**Section 1: Current Status Display**
- Large status badge at top (colored, 20px text)
- Shows current status (e.g., "Picked Up", "In Transit", "Arrived at Hub", "Out for Delivery")

**Section 2: Delivery Information Card**
- White card, bordered
- **Pickup:**
  - Pin icon + full pickup address
  - Contact: Sender name + phone (tappable to call)
  - Pickup date
  - "Navigate" button (opens Google Maps navigation to pickup)
- **Delivery:**
  - Target icon + full delivery address
  - Contact: Recipient name + phone (tappable to call)
  - Delivery date
  - "Navigate" button (opens Google Maps navigation to delivery)
- **Item:** Description (full text)
- **Time Preferences:**
  - Pickup: [Morning/Afternoon/Evening/No preference]
  - Delivery: [Morning/Afternoon/Evening/No preference]
- **Reference Code:** Large monospace text with copy button

**Section 2A: Status History**
- Compact read-only timeline/list of prior status updates
- Each row shows status label, timestamp, and location text if available

**Section 3: Status Update Actions**

**Available Actions Based on Current Status:**
Current implementation note:
- Pickup execution now stops at "Mark Picked Up" for the individual stop.
- Hub arrival can be handled from the batch screen with one bulk action instead of reopening each pickup stop.

**If Status = Pending:**
- Primary Button: "Mark Picked Up"

**If Status = Picked Up:**
- Primary Button: "Mark In Transit"

**If Status = In Transit:**
- Primary Button: "Mark Arrived at Hub"

**If Status = Arrived at Hub:**
- Primary Button: "Mark Out for Delivery"
- On confirm: only that selected delivery stop transitions to "Out for Delivery"; the rider must manually start each next delivery stop

**If Status = Out for Delivery:**
- Primary Button: "Capture POD & Complete"
- Secondary Button: "Mark Failed Attempt" (red, outlined)

**Status Update Flow (For Each Button):**

**Confirmation Modal Pattern:**
1. Tap status update button
2. Modal appears:
   - Title: "Confirm Status Update"
   - Message: "Update delivery status to [New Status]?"
   - Current location display: "[Address from GPS]" (reverse geocoded)
   - Warning if GPS unavailable: "⚠️ Location unavailable. Update anyway?"
   - Cancel / Confirm buttons
3. On Confirm: PUT /api/deliveries/{id}/status → Toast "Status updated" → Navigate back to Route View OR proceed to next action

**Exception: Capture POD & Complete**
- Tap immediately opens the POD Capture screen
- No confirmation modal appears before navigation because the action does not submit completion yet

**Smart Warnings (Context-Based):**

**If updating to "Out for Delivery" but time preference conflict exists:**
- Warning in modal: "⚠️ Recipient prefers Morning delivery. Current time is 2:45 PM. Proceed anyway?"

**If updating status but previous status was not the immediate prior step:**
- Error modal: "Cannot skip statuses. Please update to [Expected Status] first."
- Example: Cannot go from "Picked Up" directly to "Delivered" without intermediate steps

**"Mark Failed Attempt" Action:**
- Danger button (red, outlined)
- Tap: Opens Failed Attempt modal
- **Failed Attempt Modal:**
  - Title: "Report Failed Attempt"
  - Reason dropdown (required):
    - Recipient not home
    - Incorrect address
    - Recipient refused delivery
    - Access denied (gated community)
    - Other (requires text input)
  - Notes textarea (optional, 200 char max)
  - Photo upload (optional): "Attach photo evidence"
  - Primary button: "Submit Report"
  - On submit: Status → "Failed Attempt", admin notified, delivery returned to pool for retry next day

---

## 6. POD CAPTURE

### 6.1 Screen: POD Capture (Proof of Delivery)

**Navigation:** Delivery Execution → Tap "Capture POD & Complete" (when status = Out for Delivery)

**Top App Bar:** Back arrow, "Proof of Delivery" title

**Auto-Actions on Screen Load:**
- GPS coordinates captured (background)
- Timestamp recorded (background)
- Device ID logged (background)

**Content:**

**Section 1: Camera Preview**
- Full-width camera viewfinder (400px height)
- **Camera Settings:**
  - Rear camera default (not front-facing)
  - Auto-focus enabled
  - Flash auto or manual toggle
- **Camera Controls:**
  - Large circular capture button (bottom-center, 64px, red)
  - Flash toggle button (top-right): Auto | On | Off
  - Switch camera button (top-left, only if absolutely necessary - generally hidden)
- **Guidelines Overlay:**
  - Faint grid lines for alignment
  - Helper text at top: "Take a clear photo of the delivered item or recipient"

**Section 2: Captured Photo Display (After photo taken)**
- Large photo preview (300px height)
- Retake button (secondary, small): "Retake Photo"
- Photo quality check (auto):
  - If blurry: Warning toast "Photo may be blurry. Retake for better quality?"
  - If too dark: Warning toast "Photo is dark. Enable flash?"

**Section 3: POD Details Form**

**Required Fields:**
- **Received By (Optional but encouraged):**
  - Text input
  - Placeholder: "Name of person who received"
  - Helper text: "Leave blank if handed directly to recipient"

**Rider Remarks:**
- Textarea, optional
- Placeholder: "e.g., Paid - Cash, Handed to security, Left at gate, etc."
- Max 200 characters
- Character counter below

**Auto-Captured Metadata (Read-Only Display):**
- **Location:** GPS coordinates displayed as "[Lat], [Long]"
  - If GPS unavailable: Shows "Location unavailable" (amber warning)
  - Allows submission but flags for admin review
- **Timestamp:** Current date + time (e.g., "Mar 21, 2026 at 3:42 PM")
- **Device ID:** Hidden from rider, logged in background

**Section 4: Submit POD**
- Large primary button: "Complete Delivery" (full-width)
- Helper text above button: "This will mark the delivery as complete and notify the sender"

**Validation:**
- Photo required (cannot submit without photo)
- Signature required
- Rider remarks optional
- GPS coordinates preferred but optional (warning if missing)

**Submit Action:**
1. Tap "Complete Delivery"
2. Confirmation modal:
   - Title: "Complete This Delivery?"
   - Shows photo thumbnail
   - Shows received by (if provided)
   - Shows remarks
   - Message: "This cannot be undone. The sender will be notified."
   - Cancel / "Yes, Complete" buttons
3. On confirm:
   - Upload photo to storage (with loading indicator)
   - POST /api/deliveries/{id}/pod with all data
   - Status → "Delivered"
   - Member notified (email + push)
   - Buyer notified (SMS + push with tracking link)
   - Toast: "Delivery completed!"
   - Navigate back to Route View (stop card now shows teal/completed state)

**Error Handling:**
- Photo upload failure: Retry modal with "Try Again" button, stores locally until upload succeeds
- Network failure during submit: "Submission failed. Retrying..." → Auto-retry 3x, then prompt manual retry
- Local cache: POD data cached locally if submission fails, auto-submits when connection restored

**Offline Capability:**
- Photo + data cached locally
- "Pending Upload" badge shown on Route View
- Background sync when online
- Warning: "1 POD pending upload" in notification area

---

## 7. INTRA-DAY INSERTION HANDLING

### 7.1 Context: Intra-Day Insertions

**Definition:** New deliveries added to rider's active batch mid-day (after route started)  
**Trigger:** Admin manually inserts order into active batch OR system auto-suggests based on geography  
**Rider Notification:** Push notification + in-app banner + 10-minute countdown to respond

---

### 7.2 Notification Flow

**Push Notification (When insertion request sent):**
- Title: "New Delivery Insertion Request"
- Message: "1 new delivery added to BATCH-BUL-001. Respond within 10 minutes."
- Sound: Distinct alert sound (louder than regular notifications)
- Action: Tap → Opens app → Today's Batches screen with alert banner visible

**In-App Alert Banner (On Today's Batches screen):**
- Amber background, pulsing red badge, alert icon
- Message: "New delivery insertion request for BATCH-BUL-001"
- Countdown timer: "Respond in: 9:45" (mm:ss format, live countdown)
- Two buttons side-by-side:
  - "Decline" (secondary, outlined, gray)
  - "Accept" (primary, amber)

**Countdown Timer:**
- Starts at 10:00 minutes
- Updates every second
- Color changes:
  - Green text: 10:00 - 5:01
  - Amber text: 5:00 - 2:01
  - Red text: 2:00 - 0:00
- At 0:00: Auto-decline, banner disappears, toast "Insertion request expired"

---

### 7.3 Accept Insertion Flow

**Tap "Accept" Button:**

**Step 1: Insertion Detail Modal**
- Title: "Review Insertion"
- **New Delivery Info Card:**
  - Reference code
  - Pickup: Address (truncated)
  - Delivery: Address (truncated)
  - Recipient: Name
  - Item: Description
  - "View Full Details" button (expands)
- **Suggested Position in Route:**
  - "Suggested: Insert as Stop #5 (between current stops 4 and 5)"
  - Reason: "Closest to your current route path"
  - Distance impact: "+2.3 km, +15 min"
- **Map Preview (Small):**
  - Shows current route + new stop position
  - Red marker for new stop
- **Accept Options:**
  - Radio buttons:
    - "Accept at suggested position (Stop #5)"
    - "I'll decide position later (add to end for now)"
  - Default: Suggested position selected
- **Buttons:**
  - "Decline" (secondary)
  - "Accept Insertion" (primary, amber)

**Step 2: Confirmation Modal**
- Title: "Confirm Acceptance"
- Message: "Accept new delivery into your route? Your route will be updated."
- Cancel / "Yes, Accept" buttons

**On Accept:**
1. PUT /api/batches/{id}/insertions/{insertion_id}/accept with chosen position
2. Route re-optimized (VRP runs on updated stop list) OR inserted at chosen position
3. Route View refreshes with new stop added
4. Toast: "Insertion accepted. Route updated."
5. Admin notified
6. Countdown timer disappears

---

### 7.4 Decline Insertion Flow

**Tap "Decline" Button:**

**Decline Reason Modal:**
- Title: "Decline Insertion"
- Reason dropdown (required):
  - "Already behind schedule"
  - "Route too far off my path"
  - "Vehicle at capacity"
  - "Too late in the day"
  - "Other" (requires text input)
- Optional notes textarea (200 char max)
- Helper text: "Your response helps admin reassign efficiently"
- Buttons:
  - "Cancel" (back to alert)
  - "Decline Insertion" (danger, red)

**On Decline:**
1. PUT /api/batches/{id}/insertions/{insertion_id}/decline with reason
2. Countdown timer stops, banner disappears
3. Toast: "Insertion declined. Admin will reassign."
4. Admin notified with decline reason
5. Insertion removed from rider's queue

---

### 7.5 Auto-Decline (Timeout)

**If rider does not respond within 10 minutes:**
1. Auto-decline triggered
2. PUT /api/batches/{id}/insertions/{insertion_id}/decline with reason: "No response (timeout)"
3. Banner disappears
4. Toast: "Insertion request expired"
5. Admin notified: "Rider did not respond"
6. System offers insertion to next eligible rider OR admin manually reassigns

---

### 7.6 Multiple Insertions

**If multiple insertions requested:**
- Each insertion shown as separate banner (stacked)
- Each has independent 10-minute countdown
- Rider can accept/decline individually
- Accepting one does not auto-accept others

---

## 8. DELIVERY HISTORY

### 8.1 Screen: Delivery History (List)

**Navigation:** Bottom Nav → History tab

**Top App Bar:** "Delivery History" title, filter icon

**Filter Bar:**
- Primary batch/date filter dropdown: All batches (default), then batch code + batch date combinations
- Status filter dropdown: All (default), Current, Completed, Failed
- Assignment filter dropdown: Pickup and delivery (default), Pickup only, Delivery only

**Grouped List (By Batch + Date):**
- Section headers: "[Batch Code] - [Batch Date]"
- Assigned order cards under each batch/date group

**Delivery Card Design:**
- White background, border, 12px padding
- 3px colored left border (teal=delivered, red=failed, gray=cancelled)
- **Header:** Reference code (monospace, 13px)
- **Assignment label:** "Assigned as Pickup" or "Assigned as Delivery"
- **Route:** "[From city] → [To city]" (12px gray)
- **Recipient:** Name (13px medium)
- **Timestamp:** "Delivered at 3:42 PM", "Failed at 2:15 PM", or current status timestamp
- **Status Badge:** Bottom-right
- **Earnings Display (If delivered):** "Earned: ₱[X]" (11px, green text)
- **POD Thumbnail (If delivered):** Small photo preview (40px square, top-right corner)
- Tap card: Navigate to Delivery Detail (read-only order detail)

**Summary Card (Top of Screen):**
- Shows current filter period stats:
  - Total assigned orders
  - Completed count
  - Failed count
  - Total earnings

**Empty State:**
- Package icon (64px, gray)
- "No deliveries in selected period"
- "Adjust filters to see more"

**Pull-to-Refresh:** Supported

**Pagination:** Load more on scroll (20 deliveries per page)

---

### 8.2 Screen: Delivery Detail (History View)

**Navigation:** Delivery History → Tap delivery card

**Top App Bar:** Back arrow, reference code as title, Share icon

**Content (Read-Only):**

**Status Display:**
- Large status badge (Delivered/Failed/Cancelled)
- Timestamp

**Delivery Information Card:**
- Pickup address
- Delivery address
- Recipient name + phone
- Item description
- Batch code (tappable to view batch summary)

**POD Card (If Delivered):**
- Large POD photo (tappable to full-screen)
- Received by (if provided)
- Rider remarks
- Metadata:
  - GPS coordinates with "View on Map" link
  - Timestamp
  - Device ID (masked for privacy)

**Failed Delivery Card (If Failed):**
- Failure reason
- Notes
- Photo evidence (if provided)
- Status: "Rescheduled for next day" or "Cancelled by admin"

**Earnings Display (If Delivered):**
- Large text: "Earned: ₱[X]"

**Share Action (Top-Right Icon):**
- Generates shareable summary text with reference code + status
- Opens native share sheet (SMS, WhatsApp, etc.)

---

## 9. NOTIFICATIONS

### 9.1 Screen: Notifications (List)

**Navigation:** Bottom Nav → Notifications tab, OR top bell icon

**Top App Bar:** "Notifications" title, "Clear All" link

**Grouped List:**
- Section headers: "Today", "Yesterday", "Earlier"

**Notification Card Design:**
- Light gray background (if read) or white (if unread)
- 8px red dot top-left (if unread)
- 3px colored left border based on type
- **Icon (Left):** Colored icon (24px)
- **Content (Right):**
  - Message text (14px medium, 2-3 lines max)
  - Timestamp (11px gray)
- Tap: Mark as read + navigate to relevant screen

**Notification Types:**
- **New batch assigned:** Teal, grid icon, "New batch assigned: BATCH-BUL-001 for Mar 25"
- **Insertion request:** Amber, alert icon, "New insertion request for BATCH-BUL-001. Respond in 10 min."
- **Insertion accepted:** Green, checkmark icon, "You accepted insertion for BATCH-BUL-001"
- **Insertion declined:** Gray, X icon, "Insertion request expired"
- **Admin message:** Blue, message icon, "Admin: [Message text]"
- **Route updated:** Amber, route icon, "Your route has been updated by admin"

**Swipe Left:** Delete notification

**Clear All:** Confirmation modal → Remove all

**Empty State:** Bell icon + "No notifications"

**Pull-to-Refresh:** Supported

---

## 10. NAVIGATION

### 10.1 Bottom Navigation (Mobile)

**4 Tabs (56px height):**

1. **Batches:** Grid icon, "Batches" label, badge shows active batch count
2. **History:** Clock icon, "History" label, no badge
3. **Profile:** User icon, "Profile" label, no badge
4. **Notifications:** Bell icon, "Notifications" label, badge shows unread count

**Active State:** Red icon + label, 3px red underline at top  
**Inactive State:** Gray icon + label

**Tap Transition:** Smooth cross-fade (200ms)

---

### 10.2 Profile Screen (Rider)

**Content:**
- Avatar (80px, initials)
- Name (20px semibold)
- Phone (14px gray)
- Coverage zone assignment(s) from the rider profile record (chips/badges)
- "Rider since [date]" (12px light gray)

**Earnings Overview:**
- Custom animated pill tab row (Day / Week / Month / Year / All) in a horizontally scrollable container
- Prev/next navigator (< >) for all modes except All; forward navigation is capped at the current period
- **Month**: 7-column calendar grid (Mon–Sun headers), delivery days shown as teal filled circles, today shown with a primary-tint circle
- **Week**: 7 mini vertical bar columns (Mon–Sun) with heights proportional to delivery count; today's label highlighted
- **Year**: 12 monthly bar columns (J–D); current month full teal, past months at reduced opacity
- **Day / All**: stat block only (no chart)
- Stats row always shows: delivered count for the period + PHP earnings (count × PHP 50 commission)

**Coverage Zones:**
- Collapsed by default: shows first 3 zone chips + a tappable "+N more" chip
- Tapping "+N more" expands to show all zones + a "Show less" chip
- If 3 or fewer zones exist no toggle is rendered
- "Rider since [date]" label remains in the top-right of the same card

**Settings List:**
- Change Password
- Push Notifications (toggle)
- GPS Settings (link to device settings)
- Help & Support
- Logout (danger button)

---

## 11. RIDER SCREEN STATES

### 11.1 Loading States
**Applied To:** Batch list, route map, delivery history
**Visual:** Skeleton shimmer

### 11.2 Empty States
**Applied To:** No batches, no history, no notifications
**Visual:** Icon + message

### 11.3 Error States
**Applied To:** GPS unavailable, network failures, photo upload failures
**Visual:** Toast (minor) or modal with retry (critical)

**GPS Unavailable Warning:**
- Persistent banner at top of Route View: "⚠️ GPS unavailable. Location tracking disabled. Status updates will lack location data."
- Amber background, alert icon
- "Enable GPS" button (opens device settings)

**Network Error Handling:**
- Status update failure: "Failed to update status. Retrying..." → 3 auto-retries → Manual retry button
- POD upload failure: Local cache → Background upload → "Pending Upload" badge

---

## 12. KEY RIDER WORKFLOWS

### 12.1 Daily Delivery Execution
Current implementation note:
- After a pickup is confirmed, that pickup stop drops out of the active stop sequence immediately.
- Riders can use a single batch action to mark all already picked-up items as delivered to hub before continuing the delivery leg.
1. Login → Check Today's Batches
2. View assigned batch → Route View
3. Review route map + stop sequence
4. Start route → Mark All Picked Up (if all from one location)
5. Navigate to first delivery → Mark statuses (Picked Up → In Transit → Arrived at Hub → Out for Delivery)
6. Capture POD (photo + remarks)
7. Complete delivery → Repeat for all stops
8. Return to batch list → View completed count + earnings

### 12.2 Handling Intra-Day Insertion
1. Receive push notification: "New insertion request"
2. Open app → See countdown banner on Today's Batches
3. Tap "Accept" → Review insertion details
4. Check suggested position + distance impact
5. Accept at suggested position OR choose to add at end
6. Confirm → Route updated with new stop
7. Execute delivery in updated sequence

### 12.3 Reporting Failed Attempt
1. At delivery location → Recipient not home
2. Delivery Execution screen → Tap "Mark Failed Attempt"
3. Select reason: "Recipient not home"
4. Add notes: "Called 3 times, no answer"
5. Optionally attach photo (of gate/building)
6. Submit report → Status → Failed
7. Admin notified → Delivery rescheduled for next day

### 12.4 Re-Arranging Route (Self-Managed Sequence)
1. Route View → Tap "Re-Arrange Stops"
2. Warning modal → "Override optimization?" → Continue
3. Long-press + drag stops to new sequence
4. Real-time distance recalculation updates metrics
5. Review new route on map
6. Tap "Save Changes" → Route updated
7. Execute deliveries in new sequence

---

