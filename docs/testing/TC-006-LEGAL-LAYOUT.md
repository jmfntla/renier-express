# TC-006: Terms of Service layout

Verified on October 3-4, 2026 (Philippine Time), on `fix/terms-service-layout`,
based on `main` at `49bd2e3`, in an isolated worktree. The original checkout and
its unrelated uncommitted changes were preserved.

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

## Device checks and screenshots

After the Samsung SM-A515F was unlocked, manual checks passed at its existing
phone-width configuration (1080x2400 pixels, density 450, or 384 logical pixels
wide):

- Opened Terms of Service from the signed-in rider profile.
- Scrolled through the document: headings, dividers, hanging indents, and the
  labelled contact rows render cleanly. There is no legal date at the end.
- Signed out, opened Register, and tapped its Terms of Service link. The full
  legal page opened while signed out. Its back button returned to Register.
- Opened Privacy Policy from Register and scrolled to Policy updates. Its answer
  ends with the original notification sentence and has no date.
- Restored the phone's existing rider session after the signed-out check and
  removed the temporary encrypted session backup.

Screenshots:

- [Terms from rider profile](screenshots/tc-006/terms-from-rider-profile.png)
- [Booking Policy bullet alignment](screenshots/tc-006/terms-bullet-alignment.png)
- [Contact rows without a date](screenshots/tc-006/terms-contact.png)
- [Terms from signed-out Register](screenshots/tc-006/terms-from-register.png)
- [Privacy Policy updates without a date](screenshots/tc-006/privacy-policy-updates.png)

Admin and member profile entry points were inspected in source and left
unchanged; the rider profile was the profile entry point exercised on the phone.
No requested checks remain outstanding.

No PR was opened, as requested.
