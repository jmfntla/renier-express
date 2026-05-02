# NEIL Handoff

This file records the app changes completed so far based on Neil's requests in this workspace session.

## Scope

- Focused on the `member` user role only
- No admin or rider UI changes were made as part of this handoff
- Git/GitHub actions were not performed

## Completed UI Changes

1. Member bottom navigation made persistent across the main member tabs

- Reworked member routing to use a shared shell for:
  - `Home`
  - `Orders`
  - `Notifications`
  - `Profile`
- The whole screen no longer swaps to a completely separate scaffold when switching between those tabs
- The active tab is highlighted from one persistent bottom nav

Files:

- `mobile/lib/app.dart`
- `mobile/lib/screens/member/member_shell_screen.dart`

2. Member notifications moved into the persistent member shell

- Replaced the old member notification route usage that behaved like a pushed detail page
- Added a dedicated member notifications screen styled against the screenshot reference
- Kept notification item semantics/keys for E2E usage

Files:

- `mobile/lib/screens/member/member_notifications_screen.dart`

3. Added member profile page

- Created a real member profile screen based on:
  - `Context Files/screenshots/Member/member-12-profile.png`
- Included:
  - avatar initials
  - member name and email
  - verified member status card
  - booking stats
  - account settings section
  - support and info section
  - logout button
- Current submenu items are placeholders for now and show a snackbar instead of opening their own pages:
  - Edit Profile
  - Saved Addresses
  - Change Email
  - Change Password
  - Help & FAQs
  - Delivery Guidelines
  - Contact Support
  - Terms of Service
  - Privacy Policy

Files:

- `mobile/lib/screens/member/member_profile_screen.dart`

4. Refactored member home and orders to work as shell content

- Removed per-screen ownership of the bottom nav from member home and member orders
- Left booking creation and booking detail as separate screens outside the main tab shell

Files:

- `mobile/lib/screens/member/member_home_screen.dart`
- `mobile/lib/screens/member/member_orders_screen.dart`

5. Added `View All` actions on member home sections

- `Active Orders` now has `View All`
- `Recent Orders` now has `View All`
- Both route to member order history

Files:

- `mobile/lib/screens/member/member_home_screen.dart`

6. Centered the empty state for `Recent Orders` on member home

- When there are no recent orders, the empty card is centered instead of hugging the left side

Files:

- `mobile/lib/screens/member/member_home_screen.dart`

7. Order history filters forced onto one row

- Kept `All`, `Active`, `Delivered`, and `Cancelled` on one line
- Reworked widths so shorter labels like `All` take less room and longer labels like `Delivered` / `Cancelled` get more room
- Adjusted chip sizing so the full label text remains visible instead of being ellipsized

Files:

- `mobile/lib/screens/member/member_orders_screen.dart`

8. Session user model updated for profile metadata

- Added `createdAt` to the frontend `SessionUser` model so profile can show a `Member since ...` line when backend data includes it

Files:

- `mobile/lib/models/app_models.dart`

## Screenshot References Used

- `Context Files/screenshots/Member/member-05-home-dashboard.png`
- `Context Files/screenshots/Member/member-11-order-history.png`
- `Context Files/screenshots/Member/member-12-profile.png`
- `Context Files/screenshots/Member/member-13-notifications.png`

## E2E / Naming Read-Only Notes

No E2E identifiers were edited during the naming review. Current flow hooks are still primarily driven by `ValueKey` + Semantics identifiers defined in:

- `mobile/lib/config/test_keys.dart`

Important currently used IDs include:

- `login.email`
- `login.password`
- `login.submit`
- `member.home.book_delivery`
- `booking.recipient_name`
- `booking.recipient_contact`
- `booking.dropoff_address`
- `booking.item_description`
- `booking.submit`
- `member.orders.filter.delivered`
- `member.orders.item.*`
- `nav.home`
- `nav.orders`
- `nav.notifications`
- `nav.profile`
- `notifications.item.*`
- `notifications.mark_all_read`

Current E2E mismatch found during read-only inspection:

- `flows/member-receives-delivery-notification.yaml` still asserts visible text `Member Notifications`
- The current member notifications screen title now shows `Notifications`
- That flow may need to be updated later if the title remains as-is

## Verification Performed

- `flutter analyze` was run on the touched member files after the member navigation/profile/notifications work
- `flutter analyze` was run again after the recent layout fixes

