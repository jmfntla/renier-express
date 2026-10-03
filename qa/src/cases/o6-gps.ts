/**
 * Objective 6 - real-time GPS rider tracking at Out for Delivery.
 *
 * The objective is as much about when tracking is OFF as when it is on, so the
 * gates are asserted at the API rather than by looking at a map. A client that
 * simply does not draw the marker is not a gate.
 *
 * There are two gates, and both matter:
 *
 *   read   GET /bookings/:id/tracking answers `available: false` with a null
 *          location unless the order is out_for_delivery on a confirmed batch
 *          with an assigned rider.
 *   write  POST /gps/location refuses to record anything unless that rider
 *          currently has an out_for_delivery order. A rider's position is not
 *          collected outside a live delivery at all, which is the stronger
 *          privacy property and the one worth proving.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { listAll } from '../core/paging.ts';

interface Tracking {
  available?: boolean;
  status?: string;
  rider?: unknown;
  location?: { latitude?: number; longitude?: number; recordedAt?: string } | null;
}

const PRE_DELIVERY = ['confirmed', 'batched', 'assigned', 'out_for_pickup', 'picked_up', 'in_transit'];
const TERMINAL = ['delivered', 'cancelled', 'returned_to_sender', 'failed_attempt'];

// ---------------------------------------------------------------------------
// RX-O6-TC-01  The read gate, before the delivery leg
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-01',
  objective: 6,
  title: 'No rider position is served before the order is out for delivery',
  expects:
    'For every order at a pre-delivery status, the tracking endpoint reports ' +
    'available: false and carries no location. Checked at the API, not by ' +
    'whether a map happens to draw a marker.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);

    const sample = PRE_DELIVERY.map((status) =>
      listed.rows.find((row) => row.currentStatus === status),
    ).filter((row): row is Record<string, unknown> => Boolean(row));

    if (sample.length === 0) needs('no orders sit at a pre-delivery status; run `npm run seed` first');
    log(`covering ${sample.map((row) => String(row.currentStatus)).join(', ')}`);

    const checks: Check[] = [];
    for (const order of sample) {
      const response = await api.request('GET', `/bookings/${order.id}/tracking`, {
        token: adminToken,
      });
      const body = (response.body ?? {}) as Tracking;
      const status = String(order.currentStatus);

      checks.push(
        check(`${status}: tracking reports unavailable`, body.available === false, {
          expected: 'available: false',
          actual: `available: ${String(body.available)}`,
        }),
        check(`${status}: no location is disclosed`, body.location == null, {
          expected: 'location: null',
          actual: JSON.stringify(body.location),
        }),
        check(`${status}: no rider identity is disclosed`, body.rider == null, {
          expected: 'rider: null',
          actual: JSON.stringify(body.rider)?.slice(0, 120),
        }),
      );
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-05  The read gate, after the delivery leg
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-05',
  objective: 6,
  title: 'Tracking stops once the order reaches a terminal status',
  expects:
    'A delivered, cancelled, returned or failed order discloses no rider ' +
    'position. The objective says tracking runs until the delivery completes; ' +
    'this is the "until" half.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);

    const sample = TERMINAL.map((status) =>
      listed.rows.find((row) => row.currentStatus === status),
    ).filter((row): row is Record<string, unknown> => Boolean(row));

    if (sample.length === 0) needs('no orders sit at a terminal status to check against');
    log(`covering ${sample.map((row) => String(row.currentStatus)).join(', ')}`);

    const checks: Check[] = [];
    for (const order of sample) {
      const response = await api.request('GET', `/bookings/${order.id}/tracking`, {
        token: adminToken,
      });
      const body = (response.body ?? {}) as Tracking;
      const status = String(order.currentStatus);

      checks.push(
        check(`${status}: tracking reports unavailable`, body.available === false, {
          expected: 'available: false',
          actual: `available: ${String(body.available)}`,
        }),
        check(`${status}: no location is disclosed`, body.location == null, {
          expected: 'location: null',
          actual: JSON.stringify(body.location),
        }),
      );
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-06  Who may look
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-06',
  objective: 6,
  title: 'A rider’s position is not readable by an unrelated or anonymous caller',
  expects:
    'The tracking view of an order is refused to anyone who is not party to it, ' +
    'and the admin fleet view is refused to members and riders.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const riderToken = await api.tokenFor('rider', config.accounts.rider);

    const me = await api.request('GET', '/me', { token: memberToken });
    const myId = (me.body as { id?: string } | null)?.id;

    const listed = await listAll(api, '/admin/bookings', adminToken);
    const foreign = listed.rows.find(
      (row) => typeof row.senderId === 'string' && row.senderId !== myId,
    );

    const checks: Check[] = [];

    if (foreign) {
      const asOtherMember = await api.request('GET', `/bookings/${foreign.id}/tracking`, {
        token: memberToken,
      });
      checks.push(
        check(
          'a member cannot track an order belonging to someone else',
          [403, 404].includes(asOtherMember.status),
          { expected: '403 or 404', actual: String(asOtherMember.status) },
        ),
      );
    }

    const anonymous = await api.request('GET', `/bookings/${foreign?.id ?? listed.rows[0]?.id}/tracking`);
    checks.push(
      check('an anonymous caller is refused the tracking view', anonymous.status === 401, {
        expected: '401',
        actual: String(anonymous.status),
      }),
    );

    // The fleet view takes an arbitrary rider id, so it must stay admin-only.
    const riderId = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890';
    for (const [label, token] of [['member', memberToken], ['rider', riderToken]] as const) {
      const response = await api.request('GET', `/gps/rider/${riderId}/latest`, { token });
      checks.push(
        check(`a ${label} cannot read the admin fleet view`, response.status === 403, {
          expected: '403',
          actual: String(response.status),
        }),
      );
    }

    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-10  The write gate
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-10',
  objective: 6,
  title: 'A rider with no active delivery cannot record a position at all',
  expects:
    'POST /gps/location is refused unless that rider currently has an order out ' +
    'for delivery. Position is not merely hidden outside a live delivery - it is ' +
    'never collected.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const riderToken = await api.tokenFor('rider', config.accounts.rider);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    const liveCount = listed.rows.filter((row) => row.currentStatus === 'out_for_delivery').length;

    const response = await api.request('POST', '/gps/location', {
      token: riderToken,
      body: { lat: 14.7946, lng: 120.8799, accuracy: 8 },
    });

    log(`${liveCount} order(s) are currently out for delivery`);

    // With a delivery live, recording must succeed; with none, it must be
    // refused. Both directions are the same gate, so assert whichever the
    // environment currently supports rather than forcing a state change.
    if (liveCount > 0) {
      return [
        check(
          'a rider on an active delivery may record a position',
          response.ok,
          { expected: '2xx while out_for_delivery', actual: `${response.status} ${response.text.slice(0, 140)}` },
        ),
      ];
    }

    return [
      check('a rider with no active delivery is refused', response.status === 400, {
        expected: '400 Bad Request',
        actual: `${response.status} ${response.text.slice(0, 140)}`,
      }),
      check(
        'the refusal explains the rule',
        /out for delivery/i.test(response.text),
        { expected: 'a message naming the out-for-delivery condition', actual: response.text.slice(0, 160) },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-02  End to end: a recorded fix reaches the recipient
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-02',
  objective: 6,
  title: 'A position recorded by the rider appears on the recipient’s tracking view',
  expects:
    'With an order out for delivery, a fix posted by the assigned rider is ' +
    'visible to the order’s owner within seconds, carrying that rider’s ' +
    'identity and a fresh position. This is the objective’s core claim, end to ' +
    'end.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const riderToken = await api.tokenFor('rider', config.accounts.rider);

    const me = await api.request('GET', '/me', { token: memberToken });
    const myId = (me.body as { id?: string } | null)?.id;

    const riderMe = await api.request('GET', '/me', { token: riderToken });
    const riderName = (riderMe.body as { fullName?: string } | null)?.fullName;

    const listed = await listAll(api, '/admin/bookings', adminToken);
    const live = listed.rows.find(
      (row) => row.currentStatus === 'out_for_delivery' && row.senderId === myId,
    );
    if (!live) {
      needs(
        'no order owned by the test member is out for delivery; run `npm run seed` ' +
          'to put one there, then re-run',
      );
    }

    // A distinctive fix, so a value read back that matches cannot be a coincidence.
    const lat = 14.7946 + Math.random() * 0.01;
    const lng = 120.8799 + Math.random() * 0.01;

    const recorded = await api.request('POST', '/gps/location', {
      token: riderToken,
      body: { lat, lng, accuracy: 5, heading: 90, speed: 8 },
    });
    // The server decides the timestamp a fix is filed under, so take it from
    // the response rather than assuming it is the moment we sent the request.
    const postedAt = Date.parse(
      (recorded.body as { recordedAt?: string } | null)?.recordedAt ?? '',
    );

    const near = (a: number | undefined, b: number) =>
      typeof a === 'number' && Math.abs(a - b) < 0.0001;

    /**
     * This account is shared, and a real handset signed in as the same rider
     * may be posting genuine fixes every few seconds. So "the last fix stored
     * is mine" is not a property the system owes anyone, and asserting it made
     * this case fail whenever someone had a phone in their hand.
     *
     * What the objective actually claims is that a fix the rider records
     * reaches the recipient promptly. That is satisfied by reading back either
     * the exact position posted, or a position filed no earlier than it - a
     * newer fix from the real device is the same pipeline working, observed
     * one tick later.
     */
    let body = {} as Tracking;
    let settled = false;
    for (let attempt = 0; attempt < 6 && !settled; attempt += 1) {
      await new Promise((resolve) => setTimeout(resolve, attempt === 0 ? 1500 : 1000));

      const tracking = await api.request('GET', `/bookings/${live.id}/tracking`, {
        token: memberToken,
      });
      body = (tracking.body ?? {}) as Tracking;
      const seen = body.location;
      const seenAt = Date.parse(seen?.recordedAt ?? '');

      settled =
        (near(seen?.latitude, lat) && near(seen?.longitude, lng)) ||
        (Number.isFinite(seenAt) && Number.isFinite(postedAt) && seenAt >= postedAt);
    }

    const position = body.location;
    const positionAt = Date.parse(position?.recordedAt ?? '');
    const isMine = near(position?.latitude, lat) && near(position?.longitude, lng);

    log(
      `posted ${lat.toFixed(6)}, ${lng.toFixed(6)} at ${new Date(postedAt).toISOString()}; ` +
        `read back ${JSON.stringify(position)}` +
        (isMine ? '' : ' (a newer fix from another client superseded it)'),
    );

    // Generous, because it covers the poll above and a rider app posting on its
    // own cadence - but far tighter than the eight-hour skew that used to let a
    // stale fix pass as the live one.
    const FRESH_MS = 5 * 60 * 1000;

    return [
      check('the rider can record a fix during the delivery leg', recorded.ok, {
        expected: '2xx',
        actual: `${recorded.status} ${recorded.text.slice(0, 140)}`,
      }),
      check('the owner’s tracking view reports available', body.available === true, {
        expected: 'available: true',
        actual: `available: ${String(body.available)} (status ${String(body.status)})`,
      }),
      check('the rider’s identity is disclosed to the recipient', body.rider != null, {
        expected: 'a rider object',
        actual: JSON.stringify(body.rider)?.slice(0, 80) ?? 'null',
      }),
      check(
        'the position served belongs to the rider assigned to this order',
        typeof riderName === 'string' &&
          (body.rider as { fullName?: string } | null)?.fullName === riderName,
        {
          expected: `the assigned rider, ${String(riderName)}`,
          actual: String((body.rider as { fullName?: string } | null)?.fullName),
        },
      ),
      check(
        'the fix the rider posted reaches the recipient',
        settled,
        {
          expected: `${lat.toFixed(6)}, ${lng.toFixed(6)} or a fix filed no earlier`,
          actual: `${position?.latitude}, ${position?.longitude} at ${String(position?.recordedAt)}`,
        },
      ),
      check(
        'the position served is a live one, not a stale fix',
        Number.isFinite(positionAt) && Math.abs(Date.now() - positionAt) < FRESH_MS,
        {
          expected: `recorded within ${FRESH_MS / 60000} minutes of now`,
          actual: String(position?.recordedAt),
        },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-03  The admin fleet view
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O6-TC-03',
  objective: 6,
  title: 'An admin can read the assigned rider’s latest position',
  expects:
    'The fleet view returns the most recent fix for a rider who has one. Note ' +
    'this endpoint applies no out-for-delivery gate of its own: it serves the ' +
    'last stored fix regardless of whether a delivery is live, until retention ' +
    'prunes it. That is a deliberate difference from the recipient view and is ' +
    'recorded here so the paper describes it accurately.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const riders = await api.request('GET', '/admin/riders', { token: adminToken });
    const rows = Array.isArray(riders.body)
      ? (riders.body as Array<Record<string, unknown>>)
      : ((riders.body as { items?: Array<Record<string, unknown>> } | null)?.items ?? []);
    if (rows.length === 0) needs('no rider profiles exist on this environment');

    const checks: Check[] = [];
    let found = 0;

    for (const rider of rows) {
      const response = await api.request('GET', `/gps/rider/${rider.id}/latest`, {
        token: adminToken,
      });
      checks.push(
        check(`fleet view answers for rider ${String(rider.email ?? rider.id)}`, response.status === 200, {
          expected: '200',
          actual: String(response.status),
        }),
      );
      if (response.body) found += 1;
    }

    log(`${found} of ${rows.length} riders have a stored fix`);
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O6-TC-12  Delivery activity is independent of the batch date
// ---------------------------------------------------------------------------

interface GpsDelivery {
  orderId: string;
  batchId?: string;
  stopType: string;
  status: string;
  isCompleted: boolean;
}

// Scheduling dates do not end a delivery; its open stop and order status do.
function isOpenOutForDeliveryStop(stop: GpsDelivery): boolean {
  return stop.stopType === 'delivery' && !stop.isCompleted && stop.status === 'out_for_delivery';
}

defineCase({
  id: 'RX-O6-TC-12',
  objective: 6,
  title: 'GPS records for a confirmed out-for-delivery batch dated another day',
  expects:
    'The assigned rider can record a position while a confirmed batch from ' +
    'any date has an open delivery stop whose order is out_for_delivery. ' +
    'The fixture must have no active delivery dated today, so success proves ' +
    'the old date gate is gone. Pickup remains untracked.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const riderToken = await api.tokenFor('rider', config.accounts.rider);
    const today = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);

    const profile = await api.request('GET', '/rider/profile', { token: riderToken });
    const history = await api.request('GET', '/rider/deliveries', { token: riderToken });
    const batches = await api.request('GET', '/admin/batches', { token: adminToken });
    const checks = [
      check('the test rider profile is readable', profile.ok, { actual: String(profile.status) }),
      check('the rider delivery history is readable', history.ok, { actual: String(history.status) }),
      check('batch confirmation and assignment are readable', batches.ok, { actual: String(batches.status) }),
    ];
    if (checks.some((result) => !result.pass)) return checks;

    const riderId = (profile.body as { id: string }).id;
    const batchRows = batches.body as Array<{
      id: string;
      batchDate: string;
      isConfirmed: boolean;
      assignedRiderId?: string;
    }>;
    const confirmedBatches = new Map(
      batchRows
        .filter((batch) => batch.isConfirmed && batch.assignedRiderId === riderId)
        .map((batch) => [batch.id, batch]),
    );
    const deliveries = (history.body as { deliveries: GpsDelivery[] }).deliveries;
    const active = deliveries.filter(
      (stop) => isOpenOutForDeliveryStop(stop) && confirmedBatches.has(stop.batchId ?? ''),
    );
    const sameDay = active.filter(
      (stop) => confirmedBatches.get(stop.batchId!)!.batchDate.slice(0, 10) === today,
    );
    if (sameDay.length > 0) {
      needs('the test rider has an active delivery dated today; use a rider whose only active deliveries are on other dates to isolate the date gate');
    }
    const late = active[0];
    if (!late) needs('the test rider needs a confirmed batch dated another day with an open out_for_delivery stop');

    log(`rider ${riderId}, order ${late.orderId}, batch dated ${confirmedBatches.get(late.batchId!)!.batchDate}`);
    const lat = 14.7946 + Math.random() * 0.01;
    const lng = 120.8799 + Math.random() * 0.01;
    const recorded = await api.request('POST', '/gps/location', {
      token: riderToken,
      body: { lat, lng, accuracy: 8, recordedAt: new Date().toISOString() },
    });
    checks.push(
      check('the rider records a fix with only an other-day active delivery', recorded.ok, {
        expected: '2xx',
        actual: `${recorded.status} ${recorded.text.slice(0, 140)}`,
      }),
    );
    if (!recorded.ok) return checks;
    checks.push(
      check('the fix belongs to the assigned rider', (recorded.body as { riderId?: string }).riderId === riderId, {
        expected: riderId,
        actual: String((recorded.body as { riderId?: string }).riderId),
      }),
    );

    const tracking = await api.request('GET', `/bookings/${late.orderId}/tracking`, { token: adminToken });
    const body = (tracking.body ?? {}) as Tracking;
    checks.push(
      check('the other-day booking remains trackable', tracking.ok && body.available === true, {
        expected: '200, available: true',
        actual: `${tracking.status}, available: ${String(body.available)}`,
      }),
      check('the booking tracking view carries the newly recorded fix',
        Math.abs((body.location?.latitude ?? NaN) - lat) < 0.000001 &&
        Math.abs((body.location?.longitude ?? NaN) - lng) < 0.000001, {
          expected: `${lat}, ${lng}`,
          actual: JSON.stringify(body.location),
        }),
    );
    return checks;
  },
});
