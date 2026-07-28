# 05 — Backend Production Hardening (codebase-specific backlog)

Ranked. **P0 = before closed testing. P1 = during the 14-day window. P2 =
post-launch.** File/line refs verified 2026-07-04 — re-grep before editing.

## P0 — before real users

1. **Mobile session refresh-and-retry.** `mobile/lib/services/api_client.dart`
   (~L263) maps a mid-session 401 to the literal string `'Invalid email or
   password.'`; the captured refresh token is never used. Fix: on 401 →
   `POST /auth/refresh` (new endpoint, doc 02 §3.2) → persist rotated tokens
   via `SessionStorage` → replay the original request once; on refresh failure
   → clean logout to login screen. Firebase ID tokens live 1 h, so without
   this every user dead-ends hourly. Add a single-flight lock so concurrent
   401s trigger one refresh.
2. **`system_config` DB persistence** (doc 02 §1.4). Pricing/cutoff/AI flags
   must survive deploys. Includes hydrating `ai_demand_forecast` and
   enablement flags.
3. **Notify ALL admins.** `pod.service.ts` (~L155 pattern:
   `profiles.list().find(r => r.role === 'admin')`) and
   `status.service.ts` L192 target one admin. Add
   `ProfileRepository.listByRole('admin')` (SQL `WHERE role='admin'`) and
   fan out. Grep `role === 'admin'` for all call sites (booking.service L378
   too).
4. **Rate limiting + headers.** `@nestjs/throttler` (e.g. 100 req/min/IP
   global; 5/min on `/auth/login`, `/auth/register`, `/auth/forgot-password`)
   + `helmet()` in `main.ts`. Confirm global `ValidationPipe({whitelist:
   true, transform: true})` is on (**VERIFY** main.ts).
5. **Health endpoint** `GET /healthz` (doc 01) — required by Cloud Run probes
   and the uptime check.
6. **Log hygiene.** Nest logger → stdout JSON (Cloud Logging structured
   parsing): set a custom logger or `pino` + `nestjs-pino`. Never log tokens,
   passwords, OTP-like values; scrub `dto.password` paths.
7. **Config validation at boot.** Joi/zod schema on required env
   (`DATABASE_URL`, buckets, `FIREBASE_*`) — fail fast with a clear message
   instead of a 500 at first request. Guard: `PERSISTENCE_MODE=memory` +
   `NODE_ENV=production` → refuse to boot (prevents the silent-data-loss
   foot-gun).

## P1 — during the closed-test window

8. **Payout ledger.** Earnings are recomputed live (`rider.service.ts`
   ~L174–220: `completedStops × getRiderCommissionPhp()`), so changing the
   commission setting rewrites history. Add append-only `earnings_ledger`
   row at POD completion (orderId, riderId, amountPhp, rateSnapshot,
   createdAt); rider earnings + admin analytics read the ledger; keep the live
   computation only as a reconciliation check. Dual-mode repo + migration per
   repo conventions.
9. **Full-table scans.** `rider.service.ts` `stops.list()` + in-memory filter
   (earnings/deliveries), similar in analytics drilldowns and
   `status.service.ts` `markBatchArrivedAtHub` (`stops.list()` L232). With
   postgres repos, add targeted queries: `listForBatch(batchId)`,
   `listCompletedForRiderBetween(riderId, from, to)`. Indexes to add in the
   baseline migration: `stops(batch_id)`, `stops(order_id)`,
   `orders(preferred_delivery_date)`, `orders(sender_id)`,
   `order_status_history(order_id)`, `rider_locations(rider_id, recorded_at
   DESC)`, `notifications(recipient_id, created_at DESC)`.
10. **CORS**: mobile apps don't need it; set `app.enableCors` only if a web
    origin appears — otherwise leave disabled (default deny).
11. **Fix the 3 Flutter test files** (`SessionNotifier` 2-arg ctor) and turn
    `flutter test` on in CI.
12. **Uploads**: enforce max file size (multer limits, e.g. 10 MB) + content
    type allowlist in `upload.controller.ts`; verify GCS objects get
    `contentType` set for correct signed-URL serving.
13. **Intraday flat fee**: `intraday.service.ts` L31 hardcodes
    `FLAT_DELIVERY_FEE_PHP = 100` while `booking.service` uses
    `settingsService.getDeliveryFeePhp()` — unify to settings.

## P2 — post-launch

14. **COD reconciliation ledger** (detection exists; settlement record does
    not — see `docs/workflow/HANDOFF-2026-06-20-benign-features.md` item 8).
15. **Transactions** for multi-write flows (doc 02 §1.3).
16. **WS scale-out**: Socket.IO Redis adapter + Memorystore when
    max-instances > 1 with meaningful WS traffic.
17. **Observability upgrade**: request-id middleware, latency histograms,
    Sentry (or Cloud Error Reporting) for the Flutter app via
    `firebase_crashlytics` — note Crashlytics needs the Firebase Android app
    already configured in doc 06.
18. **PII/data-retention policy**: GPS already pruned (48 h default via
    `gps_retention_hours`); define retention for POD photos/signatures
    (business record — likely keep ≥ 1 yr), notifications (prune > 90 d),
    `ai_training_data` (keep). Document in privacy policy; add a
    delete-account flow (Play policy expects account deletion; currently
    self-service deletion is absent — item 6 of the benign-features handoff.
    **Required by Play's account-deletion policy for apps with account
    creation — treat as P1 if review flags it.**)
19. **Backups drill** — quarterly restore test (doc 07 §6).

## Explicitly accepted (documented non-goals)

- Shared-core Cloud SQL tier without SLA at launch scale.
- In-process sweep timers with lazy guards (vs Cloud Scheduler) — doc 03 §7.
- Memory-mode plaintext password compare — dev-only path, blocked in prod by
  item 7's boot guard.
- Single-region deployment (asia-southeast1) — DR = backups + PITR, not
  multi-region.
