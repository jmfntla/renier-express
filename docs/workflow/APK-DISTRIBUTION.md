# Android APK Distribution

How to produce an APK the team can install and actually use, and how it gets to
them.

## What changed, and why

Before this, a release APK could not work for anyone but the developer who built
it:

- `mobile/.env` pointed at `http://192.168.1.228:3000`, and `ApiClient` carried
  further fallbacks to `10.0.2.2`, `127.0.0.1`, and `localhost`. None resolve on
  a teammate's phone.
- Those URLs are plain `http://`. Android blocks cleartext by default on
  targetSdk 28+, so in a release build every call failed — the app opened and
  then quietly did nothing.
- `build.gradle.kts` signed release builds with the **debug** key.

Now: one backend (`https://renier-api-staging.up.railway.app`, https so cleartext
blocking is a feature), one signing key, and a release pipeline that publishes to
Firebase App Distribution (for testers) and a GitHub Release (as the archive).

## Prerequisites (one time)

### 1. Release keystore

Generate it yourself — do not let a tool or a transcript see the passwords:

```bash
keytool -genkey -v -keystore C:/keys/renier-express-release.p12 -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias renier-express
```

Then copy `mobile/android/key.properties.example` to
`mobile/android/key.properties` and fill in the paths and passwords. Both the
keystore and `key.properties` are gitignored (`*.p12`, `*.jks`, `*.keystore`).

> **Back up the keystore somewhere off this machine.** Lose it and the app can
> never be updated under the same identity again: testers would have to
> uninstall, wiping local data, and a Play Store listing could never be updated.

Read the fingerprints you will need for API key restrictions:

```bash
keytool -list -v -keystore C:/keys/renier-express-release.p12 -alias renier-express
```

### 2. Restrict the Google Maps key

`mobile/pubspec.yaml` declares `.env` as a Flutter asset, so **everything in it
ships inside the APK** and is readable by anyone who unzips the file. The
Supabase anon key is fine there — that is what RLS protects. The Maps key is
not: unrestricted, it can be scraped and billed to you.

In Google Cloud Console, restrict the key to Android apps with package
`com.renierexpress.renier_express` and the SHA-1 above. Add your debug
keystore's SHA-1 too, so `flutter run` keeps working.

Two different Google keys are in play here, and only one of them is a secret in
the ordinary sense:

| Key | Where it lives | Status |
|---|---|---|
| Maps key | `mobile/.env` (gitignored, never committed) | Ships inside the APK as an asset. Not in git history — restrict it, no rotation needed unless a build has already left your hands |
| Firebase Android API key | `mobile/android/app/google-services.json` (**committed**) | Public by design; Firebase security rules are the real control. Still worth restricting by package + SHA-1 |

### 3. Firebase App Distribution

The Firebase project already exists (`firebase_core` in pubspec,
`android/app/google-services.json` committed). Enable App Distribution, create a
tester group named `testers`, and add teammate emails. Create a service account
with the **Firebase App Distribution Admin** role and download its JSON.

### 4. GitHub secrets

Settings → Secrets and variables → Actions:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 renier-express-release.p12` |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `renier-express` |
| `ANDROID_KEY_PASSWORD` | key password |
| `MOBILE_ENV_FILE` | full contents of `mobile/.env` |
| `GOOGLE_SERVICES_JSON_BASE64` | base64 of `google-services.json` (only if gitignored) |
| `FIREBASE_APP_ID` | e.g. `1:123456789:android:abc123` |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | the service account JSON, whole file |

## Cutting a release

Bump the *version name* in `mobile/pubspec.yaml` — the part before the `+`, which
is what testers see:

```
version: 1.0.1+1
```

You do **not** need to touch the number after `+`. The workflow passes
`--build-number=${{ github.run_number }}`, so every run gets a distinct,
increasing `versionCode` regardless of what pubspec says. Two builds sharing a
build number is the most common "my testers didn't get the update" cause, and
this takes it off your hands. A local `flutter build apk` still uses the pubspec
value.

Then either push a tag:

```bash
git tag mobile-v1.0.1 && git push origin mobile-v1.0.1
```

…or run **Release Mobile APK** manually from the Actions tab, where you can set
the tester group and release notes.

The workflow (`.github/workflows/release-mobile-apk.yml`) writes `.env`,
`google-services.json`, and `key.properties` from secrets, builds the release
APK, **fails the build if it turns out debug-signed**, then publishes to three
places:

| Destination | When | Purpose |
|---|---|---|
| Firebase App Distribution | every run | How testers actually install: email invite, no repo access needed, update notifications |
| GitHub Release, as `renier-express-<tag>.apk` | tag pushes only | Durable archive of exactly what shipped, with release notes |
| Workflow artifact | every run | 90-day fallback. Zipped by GitHub, so not a usable tester download |

The GitHub Release is skipped on manual `workflow_dispatch` runs so ad-hoc test
builds do not litter the Releases page. Note this repo is **private**, so a
Release asset still requires repo access to download — Firebase is the channel
for anyone who is not a collaborator.

## Building locally

```bash
cd mobile && flutter clean && flutter pub get && flutter build apk --release
```

Output: `mobile/build/app/outputs/flutter-apk/app-release.apk`.

Confirm it is not debug-signed before handing it to anyone. Use **apksigner**,
from `$ANDROID_SDK_ROOT/build-tools/<version>/`:

```bash
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

`CN=Android Debug` in the output means `key.properties` was not picked up.
Gradle logs a warning in that case but still succeeds, so check rather than
assume.

> Do **not** use `keytool -printcert -jarfile` for this. AGP signs with APK
> Signature Scheme v2/v3 and omits the legacy v1 JAR signature, so keytool just
> answers "Not a signed jar file" — a grep over that output matches nothing and
> a debug-signed APK sails through.

## Tester accounts

A correctly signed APK pointed at a healthy backend is still useless if nobody
can log in. Staging is seeded via `backend/scripts/seed-postgres.js`, which
`main.ts` runs on boot when `SEED_ON_BOOT=true`.

That script no longer accepts its built-in `admin123` / `rider123` / `member123`
passwords against a non-local `DATABASE_URL` — it aborts and asks for
`SEED_ADMIN_PASSWORD`, `SEED_RIDER_PASSWORD`, and `SEED_MEMBER_PASSWORD`. The
defaults remain in place for a local database, because the test suite, the e2e
flows, and the tutorials depend on them.

The seed is idempotent and skips accounts that already exist, so setting those
variables does **not** change a password that was already seeded. To rotate an
account that is already live, update its `password_hash` directly, or delete the
row and re-seed.

## What testers do

They get an email from Firebase, install the **App Tester** app once, and every
subsequent build arrives as a notification. If you instead hand them the `.apk`
directly, they must enable "Install unknown apps" for whichever app opens the
file.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "App not installed" on an update | New APK signed with a different key | Uninstall first. Then find out why the key changed — this should never happen after the keystore is fixed |
| App opens, every screen empty | `API_BASE_URL` wrong or backend down | `curl https://renier-api-staging.up.railway.app/health` |
| App crashes at startup with `StateError` | `API_BASE_URL` missing from the bundled `.env` | Check the `MOBILE_ENV_FILE` secret, or your local `mobile/.env` |
| `keytool` says "Not a signed jar file" | Expected — the APK has no v1 signature | Use `apksigner verify --print-certs` instead |
| Maps tiles blank | Maps key restricted to a SHA-1 the build does not use | Add the build's signing SHA-1 to the key restrictions |
| First request times out, retries work | Railway cold start | `connectTimeout` is 10s in `api_client.dart`; raise it or keep the service warm |
