# Renier Express logo assets

Rebuilt from the Canva design "Copy of logo" (DAHZ9PYzMJc). Nothing here is wired
into the app yet: the live icons in `mobile/assets/icon/` are unchanged.

## Colours

| Use | Hex |
|---|---|
| Pin red (same as `AppColors.primary`) | `#D33F49` |
| Map green (new, not in `design_tokens.dart`) | `#204337` |
| Rider grey | `#3C3C3C` |

## Files and where they go

| File | Size | Destination |
|---|---|---|
| `icon/app_icon.png` | 1024, opaque, square | `mobile/assets/icon/` |
| `icon/app_icon_foreground.png` | 1024, transparent, inside the 626px safe circle | `mobile/assets/icon/` |
| `icon/app_icon_background.png` | 1024, solid white | `mobile/assets/icon/` |
| `icon/app_icon_monochrome.png` | 1024, white on transparent | `mobile/assets/icon/` |
| `notification/drawable-*/ic_notification.png` | 24dp: 24 to 96px, white on transparent | `mobile/android/app/src/main/res/drawable-*/` |
| `splash/splash_mark.png` | 1152, transparent, inside the 768px circle | Android and iOS launch screens |
| `in_app/logo_pin.png` (+ `2.0x/`, `3.0x/`) | 44pt tall | New `mobile/assets/brand/`, replaces the moped in `WordmarkLogo` |
| `in_app/logo_full.png` (+ `2.0x/`, `3.0x/`) | 160pt wide | New `mobile/assets/brand/`, for larger placements |
| `vector/*.svg` | Flat paths, no text or clips | Masters, not bundled in the app |
| `vector/logo_full_2048.png` | 2048 wide, transparent | General use outside the app |

## Config needed when wiring in

In `mobile/pubspec.yaml`, under `flutter_launcher_icons`:

```yaml
adaptive_icon_monochrome: "assets/icon/app_icon_monochrome.png"
adaptive_icon_foreground_inset: 0
```

The inset matters: the art already sits in the safe zone, and the default of 16
would shrink it further. Also under `web:`, `background_color` and `theme_color`
can stay `#D33F49`. Then run `dart run flutter_launcher_icons`.

Notifications need `@drawable/ic_notification` in
`mobile/lib/services/push_notifications.dart` (lines 39 and 133) and a
`com.google.firebase.messaging.default_notification_icon` entry in
`AndroidManifest.xml`.

## Which mark goes where

- Full logo: 96px and up.
- Pin only: app icon and anything smaller. The map tiles shrink the rider too far.
- Pin with road cut out: notifications only. The rider does not survive 24dp.

## Rebuilding

`build/source/` holds the Canva PDF and PNG exports. To regenerate every asset:

```bash
docs/design/brand/build/build.sh <output-dir>
```

It needs only `python3`; dependencies are pinned in `build/requirements.txt` and
installed into a throwaway environment. The output is byte-identical to the
committed assets.
