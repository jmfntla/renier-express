Let me explore the codebase to understand the current auth flow, input fields, and batch/clustering setup before giving you a plan.

Good, I have a thorough picture of the codebase. Here's a plan for each:

---

## 1. Post-Registration: Signed-in but Feature-Locked

**Problem:** After registration, the user hits `PendingApprovalScreen` — but they're signed out, so they can't receive the approval notification.

**The move:**

- **Backend:** After successful registration, return an access token + refresh token (same as login), along with `nextStep: 'pending_approval'`. The profile already has `registrationStatus: 'pending'`, so no schema change needed.

- **Mobile (`app.dart` route guard):** The guard already redirects `pending` users to `/pending`. The issue is that registration currently doesn't create a session. Change the registration flow to:
  1. Register → get tokens back
  2. Store tokens in `SessionProvider` (same as login)
  3. Route guard kicks in → sees `registrationStatus == 'pending'` → shows `PendingApprovalScreen`


- **`MemberShellScreen`:** Add a gate — if `registrationStatus != 'approved'`, only show the **Notifications** and **Profile** tabs. Hide Home and Orders, or show them as disabled/locked with a message like "Your account is pending verification."

**Files to change:**
| File | Change |
|---|---|
| `auth.service.ts` | Return tokens on register (not just `nextStep`) |
| `register_screen.dart` | On success, store session + navigate instead of showing a dialog |
| `pending_approval_screen.dart` | Add polling/realtime for status change |
| `member_shell_screen.dart` | Gate tabs based on `registrationStatus` |
| `app.dart` | Adjust guard so `pending` users go to member shell (locked) instead of a standalone screen — OR keep the standalone screen but with notification capability |

---



## 2. Input Validation Plan

### What's currently there (accurate baseline)

**Registration:** `fullName` and `contactNumber` use `_requiredField` — just a non-empty check. `password` checks ≥8 chars. `email` checks for `@`. Everything else is no-op.

**Booking:** All fields use `_requiredText` — just non-empty checks. No format validation anywhere.

**Backend DTOs:** `RegisterDto` uses `@IsString()` / `@IsEmail()` / `@MinLength(6)`. `CreateBookingDto` uses `@IsString()` / `@IsNumber()` / `@IsDateString()`. No regex, no range checks, no format enforcement anywhere.

---

### Registration Fields (`register_screen.dart` + `register.dto.ts`)

| Field | Current | Add |
|---|---|---|
| **Full Name** | Required only | Regex: letters, spaces, hyphens, periods, apostrophes only. No digits. Min 2, max 100 chars. |
| **Email** | Checks `@` | Use proper email regex: `^[^\s@]+@[^\s@]+\.[^\s@]+$`. |
| **Phone Number** | Required only | PH mobile format: `^(09\|\+639)\d{9}$`. Add `FilteringTextInputFormatter.digitsOnly` + max length 11 (or 13 with `+63`). |
| **Password** | Min 8 chars | Add: must contain at least 1 letter and 1 digit. Match `MinLength(8)` on DTO (currently `MinLength(6)` — fix this). |
| **DCPH ID Photo** | Optional, no validation | If uploaded: validate file extension is `jpg/jpeg/png`. The backend already accepts the path/URL string — add an `@IsUrl()` or path format check on `dcphIdPhotoUrl`. |
| **Facebook URL** | Optional, no validation | If provided: must start with `https://facebook.com/` or `https://www.facebook.com/` or `https://fb.com/`. Use `@Matches()` on DTO. |

---

### Booking Fields (`create_booking_screen.dart` + `create-booking.dto.ts`)

| Field | Current | Add |
|---|---|---|
| **Recipient Name** | Required only | Same name regex as Full Name above. No digits. Min 2 chars. Add `FilteringTextInputFormatter` to block digits in real-time. |
| **Recipient Phone** | Required only | Same PH mobile regex: `^(09\|\+639)\d{9}$`. Digits-only formatter, max length. |
| **Item Description** | Required only | Min 5 chars, max 500 chars. Show a character counter (`maxLength: 500` on the field). |
| **Addresses** | Read-only field (picker-based) — already safe | Backend: validate `pickupLat` / `pickupLng` / `dropoffLat` / `dropoffLng` are within PH bounding box: lat `4.5–21.5`, lng `116.0–127.0`. Add `@Min()` / `@Max()` to DTO. |
| **Dates** | Date picker with min/max — already safe | No change needed on frontend. Backend already validates in `booking.service.ts`. |

---

### PH Phone Number Details

```
Regex: ^(09|\+639)\d{9}$
```
- Accepts: `09171234567`, `+639171234567`
- Rejects: `9171234567` (no leading 0), `+1234567890` (non-PH), letters
- Use `FilteringTextInputFormatter.digitsOnly` on the Flutter field so only digits are entered; the leading `+63` prefix can be shown as a hint or handled via prefix text.

---

### Implementation Approach

**Flutter (UX layer):**
- Add `inputFormatters: [FilteringTextInputFormatter.digitsOnly]` to all phone fields — blocks non-digits in real-time.
- Add `inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z \-\.']"))]` to all name fields — blocks digits and invalid chars in real-time.
- Change `validator:` functions to check format, not just emptiness.
- Add `maxLength: 500` to item description for character counter.

**Backend (security layer):**
- Add `@Matches(/^(09|\+639)\d{9}$/, { message: 'Enter a valid Philippine mobile number' })` to `contactNumber` in `RegisterDto` and `recipientContact` in `CreateBookingDto`.
- Add `@Matches(/^[a-zA-Z\s\-\.']+$/, { message: 'Name must contain letters only' })` to `fullName` and `recipientName`.
- Add `@MinLength(5)` + `@MaxLength(500)` to `itemDescription`.
- Add `@Min(4.5)` + `@Max(21.5)` to lat fields, `@Min(116.0)` + `@Max(127.0)` to lng fields.
- Fix `MinLength(6)` → `MinLength(8)` on `password` in `RegisterDto`.
- Add `@Matches(/^https?:\/\/(www\.)?(facebook\.com|fb\.com)\/.+$/)` to Facebook URL field with `@IsOptional()`.

**One thing to note on DCPH ID:** The photo upload happens before the `register()` call — it's uploaded to Supabase storage and only the resulting URL/path is sent to the backend. So backend validation on `dcphIdPhotoUrl` only needs to check `@IsUrl()` if present. The file type enforcement (jpg/png only) should happen on the Flutter side in `_pickDcphIdPhoto` — pass `allowedExtensions: ['jpg', 'jpeg', 'png']` to the image picker, or validate `picked.path.endsWith(...)` after selection.


---

## 3. Testing DBSCAN & OR-Tools

### A. Seeding Realistic Bookings

The current baseline seed script creates 9 hardcoded orders. For testing clustering and routing, you need **30–60+ orders** with geographically realistic coordinates.

**Plan:**

1. **Create a `seed-cluster-test.ts` script** that generates orders with delivery addresses in known clusters:
   - **Cluster 1 — Makati CBD:** 10–15 stops scattered within ~1km of Ayala Ave (14.5547, 121.0244)
   - **Cluster 2 — BGC:** 10–15 stops around Bonifacio High Street (14.5503, 121.0455)
   - **Cluster 3 — Quezon City:** 10–15 stops around Diliman (14.6538, 121.0685)
   - **Noise:** 5–8 stops scattered far apart (e.g., one in Antipolo, one in Las Piñas)

2. **Coordinate generation:** For each cluster, pick a center and add random jitter of ±0.005° (~500m). This gives you realistic density that DBSCAN with `eps_km=3` will pick up.

3. **All orders target the same `scheduledDate`** so they're eligible for one batch-generate call.

4. **Run `POST /admin/batches/generate`** with that date → verify DBSCAN produces 3 clusters + noise. Then optimize routes on each batch → verify OR-Tools orders the stops logically.

### B. Overcoming the Time Difference Problem

The core issue: you generate a batch for May 4, but the rider UI filters by "today" — so at 00:38 on May 3, you can't test rider actions.

**Three options, from simplest to most robust:**

#### Option 1: Test Mode Date Override (Recommended)

Add a `TEST_DATE_OVERRIDE` environment variable to the backend and a corresponding mechanism in the mobile app:

- **Backend:** When `NODE_ENV=test` or `NODE_ENV=development` and `TEST_DATE_OVERRIDE` is set, all "today" calculations use that date instead of `new Date()`.
- **Mobile:** The rider home screen calls `riderTodayRoute()` — this API should respect the same override. Add a dev-only settings toggle or query param that tells the backend "treat today as May 4."
- **Scope:** Create a single `getEffectiveToday()` utility function used everywhere instead of `new Date()`. In production it returns the real date. In dev/test it checks the override.

This is the cleanest approach because it doesn't require generating backdated data or waiting.

#### Option 2: Seed Backdated Data for "Today"

Modify the seed script so that all test bookings use **today's date** as both pickup and delivery date. Then:
1. Seed → generate batches for today → assign rider → test rider flow immediately.
2. Downside: you have to re-seed every time you want to test, and you can't test the "batches generated the night before, rider starts in the morning" workflow.

#### Option 3: Admin "Fast-Forward" Endpoint (Most Flexible)

Add a dev-only endpoint like `POST /admin/dev/set-system-date` that:
- Sets an in-memory date override
- Broadcasts to connected clients via WebSocket/notification
- All date checks (`isToday`, cutoff checks, rider route filtering) use this override

This provides the most control for repeatable testing but requires the most implementation work.

---

### My Recommendation Per Item

| # | Recommendation |
|---|---|
| **1 — Post-reg locked UI** | Keep `PendingApprovalScreen` but sign the user in after registration and add polling. Simpler than rebuilding the member shell with gating. You can always add the locked-shell later. |
| **2 — Input validation** | Start with PH phone number (highest impact — wrong numbers waste rider time). Then names. Do frontend + backend in parallel per field. |
| **3 — Testing** | Go with **Option 1 (date override)** + a new cluster-test seed script. The date override is ~20 lines of code and pays for itself forever. The seed script is ~100 lines and gives you repeatable DBSCAN tests. |

Want me to start implementing any of these?
