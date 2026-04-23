# RENIER EXPRESS - BUYER TRACKING PAGE
**Version:** 1.0  
**User Role:** Buyer (Non-Member Recipients)  
**Platform Access:** Web Page ONLY (Public, No Login Required)

---

## TABLE OF CONTENTS
1. [Buyer Overview](#1-buyer-overview)
2. [Tracking Page Entry](#2-tracking-page-entry)
3. [Tracking Results Screen](#3-tracking-results-screen)
4. [Mobile Responsive Design](#4-mobile-responsive-design)
5. [Error States](#5-error-states)
6. [SMS Integration](#6-sms-integration)

---

## 1. BUYER OVERVIEW

### 1.1 User Definition
**Who:** Non-DCPH members who receive deliveries as recipients  
**Characteristics:** May not be part of collector community, one-time or occasional recipients, no app access, no account required  
**Primary Need:** Track delivery status without registration/login  
**Access Method:** Public web page via tracking code or direct link from SMS

### 1.2 User Context
**Scenario:** Member books delivery to send item to buyer → Buyer receives SMS with tracking link → Buyer taps link or enters code on web page → Views real-time delivery status

**No Account Required:** Buyers do not register, login, or have persistent access to the system. Tracking is temporary and code-based.

**Limited Functionality:** Buyers can only:
- View delivery status
- See R-25 estimated delivery time (if available)
- View route map (static)
- See status history timeline
- No ability to modify, cancel, or contact directly through system

### 1.3 Privacy & Security
**Access Control:** Tracking requires either:
- Reference code (13-character alphanumeric, e.g., REN20260325001)
- Unique tracking token (URL-based, sent via SMS)

**Token-Based URLs:** SMS includes unique one-time or time-limited token to prevent unauthorized access  
**No Sensitive Data Display:** Pickup address, sender phone, item value not shown to buyer  
**Public Web Page:** No authentication, accessible from any browser

---

## 2. TRACKING PAGE ENTRY

### 2.1 Page: Tracking Landing (Homepage)

**URL:** `https://renierexpress.com/track`

**Purpose:** Public entry point for buyers to track deliveries

**Layout (Desktop):**

**Header Section (Full-Width):**
- **Top Bar:** Renier Express logo (left, 120px width), "Track Your Delivery" tagline (center, gray), phone icon + contact number (right, clickable)
- **Hero Section:**
  - Large heading: "Track Your Delivery" (Plus Jakarta Sans Bold, 48px, red)
  - Subheading: "Enter your reference code to check delivery status" (Be Vietnam Pro Regular, 18px, gray)
  - Background: Light gradient (white to light red), subtle package icon watermark

**Tracking Input Section (Center, Max-Width 600px):**
- **Reference Code Input:**
  - Large text input field (56px height)
  - Placeholder: "Enter reference code (e.g., REN20260325001)"
  - Font: Monospace for code input
  - Auto-capitalize, auto-trim spaces
  - Character limit: 13 characters
  - Real-time validation: Shows checkmark icon (green) if format valid
- **Primary Button:** "Track Delivery" (full-width within container, 56px height, large text)
  - Enabled only when input has 13 characters
  - On click: Validate format → Navigate to tracking results

**Helper Text Below Input:**
- "You can find your reference code in the SMS we sent you"
- "Don't have a reference code? Contact the sender"

**How It Works Section (Below Input, 3 Columns):**
- **Column 1:**
  - Icon: Package (48px, red circle background)
  - Title: "1. Get Your Code"
  - Description: "Receive reference code via SMS when order is booked"
- **Column 2:**
  - Icon: Search (48px, red circle background)
  - Title: "2. Track Status"
  - Description: "Enter code to view real-time delivery progress"
- **Column 3:**
  - Icon: Checkmark (48px, red circle background)
  - Title: "3. Receive Item"
  - Description: "Get notified when rider is nearby and delivers"

**Footer Section:**
- Links: About Us | Contact | Privacy Policy | Terms of Service
- Copyright: "© 2026 Renier Express. All rights reserved."
- Social media icons (if applicable)

**Mobile Layout Differences:**
- Hero heading: 32px instead of 48px
- Input and button: Full-width with 16px side margins
- How It Works: Stacked vertically instead of 3 columns
- Logo: Smaller (80px width)

---

### 2.2 Token-Based Direct Access

**URL Pattern:** `https://renierexpress.com/track/{token}`  
Example: `https://renierexpress.com/track/a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0`

**Token Generation:**
- Unique token generated per order when member books delivery
- Token format: 32-character alphanumeric string (URL-safe)
- Token stored in database linked to order reference code
- Token expiration: 30 days from booking date (configurable)

**Behavior:**
- When buyer taps SMS link with token: Bypasses landing page → Directly loads tracking results
- If token invalid/expired: Redirects to landing page with error message "This tracking link has expired. Please enter your reference code manually."
- If token valid: Decodes to reference code → Loads tracking results

**SMS Message Format:**
```
Renier Express: Your delivery REN20260325001 is confirmed. 
Track here: https://renierexpress.com/track/a3f5k9m2p7q1r4s6t8u0v2w4x6y8z0
```

---

## 3. TRACKING RESULTS SCREEN

### 3.1 Page: Tracking Results

**URL:** `https://renierexpress.com/track/results?ref={reference}` OR `/track/{token}`

**Purpose:** Display real-time delivery status to buyer

**Top Navigation Bar:**
- Renier Express logo (left, clickable to homepage)
- "Track Another" button (right, secondary, returns to landing page)

**Page Layout (Scrollable, Max-Width 900px, Centered):**

---

### 3.2 Section 1: Header Card

**Design:**
- White card, prominent, top of page, shadow, 24px padding
- Reference code display: Large monospace font (28px), centered, with copy icon
- Status badge: Large colored pill below reference (e.g., "Out for Delivery" in blue)
- Delivery date: Calendar icon + "Expected: Friday, March 25, 2026" (gray text)

---

### 3.3 Section 2: R-25 Estimated Delivery Time (Conditional)

**Visibility:** Only shows if status ≥ "Out for Delivery"

**Design:**
- Prominent card with light teal background, teal border, rounded corners
- Clock icon (large, 48px, teal)
- Header: "Estimated Delivery" (20px semibold)
- Time range display: "3:30 PM - 4:00 PM" (32px bold, red)
- Confidence badge: Small pill "ML-Predicted" (teal background, 11px)
- Helper text: "This estimate updates as the rider progresses on the route" (13px gray)

**Update Mechanism:**
- R-25 model recalculates ETA every time rider updates status
- Page auto-refreshes every 60 seconds when status is active (≥ Out for Delivery)
- Real-time updates via polling (no WebSocket for simplicity)

---

### 3.4 Section 3: Status Stepper (Timeline)

**Design:**
- Vertical timeline component, full-width within card
- 13 status steps with connecting lines (same as member/rider views)
- Each step shows:
  - **Completed:** Green checkmark icon in circle (24px), green connecting line (3px), timestamp (12px gray, right-aligned)
  - **Current:** Pulsing red dot in large circle (32px), bold red connecting line (4px), "Current Status" badge (red), no timestamp
  - **Upcoming:** Gray hollow circle (24px), gray dotted line (2px), no timestamp

**Status Labels (Buyer-Friendly Language):**
1. Order Placed - "Your delivery has been booked"
2. Confirmed - "Order confirmed by Renier Express"
3. Batched - "Grouped with nearby deliveries"
4. Assigned - "Assigned to a rider"
5. Pickup Scheduled - "Pickup scheduled"
6. Picked Up - "Item picked up by rider"
7. At Sorting Hub - "At sorting facility"
8. Sorted - "Sorted and ready for delivery"
9. Out for Delivery - "Rider is on the way"
10. Nearby - "Rider is nearby (within 5 minutes)"
11. Arrived - "Rider has arrived at your location"
12. Delivered - "Delivery completed"
13. POD Submitted - "Proof of delivery recorded"

**Timestamp Format:** "Mar 25, 2:15 PM" (date + 12-hour time)

**Current Status Highlight:**
- Large bold text for current status label
- Descriptive subtitle below (gray, 13px):
  - Example: "Out for Delivery" → "Your item is on the way. The rider will notify you when nearby."

---

### 3.5 Section 4: Route Map (Conditional)

**Visibility:** Only shows if status ≥ "Out for Delivery"

**Design:**
- White card with embedded Google Maps static image (600px width, 400px height on desktop)
- Rounded corners, border, shadow

**Map Elements:**
- **Your Location:** Large red pin with label "Your Delivery Address"
- **Rider Route:** Red polyline (4px width) showing planned delivery sequence
- **Other Stops:** Small gray dots (other deliveries on same route, no addresses shown for privacy)
- **Map View:** Centered on buyer's dropoff location, zoomed to show route context

**Static Map API:**
- Uses Google Maps Static API (no interactivity needed for simplicity)
- URL parameters: center (buyer lat/long), markers (buyer pin + route stops), path (polyline), zoom (auto-fit), size (600x400)
- Regenerated on each page load to reflect current route state

**Mobile Responsive:** Map height 300px, width 100% of container

**No Live Rider Tracking:** Buyer does not see rider's real-time GPS location (privacy + simplicity)

---

### 3.6 Section 5: Delivery Details Card

**Design:**
- White card, bordered, 16px padding

**Information Displayed:**

**Your Delivery Address:**
- Pin icon (red) + full address (multi-line)
- "This is where your item will be delivered" (helper text, gray)

**Recipient Information:**
- User icon + recipient name (buyer's name as provided by member)
- Phone icon + recipient phone number (buyer's phone, clickable tel: link)

**Item Description:**
- Package icon + item description (as entered by member sender)
- Example: "Hot Wheels 1:64 diecast cars (x5)"

**Delivery Fee:**
- Large text: "₱100" (20px semibold)
- Helper text: "Flat rate (already paid by sender)" (gray, 12px)

**Sender Information (Limited):**
- "Sent by: [Member First Name]" (no full name, no phone for privacy)
- Helper text: "A verified DCPH member" (gray)

**Note Box (Light Blue Background):**
- Info icon + "This is a scheduled batch delivery. Your item is being delivered along with other packages in the same area for efficiency."

---

### 3.7 Section 6: Status History (Expandable)

**Default State:** Collapsed

**Collapsed View:**
- Link button: "View Full Status History" with chevron down icon

**Expanded View:**
- Full chronological list of all past status changes
- Each entry shows:
  - Status name (14px medium)
  - Timestamp (12px gray)
  - Optional description (if available, 12px gray italic)
- Listed in reverse chronological order (newest first)
- "Hide History" button with chevron up icon

---

### 3.8 Section 7: Proof of Delivery (Final Status)

**Visibility:** Only shows if status = "Delivered" or "POD Submitted"

**Design:**
- Large white card with green accent border (left, 4px)
- Header: "Delivery Completed" with green checkmark icon (large, 48px)

**POD Photo:**
- Large photo display (max 600px width, auto height, centered)
- Tappable to open lightbox/modal for full-screen view
- Photo shows delivered item at location (as captured by rider)

**POD Details:**
- **Delivered Date/Time:** Calendar + clock icons, "Delivered on March 25, 2026 at 3:42 PM"
- **Delivered By:** Truck icon + "Rider 3" (rider name/ID only, no personal info)
- **Rider Remarks:** Speech bubble icon + rider's notes (e.g., "Handed to recipient, paid in cash")
- **Received By:** User icon + name of person who received (if different from recipient)

**Metadata (Collapsible, Optional):**
- "View Delivery Metadata" link (gray, small)
- Expands to show:
  - GPS Coordinates (lat, long) with "View on Map" link (opens Google Maps in new tab)
  - Timestamp Verification: ISO timestamp from device
  - Device ID: (masked, e.g., "rider-device-***")
  - Helper text: "This metadata verifies the delivery location and time"

**Action Buttons:**
- Primary button: "Track Another Delivery" (navigate to landing page)
- Secondary button: "Download POD Photo" (downloads image file)

---

## 4. MOBILE RESPONSIVE DESIGN

### 4.1 Breakpoints

**Mobile:** 0-767px  
**Tablet:** 768-1023px  
**Desktop:** 1024px+

### 4.2 Mobile-Specific Adjustments

**Landing Page:**
- Hero heading: 32px (reduced from 48px)
- Input field: Full-width with 16px margins
- How It Works: Stacked vertically
- Footer: Stacked vertically, centered text

**Tracking Results:**
- Max-width: 100% (no fixed width container)
- Padding: 16px side margins
- Reference code: 20px (reduced from 28px)
- Status stepper: Compressed, smaller icons (20px)
- Map: 300px height, full-width
- Cards: Full-width, reduced padding (12px)
- R-25 time display: 24px (reduced from 32px)
- POD photo: Full-width, max 100% of viewport

**Touch Targets:**
- All interactive elements: Minimum 44px height
- Buttons: Full-width on mobile, 56px height
- Links: Increased padding for easier tapping

**Typography:**
- Body text: 16px minimum (better readability)
- Headings scaled down by 20-30%

---

## 5. ERROR STATES

### 5.1 Invalid Reference Code

**Trigger:** User enters code that doesn't exist in database OR wrong format

**Display:**
- Error card with red border, red background tint
- Alert icon (red, large)
- Error message: "We couldn't find that reference code"
- Suggestions:
  - "Please check your SMS for the correct code"
  - "Reference codes are 13 characters (e.g., REN20260325001)"
  - "Make sure there are no spaces or typos"
- Action button: "Try Again" (returns to landing page with input cleared)

**Format Validation (Client-Side):**
- Pattern: `REN` + 8 digits + 3 digits (YYYYMMDD + sequence)
- Example valid: REN20260325001
- Example invalid: REN2026325 (too short), ABC20260325001 (wrong prefix)

---

### 5.2 Expired Tracking Link

**Trigger:** Token in URL is expired (>30 days old) or invalid

**Display:**
- Error card (same design as invalid code)
- Clock icon (amber, large)
- Error message: "This tracking link has expired"
- Helper text: "Tracking links expire after 30 days for security"
- Instruction: "Please enter your reference code manually below:"
- Reference code input field (same as landing page)
- "Track Delivery" button

---

### 5.3 Network Error

**Trigger:** API request fails (server down, no internet, timeout)

**Display:**
- Error card (red border)
- WiFi-off icon (red, large)
- Error message: "Connection failed"
- Helper text: "Please check your internet connection and try again"
- Action button: "Retry" (re-attempts API call)

**Retry Logic:**
- First retry: Immediate
- Second retry: After 2 seconds
- Third retry: After 5 seconds
- After 3 failures: Show persistent error with "Retry" button (manual)

---

### 5.4 Order Cancelled

**Trigger:** Order status = "Cancelled"

**Display:**
- Gray bordered card (instead of white)
- X icon (gray, large)
- Message: "This delivery has been cancelled"
- Helper text: "The sender cancelled this order. If you believe this is an error, please contact the sender."
- Status stepper shows: Order Placed → Confirmed → **Cancelled** (all other steps grayed out)
- No further tracking information shown
- No map, no ETA displayed

---

## 6. SMS INTEGRATION

### 6.1 SMS Notification Strategy

**Trigger Points:** Buyer receives SMS at key status changes

**SMS Messages:**

**1. Order Confirmed (Status: Confirmed)**
```
Renier Express: Your delivery REN20260325001 is confirmed for Mar 25, 2026. 
Track: https://renierexpress.com/track/[token]
```

**2. Out for Delivery (Status: Out for Delivery)**
```
Renier Express: Your delivery REN20260325001 is out for delivery. 
Estimated arrival: 3:30 PM - 4:00 PM. 
Track: https://renierexpress.com/track/[token]
```

**3. Nearby (Status: Nearby)**
```
Renier Express: Your rider is nearby! 
Delivery REN20260325001 arriving in ~5 minutes. 
Please be available to receive.
```

**4. Delivered (Status: Delivered)**
```
Renier Express: Your delivery REN20260325001 has been completed. 
View proof of delivery: https://renierexpress.com/track/[token]
```

**5. Failed Delivery (Status: Failed)**
```
Renier Express: Delivery attempt for REN20260325001 was unsuccessful. 
Reason: Recipient not home. 
We'll try again tomorrow. Track: https://renierexpress.com/track/[token]
```

**SMS Best Practices:**
- Keep messages under 160 characters when possible (single SMS)
- Include reference code in every message
- Include tracking link (with token) for easy access
- Use clear, simple language
- No emojis (cross-platform compatibility issues)
- Sent from shortcode or branded sender ID: "RenierExpress" or "RENIER"

---

### 6.2 SMS Delivery Provider

**Options:** Semaphore, Twilio, Vonage (for Philippines market)

**Configuration:**
- Sender ID: "RENIER" or "RenierExpress"
- Message encoding: GSM-7 (standard for English/Tagalog)
- Delivery confirmation: Track sent/delivered/failed status
- Rate limiting: Max 1 SMS per status change per buyer

**Fallback:** If SMS fails (invalid number, delivery failure), system logs error but does not retry (buyer can still track via web)

---

## 7. TECHNICAL SPECIFICATIONS

### 7.1 API Endpoints

**GET /api/track/{token}**
- Returns: Order reference code if token valid
- Error: 404 if token invalid/expired

**GET /api/track/order/{reference}**
- Returns: Full order details, current status, status history, R-25 ETA (if available), route map data
- Error: 404 if reference not found

**Polling Interval:** 60 seconds when page is active (status ≥ Out for Delivery)

---

### 7.2 SEO & Sharing

**Meta Tags (Landing Page):**
- Title: "Track Your Delivery - Renier Express"
- Description: "Track your Renier Express delivery in real-time. Enter your reference code to view status and estimated delivery time."
- Keywords: "delivery tracking, Renier Express, DCPH deliveries, Philippines courier"

**Meta Tags (Tracking Results - Dynamic):**
- Title: "Tracking [Reference] - Renier Express"
- Description: "Track delivery [Reference]. Current status: [Status]."
- OG tags for social sharing (disabled - tracking pages should not be shared publicly)

**Robots:** `noindex, nofollow` on tracking results pages (privacy - don't index individual tracking pages)

---

### 7.3 Performance Optimization

**Caching:**
- Static assets (logo, icons): 1 year cache
- Google Maps static images: 1 hour cache
- API responses: No cache (real-time data)

**Image Optimization:**
- POD photos: Compressed to max 500KB, WebP format with JPEG fallback
- Static map images: PNG, max 150KB

**Page Load:**
- Target: <2 seconds on 3G connection
- Lazy load: POD photo, map (below fold)
- Critical CSS inline, defer non-critical

---

## 8. BUYER TRACKING STATES SUMMARY

### 8.1 Loading States
**Applied To:** Initial page load, API requests, map loading
**Visual:** Centered spinner with "Loading tracking information..." text

### 8.2 Error States
**Applied To:** Invalid code, expired token, network error, cancelled order
**Visual:** Error card with icon, message, helper text, action button

### 8.3 Empty/No Data States
**Applied To:** Order exists but no status updates yet (edge case)
**Visual:** "Tracking information will appear here once your order is processed"

---

## 9. KEY BUYER WORKFLOWS

### 9.1 Track via SMS Link (Primary Flow)
1. Receive SMS: "Your delivery REN20260325001 is confirmed. Track: [link]"
2. Tap link on mobile device
3. Link opens in browser (bypasses landing page via token)
4. Tracking results page loads with current status
5. View status stepper, R-25 ETA (if available), map
6. Page auto-refreshes every 60 seconds
7. Receive SMS when rider is nearby
8. Receive SMS when delivered
9. Return to page to view POD photo

### 9.2 Track via Manual Code Entry
1. Receive SMS or other notification with reference code
2. Open browser, navigate to renierexpress.com/track
3. Enter reference code in input field
4. Tap "Track Delivery"
5. Results page loads (same as token-based flow)

### 9.3 Check Delivered Order POD
1. Delivery completed, SMS received
2. Tap tracking link from SMS
3. Page loads showing "Delivered" status
4. Scroll to POD section
5. View photo, rider remarks, delivery timestamp
6. Optional: Download POD photo
7. Optional: View GPS metadata

---

**END OF BUYER TRACKING PAGE DOCUMENTATION**

**Document Status:** ✅ Complete  
**Coverage:** All 9 sections fully documented  
**Ready For:** Figma prototype creation  
**Next File:** File 6 - User Flows & Interactions