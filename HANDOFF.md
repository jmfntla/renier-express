# Handoff - Section C: Uploads, Maps, Rider POD Smoke

**Last session:** 2026-04-29
**Branch:** `main`
**Working directory:** dirty; current local changes are intentional and not
committed.

This handoff replaces the older stale Section C handoff. The repo has moved
past "wire-up pending"; the current problem is that live/mobile rider POD smoke
testing exposed UX and submission failures.

---

## Current Local Changes Not Yet Committed

- `backend/src/main.ts`
  - Added global Swagger bearer security requirements so Swagger auth applies
    to protected endpoints after clicking Authorize.
- `backend/src/modules/upload/upload.controller.ts`
  - Added Swagger multipart metadata for `POST /upload/image` and
    `POST /upload/signature`.
  - Swagger now renders `bucket`, `orderId`, `stopId`, and file picker fields
    instead of a JSON body.
- `mobile/web/index.html`
  - Added Google Maps JS bootstrap for Flutter web.
  - Loader reads `GOOGLE_MAPS_API_KEY` from Flutter's bundled `.env` asset and
    loads Maps JavaScript API with `libraries=places` before Flutter boots.
- `backend/scripts/seed-active-delivery.ts`
  - New dev seed helper that creates a ready-to-test active delivery for the
    seeded rider.
- `backend/package.json`
  - Added `npm run seed:active-delivery`.

Validation run after these changes:

```powershell
cd backend
npm run build

cd ../mobile
flutter analyze
flutter test
```

Results: backend build passed; mobile analyze and widget test passed.

---

## Live Test Status From User

Completed/confirmed:

- Supabase private buckets exist:
  - `dcph-ids`
  - `item-photos`
  - `pod-photos`
  - `signatures`
- Backend live Swagger smoke was partially exercised.
- Swagger auth confusion was resolved: Swagger bearer auth should receive only
  the raw `accessToken`, not `Bearer <token>`.
- Swagger upload form issue was addressed with multipart OpenAPI decorators.
- Android emulator was found/started as `emulator-5554`.
- Google Maps key is present in env files.
- Active rider delivery seeding was made easier through
  `npm run seed:active-delivery`.

Failed smoke result:

- Rider POD test failed on mobile.
- UX issue: when a rider taps **Continue Delivery**, the app should navigate
  directly to the order/stop currently being delivered from the active batch,
  not leave the rider to hunt through the batch/stops list.
- Functional issue: submitting POD currently appears to do nothing. User saw no
  visible confirmation, no status change, no UI refresh, and no clear error.

Treat the failed POD smoke as the highest-priority next task.

---

## Immediate Next Engineering Work

1. **Fix rider "Continue Delivery" navigation.**
   - Expected behavior: from rider home, Continue Delivery should open the
     current active delivery stop/order directly.
   - The active target should be selected from today's assigned rider batches,
     preferring a delivery stop whose order is `out_for_delivery`.
   - If no `out_for_delivery` stop exists, fall back to the next actionable
     incomplete stop.
   - Avoid making the rider browse batch/stops manually during the active
     delivery workflow.

2. **Promote POD from modal to a dedicated screen.**
   - Existing modal flow lives in
     `mobile/lib/screens/rider/rider_route_screen.dart`.
   - Handoff target from prior plan remains valid:
     `mobile/lib/screens/rider/delivery_pod_screen.dart`.
   - The dedicated screen should show order/recipient/address context, photo
     capture, signature capture, payment status, remarks, and a clear submit
     button.

3. **Make POD submission observable and debuggable.**
   - On submit, show loading state.
   - On upload failure, show the backend/client error message.
   - On POD success, show confirmation and navigate/refresh to show delivered
     state.
   - Confirm the backend call sequence is:
     1. `POST /upload/image` -> `pod-photos`
     2. `POST /upload/signature` -> `signatures`
     3. `POST /orders/:id/pod`
   - Verify Supabase Storage object creation and `orders.current_status`
     transition to `delivered`.

4. **Add focused logging or temporary diagnostics if needed.**
   - Mobile errors may currently be swallowed by modal lifecycle or hidden
     behind a SnackBar that is not visible after navigation/pop.
   - Check `ApiClient.postMultipart`, `UploadService`, and
     `BackendRepository.submitPod` response/error handling.

---

## How To Seed An Active Delivery Now

Prerequisite: backend `.env` points at Supabase and uses
`USE_IN_MEMORY_STORE=false`.

From `backend/`:

```powershell
npm run seed:supabase
npm run seed:active-delivery
npm run start:dev
```

Then log into mobile as:

```text
rider@renierexpress.local
rider123
```

The seed helper creates:

- a new order for today's date
- a two-stop batch assigned to the seeded rider
- an already completed pickup stop
- an incomplete delivery stop
- order status `out_for_delivery`

This should make the rider POD path testable immediately.

Important: the agent did not run `seed:active-delivery` because it writes to the
user's Supabase project.

---

## Maps/Address Picker Notes

For Android emulator smoke:

```env
API_ANDROID_EMULATOR_BASE_URL=http://10.0.2.2:3000
GOOGLE_MAPS_API_KEY=<real key>
```

Required Google products for Android testing:

- Maps SDK for Android
- Places API
- Geocoding API

For Chrome/web testing also enable:

- Maps JavaScript API

If Places autocomplete still fails on web, test on Android emulator/device.
The current `GooglePlacesService` calls Google REST endpoints from Dart; browser
CORS may still limit web usage even when map rendering works.

---

## Known Commands

Start backend:

```powershell
cd backend
npm run start:dev
```

Launch emulator if VS Code does not list it:

```powershell
cd mobile
flutter emulators --launch renier_api_36
flutter devices
flutter run -d emulator-5554
```

Verification gauntlet:

```powershell
cd backend
npm test -- --runInBand
npm run test:e2e -- --runInBand
npm run build

cd ../mobile
flutter analyze
flutter test
```

---

## Files To Inspect First Next Session

- `mobile/lib/screens/rider/rider_home_screen.dart`
  - likely place for Continue Delivery routing.
- `mobile/lib/screens/rider/rider_route_screen.dart`
  - current modal action/POD flow.
- `mobile/lib/services/backend_repository.dart`
  - status update and POD submit API calls.
- `mobile/lib/services/upload_service.dart`
  - image/signature multipart upload wrapper.
- `mobile/lib/services/api_client.dart`
  - multipart and error handling.
- `backend/src/modules/pod/pod.service.ts`
  - expected POD completion behavior.
- `backend/src/modules/upload/upload.service.ts`
  - upload validation and signed URL creation.
- `backend/scripts/seed-active-delivery.ts`
  - active delivery smoke data setup.

---

## Important Product Expectation

Rider execution should behave like an operational workflow, not a batch browser:

- Continue Delivery opens the current delivery task.
- POD submission gives clear progress and success/failure feedback.
- After successful POD, the rider sees the stop/order as delivered without
  needing to manually refresh or backtrack.

