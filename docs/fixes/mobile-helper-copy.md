# Mobile helper-copy sweep

Completed 2026-10-03 on `fix/mobile-helper-copy`, based on `origin/main` at `49bd2e3`.

The sweep covers all `mobile/lib/`, with the requested onboarding, support,
terms, validators, error text, placeholders, headings and empty states preserved.
Twelve screen files changed (14 screens, because the account-settings file hosts
three forms). No backend, API, validation, session, navigation or submission logic
changed. The shared account description and batch-stepper subtitle are optional
visible elements, guarded by named predicates with comments. The unused
`_FieldHint` widget and banner-only `isToday` local were removed.

## Inventory and decisions

The baseline contains 24 `helperText:` sites, 88 `textTertiary` color sites across
all of `mobile/lib/` (including theme, icons, labels and values), and 23 `subtitle:`
sites. The searches were extended to `_FieldHint`, descriptions, custom cards,
and secondary-colored text. Color alone was not treated as evidence of clutter.

Every helper site below uses the baseline line number, before deletions:

| File under `mobile/lib/screens/` | Line | Decision |
| --- | ---: | --- |
| admin/admin_create_order_screen.dart | 234 | Cut sender phone narration |
| admin/admin_create_order_screen.dart | 254 | Cut address format already present in placeholder |
| admin/admin_create_order_screen.dart | 285 | Keep: `Different from pickup address` |
| admin/admin_create_order_screen.dart | 316 | Cut recipient phone narration |
| admin/admin_create_order_screen.dart | 336 | Cut default-description mechanics |
| admin/admin_create_order_screen.dart | 381 | Keep: `Excludes delivery fee; max PHP 1,000,000` |
| admin/admin_create_order_screen.dart | 569 | Preserve reusable helper forwarding and existing two-line allowance |
| auth/forgot_password_screen.dart | 239 | Keep: `Registered email`; remove unnecessary two-line allowance |
| auth/forgot_password_screen.dart | 312 | Keep: `Uppercase, lowercase, number, special character`; retain two lines |
| auth/register_screen.dart | 357 | Keep: `Invite codes: Renier Express on Facebook`; retain two lines |
| auth/register_screen.dart | 385 | Preserve: `As printed on your DCPH ID` |
| auth/register_screen.dart | 408 | Cut email delivery mechanics |
| auth/register_screen.dart | 428 | Keep: `11 digits, starting with 09` |
| common/account_settings_screens.dart | 803 | Same password composition fragment as reset; retain two lines |
| member/create_booking_screen.dart | 937 | Cut sender phone narration |
| member/create_booking_screen.dart | 1055 | Cut recipient phone narration |
| member/create_booking_screen.dart | 1107 | Cut notes examples already supplied by placeholder |
| member/create_booking_screen.dart | 1155 | Cut item-description helper sentence |
| member/create_booking_screen.dart | 1300 | Cut positional handling-notes explanation |
| member/create_booking_screen.dart | 1357 | Keep: `Excludes delivery fee` |
| member/saved_addresses_screen.dart | 513 | Cut label restatement |
| member/saved_addresses_screen.dart | 530 | Cut address format already present in placeholder |
| rider/delivery_pod_screen.dart | 1064 | Keep: `Required when marked Paid` / `Optional when no payment collected` |
| rider/delivery_pod_screen.dart | 1082 | Keep computed `Shortfall: PHP ...`; cut remittance narration |

Result: 12 helper sites removed, 12 remain including the forwarding parameter.
No theme change. Existing per-field two-line allowances remain where needed.

The other inventory decisions:

- Booking: cut rhetorical pickup/delivery questions, handling-section narration,
  and saved-address selection instructions. Preserve `Parcel Size & Weight` and
  `Special Handling`. Keep `All three dimensions or none`: the optionality
  justification is gone, while the validation constraint remains. Keep the COD
  subtitle in both member and admin forms as `Rider collects item amount from
  recipient`. Same-day pickup retains timing and acceptance-window information
  in short fragments; refusal messages remain unchanged.
- Registration: cut the repeated introductory paragraph, upload-method
  instruction, and photo-source subtitles. Keep the photo-or-code requirement,
  approval gate, code lifetime and single-use constraint in compact banner copy.
- Account forms: cut profile justification, obvious camera instruction, phone
  narration, password re-entry justification, new-email sign-in narration, and
  password-choice advice. Keep the email code destination and password rules.
- Auth verification/reset: keep the code destination and registered-email
  requirement; shorten explanatory prose. Preserve API acknowledgement/error
  messages and the security result that other devices have been signed out.
- Rider POD/pickup: cut completion/notification narration. Keep photo requirement,
  paid/unpaid collection requirement, computed cash shortfall, and the payment
  prerequisite for completion as fragments. Camera instructions, metadata,
  reference codes and signature prompts remain meaningful control/data content.
- Admin order creation: cut pending-pool narration and redundant field helpers.
  Keep separate pickup/dropoff requirement, COD charge explanation and amount cap.
- Admin batch flow: cut date-selection, batching, clustering-override, maximum-cap
  restatements and rider-notification narration. Keep the minimum-stop behavior,
  map interaction/color key, draft-discard consequence, selected-rider scope and
  unassigned-stop requirement as compact fragments. Batch IDs, counts, statuses,
  processing/cancellation progress and validation warnings remain unchanged.
- Admin profile/order sheets: cut capacity and assignment explanations. Keep fee
  responsibility and the fact that a rejection reason is sent to the applicant.
- Other tertiary-color hits are icons, labels, counts, dates, reference codes,
  contact/address data, ETA provenance, model/cache status, error recovery,
  signature prompts, empty states, shared styling, or excluded support prose.
  They remain unchanged.
- Other subtitles contain account identities, batch/order context, rider state,
  settings values, export format, or the developer-control explanation. They
  remain unchanged. Login's sign-in prompt identifies the otherwise branded
  header. Pending/account-status screens communicate account state.
- All four notification category descriptions stay verbatim as requested.
  The channel introduction, map/pin instructions, offline warnings and email
  verification banner retain information needed to understand those controls.
  The explanatory pending-approval/status content is the content of those pages,
  rather than filler beneath form fields.

## Verification

Commands ran from the isolated checkout's `mobile/` directory, in this order:

```text
flutter analyze
1 issue found.
info: deprecated_member_use
lib/screens/admin/admin_batch_detail_screen.dart:1294:7

flutter test --dart-define=API_BASE_URL=https://renier-api-staging.up.railway.app
00:09 +178: All tests passed!
```

The only analyzer issue is the pre-existing `onReorder` deprecation. No new lint
issues remain. `git diff --check` passed. Diff inspection confirmed no changes to
validator, `errorText` or `hintText` properties. All five original item-handling
validation assertions remain unchanged and pass.

Unmodified `origin/main` was separately verified: one pre-existing analyzer info and
162 passing tests. The user-reported 168 belongs to the original dirty checkout:
four untracked account-route tests and two uncommitted email-flow tests are not
on `main`. They were neither copied into this branch nor changed. The final
count is 162 + 16 new regression cases = 178.

The new cases assert stable fields/headings alongside the helper invariant, or
the retained meaningful constraint/control description. The requested validation
case first proves `Weight cannot exceed 100 kg` still renders, then checks that
the unrelated item field no longer has narration; the error assertion already
passes on the baseline. This makes its baseline failure demonstrate the copy
change without pretending validation was previously broken.

All 16 new tests were run against unmodified production code at `49bd2e3`, with
the final test fixtures. The selected suites reported `+18 -16: Some tests
failed.` The following are verbatim assertion/description excerpts; stack traces
are omitted:

```text
AdminGenerateBatchesFlowScreen keeps constraint labels without repeated cap copy
Expected: <1>
  Actual: <3>

RegisterScreen keeps email label without helper narration
Expected: null
  Actual: 'Your codes and receipts are sent here'

AdminOrdersScreen keeps assignment heading without narration
Expected: <1>
  Actual: <2>

ForgotPasswordScreen keeps the registered email constraint
Expected: 'Registered email'
  Actual: 'Use the email you registered with'
   Which: is different.
          Expected: Registered ...
            Actual: Use the em ...
                    ^
           Differ at offset 0

item description field carries no helper sentence
Expected: null
  Actual: 'Name the contents and the count so the rider can check the parcel.'

VerifyEmailScreen keeps the code destination
Expected: exactly one matching candidate
  Actual: _TextWidgetFinder:<Found 0 widgets with text "6-digit code sent to test@example.com": []>
   Which: means none were found but one was expected

EditProfileScreen keeps field labels without field notes
Expected: equals ['Full name', 'Juan Dela Cruz', 'Contact number', '09171234567'] unordered
  Actual: [
            'Full name',
            'Juan Dela Cruz',
            'Contact number',
            '09171234567',
            'Riders use this number to coordinate pickups and deliveries.'
          ]
   Which: has too many elements (5 > 4)

ChangeEmailScreen keeps password label without justification
Expected: equals [
            'New email',
            'juan.delacruz@gmail.com',
            'Current password',
            'The password you sign in with'
          ] unordered
  Actual: [
            'New email',
            'juan.delacruz@gmail.com',
            'Current password',
            'The password you sign in with',
            'Holding a signed-in phone is not enough to move an account to another inbox, so your
password is checked again here.'
          ]
   Which: has too many elements (5 > 4)

ChangePasswordScreen keeps composition rules by new password
Expected: exactly one matching candidate
  Actual: _TextWidgetFinder:<Found 0 widgets with text "Uppercase, lowercase, number, special
character": []>
   Which: means none were found but one was expected

validation errors still render under the fields
Expected: null
  Actual: 'Name the contents and the count so the rider can check the parcel.'

SavedAddressesScreen keeps address format and plain label
Expected: null
  Actual: 'What you will recognise this entry by'

cash on delivery still states who is charged
Expected: 'Rider collects item amount from recipient'
  Actual: 'The rider will collect the item amount from the recipient.'
   Which: is different.
          Expected: Rider coll ...
            Actual: The rider  ...
                    ^
           Differ at offset 0

AdminCreateOrderScreen keeps address constraint and COD meaning
Expected: null
  Actual: 'The rider calls this number at pickup'

DeliveryPodScreen keeps paid amount requirement and shortfall
Expected: 'Required when marked Paid'
  Actual: 'Required for COD deliveries marked as paid.'
   Which: is different.
          Expected: Required when marke ...
            Actual: Required for COD de ...
                             ^
           Differ at offset 9

PickupProofScreen keeps photo requirement by capture control
Expected: exactly one matching candidate
  Actual: _TextWidgetFinder:<Found 0 widgets with text "Pickup photo required": []>
   Which: means none were found but one was expected

AdminProfileScreen keeps capacity label without explanation
Expected: equals ['Daily Capacity', 'Max stops / day', 'stops', 'Cancel', 'Save'] unordered
  Actual: MappedIterable<Text, String?>:[
            'Daily Capacity',
            'Set the maximum number of stops accepted per day. This controls the capacity shown
during booking and batch generation.',
            'Max stops / day',
            'stops',
            'Cancel',
            'Save'
          ]
   Which: has too many elements (6 > 5)
00:04 +18 -16: Some tests failed.
```

## QA consumers and original working tree

Every removed or replaced full string was searched with `rg -F` across the
original checkout's `qa/test-cases/` and `qa/objectives/` text files, with an
additional search for computed shortfall wording and the POD payment warning.
The update covers 19 steps across these 12 scripts:

- `qa/test-cases/scenarios/rider/QC-S-RDR-015-dino-captures-a-signed-paid-delivery.md`
- `qa/test-cases/scenarios/rider/QC-S-RDR-001-recipient-short-on-cash-cod-delivery.md`
- `qa/test-cases/scenarios/rider/QC-S-RDR-020-dino-marks-a-cod-order-unpaid-in-the-app.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-055-maria-requests-same-day-pickup-near-an-available-rider.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-033-jun-books-a-cash-on-delivery-parcel.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-002-ana-registers-with-an-id-photo-and-waits-for-approval.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-016-maria-changes-her-password-while-signed-in.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-003-carlo-joins-with-a-valid-invite-before-it-expires.md`
- `qa/test-cases/scenarios/member/QC-S-MEM-012-maria-requests-a-password-reset-code.md`
- `qa/test-cases/scenarios/cross-role/QC-S-X-017-dino-submits-pod-offline-and-liza-waits-for-cash-figures.md`
- `qa/test-cases/scenarios/cross-role/QC-S-X-002-one-parcel-moves-from-booking-through-signed-delivery.md`
- `qa/test-cases/features/pod/QC-POD-001-over-collection-is-refused-on-cod-delivery.md`

The updates are in [mobile-helper-copy-qa.patch](mobile-helper-copy-qa.patch).
`git apply --check` passes against the user's original checkout. Updated review
copies were searched again: none of the old quoted copy or cash-shortfall prose
remains. No matching strings were found in objective text files.

The QA patch is deliberately not applied to the original checkout. The entire
`qa/test-cases/` directory is untracked user work and absent from `main`; adding
those scripts would bundle unrelated work, while modifying them in place would
violate the instruction to leave the working tree as found. The patch contains
only the requested wording changes and can be applied once that suite is added
to the branch. This is the remaining integration step; the text updates are
prepared and checked, but those original scripts remain unchanged.

`qa/objectives/Renier-Express-Objective-Test-Results.xlsx` was not inspected or
edited; its copy assertions need manual review. The other untracked QA workbook
was also left alone. All original dirty/untracked paths and the original branch
remain unchanged. No PR was opened.

## Design divergences (design files unchanged)

Exact full-string searches across `docs/design/Design Files/` found no exact
matches for the old strings, so the affected screen specifications were read for
semantically equivalent intended copy:

- `03-Member Screens.md:86-89`: the two-part verification/photo-review prose is
  now compact requirement/approval fragments. The photo-or-code gate remains.
- `03-Member Screens.md:282`: the prototype contact helper is absent; sender
  contact fields have labels/placeholders without phone-use narration.
- `03-Member Screens.md:311`: the intended item-description helper is absent;
  the item heading, field, example and validation remain.
- `04-Rider Screens.md:470`: the delivery-completion/sender-notification helper
  above the submit button is removed.
- `04-Rider Screens.md:438`: the camera guideline remains unchanged because it
  is meaningful capture guidance. The older received-by helper at line 453 was
  already absent before this task; it is not a new divergence.
- `02-Admin Screens.md` and the component/Figma implementation documents do not
  specify the exact edited admin helper strings. No new exact-copy divergence
  was found there. Prototype differences unrelated to this task were not edited.

No physical handset retest, release build, deployment, backend tests or workbook
review was performed: the requested verification was Flutter analysis and the
complete widget/unit suite, and this task changes visible copy only.

## Follow-up copy removal (2026-10-04)

The keep-decisions above for `All three dimensions or none` and the COD
subtitle were reversed: the dimension subtitle and COD narration are now
removed from the member form, and COD narration is removed from the admin
form too. Booking-form example hints and the admin dashboard counter note
were removed. Both member address hints retain `Tap to pick on the map`.
The dimension validation rule is unchanged. The admin item-description
example remains outside this follow-up scope.

### Shared dimension feedback (2026-10-04)

Length, Width and Height now display one shared validation error below the
row, rather than repeating errors below each input. Numeric limits and the
all-three-or-none rule still block invalid bookings; the first numeric error
names its field, and feedback updates as dimensions are corrected or cleared.
Weight retains its separate validation feedback.
