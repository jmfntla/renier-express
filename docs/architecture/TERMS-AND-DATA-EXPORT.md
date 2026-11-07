# Terms acceptance and personal data export

The API reports `currentTermsVersion` and `termsAcceptanceRequired` in login
profiles and `GET /me`. Acceptance records the version and timestamp on the
profile. Existing accounts are not backfilled. Older clients may register
without consent metadata; current clients send `acceptedTermsVersion`.
An explicit version other than the current one is rejected at registration.

`POST /me/accept-terms` accepts `{ version }`. The operation locks the profile
and preserves the first acceptance timestamp on retries for that version.
An outdated version returns 409 with `terms_version_outdated` and the current
version. The mobile client refreshes `/me`. If the server version differs from the
legal text bundled in the app, it offers Get the update instead of acceptance.
The API does not block other endpoints based on acceptance.

The app gates active sessions for every role, including pending members,
before shared account routes and onboarding. Terms and privacy remain readable;
system back cannot bypass the gate. Acceptance refreshes the session and routes
to the role home, subject to the existing status and onboarding rules.

To publish a new version, change BOTH `CURRENT_TERMS_VERSION` in
`backend/src/common/legal/terms.ts` and `kCurrentTermsVersion` in
`mobile/lib/config/legal.dart`, update the legal text and displayed version,
and update the tests. For this initial rollout, deploy the backend first so
it understands acceptance fields before releasing the APK.

For every future version bump, release the APK containing the new legal text
first or at the same time as the backend version bump. Otherwise, users on the
older APK see the update screen and must install the new APK before accepting.
Verify both acceptance and update modes, then bump the backend constant only
when the new APK is available at https://renierexpress.jmtf.dev/download.

`GET /me/export` is authenticated and limited to three requests per minute.
It returns `renier-express-data-export/1` JSON with export time, a safe profile,
saved addresses, sender-owned bookings with status history, proof metadata and
ratings, all notifications (one recipient-scoped read), preferences, device metadata and
deletion requests. Riders also receive vehicle, coverage and availability,
completed delivery count, remittances and received ratings. The location note
uses the configured `gps_retention_hours`; raw location points are excluded.
Passwords, password hashes, token versions, device tokens, storage paths and
other users' internal identifiers are excluded by explicit field lists.

Every role can use Download my data above Delete account in Profile. The app
shares JSON as `renier-my-data-YYYY-MM-DD.json` or copies it to the clipboard.

Follow-up in the separate `renier-express-web` member website repository:
mirror this legal text, send `acceptedTermsVersion` during registration and
implement the corresponding terms re-acceptance flow.

### The gap during a later version bump

Either order leaves a short window, so bump the backend right after the new APK
is published:

- APK first: until the backend is bumped, registration from the new APK is
  refused ("Please accept the current terms to register."), and users of the
  new APK who still owe the old version see the "newer version of the app"
  screen instead of "I accept".
- Backend first: users still on the old APK see the "newer version of the app"
  screen until they install the new one.
