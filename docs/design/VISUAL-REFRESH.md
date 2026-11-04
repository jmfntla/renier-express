# Visual Refresh (reskin) -- spec and working plan

Branch `feature/visual-refresh`. **This is an experiment, not a pending
release:** it stays on its own branch and is not merged into `main` unless the
team decides to adopt it after full testing. The source design is the Figma file "RE Copy"
(https://www.figma.com/design/By3LvcXVIppfYIXPTNc6Ka/RE-Copy). It covers 11
frames (6 member booking flow, 1 admin home, 4 rider). This document turns
those frames into a design language and applies it to **every** screen in the
Flutter app, including the ~35 screens the Figma does not draw.

This is a reskin. Nothing a user can *do* changes.

## 0. Status (2026-11-04)

Every screen has had its own pass (42 files by five Codex agents under
`RESKIN-AGENT-RULES.md`, the rest by hand); the per-screen `[t]` marks below
are historical. The behaviour contract is enforced by tools, not by review
alone -- run all three before any commit:

```bash
cd mobile
python3 -I tool/reskin_guard.py          # presentation-only diff vs main
flutter test --dart-define=API_BASE_URL=https://example.test   # 713 tests
tool/parity_check.sh                     # semantics parity vs main, 46 screens
```

Parity rule agreed with the owner: (1) behaviour never changes -- every
interactive element keeps its key, label, action and state; (2) content
stays -- every text on a screen remains on that screen, restyled or moved;
(3) presentation is free. Pickup is green and delivery red as type colours
everywhere; navy (`ink`/`accent`) is for hero cards, upcoming-stop badges and
strong secondary actions.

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
   **Exception (2026-11-04):** the admin plain-language pass rewrites admin
   wording on purpose, with the tests updated alongside; see
   [ADMIN-PLAIN-LANGUAGE.md](ADMIN-PLAIN-LANGUAGE.md). Its review gate is
   `tool/copy_guard.py`, not `tool/reskin_guard.py`.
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

Every screen below already wears the global reskin: palette, Geist, themed
buttons/inputs/chips/switches/dialogs/sheets/tabs, the navy `accent` (was
teal), radius-14 cards, circular back buttons in `CenteredTitleBar`, and the
grey label style on every `'... *'` field label. `[t]` marks a screen that has
only that; `[x]` marks one that has also had its own pass and a render.

### Phase 2 -- shells and shared widgets
- [x] Shells: nav bar via `AppNavBar` (doc comments in the three shells still
      mention the brand bar -- update when touched)
- [x] `booking_stage_scaffold` (white bar), `booking_review_section`
      (edit link beside title, secondary-ink lines), `booking_step_header`
- [t] `form_screen`, `parcel_measurements`, `offline_banner`,
      `simulated_clock_banner`, `email_verification_banner`,
      `map_fullscreen_page`, `route_preview_map` (chrome only),
      `verification_code_field`, `profile_avatar`, `developer_mode_tile`,
      `app_version_label`

### Phase 3 -- member
- [x] `member_home_screen` (Figma: home)
- [x] `create_booking_screen` (Figma: booking, order-details x2, confirm
      order). Not done on purpose: the Figma's option cards for item type
      (the app has a free-text description) and its own calendar (the app
      uses date fields + the themed date picker).
- [x] `booking_detail_screen` -- status heading in its tone, bold reference,
      label-over-value meta
- [t] `member_orders_screen`, `member_profile_screen`,
      `saved_addresses_screen` (rendered; look right)
- [t] `address_picker_screen`, `address_form_screen`,
      `member_onboarding_screen`

### Phase 4 -- rider
- [x] `rider_home_screen` (Figma: rider-home)
- [x] `rider_route_screen` (Figma: route view, minus Accept/Decline)
- [x] `delivery_execution_screen` (Figma: delivery execution) -- not
      rendered yet (needs a BookingDetail fixture)
- [x] `delivery_pod_screen` (COD AlertCard, ink camera placeholder)
- [x] `rider_earnings_screen` (navy hero)
- [t] `pickup_proof_screen`, `rider_delivery_history_screen`,
      `rider_profile_screen`

### Phase 5 -- admin (Figma: admin home only)
- [x] `admin_home_screen`
- [t] `admin_orders_screen` (rendered: tabs + FAB look right),
      `admin_create_order_screen` (shares the booking widgets)
- [t] `admin_generate_batches_flow_screen`, `regenerate_batches_screen`,
      `admin_batch_detail_screen`, `batch_add_orders_screen`,
      `batch_split_screen` -- their navy map gradients already match `ink`
- [t] `member_review_screen`, `admin_rider_detail_screen`,
      `rider_form_screen`, `admin_analytics_screen`,
      `admin_ai_insights_screen`, `admin_invite_codes_screen`,
      `admin_profile_screen`

### Phase 6 -- auth and common
- [x] `login_screen`, `register_screen` (grey field labels; rendered)
- [t] `forgot_password_screen`, `verify_email_screen`,
      `pending_approval_screen`, `account_status_screen`
- [t] `notifications_screen` (rendered), `notification_preferences_screen`,
      `account_settings_screens`, `support_screens`,
      `terms_of_service_screen`

### Next passes worth doing on `[t]` screens
- Field labels that are not `'... *'` (e.g. "Remarks (optional)" style
  labels set with `titleMedium`) -> `fieldLabelStyle(context)`.
- `AppColors.amber` used as *text* colour (2:1 on white) ->
  `AppStatusColors.warning`; keep amber for icons and tints.
- Ad-hoc row cards in admin lists -> `ListRowCard` / `IconTile.neutral`
  where the tree allows it without moving keys.
- Fixtures for delivery execution, batch detail and the generate-batches flow
  so the harness can render them.

### Phase 7 -- QA
- [x] Render every harness screen (29) at 1.0 and 1.3 text scale: zero
      overflow errors at 1.3. One real large-text defect fixed (rider hero:
      "stops remaining" broke mid-word beside the button).
- [~] On-device pass on the Galaxy A51, 2026-11-03, side-by-side build
      (`RESKIN_BUILD=1 flutter build apk --release`, installs as "Renier
      Reskin" next to the real app; push and maps do not work in it).
      Walked as member (home, booking form, booking detail, orders,
      notifications, profile, sign-out dialog), rider (home, history,
      profile) and admin (home, manage, alerts). Fixed from it: greeting
      header wrap, amber counters, unread notification pink.
      Not reachable with staging data that day: rider route / delivery
      execution / POD (the QA rider had no batches), admin batch detail and
      generate flow (no draft batches), member review (no pending members).
      Do not create that data by hand -- the QA accounts are shared.
- [x] Those screens are covered by harness fixtures instead (2026-11-03):
      `rider_stop_shots_test.dart` (execution as delivery and pickup, POD
      with and without COD, pickup proof), `admin_batch_shots_test.dart`
      (batch detail read-only and edit, generate flow steps 1-2, add
      orders, split, regenerate), `detail_shots_test.dart` (booking detail
      out-for-delivery / confirmed / delivered, member review, rider
      detail). All 21 render at 1.0 and 1.3 with no overflow after fixes:
      the review-map fallback card was a fixed 230px (now a minimum), its
      pickup chips and one batch hue were navy-on-navy after the accent
      change, map pickup markers go green to match the design and the
      existing "pickup green" hint, the generate flow's Edit buttons are
      neutral under the red Confirm, and the last amber text (density
      warning, invite countdown, pending-verification banner) uses the
      warning tone.
- [ ] Decide whether to adopt the reskin (no merge into `main` until then)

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
