# TC-005: POD photo draft retention

Verified on October 3, 2026, in an isolated worktree based on main commit
`49bd2e3`. The original checkout and its existing uncommitted changes were
left unchanged.

## Delivered behavior

- Camera and test-photo captures save photo bytes and capture time locally,
  under a separate SharedPreferences key for each stop. Drafts cannot be
  replayed by the delivery outbox.
- Reopening POD restores the photo and capture time after loading a booking
  whose status is `out_for_delivery`. Other statuses delete the stale draft.
- Both the title-bar arrow and system back use one exit handler. Persisted
  photos alone do not prompt. Signatures, edited delivery fields, payment
  changes, and photos whose local save failed require discard confirmation.
  Cancelling stays on the screen; leaving anyway keeps the saved photo.
- A capture/save in progress blocks exit and submission until it finishes.
- Accepted submissions and successful offline queues clear the draft before
  returning `true`. Failed submissions/queues retain it. Other exits return
  null so the execution screen refreshes without treating the stop as complete.

The existing test-photo JPEG could not be decoded by Flutter. It was replaced
with a valid JPEG fixture so both capture and restored previews can be tested.
The image-picker platform interface is now an explicit dev dependency, at the
already locked version, for the fake-camera test.

## Before-fix evidence

The seven required widget cases were run against the original screen before
implementation: five failed and two passed.

| Case | Original result |
| --- | --- |
| Captured photo persists before exit and survives reopening | Failed: no stored photo; the original test JPEG also raised an invalid-image error. |
| Exit with no unsaved fields, arrow and system back | Both passed; these protect the existing no-prompt behavior. |
| Signature discard confirmation, arrow and system back | Both failed: no confirmation dialog was shown. |
| Successful submit clears draft | Failed: seeded draft remained after completion. |
| Inactive stop discards draft | Failed: seeded draft remained. |

The two-stop store test was attempted before the store existed and failed to
compile because `PodDraftStore` and `PodDraft` did not exist. After implementing
it, concurrent saves, fresh-instance reads, and removing only one stop passed.

The supplemental tests were also compared against the original screen logic,
using the new store/provider and a valid test JPEG to isolate behavioral
failures. Of all 19 cases, 16 failed; the no-change exits and store unit test
passed. Additional failures covered camera persistence, pending-save exit
blocking, failed-save warnings, real drawn signatures, every editable text
field, offline cleanup, and guarded exits after failed submissions/queues.

## Final verification

Commands run from `mobile/` on the isolated task branch:

```sh
flutter pub get
flutter analyze
flutter analyze --no-fatal-infos
flutter test --dart-define=API_BASE_URL=https://example.test --dart-define=ENV=test test/delivery_pod_draft_test.dart
flutter test --dart-define=API_BASE_URL=https://example.test
```

- Dependencies resolved successfully.
- All 19 focused cases passed; all 181 mobile tests passed.
- Plain analysis exited 1 for one pre-existing informational deprecation:
  `onReorder` in `admin_batch_detail_screen.dart:1294`. Baseline analysis showed
  the same issue. There are no new analyzer errors, warnings, or infos.
- CI-style analysis with `--no-fatal-infos` passed.
- `git diff --check` passed.

## Limits and excluded work

No device or emulator reproduction was performed. Camera, backend, session,
preferences, and upload behavior were exercised through widget/unit-test fakes;
real platform camera and disk persistence still need device QA for TC-005.

`pickup_proof_screen.dart` still holds its photo only in screen state and has
no PopScope, so the analogous pickup issue remains. It was inspected and left
unchanged as requested. Backend/upload contracts, the outbox schema and
key `pod.outbox.v1`, drain/replay, route signatures, existing TestKeys, and
signature-stroke persistence were left unchanged. No PR was requested.
