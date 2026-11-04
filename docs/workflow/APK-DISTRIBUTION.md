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

### 3. Register the signing SHA with Firebase

The Maps restriction above covers map tiles. Google Play services runs a
*separate* check against the certificate the APK is actually signed with, and
`mobile/android/app/google-services.json` currently carries no
`certificate_hash` at all (its `oauth_client` array is empty). A release build
therefore logs:

```
GoogleCertificatesRslt: not allowed
```

It is non-fatal today — maps still render, FCM still delivers — because nothing
in the app yet uses a Play-services API that requires an allowlisted signer.
It stops being non-fatal the moment one does. Fix it before wider distribution:

1. Read both fingerprints from the release keystore (`keytool -list -v`, above).
2. Firebase console → Project settings → Your apps → the Android app
   (`com.renierexpress.renier_express`) → **Add fingerprint**. Add the release
   SHA-1 *and* SHA-256, then your debug keystore's SHA-1 so `flutter run` keeps
   working.
3. Download the regenerated `google-services.json` and commit it over
   `mobile/android/app/google-services.json`. It should now carry an
   `oauth_client` entry with a `certificate_hash` — that is how you verify the
   step took.

### 4. GitHub secrets

Settings → Secrets and variables → Actions. These five are what a GitHub
Release needs — nothing else is required:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 renier-express-release.p12` |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `renier-express` |
| `ANDROID_KEY_PASSWORD` | key password |
| `MOBILE_ENV_FILE` | full contents of `mobile/.env` |

### 5. Firebase App Distribution (optional)

Skip this section unless you want Firebase as well; the workflow detects the
absence of `FIREBASE_APP_ID` and skips App Distribution, and the GitHub Release
is published either way.

The Firebase project already exists (`firebase_core` in pubspec,
`android/app/google-services.json` committed). Enable App Distribution, create a
tester group named `testers`, and add teammate emails. Create a service account
with the **Firebase App Distribution Admin** role and download its JSON. Then
add both of these — setting only one fails the build on purpose:

| Secret | Value |
|---|---|
| `FIREBASE_APP_ID` | e.g. `1:123456789:android:abc123` |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | the service account JSON, whole file |

`GOOGLE_SERVICES_JSON_BASE64` is listed in the workflow header but is **not**
needed today: `mobile/android/app/google-services.json` is committed. It only
becomes relevant if that file is ever gitignored.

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
APK, **fails the build if it turns out debug-signed**, then publishes to:

| Destination | When | Purpose |
|---|---|---|
| GitHub Release, as `renier-express-<tag>.apk` | tag pushes only | The tester download, and the durable archive of exactly what shipped |
| Workflow artifact | every run | Fallback for manual runs. Zipped by GitHub, so not a usable tester download |
| Firebase App Distribution | every run, **if configured** | Optional. Email invite, no repo access needed, update notifications |

The GitHub Release is skipped on manual `workflow_dispatch` runs so ad-hoc test
builds do not litter the Releases page.

> **This repo is private, so the Release asset URL requires a GitHub account
> with repo access.** A logged-out tester following that link gets a 404, not a
> download. Testers therefore do not get the GitHub link — they get the backend
> download page below.

## How testers actually get the APK

Testers go to **<https://renierexpress.jmtf.dev/download>**. No GitHub account,
no Firebase, no tester group — just a link. That page belongs to the website
(`renier-express-web`), which reads the version and size from
`/download/android/latest.json` and forwards `/download/android` to the backend.
The backend keeps its own standalone page at `/download` for links to the
Railway host, so a change to the install steps belongs in both.

The backend does not store the APK. Railway's container filesystem is
ephemeral: anything written to it is gone on the next deploy or restart, and
the release workflow has no way to write into a running container anyway. So
the GitHub Release stays the single source of truth, and the backend is a thin
public gateway in front of it:

1. `GET /download` renders the standalone install page naming the current version.
2. `GET /download/android` asks the GitHub API for the newest non-draft release
   tagged `mobile-v*`, requests its `.apk` asset with
   `Accept: application/octet-stream`, and **302s the tester to the pre-signed
   URL GitHub answers with**.
3. `GET /download/android/latest.json` returns the same metadata as JSON.

The backend holds the token; the tester holds nothing. Cutting a new release is
all it takes for the link to start serving the new build — there is nothing to
re-upload.

Two details in `download.service.ts` are load-bearing and easy to undo by
accident:

- The asset fetch uses `redirect: 'manual'`. Following the redirect in-process
  would re-send the `Authorization` header to the object host, which rejects a
  request carrying both its own signature and a bearer token.
- It redirects instead of streaming. Proxying a ~50MB APK would occupy a Node
  worker for the length of every download and risk the platform response
  timeout.

Release *metadata* is cached for 5 minutes; the pre-signed URL is minted per
request, because it expires in minutes. That is also why `/download/android`
sends `Cache-Control: no-store` — a cached redirect would point testers at a
dead URL.

### Backend environment variables

Set these on the Railway service (Variables tab):

| Variable | Value |
|---|---|
| `GITHUB_RELEASE_TOKEN` | fine-grained PAT, **Contents: Read-only**, scoped to this repo |
| `GITHUB_RELEASE_REPO` | `jmfntla/renier-express` (default, set it only if the repo moves) |
| `GITHUB_RELEASE_TAG_PREFIX` | `mobile-v` (default) |

Without `GITHUB_RELEASE_TOKEN` the page renders and says downloads are not
configured, rather than erroring — so a missing variable is visible instead of
silent.

> Fine-grained PATs expire. Note the expiry date somewhere; when it lapses the
> download page starts reporting that no build is available, which looks like a
> release problem rather than a token problem.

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
variables does **not** change a password that was already seeded — which is how
`admin123` outlived the guard on staging. Rotating a live account is its own
command:

```bash
SEED_ADMIN_PASSWORD=... SEED_RIDER_PASSWORD=... SEED_MEMBER_PASSWORD=... \
  DATABASE_URL=... PG_SSL=require npm run db:rotate-seed-passwords
```

It refuses the well-known defaults and anything under 12 characters, rotates all
three accounts in one transaction or none of them, bumps `token_version` so JWTs
already issued against the old password stop working, and never echoes a
password (the output would otherwise land in the deploy log). Set the same
values in the host's environment afterwards, so a later `SEED_ON_BOOT` run
agrees with the database.

Note that the login screen no longer pre-fills anything and the release build
carries no demo-account shortcuts, so testers need their credentials sent to
them separately.

## What testers do

Open <https://renierexpress.jmtf.dev/download> on the Android phone,
tap Download, then open the downloaded file. Android asks them to allow
"Install unknown apps" for their browser — that prompt is expected, looks
alarming, and only has to be granted once. The download page says so, because
testers who were not warned tend to stop there.

Via Firebase, if you configured it: they get an email, install the **App
Tester** app once, and every subsequent build arrives as a notification.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "App not installed" on an update | New APK signed with a different key | Uninstall first. Then find out why the key changed — this should never happen after the keystore is fixed |
| App opens, every screen empty | `API_BASE_URL` wrong or backend down | `curl https://renier-api-staging.up.railway.app/health` |
| `/download` says downloads are not configured | `GITHUB_RELEASE_TOKEN` unset on Railway | Add it in the Variables tab and redeploy |
| `/download` says no build is available | No `mobile-v*` release yet, or the PAT expired / lost repo access | `gh release list`; then check the PAT's expiry and repo scope |
| App crashes at startup with `StateError` | `API_BASE_URL` missing from the bundled `.env` | Check the `MOBILE_ENV_FILE` secret, or your local `mobile/.env` |
| `keytool` says "Not a signed jar file" | Expected — the APK has no v1 signature | Use `apksigner verify --print-certs` instead |
| Maps tiles blank | Maps key restricted to a SHA-1 the build does not use | Add the build's signing SHA-1 to the key restrictions |
| `GoogleCertificatesRslt: not allowed` in logcat | The signing certificate is not registered with the Firebase project | Add the release SHA-1/SHA-256 as a fingerprint and re-commit `google-services.json` (prerequisite 3) |
| First request times out, retries work | Railway cold start | `connectTimeout` is 10s in `api_client.dart`; raise it or keep the service warm |
