# 06 — Android Release Pipeline (Flutter → Play Store)

## §1 Version & SDK targets

- `targetSdkVersion 36`, `compileSdkVersion 36` (Play requires 35 now, 36 from
  Aug 31 2026 — the rollout straddles it, so build on 36 immediately);
  `minSdkVersion` 26 (Android 8.0 per the paper's §3.2.6).
- **VERIFY** current `mobile/android/app/build.gradle[.kts]`: Flutter's
  defaults, the current `applicationId`, and whether `namespace` is a
  placeholder (`com.example.*` MUST be changed before first upload — the
  applicationId is permanent on Play).
- Choose final id, e.g. `ph.renierexpress.app`. Staging flavor appends
  `.staging`.
- Versioning: `versionName` = git tag (e.g. `1.0.0`), `versionCode` =
  monotonically increasing int (CI computes, e.g. run number offset).

## §2 Flavors & env wiring

Two Android product flavors (`staging`, `prod`) mapped to `--dart-define`s:

```
flutter build appbundle --flavor prod \
  --dart-define=API_BASE_URL=https://<prod-run-url> \
  --dart-define=WS_BASE_URL=wss://<prod-run-url> \
  --dart-define=APP_ENV=prod
```

- **VERIFY** how `mobile/lib/services/api_client.dart` +
  `network_discovery.dart` + `RuntimeEnv` resolve base URL/env today; add a
  `String.fromEnvironment('API_BASE_URL')` override that, when non-empty,
  bypasses LAN discovery entirely (release builds must never network-scan).
- Each flavor gets its own `google-services.json`
  (`android/app/src/staging/`, `android/app/src/prod/`) from the two Firebase
  projects (doc 03 §1). Staging package id registered in the staging Firebase
  project, prod in prod.
- Maps API key: **VERIFY** where the Android Maps key lives
  (`AndroidManifest.xml` meta-data or `MapsConfig`). Create separate keys per
  env, restricted by applicationId + SHA-1 (debug/upload/Play App Signing
  certs — add Google's re-sign SHA-1 from Play Console → App integrity after
  enrollment). Set quota caps.

## §3 Permissions & manifest audit (drives the Data Safety form)

Expected final set — **VERIFY** manifest and prune anything else:

| Permission | Why | Play declaration |
|---|---|---|
| `INTERNET` | API | — |
| `ACCESS_FINE_LOCATION` (+ COARSE fallback) | rider broadcasting while out for delivery (foreground-only; `RiderLocationBroadcaster` is an in-app timer), POD/pickup geotag, address picker | Location, collected, not shared, while-in-use. **No background location** — do NOT add `ACCESS_BACKGROUND_LOCATION` (triggers heavy review) |
| `CAMERA` (or via image_picker without permission) | POD/pickup/avatar photos | Photos |
| `POST_NOTIFICATIONS` | FCM on Android 13+ | — |

In-app prominent disclosure: before first location prompt on the rider side,
show a one-time dialog ("Renier Express records your location while a
delivery is out for delivery so the admin and recipient can track it") —
Play's UserData policy expects this pattern for location.

## §4 Signing

1. Generate upload keystore (once):
   `keytool -genkeypair -v -keystore upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000`
2. `android/key.properties` (gitignored) + standard `signingConfigs.release`
   wiring in `build.gradle`. Keystore + passwords → GitHub Actions secrets
   (base64) **and** the owner's password manager (offline copy).
3. Enroll in **Play App Signing** at first upload (default) — Google holds the
   app signing key; the upload key is replaceable if lost.

## §5 CI release workflow (`.github/workflows/release-android.yml`)

Trigger: tag `v*` (same tag train as backend prod deploy).

```yaml
jobs:
  aab:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 17 }
      - uses: subosito/flutter-action@v2
        with: { channel: stable }
      - name: Materialize signing
        run: |
          echo "${{ secrets.UPLOAD_KEYSTORE_B64 }}" | base64 -d > mobile/android/upload-keystore.jks
          printf 'storeFile=../upload-keystore.jks\nstorePassword=%s\nkeyPassword=%s\nkeyAlias=upload\n' \
            "${{ secrets.KEYSTORE_PASSWORD }}" "${{ secrets.KEY_PASSWORD }}" > mobile/android/key.properties
      - run: |
          cd mobile && flutter pub get && flutter build appbundle --flavor prod \
            --build-name=${GITHUB_REF_NAME#v} --build-number=${{ github.run_number }} \
            --dart-define=API_BASE_URL=${{ vars.PROD_API_URL }} \
            --dart-define=WS_BASE_URL=${{ vars.PROD_WS_URL }} \
            --dart-define=APP_ENV=prod
      - uses: r0adkll/upload-google-play@v1
        with:
          serviceAccountJsonPlainText: ${{ secrets.PLAY_SERVICE_ACCOUNT_JSON }}
          packageName: ph.renierexpress.app
          releaseFiles: mobile/build/app/outputs/bundle/prodRelease/app-prod-release.aab
          track: internal          # promote to closed/production in the Console
          status: draft
```

Play API service account: Play Console → API access → link a GCP project →
create SA → grant "Release manager" in Console → JSON key → GitHub secret.
(This one is a key file by necessity — Play API doesn't do WIF; scope it to
release-only permissions.)

## §6 Track strategy

1. **Internal testing** (≤100 emails, instant): the dev team + owner. Every CI
   build lands here as draft.
2. **Closed testing** "DCPH Beta": promote a chosen build; add the 12–18
   tester Gmails; owner distributes the opt-in link. This track runs the
   mandatory **12 opted-in testers × 14 consecutive days** (new personal
   account rule). App updates during the window are fine.
3. **Production**: after Google grants production access — staged rollout 20%
   → monitor vitals 48–72 h → 100%.

## §7 Store listing & compliance payload (prepare during the closed test)

- Listing assets per the human doc 05 (owner supplies copy/graphics; agent
  produces screenshots from staging with sandbox data — no real PII in
  screenshots).
- **Privacy policy**: generate from the template below, host on GitHub Pages
  (`https://<owner>.github.io/renier-express-legal/privacy.html`), link in
  Console AND in-app (settings/legal screen already exists — update its URL).
  Must cover: identity/contact data, addresses, foreground location during
  deliveries, POD photos/signatures, retention, deletion contact, third
  parties (Google Cloud/Firebase, Google Maps).
- **Data Safety form** mapping: Location=collected (riders, app functionality,
  not shared); Photos=collected (POD, not shared); Personal info (name, phone,
  email, addresses)=collected; all encrypted in transit; deletion available on
  request (until in-app deletion ships — doc 05 item 18). No data "shared"
  (Google processors don't count as sharing).
- **App access for reviewers**: provide pre-approved reviewer member and rider
  account on prod (seed via admin; document credentials in the Console App
  Access section). Without this, guaranteed rejection — the app is
  login-gated with admin approval.
- Content rating questionnaire → Everyone. Ads: none. Target audience: 18+
  (business tool — avoids child-directed obligations).
