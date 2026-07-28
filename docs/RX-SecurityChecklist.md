# RX-SecurityChecklist — Renier Express Codebase Audit

Audit of the Renier Express monorepo (NestJS backend + Flutter mobile +
Supabase) against [`SecurityChecklist.md`](SecurityChecklist.md). Every backend
module, guard, filter, the Supabase RLS/schema, and the mobile config/storage
layers were reviewed.

- **Date:** 2026-07-28
- **Scope:** `backend/src/**`, `backend/supabase/**`, `mobile/lib/**`, root config
- **Verdict:** Substantially better than the "typical vibe-coded app." RLS is
  fully enabled, input validation is global, auth/RBAC is consistent, and most
  IDOR-prone endpoints enforce ownership. The real gaps are **no rate limiting**,
  an **unauthenticated test-reset endpoint**, a **default-to-in-memory footgun**,
  and a few smaller authorization/info-disclosure issues.

> Severity: 🔴 High · 🟠 Medium · 🟡 Low · ✅ Present/Good · ⚪ N/A

---

## Remediation status (2026-07-28)

The following findings were **fixed** in the same pass as this audit. Backend
type-checks clean and all 95 unit tests pass; the 5 pre-existing e2e failures
(a date-sensitive booking test cascade + a network-dependent Directions API
test) are unrelated and identical on the untouched baseline.

| ID | Finding | Fix shipped |
|----|---------|-------------|
| H1 | No rate limiting | Added `@nestjs/throttler`: global 300/min guard (`app.module.ts`) + strict per-route limits on login/register (10/min) and forgot-password (5/min) in `auth.controller.ts`. Skipped under Jest / `DISABLE_RATE_LIMIT=true`. |
| H2 | Unauthenticated test-reset | New `TestResetGuard` requires `ENABLE_TEST_RESET=true` **and** a constant-time-compared `x-test-reset-secret` header matching `TEST_RESET_SECRET`; all failures return 404. `run-e2e.ps1` updated to supply the secret. |
| H3 | Defaults to in-memory in prod | `main.ts` now refuses to boot when `NODE_ENV=production` and the store resolves to in-memory. |
| M1 | IDOR: read any rating | `rating.service.getForOrder` now loads the order and enforces `senderId === user.id` (or admin), 404 on mismatch. |
| M2 | IDOR: mark any notification read | `markRead` is now scoped by `recipientId` atomically in both repositories + the store; non-owners get 404. |
| M3 | Wildcard CORS | `main.ts` reads `CORS_ALLOWED_ORIGINS` allowlist (falls back to reflect only when unset). |
| M4 | Error detail leaked | `http-exception.filter.ts` omits `developerMessage` in production unless `DEVELOPER_MODE=true`. |

**Still open (follow-ups, not yet done):** M5 (mobile tokens → `flutter_secure_storage`),
M6/L1/L2 (upload throttle + hardening, rider-location read scoping), L4 (disable
Swagger in prod), L6/L7 (monitoring + dependency scanning), and verifying Supabase
backups. New operational env vars are documented in `backend/.env.example`.

---

## Scorecard

| # | Checklist area | Status | Notes |
|---|----------------|--------|-------|
| 1 | Object-level authz (IDOR) | 🟠 Partial | Core resources enforce ownership; 2 read/patch endpoints skip it |
| 1 | Auth logic (allow + deny) | ✅ | `AuthGuard` verifies Supabase JWT every request |
| 1 | Row-Level Security | ✅ **Strong** | RLS enabled on **all 15 tables**, properly scoped, no `USING(true)` |
| 1 | Server-side enforcement | ✅ | Authorization in services + RLS, not client |
| 1 | Password / session handling | ✅ (supabase) / 🟡 (memory) | Supabase hashes; in-memory mode is plaintext |
| 1 | Role/permission checks | ✅ | `RolesGuard` + `@Roles` on privileged routes |
| 2 | No secrets in client code | 🟡 | Only publishable keys bundled; verify Maps key restriction |
| 2 | No secrets in git | ✅ | `.env` git-ignored; tracked files are templates/harmless |
| 2 | No default/weak signing secret | ✅ | JWT issued/verified by Supabase |
| 2 | CORS not wildcard | 🟠 | `app.enableCors()` = allow-all origins |
| 2 | Least-privilege keys | ⚠️ by-design | Backend uses service-role (bypasses RLS) — see notes |
| 3 | Server-side validation | ✅ **Strong** | Global `ValidationPipe` whitelist + `forbidNonWhitelisted` |
| 3 | Injection defenses (SQLi/XSS) | ✅ | Supabase query builder, no raw SQL/string concat |
| 3 | SSRF | ✅ | No user-supplied-URL fetch server-side |
| 3 | CSRF | ⚪ N/A | Bearer-token API, no cookie auth — CSRF not applicable |
| 3 | File-upload validation | 🟡 | Type+size checked, but trusts client MIME + no multer `limits` |
| 4 | Rate limiting | 🔴 **Missing** | No throttler anywhere — login/register/reset brute-forceable |
| 4 | Bounded pagination/queries | 🟡 | Many `list()` return whole tables (small data today) |
| 4 | Background jobs for heavy work | 🟡 | Python ML runs synchronously in-request (timeouts set) |
| 4 | Spend caps | ⚪ | No paid LLM/3rd-party metered API in hot path |
| 5 | HTTPS + HSTS | ⚠️ deploy | Not enforced in code; depends on hosting/proxy |
| 5 | Security headers | ✅ | `helmet()` enabled |
| 5 | Secure cookies | ⚪ N/A | No cookies used |
| 6 | No hallucinated packages | ✅ | Small, real dependency set |
| 6 | Dependency scanning | 🟡 | No `npm audit`/Dependabot in CI observed |
| 7 | No leaky errors | 🟠 | `developerMessage` always returned in error payload |
| 7 | Debug mode off in prod | 🟡 | Swagger `/docs` served unconditionally |
| 7 | No API over-fetching | ✅ | `password` stripped; signed URLs for media |
| 8 | Backups + tested restore | ⚠️ verify | Supabase-managed; confirm enabled + restore drill |
| 8 | Monitoring / error tracking | 🟠 | Only Nest `Logger` to stdout; no Sentry/APM |
| 8 | Security/audit logging | 🟡 | Order status history exists; no auth-event audit log |
| 8 | Rollback / CI-CD | ⚠️ verify | Not assessed from repo |

---

## 🔴 High severity

### H1 — No rate limiting anywhere
**Checklist §4 (the #1 measured bug class in vibe-coded apps).**
`@nestjs/throttler` is not a dependency and no throttle guard exists.
`backend/package.json` deps: helmet, class-validator, supabase, etc. — no throttler.

**Impact:** `POST /auth/login`, `/auth/register`, `/auth/forgot-password`, and every
other endpoint accept unlimited requests → credential stuffing / password brute
force, invite-code guessing, and general DoS. `main.ts` sets no global body-size
or request limits either.

**Fix:** Add `@nestjs/throttler` with a strict global default (e.g. 100/min) and
tighter limits on auth routes (e.g. 5–10/min per IP). Consider an edge/CDN rate
limit as defense-in-depth.

### H2 — Unauthenticated test-data reset endpoint
[`test-support.controller.ts:6`](../backend/src/modules/test-support/test-support.controller.ts) — `POST /admin/test/reset`
has **no `@UseGuards`** (compare every other controller). The only gate is an
`ENABLE_TEST_RESET=true` env check inside the service
([`test-support.service.ts:170`](../backend/src/modules/test-support/test-support.service.ts)).

**Impact:** Anywhere that env flag is set (staging, or accidentally in prod), an
**unauthenticated** attacker can call it to delete every `test_run_id`-tagged row
across 11 tables **and delete the matching Supabase auth users**
(`client.auth.admin.deleteUser`). The `TestSupportModule` is always imported in
`app.module.ts`, so the route always exists.

**Fix:** Require `@UseGuards(AuthGuard, RolesGuard)` + `@Roles('admin')` **and** the
env flag, or exclude the module entirely from production builds. Never rely on a
single env flag as the sole authz for a destructive endpoint.

### H3 — Persistence defaults to in-memory (deploy footgun)
[`persistence-mode.ts:8`](../backend/src/common/utils/persistence-mode.ts): if
`USE_IN_MEMORY_STORE` is **unset**, the mode is `memory`. Supabase is only used
when the flag is explicitly `false`/`0`/`no`/`off`.

**Impact:** A production deploy that forgets to set `USE_IN_MEMORY_STORE=false`
silently runs in demo mode: **passwords stored/compared in plaintext**
([`auth.service.ts:223`](../backend/src/modules/auth/auth.service.ts)), sessions and
all data held in process memory (lost on restart, not shared across instances),
and uploads throw `NotImplemented`. Fails open toward the insecure mode.

**Fix:** Default to `supabase` and require an explicit opt-in for memory mode, or
fail fast on boot in `NODE_ENV=production` when the flag isn't explicitly set.

---

## 🟠 Medium severity

### M1 — IDOR: read any booking's rating
[`rating.controller.ts:40`](../backend/src/modules/rating/rating.controller.ts) →
[`rating.service.ts:27`](../backend/src/modules/rating/rating.service.ts).
`GET /bookings/:id/rating` calls `getForOrder(id)` **without `request.user`** and
the service does no ownership check. Any authenticated member can enumerate order
IDs and read each rating row (stars, free-text `comment`, `byProfileId`, `riderId`).
Contrast the same file's `rateBooking`, which correctly checks `order.senderId !== user.id`.

**Fix:** Load the order and enforce `senderId === user.id` (or admin) before returning.

### M2 — IDOR: mark any user's notification read
[`notification.controller.ts:27`](../backend/src/modules/notification/notification.controller.ts) →
[`notification.service.ts:70`](../backend/src/modules/notification/notification.service.ts).
`PATCH /notifications/:id/read` calls `markRead(id)` with no recipient check, so any
user can mark **anyone's** notification read by guessing the id (data tampering).

**Fix:** Pass `request.user.id` and update only where `recipientId` matches.

### M3 — Wildcard CORS
[`main.ts:14`](../backend/src/main.ts): `app.enableCors()` with no options reflects
any `Origin`. For a mobile client + a single admin web origin this is broader than
needed and enables cross-origin browser calls from any site.

**Fix:** `enableCors({ origin: [<admin-web-origin>], credentials: false })`.

### M4 — Internal error detail always returned to clients
[`http-exception.filter.ts:58`](../backend/src/common/filters/http-exception.filter.ts).
The filter builds a friendly `message` for ≥500s (good) but **always** also puts
`developerMessage` in the JSON body. The mobile app only *displays* it in developer
mode, but the server sends it to every caller. Any thrown
`InternalServerErrorException(\`... ${supabaseError.message}\`)` (many exist across
services) leaks DB/Supabase/config detail to a direct API caller.

**Fix:** Gate `developerMessage` server-side (only include when a trusted
`DEVELOPER_MODE`/non-prod flag is set); otherwise omit it from the payload.

### M5 — Mobile session tokens in SharedPreferences (unencrypted)
[`session_storage.dart:36`](../mobile/lib/services/session_storage.dart) writes the
full `SessionUser` (incl. Supabase access/refresh JWTs) as plaintext JSON to
`SharedPreferences`. On Android that's an unencrypted XML file; recoverable on
rooted devices or via ADB/backup extraction.

**Fix:** Store tokens with `flutter_secure_storage` (Keychain / Keystore-backed).

### M6 — Unauthenticated + unthrottled registration upload
[`upload.controller.ts:67`](../backend/src/modules/upload/upload.controller.ts):
`POST /upload/registration/dcph-id` has no guard (intentional — pre-auth
registration) but, combined with **H1 (no rate limiting)**, lets anyone push
unlimited 5 MB JPEGs into the `dcph-ids` bucket → storage-cost abuse / junk hosting.

**Fix:** Add a dedicated tight rate limit (per IP) and/or a lightweight challenge on
this route; consider a short-lived pre-registration token.

---

## 🟡 Low severity / hardening

- **L1 — Rider location readable by any member.**
  [`gps.controller.ts:30`](../backend/src/modules/gps/gps.controller.ts) `GET /gps/rider/:riderId/latest`
  (roles member/admin) → [`gps.service.ts:129`](../backend/src/modules/gps/gps.service.ts)
  `getLatest` isn't bound to the member having an active delivery with that rider.
  A member can poll any rider's last position. (Writes *are* correctly scoped to
  out-for-delivery.) Bind reads to an active order relationship.
- **L2 — Upload trusts client MIME + no multer `limits`.**
  [`upload.service.ts:55`](../backend/src/modules/upload/upload.service.ts) checks
  `file.mimetype` (client-supplied) not magic bytes, and `FileInterceptor('file')`
  sets no `limits.fileSize`, so the whole body buffers in memory before the size
  check → memory-pressure DoS on large uploads. Add `limits` and sniff content.
- **L3 — `shell: true` on Windows for subprocess.**
  [`batch.service.ts:1250`](../backend/src/modules/batch/batch.service.ts),
  [`route.service.ts:401`](../backend/src/modules/route/route.service.ts). Args are
  server-controlled temp paths (not user input) so injection risk is low, but avoid
  `shell:true`; pass the interpreter explicitly instead.
- **L4 — Swagger `/docs` exposed unconditionally.**
  [`main.ts:42`](../backend/src/main.ts). Publishes the full API surface in every
  environment. Disable (or auth-gate) in production.
- **L5 — Committed `google-services.json` + bundled client keys.**
  `mobile/android/app/google-services.json` (Firebase key) is tracked, and `.env`
  (Supabase anon key + Maps key) is shipped as a Flutter asset
  (`pubspec.yaml` `assets: - .env`). These are *publishable* keys, but confirm the
  **Google Maps key is restricted** (app signature + API) to prevent billing abuse
  and that Firebase security rules are locked down.
- **L6 — No monitoring / error tracking.** Only Nest `Logger` → stdout. Add Sentry
  (or equivalent) for both backend and mobile.
- **L7 — No dependency scanning in CI.** Add `npm audit`/Dependabot and a Flutter
  `pub outdated` gate.
- **L8 — Unbounded list queries.** Several services call `repository.list()` and
  filter in memory (e.g. batch/stop recalcs, `profiles.list()`). Fine at demo scale;
  add pagination/DB-side filtering before real volume.

---

## ✅ What's already done well (notable for a vibe-coded app)

- **RLS is fully enabled on all 15 tables** with correct `auth.uid()`-based scoping
  via `SECURITY DEFINER` helper functions, **no `USING(true)` policies**, and
  properly scoped `INSERT/UPDATE` `WITH CHECK` policies. Writes default-deny for
  clients; the backend service-role is the only writer. See
  [`supabase/rls.sql`](../backend/supabase/rls.sql) and
  [`supabase/patches/2026-05-01-rls-realtime.sql`](../backend/supabase/patches/2026-05-01-rls-realtime.sql).
  This is the single most-skipped control in vibe-coded Supabase apps (88% ship with
  it off) — here it's present and thoughtfully written.
- **Global input validation:** `ValidationPipe({ whitelist, forbidNonWhitelisted, transform })`
  in [`main.ts:25`](../backend/src/main.ts) + `class-validator` DTOs on every route.
- **Consistent authN/authZ:** `AuthGuard` re-verifies the Supabase JWT on every
  request; `RolesGuard` + `@Roles` gate privileged routes; most resource services
  enforce per-user ownership (booking, address, account, rating-write, pod,
  pickup-proof) returning 404 on mismatch to avoid existence leaks.
- **No SQL injection surface:** all DB access via the Supabase query builder.
- **Subprocess safety:** ML scripts run via `execFile`/`execFileSync` (no shell
  interpolation) with timeouts and JS fallbacks.
- **Secrets hygiene:** `.env`/`backend/.env` git-ignored; tracked env files are
  templates or a harmless date override; `password` is stripped from `/me` responses.
- **Sensible auth details:** crypto-random single-use invite codes with TTL
  ([`auth.service.ts:428`](../backend/src/modules/auth/auth.service.ts)),
  non-enumerating forgot-password, current-password re-check on change-password/email,
  GPS retention sweeps, `helmet()` headers.

---

## Recommended priority order

1. **H1** Add rate limiting (throttler) — global + strict on auth routes.
2. **H2** Lock down `/admin/test/reset` (admin guard + env flag, or drop from prod).
3. **H3** Default persistence to Supabase / fail-fast in prod if unset.
4. **M4** Stop returning `developerMessage` to clients in production.
5. **M1 / M2** Add ownership checks to rating-read and notification mark-read.
6. **M3** Restrict CORS to known origins.
7. **M5** Move mobile tokens to `flutter_secure_storage`.
8. **M6 / L1 / L2** Throttle + harden uploads; scope rider-location reads.
9. **L4–L7** Disable Swagger in prod, verify key restrictions, add monitoring +
   dependency scanning, confirm Supabase backups/restore.

_Scale note: several "Low" items (unbounded lists, synchronous ML) are acceptable at
the current demo scale but should be revisited before production traffic._
