/**
 * Access policy for every route the API exposes.
 *
 * GENERATED as a starting point by `npm run routes`, then REVIEWED BY HAND.
 * That distinction is the point: the generator reads what the decorators say,
 * and this file records what access SHOULD be. When the two disagree, one of
 * them is a defect - `npm run qa -- --objective 2` reports the drift rather
 * than quietly trusting the source.
 *
 * policy:
 *   'public'    no AuthGuard - reachable without a token, by design
 *   'any-auth'  any authenticated user, no role restriction
 *   ['admin']   only these roles; every other role must receive 403
 *
 * skip: this route is excluded from the negative matrix, with the reason.
 */

export type AccessPolicy = 'public' | 'any-auth' | Array<'admin' | 'member' | 'rider'>;

export interface RoutePolicy {
  method: string;
  /** Route pattern as declared, e.g. /admin/members/:id/verify */
  path: string;
  /** Concrete URL with sample ids substituted, safe to call. */
  url: string;
  policy: AccessPolicy;
  /** file:line the policy was read from, for when a failure needs chasing. */
  source: string;
  skip?: string;
}

export const ACCESS_MATRIX: RoutePolicy[] = [
  { method: 'GET', path: '/', url: '/', policy: 'public', source: 'backend/src/app.controller.ts:12' },
  { method: 'GET', path: '/addresses', url: '/addresses', policy: 'any-auth', source: 'backend/src/modules/address/address.controller.ts:32' },
  { method: 'POST', path: '/addresses', url: '/addresses', policy: 'any-auth', source: 'backend/src/modules/address/address.controller.ts:38' },
  { method: 'DELETE', path: '/addresses/:id', url: '/addresses/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: 'any-auth', source: 'backend/src/modules/address/address.controller.ts:56' },
  { method: 'PATCH', path: '/addresses/:id', url: '/addresses/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: 'any-auth', source: 'backend/src/modules/address/address.controller.ts:45' },
  { method: 'POST', path: '/admin/ai/retrain', url: '/admin/ai/retrain', policy: ['admin'], source: 'backend/src/modules/ai/ai.controller.ts:66' },
  { method: 'GET', path: '/admin/ai/status', url: '/admin/ai/status', policy: ['admin'], source: 'backend/src/modules/ai/ai.controller.ts:47' },
  { method: 'POST', path: '/admin/ai/training-data/import', url: '/admin/ai/training-data/import', policy: ['admin'], source: 'backend/src/modules/ai/ai.controller.ts:76' },
  { method: 'GET', path: '/admin/analytics/dashboard', url: '/admin/analytics/dashboard', policy: ['admin'], source: 'backend/src/modules/analytics/analytics.controller.ts:31' },
  { method: 'GET', path: '/admin/analytics/export/orders.csv', url: '/admin/analytics/export/orders.csv', policy: ['admin'], source: 'backend/src/modules/analytics/analytics.controller.ts:58' },
  { method: 'GET', path: '/admin/analytics/riders/:id', url: '/admin/analytics/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/analytics/analytics.controller.ts:42' },
  { method: 'GET', path: '/admin/batches', url: '/admin/batches', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:40' },
  { method: 'DELETE', path: '/admin/batches/:id', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:88' },
  { method: 'GET', path: '/admin/batches/:id', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:52' },
  { method: 'PATCH', path: '/admin/batches/:id', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:64' },
  { method: 'GET', path: '/admin/batches/:id/eligible-stops', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/eligible-stops', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:57' },
  { method: 'POST', path: '/admin/batches/:id/unconfirm', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/unconfirm', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:73' },
  { method: 'POST', path: '/admin/batches/:id/split', url: '/admin/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/split', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:78' },
  { method: 'POST', path: '/admin/batches/discard-drafts', url: '/admin/batches/discard-drafts', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:33' },
  { method: 'POST', path: '/admin/batches/generate', url: '/admin/batches/generate', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:28' },
  { method: 'POST', path: '/admin/batches/merge', url: '/admin/batches/merge', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:83' },
  { method: 'GET', path: '/admin/batches/preview-summary', url: '/admin/batches/preview-summary', policy: ['admin'], source: 'backend/src/modules/batch/batch.controller.ts:45' },
  { method: 'GET', path: '/admin/bookings', url: '/admin/bookings', policy: ['admin'], source: 'backend/src/modules/booking/booking.controller.ts:110' },
  { method: 'POST', path: '/admin/bookings', url: '/admin/bookings', policy: ['admin'], source: 'backend/src/modules/booking/booking.controller.ts:125' },
  { method: 'GET', path: '/admin/cash/positions', url: '/admin/cash/positions', policy: ['admin'], source: 'backend/src/modules/reconciliation/reconciliation.controller.ts:35' },
  { method: 'GET', path: '/admin/cash/riders/:riderId/remittances', url: '/admin/cash/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/remittances', policy: ['admin'], source: 'backend/src/modules/reconciliation/reconciliation.controller.ts:48' },
  { method: 'POST', path: '/admin/cash/riders/:riderId/remittances', url: '/admin/cash/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/remittances', policy: ['admin'], source: 'backend/src/modules/reconciliation/reconciliation.controller.ts:55' },
  { method: 'GET', path: '/admin/cash/shortfalls', url: '/admin/cash/shortfalls', policy: ['admin'], source: 'backend/src/modules/reconciliation/reconciliation.controller.ts:41' },
  { method: 'GET', path: '/admin/invite-codes', url: '/admin/invite-codes', policy: ['admin'], source: 'backend/src/modules/auth/auth.controller.ts:102' },
  { method: 'POST', path: '/admin/invite-codes', url: '/admin/invite-codes', policy: ['admin'], source: 'backend/src/modules/auth/auth.controller.ts:91' },
  { method: 'POST', path: '/admin/invites', url: '/admin/invites', policy: ['admin'], source: 'backend/src/modules/auth/auth.controller.ts:110' },
  { method: 'GET', path: '/admin/members', url: '/admin/members', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:29' },
  { method: 'GET', path: '/admin/members/:id/dcph-photo-url', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/dcph-photo-url', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:44' },
  { method: 'POST', path: '/admin/members/:id/reactivate', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reactivate', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:85' },
  { method: 'POST', path: '/admin/members/:id/reject', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reject', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:71' },
  { method: 'POST', path: '/admin/members/:id/reset-password', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reset-password', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:54' },
  { method: 'POST', path: '/admin/members/:id/suspend', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/suspend', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:78' },
  { method: 'POST', path: '/admin/members/:id/verify', url: '/admin/members/a1b2c3d4-e5f6-7890-abcd-ef1234567890/verify', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:64' },
  { method: 'GET', path: '/admin/members/pending', url: '/admin/members/pending', policy: ['admin'], source: 'backend/src/modules/user/user.controller.ts:35' },
  { method: 'GET', path: '/admin/notifications/status', url: '/admin/notifications/status', policy: ['admin'], source: 'backend/src/modules/notification/notification-admin.controller.ts:20' },
  { method: 'GET', path: '/admin/riders', url: '/admin/riders', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:35' },
  { method: 'POST', path: '/admin/riders', url: '/admin/riders', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:42' },
  { method: 'PATCH', path: '/admin/riders/:id', url: '/admin/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:51' },
  { method: 'PATCH', path: '/admin/riders/:id/coverage-zone', url: '/admin/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/coverage-zone', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:98' },
  { method: 'POST', path: '/admin/riders/:id/reactivate', url: '/admin/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reactivate', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:61' },
  { method: 'POST', path: '/admin/riders/:id/reset-password', url: '/admin/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reset-password', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:89' },
  { method: 'POST', path: '/admin/riders/:id/suspend', url: '/admin/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/suspend', policy: ['admin'], source: 'backend/src/modules/rider/rider.controller.ts:68' },
  { method: 'POST', path: '/admin/routes/optimize/:batchId', url: '/admin/routes/optimize/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/route/route.controller.ts:25' },
  { method: 'PATCH', path: '/admin/settings', url: '/admin/settings', policy: ['admin'], source: 'backend/src/modules/settings/settings.controller.ts:27' },
  { method: 'PATCH', path: '/admin/settings/capacity', url: '/admin/settings/capacity', policy: ['admin'], source: 'backend/src/modules/ai/ai.controller.ts:92' },
  { method: 'PATCH', path: '/admin/stops/:id/move', url: '/admin/stops/a1b2c3d4-e5f6-7890-abcd-ef1234567890/move', policy: ['admin'], source: 'backend/src/modules/batch/batch-stop.controller.ts:18' },
  { method: 'POST', path: '/admin/test/reset', url: '/admin/test/reset', policy: 'public', source: 'backend/src/modules/test-support/test-support.controller.ts:36', skip: "env-gated by TestResetGuard, not by role" },
  { method: 'GET', path: '/ai/capacity/:date', url: '/ai/capacity/2026-01-15', policy: ['admin', 'member'], source: 'backend/src/modules/ai/ai.controller.ts:25' },
  { method: 'GET', path: '/ai/eta/:orderId', url: '/ai/eta/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['member'], source: 'backend/src/modules/ai/ai.controller.ts:33' },
  { method: 'GET', path: '/ai/forecast', url: '/ai/forecast', policy: ['admin'], source: 'backend/src/modules/ai/ai.controller.ts:40' },
  { method: 'POST', path: '/auth/forgot-password', url: '/auth/forgot-password', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:60' },
  { method: 'POST', path: '/auth/login', url: '/auth/login', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:51' },
  { method: 'POST', path: '/auth/logout-all', url: '/auth/logout-all', policy: 'any-auth', source: 'backend/src/modules/auth/auth.controller.ts:83' },
  { method: 'POST', path: '/auth/register', url: '/auth/register', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:33' },
  { method: 'POST', path: '/auth/register/invite/:token', url: '/auth/register/invite/qa-nonexistent-token', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:44' },
  { method: 'POST', path: '/auth/reset-password', url: '/auth/reset-password', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:74' },
  { method: 'PATCH', path: '/batches/:batchId/arrived-at-hub', url: '/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/arrived-at-hub', policy: ['rider'], source: 'backend/src/modules/status/status.controller.ts:41' },
  { method: 'PUT', path: '/batches/:batchId/insertions/:orderId/accept', url: '/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/insertions/a1b2c3d4-e5f6-7890-abcd-ef1234567890/accept', policy: ['rider'], source: 'backend/src/modules/booking/intraday.controller.ts:40' },
  { method: 'PUT', path: '/batches/:batchId/insertions/:orderId/decline', url: '/batches/a1b2c3d4-e5f6-7890-abcd-ef1234567890/insertions/a1b2c3d4-e5f6-7890-abcd-ef1234567890/decline', policy: ['rider'], source: 'backend/src/modules/booking/intraday.controller.ts:58' },
  { method: 'GET', path: '/bookings', url: '/bookings', policy: ['member'], source: 'backend/src/modules/booking/booking.controller.ts:66' },
  { method: 'POST', path: '/bookings', url: '/bookings', policy: ['member'], source: 'backend/src/modules/booking/booking.controller.ts:49' },
  { method: 'GET', path: '/bookings/:id', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin', 'member', 'rider'], source: 'backend/src/modules/booking/booking.controller.ts:77' },
  { method: 'PATCH', path: '/bookings/:id/cancel', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/cancel', policy: ['admin', 'member'], source: 'backend/src/modules/booking/booking.controller.ts:136' },
  { method: 'PATCH', path: '/bookings/:id/contacts', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/contacts', policy: ['admin', 'member'], source: 'backend/src/modules/booking/booking.controller.ts:160' },
  { method: 'GET', path: '/bookings/:id/rating', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/rating', policy: ['admin', 'member'], source: 'backend/src/modules/rating/rating.controller.ts:47' },
  { method: 'POST', path: '/bookings/:id/rating', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/rating', policy: ['member'], source: 'backend/src/modules/rating/rating.controller.ts:35' },
  { method: 'PATCH', path: '/bookings/:id/reschedule', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/reschedule', policy: ['admin', 'member'], source: 'backend/src/modules/booking/booking.controller.ts:147' },
  { method: 'GET', path: '/bookings/:id/tracking', url: '/bookings/a1b2c3d4-e5f6-7890-abcd-ef1234567890/tracking', policy: ['admin', 'member'], source: 'backend/src/modules/booking/booking.controller.ts:91' },
  { method: 'POST', path: '/bookings/intraday', url: '/bookings/intraday', policy: ['member'], source: 'backend/src/modules/booking/intraday.controller.ts:28' },
  { method: 'GET', path: '/download', url: '/download', policy: 'public', source: 'backend/src/modules/download/download.controller.ts:34', skip: "static asset route, no role policy" },
  { method: 'GET', path: '/download/android', url: '/download/android', policy: 'public', source: 'backend/src/modules/download/download.controller.ts:93', skip: "static asset route, no role policy" },
  { method: 'GET', path: '/download/android/latest.json', url: '/download/android/latest.json', policy: 'public', source: 'backend/src/modules/download/download.controller.ts:102', skip: "static asset route, no role policy" },
  { method: 'GET', path: '/download/img/:name', url: '/download/img/logo.png', policy: 'public', source: 'backend/src/modules/download/download.controller.ts:76', skip: "static asset route, no role policy" },
  { method: 'POST', path: '/gps/location', url: '/gps/location', policy: ['rider'], source: 'backend/src/modules/gps/gps.controller.ts:33' },
  { method: 'GET', path: '/gps/rider/:riderId/latest', url: '/gps/rider/a1b2c3d4-e5f6-7890-abcd-ef1234567890/latest', policy: ['admin'], source: 'backend/src/modules/gps/gps.controller.ts:48' },
  { method: 'GET', path: '/health', url: '/health', policy: 'public', source: 'backend/src/app.controller.ts:18' },
  { method: 'GET', path: '/invite-codes/:token', url: '/invite-codes/qa-nonexistent-token', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:117' },
  { method: 'GET', path: '/invites/:token', url: '/invites/qa-nonexistent-token', policy: 'public', source: 'backend/src/modules/auth/auth.controller.ts:124' },
  { method: 'POST', path: '/me/onboarding/complete', url: '/me/onboarding/complete', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:116' },
  { method: 'GET', path: '/me', url: '/me', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:30' },
  { method: 'DELETE', path: '/me/change-email', url: '/me/change-email', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:76' },
  { method: 'POST', path: '/me/change-email', url: '/me/change-email', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:58' },
  { method: 'POST', path: '/me/change-email/confirm', url: '/me/change-email/confirm', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:67' },
  { method: 'POST', path: '/me/change-password', url: '/me/change-password', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:45' },
  { method: 'GET', path: '/me/notification-preferences', url: '/me/notification-preferences', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:100' },
  { method: 'PATCH', path: '/me/notification-preferences', url: '/me/notification-preferences', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:106' },
  { method: 'PATCH', path: '/me/profile', url: '/me/profile', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:36' },
  { method: 'POST', path: '/me/resend-verification', url: '/me/resend-verification', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:94' },
  { method: 'POST', path: '/me/verify-email', url: '/me/verify-email', policy: 'any-auth', source: 'backend/src/modules/account/account.controller.ts:85' },
  { method: 'DELETE', path: '/notifications', url: '/notifications', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:82' },
  { method: 'GET', path: '/notifications', url: '/notifications', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:43' },
  { method: 'DELETE', path: '/notifications/:id', url: '/notifications/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:73' },
  { method: 'PATCH', path: '/notifications/:id/read', url: '/notifications/a1b2c3d4-e5f6-7890-abcd-ef1234567890/read', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:57' },
  { method: 'POST', path: '/notifications/device-token', url: '/notifications/device-token', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:88' },
  { method: 'PATCH', path: '/notifications/read/all', url: '/notifications/read/all', policy: 'any-auth', source: 'backend/src/modules/notification/notification.controller.ts:66' },
  { method: 'POST', path: '/orders/:id/pickup-proof', url: '/orders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/pickup-proof', policy: ['rider'], source: 'backend/src/modules/pickup-proof/pickup-proof.controller.ts:26' },
  { method: 'POST', path: '/orders/:id/pod', url: '/orders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/pod', policy: ['rider'], source: 'backend/src/modules/pod/pod.controller.ts:26' },
  { method: 'PATCH', path: '/orders/:id/status', url: '/orders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/status', policy: ['admin', 'rider'], source: 'backend/src/modules/status/status.controller.ts:27' },
  { method: 'PATCH', path: '/rider/availability', url: '/rider/availability', policy: ['rider'], source: 'backend/src/modules/rider/rider.controller.ts:140' },
  { method: 'GET', path: '/rider/deliveries', url: '/rider/deliveries', policy: ['rider'], source: 'backend/src/modules/rider/rider.controller.ts:133' },
  { method: 'GET', path: '/rider/earnings', url: '/rider/earnings', policy: ['rider'], source: 'backend/src/modules/rider/rider.controller.ts:119' },
  { method: 'GET', path: '/rider/profile', url: '/rider/profile', policy: ['rider'], source: 'backend/src/modules/rider/rider.controller.ts:126' },
  { method: 'GET', path: '/rider/route/today', url: '/rider/route/today', policy: ['rider'], source: 'backend/src/modules/route/route.controller.ts:32' },
  { method: 'GET', path: '/riders/:id/rating-summary', url: '/riders/a1b2c3d4-e5f6-7890-abcd-ef1234567890/rating-summary', policy: ['admin', 'member', 'rider'], source: 'backend/src/modules/rating/rating.controller.ts:58' },
  { method: 'GET', path: '/settings', url: '/settings', policy: ['admin', 'member', 'rider'], source: 'backend/src/modules/settings/settings.controller.ts:20' },
  { method: 'GET', path: '/simulation', url: '/simulation', policy: 'public', source: 'backend/src/modules/simulation/simulation.controller.ts:45', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/actors', url: '/simulation/actors', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:230', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/app.js', url: '/simulation/app.js', policy: 'public', source: 'backend/src/modules/simulation/simulation.controller.ts:58', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/clock', url: '/simulation/clock', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:85', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/clock/advance', url: '/simulation/clock/advance', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:96', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/clock/reset', url: '/simulation/clock/reset', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:124', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/clock/set', url: '/simulation/clock/set', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:116', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/restore-points', url: '/simulation/restore-points', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:199', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/restore-points', url: '/simulation/restore-points', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:210', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/restore-points/:id/release', url: '/simulation/restore-points/a1b2c3d4-e5f6-7890-abcd-ef1234567890/release', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:248', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/restore-points/:id/rollback', url: '/simulation/restore-points/a1b2c3d4-e5f6-7890-abcd-ef1234567890/rollback', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:226', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/runs', url: '/simulation/runs', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:144', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/runs', url: '/simulation/runs', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:138', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/runs/:id', url: '/simulation/runs/a1b2c3d4-e5f6-7890-abcd-ef1234567890', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:153', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'GET', path: '/simulation/state', url: '/simulation/state', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:179', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/teardown', url: '/simulation/teardown', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:168', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/simulation/tick', url: '/simulation/tick', policy: ['admin'], source: 'backend/src/modules/simulation/simulation.controller.ts:132', skip: "only mounted when SIMULATION_ENABLED=true" },
  { method: 'POST', path: '/upload/image', url: '/upload/image', policy: 'any-auth', source: 'backend/src/modules/upload/upload.controller.ts:139' },
  { method: 'POST', path: '/upload/registration/dcph-id', url: '/upload/registration/dcph-id', policy: 'public', source: 'backend/src/modules/upload/upload.controller.ts:192' },
  { method: 'POST', path: '/upload/registration/ticket', url: '/upload/registration/ticket', policy: 'public', source: 'backend/src/modules/upload/upload.controller.ts:163' },
  { method: 'POST', path: '/upload/signature', url: '/upload/signature', policy: ['rider'], source: 'backend/src/modules/upload/upload.controller.ts:228' },
];
