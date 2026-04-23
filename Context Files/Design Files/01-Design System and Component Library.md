# RENIER EXPRESS - DESIGN SYSTEM & COMPONENT LIBRARY

**Version:** 1.0
**Design Reference:** Kindred Courier / Neighborly Courier Style System
**Platform:** Mobile-First (Flutter) + Web (Next.js)

---

## TABLE OF CONTENTS

1. [Color Palette](#1-color-palette)
2. [Typography](#2-typography)
3. [Spacing & Layout](#3-spacing--layout)
4. [Component Library](#4-component-library)
5. [Icons & Illustrations](#5-icons--illustrations)
6. [Mobile-First Principles](#6-mobile-first-principles)

---

## 1. COLOR PALETTE

### 1.1 Primary Colors

**Primary Red**

| Property | Value |
|----------|-------|
| HEX | `#D33F49` |
| RGB | `rgb(211, 63, 73)` |
| Use | Primary actions, branding, CTA buttons, active states |

Variants:

| Variant | Value |
|---------|-------|
| Hover | `#E85D6A` |
| Pressed | `#B32D38` |
| Background Tint | `#FADBDD` |

---

**Secondary Pink/Beige**

| Property | Value |
|----------|-------|
| HEX | `#FADBDD` |
| RGB | `rgb(250, 219, 221)` |
| Use | Background surfaces, soft highlights, secondary containers |

Variants:

| Variant | Value |
|---------|-------|
| Light | `#FEF3F4` |
| Medium | `#F5C5C8` |
| Dark | `#E8B8BB` |

---

### 1.2 Accent Colors

**Accent Teal (Success)**

| Property | Value |
|----------|-------|
| HEX | `#008474` |
| RGB | `rgb(0, 132, 116)` |
| Use | Success states, delivered status, positive confirmations |

Variants:

| Variant | Value |
|---------|-------|
| Light | `#00A893` |
| Dark | `#006B5E` |
| Background Tint | `#E0F5F2` |

---

**Accent Amber (In Progress)**

| Property | Value |
|----------|-------|
| HEX | `#F59E0B` |
| RGB | `rgb(245, 158, 11)` |
| Use | In-transit states, warnings, progress indicators |

Variants:

| Variant | Value |
|---------|-------|
| Light | `#FBBF24` |
| Dark | `#D97706` |
| Background Tint | `#FEF3C7` |

---

### 1.3 Neutral Palette

**Background & Surface Colors**

| Name | Value |
|------|-------|
| Neutral Base (Main Background) | `#FEFCFC` |
| Surface White | `#FFFFFF` |
| Surface Light | `#F9F7F7` |

**Text Colors**

| Name | Value |
|------|-------|
| Text Primary (Headings) | `#3D2424` |
| Text Secondary (Body) | `#7A6363` |
| Text Tertiary (Captions) | `#B8A8A8` |
| Text Disabled | `#D4CACA` |
| Text Inverted | `#FFFFFF` (on dark backgrounds) |

**Border Colors**

| Name | Value |
|------|-------|
| Border Light | `#F0E8E8` |
| Border Medium | `#E0D4D4` |
| Border Strong | `#C8BCBC` |
| Border Dark | `#7A6363` |

---

### 1.4 Semantic Status Colors (13 Delivery Statuses)

Delivery progress uses 13 statuses total:
- 9 core linear statuses: Order Placed, Confirmed, Batched, Assigned, Picked Up, In Transit, Arrived at Hub, Out for Delivery, Delivered
- 4 scenario-specific optional statuses: Failed Attempt, Rescheduled, Returned to Sender, Cancelled

| Status | Color |
|--------|-------|
| Order Placed | `#D33F49` (Primary Red) |
| Confirmed | `#D33F49` (Primary Red) |
| Batched | `#B8A8A8` (Neutral Gray) |
| Assigned | `#7A6363` (Medium Gray) |
| Picked Up | `#F59E0B` (Amber) |
| In Transit | `#F59E0B` (Amber) |
| Arrived at Hub | `#F59E0B` (Amber) |
| Out for Delivery | `#D33F49` (Primary Red — Active) |
| Delivered | `#008474` (Teal — Success) |
| Failed Attempt | `#B32D38` (Dark Red) |
| Rescheduled | `#E85D6A` (Light Red) |
| Returned to Sender | `#B32D38` (Dark Red) |
| Cancelled | `#B8A8A8` (Neutral Gray) |

---

## 2. TYPOGRAPHY

### 2.1 Font Families

**Heading Font: Plus Jakarta Sans**

- Source: Google Fonts
- Weights: Medium (500), SemiBold (600), Bold (700), ExtraBold (800)
- Characteristics: Geometric, modern, friendly
- Use: All headings, button text, emphasis

**Body Font: Be Vietnam Pro**

- Source: Google Fonts
- Weights: Regular (400), Medium (500), SemiBold (600)
- Characteristics: Clean, readable, professional
- Use: Body text, form labels, descriptions, captions

**Monospace Font: JetBrains Mono**

- Source: Google Fonts
- Weight: Regular (400)
- Use: Delivery reference codes ONLY (e.g., `REN20260320001`)

---

### 2.2 Type Scale (Mobile-First)

#### Mobile (< 640px)

| Style | Font | Size | Line Height | Use |
|-------|------|------|-------------|-----|
| Display Large (Hero) | Plus Jakarta Sans ExtraBold | 32px | 40px | Landing page hero, splash screens |
| Heading 1 (H1) | Plus Jakarta Sans Bold | 24px | 32px | Screen titles |
| Heading 2 (H2) | Plus Jakarta Sans SemiBold | 20px | 28px | Section headers, card titles |
| Heading 3 (H3) | Plus Jakarta Sans SemiBold | 18px | 24px | Sub-section headers |
| Body Large | Be Vietnam Pro Regular | 16px | 24px | Primary body text, important descriptions |
| Body Regular | Be Vietnam Pro Regular | 14px | 20px | Standard body text, form field text |
| Body Small | Be Vietnam Pro Regular | 12px | 16px | Captions, metadata, timestamps, helper text |
| Label Medium | Be Vietnam Pro Medium | 14px | 20px | Form labels, list item labels |
| Label Small | Be Vietnam Pro Medium | 12px | 16px | Small labels, tags, badges |
| Button Text | Plus Jakarta Sans SemiBold | 16px | 24px | All button labels |
| Reference Code | JetBrains Mono Regular | 14px | 20px | Delivery reference codes (letter-spacing: 0.5px) |

#### Desktop (> 1024px)

| Style | Size | Line Height |
|-------|------|-------------|
| Display Large | 48px | 56px |
| Heading 1 | 32px | 40px |
| Heading 2 | 24px | 32px |
| Heading 3 | 20px | 28px |
| Body Large | 18px | 28px |
| Body Regular | 16px | 24px |
| Body Small | 14px | 20px |

---

### 2.3 Typography Usage Guidelines

**Do's:**
- Use Plus Jakarta Sans for all headings and emphasis
- Use Be Vietnam Pro for all body text and labels
- Maintain consistent line heights for readability
- Use JetBrains Mono ONLY for reference codes

**Don'ts:**
- Don't mix heading fonts (stick to Plus Jakarta Sans)
- Don't use JetBrains Mono for anything except reference codes
- Don't go below 12px font size on mobile
- Don't use more than 3 font weights per font family

---

## 3. SPACING & LAYOUT

### 3.1 Spacing Scale (8px Base Unit)

| Token | Value | Description |
|-------|-------|-------------|
| `4xs` | 2px | Minimal spacing, tight elements |
| `3xs` | 4px | Icon padding, compact spacing |
| `2xs` | 8px | Base unit, tight spacing |
| `xs` | 12px | Small spacing |
| `sm` | 16px | Standard spacing, card padding |
| `md` | 24px | Medium spacing, section gaps |
| `lg` | 32px | Large spacing, major sections |
| `xl` | 48px | Extra large spacing |
| `2xl` | 64px | Screen top/bottom padding |
| `3xl` | 96px | Hero section spacing |

---

### 3.2 Layout Grid

**Mobile (< 640px)**

| Property | Value |
|----------|-------|
| Margins | 16px (left/right) |
| Columns | 4 |
| Gutter | 16px |
| Container Max Width | 100% − 32px |

**Tablet (640px – 1024px)**

| Property | Value |
|----------|-------|
| Margins | 24px |
| Columns | 8 |
| Gutter | 24px |
| Container Max Width | 976px |

**Desktop (> 1024px)**

| Property | Value |
|----------|-------|
| Margins | 32px |
| Columns | 12 |
| Gutter | 24px |
| Container Max Width | 1200px |
| Content Max Width | 1440px (centered) |

---

### 3.3 Safe Areas & Navigation

**Mobile Safe Areas**

| Area | iOS | Android |
|------|-----|---------|
| Top | 44px (notch) | 24px (status bar) |
| Bottom | 34px (home indicator) | 0px |
| App Bar Height | 56px | 56px |
| Bottom Navigation Height | 56px | 56px |
| FAB | 56px × 56px | 56px × 56px |

FAB position: 16px from bottom-right corner.

---

### 3.4 Component Spacing Standards

**Card Internal Padding**

| Size | Padding |
|------|---------|
| Small | 12px |
| Standard | 16px |
| Large | 24px |

**Section Spacing**

| Context | Value |
|---------|-------|
| Between sections (same screen) | 24px |
| Between major sections | 32px |
| Screen top padding | 16px |
| Screen bottom padding | 24px |

**Form Spacing**

| Context | Value |
|---------|-------|
| Between form fields | 16px |
| Between form sections | 24px |
| Label to input gap | 6px |
| Input to helper text gap | 4px |

---

## 4. COMPONENT LIBRARY

### 4.1 Buttons

#### 4.1.1 Primary Button (Red)

| Property | Value |
|----------|-------|
| Background | `#D33F49` |
| Text Color | `#FFFFFF` |
| Border Radius | 12px |
| Height | 48px (mobile) / 44px (desktop) |
| Padding | 24px horizontal, 12px vertical |
| Font | Plus Jakarta Sans SemiBold, 16px |
| Shadow | `0px 2px 4px rgba(211, 63, 73, 0.2)` |

**States**

| State | Style |
|-------|-------|
| Default | `#D33F49`, shadow-sm |
| Hover | `#E85D6A`, shadow-md |
| Pressed | `#B32D38`, no shadow |
| Disabled | `#F0E8E8` bg, `#B8A8A8` text |

**Variants:** Full Width, Compact (40px height, 16px horizontal padding), With Icon (20px icon, 8px gap), Loading (spinner + faded text)

**Usage:** Primary actions ("Confirm Booking", "Login", "Submit POD"). One primary button per screen maximum. Place at bottom of forms or modals.

---

#### 4.1.2 Secondary Button (Outlined)

| Property | Value |
|----------|-------|
| Background | Transparent |
| Border | 2px solid `#D33F49` |
| Text Color | `#D33F49` |
| Border Radius | 12px |
| Height | 48px (mobile) / 44px (desktop) |

**States**

| State | Style |
|-------|-------|
| Default | `#D33F49` border + text |
| Hover | `#FEF3F4` bg, `#E85D6A` border |
| Pressed | `#FADBDD` bg, `#B32D38` border |
| Disabled | `#E0D4D4` border, `#B8A8A8` text |

**Usage:** Secondary actions ("Cancel", "Back", "Skip"). Pair with Primary button — Secondary on left, Primary on right.

---

#### 4.1.3 Tertiary Button (Text Only)

| Property | Value |
|----------|-------|
| Background | Transparent |
| Text Color | `#D33F49` |
| Padding | 8px 12px |

**Usage:** Low-priority actions ("Learn More", "Forgot Password"). Inline text links.

---

#### 4.1.4 Icon Button

| Property | Value |
|----------|-------|
| Size | 40px × 40px |
| Background | Transparent (default) |
| Icon Size | 20px |

**States**

| State | Style |
|-------|-------|
| Default | Transparent bg, `#7A6363` icon |
| Hover | `#F9F7F7` bg, `#3D2424` icon |
| Pressed | `#F0E8E8` bg |
| Active | `#D33F49` bg, `#FFFFFF` icon |
| Disabled | `#D4CACA` icon |

**Usage:** Navigation (Back, Close, Menu), Actions (Edit, Delete, More).

---

#### 4.1.5 Floating Action Button (FAB)

| Property | Value |
|----------|-------|
| Size | 56px × 56px (circular) |
| Background | `#D33F49` |
| Icon Size | 24px |
| Shadow | `0px 4px 12px rgba(211, 63, 73, 0.3)` |
| Position | Fixed bottom-right, 16px from edges |

**States**

| State | Style |
|-------|-------|
| Default | `#D33F49`, shadow-lg |
| Hover | `#E85D6A`, shadow-xl, scale(1.05) |
| Pressed | `#B32D38`, shadow-md, scale(0.95) |

**Usage:**
- Member Home: "New Booking" (+ icon)
- Admin Dashboard: "Generate Batches" (grid icon)

---

### 4.2 Input Fields

#### 4.2.1 Text Input

| Property | Value |
|----------|-------|
| Height | 48px |
| Background | `#FFFFFF` |
| Border | 1px solid `#E0D4D4` |
| Border Radius | 12px |
| Padding | 12px 16px |
| Font | Be Vietnam Pro Regular, 16px |
| Text Color | `#3D2424` |

**States**

| State | Style |
|-------|-------|
| Default | Border `#E0D4D4` |
| Focus | Border `#D33F49`, ring-2 `#FADBDD` |
| Error | Border `#B32D38`, ring-2 `#FADBDD` |
| Success | Border `#008474`, ring-2 `#E0F5F2` |
| Disabled | `#F9F7F7` bg, `#B8A8A8` text, `#F0E8E8` border |

**Labels & Helper Text**

| Element | Style |
|---------|-------|
| Label | Be Vietnam Pro Medium, 14px, `#3D2424`, margin-bottom 6px |
| Placeholder | Be Vietnam Pro Regular, 16px, `#B8A8A8` |
| Helper Text | Be Vietnam Pro Regular, 12px, `#7A6363`, margin-top 4px |
| Error Message | Be Vietnam Pro Regular, 12px, `#B32D38`, margin-top 4px, ⚠️ icon |

**Variants:** With Left Icon, With Right Icon, With Character Counter

---

#### 4.2.2 Search Input

Same base as Text Input with:
- Left icon: Search (20px), `#7A6363`, 12px from left edge
- Placeholder: "Search..."
- Clear button (×) appears when text is entered

---

#### 4.2.3 Dropdown / Select

Same base as Text Input with right chevron icon (16px, `#7A6363`).

**Dropdown Menu**

| Property | Value |
|----------|-------|
| Background | `#FFFFFF` |
| Border | 1px solid `#E0D4D4` |
| Border Radius | 12px |
| Shadow | `0px 4px 12px rgba(61, 36, 36, 0.1)` |
| Max Height | 240px (scrollable) |
| Item Height | 40px |

**Menu Item States**

| State | Style |
|-------|-------|
| Default | Transparent |
| Hover | `#F9F7F7` |
| Selected | `#FADBDD` bg, `#D33F49` text, checkmark right |
| Disabled | `#B8A8A8` text |

---

#### 4.2.4 Date Picker (Calendar Grid)

**Modal Container (Mobile)**
- Full-width bottom sheet
- Background: `#FFFFFF`
- Border radius top: 24px
- Padding: 24px
- Max height: 80vh

**Calendar Header**
- Month/Year: Plus Jakarta Sans SemiBold, 18px, `#3D2424`
- Prev/Next arrows: 32px × 32px icon buttons

**Date Cell States**

| State | Style |
|-------|-------|
| Today (unselected) | Border `#D33F49`, text `#D33F49` |
| Selected | `#D33F49` bg, `#FFFFFF` text, border-radius 8px |
| Available | White bg, green 4px dot below |
| Partial Capacity | White bg, amber 4px dot below |
| Full Capacity | `#F9F7F7` bg, `#B8A8A8` text, strikethrough, not clickable |
| Past Date | `#D4CACA` text, not clickable |

**Capacity Legend**

| Label | Style |
|-------|-------|
| "Available" | `#E0F5F2` bg, `#008474` text |
| "Filling Up" | `#FEF3C7` bg, `#F59E0B` text |
| "Full" | `#FADBDD` bg, `#B32D38` text |

---

#### 4.2.5 Textarea

Same base as Text Input with:
- Min height: 96px (4 rows)
- Max height: 200px
- Resize: Vertical only (web)
- Character counter bottom-right: Be Vietnam Pro Regular, 12px, `#7A6363` → turns `#B32D38` when over limit

**Usage:** Item description, POD remarks, notes, failure reason.

---

### 4.3 Cards

#### 4.3.1 Standard Card

| Property | Value |
|----------|-------|
| Background | `#FFFFFF` |
| Border Radius | 16px |
| Shadow | `0px 1px 3px rgba(61, 36, 36, 0.08)` |
| Padding | 16px |

**States**

| State | Style |
|-------|-------|
| Default | shadow-sm |
| Hover (clickable) | shadow-md, 1px `#F0E8E8` border, scale(1.01) |
| Selected | 2px `#D33F49` border, `#FADBDD` shadow |
| Pressed | scale(0.99) |

---

#### 4.3.2 Summary Card (Dashboard)

Extends Standard Card with:

| Element | Style |
|---------|-------|
| Icon | 48px × 48px, colored circular background |
| Label | Be Vietnam Pro Medium, 12px, `#7A6363` |
| Value | Plus Jakarta Sans Bold, 24px, `#3D2424` |
| Trend (optional) | Arrow icon + percentage, 12px, colored |
| Min Height | 120px |

**Icon Background Colors**

| Metric | Color |
|--------|-------|
| Total Deliveries | `#FADBDD` (light red) |
| Active Batches | `#FEF3C7` (light amber) |
| Available Riders | `#E0F5F2` (light teal) |
| Pending Bookings | `#F9F7F7` (light gray) |

---

#### 4.3.3 Order Card

Extends Standard Card with:
- Border left: 4px solid (status color)
- Min height: 140px

**Layout (vertical stack, 8px gaps)**

| Row | Content |
|-----|---------|
| Header | Reference code (JetBrains Mono, 14px) + Status badge |
| Pickup | Icon + "From:" label + truncated address |
| Dropoff | Icon + "To:" label + truncated address |
| Footer | Date (left) + Recipient (right), both 12px, `#7A6363` |

---

#### 4.3.4 Batch Card (Admin)

Extends Standard Card with:
- Min height: 160px

**Layout**

| Element | Style |
|---------|-------|
| Batch ID | Plus Jakarta Sans SemiBold, 16px, `#3D2424` |
| Hub Badge | Bulacan or Makati badge |
| Delivery Count | Plus Jakarta Sans Bold, 32px, `#D33F49` + "deliveries" label (14px, `#7A6363`) |
| Suggested Rider | 24px avatar/icon + Be Vietnam Pro Medium, 14px name |
| Status Badge | Bottom-right |

---

### 4.4 Badges & Pills

#### 4.4.1 Status Badge

| Property | Value |
|----------|-------|
| Height | 24px |
| Padding | 4px 12px |
| Border Radius | 12px (pill) |
| Font | Be Vietnam Pro Medium, 12px |

**Status-Specific Styles**

| Status | Background | Text |
|--------|------------|------|
| Order Placed | `#FADBDD` | `#D33F49` |
| Confirmed | `#FADBDD` | `#D33F49` |
| Batched | `#F9F7F7` | `#7A6363` |
| Assigned | `#F9F7F7` | `#7A6363` |
| Picked Up | `#FEF3C7` | `#F59E0B` |
| In Transit | `#FEF3C7` | `#F59E0B` |
| Arrived at Hub | `#FEF3C7` | `#F59E0B` |
| Out for Delivery | `#FADBDD` | `#D33F49` |
| Delivered | `#E0F5F2` | `#008474` |
| Failed Attempt | `#FADBDD` | `#B32D38` |
| Rescheduled | `#FEF3F4` | `#E85D6A` |
| Returned to Sender | `#FADBDD` | `#B32D38` |
| Cancelled | `#F9F7F7` | `#B8A8A8` |

---

#### 4.4.2 Hub Badge

| Hub | Background | Text | Border Radius |
|-----|------------|------|---------------|
| Bulacan | `#E0F5F2` | `#008474` | 4px |
| Makati | `#FEF3C7` | `#F59E0B` | 4px |

Font: Be Vietnam Pro Medium, 11px. Height: 20px. Padding: 2px 8px.

---

#### 4.4.3 Priority Badge

| Type | Background | Text | Note |
|------|------------|------|------|
| Standard | `#F9F7F7` | `#7A6363` | — |
| Priority | `#FADBDD` | `#D33F49` | ⚡ icon prefix |

---

#### 4.4.4 Notification Badge (Count)

| Property | Value |
|----------|-------|
| Size | 18px × 18px (min) |
| Background | `#D33F49` |
| Text | `#FFFFFF`, Plus Jakarta Sans Bold, 11px |
| Border Radius | 9px (circular) |
| Position | Top-right of parent, −4px offset |

| Count Range | Shape |
|-------------|-------|
| 1–9 | Circular |
| 10–99 | Oval, min 24px width |
| 100+ | Shows "99+" |

---

### 4.5 Modals & Sheets

#### 4.5.1 Bottom Sheet (Mobile)

| Property | Value |
|----------|-------|
| Background | `#FFFFFF` |
| Border Radius Top | 24px |
| Shadow | `0px -4px 24px rgba(61, 36, 36, 0.12)` |
| Max Height | 90vh |
| Handle Bar | 40px × 4px, `#E0D4D4`, centered, margin 12px auto |
| Padding | 24px sides, 20px top, 24px bottom |
| Backdrop | `rgba(61, 36, 36, 0.4)`, blur(4px) |

**Animation:** Slide up from bottom, 300ms ease-out. Dismiss by swipe down or tap backdrop.

**Usage:** Confirmation dialogs, action sheets, date picker, form submissions, POD preview.

---

#### 4.5.2 Full Screen Modal (Mobile)

| Property | Value |
|----------|-------|
| Background | `#FEFCFC` |
| Header Height | 56px |
| Header Border | 1px solid `#F0E8E8` |
| Title | Plus Jakarta Sans SemiBold, 18px |

**Animation:** Slide in from right, 300ms ease-out.

**Usage:** Batch detail editor, member detail view, settings pages, full forms.

---

#### 4.5.3 Alert Dialog (Confirmation)

| Property | Value |
|----------|-------|
| Width | 90vw (mobile), max 400px |
| Background | `#FFFFFF` |
| Border Radius | 16px |
| Padding | 24px |
| Shadow | `0px 8px 24px rgba(61, 36, 36, 0.16)` |
| Backdrop | `rgba(61, 36, 36, 0.5)` |

**Layout**

| Element | Style |
|---------|-------|
| Icon (optional) | 48px, contextual color |
| Title | Plus Jakarta Sans SemiBold, 18px, `#3D2424`, margin-bottom 8px |
| Message | Be Vietnam Pro Regular, 14px, `#7A6363`, line-height 20px, margin-bottom 24px |
| Actions | Horizontal row, 12px gap; Secondary left, Primary right; full width on mobile if stacked |

---

### 4.6 Navigation

#### 4.6.1 Bottom Navigation Bar (Mobile)

| Property | Value |
|----------|-------|
| Height | 56px |
| Background | `#FFFFFF` |
| Border Top | 1px solid `#F0E8E8` |
| Safe Area Padding Bottom | 34px (iOS) / 0px (Android) |

**Tab Item States**

| State | Icon | Label | Extra |
|-------|------|-------|-------|
| Inactive | 24px, `#7A6363` | Be Vietnam Pro Medium, 11px, `#7A6363` | — |
| Active | 24px, `#D33F49` | Be Vietnam Pro SemiBold, 11px, `#D33F49` | 3px top indicator bar, `#D33F49` |

**Tab Sets by Role**

| Role | Tabs |
|------|------|
| Admin | Dashboard, Manage, Notifications, Settings |
| Member | Home, Orders, Notifications, Profile |
| Rider | Home, Deliveries, Notifications, Profile |

---

#### 4.6.2 Top App Bar (Mobile)

| Property | Value |
|----------|-------|
| Height | 56px |
| Background | `#FFFFFF` |
| Border Bottom | 1px solid `#F0E8E8` |
| Padding | 0px 16px |
| Safe Area Top | 44px (iOS) / 24px (Android) |
| Left | Back/Menu icon button (40px × 40px) |
| Center | Plus Jakarta Sans SemiBold, 18px, `#3D2424`, truncated |
| Right | Action icon buttons (40px × 40px each) |

**Variants:** Default, Transparent (for scrolling screens), Elevated (on scroll, shadow-sm).

---

#### 4.6.3 Side Navigation (Web/Desktop)

| Property | Value |
|----------|-------|
| Width | 240px (collapsed: 72px) |
| Background | `#FFFFFF` |
| Border Right | 1px solid `#F0E8E8` |
| Height | 100vh |
| Item Height | 48px |
| Item Padding | 12px 16px |

**Nav Item States**

| State | Style |
|-------|-------|
| Inactive | `#7A6363` icon + text |
| Hover | `#F9F7F7` bg |
| Active | `#FADBDD` bg, `#D33F49` icon + text, 3px left border `#D33F49` |

**Collapsed State:** 72px width, labels hidden, icons centered, tooltip on hover.

---

### 4.7 Notifications & Toasts

#### 4.7.1 Toast Notification (Temporary)

| Property | Value |
|----------|-------|
| Width | `calc(100vw - 32px)`, max 400px |
| Background | `#3D2424` |
| Border Radius | 12px |
| Padding | 12px 16px |
| Position | Fixed top, 16px from top, centered |
| Auto-dismiss | After 3 seconds |

**Variants**

| Type | Icon Color | Left Border |
|------|------------|-------------|
| Success | `#00A893` | 3px `#008474` |
| Error | `#E85D6A` | 3px `#B32D38` |
| Warning | `#FBBF24` | 3px `#F59E0B` |
| Info | `#FFFFFF` | 3px `#7A6363` |

**Usage:** "Booking confirmed", "Status updated to Picked Up", "Error: Network connection lost".

---

#### 4.7.2 Notification Card (In-App List)

Extends Standard Card with 4px left border (contextual color).

| Element | Style |
|---------|-------|
| Unread Dot | 8px circle, `#D33F49`, top-right |
| Icon | 32px, colored circle bg, left |
| Title | Be Vietnam Pro SemiBold, 14px, `#3D2424` |
| Message | Be Vietnam Pro Regular, 13px, `#7A6363`, 2 lines max |
| Time | Be Vietnam Pro Regular, 11px, `#B8A8A8` |
| Arrow | Chevron right, 16px, `#B8A8A8`, right |

**States**

| State | Style |
|-------|-------|
| Unread | `#FEF3F4` bg, dot visible |
| Read | `#FFFFFF` bg, no dot |
| Hover | `#F9F7F7` bg |
| Pressed | `#F0E8E8` bg |

**Swipe left action:** Delete button — `#B32D38` bg, `#FFFFFF` icon, 64px wide.

---

### 4.8 Status Stepper (Delivery Progress)

**Container:** Horizontal scroll, no scrollbar, padding 16px 0px.

**Step Item:** 80px wide, vertical stack layout.

**Icon Circle States**

| State | Style |
|-------|-------|
| Upcoming | `#E0D4D4` border, `#B8A8A8` icon |
| Current | `#D33F49` border + bg, `#FFFFFF` icon, pulse animation |
| Completed | `#008474` border + bg, `#FFFFFF` checkmark |

**Label:** Be Vietnam Pro Medium, 11px, centered, 2 lines max.

| Label State | Color |
|-------------|-------|
| Inactive | `#B8A8A8` |
| Current | `#D33F49` |
| Completed | `#008474` |

**Connector Line:** 2px × 40px, `#E0D4D4` (inactive) / `#008474` (completed).

**13 Status Steps:**

The stepper should always show the 9 core delivery statuses in order. The 4 scenario-specific statuses are optional branches that appear only when triggered by the delivery outcome.

1. Order Placed
2. Confirmed
3. Batched
4. Assigned
5. Picked Up
6. In Transit
7. Arrived at Hub *(shows only if status reached)*
8. Out for Delivery
9. Delivered
   - Branch: Failed Attempt → Rescheduled / Returned to Sender
   - Branch: Cancelled

**Visual Example:**

```
[✓] ─── [✓] ─── [●] ─── [ ] ─── [ ]
Order   Conf   Batched  Assigned  Picked
Placed                              Up
```

---

### 4.9 Maps

#### 4.9.1 Map Container (Google Maps)

| Property | Value |
|----------|-------|
| Border Radius | 12px (embedded) / 0px (full screen) |
| Min Height | 240px (embedded) / 100vh (full screen) |
| Aspect Ratio | 16:9 (embedded) |

**Markers**

| Type | Style |
|------|-------|
| Pickup | Red pin, `#D33F49` |
| Dropoff | Teal pin, `#008474` |
| Hub | Amber star, `#F59E0B` |
| Rider Current | Blue dot with pulse, `#3B82F6` |

**Route Polyline:** `#D33F49`, 4px width, 0.8 opacity. Dashed for manual overrides (dash-8, gap-4).

**Cluster:** 40px circle, `#D33F49` bg, `#FFFFFF` text, Plus Jakarta Sans Bold 14px, shadow `0px 2px 8px rgba(211, 63, 73, 0.3)`.

---

#### 4.9.2 Stop Number Marker (VRP Route)

| Property | Value |
|----------|-------|
| Shape | Circle |
| Size | 32px |
| Background | `#D33F49` |
| Border | 3px solid `#FFFFFF` |
| Number Font | Plus Jakarta Sans Bold, 14px, `#FFFFFF` |

**States**

| State | Style |
|-------|-------|
| Active (current) | `#D33F49` bg, pulse animation |
| Completed | `#008474` bg, checkmark instead of number |
| Upcoming | `#F9F7F7` bg, `#E0D4D4` border, `#7A6363` text |

---

### 4.10 Loading & Empty States

#### 4.10.1 Loading Spinner

| Size | Dimensions |
|------|-----------|
| Small | 24px |
| Default | 40px |
| Large | 64px |

Color: `#D33F49`. Animation: rotate 360°, 800ms linear infinite.

**Skeleton Card:** Base card shape, gradient `#F9F7F7` → `#F0E8E8`, shimmer left-to-right, 1.5s infinite.

---

#### 4.10.2 Empty State

| Property | Value |
|----------|-------|
| Container | Centered, max-width 320px, padding 48px 24px |
| Illustration | SVG/icon, 120px × 120px, `#E0D4D4` |
| Title | Plus Jakarta Sans SemiBold, 18px, `#3D2424`, margin-top 24px |
| Description | Be Vietnam Pro Regular, 14px, `#7A6363`, line-height 20px, margin-top 8px |
| Action Button | Optional, margin-top 24px |

**Example Messages:**
- "No orders to batch for Mar 21"
- "No deliveries yet. Your first booking will appear here."
- "No notifications"

---

## 5. ICONS & ILLUSTRATIONS

### 5.1 Icon Library

**Source:** Lucide Icons (lucide.dev) or Heroicons

**Icon Sizes**

| Token | Size | Use |
|-------|------|-----|
| Small | 16px | Inline with text, form field icons |
| Medium | 20px | Buttons, cards |
| Large | 24px | Navigation, headers |
| XLarge | 32px | Feature icons |
| XXLarge | 48px | Dashboard summary cards |

**Icon Colors**

| State | Color |
|-------|-------|
| Default | `#7A6363` |
| Active | `#D33F49` |
| Success | `#008474` |
| Warning | `#F59E0B` |
| Error | `#B32D38` |
| Disabled | `#D4CACA` |

**Core Icons**

*Navigation:* Home, Grid/Apps, Bell, Settings, User/Profile, Menu, ChevronLeft, ChevronRight, ChevronDown, X

*Actions:* Plus, Edit/Pencil, Trash/Delete, MoreVertical, Check, Search, Filter, Download, Upload, Refresh

*Delivery:* Package/Box, Truck, MapPin, Map, Route, Clock, Calendar, Phone, MessageCircle

*Status:* CheckCircle, AlertCircle, XCircle, Clock, Loader

---

### 5.2 Illustrations

**Style:** Flat design, minimal details. Color palette: Primary red, teal, neutral grays. Stroke width: 2px. Rounded corners.

**Required Illustrations**

1. Empty State — No Orders (empty box)
2. Empty State — No Notifications (bell with slash)
3. Loading State — Logistics (truck with boxes)
4. Success State — Delivery Complete (checkmark with package)
5. Error State — Connection Lost (broken wifi)
6. Onboarding — Welcome (friendly courier waving)
7. Onboarding — How It Works (3-step process)

---

## 6. MOBILE-FIRST PRINCIPLES

### 6.1 Design Priorities

**1. Thumb-Friendly Touch Targets**

| Property | Value |
|----------|-------|
| Minimum touch target | 44px × 44px |
| Recommended | 48px × 48px |
| Spacing between targets | 8px minimum |
| Bottom sheet actions | 56px height |

**2. One-Handed Use Optimization**

| Zone | Content |
|------|---------|
| Bottom 1/3 | Primary actions |
| Middle 1/3 | Critical content |
| Top 1/3 | Secondary / informational |

- Bottom Navigation: Easier to reach than top tabs
- FAB: Bottom-right (right-thumb zone)
- Swipe left-to-right: Back. Swipe right-to-left: Delete.

**3. Progressive Disclosure**

- Show essential info first
- Hide advanced options behind "More" or sub-screens
- Use Bottom Sheets for secondary actions
- Full-screen modals for complex forms

**4. Mobile Gestures**

| Gesture | Action |
|---------|--------|
| Left swipe on notification | Delete |
| Pull down | Refresh |
| Swipe down on bottom sheet | Dismiss |
| Swipe between tabs | Horizontal navigation |
| Single tap | Select / Open |
| Long press | Context menu (minimal use) |
| Pinch/Zoom | Maps only |

---

### 6.2 Performance Considerations

**Image Optimization**

| Property | Value |
|----------|-------|
| Format | WebP (fallback: PNG/JPEG) |
| Resolution | @2x (retina), @3x (high-density) |
| Loading | Lazy (below-fold images) |
| Compression | 80% quality |
| Max file size | 200KB per image |

**Animation Performance**

| Rule | Detail |
|------|--------|
| Use | `transform`, `opacity` (GPU-accelerated) |
| Avoid | `width`, `height`, `top`, `left` (triggers reflow) |
| Duration | 150–300ms |
| Easing | `ease-in-out` or cubic-bezier |
| Accessibility | Respect `prefers-reduced-motion` |

**Touch Response**

| Property | Value |
|----------|-------|
| Visual feedback | < 100ms |
| Haptic feedback | On critical actions |
| Search debounce | 300ms |
| Scroll throttle | 100ms |

---

### 6.3 Accessibility (WCAG 2.1 AA)

**Color Contrast**

| Combination | Ratio | Pass |
|-------------|-------|------|
| `#D33F49` on `#FFFFFF` | 4.6:1 | ✅ |
| `#3D2424` on `#FFFFFF` | 14.8:1 | ✅ |
| `#7A6363` on `#FFFFFF` | 5.2:1 | ✅ |
| `#FFFFFF` on `#D33F49` | 4.6:1 | ✅ |

Requirements: Text ≥ 4.5:1, Large text (18px+) ≥ 3:1, UI components ≥ 3:1.

**Touch Targets:** 44px × 44px minimum (WCAG 2.5.5), 48px recommended, 8px minimum spacing.

**Focus States:** 2px solid `#D33F49`, 2px offset on all interactive elements. Tab order follows visual order.

**Screen Reader Support**

- Semantic HTML: `<button>`, `<nav>`, `<main>`, `<header>`, `<footer>`
- ARIA labels: For icon-only buttons
- Alt text: All non-decorative images
- Live regions: For toast notifications and status updates

---

## 7. RESPONSIVE BREAKPOINTS

### 7.1 Breakpoint System

| Name | Range |
|------|-------|
| Mobile Small | < 375px |
| Mobile | 375px – 639px |
| Tablet | 640px – 1023px |
| Desktop | 1024px – 1439px |
| Desktop Large | ≥ 1440px |

---

### 7.2 Layout Adaptations

**Navigation**

| Breakpoint | Navigation Type |
|------------|----------------|
| Mobile (< 640px) | Bottom navigation |
| Tablet (640–1023px) | Bottom navigation or top tabs |
| Desktop (≥ 1024px) | Side navigation (left) |

**Grid Columns**

| Breakpoint | Columns |
|------------|---------|
| Mobile | 1 (stacked) |
| Tablet | 2 |
| Desktop | 3–4 |

**Typography**

| Breakpoint | Scale |
|------------|-------|
| Mobile | Base (14–24px) |
| Tablet | +2px on headings |
| Desktop | +4px on headings, +2px on body |

**Spacing**

| Breakpoint | Margins |
|------------|---------|
| Mobile | 16px |
| Tablet | 24px |
| Desktop | 32px |

---

## 8. COMPONENT STATES SUMMARY

All interactive components must have the following states:

1. Default (resting)
2. Hover (desktop only)
3. Focus (keyboard navigation)
4. Active / Pressed
5. Disabled
6. Loading
7. Error (inputs only)

**Visual Feedback Timing**

| Speed | Duration | Use |
|-------|----------|-----|
| Immediate | < 100ms | Touch ripple, scale |
| Quick | 100–200ms | Color, opacity |
| Medium | 200–300ms | Slide, fade |
| Slow | 300–500ms | Complex animations (use sparingly) |

---

## 9. DESIGN TOKENS

```javascript
// colors.js
export const colors = {
  primary: {
    DEFAULT: '#D33F49',
    hover: '#E85D6A',
    pressed: '#B32D38',
    light: '#FADBDD',
  },
  accent: {
    teal: '#008474',
    amber: '#F59E0B',
  },
  neutral: {
    50: '#FEFCFC',
    100: '#F9F7F7',
    200: '#F0E8E8',
    300: '#E0D4D4',
    400: '#C8BCBC',
    500: '#B8A8A8',
    600: '#7A6363',
    700: '#3D2424',
  },
  semantic: {
    success: '#008474',
    warning: '#F59E0B',
    error: '#B32D38',
  },
}

// typography.js
export const fontFamily = {
  heading: ['Plus Jakarta Sans', 'sans-serif'],
  body: ['Be Vietnam Pro', 'sans-serif'],
  mono: ['JetBrains Mono', 'monospace'],
}

export const fontSize = {
  xs: '12px',
  sm: '14px',
  base: '16px',
  lg: '18px',
  xl: '20px',
  '2xl': '24px',
  '3xl': '32px',
}

// spacing.js
export const spacing = {
  0: '0px',
  1: '4px',
  2: '8px',
  3: '12px',
  4: '16px',
  6: '24px',
  8: '32px',
  12: '48px',
  16: '64px',
  24: '96px',
}

// borderRadius.js
export const borderRadius = {
  sm: '8px',
  md: '12px',
  lg: '16px',
  xl: '24px',
  full: '9999px',
}

// shadows.js
export const boxShadow = {
  sm: '0px 1px 3px rgba(61, 36, 36, 0.08)',
  md: '0px 4px 6px rgba(61, 36, 36, 0.1)',
  lg: '0px 8px 16px rgba(61, 36, 36, 0.12)',
  xl: '0px 12px 24px rgba(61, 36, 36, 0.16)',
}
```

---

## 10. FIGMA SETUP INSTRUCTIONS

### 10.1 Color Styles

Create the following Color Styles in Figma:

1. Primary/Red/Default
2. Primary/Red/Hover
3. Primary/Red/Pressed
4. Primary/Red/Light
5. Accent/Teal
6. Accent/Amber
7. Neutral/50 through Neutral/700
8. Semantic/Success
9. Semantic/Warning
10. Semantic/Error
11–23. Status colors (13 delivery statuses)

---

### 10.2 Text Styles

Create the following Text Styles in Figma:

| # | Style Name | Font |
|---|------------|------|
| 1 | Heading/Display Large | Plus Jakarta Sans ExtraBold, 32px |
| 2 | Heading/H1 | Plus Jakarta Sans Bold, 24px |
| 3 | Heading/H2 | Plus Jakarta Sans SemiBold, 20px |
| 4 | Heading/H3 | Plus Jakarta Sans SemiBold, 18px |
| 5 | Body/Large | Be Vietnam Pro Regular, 16px |
| 6 | Body/Regular | Be Vietnam Pro Regular, 14px |
| 7 | Body/Small | Be Vietnam Pro Regular, 12px |
| 8 | Label/Medium | Be Vietnam Pro Medium, 14px |
| 9 | Label/Small | Be Vietnam Pro Medium, 12px |
| 10 | Button/Text | Plus Jakarta Sans SemiBold, 16px |
| 11 | Reference/Code | JetBrains Mono Regular, 14px |

---

### 10.3 Component Creation Order

**Phase 1 — Atoms (smallest units)**
1. Buttons (Primary, Secondary, Tertiary, Icon, FAB)
2. Input Fields (Text, Search, Dropdown, Date, Textarea)
3. Badges (Status, Hub, Priority, Count)
4. Icons (Lucide / Heroicons)

**Phase 2 — Molecules (component combinations)**
5. Cards (Standard, Summary, Order, Batch)
6. Navigation Items (Bottom nav item, App bar)
7. Notification Card
8. Status Stepper Step

**Phase 3 — Organisms (complex components)**
9. Bottom Navigation Bar
10. Top App Bar
11. Bottom Sheet
12. Modal Dialog
13. Toast Notification
14. Status Stepper (full)
15. Map Container (with markers)

**Phase 4 — Templates (screen layouts)**
16. Mobile Screen Template (with safe areas)
17. Web Screen Template (with side nav)
18. Empty State Template
19. Loading State Template

---

### 10.4 Auto-Layout Usage

All components **must** use Auto-Layout for consistent spacing, easy content updates, responsive behavior, and accurate development handoff.

**Auto-Layout Settings by Component Type**

| Component | Direction | Spacing | Padding | Alignment |
|-----------|-----------|---------|---------|-----------|
| Cards | Vertical | 8px or 16px | 16px all | Top-left |
| Buttons | Horizontal | 8px (icon to text) | 12px H, 10px V | Center |
| Form Fields | Vertical | 6px (label→input), 4px (input→helper) | 0px outer | — |
| Lists | Vertical | 12px between cards | 16px container | Fill width |

---

## Document Status

| Property | Value |
|----------|-------|
| Status | ✅ Complete |
| Ready For | Figma prototype creation |
| Last Updated | April 7, 2026 |

**Remaining Sections:**
- Section 2: Admin Screens (Dashboard, Batch Management, Member/Rider Management)
- Section 3: Member Screens (Registration, Booking, Tracking, History)
- Section 4: Rider Screens (Route View, POD Capture, Intra-Day Insertion)
- Section 5: Buyer Tracking Page
- Section 6: User Flows & Interactions
- Section 7: Sample Data & Content Library
- Section 8: Figma Implementation Guide
