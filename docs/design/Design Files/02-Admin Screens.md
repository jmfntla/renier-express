# RENIER EXPRESS - ADMIN SCREENS
**Version:** 2.0 (Streamlined)  
**User Role:** Admin (Renier Alvarez - Business Owner)  
**Platform Access:** Mobile App

> Current implementation override (May 7, 2026)
>
> This file still has useful screen-direction value, but some admin concepts here are ahead of the current codebase.
>
> Important corrections for this file:
> - the current product is mobile-only
> - admin dashboard stats and batch flows are implemented, but older references to fully surfaced forecast charts, dedicated AI dashboard sections, and date-specific capacity-override management should be treated as planned/prototype-only unless confirmed in code
> - admin batch detail editing is implemented for draft batches, including rider assignment, split/merge/move/remove flows, and draft stop reorder
> - if any section here conflicts with current mobile screens or backend endpoints, trust the code and the updated master/technical/operational markdowns first

---

## TABLE OF CONTENTS
1. [Admin Overview](#1-admin-overview)
2. [Login & Authentication](#2-login--authentication)
3. [Dashboard](#3-dashboard)
4. [Batch Management](#4-batch-management)
5. [Member Management](#5-member-management)
6. [Rider Management](#6-rider-management)
7. [Order Management](#7-order-management)
8. [Settings](#8-settings)
9. [Notifications Center](#9-notifications-center)
10. [Global Navigation](#10-global-navigation)

---

## 1. ADMIN OVERVIEW

### 1.1 User Profile
**Name:** Renier Alvarez  
**Role:** Business Owner / System Administrator  
**Primary Device:** Mobile (smartphone)  
**Secondary Device:** Web (laptop for batch management)

### 1.2 Core Responsibilities
**Daily:** Verify members, review capacity, generate batches (8 PM cutoff), assign riders, monitor delivery progress, handle insertions/declines  
**Weekly:** Review demand trends, manage coverage zones, adjust capacity, export reports

### 1.3 Access Permissions
Full CRUD access to all data, user management, batch operations, settings, overrides, exports

---

## 2. LOGIN & AUTHENTICATION

### 2.1 Screen: Admin Login

**Purpose:** Secure authentication for admin access

**Layout Elements:**
- **Top:** Renier Express logo (centered), "Business Portal" subtitle
- **Center:** Email input field with envelope icon, Password input with show/hide toggle
- **Below inputs:** "Forgot Password?" link (right-aligned)
- **Bottom:** Primary button "Login" with arrow icon
- **Footer:** "Not Renier? Contact your administrator" (small, centered, gray text)

**Field Specifications:**
- **Email:** Type=email, placeholder="admin@renierexpress.com", email keyboard on mobile
- **Password:** Type=password, toggleable to text via eye icon, autocomplete enabled

**Validation:**
- Email required + valid format check
- Password required + min 8 characters (backend)
- Error display: Red border on fields + error message below button in red background banner with alert icon

**States:**
- **Default:** Fields empty, button enabled
- **Loading:** Button shows spinner + "Logging in..." text, fields disabled
- **Error:** Red borders, error banner below button, fields retain entered values
- **Success:** Toast "Login successful" → Fade transition to Dashboard (300ms)

**Error Messages:**
- Invalid credentials: "Invalid email or password. Please try again."
- Network failure: "Connection failed. Please check your internet and try again."

---

## 3. DASHBOARD

### 3.1 Screen: Dashboard (Home)

**Purpose:** At-a-glance business overview, quick access to key functions, demand forecasting

**Top App Bar:** 
- Logo (mobile) or hamburger menu (web), centered "Dashboard" title, notification bell icon with badge count (if > 0)

**Scrollable Content (Vertical):**

**Section 1: Greeting Header**
- Time-based greeting: "Good [morning/afternoon/evening], Renier" (Plus Jakarta Sans SemiBold, 20px)
- Date: "Today: Thursday, March 21, 2026" (Be Vietnam Pro Regular, 14px, gray)
- 16px padding all sides

**Section 2: Summary Cards (2x2 Grid on Mobile, 4x1 on Desktop)**
Four cards with icon, label, value, trend, tap-to-drill-down:

1. **Total Deliveries Today**
   - Icon: Package (48px circle, light red bg, red icon)
   - Value: Large number (32px Bold), e.g., "156"
   - Trend: "↑ 12% vs yesterday" (green if positive, red if negative, 11px)
   - Tap: Navigate to Order Management (filtered: Today)

2. **Active Batches**
   - Icon: Grid (48px circle, light amber bg, amber icon)
   - Value: "8"
   - Sublabel: "2 unassigned" (red text if > 0)
   - Tap: Navigate to Batch Management

3. **Available Riders**
   - Icon: Truck (48px circle, light teal bg, teal icon)
   - Value: "6"
   - Sublabel: "2 on route" (gray text)
   - Tap: Navigate to Rider Management

4. **Pending Bookings**
   - Icon: Clock (48px circle, light gray bg, gray icon)
   - Value: "24"
   - Sublabel: "Not yet batched" (gray text)
   - Tap: Navigate to Order Management (filtered: Confirmed, not batched)

**Card Design:** White background, rounded corners (16px), subtle shadow, 12px gap between cards

**Section 3: Demand Forecast Chart (R-24)**
- **Header:** "Demand Forecast (R-24)" with info icon (tap for explanation modal)
- **Chart Container:** White background, border, rounded corners (12px), 240px height, 16px padding
- **Chart Type:** Line chart with two data series:
  - Historical data: Solid red line (#D33F49), filled circle markers (6px)
  - Forecast data: Dashed red line, hollow circle markers (6px stroke)
  - Confidence interval: Light red shaded area (30% opacity)
- **Axes:** 
  - X-axis: Dates (next 7/14/30 days based on selection), small gray labels
  - Y-axis: Booking count (0 to max+10% buffer), small gray labels
- **Current date indicator:** Vertical solid line with "Today" label
- **Phase badge:** Top-right corner, shows current AI phase (Phase 1/2/3) with color coding (gray/amber/teal)
- **Range selector:** Below chart, segmented control with 3 options: "7 days" | "14 days" | "30 days", default 14 days
- **Interactions:** Tap data point to show tooltip modal with date, value, confidence range, capacity comparison

**Section 4: Quick Actions**
Vertical stack of full-width buttons (12px gap):
1. "Generate Batches Now" (Primary button, grid icon) - shows pending count badge if > 0
2. "View All Orders" (Secondary button, package icon)
3. "Search by Reference" (Secondary button, search icon)
4. "View Pending Verifications" (Secondary button, amber, user-check icon) - only visible if pending > 0

**Section 5: Recent Activity Feed**
- **Header:** "Recent Activity" with "View All" link
- **List:** Last 5 activity items, 8px gaps
- **Activity Card Design:** 
  - Light gray background, 8px border-radius, 12px padding
  - Left: 8px colored status dot (green=positive, red=issues, amber=warnings, gray=neutral)
  - Right: Message text (2 lines max, 14px medium) + timestamp (11px, light gray)
  - 3px colored left border matching status dot
- **Activity Types:** New booking, rider declined, batch generated, delivery completed/failed, capacity warning, member registered
- **Tap action:** Navigate to relevant detail screen
- **Real-time:** Polls every 30 seconds, new items slide in from top with pulse highlight

**Pull-to-Refresh:** Supported, refreshes all dashboard data

**Loading States:** Skeleton shimmer for cards and chart during initial load

**Empty States:** 
- No activity: Icon + "No recent activity" message
- Forecast unavailable: "No forecast available yet" + "Forecasts appear after 30 days of data"

---

## 4. BATCH MANAGEMENT

### 4.1 Screen: Batch Management (List)

**Navigation:** Dashboard → Manage tab → Batches sub-tab

**Top App Bar:** Back arrow, "Batch Management" title, search and filter icons

**Sub-Tab Bar:** Horizontal swipeable tabs: Batches | Members | Riders | Orders (active tab has red underline)

**Filter Bar:** Three dropdowns in a row:
- Date filter: Today (default), Tomorrow, Next 7 days, Custom date
- Hub filter: All (default), Bulacan, Makati
- Status filter: All (default), Draft, Assigned, Active, Completed

**Active filters display:** Pills below filter bar showing active filters with X to remove, "Clear filters" link if multiple

**Batch List:** Vertical scrollable list of batch cards

**Batch Card Design:**
- White background, rounded corners, shadow, 16px padding
- 4px colored left border (gray=draft, amber=assigned, red=active, teal=completed)
- **Header row:** Batch ID (16px semibold) + Hub badge (small, colored)
- **Center:** Large delivery count number (48px bold, red) + "deliveries" label
- **Rider row:** "Rider: [Name] ([Zone])" or "Not assigned" (red italic)
- **Status badge:** Pill shape, bottom area
- **VRP metrics row (if optimized):** Route icon + "[X] km, ~[Y] hrs" (12px gray)
- **Warning row (if conflicts):** Amber alert triangle + "[X] conflicts" (12px amber)
- **Special badge for MISC batches:** Amber "⚠️ Unclustered" badge top-right, subtle amber background tint

**Unclustered (MISC) Batches:**
- Amber left border, warning badge, amber background tint
- Sublabel: "Geographic outliers - manual assignment recommended"
- Always status "Draft", no suggested rider

**Floating Action Button (FAB):** Red circular button (56px), plus icon, bottom-right 16px margin, opens Generate Batches Flow

**Tap batch card:** Navigate to Batch Detail screen

**Pull-to-refresh:** Supported

---

### 4.2 Flow: Generate Batches (4 Steps)

**Entry Points:** Dashboard quick actions, Batch Management FAB, Auto-trigger at cutoff time

**Step 1: Select Date**
- Screen title: "Generate Batches"
- Date picker button (large, centered) showing selected date with calendar icon
- Info card below showing:
  - Pending bookings count for selected date
  - Current capacity (from settings or R-24)
  - Status indicator: Green "Available" / Amber "At capacity" / Red "Over capacity!"
- Warning note if date = today: "This will batch all confirmed orders for this date"
- Primary button "Continue" (enabled only if bookings > 0)
- Tertiary button "Cancel"

**Date picker modal:** Calendar grid (same as member booking form), shows pending count per date, highlights over-capacity dates in red

**Step 2: DBSCAN Processing**
- Screen title: "Generating Batches..."
- Large spinner (64px) centered
- Status message: "Clustering deliveries..."
- Subtitle: "This may take a moment"
- Progress card showing:
  - "Processing [X] orders..."
  - Current step: "Step 1/3: [Filtering/Clustering/Optimizing]"
- Sequential status messages (1-2 sec each): "Filtering orders by hub..." → "Running DBSCAN clustering..." → "Optimizing batches..." → "Finalizing..."
- No back button (non-dismissible during processing)
- Duration: ~5-6 seconds
- On success: Auto-navigate to Step 3
- On error: Error modal with "Try Again" or "Cancel"

**Step 3: Review Generated Batches**
- Screen title: "Review Batches"
- Top app bar: Back arrow, title, Edit icon
- Summary header: "Generated [X] batches" + "[Y] orders grouped"
- Map view: Google Maps container (240px height) showing all batches color-coded, numbered stop markers, cluster icons
- Toggle: "Map View" | "List View" (segmented control)
- Batch cards (expanded view):
  - Same design as main list
  - Additional: "Suggested: [Rider Name] (95% match)" row
  - "Assign Rider" dropdown (pre-filled with suggested, change allowed)
  - "Orders" expansion button (shows order list when expanded)
- Secondary button: "Edit Batches" (navigate to full batch editor)
- Primary button: "Confirm & Assign" (enabled only if all batches have assigned riders)

**Assign rider dropdown:** Shows all riders, each item displays name + coverage zone + current load, suggested rider pre-selected

**Confirmation modal:** 
- Title: "Confirm Batch Assignment"
- Lists all batch → rider assignments
- Note: "Riders will be notified immediately"
- Cancel / Confirm buttons
- On confirm: API call, riders notified, navigate to Step 4

**Step 4: Success**
- Screen title: "Batches Created"
- Large green checkmark icon (64px) on circular light green background
- Success message: "[X] batches created successfully!"
- Subtitle: "Riders have been notified"
- Summary cards: Simplified batch cards showing batch ID + assigned rider
- Primary button: "View Batches" (navigate to Batch Management with today filter)
- Tertiary button: "Back to Dashboard"
- Auto-dismiss: After 3 seconds → Navigate to Batch Management

---

### 4.3 Screen: Batch Detail & Editor

**Navigation:** Batch Management → Tap batch card

**Top App Bar:** Back arrow, Batch ID as title, Edit icon, More menu (three dots)

**More menu options:**
- Delete Batch
- Duplicate Batch (for next day)
- Export Orders (CSV)
- View on Map (full-screen)

**Scrollable Content:**

**Section 1: Route Map**
- Google Maps container (240px height), rounded corners
- Shows numbered stop markers (1-12), route polyline (red, 4px width)
- Hub marker (star icon, amber), completed stops show checkmarks instead of numbers
- Polyline: Solid if VRP-optimized, Dashed if manually edited
- Tap marker: Info window with stop #, order reference, address, recipient, preferred time, "View Order Details" button
- Tap fullscreen icon: Expands map to full-screen modal

**Section 2: Batch Meta Info**
- Delivery Date, Hub badge, Status badge

**Section 3: Assigned Rider Card**
- Rider avatar/icon (24px), name + coverage zone
- "Change Rider" dropdown button
- Change rider: Opens dropdown with all riders → Updates assignment (local state until save)

**Section 4: VRP Optimization Card**

**If VRP Optimized (Default):**
- Lock icon + "Optimized Route" label (green)
- Metrics: Distance ([X] km), Est. Time ([Y] hrs), Stops ([Z])
- Secondary button: "Edit Route"

**Edit Route Warning Modal:**
- Title: "Override Optimization?"
- Message: "Manual changes will override the optimized route. Total distance may increase. Continue?"
- Cancel / "Edit Route" buttons (amber button)
- On confirm: Enter manual edit mode

**If Manually Edited:**
- Edit icon + "Manual Route" label (amber)
- Metrics with comparison: "Distance: 52.3 km (+10.0 km vs. optimized)" in red
- Tertiary button: "Restore Optimization" with undo icon
- Primary button: "Save Changes" (enabled only if changed)

**Section 5: Deliveries List**
- Header: "Deliveries ([X])"
- Numbered stop cards (1-12), each showing:
  - Number badge (24px circle, red bg, white number) top-left
  - Reference code (monospace, copyable on long-press)
  - "From: [address]" with pin icon (truncated 1 line)
  - "To: [address]" with target icon (truncated 1 line)
  - Recipient name with user icon
  - Preferred delivery time (if specified) with clock icon
  - Item description
  - 3px colored left border (gray=default, amber=time conflict, teal=completed, red=failed)
- **Time conflict cards:** Amber left border + warning banner: "Conflict: Routed for PM but prefers AM" (amber background, alert icon)
- **Completed cards (if batch active):** Teal left border, checkmark overlay top-right, subtle teal background tint
- Tap card: Navigate to Order Detail

**In Manual Edit Mode (if "Edit Route" enabled):**
- "Re-Arrange Mode" toggle at top (ON by default when in edit mode)
- Stop cards show drag handles (grip vertical icon, left edge)
- Long-press + drag to reorder
- Real-time distance recalculation on reorder
- Warning if manual route > 20% longer: "Manual route: 52.3 km (+10.5 km vs. optimized). This may delay other deliveries."
- Map polyline changes to dashed amber
- "Save Changes" button appears, enabled when order changed

**Action Button (if not optimized yet):**
- Primary button: "Run VRP Optimization"
- Shows loading state during VRP execution
- On complete: Route updates, metrics display, map shows optimized sequence

---

### 4.4 Screen: Batch Editor (Full Edit Mode)

**Navigation:** Batch Detail → Tap Edit icon (top-right)

**Top App Bar:** X icon (close), "Edit [Batch ID]" title, Checkmark icon (save)

**Toggle:** "Re-Arrange Mode" switch (OFF by default to prevent accidental drags)

**Content:**

**Add Orders Section:**
- Button: "+ Add Orders" (secondary, full-width)
- Opens modal showing all unassigned orders for this date
- Multi-select checkboxes → Add to batch → VRP re-runs

**Deliveries List (Re-Arrange Mode):**
- Same stop cards as Batch Detail
- When Re-Arrange Mode ON:
  - Drag handles visible on left
  - Long-press to drag (prevents accidental movement)
  - Drop position shows placeholder gap
  - Card lifts with shadow during drag
- Long-press card (in re-arrange mode): Shows "Remove from Batch" button (danger, small)
- Remove action: Confirmation → Order returns to unassigned pool

**Actions Section:**

**Split Batch:**
- Secondary button
- Opens modal: Shows all orders with checkboxes, "Create New Batch" button
- Selected orders → New batch created (same hub, new ID), VRP runs on both batches

**Merge with Another:**
- Secondary button
- Opens modal: Shows all batches for same hub+date
- Select target batch → Confirmation → Orders merged, VRP re-runs

**Delete Batch:**
- Danger button (outlined, red)
- Confirmation modal:
  - Title: "Delete Batch?"
  - Message: "This will unassign all [X] orders. They will return to pending pool. Rider [Name] will be notified. This cannot be undone."
  - Cancel / "Delete Batch" buttons
- On confirm: DELETE API call, orders → "Confirmed" status, rider notified, navigate back

**Save Changes (Top-Right Checkmark):**
- Enabled only if changes made (grayed out if pristine)
- Tap: Save all changes, toast "Batch updated", exit edit mode

**Close (Top-Left X):**
- If unsaved changes: Confirmation modal "Discard changes?" Cancel / Discard
- If no changes: Direct exit

---

## 5. MEMBER MANAGEMENT

### 5.1 Screen: Member Management (List)

**Navigation:** Dashboard → Manage tab → Members sub-tab

**Top App Bar:** Back arrow, "Member Management" title, search and filter icons

**Sub-Tab Bar:** Batches | Members | Riders | Orders (Members active with underline)

**Filter Bar:** Status dropdown: All (default), Verified, Pending Verification, Suspended

**Alert Banner (Conditional):**
- Visible only if pending verification count > 0
- Amber background (#FEF3C7), amber border, rounded corners
- Alert icon (amber), text: "[X] pending verifications" + subtitle "New member registrations awaiting your review"
- Secondary button: "Review Now" → Filters list to Pending Verification

**Member List:** Vertical scrollable cards

**Member Card Design:**
- White background, rounded corners, shadow, 12px padding
- 3px colored left border (teal=verified, amber=pending, red=suspended)
- **Left:** Avatar (40px circle, initials on colored background)
- **Right content:**
  - Name (16px semibold)
  - Phone with icon (13px, gray)
  - Email with icon (13px, gray)
  - Booking count: "[X] bookings" (12px, gray) - hidden if pending
  - Last activity: "Last booking: [date]" or "Registered: [X] ago" (11px, light gray)
  - Status badge bottom-right: Pill shape, colored (Verified=teal, Pending=amber, Suspended=red)
- Tap card: Navigate to Member Detail

**Search (Top-Right Icon):**
- Tap: Opens full-screen search overlay
- Search field with placeholder: "Search by name, phone, or email"
- Real-time results after 2+ characters
- Shows matching members as filtered list

**Pull-to-refresh:** Supported

---

### 5.2 Screen: Member Detail

**Navigation:** Member Management → Tap member card

**Top App Bar:** Back arrow, member name as title, More menu

**More menu options:**
- Edit Member Info
- Suspend Account (if verified) / Activate Account (if suspended)
- Delete Member (with confirmation)
- View Booking History
- Export Member Data

**Tabs (Horizontal):** Info | Bookings | Notes (Info active by default)

**Info Tab Content:**

**Profile Section:**
- Large avatar (80px circle) centered
- Name (20px semibold)
- Status badge + "Member since [date]" (gray text)

**Contact Information Card:**
- White card, rounded corners, padding
- Phone with icon
- Email with icon
- DCPH ID photo status with icon

**Verification Status Card:**
- If verified: Green checkmark icon, "DCPH Member", "Verified: [date]", "By: Admin"
- If pending: Amber clock icon, "Awaiting Verification", "Registered: [X] ago", DCPH ID photo preview with "View ID" button or invite-code fast-track badge when applicable

**Saved Addresses (Collapsible):**
- Section header: "Saved Addresses ([X])"
- Shows first 2 addresses as cards:
  - Home/Shop icon + label
  - Address text
  - "View on Map" link
- "View All Addresses" link if > 2

**Activity Summary Card:**
- Total Bookings: [X]
- Active Orders: [X]
- Completed: [X]
- Cancelled: [X]
- Last Booking: [date]

**Actions Section:**
- Secondary button: "View All Bookings" (navigate to Bookings tab)
- Danger button (if verified): "Suspend Account"

**Pending Verification Specific (Replaces Verification Status Card):**

**Verification Card:**
- Amber clock icon, "Awaiting Verification"
- Registered timestamp
- DCPH ID photo preview with "View ID" button when a photo was uploaded
- Invite-code fast-track badge if the registration used an admin invite code instead of a photo
- DCPH Membership Check: Two checkboxes (unchecked by default)
  - "Member found in group"
  - "Verification matches registration details"
- Verification Notes: Textarea (optional, 500 chars max, placeholder: "Add verification notes")
- Primary button: "Approve Member" (full-width)
- Danger button: "Reject Registration" (full-width, outlined)

**Approve Action:**
- Confirmation modal: "Approve [Name] as verified member? They will receive a notification and can start booking."
- Cancel / Approve buttons
- On approve: API call, status → Verified, email+push sent, toast "Member approved", navigate back

**Reject Action:**
- Confirmation modal: "Reject Registration? This will permanently delete this registration. The user will NOT be notified. This cannot be undone."
- Optional textarea: "Reason for rejection (optional, for your records)"
- Cancel / Reject buttons
- On reject: DELETE API call, no notification sent, toast "Registration rejected", navigate back

---

**Bookings Tab:**
- Filter dropdown: All Statuses (default), or individual status
- List of order cards (simplified):
  - Reference code (monospace)
  - Date
  - Route: "[From] → [To]"
  - Status badge
- Tap: Navigate to Order Detail
- Pagination: "Load More" button at bottom

**Notes Tab:**
- Admin Notes section:
  - Editable textarea (1000 char max)
  - Placeholder: "Add notes about this member (payment preferences, special instructions, etc.)"
  - Primary button: "Save Notes" (enabled only if changed)
  - Auto-save: No, must tap Save
- Activity Log section (read-only):
  - Chronological list of system events:
    - "Account verified - [date] by Admin"
    - "Registration submitted - [date]"
  - Light gray background cards

---

## 6. RIDER MANAGEMENT

### 6.1 Screen: Rider Management (List)

**Navigation:** Dashboard → Manage tab → Riders sub-tab

**Top App Bar:** Back arrow, "Rider Management" title, search and filter icons

**Sub-Tab Bar:** Batches | Members | Riders | Orders (Riders active)

**Filter Bar:** Status dropdown: All (default), Available, On Route, Offline

**Rider List:** Vertical scrollable cards

**Rider Card Design:**
- White background, rounded corners, shadow, 12px padding
- 3px colored left border (teal=on route, gray=available, amber=offline)
- **Left:** Truck icon in colored circle (40px)
- **Right content:**
  - Name (16px semibold)
  - Coverage zones (13px, gray, comma-separated)
  - Phone with icon (12px, gray)
  - Status indicator: 8px colored dot + text (14px medium) + delivery count if on route
    - Green dot: "On Route ([X] deliveries)"
    - Gray dot: "Available"
    - Amber dot: "Offline"
  - Current batch (if on route): "Current: [Batch ID]" (12px gray, tappable)
  - Daily stats: "Completed today: [X]" (11px, light gray)
- Tap card: Navigate to Rider Detail

**Pull-to-refresh:** Supported

---

### 6.2 Screen: Rider Detail

**Navigation:** Rider Management → Tap rider card

**Top App Bar:** Back arrow, rider name as title, Edit icon, More menu

**More menu options:**
- Edit Rider Info
- Edit Coverage Zone
- Deactivate Rider (if active) / Activate Rider (if inactive)
- Remove Rider (with confirmation)
- View Performance (placeholder for future, not in v1)

**Scrollable Content:**

**Profile Section:**
- Large avatar (80px, truck icon on colored bg) centered
- Name (20px semibold)
- Status badge (Active/Inactive)
- "Member since: [date]" (gray text)

**Contact Information Card:**
- Phone with icon
- Email with icon

**Coverage Zone Card:**
- List of areas with checkboxes (disabled, view-only)
- Shows checked areas: e.g., "☑ North Quezon City", "☑ Bulacan"
- Secondary button: "Edit Zones"

**Current Status Card:**
- Status indicator (colored dot + text)
- If on route:
  - "Active Batch: [Batch ID]" (tappable)
  - "[X] deliveries remaining"
  - "[Y] completed today"
  - "View Batch" button
- If available:
  - "Last delivery: [date]"

**Activity Summary Card (Last 7 days):**
- Total Deliveries: [X]
- Completed: [X]
- Failed: [X]
- Avg. POD time: [X] min

**Actions Section:**
- Secondary button: "View Delivery History"
- Danger button (if active): "Deactivate Rider"

---

### 6.3 Screen: Edit Coverage Zone

**Navigation:** Rider Detail → Tap "Edit Zones" button

**Top App Bar:** Back arrow, "Edit Coverage Zone" title, Checkmark icon (save)

**Instruction Text:** "Select coverage areas for [Rider Name]:"

**Checkboxes Organized by Region:**

**NCR - North Section:**
- ☑/☐ North Quezon City
- ☑/☐ Caloocan
- ☑/☐ Valenzuela
- ☑/☐ Malabon

**NCR - South Section:**
- ☑/☐ Makati
- ☑/☐ Taguig
- ☑/☐ Parañaque
- ☑/☐ Las Piñas

**NCR - East Section:**
- ☑/☐ Marikina
- ☑/☐ Pasig

**Bulacan Section:**
- ☑/☐ Malolos
- ☑/☐ San Jose del Monte
- ☑/☐ Meycauayan

**Laguna Section:**
- ☑/☐ Calamba
- ☑/☐ Santa Rosa
- ☑/☐ Biñan

**(Continue with Pampanga, Rizal, Cavite as needed)**

**Checkbox Design:**
- 20px size, unchecked: gray border, checked: red background with white checkmark
- Label: 14px regular, black text
- 12px spacing between items

**Info Banner (Bottom):**
- Amber background, amber border
- Alert icon + "Note: Zones can overlap with other riders"

**Save Action (Top-Right Checkmark):**
- Validation: At least 1 zone must be selected
- On save: API call, toast "Coverage zones updated", navigate back

---

## 7. ORDER MANAGEMENT

### 7.1 Screen: Order Management (List)

**Navigation:** Dashboard → Manage tab → Orders sub-tab

**Top App Bar:** Back arrow, "Order Management" title, search and filter icons, More menu

**More menu:** Export to CSV (generates CSV with all filtered orders, direct download)

**Sub-Tab Bar:** Batches | Members | Riders | Orders (Orders active)

**Filter Bar:** Two dropdowns side-by-side:
- Status: All (default), Active (grouped), Completed (grouped), Failed (grouped)
- Date: All (default), Today, Tomorrow, This Week, Custom Range

**Order List:** Vertical scrollable cards

**Order Card Design:**
- White background, rounded corners, shadow, 12px padding
- 3px colored left border (status color)
- Reference code (monospace, 14px) top-left
- Sender → Recipient (13px) below reference
- Route: "[From city] → [To city]" (13px, gray)
- Date (12px, gray)
- Status badge bottom-right
- Tap: Navigate to Order Detail

**Search (Top-Right Icon):**
- Full-screen search overlay
- Placeholder: "Search by reference, sender, recipient, or address"
- Real-time results after 2+ characters

**Pull-to-refresh:** Supported

---

### 7.2 Screen: Order Detail (Admin View)

**Navigation:** Order Management → Tap order card

**Top App Bar:** Back arrow, reference code as title, More menu

**More menu options:**
- Copy Reference Code
- View on Map
- Export Order Details
- Delete Order (with confirmation, only if not delivered)

**Scrollable Content:**

**Order Information Card:**
- Reference code (large, monospace) with Copy button
- Date, Status badge, Batch ID (tappable), Rider name (tappable)

**Sender (Member) Card:**
- Name, phone, email
- "View Profile" button → Navigate to Member Detail

**Recipient (Buyer) Card:**
- Name, phone

**Addresses Card:**
- Pickup: Pin icon + address + "View on Map" link
- Dropoff: Target icon + address + "View on Map" link

**Item Description Card:**
- Simple text display of item description

**Time Preferences Card:**
- Pickup: [Morning/Afternoon/Evening/No preference]
- Delivery: [Morning/Afternoon/Evening/No preference]

**Status History Card:**
- Vertical timeline showing all 13 statuses
- Completed statuses: Green checkmark icon + status name + timestamp
- Current status: Highlighted with arrow icon
- Upcoming statuses: Grayed out

**Proof of Delivery Card (If status = Delivered):**
- POD photo (tappable to enlarge)
- Delivered timestamp
- By: Rider name
- Remarks: "[Text]"
- Received by: [Name]
- Metadata section:
  - GPS coordinates
  - Device ID
  - "View on Map" link

**Actions Section:**
- "View Batch" button (if batched)
- "Contact Rider" button (opens phone dialer)
- "Reassign to Batch" button (if not delivered, opens batch selection modal)

---

## 8. SETTINGS

### 8.1 Screen: Settings (Main)

**Navigation:** Dashboard → Settings tab (bottom nav)

**Top App Bar:** "Settings" title centered

**Scrollable Content (Organized by Sections):**

**Batch Configuration Section:**
- **Cutoff Time:** Shows current time (e.g., "8:00 PM"), chevron right → Navigates to Cutoff Time screen
- **Manual Capacity Override:** Chevron right → Navigates to Capacity Override screen

**Business Configuration Section:**
- **Delivery Fee:** Shows current fee (e.g., "₱100 per delivery"), chevron right → Editable screen
- **Business Hours:** Shows current hours (e.g., "8:00 AM - 8:00 PM"), chevron right → Editable screen

**Notifications Section:**
- **Email Preferences:** Chevron right → Email notification toggles
- **Push Preferences:** Chevron right → Push notification toggles

**Data & Export Section:**
- **Export All Data:** Chevron right → Export options screen

**Account Section:**
- **Change Password:** Chevron right → Password change form
- **Logout:** Danger button (full-width, outlined red)

**Each setting item:** White card, 12px padding, border-bottom separator, 48px min height, tap area

---

### 8.2 Screen: Cutoff Time Configuration

**Navigation:** Settings → Cutoff Time

**Top App Bar:** Back arrow, "Cutoff Time" title, Checkmark icon (save)

**Info Text:** "Batches are automatically generated at this time each day."

**Current Cutoff Time Display:**
- Large centered display: "8:00 PM"
- iOS-style time picker wheel (mobile) or Time dropdown (web)
- Range: 12:00 AM - 11:59 PM, 15-minute increments, 12-hour format with AM/PM

**Tip Banner:**
- Light blue background, info icon
- "Recommended: 8:00 PM (end of business day)"

**Primary Button:** "Save Changes" (full-width)

**Save Action:** API call, toast "Cutoff time updated", navigate back

---

### 8.3 Screen: Manual Capacity Override

**Navigation:** Settings → Manual Capacity Override

**Top App Bar:** Back arrow, "Capacity Override" title

**Info Text:** "Set daily booking limits for specific dates."

**AI Forecast Status Badge:**
- Shows current phase: "Phase 1: Rule-based" / "Phase 2: Blended" / "Phase 3: Full AI"
- Colored badge (gray/amber/teal)

**Override for Date Section:**
- Date picker button showing selected date
- Info card below showing:
  - AI Forecast: [X] deliveries
  - Current Capacity: [Y]
  - Warning if forecast > capacity: "Exceeds capacity by [Z]"

**Manual Override Input:**
- Number input field (large, centered)
- Label: "Manual Override"
- Placeholder: Current capacity value

**Primary Button:** "Apply Override"

**Active Overrides Section:**
- Header: "Active Overrides ([X])"
- List of override cards:
  - Date + Manual value + (AI forecast value)
  - "Remove" button (danger, small)
- Each override shown as: "Mar 22: 25 (AI: 28)" with Remove button

---

### 8.4 Screen: Notification Preferences (Email/Push)

**Navigation:** Settings → Email Preferences (or Push Preferences)

**Top App Bar:** Back arrow, "Email Notifications" title

**Toggle List (Vertical):**

Each item:
- Event name (left): e.g., "New Bookings"
- Toggle switch (right): ON (teal) / OFF (gray)

**Event Types:**
- New Bookings
- Rider Declined
- Batch Generated
- Delivery Completed
- Failed Delivery
- Member Registered
- Capacity Warning
- System Alerts

**Primary Button (Bottom):** "Save Preferences"

**Save Action:** API call, toast "Preferences saved", navigate back

---

## 9. NOTIFICATIONS CENTER

### 9.1 Screen: Notifications (List)

**Navigation:** Dashboard → Notifications tab (bottom nav)

**Top App Bar:** "Notifications" title, "Clear All" link (right, only if notifications exist)

**Scrollable Content:**

**Date Section Headers:** "Today", "Yesterday", "This Week", "Earlier" (as needed)

**Notification Cards:**
- Light gray background, 8px border-radius, 12px padding
- 3px colored left border (green/red/amber/gray based on notification type)
- **Left:** 8px colored status dot matching border
- **Right content:**
  - Message text (14px medium, 2 lines max with ellipsis)
  - Timestamp (11px, light gray)
- **Unread indicator:** 8px red dot top-right corner
- **Read state:** No dot, normal background
- Tap: Navigate to relevant screen (Order Detail, Batch Detail, Member Detail, etc.)

**Notification Types (with dot colors):**
- New booking: Green
- Rider declined: Red
- Batch generated: Gray
- Delivery completed: Green
- Failed delivery: Red
- Capacity warning: Amber
- Member registered: Amber

**Swipe Left Action:**
- Swipe left on card: Red delete button appears (64px width)
- Tap delete: Card slides out left, removed from list

**Clear All Action:**
- Confirmation modal: "Clear all notifications? This cannot be undone."
- Cancel / Clear All buttons
- On confirm: All notifications removed

**Empty State:**
- Bell icon (64px, light gray) centered
- "No notifications"
- "You're all caught up!"

**Pull-to-refresh:** Supported (checks for new notifications)

---

## 10. GLOBAL NAVIGATION

### 10.1 Bottom Navigation (Mobile)

**4 Tabs (56px height, white background, top border):**

1. **Dashboard:** Home icon (24px), "Dashboard" label (11px), no badge
2. **Manage:** Grid icon (24px), "Manage" label (11px), badge shows pending verification count (if > 0)
3. **Notifications:** Bell icon (24px), "Notifications" label (11px), badge shows unread count
4. **Settings:** Settings icon (24px), "Settings" label (11px), no badge

**Active State:** Red underline (3px) at top of tab, red icon and label text
**Inactive State:** Gray icon and label text

**Tap Transition:** Smooth cross-fade between screens (200ms)

---

### 10.2 Manage Sub-Tabs (Horizontal Swipe)

**4 Sub-Tabs (48px height, swipeable):**
- Batches | Members | Riders | Orders

**Active:** Red underline (3px), red text (semibold)
**Inactive:** Gray text (regular)

**Swipe Gesture:** Horizontal swipe left/right to switch tabs
**Tap:** Direct switch to tab

---

### 10.3 Global Search

**Trigger:** Search icon (top-right of all Manage screens)

**Search Overlay (Full-Screen Modal):**
- Top: Large search input field (auto-focus on open)
- Placeholder: "Search orders, members, riders..."
- Close button (X) top-right

**Recent Searches (If Any):**
- Shows last 5 searches
- Tap to re-execute search
- "Clear History" link

**Search Results (Live, As User Types):**
- Minimum 2 characters to trigger
- Debounce: 300ms
- Tabbed results: Orders | Members | Riders
- Each tab shows matching results as simplified cards
- Tap result: Navigate to detail screen, close search overlay

**Search Algorithm:**
- Searches: Order references, member names/emails/phones, rider names, addresses (pickup/dropoff)
- Case-insensitive
- Partial match supported

---

## 11. ADMIN SCREEN STATES

### 11.1 Loading States
**Applied To:** Dashboard cards, forecast chart, all lists, batch generation Step 2
**Visual:** Skeleton shimmer animation (gray placeholders pulsing)
**Duration:** 1-3 seconds typical

### 11.2 Empty States
**Applied To:** All lists when no data
**Visual:** Icon (48-64px, light gray) + message text + optional CTA button
**Examples:**
- No batches: Grid icon + "No batches for selected date"
- No members: User icon + "No members yet"
- No notifications: Bell icon + "No notifications" + "You're all caught up!"

### 11.3 Error States
**Applied To:** Failed API calls, network errors
**Visual:** 
- Minor errors: Toast notification (red banner, 3s auto-dismiss)
- Critical errors: Error modal with "Retry" button
- List errors: Error icon + message + "Tap to retry"

---

## 12. KEY ADMIN WORKFLOWS

### 12.1 Daily Morning Check
1. Open app → Dashboard loads with summary cards
2. Review pending bookings, active batches, rider availability
3. Check demand forecast for capacity planning
4. Verify any pending member registrations (if alert visible)
5. Review recent activity feed for issues

### 12.2 Evening Batch Generation (8 PM Cutoff)
1. Navigate to Batch Management
2. Tap "Generate Batches" FAB
3. Select tomorrow's date
4. Review pending count vs. capacity
5. Continue → DBSCAN runs (5-6 sec)
6. Review generated batches on map
7. Adjust rider assignments if needed
8. Handle unclustered (MISC) batches manually
9. Confirm & Assign → Riders notified

### 12.3 Handling Rider Decline
1. Receive push notification: "Rider 3 declined insertion"
2. Tap notification → Order Detail screen
3. Review order info
4. Choose action: Reassign to another batch, queue for next day, or contact rider
5. Execute action

---

