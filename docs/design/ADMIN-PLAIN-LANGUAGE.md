# Admin plain-language pass

Branch `feature/visual-refresh`, starting from `2e6ff01`. Goal: a first-time,
nontechnical administrator can run the admin side of the app without coaching.

This pass is allowed to change admin-facing wording (it is exempt from rule 2 of
[VISUAL-REFRESH.md](VISUAL-REFRESH.md)). It may change behaviour only where a
phase below says so. Everything else stays as the reskin left it: keys,
semantics identifiers, callbacks, routes and API calls.

Review gate: `python3 -I tool/copy_guard.py 2e6ff01 --behaviour <files>` from
`mobile/` lists every string change for review and fails on any behaviour
change outside the files a phase allows.

## Verified facts the wording relies on

Each was checked in code; file references are as of `2e6ff01`.

| Topic | Fact |
|---|---|
| Booking vs order | The same record. Admin screens load and create it through the booking API (`adminBookings`, `/admin/bookings`). The admin UI says **booking**. |
| Stop | A booking makes two stops: a pickup on its pickup date and a delivery on its delivery date. They can fall on different days, so one day's batches may hold only one of a booking's stops. |
| Batch | A group of pickup and delivery stops for one date, assigned to one rider. Generated batches start as **drafts** (not confirmed). |
| Route / stop order | The order the rider visits a batch's stops. Arranging stops is a separate step from confirming. |
| Daily capacity | Limits **bookings** (not stops) per **delivery date**, across the whole operation (not per rider). Cancelled bookings do not count. When a date is full, new bookings for that date are refused ("Selected delivery date is at capacity"); they are not moved to another day. When demand forecasting is on, the limit in force can be lower than the setting (`ai.service.ts:252-292`). Same-day (intraday) requests do not check it. |
| Booking cutoff | Philippine time (UTC+8), 24-hour value stored as `HH:mm`, default 20:00. A member booking made at or after the cutoff can choose a pickup no earlier than the day after tomorrow; before it, tomorrow. Earlier dates are refused, not moved. Same-day requests close at the cutoff. Admin-created bookings skip the date rule. |
| Delivery fee | Applies to bookings created after the change. Existing bookings keep the fee they were created with. |
| Confirming batches | Needs a rider on every batch. Sets the bookings to assigned, notifies the rider ("Batch confirmed") and each sender ("Order assigned to batch"), then the app arranges each batch's stop order. |
| Rider match % | A rough score from the rider's status (available / on a route), whether their coverage area is near the batch, and how many stops they already carry. Shown between 58% and 98%. It is **not** a probability of success. |
| Merge | The batch you are viewing moves its stops into the batch you pick, then is deleted. The receiving batch keeps its rider (or takes this one's), goes back to draft, and needs its stop order arranged again. |
| Remove stop | The stop leaves the batch and waits, unbatched, for the same date. A same-day pickup takes its delivery with it. |
| Delete batch | Only drafts. The stops stay and wait for another batch on that date; the bookings are kept. The rider, if any, is told the batch was removed. |
| Discard while generating | Does not stop the running request. When it finishes, every draft batch for that date is discarded and the screen closes. |
| Export (Settings) | Every booking, all dates and statuses including cancelled, as CSV. It was copied to the clipboard. |
| Export (Reports) | Bookings whose delivery date is in the selected range. |
| Generation progress | No real progress is reported; the old percentage was a timer. |
| Completion rate (Reports) | Delivered bookings / all bookings whose delivery date is in the range, including cancelled and unfinished ones. |
| Failed attempts (Reports) | Bookings whose current status is failed attempt, not a count of attempts. |
| Completion rate (Rider) | Delivered / (delivered + failed) for that rider's completed delivery stops in the range. |
| Volume by day | Always the 7 days ending on the range's last day. |
| Demand forecast error | Average difference between predicted and actual bookings per day, measured on the data the forecast learned from. The "%" figure is the same difference as a share of the day's bookings, over days that had bookings. Neither is a guaranteed range. |
| Delivery time estimate | Average difference in minutes between estimated and actual delivery time. "Within 30 minutes" = share of estimates that were 30 minutes or less off. |
| Forecast chart | Bars = predicted bookings per day; the second mark = the upper end of the forecast range. |
| DCPH | Diecast Philippines (`terms_of_service_screen.dart:25`). |

## Vocabulary

Use these words on admin screens. ASCII only (straight quotes, `-` not em
dashes) unless a file already uses something else.

| Say | Not |
|---|---|
| booking, bookings | order, orders (as a record) |
| stop (one pickup or delivery visit) | order, job |
| batch | route batch, job |
| stop order | route optimization, optimized route |
| Arrange stops / Arrange stops automatically | Optimize, Run VRP Optimization |
| draft batch | unconfirmed batch |
| stops without a batch / waiting for a batch | orphaned stops, unassigned pool, pending pool |
| Update predictions | Retrain models |
| Estimated delivery time | Delivery ETA |
| Notification settings | Push Preferences |
| Batch settings / Business settings | Batch / Business Configuration |
| Create delivery booking | New Manual Delivery |
| Diecast Philippines (DCPH) ID on first use, then DCPH ID | DCPH alone |
| Create batches, Creating batches | Generate, Generating, generated |
| Redo batches | Regenerate |
| Reports | Analytics, Analytics Dashboard |
| Predictions, booking predictions | AI Insights, Demand Forecast, models |
| Create invite code | Generate Invite Code |
| Daily booking limit | Daily booking capacity, capacity |
| coverage area | coverage zone |
| draft | unconfirmed; Unassigned (as a batch status) |
| Batches on the map, Stops in this batch | Batch distribution preview, Batch stop preview |
| Stops on the map | Route Preview |
| No batches to merge with | merge targets |
| stop order | stop sequence, sequence |

Statuses keep the labels the app already shows, except that a draft batch reads
**Draft**. A **hub** is the base a batch runs from (Bulacan or Makati); explain it
where it first appears.

The list above is not the check. Every admin-visible string gets read, including
shared widgets, model labels and backend messages shown through `describeError`.

## Writing rules

- Say what the action does. Prefer short sentences and familiar words.
- Put the consequence before the button that commits it.
- Every number has a unit and a period ("Deliveries today", "bookings/day").
- Errors: what happened, what is affected, what to do next. No HTTP codes or
  exception names on normal screens; developer mode keeps the detail.
- Tell failed-to-load apart from nothing-to-show.

## Phases

| Phase | Files | Behaviour allowed |
|---|---|---|
| 1. Batch workflow | generate flow, regenerate, split, add stops, batch detail | Replace the timer progress with an honest indeterminate indicator |
| 2. Other admin screens | home, orders, create booking, member review, invite codes, rider detail, rider form, shell | Dashboard stat taps only if a label change makes the target wrong |
| 3. Settings, export, reports | profile, analytics, AI insights | Time picker for cutoff; CSV export as a shared file |
| 4. Shared errors | `utils/error_messages.dart`, `services/api_client.dart` | Hide status codes and raw exception text outside developer mode |
| 6. Remaining technical terms | every admin string, shared widgets, batch/route backend messages | Wording only |
| 5. Verification | tests, visual harness at 1.0 and 1.3 text scale | none |

## Status

- [x] Phases 1 to 4: batch workflow, other admin screens, settings and reports,
  shared errors
- [x] Phase 5, automated part: tests, copy guard, renders at 1.0 and 1.3 text scale
- [x] Phase 6: remaining technical terms
- [x] Visual regression against `2e6ff01`, on fixtures and on the QA handset
- [x] On-device check of the share sheet and time picker (opened and dismissed;
  nothing saved or sent)

The plan's final acceptance is **not met yet**: it depends on the items under
"Still to do".

Export offers **Share file** and **Copy data**. There is no separate Save file
action: saving goes through the share sheet (Files, Drive).

## Still to do

Needed before this work counts as finished.

**Owner**

1. Run the usability sessions with nontechnical admins (plan section 10): the
   seven tasks without coaching, then revise whatever confuses people. No real
   admin has tried this wording yet.
2. Test maps and push notifications on a real-package build. The reskin package
   has neither, so they were never exercised with this UI.

**Engineering**

3. Check the batch wording in `batch.service.ts` on staging after merging; a
   merge to `main` that touches `backend/` deploys it. Until then staging sends
   the old text: "Only unconfirmed batches...",
   `Use POST /admin/batches/:id/unconfirm...`, and the rider notification "ready
   for route optimization". The Draft label is already handled in the app.
4. Run the full admin workflow in a controlled staging scenario: create, review,
   confirm, arrange stops, change rider, split, merge, remove, redo. Use the
   simulation harness with a restore point, because these steps write data and
   staging has no draft batches. So far they are covered by fixtures only.
5. Finish reviewing the renders. The lower-change phone comparisons were measured
   but not looked at one by one, and the 1.3x renders were not re-viewed after
   the final wording changes.
6. Give recovery a real control where the screen only has words. The move-stop
   and merge sheets say to close and try again, with no retry button. Session
   errors on the predictions, batch detail and date summary screens ask the admin
   to sign in again with no sign-in control in that view.
7. Add test assertions for the pull-to-refresh fix on Predictions. The new error
   titles on Predictions and the move-stop and merge sheets are also unasserted.
8. Add fixture data for `rider_profile`, `rider_history` and `notification_prefs`,
   which render an error card in the harness, so their loaded screens are compared.
9. Fix or quarantine the `app.e2e-spec` full-fleet test (6 vs 7 batches). It failed
   on every run on 2026-11-04, including on untouched `2e6ff01`.

## Out of scope

Found during this work and left alone on purpose. None of it blocks the admin
acceptance criteria, but each needs its own decision.

**Other roles' wording.** This pass covered admin only.

- Rider screens still say "optimized" (`rider_home_screen.dart`,
  `rider_route_screen.dart`), and the shared map keeps its "Route Preview" title
  for riders.
- Member and rider screens mix "order" and "booking", and the sender notification
  still reads "Order assigned to batch".
- Rider screens still use "Unable to load..." titles, which do not follow the
  error pattern here.

**Behaviour the new wording describes but does not change.**

- Same-day (intraday) requests skip the daily booking limit. The settings text does
  not claim otherwise, but it is a real gap in the limit.
- With predictions on, the limit in use can be lower than the setting (50 against a
  setting of 150 on staging). The app explains that it can happen, not why it did
  on a given date.
- "Bookings per day" always shows the 7 days ending on the range's last day, even
  for a longer range.
- Completion rate includes cancelled and unfinished bookings, so a recent range
  reads low. Rider completion rate mixes delivered stops with failed bookings.
- Prediction error is measured on the data the model learned from, so it flatters
  the model. Staging shows a 138% typical miss, which is accurate but will alarm a
  first-time reader.
- The rider match score is calculated in the app from fixed rules and coverage-area
  text. Only its description changed.
- Dashboard "today" counts ignore the staging simulation clock.

**Features the plan did not ask for.**

- A separate Save file action, which would need a file-saving package.
- A retry button on the Reports error state, which uses pull-to-refresh.

**Project upkeep.**

- `tool/reskin_guard.py` and `tool/parity_check.sh` forbid text changes, so they now
  report this pass. Use `tool/copy_guard.py` against `2e6ff01` for this work.
- `share_plus` is a new dependency.
- The `RESKIN_BUILD` switch and the extra Firebase client stay for side-by-side
  builds. They do nothing unless `RESKIN_BUILD=1` is set.
- The `rider route` shot cannot render the Google Maps view in the harness.
- CI still runs only `flutter analyze` for mobile, so none of these tests gate a merge.

## Visual regression

Two layers, both comparing a base commit with the working tree:

1. **Fixture renders** (deterministic): run `test_visual/*_test.dart` with
   `--update-goldens` at `TEXT_SCALE` 1.0 and 1.3 in a checkout of each, using the
   same `test_visual` folder, then
   `dart run tool/visual_diff.dart BASE HEAD OUT` from `mobile/`.
2. **Real device** (live staging data): install a `RESKIN_BUILD=1` APK of each on
   the QA handset, run `node device/visual-capture.mjs OUT [--share]` from `qa/`,
   then diff with `--top=110` to skip the status bar clock.

The tour is read-only and checks each screen by its ids. Its screenshots hold
live names and addresses, so keep them out of git. The batch review, confirm and
arrange steps need draft batches, which staging lacks, so only fixtures cover them.

Harness gaps: `rider_profile`, `rider_history` and `notification_prefs` render an
error card (no fixture data), and `rider route` fails on the Google Maps view.
