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
 *   SMS   is a deep link the app offers, not a message the server sends. The
 *         rider taps "Message", their own SMS app opens on a prefilled body,
 *         and they send it by hand. The URI that hands it over is pinned in
 *         `mobile/test/sms_deep_link_test.dart`; RX-O5-TC-09 covers the half
 *         that is the API's to keep - that a contact number is there to dial.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { listAll } from '../core/paging.ts';
import type { TransitionTable } from '../../scripts/extract-transitions.d.mts';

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

/**
 * The legal transition table, read out of the backend source at run time by
 * `qa/scripts/extract-transitions.mjs` rather than copied into this file.
 *
 * A copy is what used to be here, and it went stale: `assigned -> batched` was
 * added as the undo edge for unconfirming a batch, the copy did not follow, and
 * RX-O5-TC-01 reported a defect against a system that was behaving correctly.
 * RX-O2-TC-12 reads the access policy out of the controllers for the same
 * reason.
 *
 * The case is not weakened by this. The table is a declaration; the case drives
 * the running API and proves the two agree, so a backend that accepts an edge
 * its own table forbids still fails. A table the suite cannot read is a failed
 * case rather than a quieter one, and the case checks that what it read still
 * forbids something before trusting it.
 */
defineCase({
  id: 'RX-O5-TC-01',
  objective: 5,
  title: 'Illegal status transitions are rejected for the order’s current status',
  expects:
    'For an order at a known status, every transition the backend’s own table ' +
    'does not permit is refused. The table is re-read from source on each run, ' +
    'so the case tracks the machine instead of a copy of it. Read-only: a ' +
    'refused transition changes nothing, which is what makes the whole illegal ' +
    'half of the matrix safe to run against live data.',
  async run({ api, config, log }) {
    let transitions: TransitionTable;
    try {
      const { transitionsInSource } = await import('../../scripts/extract-transitions.mjs');
      transitions = transitionsInSource();
    } catch (error) {
      return [
        check('the transition table can be read from the backend source', false, {
          expected: 'STATUS_TRANSITIONS, parsed from common/constants/status-transitions.ts',
          actual: String(error).slice(0, 200),
        }),
      ];
    }

    const allStatuses = Object.keys(transitions);
    const legalEdges = Object.values(transitions).reduce((sum, list) => sum + list.length, 0);
    const possibleEdges = allStatuses.length * (allStatuses.length - 1);

    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);

    // One order per distinct current status, so the matrix covers as much of
    // the lifecycle as the environment actually contains.
    const byStatus = new Map<string, string>();
    for (const row of listed.rows) {
      const status = String(row.currentStatus);
      if (transitions[status] && !byStatus.has(status)) byStatus.set(status, String(row.id));
    }
    if (byStatus.size === 0) needs('no orders exist to exercise the transition table');

    log(`covering ${byStatus.size} of ${allStatuses.length} statuses: ${[...byStatus.keys()].join(', ')}`);
    log(`table permits ${legalEdges} of ${possibleEdges} possible edges`);

    const checks: Check[] = [];

    // Everything below probes the edges the table refuses, so a table that
    // refused nothing would leave this case asserting nothing at all. Say so
    // out loud instead of trusting it: the machine is a lifecycle, and a
    // lifecycle that permits most of its own matrix has stopped being one.
    checks.push(
      check('the transition table still forbids most of the matrix', legalEdges * 2 < possibleEdges, {
        expected: `fewer than ${Math.floor(possibleEdges / 2)} legal edges of ${possibleEdges}`,
        actual: `${legalEdges}`,
      }),
    );

    for (const [status, orderId] of byStatus) {
      const allowed = transitions[status] ?? [];
      const illegal = allStatuses.filter(
        (target) => target !== status && !allowed.includes(target),
      );

      // A covered status with nothing to refuse contributes no assertion. That
      // can only mean the table opened up, and it should read as a failure.
      if (illegal.length === 0) {
        checks.push(
          check(`${status} has illegal transitions to refuse`, false, {
            expected: 'at least one target the table does not permit',
            actual: `permits all ${allowed.length} other statuses`,
          }),
        );
        continue;
      }

      for (const target of illegal) {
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
// RX-O5-TC-09  The SMS deep link's API-side input
// ---------------------------------------------------------------------------

/**
 * SMS in this product is a user-initiated compose, not a dispatch. The rider
 * taps "Message" on a stop and the handset's own messaging app opens on a
 * prefilled body addressed to the contact; a person presses send. No provider,
 * no server send path, and none is claimed.
 *
 * That split decides what each layer tests. The URI handed to the handset -
 * the `sms:` scheme, the number, and a body that survives percent-encoding
 * intact - is a Flutter concern and is pinned in
 * `mobile/test/sms_deep_link_test.dart`. An API suite cannot exercise a deep
 * link and should not pretend to.
 *
 * What the API does own is the input: the stop the rider opens has to carry a
 * contact number, or the Message button is not offered at all. That is the
 * contract asserted here, and it is the half that can actually regress
 * server-side.
 */
defineCase({
  id: 'RX-O5-TC-09',
  objective: 5,
  title: 'An order detail carries the contact number the SMS deep link needs',
  expects:
    'A booking detail exposes its pickup and delivery stops with a contact ' +
    'number, which is what the app’s SMS deep link addresses. The deep link ' +
    'itself is covered by mobile/test/sms_deep_link_test.dart - this case ' +
    'asserts only the API-side input it depends on.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (listed.rows.length === 0) needs('no orders exist to read a contact number from');

    type Stop = { contactNumber?: unknown; contactName?: unknown };
    let withNumber:
      | { reference: string; pickup?: Stop; delivery?: Stop }
      | undefined;

    // Not every order has to carry a contact; the button is hidden when it
    // does not. Find one that does, so the assertion is about shape, not luck.
    for (const row of listed.rows.slice(0, 25)) {
      const detail = await api.request('GET', `/bookings/${String(row.id)}`, {
        token: adminToken,
      });
      if (!detail.ok) continue;
      const body = detail.body as { pickupStop?: Stop; deliveryStop?: Stop };
      const anyNumber =
        typeof body.pickupStop?.contactNumber === 'string' ||
        typeof body.deliveryStop?.contactNumber === 'string';
      if (anyNumber) {
        withNumber = {
          reference: String(row.referenceCode ?? row.id),
          pickup: body.pickupStop,
          delivery: body.deliveryStop,
        };
        break;
      }
    }

    if (!withNumber) {
      needs('no order in the first page carries a stop contact number; run `npm run seed` first');
    }

    const number =
      (withNumber.delivery?.contactNumber as string | undefined) ??
      (withNumber.pickup?.contactNumber as string | undefined) ??
      '';

    return [
      check('a booking detail exposes its stops', Boolean(withNumber.pickup ?? withNumber.delivery), {
        expected: 'pickupStop and/or deliveryStop on the detail payload',
        actual: JSON.stringify({
          pickupStop: Boolean(withNumber.pickup),
          deliveryStop: Boolean(withNumber.delivery),
        }),
      }),
      check('a stop carries a contact number the rider can address', number.trim().length > 0, {
        expected: 'a non-empty contactNumber',
        actual: JSON.stringify({ order: withNumber.reference, contactNumber: number }),
      }),
      check(
        'the number contains dialable digits',
        /\d/.test(number) && number.replace(/\D/g, '').length >= 7,
        {
          expected: 'at least 7 digits once punctuation is stripped',
          actual: `${number} -> ${number.replace(/\D/g, '').length} digits`,
        },
      ),
    ];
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
