# Renier Express — Supabase Realtime Migration Plan

**Audience:** A coding agent (or developer) executing this end-to-end in a future session.
**Created:** 2026-05-01
**Estimated effort:** ~12 files modified, 2 files created. Single focused session.
**Original target date:** 2026-05-10 (historical). Revalidate all remaining work against the current code and release plan.

---

## 0. Read this entire document before touching anything

This plan is interdependent. If you start at Phase 3 without doing Phase 1, mobile will compile but Supabase auth on mobile won't have the refresh token it needs. If you skip the SQL in Phase 2, every realtime subscription returns zero rows silently — looks identical to the bug you're trying to fix. Execute phases in order. Verify after each phase.

If something contradicts what you actually find in the codebase (file moved, function renamed, etc.) — **stop and reconcile**. Do not invent a workaround. The investigation that produced this plan is current as of 2026-05-01; small drift is possible.

---

## 1. Why this exists

The mobile app currently uses 15-second polling timers on home/orders screens to detect changes (new bookings, status transitions, batch assignments). This produces:

- **Perceived lag.** Average 7.5s before a member sees a status update from the rider; up to 15s in the worst case. User reported this as "way too long."
- **Redundant load.** Every mounted screen fires a full data fetch every 15s regardless of whether anything changed.
- **Inconsistent coverage.** Some secondary screens (`member_orders_screen.dart`, `admin_orders_screen.dart`) had no polling at all until 2026-04-30 — fixed by adding more polling, which is the wrong answer.

The right answer is server-driven push: when Postgres changes, the relevant clients are notified within ~100–200ms (Singapore region, p50). This is what Supabase Realtime ships out of the box, and almost all the wiring is already in this codebase.

---

## 2. What's already in place (do not redo)

Verified during the 2026-05-01 investigation:

- **Backend already runs full Supabase Auth in supabase mode.** `backend/src/modules/auth/auth.service.ts` calls `signInWithPassword` for login and `auth.admin.createUser` for register. The auth guard at `backend/src/common/guards/auth.guard.ts` validates real Supabase JWTs via `client.auth.getUser(token)`. The `accessToken` mobile already receives is a real Supabase access JWT.
- **Backend writes via service-role key** (`backend/src/supabase/supabase.service.ts:25`). `client` returns `adminClient`, which uses `SUPABASE_SERVICE_ROLE_KEY`. **Service role bypasses RLS automatically** — enabling RLS will not break any backend repository operation.
- **Schema link** is `profiles.auth_id` (UUID, UNIQUE) ↔ `auth.users.id`. All FKs in the rest of the schema reference `profiles.id`, NOT `auth_id`. RLS policies must therefore join through `profiles` on `auth_id = auth.uid()`.
- **Mobile env already has** `SUPABASE_URL` and `SUPABASE_ANON_KEY` in `mobile/.env`.
- **Mobile dependency `supabase_flutter: ^2.12.4` is already in `mobile/pubspec.yaml`.** It is never initialized.
- **Backend login response currently returns only `accessToken`.** Supabase's `signInWithPassword` returns both `access_token` and `refresh_token`; we discard the refresh token. We need it on mobile to call `setSession`.

If any of the above is no longer true, stop and re-investigate before proceeding.

---

## 3. Architecture decision (already made — recorded for context)

Three options were considered:

| | Supabase Realtime | Custom NestJS WebSocket gateway | FCM data messages |
|---|---|---|---|
| Latency p50 | ~80–200ms (Singapore) | ~50–200ms | seconds, unreliable |
| Code to write | Mobile subs + RLS | Gateway + emit calls in every mutating service + mobile client | Payload shape + mobile handler |
| Misses event if backend forgets to broadcast | No (DB is source) | Yes | Yes |
| Auth | Existing Supabase JWT | Existing NestJS JWT | Existing FCM token |
| Net new infra | None (deps installed) | None (deps installed) | None |

**Decision: Supabase Realtime** with tight RLS scoped via `auth.uid()`. The DB is already authoritative; Realtime broadcasts whatever changes regardless of which code path made the change. Tight RLS gives us proper per-user authorization at the database level instead of the current "the app politely doesn't ask" model.

---

## 4. Success criteria

When this plan is fully executed and smoke-tested, all of the following must be true:

1. Member creates a booking → admin's home screen and admin's Manage > Orders tab reflect the new order in **under 1 second** (target p50; up to 1.5s acceptable).
2. Rider transitions a stop's status → member's booking detail and admin's order list reflect the new status in under 1 second.
3. Admin assigns a batch to a rider → that rider's home screen reflects the new assignment in under 1 second.
4. No client receives data they shouldn't see (member A cannot subscribe to member B's orders; rider X cannot see batches assigned to rider Y; admin sees everything).
5. The 15-second polling timers are gone from `member_home`, `member_orders`, `admin_home`, `admin_orders`, `rider_home`, `rider_route`. **One 60-second safety-net poll remains on each home screen** to catch dropped sockets.
6. `member_orders_screen.dart`, `admin_orders_screen.dart`, and the relevant home screens dispose subscriptions cleanly (no leaked streams when navigating away).
7. `flutter analyze` and `npm run build` both pass clean.

---

## 5. Risks & rollback

### Risks

| Risk | Severity | Mitigation |
|---|---|---|
| RLS policies too restrictive → all screens look empty | High | Phase 2 SQL includes a verification block. Run it before considering Phase 2 done. |
| RLS policies too permissive → users see other users' data | Medium | Review policies in this doc; do not deviate without thinking through every role. |
| Supabase access token expires mid-session, mobile doesn't refresh | Medium | `supabase_flutter` auto-refreshes when given a refresh token via `setSession`. Phase 1 makes sure mobile gets it. |
| Socket drops silently → app appears frozen | Low | 60s safety-net poll on home screens. Show a "reconnecting" indicator if Supabase exposes connection state. |
| Backend repository operation fails because RLS disagrees with service role | Very low | Service role bypasses RLS by design. Smoke-test backend writes after applying SQL anyway. |
| Realtime publication missing a table | High (silent) | The Phase 2 SQL explicitly `ALTER PUBLICATION supabase_realtime ADD TABLE` for every needed table. |
| Mobile launches with subscriptions before SQL is applied | High | Apply SQL before deploying the new mobile build. The smoke test catches this if missed. |

### Rollback per phase

- **Phase 1 (backend login)**: revert the auth controller/service edits. Mobile that already received `refreshToken` will ignore the new field; mobile that hasn't been updated never knew it existed. Backwards-compatible.
- **Phase 2 (SQL)**: `ALTER TABLE <table> DISABLE ROW LEVEL SECURITY;` on each table the patch touched, plus `ALTER PUBLICATION supabase_realtime DROP TABLE <table>;`. The patch file documents this.
- **Phase 3 (mobile bootstrap)**: remove the `Supabase.initialize` call in `main.dart`. Mobile reverts to the previous behavior immediately.
- **Phases 4–5 (mobile realtime + polling removal)**: restore the `Timer.periodic(Duration(seconds: 15), ...)` in each screen's `initState` and the matching `_refreshTimer?.cancel()` in `dispose`. The screens still work; they just go back to polling.

If you reach Phase 5 and something is broken on emulator, the fastest safe state is: **Phase 1 changes kept, Phase 2 SQL kept (it's harmless if mobile doesn't subscribe), Phase 3–5 reverted.** Mobile then runs unchanged from today and you can debug realtime separately.

---

## 6. Pre-flight checklist

Before starting Phase 1, verify all of these:

- [ ] You can run `npm run build` in `backend/` and it passes.
- [ ] You can run `flutter analyze` in `mobile/` and it passes (acceptable to have the 2 pre-existing DI test failures — not your problem).
- [ ] You have access to the live Supabase project's SQL editor (https://app.supabase.com → project `mynnarkzlrfoetdkqacr` → SQL editor).
- [ ] You can read the project region in Supabase dashboard. **If the region is NOT `ap-southeast-1` (Singapore), flag this to the user before continuing.** Latency will be 2–4× worse than estimates.
- [ ] You have an Android emulator or device with internet access. The app targets the deployed backend (`mobile/.env` `API_BASE_URL`); there is no longer a local/emulator host fallback.
- [ ] You have at least one seeded member, one seeded rider, and one seeded admin account in Supabase Auth (per `backend/.env`-driven seed scripts).

---

## 7. Phase 1 — Backend: return refresh token from login

**Files to edit:**
- `backend/src/modules/auth/auth.service.ts`
- `backend/src/modules/auth/auth.controller.ts` (only if it shapes the response — verify first)

### 7.1 Edit `LoginResult` interface

Find the `LoginResult` interface near the top of `backend/src/modules/auth/auth.service.ts` (currently lines 28–32):

```typescript
export interface LoginResult {
  accessToken: string;
  tokenType: 'Bearer';
  profile: Profile;
}
```

Replace with:

```typescript
export interface LoginResult {
  accessToken: string;
  refreshToken: string | null;
  expiresAt: number | null;
  tokenType: 'Bearer';
  profile: Profile;
}
```

Rationale: `refreshToken` is `string | null` because the in-memory `loginMemory` path doesn't have a real refresh token. `expiresAt` is the Unix epoch second the access token expires (Supabase returns `expires_at`); mobile uses it to know when to refresh proactively.

### 7.2 Update `loginSupabase`

In the same file, find `loginSupabase` (currently around lines 134–159). Locate the `return` block at the end:

```typescript
return {
  accessToken: data.session.access_token,
  tokenType: 'Bearer',
  profile,
};
```

Replace with:

```typescript
return {
  accessToken: data.session.access_token,
  refreshToken: data.session.refresh_token,
  expiresAt: data.session.expires_at ?? null,
  tokenType: 'Bearer',
  profile,
};
```

### 7.3 Update `loginMemory`

Find `loginMemory` (currently around lines 121–132). The return block is:

```typescript
return Promise.resolve({
  accessToken: session.token,
  tokenType: 'Bearer',
  profile,
});
```

Replace with:

```typescript
return Promise.resolve({
  accessToken: session.token,
  refreshToken: null,
  expiresAt: null,
  tokenType: 'Bearer',
  profile,
});
```

### 7.4 Verify the controller passes the fields through

Open `backend/src/modules/auth/auth.controller.ts`. Find the login handler. If it returns the `LoginResult` directly (`return this.authService.login(dto)`), you're done — the new fields will serialize through. If it manually constructs a response object, add `refreshToken` and `expiresAt` (camelCase, since the rest of the API uses camelCase per `backend_repository.dart` parsing).

### 7.5 Verify

```powershell
cd backend
npm run build
```

Must pass clean. If it does not, **stop and resolve** before continuing.

```powershell
npm test -- --runInBand src/modules/auth/auth.service.spec.ts
```

If the auth service spec breaks because it asserts the exact shape of `LoginResult`, update the test to include `refreshToken: null, expiresAt: null` in the expected memory-mode response, and the corresponding Supabase mock to return a session with `refresh_token` and `expires_at`. Do not skip the test.

**Phase 1 done when:** backend builds, auth service spec passes, manual `curl` to `POST /auth/login` returns a JSON body with `refreshToken` and `expiresAt`.

---

## 8. Phase 2 — SQL: enable RLS and the realtime publication

**File to create:**
- `backend/supabase/patches/2026-05-01-rls-realtime.sql`

This is the most fragile phase. The SQL is idempotent (uses `IF EXISTS` guards) so re-running it is safe.

### 8.1 Create the patch file

Create `backend/supabase/patches/2026-05-01-rls-realtime.sql` with this exact content:

```sql
-- =====================================================================
-- Renier Express — RLS + Realtime publication patch
-- Created: 2026-05-01
--
-- Purpose: enable per-user row-level security on tables that drive UI
-- updates, and add those tables to the supabase_realtime publication so
-- mobile clients receive change events filtered by their auth.uid().
--
-- Backend service-role writes BYPASS RLS automatically. This patch will
-- not break any backend repository operation.
--
-- To roll back, run the rollback block at the bottom of this file.
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
-- Helper functions: derive current user's profile/role from auth.uid()
-- ---------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.current_profile_id()
RETURNS UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT id FROM profiles WHERE auth_id = auth.uid() LIMIT 1
$$;

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS user_role
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT role FROM profiles WHERE auth_id = auth.uid() LIMIT 1
$$;

CREATE OR REPLACE FUNCTION public.current_rider_profile_id()
RETURNS UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT rp.id
  FROM rider_profiles rp
  JOIN profiles p ON p.id = rp.profile_id
  WHERE p.auth_id = auth.uid()
  LIMIT 1
$$;

GRANT EXECUTE ON FUNCTION public.current_profile_id() TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.current_rider_profile_id() TO authenticated, anon;

-- ---------------------------------------------------------------------
-- profiles
-- Members and riders see only their own profile. Admins see all.
-- (Backend uses service-role to read other profiles for sender names etc.)
-- ---------------------------------------------------------------------

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS profiles_select ON profiles;
CREATE POLICY profiles_select ON profiles
  FOR SELECT
  USING (
    auth_id = auth.uid()
    OR public.current_user_role() = 'admin'
  );

-- ---------------------------------------------------------------------
-- orders
-- Member: sees their own (sender or recipient).
-- Rider: sees orders that have a delivery stop in a batch assigned to them.
-- Admin: sees all.
-- ---------------------------------------------------------------------

ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS orders_select ON orders;
CREATE POLICY orders_select ON orders
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR sender_id = public.current_profile_id()
    OR recipient_id = public.current_profile_id()
    OR EXISTS (
      SELECT 1 FROM stops s
      JOIN batches b ON b.id = s.batch_id
      WHERE s.order_id = orders.id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------------------------------------------------------------------
-- order_status_history
-- Same scoping as orders, joined on order_id.
-- ---------------------------------------------------------------------

ALTER TABLE order_status_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS order_status_history_select ON order_status_history;
CREATE POLICY order_status_history_select ON order_status_history
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = order_status_history.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
          OR EXISTS (
            SELECT 1 FROM stops s
            JOIN batches b ON b.id = s.batch_id
            WHERE s.order_id = o.id
              AND b.assigned_rider_id = public.current_rider_profile_id()
          )
        )
    )
  );

-- ---------------------------------------------------------------------
-- stops
-- Same scoping as orders, joined on order_id.
-- ---------------------------------------------------------------------

ALTER TABLE stops ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS stops_select ON stops;
CREATE POLICY stops_select ON stops
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = stops.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
    OR EXISTS (
      SELECT 1 FROM batches b
      WHERE b.id = stops.batch_id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------------------------------------------------------------------
-- batches
-- Admin: all. Rider: own assignments. Members do not subscribe to batches.
-- ---------------------------------------------------------------------

ALTER TABLE batches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS batches_select ON batches;
CREATE POLICY batches_select ON batches
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR assigned_rider_id = public.current_rider_profile_id()
  );

-- ---------------------------------------------------------------------
-- notifications
-- Recipient sees their own. Admins see all (for moderation/debugging).
-- ---------------------------------------------------------------------

ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notifications_select ON notifications;
CREATE POLICY notifications_select ON notifications
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR recipient_id = public.current_profile_id()
  );

-- ---------------------------------------------------------------------
-- proof_of_delivery
-- Same scoping as orders. Members see their own; rider sees their own.
-- ---------------------------------------------------------------------

ALTER TABLE proof_of_delivery ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS proof_of_delivery_select ON proof_of_delivery;
CREATE POLICY proof_of_delivery_select ON proof_of_delivery
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR rider_id = public.current_rider_profile_id()
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = proof_of_delivery.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
  );

-- ---------------------------------------------------------------------
-- rider_locations
-- Admin: all. Rider: own. Member: rider locations for orders out_for_delivery
-- assigned to a rider whose batch contains one of their stops.
-- ---------------------------------------------------------------------

ALTER TABLE rider_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS rider_locations_select ON rider_locations;
CREATE POLICY rider_locations_select ON rider_locations
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR rider_id = public.current_rider_profile_id()
    OR EXISTS (
      SELECT 1 FROM orders o
      JOIN stops s ON s.order_id = o.id
      JOIN batches b ON b.id = s.batch_id
      WHERE b.assigned_rider_id = rider_locations.rider_id
        AND o.current_status = 'out_for_delivery'
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
  );

-- ---------------------------------------------------------------------
-- Realtime publication
-- Add tables we want clients to receive change events for.
-- (Skip profiles — UI doesn't need to react to profile changes in realtime.)
-- ---------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    -- Add each table only if not already in the publication.
    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'orders';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE orders; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'order_status_history';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE order_status_history; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'stops';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE stops; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'batches';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE batches; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'notifications';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE notifications; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'proof_of_delivery';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE proof_of_delivery; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'rider_locations';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE rider_locations; END IF;
  END IF;
END $$;

COMMIT;

-- =====================================================================
-- VERIFICATION BLOCK
-- Run these AFTER the COMMIT above, in the Supabase SQL editor, while
-- impersonating a real authenticated session. Replace the JWT in the
-- Supabase SQL editor's "Run as" selector to test each role.
-- =====================================================================

-- Sanity 1: helper functions return non-null when auth.uid() is set.
-- Expected: profile_id and role for the logged-in user.
-- SELECT public.current_profile_id() AS profile_id, public.current_user_role() AS role;

-- Sanity 2: as a member, you should see only your own orders.
-- SELECT id, reference_code, sender_id FROM orders;

-- Sanity 3: as an admin, you should see ALL orders.
-- SELECT count(*) FROM orders;

-- Sanity 4: realtime publication includes the seven tables.
-- SELECT tablename FROM pg_publication_tables WHERE pubname = 'supabase_realtime' ORDER BY tablename;
-- Expected rows: batches, notifications, order_status_history, orders, proof_of_delivery, rider_locations, stops

-- =====================================================================
-- ROLLBACK (do not run unless you need to revert)
-- =====================================================================
-- BEGIN;
--   ALTER PUBLICATION supabase_realtime DROP TABLE rider_locations;
--   ALTER PUBLICATION supabase_realtime DROP TABLE proof_of_delivery;
--   ALTER PUBLICATION supabase_realtime DROP TABLE notifications;
--   ALTER PUBLICATION supabase_realtime DROP TABLE batches;
--   ALTER PUBLICATION supabase_realtime DROP TABLE stops;
--   ALTER PUBLICATION supabase_realtime DROP TABLE order_status_history;
--   ALTER PUBLICATION supabase_realtime DROP TABLE orders;
--   DROP POLICY IF EXISTS rider_locations_select ON rider_locations;
--   DROP POLICY IF EXISTS proof_of_delivery_select ON proof_of_delivery;
--   DROP POLICY IF EXISTS notifications_select ON notifications;
--   DROP POLICY IF EXISTS batches_select ON batches;
--   DROP POLICY IF EXISTS stops_select ON stops;
--   DROP POLICY IF EXISTS order_status_history_select ON order_status_history;
--   DROP POLICY IF EXISTS orders_select ON orders;
--   DROP POLICY IF EXISTS profiles_select ON profiles;
--   ALTER TABLE rider_locations DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE proof_of_delivery DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE notifications DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE batches DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE stops DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE order_status_history DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE orders DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE profiles DISABLE ROW LEVEL SECURITY;
--   DROP FUNCTION IF EXISTS public.current_rider_profile_id();
--   DROP FUNCTION IF EXISTS public.current_user_role();
--   DROP FUNCTION IF EXISTS public.current_profile_id();
-- COMMIT;
```

### 8.2 Apply the patch

The user must run this manually in the Supabase SQL editor (https://app.supabase.com → project → SQL editor). **Do not attempt to apply it programmatically from the agent unless the user has explicitly authorized that.** This is a write to shared infrastructure.

After committing the patch, run **each commented-out sanity SELECT in the verification block** as the user expects them. Specifically:

1. As anon (no logged-in user): `SELECT public.current_profile_id();` → returns NULL.
2. After signing in as the seeded member: `SELECT public.current_profile_id(), public.current_user_role();` → returns that member's profile UUID and `'member'`.
3. As that same member: `SELECT count(*) FROM orders;` → returns only their orders.
4. As the seeded admin: `SELECT count(*) FROM orders;` → returns all orders in the table.
5. `SELECT tablename FROM pg_publication_tables WHERE pubname = 'supabase_realtime' ORDER BY tablename;` → returns exactly the seven tables listed in Sanity 4.

If any of those fail, **stop and reconcile** before Phase 3. Do not proceed with broken RLS.

### 8.3 Smoke-test the backend writes

After applying the SQL, run a backend write to confirm service role still bypasses RLS:

```powershell
cd backend
npm run start:dev
```

Then `curl` `POST /auth/login` as the seeded member, then `POST /bookings` to create a booking. The order must persist in Supabase. If it fails with an RLS error, the backend isn't using the service-role client somewhere — investigate `backend/src/supabase/supabase.service.ts` and the failing repository.

**Phase 2 done when:** SQL applied, all 5 sanity selects pass, backend can still write a new booking.

---

## 9. Phase 3 — Mobile: initialize Supabase and wire the session

**Files to edit:**
- `mobile/lib/main.dart`
- `mobile/lib/models/app_models.dart`
- `mobile/lib/services/backend_repository.dart`
- `mobile/lib/providers/session_provider.dart`

### 9.1 Initialize Supabase in `main.dart`

Current `mobile/lib/main.dart`:

```dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Keep the thin-slice app bootable even when Firebase isn't configured.
  }
  runApp(const ProviderScope(child: RenierExpressApp()));
}
```

Replace with:

```dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  final supabaseUrl = dotenv.env['SUPABASE_URL']?.trim();
  final supabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY']?.trim();
  if (supabaseUrl != null &&
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey != null &&
      supabaseAnonKey.isNotEmpty) {
    try {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    } catch (_) {
      // Keep the app bootable if Supabase init fails (e.g. offline in dev).
    }
  }

  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Keep the thin-slice app bootable even when Firebase isn't configured.
  }
  runApp(const ProviderScope(child: RenierExpressApp()));
}
```

### 9.2 Add `refreshToken` and `expiresAt` to `SessionUser`

Open `mobile/lib/models/app_models.dart`. Find the `SessionUser` class (currently around lines 57–82). Add two fields, preserving the existing constructor parameter order at the end:

```dart
class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.registrationStatus,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  factory SessionUser.fromProfileJson(
    Map<String, dynamic> json, {
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  }) {
    return SessionUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      role: userRoleFromJson(json['role'] as String),
      registrationStatus: registrationStatusFromJson(
        json['registrationStatus'] as String,
      ),
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
    );
  }

  final String id;
  final String email;
  final String fullName;
  final UserRole role;
  final RegistrationStatus registrationStatus;
  final String? accessToken;
  final String? refreshToken;
  final int? expiresAt;
}
```

(Keep any existing fields not shown above. Read the actual current class first.)

### 9.3 Pull `refreshToken` from login response in `backend_repository.dart`

Find the `login` method in `mobile/lib/services/backend_repository.dart`. It currently extracts `accessToken` from the response. Add the same extraction for `refreshToken` and `expiresAt`, and pass them to `SessionUser.fromProfileJson`. Match the existing parsing style — do not rewrite the method.

### 9.4 Set the Supabase session after backend login

Open `mobile/lib/providers/session_provider.dart`. The current `login` method:

```dart
Future<void> login(String email, String password) async {
  state = await _repository.login(email, password);
  await _registerDeviceToken();
  _streamController.add(null);
}
```

Replace with:

```dart
Future<void> login(String email, String password) async {
  final session = await _repository.login(email, password);
  state = session;
  await _attachSupabaseSession(session);
  await _registerDeviceToken();
  _streamController.add(null);
}
```

Add the matching helper (and call it from `register` too, after `state = ...`):

```dart
Future<void> _attachSupabaseSession(SessionUser session) async {
  final refreshToken = session.refreshToken;
  if (refreshToken == null || refreshToken.isEmpty) {
    return;
  }
  try {
    await Supabase.instance.client.auth.setSession(refreshToken);
  } catch (_) {
    // Realtime will silently fall back to anon; UI keeps polling fallback.
  }
}
```

Add the import at the top:

```dart
import 'package:supabase_flutter/supabase_flutter.dart';
```

In `logout()`, clear the Supabase session before clearing local state:

```dart
void logout() {
  unawaited(Supabase.instance.client.auth.signOut());
  state = null;
  _streamController.add(null);
}
```

(If `unawaited` isn't already imported, add `import 'dart:async';` — it likely already is.)

### 9.5 Verify

```powershell
cd mobile
flutter analyze
```

Must report no issues on the touched files. If it does, fix before continuing.

**Phase 3 done when:** mobile builds, login flow runs without crashing, and `Supabase.instance.client.auth.currentSession` returns a non-null session after login (verify with a temporary `print` if needed; remove before committing).

---

## 10. Phase 4 — Mobile: realtime stream providers

**File to create:**
- `mobile/lib/providers/realtime_providers.dart`

This file exposes Riverpod `StreamProvider`s that emit a tick (or a payload) whenever a relevant Postgres row changes for the current user. Screens watch the provider and call their existing `_refresh()` on each tick — we do NOT replace the fetch logic, only the trigger.

### 10.1 Create the providers file

Create `mobile/lib/providers/realtime_providers.dart`:

```dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_provider.dart';

/// Emits a void event whenever any row in `orders` visible to the current
/// user changes (insert, update, or delete). RLS ensures the client only
/// receives events for rows it is authorized to see.
final ordersChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'orders');
});

/// Emits on changes to `order_status_history`.
final orderStatusHistoryChangesProvider =
    StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'order_status_history');
});

/// Emits on changes to `stops`.
final stopsChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'stops');
});

/// Emits on changes to `batches`.
final batchesChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'batches');
});

/// Emits on changes to `notifications`.
final notificationsChangesProvider =
    StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'notifications');
});

/// Emits on changes to `proof_of_delivery`.
final proofOfDeliveryChangesProvider =
    StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'proof_of_delivery');
});

/// Emits on changes to `rider_locations`.
final riderLocationsChangesProvider =
    StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'rider_locations');
});

Stream<void> _tableChangesStream(
  Ref ref, {
  required String table,
}) {
  // Re-subscribe whenever the session changes (login/logout).
  ref.watch(sessionProvider);

  final controller = StreamController<void>.broadcast();
  final client = Supabase.instance.client;

  // Use a per-table channel so we can re-subscribe per provider.
  final channel = client.channel('public:$table');

  channel
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) {
          if (!controller.isClosed) {
            controller.add(null);
          }
        },
      )
      .subscribe();

  ref.onDispose(() {
    client.removeChannel(channel);
    controller.close();
  });

  return controller.stream;
}
```

Notes for the agent:
- `PostgresChangeEvent.all` emits insert, update, and delete. We do not currently differentiate; all triggers a re-fetch. If you want to optimize later, switch to specific events per provider.
- `autoDispose` is critical — without it, channels leak when screens are popped.
- The session is watched so logout/login forces a fresh subscription.
- We do not pass row payloads up the stream because each consuming screen has its own data shape and fetch path. The stream is purely a "go re-fetch" signal.

### 10.2 Verify

```powershell
cd mobile
flutter analyze lib/providers/realtime_providers.dart
```

Must pass clean.

**Phase 4 done when:** the file compiles. We test it for real in Phase 5.

---

## 11. Phase 5 — Mobile: replace polling timers with realtime

For each of the seven screens listed below, the pattern is:

1. **Remove** the 15-second `Timer.periodic` in `initState` (added during the 2026-04-30 / 2026-05-01 fixes).
2. **Remove** the matching `_refreshTimer?.cancel()` line and the `Timer? _refreshTimer;` field — UNLESS the screen is a home screen, in which case keep them but extend the interval to **60 seconds** as a safety-net poll.
3. **Add** `ref.listen` in `build` (or use `ref.watch` where the screen is already a `ConsumerWidget`/`ConsumerStatefulWidget`) on the relevant realtime providers. On every emission, call the screen's existing `_refresh()` (or equivalent silent refresh).

### 11.1 Pattern reference — apply this shape to each screen

```dart
@override
Widget build(BuildContext context) {
  // Trigger _refresh() whenever any subscribed table emits.
  ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, __) {
    if (mounted) _refresh();
  });
  ref.listen<AsyncValue<void>>(orderStatusHistoryChangesProvider, (_, __) {
    if (mounted) _refresh();
  });
  // ...other providers as relevant for this screen...

  // existing build body unchanged
}
```

Add the import:

```dart
import '../../providers/realtime_providers.dart';
```

### 11.2 Per-screen mapping

For each screen, subscribe to the listed providers. **Do not over-subscribe** — extra subscriptions waste bandwidth and cause unnecessary re-fetches.

| Screen | Subscribe to | Keep 60s safety-net poll? |
|---|---|---|
| `mobile/lib/screens/member/member_home_screen.dart` | `ordersChangesProvider`, `orderStatusHistoryChangesProvider` | Yes |
| `mobile/lib/screens/member/member_orders_screen.dart` | `ordersChangesProvider`, `orderStatusHistoryChangesProvider` | No |
| `mobile/lib/screens/member/booking_detail_screen.dart` | `ordersChangesProvider`, `orderStatusHistoryChangesProvider`, `stopsChangesProvider`, `proofOfDeliveryChangesProvider`, `riderLocationsChangesProvider` (this last one only when `_shouldPollTracking(detail)` is true; gate the listen call) | No (10s tracking timer becomes unnecessary; remove it; use the realtime provider for tracking too) |
| `mobile/lib/screens/admin/admin_home_screen.dart` | `ordersChangesProvider`, `orderStatusHistoryChangesProvider`, `batchesChangesProvider`, `notificationsChangesProvider` | Yes |
| `mobile/lib/screens/admin/admin_orders_screen.dart` | `ordersChangesProvider`, `orderStatusHistoryChangesProvider`, `batchesChangesProvider`, `stopsChangesProvider` | No |
| `mobile/lib/screens/rider/rider_home_screen.dart` | `batchesChangesProvider`, `ordersChangesProvider`, `notificationsChangesProvider`, `stopsChangesProvider` | Yes |
| `mobile/lib/screens/rider/rider_route_screen.dart` | `stopsChangesProvider`, `ordersChangesProvider`, `batchesChangesProvider` | No |

### 11.3 Special case — `booking_detail_screen.dart`

This screen currently polls every 10 seconds on any non-terminal status (per the 2026-05-01 fix) and additionally polls rider GPS during `out_for_delivery`. With realtime:

1. Remove the entire `_liveRefreshTimer` mechanism (timer field, `Timer.periodic`, the `_configureLiveTracking` call sites that start/stop it). Keep `_isTerminalStatus` — it's still useful as a guard.
2. Keep the `_refreshDetailSilently()` and `_refreshTracking()` methods unchanged.
3. In `build`, add:

   ```dart
   ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, __) {
     if (mounted && !_isTerminalForCurrentDetail()) _refreshDetailSilently();
   });
   ref.listen<AsyncValue<void>>(orderStatusHistoryChangesProvider, (_, __) {
     if (mounted && !_isTerminalForCurrentDetail()) _refreshDetailSilently();
   });
   ref.listen<AsyncValue<void>>(stopsChangesProvider, (_, __) {
     if (mounted && !_isTerminalForCurrentDetail()) _refreshDetailSilently();
   });
   ref.listen<AsyncValue<void>>(proofOfDeliveryChangesProvider, (_, __) {
     if (mounted) _refreshDetailSilently();
   });
   ref.listen<AsyncValue<void>>(riderLocationsChangesProvider, (_, __) {
     final detail = _latestDetail;
     if (mounted && detail != null && _shouldPollTracking(detail)) {
       _refreshTracking();
     }
   });
   ```

   Add a helper:

   ```dart
   bool _isTerminalForCurrentDetail() {
     final detail = _latestDetail;
     return detail == null ? false : _isTerminalStatus(detail);
   }
   ```

   Note: the realtime stream is NOT filtered by booking ID at the subscription layer (Supabase Realtime supports filters but adding per-screen filters complicates the provider). It's filtered in the callback by `_latestDetail.id` implicitly — every refresh hits the existing endpoint with `widget.bookingId`, so an unrelated row change just causes one extra fetch, not a wrong-row update. Acceptable.

4. Verify: opening a booking detail, having another role mutate that order, the detail should update within ~200ms.

### 11.4 Per-screen verification

After editing each screen:

```powershell
cd mobile
flutter analyze lib/screens/<role>/<screen>.dart
```

Must report no issues. Move to next screen only after the previous is clean.

### 11.5 Final analyze

```powershell
cd mobile
flutter analyze
```

Acceptable: no new issues. Do not introduce new lint warnings.

---

## 12. Smoke test checklist (must pass before declaring done)

Run all of these on a real emulator/device against the live Supabase project. **Do not skip any.**

### 12.1 Auth
- [ ] Login as seeded admin → succeeds. `Supabase.instance.client.auth.currentSession` is non-null.
- [ ] Login as seeded member → succeeds. Same check.
- [ ] Login as seeded rider → succeeds. Same check.
- [ ] Logout → `currentSession` is null. Login again works without restarting the app.

### 12.2 RLS scoping
- [ ] As member A, you see ONLY your own bookings (verify by checking total count vs. Supabase dashboard).
- [ ] As member A, you cannot see member B's bookings (run a manual subscription test in dev tools if possible).
- [ ] As rider, you see only batches assigned to you.
- [ ] As admin, you see all orders and all batches.

### 12.3 Cross-role propagation latency
For each test: wall-clock time from action to UI reflection on the OTHER device. Target p50 ≤ 1 second; acceptable up to 1.5s.

- [ ] **Booking creation:** member creates booking → admin home shows the new order. Time: ____.
- [ ] **Booking creation visible in admin Manage > Orders tab:** repeat above with admin on Manage tab. Time: ____.
- [ ] **Status transition (rider → member):** rider marks pickup → in_transit → out_for_delivery. Member booking detail reflects each transition. Time per transition: ____.
- [ ] **Status transition (rider → admin):** same scenario, admin home and admin orders tab reflect. Time: ____.
- [ ] **Batch assignment:** admin assigns batch to rider → rider home shows the new assignment. Time: ____.
- [ ] **POD:** rider completes POD → member booking detail shows `delivered` and POD photo. Time: ____.

If any latency exceeds 1.5s p50, check the Supabase project region first. If region is Singapore and latency is still high, capture a network trace and investigate before declaring done.

### 12.4 Resilience
- [ ] Kill the emulator's network for 30 seconds, then restore. Within 60 seconds, the safety-net poll on home screens should re-fetch and the screen should be in sync. Realtime should also auto-reconnect.
- [ ] Background the app for 5 minutes, foreground it. State should be current within 60 seconds (safety-net poll) or sub-second (realtime reconnect).
- [ ] Leave a member home screen open for 10 minutes idle. Memory should not grow unbounded (verify with Flutter DevTools — channels should not leak).

### 12.5 Backend writes still work
- [ ] Member creates a booking via the app → row appears in `orders` table in Supabase dashboard.
- [ ] Rider POD submission → `proof_of_delivery` row appears.
- [ ] Admin batch generation → `batches` rows appear.

Service-role bypasses RLS, so these must keep working. If any fails with an RLS error, find the repository that's not using `adminClient` and fix it.

---

## 13. What's deliberately out of scope

Do not attempt these in this session — they are separate work items in `docs/workflow/HANDOFF.md`:

- **Backend WebSocket gateway / Socket.IO.** We rejected this in favor of Supabase Realtime. Don't bring it back.
- **FCM data-message refresh hints.** Useful for background wake-up, not for foreground UI updates. Separate session.
- **Migrating GPS rider locations from REST POST to realtime channel writes.** The current 5s POST + new realtime SELECT subscription is sufficient. Don't change the rider-side GPS posting.
- **Admin batch detail/editor with rider assignment dropdown.** Already a known gap, separate from realtime.
- **Auto-decline timeout for intraday insertions.** Server-side cron, separate from realtime.
- **Removing the in-memory persistence path.** It still serves the unit tests. Leave it alone.

---

## 14. Final report format

When done, write a single concise summary that includes:

1. Which files were modified, with one-line descriptions of the change in each.
2. Confirmation that `npm run build`, `flutter analyze`, and the smoke-test checklist all passed.
3. Measured latency from each cross-role propagation test in section 12.3.
4. Anything that surprised you during execution that the next agent should know about.

Update `docs/workflow/HANDOFF.md` to note that realtime is now wired and which polling timers were removed. Do not delete this file (`REALTIME-MIGRATION-PLAN.md`) — it documents the architecture decision and remains useful as context.
