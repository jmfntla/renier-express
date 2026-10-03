# TC-006: Terms of Service layout

Verified on October 3, 2026, on `fix/terms-service-layout`, based on `main`
at `49bd2e3`, in an isolated worktree. The original checkout and its unrelated
uncommitted changes were preserved.

## Change

Terms of Service now uses numbered headings and thin dividers directly on the
page background, without section cards. Paragraphs, bullet lists, and labelled
contact rows are separate widgets. Bullet text expands within its row so wrapped
lines align under the text. Spacing and colors use the existing design tokens.
The original title, back button, routes, and consent/profile entry points are
unchanged. All nine sections retain their wording, except for removing the
legal date. Privacy Policy only loses its trailing date sentence.

## Regression evidence

Before changing either screen, the five new widget tests ran against the
original implementation with:

```sh
cd mobile
flutter test --dart-define=API_BASE_URL=https://example.test test/terms_of_service_screen_test.dart
```

All five failed for their intended assertions:

| Test | Original failure |
| --- | --- |
| Terms has no date | Contact text contained `Last updated: June 2025.` |
| Nine numbered headings in order | `1. Acceptance of Terms` was missing |
| Separate bullet rows | Four Text widgets contained inline multiline lists |
| No section cards | Nine SurfaceCard widgets, exceeding the maximum of one |
| Privacy has no date | Policy updates text contained `Last updated: June 2025.` |

After the fix, all five pass. Tests render the complete document at 360 logical
pixels wide so below-the-fold content is checked too. Booking Policy has four
distinct rows, each with its own bullet and text inside an Expanded in that row.
The headings are checked in visual order. The Privacy Policy answers are always
visible, so no expansion taps are required. Google Fonts needed no extra setup
in these widget tests.

## Verification

- `flutter pub get`: passed.
- `flutter analyze`: one existing informational deprecation, unchanged from the
  baseline, in `lib/screens/admin/admin_batch_detail_screen.dart:1294`
  (`onReorder`). It was left alone.
- Analysis targeting the two changed screens and the new test: no issues.
- Targeted widget tests with the API dart-define above: 5 passed.
- `flutter test --dart-define=API_BASE_URL=https://example.test`: 167 passed.
- A normalized text comparison against the original source confirmed that all
  nine sections retain their wording after excluding the removed date and
  structural bullet/contact labels.
- `git diff --check`: passed.
- `flutter run -d RZ8NB03Y1BP`: built, installed, and launched the debug app on
  the connected Samsung SM-A515F, using the deployed Railway API from `.env`.
  Existing Gradle, Android Gradle Plugin, and Kotlin support warnings were left
  alone. Dependency update notices were also left alone.

## Remaining device check

The Samsung phone is PIN-locked. An unlock was requested, but the locked device
prevented opening Terms of Service from Register and a profile, and prevented
capturing the requested screen screenshots. These manual navigation and visual
checks remain unverified. No emulator is available on this host.

No PR was opened, as requested.
