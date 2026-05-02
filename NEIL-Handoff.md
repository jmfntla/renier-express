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
- Added optional `contactNumber` to `SessionUser` so rider/admin profile UIs can render account contact info when provided by backend auth/profile payloads

Files:

- `mobile/lib/models/app_models.dart`

9. Admin bottom navigation made persistent across the main admin tabs

- Reworked admin routing to use a shared shell for:
  - `Home`
  - `Manage`
  - `Alerts`
  - `Settings`
- Admin notifications now live inside the same persistent admin shell
- Admin home and admin manage screens no longer each own their own bottom nav

Files:

- `mobile/lib/app.dart`
- `mobile/lib/screens/admin/admin_shell_screen.dart`
- `mobile/lib/screens/admin/admin_home_screen.dart`
- `mobile/lib/screens/admin/admin_orders_screen.dart`
- `mobile/lib/screens/common/notifications_screen.dart`

10. Added admin settings/profile page

- Created the admin settings tab based on:
  - `Context Files/screenshots/Admin/admin-16-settings.png`
- Included:
  - admin identity card
  - `Open Analytics Dashboard` CTA
  - batch configuration section
  - business configuration section
  - notifications section
  - data/export section
  - account section
  - logout button
- Current settings rows are placeholders for now and show a snackbar instead of opening separate pages:
  - Cutoff Time
  - Manual Capacity Override
  - Delivery Fee
  - Push Preferences
  - Export All Data
  - Change Email
  - Change Password

Files:

- `mobile/lib/screens/admin/admin_profile_screen.dart`
- `mobile/lib/config/test_keys.dart`

11. Rider bottom navigation made persistent across the main rider tabs

- Reworked rider routing to use a shared shell for:
  - `Batches`
  - `History`
  - `Alerts`
  - `Profile`
- Rider notifications now live inside the same persistent rider shell
- Rider home and rider delivery history screens no longer each own their own bottom nav
- Rider route / execution / POD flows remain outside the shell as task/detail screens

Files:

- `mobile/lib/app.dart`
- `mobile/lib/screens/rider/rider_shell_screen.dart`
- `mobile/lib/screens/rider/rider_home_screen.dart`
- `mobile/lib/screens/rider/rider_delivery_history_screen.dart`
- `mobile/lib/screens/common/notifications_screen.dart`

12. Added rider profile page

- Created the rider profile tab based on:
  - `Context Files/screenshots/Rider/rider-08-profile.png`
- Included:
  - edit affordance
  - rider initials avatar
  - name / contact / email block
  - coverage-zone summary chips
  - rider-since label
  - total deliveries and this-month stats
  - account/settings rows
  - logout button
- Current settings rows are placeholders for now and show a snackbar instead of opening separate pages:
  - Edit Profile
  - Change Email
  - Change Password
  - Help & Support
- `Push Notifications` routes to rider notifications
- Coverage zones are derived from rider delivery history data when available, with a sensible fallback when not

Files:

- `mobile/lib/screens/rider/rider_profile_screen.dart`
- `mobile/lib/models/app_models.dart`
- `mobile/lib/config/test_keys.dart`

## Screenshot References Used

- `Context Files/screenshots/Member/member-05-home-dashboard.png`
- `Context Files/screenshots/Member/member-11-order-history.png`
- `Context Files/screenshots/Member/member-12-profile.png`
- `Context Files/screenshots/Member/member-13-notifications.png`
- `Context Files/screenshots/Admin/admin-16-settings.png`
- `Context Files/screenshots/Admin/admin-17-notifications.png`
- `Context Files/screenshots/Rider/rider-06-delivery-history.png`
- `Context Files/screenshots/Rider/rider-07-notifications.png`
- `Context Files/screenshots/Rider/rider-08-profile.png`

## E2E / Naming Updates

The initial naming review was read-only, but the later E2E guideline pass did add and centralize member-screen test identifiers to better match the Maestro workflow.

What was updated:

- Added central member test keys in:
  - `mobile/lib/config/test_keys.dart`
- Kept existing IDs used by current flows intact
- Added dual-key coverage (`ValueKey` + `TestKeys.semantics`) for member screens we changed earlier, including:
  - member home section headers and `View All` actions
  - member home order cards and `Track` buttons
  - member home empty states
  - member orders header and refresh action
  - all member order filter chips via centralized keys
  - member orders empty state
  - member notifications header and empty state
  - member profile header
  - all member profile settings rows
  - member profile logout button
- Added central keys for new admin/rider profile actions and headers used in the new persistent-shell/profile work

Current flow hooks are still primarily driven by `ValueKey` + Semantics identifiers defined in:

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
- `dart format` was run on the member E2E-hook updates
- `flutter analyze` was run after the admin/rider shell + profile work
- `flutter test` passed after updating the widget test harness for shell-hosted tab screens
- `flutter build apk --debug` passed after the admin/rider shell + profile work

