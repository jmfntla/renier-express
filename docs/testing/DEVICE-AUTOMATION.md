# Driving the app on a real handset

How the on-device layer works, and why nothing here taps a coordinate.

## The short version

Android exposes one way to find a UI element from outside the app: the
accessibility tree (`AccessibilityNodeInfo`). Every external tool — UiAutomator,
Maestro, Appium — reads that tree and nothing else.

The app already feeds it. `mobile/lib/config/test_keys.dart` defines 342 stable
ids and a `TestKeys.semantics(key, child)` helper that wraps a widget in
`Semantics(identifier: ...)`. Flutter maps that to
`AccessibilityNodeInfo.setViewIdResourceName`, which arrives here as
**`resource-id`**. 401 call sites across the screens use it.

So a selector is just the id:

```bash
cd qa
npm run ui                                # what's on screen, as text
npm run ui -- --tap nav.manage
npm run ui -- --type admin.manage.search Demo
```

## No special build is needed

Flutter only collects semantics while some client asks for them, and
**uiautomator's own connection counts as that client**. The identifiers are
therefore present on the stock release APK.

Measured on SM-A515F / Android 13 against the shipped versionCode 12: the
identifier set was byte-identical with and without a
`--dart-define=UI_AUTOMATION=true` build, from the first dump after a cold
start, while `settings get secure accessibility_enabled` still read `0`.

If you read elsewhere that Flutter needs `ensureSemantics()` or TalkBack
switched on for this, that is not true for uiautomator-based tooling here.
It was tested and made no difference.

## Layers

| Layer | Runs | Covers |
|---|---|---|
| `qa/device/adb.mjs` | imported | finding adb, device state, guard rails |
| `qa/device/ui.mjs` | imported | selector-based tap/type/wait/scroll/screenshot |
| `qa/device/inspect.mjs` | `npm run ui` | reading the screen while authoring |
| `qa/device/push-check.mjs` | `npm run push:check` | whether a push reaches the shade |
| `qa/scripts/key-drift.mjs` | `npm run key-drift` | flow selectors still match app keys |
| `flows/*.yaml` | Maestro | whole user journeys |

## What is tested without a device

The driver needs a handset, but the parts of it that can be wrong *quietly* do
not. Those are unit-tested, with no device and no emulator:

| Suite | Runs | Pins |
|---|---|---|
| `qa/device/parse.test.mjs` | `npm run test:device` | the dump parser and the selector match |
| `qa/scripts/key-drift.test.mjs` | `npm run test:keys` | the drift checker's tolerance rules |
| both | `npm run test:tooling` | |

The bias in both files is toward negatives. A parser that returns `null` for a
malformed `bounds` is visible immediately — the tap fails. A parser that
returns `NaN` taps nothing, and a selector rule that is too permissive returns
a green check for an id that will never resolve on the device. Those are the
failures worth pinning down, so most of the cases assert that something is
*rejected*.

On the app side the matching guard is
`mobile/test/test_keys_consistency_test.dart`, which asserts every keyed widget
actually publishes its id — a key with no `TestKeys.semantics` wrapper is
reachable from `find.byKey` and invisible to every device driver, and no widget
test can notice.

## adb is not always on PATH

`qa/device/adb.mjs` is the only place that locates adb, because a bare `adb`
does not work everywhere. On macOS the homebrew `android-commandlinetools` cask
symlinks `sdkmanager` and `avdmanager` into `/opt/homebrew/bin` but leaves
platform-tools unpacked where it found them, so `which adb` fails while
`flutter doctor` reports the Android toolchain as fine.

It searches `$ADB`, `$ANDROID_HOME`, `$ANDROID_SDK_ROOT`, the two common SDK
locations, then PATH, and names everything it tried when it gives up.

## Two failure modes that look like app bugs

**`unauthorized` in `adb devices`.** Every command fails, `adb shell` and
`get-state` included, and adb's own error ("`$ADB_VENDOR_KEYS` is not set")
points somewhere unhelpful. Unlock the handset and tap **Allow USB debugging**;
tick "Always allow from this computer". If no prompt appears, set the USB mode
to File Transfer rather than charging-only, or revoke authorizations in
Developer options and replug. `requireDevice()` detects this and says so.

**A blank screen.** Check `dumpsys connectivity` for
`Active default network: none` before blaming the app. Offline, it renders blank
and logs `Failed to refresh notification badge: Can't reach the server`, which
reads like a crash and is not one. `isOffline()` covers it.

Also: a system dialog owns the window while it is up. The Samsung
"Allow access to phone data?" MTP prompt dumps as its own node tree, so a dump
taken then shows none of the app's ids and looks exactly like missing semantics.

## Coverage

`npm run ui` ends by listing nodes that have content but **no id** — those can
only be asserted on by text, or tapped by coordinate, until someone adds a
`TestKeys` wrapper. That list should normally be short.

Semantics wrappers by area:

| Area | Wrappers | Files | Files with none |
|---|---|---|---|
| admin | 151 | 11 | 1 |
| member | 91 | 9 | 1 |
| rider | 74 | 9 | 1 |
| auth | 44 | 6 | 0 |
| common | 31 | 5 | 0 |

355 of 371 interactive widgets now carry an id. The remainder are the build
roots of private widgets, which take their key from the call site — that is
also where the `TestKeys.semantics()` wrapper goes, so the identifier is
published once per instance.

One file per role is that role's shell (`*_shell_screen.dart`). Those only host
`AppNavBar`, whose items are keyed by `TestKeys.navItem`, so they have no
interactive widget of their own — that zero is correct, not a gap.

For a private widget used more than once, the key comes from the call site, which
is also where the `TestKeys.semantics()` wrapper goes, so the identifier is
published once per instance — usually with the row's own id in it, so repeated
rows do not collide.

## Adding a key

Follow what the screens already do — set the key on the widget *and* publish it
as an identifier:

```dart
TestKeys.semantics(
  TestKeys.memberHomeBookDelivery,
  InkWell(key: TestKeys.memberHomeBookDelivery, onTap: ..., ...),
)
```

The widget `key:` is what the widget tests find with `find.byKey`; the
`Semantics(identifier:)` is what uiautomator, Maestro and Appium select on. Set
both, from the same constant, so the two layers can never drift apart.

For a list row, use a builder keyed by the row's own id so the ids stay unique.
For a private widget used more than once, add `super.key` to its constructor and
wrap at the call site, not inside `build`.

`TestKeys.semantics()` is an ordinary method call, so it can never be `const` —
if the widget you wrap sits under a `const` ancestor, drop that `const`.
