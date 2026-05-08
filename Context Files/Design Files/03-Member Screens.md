# RENIER EXPRESS - MEMBER SCREENS
**Version:** 1.0  
**User Role:** Member  
**Platform Access:** Mobile App

> Current implementation override (May 7, 2026)
>
> Use the codebase as the source of truth. The current app does not implement a buyer/public-web tracking flow.
>
> Important corrections for this file:
> - members are the only customer-facing app role in the current product; buyer/public tracking assumptions are obsolete
> - the app is mobile-only in the current implementation baseline
> - booking-date availability is currently based on `GET /ai/capacity/:date` and a rule-based daily capacity limit, not on Prophet forecast gating
> - the current member booking detail screen shows status history, POD details, and latest rider GPS while `out_for_delivery`, but it does not currently surface an ETA card from `/ai/eta/:orderId`
> - public tracking links and buyer-sharing flows described later in older prototype sections should be treated as legacy design only
> - unless a screen behavior can be traced to the current codebase, treat detailed control-level copy below as prototype design material rather than shipped UI behavior

---

## TABLE OF CONTENTS
1. [Member Overview](#1-member-overview)
2. [Registration Flow](#2-registration-flow)
3. [Login & Authentication](#3-login--authentication)
4. [Home / Booking Hub](#4-home--booking-hub)
5. [Booking Flow](#5-booking-flow)
6. [Order Tracking](#6-order-tracking)
7. [Order History](#7-order-history)
8. [Profile & Settings](#8-profile--settings)
9. [Saved Addresses](#9-saved-addresses)
10. [Notifications](#10-notifications)
11. [Navigation](#11-navigation)

---

## 1. MEMBER OVERVIEW

### 1.1 User Profile
**Definition:** Verified DCPH community members who can book deliveries and track their own orders  
**Primary Device:** Mobile (smartphone)  
**Secondary Device:** None in the current codebase

### 1.2 Core Activities
**Primary:** Book deliveries for diecast items to other DCPH members, track active orders, manage saved addresses  
**Secondary:** View order history, update profile, manage preferences

### 1.3 Access Requirements
**Pre-Verification:** Can register but cannot book until admin verifies DCPH membership  
**Post-Verification:** Full access to booking, tracking, history, profile

### 1.4 Restrictions
- Recipient information is stored on the order, but the current implemented product does not expose a buyer/public tracking role
- Cannot book past 14 days in advance
- Cannot book on dates at capacity based on the current rule-based capacity endpoint
- Must provide a DCPH ID photo during registration, or an admin invite code if no photo is available

---

## 2. REGISTRATION FLOW

### 2.1 Screen: Welcome / Registration Start

**Purpose:** First-time user entry point

**Layout:**
- **Top:** Renier Express logo (large, centered), tagline "DCPH Community Deliveries"
- **Center:** Welcome message: "Join the trusted delivery service for DCPH collectors"
- **Features list (icon + text):**
  - Checkmark icon + "Flat ₱100 rate anywhere"
  - Checkmark icon + "Scheduled batch deliveries"
  - Checkmark icon + "Track every order"
  - Checkmark icon + "DCPH community verified"
- **Bottom:** Primary button "Create Account", tertiary button "Login" (for existing users)

**Tap "Create Account":** Navigate to Registration Form

---

### 2.2 Screen: Registration Form

**Top App Bar:** Back arrow, "Create Account" title

**Form Fields (Vertical, scrollable):**

**DCPH Verification Section:**
- Info banner (light blue background, info icon):
  - "Upload your DCPH ID photo first"
  - "If you do not have a photo, use an admin invite code instead"
1. **DCPH ID Photo:** File/image picker, primary verification method
   - Helper text: "Your DCPH ID photo will be reviewed before booking access goes live"
2. **Invite Code:** Text input, optional fallback only when no DCPH ID photo is available
   - Placeholder: "Ab3dE6fGh1"
   - Validation: Must be a valid 10-character invite code with uppercase, lowercase, and numbers

**Personal Information Section:**
3. **Full Name:** Text input, required, placeholder "Juan Dela Cruz"
4. **Email:** Email input, required, email keyboard, validation for format + uniqueness
5. **Phone Number:** Phone input, required, +63 or 09 mobile number, validation for Philippine format + uniqueness
6. **Password:** Password input, required, min 8 characters, must include uppercase, lowercase, number, and special character, show/hide toggle
7. **Confirm Password:** Password input, required, must match password field

**Terms & Privacy:**
- Checkbox: "I agree to the Terms of Service and Privacy Policy" (required)
- Links: "Terms of Service" and "Privacy Policy" (tappable, open modals)

**Primary Button:** "Register" (full-width, bottom)

**Validation Rules:**
- DCPH ID photo or invite code required
- Email format + unique check (real-time on blur)
- Phone format (09XXXXXXXXX or +639XXXXXXXXX) + unique check
- Password min 8 chars, uppercase, lowercase, number, special character, and must match confirm
- Terms checkbox must be checked

**Field Error States:**
- Red border on invalid fields
- Error message below field in red text (12px)

**Submit Action:**
1. Client-side validation → Show errors if any
2. If valid: Show loading spinner on button + "Registering..."
3. POST /api/members/register
4. **On success:** Navigate to Registration Success screen
5. **On error:** Show error banner above button (red bg, white text, alert icon)
   - "Email already registered" or "Phone already registered" or "Network error"

---

### 2.3 Screen: Registration Success (Pending Verification)

**Layout:**
- **Top:** Large amber clock icon (64px) on light amber circular background
- **Title:** "Registration Submitted!" (Plus Jakarta Sans SemiBold, 24px)
- **Message:** "Your account is pending verification. We'll review your DCPH membership and notify you once an admin updates your status."
- **Info Card (white, bordered):**
  - "What happens next:"
  - Numbered list (left-aligned):
    1. "Admin reviews your DCPH verification"
    2. "Confirms DCPH membership"
    3. "You receive approval notification"
    4. "You can start booking deliveries"
- **Email Display:** Shows registered email with mail icon
- **Phone Display:** Shows registered phone with phone icon
- **Tertiary Button:** "Back to Home" (navigate to public landing or close app)

**Auto-Logout:** User is NOT logged in at this stage (must wait for verification + approval)

---

## 3. LOGIN & AUTHENTICATION

### 3.1 Screen: Member Login

**Purpose:** Verified member authentication

**Layout:**
- **Top:** Renier Express logo, "Member Login" subtitle
- **Center:** 
  - Email input field with envelope icon
  - Password input with show/hide toggle
- **Below inputs:** "Forgot Password?" link (right-aligned)
- **Bottom:** Primary button "Login" with arrow icon
- **Footer:** "Don't have an account? Register" link

**Field Specifications:**
- **Email:** Type=email, autocomplete enabled
- **Password:** Type=password, toggleable, autocomplete enabled

**Validation:**
- Email required + format check
- Password required
- Error display: Red border + error banner below button

**Error Messages:**
- Invalid credentials: "Invalid email or password"
- Account pending: "Your account is pending verification. Please wait for admin approval."
- Account suspended: "Your account has been suspended. Please contact support."
- Network error: "Connection failed. Please check your internet."

**States:**
- **Loading:** Button shows spinner + "Logging in...", fields disabled
- **Success:** Toast "Login successful" → Navigate to Home screen

**Forgot Password Flow:**
- Tap "Forgot Password?" → Navigate to Password Reset screen
- Email input → Send reset link → Confirmation screen

---

## 4. HOME / BOOKING HUB

### 4.1 Screen: Home (Dashboard)

**Navigation:** Default landing after login

**Top App Bar:** 
- Renier Express logo (left), notification bell icon with badge (right)

**Scrollable Content:**

**Section 1: Greeting Header**
- Time-based greeting: "Good [morning/afternoon/evening], [First Name]" (Plus Jakarta Sans SemiBold, 20px)
- Subtitle: "What would you like to send today?" (Be Vietnam Pro Regular, 14px, gray)

**Section 2: Quick Actions Card**
- Large prominent card (primary red gradient background, white text)
- Icon: Package box (48px white)
- Title: "Book a Delivery" (24px bold)
- Subtitle: "Send your collectibles anywhere in Metro Manila & beyond"
- Tap: Navigate to Booking Form

**Section 3: Active Orders (Conditional - Only if user has active orders)**
- Header: "Active Orders ([X])" with "View All" link
- Horizontal scrollable cards (swipe left/right)
- Each card shows:
  - Reference code (monospace, 14px)
  - Recipient name
  - Status badge
  - "Track" button
  - Estimated delivery (if available from R-25)
- Tap card: Navigate to Order Tracking screen
- Max 3 cards shown, "View All" for more

**Section 4: Recent Orders (Shows last 3 completed/cancelled)**
- Header: "Recent Orders" with "View All" link
- Vertical list (max 3 cards)
- Simplified order cards:
  - Reference code
  - Recipient name
  - Date
  - Status badge (Delivered/Cancelled)
- Tap: Navigate to Order Detail (read-only view)

**Section 5: Saved Addresses Quick Access**
- Header: "Saved Addresses" with "+ Add New" link
- Horizontal scrollable address cards
- Each card:
  - Home/Work/Custom icon
  - Label (e.g., "Home")
  - Truncated address (1 line)
- Tap: Opens address detail modal with "Use for Booking" button

**Section 6: Help & Support**
- Small card with question mark icon
- "Need Help?" header
- Links:
  - "Contact Support"
  - "Delivery Guidelines"
  - "FAQs"

**Bottom Navigation:** Visible on Home screen (Home | Orders | Profile | Notifications)

**Pull-to-Refresh:** Supported (refreshes active orders)

**Empty States:**
- No active orders: Section 3 not shown
- No recent orders: Section 4 shows "No orders yet. Book your first delivery!" with illustration

---

## 5. BOOKING FLOW

### 5.1 Screen: Booking Form (Step 1: Delivery Details)

**Navigation:** Home → Tap "Book a Delivery"

**Top App Bar:** Back arrow, "New Booking" title, Steps indicator "1 of 3"

**Progress Indicator:** 3 dots (filled red = current, gray = upcoming): ● ○ ○

**Form Sections (Scrollable):**

**Pickup Information:**
- Section header: "Pickup Details"
- **Pickup Address:** 
  - Large button/field showing saved address or "Select Pickup Address"
  - Tap: Opens address selector modal (lists saved addresses + "Add New" option)
  - If "Add New": Opens Google Maps autocomplete search
  - Shows selected address with pin icon, "Change" link
- **Pickup Contact (Auto-filled):**
  - Member's name (read-only, gray background)
  - Member's phone (read-only)
  - Helper text: "This is your registered contact info"
- **Pickup Time Preference:**
  - Radio buttons: Morning (8am-12pm) | Afternoon (12pm-5pm) | Evening (5pm-8pm) | No Preference
  - Default: No Preference

**Delivery Information:**
- Section header: "Delivery Details"
- **Recipient Name:**
  - Text input, required
  - Placeholder: "Recipient's full name"
  - Helper text: "Enter the recipient's real name. `recipientId` is optional and only applies if the recipient is also a registered member."
- **Recipient Phone:**
  - Phone input, required, +63 prefix
  - 10-digit validation
- **Delivery Address:**
  - Same as pickup: Button/field showing saved address or "Select Delivery Address"
  - Tap: Address selector → Saved addresses + Google Maps autocomplete
  - Validation: Must be within coverage area (NCR, Bulacan, Pampanga, Laguna, Rizal, Cavite)
  - If outside coverage: Error message "Address outside service area"
- **Delivery Time Preference:**
  - Radio buttons: Morning | Afternoon | Evening | No Preference
  - Default: No Preference

**Item Information:**
- Section header: "What are you sending?"
- **Item Description:**
  - Textarea, required, max 200 characters
  - Placeholder: "e.g., Hot Wheels 1:64 cars (x5), Tomica diecast (x3)"
  - Character counter below (gray, 11px)
  - Helper text: "Describe your collectibles clearly"

**Primary Button:** "Continue" (full-width, bottom, enabled only when all required fields valid)

**Field Validation:**
- Real-time validation on blur
- Red border + error message for invalid fields
- "Continue" button disabled if form incomplete/invalid

**Google Maps Address Autocomplete Modal:**
- Full-screen modal
- Search input at top: "Search for address"
- Google Places Autocomplete results list
- Tap result: Fills address, shows map preview with pin
- "Confirm Address" button
- Address components parsed: street, city, province, postal code

**Coverage Area Validation:**
- On address confirm: Check province/city against allowed list
- If invalid: Error toast "This address is outside our service area. We currently serve NCR, Bulacan, Pampanga, Laguna, Rizal, and Cavite."

---

### 5.2 Screen: Booking Form (Step 2: Select Date & Review)

**Navigation:** Step 1 → Tap "Continue"

**Top App Bar:** Back arrow, "New Booking" title, Steps indicator "2 of 3"

**Progress Indicator:** ● ● ○

**Content:**

**Section 1: Select Delivery Date**
- Header: "When should we deliver?"
- Info text: "We process deliveries in daily batches"

**Date Picker:**
- Large calendar grid (current month view)
- **Date Display Rules:**
  - **Today:** Grayed out, strikethrough, tooltip "Cutoff time passed (8:00 PM)"
  - **Tomorrow:** Available if before cutoff, shows capacity badge
  - **Next 14 days:** Available dates (not grayed)
  - **Past dates:** Grayed out, disabled
  - **At capacity dates:** Amber badge "At Capacity", disabled
  - **Over capacity dates:** Red badge "Full", disabled
  - **Available dates:** Green dot indicator, no badge
- **Capacity Tooltips (on tap date):**
  - Shows modal: "March 25, 2026" + "Available: 12 slots" or "At Capacity" or "Full"
  - R-24 forecast reference: "Based on AI forecast"
- Selected date: Highlighted with red border + filled background

**Capacity Legend (Below Calendar):**
- Small icons row:
  - Green dot: "Available"
  - Amber dot: "At Capacity"
  - Red dot: "Full"
  - Gray: "Unavailable"

**Section 2: Booking Summary Card**
- White card, border, padding
- Header: "Review Your Booking"
- **Pickup:**
  - Pin icon + truncated address (1 line)
  - Time preference badge
- **Arrow icon (→)**
- **Delivery:**
  - Target icon + truncated address
  - Time preference badge
- **Recipient:** Name + phone
- **Item:** Description (truncated, 2 lines max)
- **Delivery Fee:** Large text "₱100" + helper text "Flat rate"
- **Edit button (secondary, small):** Returns to Step 1

**Primary Button:** "Continue to Confirmation" (full-width, enabled only if date selected)

**Date Selection Logic:**
- On date tap:
  - If available: Highlight, enable Continue button
  - If at/over capacity: Show toast "This date is at capacity. Please select another date."
  - If today after cutoff: Show toast "Cutoff time has passed. Please book for tomorrow or later."

---

### 5.3 Screen: Booking Form (Step 3: Confirmation)

**Navigation:** Step 2 → Tap "Continue to Confirmation"

**Top App Bar:** Back arrow, "Confirm Booking" title, Steps indicator "3 of 3"

**Progress Indicator:** ● ● ●

**Content:**

**Confirmation Review Modal (Center-Aligned):**
- Large package icon (64px, red) on light red circular background
- Title: "Confirm Your Booking" (Plus Jakarta Sans SemiBold, 20px)

**Full Booking Details Card:**
- White card with sections separated by light gray dividers

**Pickup Section:**
- "Pickup" header (semibold)
- Address (full, multi-line)
- Time preference badge
- Your contact info (name + phone, gray text)

**Delivery Section:**
- "Delivery" header (semibold)
- Address (full, multi-line)
- Time preference badge
- Recipient info (name + phone)

**Item Section:**
- "Item" header (semibold)
- Full description

**Delivery Date:**
- Calendar icon + formatted date (e.g., "Friday, March 25, 2026")

**Delivery Fee:**
- Large red text "₱100" + "Flat rate"

**Important Notes Box (Light amber background, bordered):**
- Alert icon (amber)
- Bullet points:
  - "Delivery happens in batches (multiple stops per route)"
  - "Exact delivery time will be confirmed when rider starts route"
  - "You'll receive in-app notifications, with push when device-token and FCM setup are active"
  - "Reference code will be sent after booking"

**Action Buttons:**
- **Secondary Button:** "Edit Details" (returns to Step 1, preserves data)
- **Primary Button:** "Confirm Booking" (full-width, large)

**Confirm Booking Action:**
1. Show loading state: Button spinner + "Confirming..."
2. POST /api/bookings
3. **On success:** Navigate to Booking Success screen
4. **On error:** Show error modal with retry option

---

### 5.4 Screen: Booking Success

**Layout:**
- **Top:** Large green checkmark icon (64px) on light green circular background
- **Title:** "Booking Confirmed!" (Plus Jakarta Sans SemiBold, 24px)
- **Message:** "Your delivery has been booked successfully."

**Reference Code Card:**
- Large white card, prominent
- Label: "Your Reference Code"
- Code display: Large monospace font (28px), e.g., "REN20260325001"
- Copy button (icon) next to code
- Helper text: "Save this code to track your delivery"

**Next Steps Card:**
- White bordered card
- Header: "What happens next:"
- Numbered list:
  1. "We'll batch your delivery with others in the same area"
  2. "A rider will be assigned (usually by 8:00 PM)"
  3. "You'll receive pickup confirmation on delivery day"
  4. "Track your delivery in real-time"

**Delivery Summary:**
- Small gray card
- Delivery date with calendar icon
- Recipient name
- Delivery fee: ₱100

**Action Buttons:**
- **Primary Button:** "Track This Order" → Navigate to Order Tracking (with this reference)
- **Secondary Button:** "Book Another" → Navigate to Booking Form (Step 1, fresh form)
- **Tertiary Button:** "Back to Home"

**Notification Sent (Background):**
- Email sent: Subject "Booking Confirmed - [Reference Code]", full details
- Push notification: "Booking confirmed! Reference: [Code]"

---

## 6. ORDER TRACKING

### 6.1 Screen: Order Tracking (Active Order)

**Navigation:** Home → Active Orders card → Tap order, OR Order History → Tap active order, OR Booking Success → "Track This Order"

**Top App Bar:** Back arrow, reference code as title, More menu

**More Menu Options:**
- Copy Reference Code
- Cancel Order (only if status ≤ Batched)
- Report Issue

> Current implementation note
>
> The current product does not generate a buyer/public tracking link from the member order detail flow.

**Scrollable Content:**

**Section 1: Status Stepper (Primary Component)**
- Large visual timeline component (full-width)
- 13 delivery statuses shown as a vertical timeline with connecting lines
- Status model:
  - **Core linear statuses (always shown in order):** Order Placed → Confirmed → Batched → Assigned → Picked Up → In Transit → Arrived at Hub → Out for Delivery → Delivered
  - **Scenario-specific optional statuses:** Failed Attempt, Rescheduled, Returned to Sender, Cancelled
- Each step shows:
  - **Completed:** Green checkmark icon in circle, green connecting line, timestamp below
  - **Current:** Pulsing red dot in circle, red connecting line, "Current" badge, no timestamp
  - **Upcoming:** Gray circle outline, gray dotted line, no timestamp
- Step labels (left-aligned):
  1. Order Placed
  2. Confirmed
  3. Batched
  4. Assigned
  5. Picked Up
  6. In Transit
  7. Arrived at Hub
  8. Out for Delivery
  9. Delivered
- Optional scenario branches can replace the successful path where applicable:
  - Failed Attempt
  - Rescheduled
  - Returned to Sender
  - Cancelled
- Timestamps format: "Mar 25, 2:15 PM"

**Section 2: R-25 Estimated Delivery Time (If status ≥ Out for Delivery)**
- Prominent card (light teal background, teal border)
- Clock icon (teal)
- Header: "Estimated Delivery"
- Large time display: "3:30 PM - 4:00 PM" (24px bold)
- Confidence note: "ML-predicted estimate" (11px gray)
- Helper text: "This is an estimate based on current route progress"

**Section 3: Route Map (If status ≥ Out for Delivery)**
- Google Maps container (200px height)
- **Map Elements:**
  - Red polyline showing rider's planned route
  - Green pin: Pickup location
  - Red pin: Your delivery location
  - Other stops: Small gray dots
  - Rider icon: Blue motorcycle icon (if available via GPS)
- Static map (no interaction needed, but tappable for full-screen view)
- "View Full Map" link below

**Section 4: Order Details Card**
- White card, bordered
- **Pickup:** Pin icon + address (truncated 2 lines) + "View Full" link
- **Delivery:** Target icon + address (truncated 2 lines) + "View Full" link
- **Recipient:** Name + phone
- **Item:** Description (full)
- **Delivery Date:** Calendar icon + formatted date
- **Batch ID (if batched):** Tappable link (disabled for member - info only)
- **Assigned Rider (if assigned):** Name + phone (tappable to call)

**Section 5: Notifications Toggle**
- Small card
- Toggle switches (on by default):
  - "SMS notifications"
  - "Push notifications"
- Helper text: "We'll notify you at each status change"

**Section 6: Status History (Expandable)**
- Collapsed by default: "View Status History" with chevron down
- Expanded: Full list of past status changes with timestamps in reverse chronological order

**Cancel Order Action (If Available):**
- Tap Cancel Order from More menu
- Confirmation modal:
  - Title: "Cancel Booking?"
  - Message: "Are you sure? This cannot be undone. You won't be charged."
  - Note: "Cancellation is only available before pickup."
  - Cancel / "Yes, Cancel" buttons (danger)
- On confirm: PUT /api/bookings/{id}/cancel → Status changes to "Cancelled" → Navigate to Order History

**Pull-to-Refresh:** Supported (refreshes status, R-25 estimate, map)

**Real-Time Updates:**
- Status polling: Every 30 seconds when app is active
- Push notifications: Instant status changes trigger app refresh

---

### 6.2 Screen: Order Tracking (Delivered - POD View)

**Same layout as active tracking, with additions:**

**Status Stepper:** All core statuses completed through Delivered (green checkmarks); scenario-specific statuses remain unused on successful deliveries

**Section: Proof of Delivery (Replaces R-25 and Map sections)**
- Large card at top
- Header: "Proof of Delivery"
- **POD Photo:** Large image (tappable to full-screen view)
- **Delivered Timestamp:** "Delivered on Mar 25, 2026 at 3:42 PM"
- **Delivered By:** "Rider 3"
- **Rider Remarks:** Text display (e.g., "Handed to recipient, paid in cash")
- **Received By (If provided):** Name of person who received
- **Metadata (Collapsible):**
  - GPS Coordinates (lat, long)
  - Device ID
  - Timestamp verification

**Rating Section (Optional - Future Feature):**
- Not in v1
- Placeholder for future: "Rate this delivery"

**Actions:**
- Primary Button: "Book Another Delivery"
- Secondary Button: "Download POD" (saves image)
- Tertiary Button: "Back to Home"

---

## 7. ORDER HISTORY

### 7.1 Screen: Order History (List)

**Navigation:** Bottom Nav → Orders tab

**Top App Bar:** "Order History" title, search and filter icons

**Filter Bar:** 
- Status filter dropdown: All (default), Active, Delivered, Cancelled, Failed
- Date filter dropdown: All Time (default), Last 7 Days, Last 30 Days, Last 3 Months, Custom Range

**Grouped List (By Month):**
- Section headers: "March 2026", "February 2026", etc.
- Order cards under each month

**Order Card Design:**
- White background, rounded corners, shadow, 12px padding
- 3px colored left border (status color)
- **Header:** Reference code (monospace, 14px, tappable to copy)
- **Recipient:** Name (13px medium)
- **Route:** "[From city] → [To city]" (12px gray)
- **Date:** Calendar icon + formatted date (12px gray)
- **Status Badge:** Bottom-right, colored pill
- **Quick Actions (If Active):**
  - "Track" button (small, teal)
  - "Cancel" button (small, red, only if cancellable)
- Tap card: Navigate to Order Tracking (if active) or Order Detail (if completed/cancelled)

**Search (Top-Right Icon):**
- Full-screen search overlay
- Placeholder: "Search by reference code or recipient"
- Real-time results after 2+ characters

**Empty State (If no orders):**
- Package icon (64px, light gray)
- "No orders yet"
- "Start booking deliveries to see your history"
- Primary button: "Book a Delivery"

**Pull-to-Refresh:** Supported

**Pagination:** Load more on scroll to bottom (20 orders per page)

---

## 8. PROFILE & SETTINGS

### 8.1 Screen: Profile

**Navigation:** Bottom Nav → Profile tab

**Top App Bar:** "Profile" title, Edit icon (top-right)

**Scrollable Content:**

**Section 1: Profile Header**
- Large avatar (80px circle) centered, initials on colored background
- Name (20px semibold)
- Email (14px gray) with verified badge (green checkmark icon)
- Phone (14px gray)
- "Member since [date]" (12px light gray)

**Section 2: Account Status Card**
- White bordered card
- Green checkmark icon + "Verified DCPH Member"
- Sublabel: "Your account is active"

**Section 3: Quick Stats Card**
- White card with 3 columns (icon + number + label):
  - Package icon: "[X] Total Bookings"
  - Checkmark icon: "[Y] Completed"
  - Clock icon: "[Z] Active"

**Section 4: Settings List**

**Account Settings:**
- "Edit Profile" → Navigate to Edit Profile screen
- "Saved Addresses" → Navigate to Saved Addresses screen (badge shows count)
- "Change Password" → Navigate to Change Password screen
- "Email Notifications" → Navigate to Notification Preferences
- "Push Notifications" → Navigate to Notification Preferences

**Support & Info:**
- "Help & FAQs" → Navigate to Help screen
- "Delivery Guidelines" → Modal with guidelines
- "Contact Support" → Opens email client or chat
- "Terms of Service" → Modal
- "Privacy Policy" → Modal

**Danger Zone:**
- "Delete Account" → Danger button, confirmation modal

**Section 5: App Info**
- Gray text (11px): "Version 1.0.0"
- "Logout" button (danger, outlined, full-width)

**Logout Action:**
- Confirmation modal: "Log out of your account?"
- Cancel / Logout buttons
- On confirm: Clear session, navigate to Login screen

---

### 8.2 Screen: Edit Profile

**Navigation:** Profile → Edit Profile

**Top App Bar:** Back arrow, "Edit Profile" title, Checkmark icon (save)

**Form Fields:**

**Profile Photo (Optional):**
- Current avatar (80px) centered
- "Change Photo" button below
- Opens: Camera or Gallery picker
- Upload: Client-side resize to 512px max, then upload to storage

**Editable Fields:**
- Full Name (text input, required)
- Email (disabled, gray background, note: "Contact support to change email")
- Phone (disabled, gray background, note: "Contact support to change phone")

**Save Action (Top-Right Checkmark):**
- Enabled only if changes made
- Validation on save
- PUT /api/members/profile → Toast "Profile updated" → Navigate back

**Cancel (Back Arrow):**
- If unsaved changes: Confirmation modal "Discard changes?"

---

## 9. SAVED ADDRESSES

### 9.1 Screen: Saved Addresses (List)

**Navigation:** Profile → Saved Addresses

**Top App Bar:** Back arrow, "Saved Addresses" title, "+ Add" icon (top-right)

**Info Banner (Top):**
- Light blue background
- Info icon + "Addresses are used for quick booking. You can add unlimited addresses."

**Address List:** Vertical cards

**Address Card Design:**
- White background, border, 12px padding
- **Left:** Icon (Home/Work/Pin based on label)
- **Right content:**
  - Label (16px semibold, editable): "Home", "Work", "Shop", etc.
  - Full address (multi-line, 13px)
  - City, Province, Postal Code (12px gray)
- **Actions (Right Edge):**
  - Edit icon button
  - Delete icon button

**Default Address Badge:**
- First address shows "Default" badge (small, teal)

**Tap Card:** Opens address detail modal with "Set as Default", "Edit", "Delete" buttons

**Add Address (Top-Right Icon):**
- Navigate to Add Address screen

**Empty State:**
- Map icon (64px, light gray)
- "No saved addresses"
- "Add addresses for faster booking"
- Primary button: "Add Your First Address"

---

### 9.2 Screen: Add/Edit Address

**Navigation:** Saved Addresses → Tap "+ Add" or Edit icon

**Top App Bar:** Back arrow, "Add Address" or "Edit Address" title, Checkmark icon (save)

**Form Fields:**

**Address Label:**
- Text input, required
- Preset buttons: "Home" | "Work" | "Shop" | "Other"
- Tap preset: Auto-fills label field
- Custom label: Type in field

**Search Address:**
- Large button: "Search Address" with map pin icon
- Tap: Opens Google Maps autocomplete modal (same as booking form)
- Selected address displays below with map preview (100px height)

**Address Components (Auto-filled from Google, editable):**
- Street Address (text input, required)
- City (text input, required)
- Province (dropdown, required, filtered to coverage areas)
- Postal Code (text input, 4 digits, required)

**Coverage Validation:**
- Real-time check on province selection
- If outside coverage: Error message + disable save

**Notes (Optional):**
- Textarea
- Placeholder: "Landmarks, gate code, floor number, etc."
- Max 200 characters

**Save Action (Top-Right Checkmark):**
- Validation: All required fields, coverage check
- POST /api/members/addresses or PUT /api/members/addresses/{id}
- Toast "Address saved" → Navigate back

**Delete (If Editing):**
- Danger button at bottom
- Confirmation modal: "Delete this address?"
- On confirm: DELETE → Toast "Address deleted" → Navigate back

---

## 10. NOTIFICATIONS

### 10.1 Screen: Notifications (List)

**Navigation:** Bottom Nav → Notifications tab, OR Top app bar notification bell icon

**Top App Bar:** "Notifications" title, "Mark All Read" link (if unread exist), "Clear All" link

**Grouped List:**
- Section headers: "Today", "Yesterday", "This Week", "Earlier"

**Notification Card Design:**
- Light gray background (if read) or white (if unread)
- 8px red dot top-left (if unread)
- 3px colored left border (green/red/amber/gray based on type)
- **Icon (Left):** Colored icon matching notification type (24px)
- **Content (Right):**
  - Message text (14px medium, 2-3 lines max)
  - Timestamp (11px gray)
- Tap: Mark as read (if unread) + navigate to relevant screen (Order Tracking, etc.)

**Notification Types:**
- **Booking confirmed:** Green, package icon, "Your booking [Reference] has been confirmed"
- **Batched:** Amber, grid icon, "Your delivery has been batched for [Date]"
- **Rider assigned:** Teal, truck icon, "Rider [Name] has been assigned to your delivery"
- **Picked up:** Green, checkmark icon, "Your item has been picked up"
- **Out for delivery:** Blue, route icon, "Your delivery is out for delivery"
- **Delivered:** Green, checkmark icon, "Your delivery has been completed"
- **Failed delivery:** Red, alert icon, "Delivery attempt failed. Rider will retry."
- **Cancelled:** Gray, X icon, "Your booking has been cancelled"

**Swipe Left Action:**
- Red delete button appears
- Tap: Remove notification

**Clear All Action:**
- Confirmation modal: "Clear all notifications?"
- On confirm: All removed

**Empty State:**
- Bell icon (64px, gray)
- "No notifications"
- "You're all caught up!"

**Pull-to-Refresh:** Supported

**Badge Update:** Notification bell badge count updates in real-time

---

## 11. NAVIGATION

### 11.1 Bottom Navigation (Mobile)

**4 Tabs (56px height):**

1. **Home:** Home icon, "Home" label, no badge
2. **Orders:** Package icon, "Orders" label, badge shows active order count
3. **Profile:** User icon, "Profile" label, no badge
4. **Notifications:** Bell icon, "Notifications" label, badge shows unread count

**Active State:** Red icon + label, 3px red underline at top
**Inactive State:** Gray icon + label

**Tap Transition:** Smooth cross-fade (200ms)

---

### 11.2 Top App Bar Patterns

**Home Screen:** Logo (left), notification bell (right)
**Detail Screens:** Back arrow (left), title (center), action icons (right)
**Form Screens:** Back arrow (left), title (center), save/checkmark (right)

---

## 12. MEMBER SCREEN STATES

### 12.1 Loading States
**Applied To:** Order list, order tracking status, address loading, profile data
**Visual:** Skeleton shimmer placeholders

### 12.2 Empty States
**Applied To:** No orders, no saved addresses, no notifications
**Visual:** Icon + message + optional CTA button

### 12.3 Error States
**Applied To:** Network failures, API errors, validation errors
**Visual:** Toast (minor) or error modal with retry (critical)

---

## 13. KEY MEMBER WORKFLOWS

### 13.1 First-Time Registration
1. Open app → Welcome screen
2. Tap "Create Account"
3. Fill registration form with FB profile link
4. Submit → Pending verification screen
5. Wait for admin approval (24hrs)
6. Receive approval notification after admin review
7. Login → Access full features

### 13.2 Booking a Delivery
1. Login → Home screen
2. Tap "Book a Delivery"
3. Fill pickup/delivery details, item description
4. Select available delivery date (check capacity)
5. Review booking summary
6. Confirm → Success screen with reference code
7. Receive booking confirmation notification

### 13.3 Tracking Active Order
1. Home → Active Orders card
2. Tap order → Order Tracking screen
3. View status stepper (current status highlighted)
4. If out for delivery: See current status, POD/history details, and the latest rider location feed used by the mobile app
5. Receive push notification at each status change
6. Final status: Delivered → View POD photo

### 13.4 Managing Saved Addresses
1. Profile → Saved Addresses
2. Tap "+ Add"
3. Search address via Google Maps autocomplete
4. Confirm location, add label and notes
5. Save → Address added to list
6. Use in future bookings for quick selection

---
