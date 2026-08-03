# RENIER EXPRESS - FIGMA IMPLEMENTATION GUIDE (PART 1 of 2)
**Version:** 1.0  
**Part 1 Contains:** Figma Setup, Component Library, Screen Creation, Data Population

---

## TABLE OF CONTENTS (Full Document)
**Part 1 (This File):**
1. Figma Setup & Organization
2. Component Library Creation
3. Screen Creation Workflow
4. Sample Data Population

**Part 2:**
5. Interactive Prototype Setup
6. Key User Flows Implementation
7. Developer Handoff Annotations
8. Product Review Mode

---

## 1. FIGMA SETUP & ORGANIZATION

### 1.1 File Structure

**Create New Figma File:**
- File name: `Renier Express - Prototype v1.0`
- Team: Your Adamson University team workspace (or personal)

**Pages Organization (Create 6 Pages):**

1. **📚 Design System**
   - Purpose: Master components, color styles, text styles
   - Contains: All reusable components from File 1
   
2. **👨‍💼 Admin Screens**
   - Purpose: All admin role screens (mobile + desktop)
   - Contains: Login, Dashboard, Batch Management, Member Management, etc.
   
3. **👤 Member Screens**
   - Purpose: All member role screens (mobile + desktop)
   - Contains: Registration, Login, Home, Booking Form, Order Tracking, etc.
   
4. **🚚 Rider Screens**
   - Purpose: All rider role screens (mobile only)
   - Contains: Login, Batches, Route View, POD Capture, etc.
   
5. **📱 Buyer Tracking**
   - Purpose: Public tracking page (web responsive)
   - Contains: Landing page, Tracking results (mobile + desktop)
   
6. **🎯 Prototype Flows**
   - Purpose: Connected prototype for interaction review
   - Contains: Key screens linked for a product walkthrough

---

### 1.2 Frame/Artboard Sizing

**Mobile Frames (Primary):**
- Width: 412px
- Height: 917px 
- Name format: `Mobile - [Screen Name]` (e.g., "Mobile - Dashboard")

**Desktop Frames (Secondary - Admin/Buyer only):**
- Width: 1440px
- Height: 1024px
- Name format: `Desktop - [Screen Name]`


**Frame Naming Convention:**
```
[Platform] - [Role] - [Screen] - [State]

Examples:
Mobile - Admin - Dashboard - Default
Mobile - Member - Booking Step 1 - Empty
Mobile - Rider - Route View - In Progress
Desktop - Buyer - Tracking Results - Delivered
```

---

### 1.3 Grid & Layout Setup

**Mobile Grid (375px):**
- Columns: 12
- Gutter: 16px
- Margin: 16px (left/right)
- Type: Stretch

**Desktop Grid (1440px):**
- Columns: 12
- Gutter: 24px
- Margin: 80px (left/right)
- Max content width: 1280px

**Baseline Grid:**
- Size: 8px (all spacing uses 8px increments)

**Safe Areas (Mobile):**
- Top: 44px (status bar + notch)
- Bottom: 34px (home indicator)
- Apply to all mobile frames

---

### 1.4 Design Tokens Setup

**Step 1: Create Color Styles**

Navigate to Design System page → Create color styles for all colors from File 1:

**Primary Colors:**
- `Primary/Red` - #D33F49
- `Primary/Red 80%` - #D33F49 at 80% opacity
- `Primary/Red 60%` - #D33F49 at 60% opacity
- `Primary/Red 10%` - #D33F49 at 10% opacity (backgrounds)

**Secondary Colors:**
- `Secondary/Pink` - #FADBDD
- `Secondary/Beige` - #F5E6D3

**Accent:**
- `Accent/Teal` - #008474
- `Accent/Teal 10%` - #E0F5F2 (light backgrounds)

**Status Colors (13 total: 9 core + 4 optional):**
- `Status/Order Placed` - #D33F49
- `Status/Confirmed` - #D33F49
- `Status/Batched` - #B8A8A8
- `Status/Assigned` - #7A6363
- `Status/Picked Up` - #F59E0B
- `Status/In Transit` - #F59E0B
- `Status/Arrived at Hub` - #F59E0B
- `Status/Out for Delivery` - #D33F49
- `Status/Delivered` - #008474
- `Status/Failed Attempt` - #B32D38
- `Status/Rescheduled` - #E85D6A
- `Status/Returned to Sender` - #B32D38
- `Status/Cancelled` - #B8A8A8

**Neutrals:**
- `Neutral/900` - #3D2424 (primary text)
- `Neutral/700` - #7A6363 (secondary text)
- `Neutral/500` - #B8A8A8 (tertiary text)
- `Neutral/300` - #E0D4D4 (borders)
- `Neutral/100` - #F5F0F0 (backgrounds)
- `Neutral/White` - #FFFFFF

**Semantic Colors:**
- `Semantic/Success` - #059669
- `Semantic/Warning` - #F59E0B
- `Semantic/Error` - #B32D38
- `Semantic/Info` - #3B82F6

**Step 2: Create Text Styles**

**Mobile Text Styles:**
- `Mobile/H1` - Plus Jakarta Sans Bold, 28px, -0.5% tracking
- `Mobile/H2` - Plus Jakarta Sans Bold, 24px, -0.3% tracking
- `Mobile/H3` - Plus Jakarta Sans SemiBold, 20px, 0% tracking
- `Mobile/H4` - Plus Jakarta Sans SemiBold, 18px, 0% tracking
- `Mobile/H5` - Plus Jakarta Sans SemiBold, 16px, 0% tracking
- `Mobile/Body Large` - Be Vietnam Pro Regular, 16px, 150% line height
- `Mobile/Body` - Be Vietnam Pro Regular, 14px, 150% line height
- `Mobile/Body Small` - Be Vietnam Pro Regular, 13px, 140% line height
- `Mobile/Caption` - Be Vietnam Pro Regular, 12px, 130% line height
- `Mobile/Caption Small` - Be Vietnam Pro Regular, 11px, 130% line height
- `Mobile/Button` - Be Vietnam Pro SemiBold, 16px, 0% tracking
- `Mobile/Reference Code` - JetBrains Mono Medium, 14px, 0% tracking

**Desktop Text Styles:**
- `Desktop/H1` - Plus Jakarta Sans Bold, 48px
- `Desktop/H2` - Plus Jakarta Sans Bold, 36px
- `Desktop/H3` - Plus Jakarta Sans SemiBold, 28px
- `Desktop/Body` - Be Vietnam Pro Regular, 16px, 150% line height
- (Continue with similar scaling)

**Pro Tip:** Create text styles with color = black (000000), then override color when using. This allows flexible reuse.

---

## 2. COMPONENT LIBRARY CREATION

### 2.1 Button Components

**Navigate to Design System page → Create component set for buttons**

**Step-by-Step: Primary Button**

1. **Create base frame:**
   - Width: 327px (mobile full-width with 16px margins from 375px)
   - Height: 56px
   - Border radius: 12px
   - Fill: `Primary/Red` color style
   - Auto-layout: Horizontal, center align, 16px padding horizontal

2. **Add text layer:**
   - Text: "Button Text"
   - Style: `Mobile/Button`
   - Color: White (#FFFFFF)
   - Center align

3. **Add icon (optional):**
   - Icon: From Lucide/Heroicons (import as SVG)
   - Size: 24px × 24px
   - Color: White
   - Spacing from text: 8px

4. **Convert to   :**
   - Right-click frame → Create Component
   - Name: `Button/Primary`

5. **Create variants for states:**
   - **Default state:** As created above
   - **Hover state:** 
     - Duplicate component
     - Background: `Primary/Red 80%`
     - Add property: `State = Hover`
   - **Pressed state:**
     - Duplicate component
     - Background: `Primary/Red`
     - Scale: 97% (simulate press)
     - Add property: `State = Pressed`
   - **Disabled state:**
     - Duplicate component
     - Background: `Neutral/300`
     - Text color: `Neutral/500`
     - Opacity: 60%
     - Add property: `State = Disabled`
   - **Loading state:**
     - Duplicate component
     - Replace text with loading spinner (24px, white)
     - Add property: `State = Loading`

6. **Add component properties:**
   - Text: "Button Text" (allows override)
   - Boolean: "Has Icon" (shows/hides icon)
   - Variant: "State" (Default, Hover, Pressed, Disabled, Loading)

**Repeat for Other Button Types:**

**Secondary Button:**
- Background: `Secondary/Pink`
- Text color: `Primary/Red`
- Border: 2px `Primary/Red`

**Tertiary Button:**
- Background: Transparent
- Text color: `Primary/Red`
- No border

**Danger Button:**
- Background: `Semantic/Error`
- Text color: White

**Icon Button:**
- Width/Height: 44px (square)
- Padding: 10px
- Center icon (24px)
- No text

---

### 2.2 Input Field Components

**Step-by-Step: Text Input**

1. **Create container frame:**
   - Width: 343px (full-width mobile with margins)
   - Height: Auto (uses auto-layout)
   - Auto-layout: Vertical, 4px gap

2. **Add label (optional):**
   - Text: "Label"
   - Style: `Mobile/Body Small`
   - Color: `Neutral/700`

3. **Create input field frame:**
   - Width: Fill container
   - Height: 48px
   - Border radius: 8px
   - Border: 1px `Neutral/300`
   - Background: White
   - Auto-layout: Horizontal, left align, 12px padding

4. **Add icon (optional - left):**
   - Icon: 20px × 20px
   - Color: `Neutral/500`
   - Spacing to text: 8px

5. **Add placeholder/text:**
   - Text: "Placeholder text"
   - Style: `Mobile/Body`
   - Color: `Neutral/500` (placeholder) or `Neutral/900` (filled)

6. **Add helper text (below):**
   - Text: "Helper text"
   - Style: `Mobile/Caption`
   - Color: `Neutral/500`

7. **Convert to component and create variants:**

**States:**
- **Default:** As above
- **Focus:** Border 2px `Primary/Red`, add blue glow (drop shadow 0 0 0 4px rgba(211, 63, 73, 0.1))
- **Error:** Border 2px `Semantic/Error`, helper text color red, shake icon (see animation)
- **Success:** Border 2px `Semantic/Success`, green checkmark icon right
- **Disabled:** Background `Neutral/100`, text color `Neutral/500`, opacity 60%

**Component Properties:**
- Text: "Placeholder" (override)
- Boolean: "Has Icon Left"
- Boolean: "Has Helper Text"
- Variant: "State" (Default, Focus, Error, Success, Disabled)

**Input Variants to Create:**
- Text Input (as above)
- Email Input (envelope icon left, email keyboard hint)
- Phone Input (+63 prefix visible, phone keyboard hint)
- Textarea (height: auto, min 96px, multi-line text)
- Dropdown (chevron-down icon right, opens modal)

---

### 2.3 Card Components

**Step-by-Step: Standard Card**

1. **Create frame:**
   - Width: 343px
   - Height: Auto
   - Border radius: 16px
   - Background: White
   - Border: 1px `Neutral/300` (optional)
   - Drop shadow: 0px 2px 8px rgba(0, 0, 0, 0.08)
   - Auto-layout: Vertical, 16px padding, 12px gap

2. **Add content slots:**
   - Header text (H5 style)
   - Body text (Body style)
   - Footer actions (buttons/links)

3. **Convert to component:**
   - Name: `Card/Standard`

**Card Variants:**

**Elevated Card:**
- Shadow: 0px 4px 16px rgba(0, 0, 0, 0.12) (larger)
- No border

**Outline Card:**
- Border: 2px `Neutral/300`
- No shadow

**Interactive Card:**
- Add hover state: Shadow grows, subtle scale (1.02)
- Add pressed state: Scale 0.98
- Cursor: Pointer

**Specialized Cards (From File 2-4):**

**Order Card:**
- Base: Standard card
- 3px colored left border (status-based)
- Content slots: Reference code, recipient, route, date, status badge
- Height: Auto

**Batch Card:**
- Base: Standard card
- 4px colored left border (status-based)
- Content slots: Batch ID, hub badge, delivery count (large number), VRP metrics, status badge
- Height: Auto

**Member Card:**
- Base: Standard card
- Left: Avatar circle (40px)
- Right: Name, contact, booking count, status badge
- Height: Auto

**Stop Card (Rider Route):**
- Base: Standard card
- 3px colored left border
- Large number badge top-left (32px circle)
- Content: Reference, recipient, address, item, time preference
- Quick actions: Call, Navigate, Update Status buttons
- Height: Auto

---

### 2.4 Status Badge Component

**Create component set for status badges:**

1. **Base frame:**
   - Width: Auto
   - Height: 24px
   - Border radius: 12px (pill shape)
   - Auto-layout: Horizontal, center align, 8px padding horizontal, 4px vertical

2. **Add text:**
   - Style: `Mobile/Caption`
   - Weight: SemiBold
   - Color: Depends on status

3. **Create 13 variants (one per status):**

**Order Placed:**
- Background: `Neutral/300`
- Text: `Neutral/700`

**Confirmed:**
- Background: #FEF3C7 (light amber)
- Text: #F59E0B

**Batched:**
- Background: #FEF3C7
- Text: #F59E0B

**Assigned:**
- Background: #FEF3C7
- Text: #F59E0B

**Picked Up:**
- Background: #FEF3C7
- Text: #F59E0B

**In Transit:**
- Background: #FEF3C7
- Text: #F59E0B

**Arrived at Hub:**
- Background: #FEF3C7
- Text: #F59E0B

**Out for Delivery:**
- Background: #FADBDD
- Text: #D33F49

**Delivered:**
- Background: `Accent/Teal 10%`
- Text: `Accent/Teal`

**Failed Attempt:**
- Background: #FADBDD
- Text: #B32D38

**Rescheduled:**
- Background: #FEF3F4
- Text: #E85D6A

**Returned to Sender:**
- Background: #FADBDD
- Text: #B32D38

**Cancelled:**
- Background: #F9F7F7
- Text: #B8A8A8

**Failed:**
- Background: #FEE2E2
- Text: `Semantic/Error`

**Cancelled:**
- Background: `Neutral/100`
- Text: `Neutral/500`

4. **Add component property:**
   - Variant: "Status" (dropdown with all 13 options)

---

### 2.5 Navigation Components

**Bottom Navigation Bar (Mobile):**

1. **Create frame:**
   - Width: 375px
   - Height: 56px (+ 34px safe area = 90px total with home indicator)
   - Background: White
   - Border top: 1px `Neutral/300`

2. **Add 4 tab items (auto-layout horizontal, space between):**

**Tab Item Component:**
- Frame: 93.75px wide (375 / 4), 56px tall
- Auto-layout: Vertical, center align, 4px gap
- Icon: 24px (top)
- Label: Caption style (bottom)

**States:**
- **Active:** Icon + label color `Primary/Red`, 3px red underline at top
- **Inactive:** Icon + label color `Neutral/500`

**Tabs:**
1. Home (home icon)
2. Orders (package icon) - badge for count
3. Profile (user icon)
4. Notifications (bell icon) - badge for unread count

3. **Add badge component:**
   - Size: 18px × 18px circle
   - Background: `Primary/Red`
   - Text: White, 11px bold
   - Position: Top-right of icon (-4px, -4px offset)

**Top App Bar (Mobile):**

1. **Create frame:**
   - Width: 375px
   - Height: 44px (+ 44px safe area = 88px total)
   - Background: White
   - Border bottom: 1px `Neutral/300`

2. **Layout:**
   - Left: Back arrow or menu icon (24px) with 16px margin
   - Center: Title text (H5 style, truncate if long)
   - Right: Action icons (search, filter, more) with 16px margin

3. **Create variants:**
   - With back button (detail screens)
   - With menu button (main screens)
   - With title only (simple screens)
   - With title + actions (complex screens)

---

### 2.6 Modal/Sheet Components

**Confirmation Modal:**

1. **Create backdrop:**
   - Size: 375px × 812px (full screen)
   - Fill: Black (#000000) at 40% opacity

2. **Create modal container:**
   - Width: 327px (centered with 24px margins)
   - Height: Auto
   - Border radius: 20px
   - Background: White
   - Drop shadow: 0px 8px 24px rgba(0, 0, 0, 0.16)
   - Auto-layout: Vertical, 24px padding, 16px gap

3. **Add content:**
   - Icon (optional): 48px at top, centered
   - Title: H4 style, center align
   - Message: Body style, center align
   - Buttons: Primary + Secondary, stacked vertical or horizontal

4. **Position modal:**
   - Center horizontally and vertically on backdrop

**Bottom Sheet:**

1. **Create backdrop:** Same as modal

2. **Create sheet container:**
   - Width: 375px
   - Height: Auto
   - Border radius: 20px 20px 0 0 (rounded top only)
   - Background: White
   - Position: Bottom aligned to screen
   - Auto-layout: Vertical, 24px padding top, 16px sides/bottom, 16px gap

3. **Add handle (optional):**
   - Width: 32px
   - Height: 4px
   - Border radius: 2px
   - Background: `Neutral/300`
   - Center horizontal, 8px from top

4. **Add content:** Similar to modal

---

### 2.7 Loading & Empty States

**Loading Skeleton:**

1. **Create card frame:** Same dimensions as actual card

2. **Replace content with gray rectangles:**
   - Background: `Neutral/100`
   - Border radius: 4px
   - Widths: Varied (e.g., 60%, 80%, 40% of container)

3. **Add shimmer effect:**
   - Create rectangle overlay
   - Linear gradient: `Neutral/100` → `Neutral/300` → `Neutral/100`
   - Animate from left (-100%) to right (100%) - note in component description

**Loading Spinner:**

1. **Create circle:**
   - Size: 24px × 24px
   - Stroke: 3px
   - Color: `Primary/Red`
   - Stroke caps: Round
   - Stroke: Dashed (simulates rotation)

2. **Add rotation note:** "Rotates 360° continuously, 1000ms per cycle"

**Empty State:**

1. **Create container:**
   - Width: 343px
   - Height: Auto
   - Auto-layout: Vertical, center align, 16px gap

2. **Add elements:**
   - Icon: 64px, `Neutral/300` color (package, bell, user, etc.)
   - Message: H5 style, center align
   - Sublabel: Body Small style, center align, `Neutral/500`
   - Action button (optional): Secondary button

**Examples:**
- No orders: Package icon + "No orders yet" + "Start booking deliveries"
- No notifications: Bell icon + "No notifications" + "You're all caught up!"
- No results: Search icon + "No results found" + "Try different keywords"

---

## 3. SCREEN CREATION WORKFLOW

### 3.1 General Workflow

**For Every Screen:**

1. **Create frame** with proper naming (Mobile - [Role] - [Screen])
2. **Add safe area guides** (44px top, 34px bottom for mobile)
3. **Add grid** (12 columns, 16px gutter, 16px margin)
4. **Place top app bar** (component instance)
5. **Add main content** (scrollable area between app bar and bottom nav)
6. **Place bottom nav** (component instance, if applicable)
7. **Use components** from Design System page (instances, not copies)
8. **Apply auto-layout** for responsive behavior
9. **Add sample data** from File 7

---

### 3.2 Example: Building Admin Dashboard (Mobile)

**Step 1: Create Frame**
- New frame: 375px × 812px
- Name: "Mobile - Admin - Dashboard - Default"

**Step 2: Add Top App Bar**
- Insert component: Top App Bar (menu variant)
- Title: "Dashboard"
- Right: Notification bell icon

**Step 3: Add Scrollable Content Area**
- Create frame: 375px × (812 - 88 - 90) = 634px tall (between app bar and bottom nav)
- Auto-layout: Vertical, 0px gap (sections have own padding)
- Clip content: Enabled (allows scrolling simulation)

**Step 4: Add Greeting Header**
- Frame: 343px wide (auto-layout, 16px padding)
- Text: "Good afternoon, Renier" (H3 style)
- Subtitle: "Today: Thursday, March 21, 2026" (Body Small, gray)
- Padding: 16px all sides

**Step 5: Add Summary Cards (2x2 Grid)**
- Container frame: 343px wide, auto-layout vertical, 12px gap
- Row 1 frame: Auto-layout horizontal, 12px gap
  - Card 1: Total Deliveries (icon + value + trend)
  - Card 2: Active Batches
- Row 2 frame: Auto-layout horizontal, 12px gap
  - Card 3: Available Riders
  - Card 4: Pending Bookings

**Each card:**
- Width: Fill container (equals 165.5px each with 12px gap)
- Height: 120px
- Border radius: 12px
- Background: White
- Shadow: 0px 2px 8px rgba(0, 0, 0, 0.08)
- Auto-layout: Vertical, 12px padding, 8px gap
- Icon: 48px circle with colored background
- Value: Large number (32px bold)
- Label: Caption (11px gray)
- Trend: Caption (11px green/red with arrow)

**Step 6: Add R-24 Forecast Chart**
- Frame: 343px wide, 240px tall
- Background: White
- Border: 1px `Neutral/300`
- Border radius: 12px
- Padding: 16px

**Chart placeholder:**
- Use Figma chart plugin OR
- Import chart image from design mockup OR
- Create simple line chart manually:
  - X-axis: Dates (small gray labels)
  - Y-axis: Booking count (small gray labels)
  - Line: Red for historical, dashed red for forecast
  - Markers: Filled circles (6px)
  - "Today" vertical line indicator

**Chart header:**
- Text: "Demand Forecast (R-24)"
- Info icon (tappable)
- Phase badge top-right: "Phase 3: Full AI" (teal pill)

**Range selector below chart:**
- Segmented control: "7 days" | "14 days" (active) | "30 days"

**Step 7: Add Quick Actions**
- Container: 343px wide, auto-layout vertical, 12px gap
- 4 buttons:
  1. "Generate Batches Now" (Primary)
  2. "View All Orders" (Secondary)
  3. "Search by Reference" (Secondary)
  4. "View Pending Verifications" (Secondary, amber, only if pending > 0)

**Step 8: Add Recent Activity Feed**
- Header: "Recent Activity" + "View All" link
- Container: Auto-layout vertical, 8px gap
- 5 activity cards:
  - Light gray background (#F5F0F0)
  - 8px border radius
  - 12px padding
  - 3px colored left border
  - 8px colored dot (left)
  - Message text (2 lines max, 14px medium)
  - Timestamp (11px gray)

**Step 9: Add Bottom Navigation**
- Insert component: Bottom Nav
- Active tab: Dashboard (red underline)
- Badges: Notifications (3 unread), Orders (0)

**Step 10: Review**
- Total scrollable height should exceed 634px (to verify scrolling)
- All spacing uses 8px increments
- All components are instances (blue diamond icon)
- Auto-layout properly applied for responsiveness

---

### 3.3 Screen Creation Checklist (Use for Each Screen)

```
[ ] Frame created with correct dimensions and naming
[ ] Safe areas marked/applied
[ ] Grid applied (if needed for alignment)
[ ] Top app bar added (correct variant)
[ ] Scrollable content area created
[ ] All components used as instances (not copies)
[ ] Auto-layout applied to containers
[ ] Spacing uses 8px increments
[ ] Sample data populated from File 7
[ ] Text styles applied correctly
[ ] Color styles applied correctly
[ ] Bottom nav added (if applicable)
[ ] States created (loading, empty, error) if needed
[ ] Ready for prototyping connections
```

---

## 4. SAMPLE DATA POPULATION

### 4.1 Using File 7 Data in Figma

**Order Cards:**

When creating order list screens, use realistic data from File 7 Part 1:

**Example Order Card (Mobile - Member - Order History):**
- Reference: "REN20260321001" (JetBrains Mono, 14px)
- Recipient: "Maria Santos" (Be Vietnam Pro Medium, 14px)
- Route: "Bulacan → Makati" (Be Vietnam Pro Regular, 13px, gray)
- Date: "March 21, 2026" (Be Vietnam Pro Regular, 12px, gray)
- Status badge: "Delivered" (component instance, status variant)

**Create 5-10 order cards per screen** to show scrollable list

**Batch Cards:**

**Example Batch Card (Mobile - Admin - Batch Management):**
- Batch ID: "BATCH-BUL-001" (JetBrains Mono, 16px semibold)
- Hub badge: "Bulacan" (small pill, amber background)
- Delivery count: "8" (48px bold, red) + "deliveries" label
- Rider: "Rider: Marco Reyes (North QC, Bulacan)" (13px)
- VRP metrics: "25.3 km, ~3.5 hrs" with route icon
- Status badge: "Completed" (teal)

**Member/Rider Profile Data:**

**Example Member Card:**
- Avatar: Initials "JD" on colored circle (40px) - use Figma's text tool
- Name: "Juan Dela Cruz" (16px semibold)
- Phone: "+63 917 123 4567" (13px gray, phone icon)
- Email: "juan.delacruz@email.com" (13px gray, mail icon)
- Booking count: "45 bookings" (12px gray)
- Last activity: "Last booking: Mar 15" (11px light gray)
- Status badge: "Verified" (teal)

**Notification Messages:**

Use messages from File 7 Part 2 (when created), examples:

- "New booking from Juan Dela Cruz"
- "Rider 3 declined insertion request"
- "Delivery completed: REN20260321001"
- "Your account has been verified"

**Error Messages:**

Use from File 7 Part 2, examples:

- "We couldn't find that reference code"
- "This tracking link has expired"
- "Connection failed. Please check your internet."
- "Invalid email or password"

---

### 4.2 Creating Data Variations

**For Prototype Review, Create Multiple Screen States:**

**Dashboard:**
- Dashboard - Morning (greeting: "Good morning, Renier")
- Dashboard - Afternoon (greeting: "Good afternoon, Renier")
- Dashboard - With Pending Verifications (alert banner visible)
- Dashboard - No Pending Verifications (alert banner hidden)

**Order List:**
- Order History - With Orders (10 order cards)
- Order History - Empty State (empty state component)
- Order History - Loading (skeleton cards)

**Batch List:**
- Batch Management - Multiple Batches (6 batch cards)
- Batch Management - Single Batch
- Batch Management - Empty (no batches for selected date)

**Member List:**
- Member Management - All Verified (5 member cards, all verified)
- Member Management - With Pending (3 verified + 1 pending with alert banner)
- Member Management - Empty (no members)

---

### 4.3 Text Content Best Practices

**Use Realistic DCPH Items (from File 7):**
- ✅ "Hot Wheels 1:64 diecast cars (x5)"
- ✅ "Tomica Premium diecast (x3)"
- ✅ "Matchbox Superfast cars (x8)"
- ❌ "Package #1234"
- ❌ "Delivery items"

**Use Realistic Manila Addresses:**
- ✅ "123 Rizal St, Malolos, Bulacan 3000"
- ✅ "456 EDSA, Makati City 1234"
- ❌ "123 Main Street"
- ❌ "Sample Address"

**Use Filipino Names:**
- ✅ Juan Dela Cruz, Maria Santos, Pedro Reyes
- ❌ John Doe, Jane Smith

**Use +63 Phone Format:**
- ✅ +63 917 123 4567
- ❌ 09171234567 (without +63)
- ❌ (123) 456-7890 (US format)

**Use Consistent Date Format:**
- ✅ March 21, 2026 (spelled out)
- ✅ Mar 21, 2026 (abbreviated)
- ❌ 03/21/2026 (ambiguous MM/DD/YYYY vs DD/MM/YYYY)
- ❌ 2026-03-21 (ISO format, less friendly)

---

### 4.4 Image/Icon Assets

**Icons:**
- Source: Lucide Icons (https://lucide.dev) or Heroicons (https://heroicons.com)
- Size: 20px (small), 24px (default), 48px (large), 64px (empty states)
- Color: Use color styles, not hardcoded hex
- Format: SVG (keeps file size small, scales cleanly)

**Common Icons Needed:**
- Home, Grid, Bell, Settings (bottom nav)
- Package, Truck, User, Clock (status/content)
- Phone, Mail, MapPin, Calendar (info)
- ChevronRight, ChevronDown, X, Check (UI controls)
- Search, Filter, MoreVertical (actions)
- AlertCircle, AlertTriangle, Info (alerts)
- Camera, Upload, Download (media)

**POD Photos (Rider Screens):**
- Use placeholder images from Unsplash (e.g., delivered package photos)
- Size: 600px × 400px (landscape)
- Keep file size under 500KB per image

**Map Placeholders:**
- Use Google Maps Static API screenshot OR
- Create simple map illustration in Figma
- Size: 600px × 400px (landscape), 375px × 300px (mobile portrait)

**Avatars:**
- Use initials on colored circles (no photos needed)
- Colors: Rotate through Primary/Red, Accent/Teal, Secondary/Pink
- Size: 40px (list items), 80px (profile headers)

---

## PART 1 SUMMARY

**What You've Built:**
1. ✅ Organized Figma file structure (6 pages)
2. ✅ Complete design system (colors, text styles, grids)
3. ✅ Component library (buttons, inputs, cards, badges, nav, modals, loading/empty states)
4. ✅ Screen creation workflow (step-by-step example for Dashboard)
5. ✅ Data population strategy (using File 7 realistic data)

**Ready For Part 2:**
- Interactive prototype connections
- Animation setup using File 6 specs
- Key user flow implementations
- Developer handoff annotations
- Product review planning

---

# RENIER EXPRESS - FIGMA IMPLEMENTATION GUIDE (PART 2 of 2)
**Version:** 1.0  
**Part 2 Contains:** Interactive Prototype Setup, User Flow Implementation, Animation Specifications

---

## TABLE OF CONTENTS (Full Document)
**Part 1:**
1. Figma Setup & Organization
2. Component Library Creation
3. Screen Creation Workflow
4. Sample Data Population

**Part 2 (This File - Focused):**
5. Interactive Prototype Setup
6. Key User Flows Implementation
7. Animation Specifications

---

## 5. INTERACTIVE PROTOTYPE SETUP

### 5.1 Prototype Mode Basics

**Accessing Prototype Mode:**
- Click "Prototype" tab in right sidebar (next to "Design")
- Or use keyboard shortcut: Shift + E

**Connection Types:**
- **Navigate to:** Opens a new screen (most common)
- **Open overlay:** Shows modal/sheet on top of current screen
- **Close overlay:** Dismisses modal/sheet
- **Back:** Returns to previous screen
- **Scroll to:** Jumps to specific section on same screen

---

### 5.2 Screen Connection Map

**Admin Flow Connections:**

```
Login → Dashboard
Dashboard → Batch Management (via bottom nav OR quick action)
Dashboard → Member Management (via bottom nav)
Dashboard → Rider Management (via bottom nav)
Dashboard → Order Management (via bottom nav)
Dashboard → Settings (via app bar action)
Dashboard → Notifications (via bell icon OR bottom nav)

Batch Management → Generate Batches Step 1 (via FAB "+")
Generate Batches Step 1 → Generate Batches Step 2 (via "Continue")
Generate Batches Step 2 → Generate Batches Step 3 (auto after 6 sec OR instant)
Generate Batches Step 3 → Confirmation Modal (via "Confirm & Assign")
Confirmation Modal → Generate Batches Step 4 (via "Confirm")
Generate Batches Step 4 → Batch Management (via "View Batches")

Batch Management → Batch Detail (via batch card tap)
Batch Detail → Batch Editor (via "Edit Batch")
Batch Detail → Route Map (via "View Route" tab)

Member Management → Member Detail (via member card tap)
Member Detail → Verification Modal (via "Approve" or "Reject")
```

**Member Flow Connections:**

```
Login → Home
Home → Booking Form Step 1 (via "Book a Delivery" card)
Booking Form Step 1 → Address Selector Modal (via "Select Address")
Address Selector Modal → Google Maps Modal (via "+ Add New")
Google Maps Modal → Booking Form Step 1 (via "Confirm Address")
Booking Form Step 1 → Booking Form Step 2 (via "Continue")
Booking Form Step 2 → Booking Form Step 3 (via "Continue to Confirmation")
Booking Form Step 3 → Booking Success (via "Confirm Booking")
Booking Success → Order Tracking (via "Track This Order")

Home → Order Tracking (via active order card tap)
Order Tracking → Order Detail (already on same screen, just different sections)

Home → Order History (via bottom nav)
Order History → Order Tracking (via order card tap)

Home → Profile (via bottom nav)
Profile → Edit Profile (via "Edit Profile")
Profile → Saved Addresses (via "Saved Addresses")
Saved Addresses → Add Address Modal (via "+ Add New")
```

**Rider Flow Connections:**

```
Login → Today's Batches
Today's Batches → Route View (via batch card tap)
Route View → Stop Detail (expanded, same screen)
Route View → Map View (via toggle)
Route View → POD Capture (via "Mark as Delivered")
POD Capture → POD Review (via capture button)
POD Review → Route View (via "Submit Proof of Delivery")

Today's Batches → Delivery History (via drawer menu)
Today's Batches → Profile (via drawer menu)
Today's Batches → Notifications (via drawer menu)

Route View → Insertion Request Modal (triggered by notification)
Insertion Request Modal → Map Preview Modal (via "View on Map")
Insertion Request Modal → Route View (via "Accept" or "Decline")
```

**Buyer Flow Connections:**

```
Tracking Landing Page → Tracking Results (via "Track Delivery" button)
Tracking Results → POD Detail Modal (via "View POD" when delivered)
```

---

### 5.3 Creating Prototype Connections

**Step-by-Step: Connect Dashboard to Batch Management**

1. **Select trigger element:**
   - Click "Batch Management" tab in bottom nav on Dashboard screen

2. **In Prototype panel (right sidebar):**
   - Click "+" next to "Interactions"
   - Trigger: "On click" (default)
   - Action: "Navigate to"
   - Destination: Select "Mobile - Admin - Batch Management - Default"
   - Animation: "Instant" (for tab switches)
   - Click "Add interaction"

3. **Verify connection:**
   - Blue arrow should appear from Dashboard to Batch Management
   - Click "Present" (play icon) to test

**Step-by-Step: Create Modal Overlay**

**Example: Confirmation Modal on Batch Generation Step 3**

1. **Select trigger element:**
   - Click "Confirm & Assign" button on Generate Batches Step 3 screen

2. **In Prototype panel:**
   - Click "+" next to "Interactions"
   - Trigger: "On click"
   - Action: "Open overlay"
   - Destination: "Mobile - Admin - Confirmation Modal"
   - Position: "Center" (horizontal and vertical)
   - Close when clicking outside: Check (enabled)
   - Background: "Black" at 40% opacity
   - Animation: "Dissolve" (fade in), 250ms
   - Easing: "Ease out"

3. **On modal, create dismiss action:**
   - Select "Confirm" button on Confirmation Modal
   - Trigger: "On click"
   - Action: "Navigate to"
   - Destination: "Generate Batches Step 4"
   - Animation: "Smart animate", 300ms
   - (Note: This will close overlay AND navigate)

**Overlay Best Practices:**
- Modals: Center position, 40% black backdrop
- Bottom sheets: Bottom center position, 40% black backdrop
- Tooltips: Manual position near trigger element, no backdrop
- Always add "Close when clicking outside" for dismissible overlays

---

### 5.4 Navigation Patterns

**Forward Navigation (Drill Down):**
- Animation: "Move in" from right
- Duration: 300ms
- Easing: "Ease out"
- Example: Dashboard → Batch Detail

**Backward Navigation:**
- Animation: "Move out" to right
- Duration: 250ms
- Easing: "Ease in"
- Example: Batch Detail → Dashboard (via back button)

**Tab Switch (Same Level):**
- Animation: "Instant" or "Dissolve"
- Duration: 200ms (if dissolve)
- Easing: "Linear"
- Example: Home tab → Orders tab

**Modal/Overlay:**
- Animation: "Dissolve" (fade)
- Duration: 250ms
- Easing: "Ease out"
- Example: Opening confirmation modal

---

### 5.5 Prototype Settings

**Device & Starting Frame:**

1. **Click "Prototype" tab**


2. **Set starting frame:**
   - Click frame you want to start with (e.g., Login screen)
   - In Prototype panel: Check "Flow starting point"
   - Blue home icon appears on that frame

**Presentation Settings:**

1. **Background:**
   - None (shows transparent)
   - OR Solid color: `#F5F0F0` (light neutral background)

2. **Prototype settings:**

   - Show hotspot hints on click: Unchecked (cleaner)
   - Restart after inactivity: 5 minutes
   - Show Figma UI: Unchecked (full-screen)

---

## 6. KEY USER FLOWS IMPLEMENTATION

### 6.1 Admin Flow: Daily Batch Generation (4-Step Flow)

**Screens Needed:**
1. Mobile - Admin - Generate Batches Step 1 (Date Selection)
2. Mobile - Admin - Generate Batches Step 2 (Processing)
3. Mobile - Admin - Generate Batches Step 3 (Review)
4. Mobile - Admin - Confirmation Modal (Overlay)
5. Mobile - Admin - Generate Batches Step 4 (Success)

**Connections:**

**Step 1 → Step 2:**
- Trigger: "Continue" button
- Action: Navigate to
- Destination: Step 2
- Animation: Move in (right), 300ms, ease out

**Step 2 → Step 3:**
- Trigger: After delay (simulate processing)
- Action: Navigate to
- Destination: Step 3
- Animation: Move in (right), 300ms, ease out
- **Note:** In real app, this would be triggered by API completion. In Figma, use "After delay" interaction (set to 6000ms = 6 seconds) to simulate

**Alternative: Instant Step 2 → Step 3 for Quick Preview:**
- Add second interaction on Step 2 screen itself
- Trigger: "On click" (tap anywhere on screen)
- Action: Navigate to Step 3
- This allows you to skip the 6-second wait during a walkthrough

**Step 3 → Confirmation Modal:**
- Trigger: "Confirm & Assign" button
- Action: Open overlay
- Destination: Confirmation Modal
- Position: Center
- Close when clicking outside: Yes
- Background: Black 40%
- Animation: Dissolve, 250ms, ease out

**Confirmation Modal → Step 4:**
- Trigger: "Confirm" button on modal
- Action: Navigate to
- Destination: Step 4
- Animation: Smart animate, 300ms

**Step 4 → Batch Management:**
- Trigger: "View Batches" button
- Action: Navigate to
- Destination: Batch Management
- Animation: Move in (right), 300ms

**Creating the Processing Animation (Step 2):**

1. **Create 3 duplicate frames of Step 2:**
   - Step 2 - State 1: "Filtering orders by hub..."
   - Step 2 - State 2: "Running DBSCAN clustering..."
   - Step 2 - State 3: "Optimizing batches..."

2. **Connect them sequentially with delays:**
   - State 1 → State 2: After delay 2000ms, Smart animate
   - State 2 → State 3: After delay 2000ms, Smart animate
   - State 3 → Step 3: After delay 1000ms, Move in

**Result:** Text changes every 2 seconds, smooth transitions

---

### 6.2 Member Flow: Complete Booking (3-Step Form)

**Screens Needed:**
1. Mobile - Member - Booking Step 1 (Delivery Details)
2. Mobile - Member - Booking Step 2 (Date Selection)
3. Mobile - Member - Booking Step 3 (Confirmation)
4. Mobile - Member - Address Selector Modal (Overlay)
5. Mobile - Member - Google Maps Modal (Overlay)
6. Mobile - Member - Booking Success

**Connections:**

**Step 1 - Address Selection Interaction:**
- Trigger: "Select Pickup Address" button
- Action: Open overlay
- Destination: Address Selector Modal
- Position: Bottom center (bottom sheet style)
- Animation: Move in (bottom), 300ms

**Address Selector Modal - Add New:**
- Trigger: "+ Add New Address" button
- Action: Open overlay
- Destination: Google Maps Modal
- Position: Center
- Animation: Move in (right), 300ms
- **Note:** This opens modal on top of modal (stacked overlays)

**Google Maps Modal - Confirm:**
- Trigger: "Confirm Address" button
- Action: Close overlay (returns to Address Selector)
- Animation: Move out (right), 250ms

**Address Selector Modal - Select Address:**
- Trigger: Address card tap
- Action: Close overlay (returns to Step 1)
- Address now populated in Step 1 field
- **Note:** To simulate populated field, create two versions of Step 1:
  - Step 1 Empty (before address selection)
  - Step 1 Filled (after address selection)
- Address Selector closes and navigates to "Step 1 Filled"

**Step 1 → Step 2:**
- Trigger: "Continue" button
- Condition: All fields filled (use "Step 1 Filled" frame)
- Action: Navigate to
- Destination: Step 2
- Animation: Move in (right), 300ms

**Step 2 - Date Selection:**
- Trigger: Date cell tap (e.g., March 21)
- Action: Show variant change on same screen
- Component variant: "Selected" state (red border)
- Summary card appears below calendar (use "Show/Hide" interaction)

**Step 2 → Step 3:**
- Trigger: "Continue to Confirmation" button
- Action: Navigate to
- Destination: Step 3
- Animation: Move in (right), 300ms

**Step 3 → Booking Success:**
- Trigger: "Confirm Booking" button
- Action: Show loading state first (optional)
  - Use component variant change to "Loading" state (button with spinner)
  - After delay 2000ms, Navigate to Booking Success
- OR Direct navigation:
  - Action: Navigate to
  - Destination: Booking Success
  - Animation: Smart animate, 300ms

**Booking Success → Order Tracking:**
- Trigger: "Track This Order" button
- Action: Navigate to
- Destination: Order Tracking
- Animation: Move in (right), 300ms

**Progress Indicator Animation:**

To animate the progress dots (● ○ ○ → ● ● ○ → ● ● ●):

1. **Create progress component with variants:**
   - Variant 1: First dot filled (red), others outline (gray)
   - Variant 2: Two dots filled, one outline
   - Variant 3: All dots filled

2. **On each step screen, use correct variant:**
   - Step 1: Variant 1
   - Step 2: Variant 2
   - Step 3: Variant 3

3. **Use Smart Animate** between steps for smooth dot fill animation

---

### 6.3 Rider Flow: POD Capture

**Screens Needed:**
1. Mobile - Rider - Route View (with selected stop)
2. Mobile - Rider - POD Capture (Camera)
3. Mobile - Rider - POD Review (Photo preview)
4. Mobile - Rider - Route View Updated (stop marked delivered)

**Connections:**

**Route View → POD Capture:**
- Trigger: "Mark as Delivered" button on stop card
- Action: Navigate to
- Destination: POD Capture
- Animation: Move in (up), 300ms
- **Note:** Use "Move in" from bottom to simulate camera opening

**POD Capture - Take Photo:**
- Trigger: Capture button (red circle)
- Action: Navigate to
- Destination: POD Review
- Animation: Instant (with flash effect)
- **Flash effect:** Create white overlay frame between POD Capture and POD Review
  - Duration: 150ms
  - Opacity: 100% → 0%
  - This simulates camera flash

**Creating Flash Effect:**

1. **Create intermediate frame: "POD Capture - Flash"**
   - Duplicate POD Capture screen
   - Add white rectangle overlay (full screen, 100% opacity)
   - Position between POD Capture and POD Review

2. **Connection sequence:**
   - POD Capture → POD Capture Flash: Instant, 0ms
   - POD Capture Flash → POD Review: After delay 150ms, Dissolve

**POD Review - Submit:**
- Trigger: "Submit Proof of Delivery" button
- Action: Show loading state (component variant change)
- After delay 1000ms: Navigate to Route View Updated
- Animation: Move out (down), 250ms

**Route View Updated:**
- Stop card now shows:
  - Green left border (was amber)
  - "Delivered" badge (was "Out for Delivery")
  - "View POD" button appears
- Use component variant for stop card: "Delivered" state

---

### 6.4 Buyer Flow: Track via SMS Link

**Screens Needed:**
1. Desktop - Buyer - Tracking Landing (public page)
2. Desktop - Buyer - Tracking Results (with status stepper)
3. Desktop - Buyer - Tracking Results Delivered (with POD section)
4. Desktop - Buyer - POD Detail Modal (Overlay)

**Connections:**

**Landing Page → Tracking Results:**
- Trigger: "Track Delivery" button
- Condition: Valid reference code entered
- Action: Navigate to
- Destination: Tracking Results
- Animation: Move in (right), 300ms, ease out

**Show Different Tracking States:**

Create 3 versions of Tracking Results screen:

1. **Tracking Results - Confirmed:**
   - Status stepper: Steps 1-2 completed (green), step 3 active (red dot)
   - No ETA card
   - No map

2. **Tracking Results - Out for Delivery:**
   - Status stepper: Steps 1-9 completed, step 9 active
   - No ETA card surfaced in the current member implementation
   - Map visible (static route)

3. **Tracking Results - Delivered:**
   - Status stepper: All 13 steps completed (green)
   - POD section visible below stepper

**Tracking Results → POD Modal:**
- Trigger: POD photo tap
- Action: Open overlay
- Destination: POD Detail Modal
- Position: Center
- Background: Black 60%
- Animation: Dissolve + Scale (0.95 → 1.0), 250ms

**Auto-Refresh Simulation:**

To simulate real-time status updates:

1. **Add "After delay" interaction on Tracking Results screens:**
   - On "Tracking Results - Confirmed": After delay 5000ms, Navigate to "Tracking Results - Out for Delivery"
   - This simulates auto-refresh polling

2. **During the walkthrough:**
   - Wait 5 seconds on screen and it auto-updates
   - OR tap screen to skip wait (add second "On click" interaction)

---

### 6.5 Cross-Flow: Status Progression Animation

**Reviewing End-to-End Delivery Status Updates:**

**Create sequence of Order Tracking screens showing status progression:**

1. Order Tracking - Confirmed
2. Order Tracking - Batched
3. Order Tracking - Assigned
4. Order Tracking - Out for Delivery
5. Order Tracking - Delivered

**Connect with Smart Animate:**

Each screen → Next screen:
- Trigger: "On click" (tap anywhere) OR "After delay" (3000ms for automatic preview)
- Action: Navigate to
- Animation: Smart animate, 600ms
- Easing: Ease in-out

**Smart Animate Requirements for Status Stepper:**

To make stepper animate smoothly:

1. **Keep all elements consistently named across frames:**
   - Status Step 1, Status Step 2, etc.
   - Connecting Line 1-2, Connecting Line 2-3, etc.

2. **Use same layer structure in all frames:**
   - Don't add/remove layers, just change properties

3. **Change only these properties between frames:**
   - Step icon: Outline circle → Filled checkmark (component variant)
   - Step color: Gray → Green
   - Connecting line: Height 0% → 100%, Gray → Green
   - Active step indicator: Red dot position moves down

4. **Result:** Smooth animated progression as described in File 6 Part 3 (600ms cascade)

---

## 7. ANIMATION SPECIFICATIONS

### 7.1 Applying File 6 Animations in Figma

**Reference:** File 6 Part 3 Section 9 (Animation & Transition Specifications)

**Figma Animation Capabilities:**

Figma supports:
✅ Screen transitions (Move in/out, Dissolve, Instant)
✅ Smart Animate (for property changes: position, size, color, opacity, rotation)
✅ Overlays (modals, sheets)
✅ Component variant changes
✅ After delay triggers

Figma does NOT natively support:
❌ Continuous loops (spinner rotation)
❌ Complex physics (spring animations)
❌ Gesture-based (pull-to-refresh, swipe-to-delete) - can simulate with static frames
❌ Real-time interactions (form validation shake)

**Strategy:** 
- Implement what Figma supports directly
- Annotate complex animations for developers
- Use multi-frame sequences for loops/complex interactions

---

### 7.2 Screen Transitions (Implemented Directly)

**Forward Navigation:**
- Animation: "Move in" 
- Direction: From right
- Duration: 300ms (closest to 300ms in Figma: use "Slow" preset ~300ms)
- Easing: "Ease out"

**Example:**
- Dashboard → Batch Detail
- Select element on Dashboard that triggers navigation
- Prototype panel: Navigate to → Batch Detail → Move in → From right → Ease out → (~300ms duration slider)

**Backward Navigation:**
- Animation: "Move out"
- Direction: To right
- Duration: 250ms (use custom duration slider, set to 250ms)
- Easing: "Ease in"

**Example:**
- Back button on Batch Detail
- Prototype panel: Navigate to → Dashboard → Move out → To right → Ease in → 250ms

**Tab Switch:**
- Animation: "Instant" OR "Dissolve"
- Duration: 200ms (if using Dissolve)
- Easing: "Linear"

**Example:**
- Bottom nav tab
- Prototype panel: Navigate to → [Screen] → Instant (for immediate) OR Dissolve → Linear → 200ms

**Modal Open:**
- Animation: "Dissolve" (simulates fade + scale)
- Duration: 250ms
- Easing: "Ease out"
- Overlay: Yes
- Background: Black 40%

**Example:**
- "Confirm & Assign" button
- Prototype panel: Open overlay → [Modal] → Center → Dissolve → Ease out → 250ms

**Modal Close:**
- Animation: "Dissolve"
- Duration: 200ms
- Easing: "Ease in"

**Example:**
- "Cancel" button on modal
- Prototype panel: Close overlay → Dissolve → Ease in → 200ms

---

### 7.3 Smart Animate (Advanced)

**Use Smart Animate for:**
- Status stepper progression (connecting line fill, icon change)
- Button press (scale change)
- Card state change (border color morph)
- Loading → Content transition
- Progress indicator updates

**How Smart Animate Works:**

Figma automatically animates between two screens if:
1. Both screens have layers with **identical names**
2. Layer properties differ (position, size, color, opacity, rotation, etc.)
3. Animation is set to "Smart animate"

**Example: Status Stepper Progression**

**Screen A (Before):**
- Step 3 icon: Component variant "Outline" (gray circle)
- Connecting Line 3-4: Height 0px, Fill gray
- Step 4 icon: Component variant "Outline" (gray circle)

**Screen B (After):**
- Step 3 icon: Component variant "Checkmark" (green checkmark)
- Connecting Line 3-4: Height 100px, Fill green
- Step 4 icon: Component variant "Outline" (gray circle)

**Connection:**
- Screen A → Screen B
- Animation: Smart animate
- Duration: 600ms
- Easing: Ease out

**Result:** Line grows from top to bottom while changing color, icon smoothly transforms

**Example: Button Press Animation**

**Button Component Variants:**
- Default: Scale 100%, Opacity 100%
- Pressed: Scale 97%, Opacity 100%

**Prototype:**
- Trigger: "While pressing"
- Action: Change to → Pressed variant
- Animation: Smart animate, 100ms, Ease out
- On release: Returns to Default variant automatically

**Note:** "While pressing" creates temporary state change, returns on release

---

### 7.4 Component Variant Animations

**Toggle Switch:**

1. **Create toggle component with 2 variants:**
   - OFF: Knob left position, background gray
   - ON: Knob right position, background teal

2. **Make both variants identical in every other way:**
   - Same container size
   - Same knob size
   - Only position and color differ

3. **On screen, use toggle component instance**

4. **Create interaction:**
   - Trigger: "On click"
   - Action: "Change to" → ON variant (if currently OFF)
   - Animation: Smart animate, 250ms, Ease in-out

5. **Add reverse interaction:**
   - On the same instance
   - Trigger: "On click"
   - Action: "Change to" → OFF variant (if currently ON)

**Result:** Knob slides and background color morphs smoothly

**Checkbox Check:**

1. **Create checkbox component with 2 variants:**
   - Unchecked: Empty box, border gray
   - Checked: Filled box red, white checkmark visible

2. **Interaction:**
   - Trigger: "On click"
   - Action: "Change to" → Checked
   - Animation: Smart animate, 300ms, Ease out

**For checkmark draw-in effect:**
- Create intermediate frames with checkmark at different opacities:
  - Frame 1: Checkmark 0% opacity
  - Frame 2: Checkmark 50% opacity
  - Frame 3: Checkmark 100% opacity
- Connect with Smart animate, 100ms each
- Total: 300ms

---

### 7.5 Loading States

**Skeleton → Content:**

**Create two screens:**
1. Screen A - Loading: Skeleton cards visible
2. Screen B - Loaded: Real content visible

**Both screens have identical layout structure:**
- Same number of card containers
- Same positions
- Different: Skeleton vs real content

**Connection:**
- Screen A → Screen B
- Trigger: After delay 2000ms (simulates API load time)
- Animation: Smart animate, 300ms, Ease in-out

**Result:** Skeleton rectangles smoothly fade into real text/images

**Loading Spinner:**

Figma can't natively rotate continuously. **Solutions:**

**Option 1: Animated GIF**
- Create spinner GIF externally (After Effects, Lottie, etc.)
- Import into Figma as image
- Place on loading screen
- Annotate: "Rotates 360° continuously, 1000ms per cycle"

**Option 2: Static Spinner**
- Use static spinner icon (dashed circle)
- Annotate for developers: "Animated in code: 360° rotation, 1000ms loop, linear easing"

**Option 3: Multi-Frame Sequence**
- Create 8 frames with spinner at different rotation angles (0°, 45°, 90°, 135°, etc.)
- Connect with Smart animate, 125ms each (8 × 125ms = 1000ms full rotation)
- Loop back to first frame
- Result: Simulates rotation (limited, but illustrates the concept)

---

### 7.6 Simulating Complex Interactions

**Pull-to-Refresh (Not Natively Supported):**

**Create a static interaction sequence:**

1. **Screen 1:** List normal state
2. **Screen 2:** List pulled down 40px, arrow pointing down
3. **Screen 3:** List pulled down 60px, arrow rotated 180° (pointing up)
4. **Screen 4:** Arrow disappears, spinner appears
5. **Screen 5:** New content appears at top, list slides up

**Connections:**
- Screen 1 → Screen 2: On click, Smart animate, 150ms
- Screen 2 → Screen 3: On click, Smart animate, 100ms
- Screen 3 → Screen 4: On click, Dissolve, 200ms
- Screen 4 → Screen 5: After delay 1000ms, Move in (down), 200ms

**Annotation on Screen 1:**
"Pull-to-refresh: User pulls down >60px, arrow rotates, spinner appears, content refreshes. See screens 2-5 for sequence."

**Swipe-to-Delete (Not Natively Supported):**

**Create a static interaction sequence:**

1. **Screen 1:** Notification card normal
2. **Screen 2:** Card swiped left 40%, red delete button visible
3. **Screen 3:** Card swiped left 100%, fully revealing delete button
4. **Screen 4:** Card deleted, cards below move up

**Connections:**
- Screen 1 → Screen 2: On click, Smart animate, 150ms
- Screen 2 → Screen 3: On click, Smart animate, 150ms
- Screen 3 → Screen 4: On click (delete button), Smart animate, 300ms

**Annotation:**
"Swipe left to delete: Card slides revealing delete button. Tap delete to remove. Cards below shift up."

**Drag-and-Drop (Limited Support):**

**Figma supports "While hovering" but not "While dragging"**

**Create a static interaction sequence:**

1. **Screen 1:** Batch editor, cards in original order
2. **Screen 2:** Card 3 lifted (shadow, scale 1.05, slight tint)
3. **Screen 3:** Card 3 dragging, cards 4-5 shift down creating gap
4. **Screen 4:** Card 3 dropped in new position, all cards settled

**Connections:**
- Screen 1 → Screen 2: On click (card 3), Smart animate, 200ms
- Screen 2 → Screen 3: On click, Smart animate, 250ms
- Screen 3 → Screen 4: On click, Smart animate, 300ms

**Annotation:**
"Drag-and-drop re-arrange: Long-press 500ms, card lifts, drag to new position, other cards shift. See File 6 Part 3 Section 9.4."

---

### 7.7 Status Stepper Animation (Detailed)

**File 6 Part 3 Specification:**
- 600ms total, 4-step sequence
- Step 1 (0-150ms): Current step pulse
- Step 2 (150-350ms): Line fill
- Step 3 (350-500ms): Icon change
- Step 4 (500-600ms): New current indicator

**Figma Implementation (Simplified):**

**Cannot do exact 4-step cascade in Figma. Workaround: Single Smart Animate**

**Setup:**

**Screen A (Before):**
- Status Step 3: Component variant "Active" (red pulsing dot)
- Connecting Line 3-4: Height 0%, Fill gray (#E0D4D4)
- Status Step 4: Component variant "Upcoming" (gray outline circle)

**Screen B (After):**
- Status Step 3: Component variant "Completed" (green checkmark)
- Connecting Line 3-4: Height 100%, Fill green (#008474)
- Status Step 4: Component variant "Active" (red pulsing dot)

**Connection:**
- Screen A → Screen B
- Animation: Smart animate
- Duration: 600ms (matches spec)
- Easing: Ease out

**Result:** All changes happen simultaneously over 600ms. Not exact cascade but close approximation.

**For True Cascade (Advanced):**

Create 4 intermediate frames:

1. **Frame 1 (0ms):** Initial state
2. **Frame 2 (150ms):** Step 3 pulsed (scale 1.15 → 1.0)
3. **Frame 3 (350ms):** Line filled, Step 4 icon changed
4. **Frame 4 (500ms):** Step 4 active indicator appears
5. **Frame 5 (600ms):** Final state

**Connections:**
- Frame 1 → Frame 2: Smart animate, 150ms, ease out
- Frame 2 → Frame 3: Smart animate, 200ms, ease out
- Frame 3 → Frame 4: Smart animate, 150ms, ease out
- Frame 4 → Frame 5: Smart animate, 100ms, ease out

**Note:** This is very manual and only needed for a high-fidelity prototype review. For most purposes, a single 600ms Smart Animate is sufficient.

---

### 7.8 Micro-Interactions

**Badge Pulse:**

**Create component with 2 keyframes:**
- Keyframe A: Scale 100%
- Keyframe B: Scale 110%

**Connection:**
- Keyframe A → Keyframe B: Smart animate, 750ms, ease in-out
- Keyframe B → Keyframe A: Smart animate, 750ms, ease in-out
- Total cycle: 1500ms

**Limitation:** Cannot auto-loop in Figma. 

**Workaround:**
- Manually connect 4-6 cycles (A→B→A→B→A→B)
- OR Use animated GIF
- OR Annotate: "Pulse animation: Scale 1.0 → 1.1 → 1.0, 1500ms loop, continuous"

**Button Glow (Delivery Completion Status):**

**Create button component with 2 variants:**
- Variant A: Shadow blur 0px, spread 0px, scale 100%
- Variant B: Shadow blur 8px, spread 4px, color red (#D33F49) 30% opacity, scale 105%

**Connection:**
- Trigger: "While hovering" (simulates attention-grabbing pulse)
- Action: Change to → Variant B
- Animation: Smart animate, 500ms, ease in-out

**Note:** In real app, this would continuously pulse. In Figma, only triggers on hover.

**Camera Flash (POD Capture):**

**Create 3 frames:**
1. POD Capture (normal)
2. POD Flash (full white overlay)
3. POD Review (captured photo)

**Connections:**
- Frame 1 → Frame 2: Instant (0ms)
- Frame 2 → Frame 3: Dissolve, 150ms, linear

**White overlay on Frame 2:**
- Rectangle: 375 × 812px
- Fill: White (#FFFFFF)
- Opacity: 100%

**Result:** Instant white flash for 150ms, then fades to review screen

---

### 7.9 Form Validation (Limited in Figma)

**Error State with Shake:**

**Create 5 frames showing shake positions:**
1. Input field at 0px (center)
2. Input field at +3px (right)
3. Input field at -3px (left)
4. Input field at +3px (right)
5. Input field at 0px (center)

**Connections:**
- Frame 1 → Frame 2: Smart animate, 100ms, linear
- Frame 2 → Frame 3: Smart animate, 100ms, linear
- Frame 3 → Frame 4: Smart animate, 100ms, linear
- Frame 4 → Frame 5: Smart animate, 100ms, linear
- Total: 400ms shake

**Simultaneously:**
- Border color: Gray → Red (component variant change)
- Error message: Opacity 0% → 100% (fades in)

**Trigger:**
- User taps "Submit" button on form with invalid input
- Navigate to Frame 1 of shake sequence

**Success State:**

**Create input component with variants:**
- Error: Red border, shake animation
- Success: Light green tint (#E0F5F2), green checkmark icon right

**Trigger:**
- User corrects input
- Component changes to "Success" variant
- Animation: Smart animate, 300ms

---

### 7.10 Animation Reference Quick Guide

**For Quick Implementation During Prototyping:**

| Interaction | Animation | Duration | Easing | Notes |
|-------------|-----------|----------|--------|-------|
| Screen forward | Move in (right) | 300ms | Ease out | Standard navigation |
| Screen back | Move out (right) | 250ms | Ease in | Back button |
| Tab switch | Instant or Dissolve | 200ms | Linear | Bottom nav |
| Modal open | Dissolve + Overlay | 250ms | Ease out | Center position |
| Modal close | Dissolve | 200ms | Ease in | - |
| Button press | Variant change (scale 97%) | 100ms | Ease out | While pressing |
| Toggle switch | Smart animate | 250ms | Ease in-out | Knob slide + color |
| Checkbox | Smart animate | 300ms | Ease out | Fill + checkmark |
| Status stepper | Smart animate | 600ms | Ease out | Line + icon + color |
| Loading → Content | Smart animate | 300ms | Ease in-out | Skeleton fade |
| Success/Error state | Component variant | 300ms | Ease out | Color + icon change |

---

## PART 2 SUMMARY

**What You've Implemented:**
1. ✅ Complete prototype connection map for all 4 user roles
2. ✅ Step-by-step instructions for key user flows:
   - Admin: 4-step batch generation
   - Member: 3-step booking form
   - Rider: POD capture flow
   - Buyer: Token-based tracking
3. ✅ Animation specifications mapped from File 6 to Figma capabilities
4. ✅ Workarounds for Figma's animation limitations
5. ✅ Smart Animate techniques for advanced effects
6. ✅ Quick reference guide for common interactions

**Ready For:**
- Full prototype interaction review
- Product readiness walkthrough
- Developer handoff (Part 1 + Part 2 provide complete specs)

**For Product Review:**
- Use the "Prototype Flows" page to create a streamlined walkthrough path
- Practice navigation between key screens
- Prepare to explain animations that are annotated (not fully implemented)
- Show variant changes and Smart Animate in action

---

**END OF PART 2**

**FIGMA IMPLEMENTATION GUIDE COMPLETE**

**Combined with Part 1, you now have:**
- Complete design system setup
- Full component library
- All screens documented
- Interactive prototype connections
- Animation specifications
- Ready for stakeholder review
