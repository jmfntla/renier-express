

# RENIER EXPRESS - FIGMA IMPLEMENTATION GUIDE (PART 2 of 2)
**Version:** 1.0  
**Part 2 Contains:** Interactive Prototype Setup, User Flow Implementation, Animation Specifications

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



1. **Set starting frame:**
   - Click frame you want to start with (e.g., Login screen)
   - In Prototype panel: Check "Flow starting point"
   - Blue home icon appears on that frame

**Presentation Settings:**

1. **Background:**
   - None (shows transparent)
   - OR Solid color: `#F5F0F0` (light neutral background)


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
