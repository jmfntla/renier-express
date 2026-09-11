/**
 * Objective 5 - event-driven status tracking and multi-channel notification.
 *
 * Three channels are claimed: in-app, push, and SMS. This file covers what the
 * API can prove on its own - that status transitions are governed, that an
 * event produces an in-app notification, and that it reaches the right person.
 *
 * The other two channels cannot be proven from here and are not pretended to
 * be:
 *
 *   push  needs a real handset. `qa/device/push-check.mjs` drives it over ADB.
 *   SMS   has no server-side implementation at all. RX-O5-TC-09 records that
 *         as a documented gap rather than quietly passing or quietly vanishing.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { listAll } from '../core/paging.ts';

/** The legal transition table, mirrored from common/constants/status-transitions.ts. */
const TRANSITIONS: Record<string, string[]> = {
  order_placed: ['confirmed', 'cancelled'],
  confirmed: ['batched', 'cancelled'],
  batched: ['assigned', 'cancelled'],
  assigned: ['out_for_pickup', 'out_for_delivery', 'cancelled'],
  out_for_pickup: ['picked_up', 'cancelled'],
  picked_up: ['in_transit', 'arrived_at_hub'],
  in_transit: ['arrived_at_hub', 'out_for_delivery', 'failed_attempt'],
  arrived_at_hub: ['batched', 'out_for_delivery'],
  out_for_delivery: ['delivered', 'failed_attempt', 'returned_to_sender'],
  delivered: [],
  failed_attempt: ['rescheduled', 'returned_to_sender'],
  rescheduled: ['confirmed', 'batched'],
  returned_to_sender: [],
  cancelled: [],
};

const ALL_STATUSES = Object.keys(TRANSITIONS);

function notifications(body: unknown): Array<Record<string, unknown>> {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return [];
}

// ---------------------------------------------------------------------------
// RX-O5-TC-01  Illegal transitions are refused
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O5-TC-01',
  objective: 5,
  title: 'Illegal status transitions are rejected for the order’s current status',
  expects:
    'For an order at a known status, every transition the table does not permit ' +
    'is refused. Read-only: a refused transition changes nothing, which is what ' +
    'makes the whole illegal half of the matrix safe to run against live data.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);

    // One order per distinct current status, so the matrix covers as much of
    // the lifecycle as the environment actually contains.
    const byStatus = new Map<string, string>();
    for (const row of listed.rows) {
      const status = String(row.currentStatus);
      if (TRANSITIONS[status] && !byStatus.has(status)) byStatus.set(status, String(row.id));
    }
    if (byStatus.size === 0) needs('no orders exist to exercise the transition table');

    log(`covering ${byStatus.size} of ${ALL_STATUSES.length} statuses: ${[...byStatus.keys()].join(', ')}`);

    const checks: Check[] = [];
    for (const [status, orderId] of byStatus) {
      const allowed = TRANSITIONS[status] ?? [];
      for (const target of ALL_STATUSES) {
        if (allowed.includes(target) || target === status) continue;

        const response = await api.request('PATCH', `/orders/${orderId}/status`, {
          token: adminToken,
          body: { toStatus: target },
        });
        checks.push(
          check(`${status} → ${target} is refused`, response.status >= 400 && response.status < 500, {
            expected: '4xx',
            actual: String(response.status),
          }),
        );
      }
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O5-TC-03  An event produces an in-app notification for the right person
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O5-TC-03',
  objective: 5,
  title: 'A status change creates an in-app notification for the order’s owner',
  expects:
    'Moving an order to out_for_delivery produces a notification on the owning ' +
    'member’s list, naming that order, within a few seconds.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);

    const me = await api.request('GET', '/me', { token: memberToken });
    const myId = (me.body as { id?: string } | null)?.id;

    const listed = await listAll(api, '/admin/bookings', adminToken);
    const target = listed.rows.find(
      (row) => row.currentStatus === 'assigned' && row.senderId === myId,
    );
    if (!target) {
      needs('no order owned by the test member sits at `assigned`; run `npm run seed` first');
    }

    const reference = String(target.referenceCode ?? '');
    const before = notifications(
      (await api.request('GET', '/notifications?limit=20', { token: memberToken })).body,
    );

    const moved = await api.request('PATCH', `/orders/${target.id}/status`, {
      token: adminToken,
      body: { toStatus: 'out_for_delivery' },
    });
    if (!moved.ok) {
      return [
        check('the status change is accepted', false, {
          expected: '2xx',
          actual: `${moved.status} ${moved.text.slice(0, 160)}`,
        }),
      ];
    }

    // Notification creation is in the same request path, but give the write a
    // moment rather than racing it.
    await new Promise((resolve) => setTimeout(resolve, 2000));

    const after = notifications(
      (await api.request('GET', '/notifications?limit=20', { token: memberToken })).body,
    );
    const fresh = after.filter(
      (item) => !before.some((older) => older.id === item.id),
    );
    const matching = fresh.find((item) =>
      `${item.title ?? ''} ${item.body ?? ''}`.includes(reference),
    );

    log(`${fresh.length} new notification(s); looking for ${reference}`);

    return [
      check('a new notification appeared', fresh.length > 0, {
        expected: 'at least one',
        actual: String(fresh.length),
      }),
      check(`a notification names the order ${reference}`, Boolean(matching), {
        expected: `a notification mentioning ${reference}`,
        actual: fresh.map((item) => String(item.title)).join(', ') || 'none',
      }),
      check(
        'the notification describes the delivery leg',
        Boolean(matching) && /out for delivery/i.test(String(matching?.title ?? matching?.body ?? '')),
        {
          expected: 'a title or body naming the new status',
          actual: `${String(matching?.title)} / ${String(matching?.body).slice(0, 80)}`,
        },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O5-TC-04  The in-app channel behaves
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O5-TC-04',
  objective: 5,
  title: 'In-app notifications can be listed and marked read',
  expects:
    'The member’s list returns notifications with a title, body and read state, ' +
    'and marking one read sticks.',
  mutates: true,
  async run({ api, config }) {
    const memberToken = await api.tokenFor('member', config.accounts.member);

    const listed = await api.request('GET', '/notifications?limit=20', { token: memberToken });
    const rows = notifications(listed.body);
    if (rows.length === 0) needs('the member has no notifications to act on');

    const unread = rows.find((row) => row.isRead === false || row.read === false);
    const checks: Check[] = [
      check('the notification list answers', listed.ok, {
        expected: '200',
        actual: String(listed.status),
      }),
      check('entries carry a title and a body', rows.every((row) => row.title && row.body), {
        expected: 'title and body on every entry',
        actual: `${rows.filter((row) => !row.title || !row.body).length} incomplete`,
      }),
    ];

    if (!unread) return checks;

    const marked = await api.request('PATCH', `/notifications/${unread.id}/read`, {
      token: memberToken,
      body: {},
    });
    const after = notifications(
      (await api.request('GET', '/notifications?limit=20', { token: memberToken })).body,
    ).find((row) => row.id === unread.id);

    checks.push(
      check('marking a notification read is accepted', marked.ok, {
        expected: '2xx',
        actual: String(marked.status),
      }),
      check('it stays read on re-read', after?.isRead === true || after?.read === true, {
        expected: 'read',
        actual: JSON.stringify({ isRead: after?.isRead, read: after?.read }),
      }),
    );
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O5-TC-09  The SMS channel
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O5-TC-09',
  objective: 5,
  title: 'SMS notification channel',
  expects:
    'Objective 5 claims in-app, push AND SMS. There is no server-side SMS ' +
    'implementation in the codebase - no provider, no transport, no send path. ' +
    'The only SMS in the product is a launcher that opens the handset’s ' +
    'messaging app for a person to type a message by hand.',
  async run() {
    needs(
      'not implemented: no SMS transport exists server-side. Either build the ' +
        'channel or restate objective 5 as in-app plus push, with SMS under ' +
        'future work. This case must never be recorded as a pass.',
    );
  },
});

// ---------------------------------------------------------------------------
// RX-O5-TC-05  Push, as far as the API can see it
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O5-TC-05',
  objective: 5,
  title: 'A device token is registered for the member',
  expects:
    'Push cannot be delivered to a member with no registered device token. This ' +
    'asserts the registration half only - whether a push actually lands is a ' +
    'device question, answered by qa/device/push-check.mjs.',
  mutates: true,
  async run({ api, config, log }) {
    const memberToken = await api.tokenFor('member', config.accounts.member);

    // There is no read endpoint for device tokens, so registration is proven by
    // performing it: a rejected registration is the failure worth catching.
    const registered = await api.request('POST', '/notifications/device-token', {
      token: memberToken,
      body: { token: `qa-probe-${Date.now().toString(36)}`, platform: 'android' },
    });
    log('registered a probe token; the real one comes from the app on login');

    return [
      check('the device-token endpoint accepts a registration', registered.ok, {
        expected: '2xx',
        actual: `${registered.status} ${registered.text.slice(0, 160)}`,
      }),
    ];
  },
});
