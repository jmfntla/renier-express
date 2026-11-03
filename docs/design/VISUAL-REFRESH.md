# Visual Refresh (reskin) -- spec and working plan

Branch `feature/visual-refresh`. The source design is the Figma file "RE Copy"
(https://www.figma.com/design/By3LvcXVIppfYIXPTNc6Ka/RE-Copy). It covers 11
frames (6 member booking flow, 1 admin home, 4 rider). This document turns
those frames into a design language and applies it to **every** screen in the
Flutter app, including the ~35 screens the Figma does not draw.

This is a reskin. Nothing a user can *do* changes.

## 1. Hard rules

1. **No new behaviour.** No new buttons, routes, API calls, providers, fields,
   validation or navigation targets. A Figma element with no equivalent in the
   app is left out, not built. Known examples, all excluded:
   - Rider "Accept Job / Decline" for a route (the app has no route acceptance).
   - Rider 5-tab nav with Earnings / Messages tabs (the app has 4 tabs).
   - "Share Tracking Link" and the full-screen "Booking Confirmed" page (the app
     has no share feature and returns from the booking flow with a snackbar).
   - Member home "Track Order" quick action (would add a new entry point).
   - Delivery fee / item fee breakdown lines the backend does not return.
   - Header avatars that would fetch a profile photo (`EditableProfileAvatar`
     calls `me()`); headers may only use initials.
2. **Keep every user-visible string as-is.** About 650 `find.text` lookups in the
   tests depend on them. That includes letter case: the Figma's ALL-CAPS field
   labels are rendered with the existing sentence-case text, not upper-cased.
3. **Keep every `Key`, `TestKeys.semantics(...)` wrapper and callback.** Restyle
   the widget a key sits on; never move the key to a different widget or drop it.
4. **Keep layout order and scroll structure** unless a reorder is purely visual
   and no test depends on order. When in doubt, keep the order.
5. **Status colours stay WCAG-tuned** (`AppStatusColors`). The Figma's pale
   green/amber pill text is below 4.5:1; we keep our foregrounds and only adopt
   the pill *shape*.
6. **Every commit leaves `flutter analyze` clean and `flutter test` green**
   (713 tests at the start of the refresh).

## 2. Design language

### Colour (`lib/config/design_tokens.dart`)

| Token | Value | Use |
|---|---|---|
| `primary` | `#D33F49` | Brand red: primary buttons, active nav, form section titles, progress fill |
| `primaryTint` | `#FBECED` | Icon tiles, red-tinted chips, selected option background |
| `ink` | `#172033` | Hero cards (rider "Your delivery now"), strong secondary action ("Mark Delivered"), numbered stop badges |
| `background` | `#F7F8FA` | Every screen canvas, including top bars |
| `surface` | `#FFFFFF` | Cards, inputs, bottom action bar, nav bar |
| `surfaceAlt` | `#F1F3F5` | Neutral icon tiles, empty states, read-only fields |
| `textPrimary` | `#17191E` | Titles and values |
| `textSecondary` | `#646872` | Labels, subtitles, meta lines |
| `textTertiary` | `#9B9EA5` | Placeholders, inactive nav, disabled |
| `border` | `#EEF0F3` | Card and input outlines, dividers |
| `borderStrong` | `#E0E3E6` | Neutral outlined buttons, unselected radios |

Pickup is shown with a green dot (`AppStatusColors.success`), delivery with a red
dot (`primary`), in both the booking review and the rider screens.

### Type

Geist for everything (`GoogleFonts.geist*`). Weight carries hierarchy:

| Role | Size / weight | Example |
|---|---|---|
| Screen title | 22 / w700 | "New Booking", "What are you sending?" |
| Section title | 16 / w700, `textPrimary` | "Quick Actions", "Recent Orders" |
| Form section title | 16 / w700, `primary` | "Pickup Details", "Delivery Details" |
| Eyebrow | 11 / w700, `primary`, letter-spacing 0.4 | "STEP 1 OF 4", "NOW - STOP 8 OF 12" (only where the app already has that text) |
| Field label | 13 / w600, `textSecondary` | above inputs |
| Body | 14 / w400-500 | |
| Meta | 12 / w400, `textSecondary` | subtitles, timestamps |
| Big number | 28-32 / w800 | stat values, "5 stops left" |

### Shape and spacing

- Cards: radius 14, white, 1px `border`, near-zero shadow.
- Inputs: radius 12, white fill, 1px `border`; focus 1.5px `primary`.
- Buttons: radius 12, height 52 (primary). Secondary = outlined, 1px
  `borderStrong`, `textPrimary` label. Red outline is reserved for
  "danger-ish but not primary" actions that already use it.
- Pills: radius 8, padding 8x4, 11-12 / w600. Status colours from
  `statusStyleFor`.
- Icon tile: 36-40 square, radius 10, `primaryTint` + red icon (actions) or
  `surfaceAlt` + `textPrimary` icon (list rows).
- Back button: 40 white circle, 1px `border`, `arrow_back` 20.
- Screen gutters 20; vertical rhythm 8 / 12 / 16 / 24.
- Bottom action bar: white, top 1px `border`, 16px padding, safe-area aware.

### Recurring compositions

- **Greeting header** (home screens): initials avatar + one-line greeting
  (existing text, e.g. "Good evening, Justinn") + subtitle line + bell in a
  white circle. Sits on the canvas, no bar.
- **Highlight card**: white card, status dot + bold label, a big value, a red
  progress bar on a `border` track, two meta labels at the ends.
- **Quick action tile**: card, icon tile top-left, bold title, meta subtitle.
  Only for actions that already exist.
- **List row card**: icon tile, bold title, meta subtitle (ellipsised), trailing
  value and/or status pill. Whole row tappable if it already was.
- **Selectable option card**: card with radio top-right; selected = red border,
  red icon tile, filled red radio.
- **Detail summary**: timeline card (pickup green dot / delivery red dot),
  two-up info cards with eyebrow label + bold value, price/total rows with a
  divider and a red total.
- **Alert card**: tinted background, 1px tinted border, eyebrow title, body text
  in the tone colour (special instructions, errors, warnings).
- **Hero card**: `ink` background, white text, translucent divider.
- **Numbered stop list**: `ink` circle badge with the sequence number + white
  row card.

## 3. Approach

Most screens build their chrome from `lib/widgets/app_ui.dart` plus ad-hoc
`Container(decoration: ...)` blocks. The work is therefore:

1. **Theme + kit first.** Everything Material renders (buttons, inputs, chips,
   switches, dialogs, sheets, snackbars, app bars, tabs, progress) is themed in
   `app_theme.dart`; every recurring composition above becomes a widget in
   `app_ui.dart`. One change there reskins dozens of screens.
2. **Then screen by screen**, replacing local decorations with kit widgets. Each
   screen change is a restyle of the existing tree: same strings, keys,
   callbacks and order.
3. **Verify each group**: `flutter analyze`, `flutter test`, then render the
   screen with the visual harness and compare against the Figma / design
   language.

## 4. Phases and checklist

Status: `[x]` done, `[~]` partly, `[ ]` not started.

### Phase 0 -- tokens (done)
- [x] Cool palette, Geist, Geist test font fixture
- [x] Segmented booking step bar, flat title bars, cool Material neutrals

### Phase 1 -- theme and component kit
- [x] Tokens: `ink`, card radius 14, pill radius 8
- [x] Theme: outlined button neutral, filled button, chip, switch, checkbox,
      radio, dialog, bottom sheet (no global drag handle -- sheets set their
      own), snackbar (ink), app bar (canvas, centred), tab bar, progress,
      divider, list tile, date picker, segmented button, popup menu
- [x] Kit in `app_ui.dart`: `IconTile`, `CircleBackButton`, `EyebrowText`,
      `FormSectionTitle`, `fieldLabelStyle()`, `ListRowCard`,
      `QuickActionTile`, `AlertCard`, `HeroCard`, `SequenceBadge`,
      `BottomActionBar`, `InitialsAvatar`, `TimelineStop`, `GreetingHeader`
- [x] Restyled: `SurfaceCard`, `InfoPill` (label now shrinks), `StatTile`,
      `EmptyStateCard`, `SectionHeader`, `CenteredTitleBar`, `AppNavBar`,
      `DashboardBrandBar` (now unused by the homes), `BookingStageNavigation`
      (white bar), `BookingStepHeader` (segmented)
- [ ] Not yet built (build when the first screen needs it):
      `SelectableOptionCard`, `InfoFieldCard`, price/total rows
- [ ] Still to restyle: `AppTopBar`, `AppConfirmationDialog` actions,
      `FormScreen`

### Phase 2 -- shells and shared widgets
- [~] `member_shell_screen`, `rider_shell_screen`, `admin_shell_screen`
      (nav bar restyled via `AppNavBar`; doc comments still mention the
      brand bar)
- [ ] `form_screen`, `booking_stage_scaffold`, `booking_review_section`,
      `parcel_measurements`, `offline_banner`, `simulated_clock_banner`,
      `email_verification_banner`, `map_fullscreen_page`, `route_preview_map`
      (chrome only), `verification_code_field`, `profile_avatar`,
      `developer_mode_tile`, `app_version_label`

### Phase 3 -- member (Figma-backed first)
- [x] `member_home_screen` (Figma: home)
- [~] `create_booking_screen` (Figma: booking, order-details x2, confirm order)
      Done: red section titles, grey field labels on the `*` fields, neutral
      field icons, neutral saved-address picker, white bottom bar.
      Left: "Remarks (optional)" and other non-`*` labels still titleMedium;
      teal "Save Sender Address" button; schedule step calendar styling;
      review step -> `TimelineStop` pair + info cards + price rows with red
      total (`booking_review_section.dart`); parcel step titles.
- [ ] `booking_detail_screen`
- [ ] `member_orders_screen`
- [ ] `address_picker_screen`, `address_form_screen`, `saved_addresses_screen`
- [ ] `member_onboarding_screen`, `member_profile_screen`

### Phase 4 -- rider (Figma-backed first)
- [x] `rider_home_screen` (Figma: rider-home) -- navy hero card, white
      batch/earnings cards. Intraday alert banner still amber-tinted (fine).
- [ ] `rider_route_screen` (Figma: route view, minus Accept/Decline)
- [ ] `delivery_execution_screen` (Figma: delivery execution)
- [ ] `delivery_pod_screen` (Figma: pod), `pickup_proof_screen`
- [ ] `rider_delivery_history_screen`, `rider_earnings_screen`,
      `rider_profile_screen`

### Phase 5 -- admin (Figma: admin home only)
- [x] `admin_home_screen` -- quick actions stay buttons (tests may find
      them by type); theme makes them one red primary + neutral secondaries.
- [ ] `admin_orders_screen`, `admin_create_order_screen`
- [ ] `admin_generate_batches_flow_screen`, `regenerate_batches_screen`,
      `admin_batch_detail_screen`, `batch_add_orders_screen`,
      `batch_split_screen`
- [ ] `member_review_screen`, `admin_rider_detail_screen`, `rider_form_screen`
- [ ] `admin_analytics_screen`, `admin_ai_insights_screen`
- [ ] `admin_invite_codes_screen`, `admin_profile_screen`

### Phase 6 -- auth and common
- [ ] `login_screen`, `register_screen`, `forgot_password_screen`,
      `verify_email_screen`, `pending_approval_screen`, `account_status_screen`
- [ ] `notifications_screen`, `notification_preferences_screen`,
      `account_settings_screens`, `support_screens`, `terms_of_service_screen`

### Phase 7 -- QA
- [ ] Render every screen with the harness at 1.0 and 1.3 text scale
- [ ] On-device pass on the Galaxy A51 (see the ADB notes in memory)
- [ ] PR into `main`

## 5. Working on it

Worktree: `/Users/jmfntla/repo/renier-express-visual-refresh` (kept out of the
main checkout on purpose).

```bash
cd mobile
flutter analyze
flutter test --dart-define=API_BASE_URL=https://example.test
```

Visual harness (not part of the default suite, lives outside `test/`):

```bash
cd mobile
flutter test test_visual/shots_test.dart --update-goldens \
  --dart-define=API_BASE_URL=https://example.test \
  --dart-define=FLUTTER_ROOT="$(dirname "$(dirname "$(readlink -f "$(which flutter)")")")"
```

PNGs land in `mobile/test_visual/shots/` (git-ignored). Add a `testWidgets`
block there for each screen you touch.

Per screen:
1. Read the screen; list its keys, strings and callbacks.
2. Swap local decorations for kit widgets; adjust spacing/type to the spec.
3. `flutter analyze` + the screen's own tests, then the full suite.
4. Render it; compare with the Figma frame or the language above.
5. Tick it here and commit (`style(mobile): reskin <screen>`).

## 6. Lessons so far

- `dart format lib/screens` reformats files you did not touch. Format only the
  files you changed, then check `git diff --stat` before committing.
- The 360px widget tests catch real overflows: a pill inside a row must let its
  label shrink (`Flexible`).
- Tests find order cards and buttons by key and text, not by widget type, in
  the screens done so far -- but check a screen's tests before converting a
  button into a tile.
- The black outline on the first filled button in harness renders is the test
  focus highlight, not a style.
