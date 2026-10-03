# Flutter user-facing copy cleanup

Date: 2026-10-03 (Asia/Manila)
Branch: `fix/flutter-user-facing-copy`, based on fetched `origin/main` at `49bd2e3`.

## Delivered changes

- Removed the ETA provenance caption and its unused `isModel` local. The label
  and `~N min` remain, and `etaSource` remains in the API/model contract.
- Member live tracking retains `Waiting for GPS`, `GPS Active`, `Last updated`,
  and the human-readable dropoff destination. Removed destination/rider
  coordinates and GPS accuracy. Replaced the delivery-ping sentence and all
  three map-fallback explanations with short user-facing copy.
- Address picker now says `Map search is unavailable.` Its configuration branch
  is unchanged and the notice uses a map icon.
- Batch generation describes grouping nearby stops, setting stops per batch,
  regenerating groups, and assigning unassigned stops. Included the additional
  captions at original lines 1286 and 1489 as well as the listed locations.
  Review-map fallback says `Map preview unavailable` / `Review the stop sequence below.`
- Both supplied screenshots show `CreateBookingScreen` (New Booking), extending
  the original inventory. Shortened the item, dimensions, COD and item-amount
  guidance; removed the redundant handling-notes helper. Validation messages,
  payment amounts, field labels, and submission logic are unchanged.
- Updated the member GPS and map-fallback descriptions in
  `docs/architecture/BUSINESS-RULES-AND-PROTOCOLS.md`.

No fetching, status, persistence, map-selection or API rules were added or
changed. No new runtime predicates were needed for these copy/element edits.

## Regression tests before the fix

Only the test fixture and tests had been changed when this command ran; all
production screens were still the originals from `main`:

```sh
cd mobile
flutter test --dart-define=API_BASE_URL=https://renier-api-staging.up.railway.app test/booking_detail_screen_test.dart --plain-name 'BookingDetailScreen implementation-detail copy' --reporter expanded
```

Exit code: 1. All four new cases failed. The ETA invariant is exercised
separately with `etaSource: 'xgboost'` and `etaSource: null`. Verbatim failure
excerpts (dependency output, framework borders, and stacks omitted):

```text
00:00 +0 -1: BookingDetailScreen implementation-detail copy ETA card shows no model provenance caption (xgboost) [E]
Expected: no matching candidates
  Actual: _TextWidgetFinder:<Found 1 widget with text "Predicted from delivery history (AI)": [
            Text("Predicted from delivery history (AI)", debugLabel: ((englishLike bodySmall
2021).merge((blackMountainView bodySmall).apply)).copyWith, inherit: false, color: Color(alpha:
1.0000, red: 0.7216, green: 0.6588, blue: 0.6588, colorSpace: ColorSpace.sRGB), family: Roboto,
size: 12.0, weight: 400, letterSpacing: 0.4, baseline: alphabetic, height: 1.3x,
leadingDistribution: even, decoration: Color(alpha: 1.0000, red: 0.1137, green: 0.1059, blue:
0.1255, colorSpace: ColorSpace.sRGB) TextDecoration.none, dependencies: [DefaultSelectionStyle,
DefaultTextStyle, MediaQuery]),
          ]>
   Which: means one was found but none were expected

00:00 +0 -2: BookingDetailScreen implementation-detail copy ETA card shows no model provenance caption (null) [E]
Expected: no matching candidates
  Actual: _TextWidgetFinder:<Found 1 widget with text "Standard delivery-window estimate": [
            Text("Standard delivery-window estimate", debugLabel: ((englishLike bodySmall
2021).merge((blackMountainView bodySmall).apply)).copyWith, inherit: false, color: Color(alpha:
1.0000, red: 0.7216, green: 0.6588, blue: 0.6588, colorSpace: ColorSpace.sRGB), family: Roboto,
size: 12.0, weight: 400, letterSpacing: 0.4, baseline: alphabetic, height: 1.3x,
leadingDistribution: even, decoration: Color(alpha: 1.0000, red: 0.1137, green: 0.1059, blue:
0.1255, colorSpace: ColorSpace.sRGB) TextDecoration.none, dependencies: [DefaultSelectionStyle,
DefaultTextStyle, MediaQuery]),
          ]>
   Which: means one was found but none were expected

00:00 +0 -3: BookingDetailScreen implementation-detail copy live tracking omits raw coordinates [E]
Expected: no matching candidates
  Actual: _TextWidgetFinder:<Found 1 widget with text "Destination coordinates": [
            Text("Destination coordinates", debugLabel: (englishLike bodySmall
2021).merge((blackMountainView bodySmall).apply), inherit: false, color: Color(alpha: 1.0000, red:
0.1137, green: 0.1059, blue: 0.1255, colorSpace: ColorSpace.sRGB), family: Roboto, size: 12.0,
weight: 400, letterSpacing: 0.4, baseline: alphabetic, height: 1.3x, leadingDistribution: even,
decoration: Color(alpha: 1.0000, red: 0.1137, green: 0.1059, blue: 0.1255, colorSpace:
ColorSpace.sRGB) TextDecoration.none, dependencies: [DefaultSelectionStyle, DefaultTextStyle,
MediaQuery]),
          ]>
   Which: means one was found but none were expected

00:00 +0 -4: BookingDetailScreen implementation-detail copy map fallback never mentions an API key [E]
Expected: no matching candidates
  Actual: _TextContainingWidgetFinder:<Found 1 widget with text containing Google Maps key: [
            Text("Add a valid Google Maps key to view the live map.", debugLabel: (englishLike
bodySmall 2021).merge((blackMountainView bodySmall).apply), inherit: false, color: Color(alpha:
1.0000, red: 0.1137, green: 0.1059, blue: 0.1255, colorSpace: ColorSpace.sRGB), family: Roboto,
size: 12.0, weight: 400, letterSpacing: 0.4, baseline: alphabetic, height: 1.3x,
leadingDistribution: even, decoration: Color(alpha: 1.0000, red: 0.1137, green: 0.1059, blue:
0.1255, colorSpace: ColorSpace.sRGB) TextDecoration.none, textAlign: center, dependencies:
[DefaultSelectionStyle, DefaultTextStyle, MediaQuery]),
          ]>
   Which: means one was found but none were expected
00:01 +0 -4: Some tests failed.
```

## Verification on the isolated branch

Run in order from `mobile/`:

```sh
flutter analyze
flutter test --dart-define=API_BASE_URL=https://renier-api-staging.up.railway.app --reporter expanded
```

- Analysis: `1 issue found.` The sole finding is the pre-existing
  `deprecated_member_use` info for `onReorder` in
  `lib/screens/admin/admin_batch_detail_screen.dart:1294:7`. Analyzer exits 1
  because of that info. No findings were introduced by this task.
- Tests: `00:08 +166: All tests passed!` (exit 0). The branch base supplies 162 tracked
  tests; four were added. The pasted 168-test baseline described a different
  checkout state; unrelated uncommitted tests were deliberately excluded.
- Existing address-picker, booking-handling, payment, role-routing, and admin
  batch-flow tests also pass as part of the full suite.
- `git diff --check` passes. The removed member captions and labels are absent
  from production code; no user-facing clustering wording remains in the
  batch-generation screen. Internal identifiers and comments are preserved.
- A fresh worktree has no ignored `.env` asset. Copied `mobile/.env.example` to
  `mobile/.env` only there, then used the specified Railway API dart define.
  No runtime fallback or environment template was changed.

## Manual QA scenario and objective records

The original manual scenario is untracked in the user's checkout, so committing
its entire file would bundle someone else's work. Its precise step-18 update is
supplied in `flutter-user-facing-copy-qa.patch`, replacing `rider coordinates`
with the human-readable destination and the explicit absence of raw values.
`git apply --check` succeeded against the original checkout. The patch was not
applied there, to honor the request to leave that working tree as found.

After the scenario is brought into the target branch, the patch can be applied
from that checkout with:

```sh
git apply docs/testing/flutter-user-facing-copy-qa.patch
```

The objective Markdown/CSV records describe backend/model evidence rather than
these removed captions, so no historical test results were rewritten. The
already-modified `qa/objectives/Renier-Express-Objective-Test-Results.xlsx` was
opened read-only with bundled Python/openpyxl under the Spreadsheets skill.
Every cell on all 11 sheets was scanned for the offending phrases and retained
GPS-pill/timestamp phrases; none matched. No workbook was saved or changed.

## Deliberately unchanged

- The admin AI-insights screen, developer-mode tile, error strings, backend,
  `etaSource` model field, and `MapsConfig.isConfigured` map-selection branches.
- The pre-existing `onReorder` analyzer finding.
- Design records still prescribe `Running DBSCAN clustering...` at
  `docs/design/Design Files/02-Admin Screens.md:240`,
  `docs/design/Design Files/08- Figma Implementation pt1.md:1217`, and
  `docs/design/Design Files/08- Figma Implementation pt2.md:266`.
  The new app wording deliberately diverges; these records were not edited.
- No PR, APK build, deployment, device run, or live network behavior check was
  performed. Widget tests verify the changed render paths using repository
  stubs. The screenshots were inspected as scope references.
- The original checkout remains on `fix/ai-eta-latency` with its unrelated
  modifications and untracked files intact.
