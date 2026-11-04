# Rules for agents doing reskin passes

You are restyling Flutter screens on `feature/visual-refresh` to the design
language in `docs/design/VISUAL-REFRESH.md` (read section 2 first). The app
must behave **exactly** as it does on `main`. Every change you make is checked
by three tools after you finish, and anything they flag is rejected:

- `mobile/tool/reskin_guard.py` -- per file, the multiset of string literals,
  `TestKeys`/`Key`s, `onX:` callbacks, navigation calls, `ref.read/watch`,
  `setState`/`await`/`async` and `if/else/for/return/switch/try` must stay
  identical to `main`. Moving code is fine; adding, removing or editing any of
  these is a violation.
- `mobile/tool/parity_check.sh` -- renders screens on the branch and on `main`
  and requires identical interactive semantics (key, label, actions, enabled/
  checked/selected state) and the identical set of on-screen words.
- The 713-test suite, which finds widgets by key, text and sometimes by type.

## You MAY change (presentation only)

- Colours, but only to tokens from `lib/config/design_tokens.dart`
  (`AppColors.*`, `AppStatusColors.*`). No new hex literals unless the file
  already uses that exact literal for a map/chart series.
- Text styles: replace ad-hoc `TextStyle(fontSize: ...)` / `fontSize:` with
  the theme role it matches (`Theme.of(context).textTheme.X`, optionally
  `.copyWith(fontWeight/color)`). Keep hero numbers and map labels as they are.
- Field labels above inputs -> `style: fieldLabelStyle(context)`.
- Radii -> `AppRadii.sm` (12, inputs/buttons), `AppRadii.md` (14, cards),
  `AppRadii.pill` (8, pills/tags). `BorderRadius.circular(999)` on a pill or
  tag -> `const BorderRadius.all(AppRadii.pill)`. Do not change circles that
  are avatars, dots or round icon buttons.
- Card decorations (`Container` with white fill + border + radius, or a
  `BoxShadow`) -> `SurfaceCard`, or keep the Container but use
  `AppRadii.md`, `AppColors.border` and drop the shadow.
- Leading icons shown in a coloured circle in a list row -> `IconTile` /
  `IconTile.neutral` (rounded square), same icon.
- Spacing/padding values, `SizedBox` gaps, alignment and the layout of
  NON-interactive text (e.g. two Texts in a Row -> Column).

## Lessons from the first round (rejected changes)

- `Colors.transparent` stays `Colors.transparent`. `AppColors.surface
  .withValues(alpha: 0)` looks the same but is a different value, and tests
  assert the exact disabled-state colour.
- Don't swap a widget that a test locates by its decoration (e.g. the round
  status-icon `Container` in notifications, found by `BoxShape.circle`) for a
  kit widget. When unsure, restyle the existing widget's properties instead.

## You must NEVER change

- Any string literal (text, labels, hints, error messages, keys, route
  paths, format patterns) -- not even case, punctuation or whitespace.
- Any `Key`, `ValueKey`, `TestKeys.*` or `TestKeys.semantics(...)` wrapper,
  or which widget it is attached to.
- The widget TYPE of anything that carries a key or a callback
  (`ElevatedButton` stays `ElevatedButton`, `InkWell` stays `InkWell`,
  `TextButton` stays `TextButton`, `ListTile` stays `ListTile`...). Restyle it
  with `style:` instead.
- Any callback, its body, or the condition that enables/disables it
  (`onPressed: busy ? null : _save` stays exactly that).
- Conditions (`if`, ternaries that choose content), loops, `return`s,
  `async`/`await`, `setState`, provider reads, navigation, validators,
  input formatters, keyboard types, `maxLines`/`maxLength`, focus logic.
- The ORDER of interactive elements, and which text sits inside which
  tappable widget (moving a Text out of an InkWell changes its semantics).
- Anything under `lib/services`, `lib/providers`, `lib/models`,
  `lib/utils`, `lib/config/test_keys.dart`, `lib/app.dart`, `lib/main.dart`,
  or any test under `test/`.
- Semantics: do not add or remove `Semantics`, `ExcludeSemantics`,
  `MergeSemantics`, `tooltip:` or `semanticsLabel:`.
- Imports, other than adding `../../widgets/app_ui.dart` or
  `../../config/design_tokens.dart` when you start using them.

When a change you want would need any of the above, DON'T make it -- list
it in your report under "skipped (needs behaviour change)".

## Kit (lib/widgets/app_ui.dart)

`SurfaceCard({child, padding, tint, borderColor})`,
`InfoPill({label, backgroundColor, foregroundColor, icon})`,
`IconTile({icon, color, background, size})`, `IconTile.neutral({icon, size})`,
`EyebrowText(text, {color})`, `FormSectionTitle(title)`,
`fieldLabelStyle(context)`, `SectionHeader({title, actionLabel, onActionTap})`,
`EmptyStateCard({icon, title, message})`, `StatTile(...)`,
`AlertCard({child, tone: AlertTone.error|warning|info|success, title, icon})`,
`HeroCard({child, padding, color})`, `SequenceBadge({label, color, size})`,
`TimelineStop({label, children, dotColor})`.
Only use a kit widget where it replaces purely decorative structure; never
use one to wrap or replace a widget that has a key or a callback.

## How to work

1. Read the whole file before editing. Edit only the files you were given.
2. Do not run `dart format` on whole folders; format only files you edit if
   you format at all. Do not touch git (no add/commit/stash/checkout).
3. You cannot run `flutter`; the orchestrator runs analyze, the guard, the
   tests and parity and will send you any failures to fix.

## Report (required, in this shape)

For each file: a bullet list of the changes (what -> what), then
"skipped (needs behaviour change)" items, then anything you were unsure of.
Do not claim checks you did not run.
