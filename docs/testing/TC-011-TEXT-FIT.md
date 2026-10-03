# TC-011: narrow phones and large text

Validated locally on October 4, 2026 with Flutter 3.47.1 / Dart 3.13.1.
Base: `main` at `49bd2e3ddbd5db3b286454da1d36a0ecdd54be54`.
Branch: `fix/text-fit`.

## Change

Text in the shared brand bars, wordmark, headings, pills and role screens now
wraps within available width. Independent labels and actions can move to a new
run. Text-bearing fixed-height headers, number badges, registration/pickup
photo prompts and the booking/execution map fallbacks grow with their contents. The
onboarding welcome page can scroll, and every onboarding page is swept.
The selected registration ID photo retains its bounded 140dp frame; only the
text prompt grows.
The login Register gesture and admin invite-code action retain their existing
keys and tappable widgets. No text-scale cap, backend or CI changes were made.
The admin-home exception drain was replaced with a null-exception assertion;
the new invite-code regression also checks that its label actually wraps.

## Coverage and invariants

`mobile/test/text_fit_sweep_test.dart` runs 48 screen/state cases at both 320dp
and 360dp, each 740dp high, at 1.0x, 1.3x and 2.0x: 288 tests. It visits lazy
vertical content and all onboarding pages. Each visit requires
`tester.takeException()` to be null. Static paragraphs must not exceed their
line count or fall below their intrinsic height. Paragraphs inside clipping
Stacks must also stay within the frame horizontally, except in intentional
horizontal scrolling strips. DashboardBrandBar and
WordmarkLogo use the exact intrinsic-width comparison; other paragraphs allow
0.01dp at a fractional glyph-width boundary.

Coverage includes all requested auth screens; admin/member/rider home screens
inside their real shells; all four admin management tabs; member orders;
booking creation/detail; rider route/execution/history/earnings; all role
profiles and notifications. It also covers pending-member shell navigation,
admin batch detail/generation/manual booking, onboarding, and pickup/delivery
proof forms. Home/order/route/notification roots are checked with populated and
empty fixtures. Fixtures use the current Philippine date so date filters do
not silently remove populated rows as the test ages.

## Failure evidence on unfixed main

The original main suite passed all 162 tests before adding these regressions.
The final regression harness was then copied to a separate worktree with
unchanged main library sources, together with its test-only fixture/dependency.
The focused run on that worktree failed 256 tests and passed 44: 254 sweep
failures, the invite-code wrap test, and the existing stat-card test after
removing its exception drain. The 34 sweep cases that already fit passed on
main; they were not made to fail artificially.

[Every failed case and its assertion output](TC-011-MAIN-FAILURES.txt) is saved
alongside this report. Representative failures:

```text
LoginScreen fits at 320dp x1.0
Expected: null
  Actual: FlutterError:<A RenderFlex overflowed by 170 pixels on the right.>

AdminHomeScreen invite code button wraps at 1.3x without overflow
A RenderFlex overflowed by 61 pixels on the right.
Row:lib/screens/admin/admin_home_screen.dart:360:40
Expected: true
  Actual: <false>
```

| Unfixed main screen/state | Failed | Passed |
| --- | ---: | ---: |
| LoginScreen | 6 | 0 |
| RegisterScreen | 6 | 0 |
| ForgotPasswordScreen | 6 | 0 |
| PendingApprovalScreen | 6 | 0 |
| VerifyEmailScreen | 6 | 0 |
| AccountStatusScreen rejected | 6 | 0 |
| AccountStatusScreen suspended | 6 | 0 |
| AdminHomeScreen | 4 | 2 |
| AdminProfileScreen | 3 | 3 |
| AdminNotificationsScreen | 6 | 0 |
| MemberHomeScreen | 4 | 2 |
| MemberProfileScreen | 6 | 0 |
| MemberNotificationsScreen | 6 | 0 |
| RiderHomeScreen | 6 | 0 |
| RiderProfileScreen | 6 | 0 |
| RiderNotificationsScreen | 6 | 0 |
| AdminOrdersScreen batches | 6 | 0 |
| AdminOrdersScreen members | 6 | 0 |
| AdminOrdersScreen riders | 6 | 0 |
| AdminOrdersScreen orders | 6 | 0 |
| MemberOrdersScreen | 6 | 0 |
| CreateBookingScreen | 5 | 1 |
| BookingDetailScreen | 6 | 0 |
| RiderRouteScreen | 6 | 0 |
| DeliveryExecutionScreen | 6 | 0 |
| RiderDeliveryHistoryScreen | 6 | 0 |
| RiderEarningsScreen | 3 | 3 |
| DashboardBrandBar | 4 | 2 |
| WordmarkLogo | 2 | 4 |
| AdminBatchDetailScreen | 6 | 0 |
| AdminGenerateBatchesFlowScreen | 6 | 0 |
| AdminCreateOrderScreen | 6 | 0 |
| MemberOnboardingScreen | 3 | 3 |
| DeliveryPodScreen | 6 | 0 |
| PickupProofScreen | 5 | 1 |
| PendingMemberShellScreen | 6 | 0 |
| AdminHomeScreen empty | 6 | 0 |
| AdminNotificationsScreen empty | 3 | 3 |
| MemberHomeScreen empty | 4 | 2 |
| MemberNotificationsScreen empty | 3 | 3 |
| RiderHomeScreen empty | 4 | 2 |
| RiderNotificationsScreen empty | 3 | 3 |
| AdminOrdersScreen batches empty | 6 | 0 |
| AdminOrdersScreen members empty | 6 | 0 |
| AdminOrdersScreen riders empty | 6 | 0 |
| AdminOrdersScreen orders empty | 6 | 0 |
| MemberOrdersScreen empty | 6 | 0 |
| RiderRouteScreen empty | 6 | 0 |

## Final verification on the isolated branch

```sh
cd mobile
flutter pub get
flutter analyze
flutter test --dart-define=API_BASE_URL=https://example.test test/text_fit_sweep_test.dart test/admin_home_screen_test.dart test/login_screen_test.dart
flutter test --dart-define=API_BASE_URL=https://example.test
```

- Dependency resolution: passed, with no dependency upgrades. The map platform
  interface is now a direct devDependency for the native-view test replacement.
- Analysis: no errors or warnings introduced. It exits 1 for the same existing
  informational `deprecated_member_use` finding at
  `admin_batch_detail_screen.dart:1294` (`onReorder`). This was present at the
  same line on main and was left unchanged.
- Focused run: all 300 tests passed.
- Full suite: all 451 tests passed.
- `git diff --check`: passed.

## Verification limits and unchanged work

No requested main screen was excluded from the sweep. Native Google Map pixels
are replaced by a same-size test view; route fixtures have no live GPS
coordinates, while the actual Flutter map controls/legends remain mounted.
Camera capture, GPS permission/location, proof submission, live tracking and
on-device rendering were not exercised. The proof forms render their initial
permission/error state. These checks prove Flutter layout behavior, not native
plugin or service behavior.

The square Ahem font is served as a test asset for Google Fonts. This avoids
network font-loading errors without substituting narrower production glyphs.
It is test-only, public domain/CC0, and is not bundled into the app. Other test
files retain their existing font setup. The sweep does not measure
InputDecorator's internal single-line editable/hint/floating-label paragraphs;
those have input-specific scrolling/animation behavior. All their containing
layouts still participate in the overflow check.

The sweep renders initial booking and batch-generation steps, not every
interactive wizard/dialog state. Ancillary address-picker/saved-address,
fullscreen map, analytics/AI, account-setting and support pages are outside
this main-screen sweep. No changes were made to address-picker or saved-address
screens. Existing tests still require the API_BASE_URL dart-define; that requirement
was left unchanged. No CI change, backend change, deployment, device run or PR
was performed.

All work was done in a separate worktree from main. The original
checkout and its pre-existing changes were not reverted,
stashed, committed or bundled into this branch.
