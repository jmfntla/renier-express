/**
 * Objective 8 - Prophet demand forecasting and capacity-aware date selection.
 *
 * Two separable claims, and they fail independently:
 *
 *   a) the booking calendar gates dates against a real capacity figure
 *   b) that figure comes from a trained time-series model
 *
 * (a) can be true while (b) is false - the endpoint reports its own `source`,
 * and `rule_based` means the fallback answered, not Prophet. The cases below
 * assert both, separately, so a run cannot report the objective as met on the
 * strength of a fallback that would have answered identically with no model at
 * all.
 *
 * The accuracy figure itself (MAPE on a held-out split) is the Python layer's
 * job, not the API's.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { listAll } from '../core/paging.ts';

interface CapacityResponse {
  date?: string;
  remainingCapacity?: number;
  totalCapacity?: number;
  usedCapacity?: number;
  source?: string;
  forecastedDemand?: number;
}

/**
 * The two answers `/ai/capacity/:date` can give for `source`, from
 * AiService.getEffectiveDailyCapacity:
 *
 *   prophet     the stored forecast covers the date, and the cutoff is derived
 *               from it - `ceil(upper * buffer)`, floored at the minimum and
 *               capped at the admin's static limit.
 *   rule_based  the model is off, the forecast does not cover the date, or the
 *               lookup threw. The cutoff is the static limit unchanged.
 *
 * Both are legitimate answers, and which one a given date gets is not the
 * calendar's choice: the forecast runs 14 days forward from the END OF THE
 * TRAINING DATA, not from today, so the nearest bookable dates can sit outside
 * the model's window and fall back while later ones are forecast-driven.
 */
const CAPACITY_SOURCES = ['prophet', 'rule_based'] as const;

function addDays(days: number): string {
  return new Date(Date.now() + (8 * 60 + days * 24 * 60) * 60 * 1000).toISOString().slice(0, 10);
}

// ---------------------------------------------------------------------------
// RX-O8-TC-06  The capacity figure the booking calendar reads
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O8-TC-06',
  objective: 8,
  title: 'Capacity is reported consistently for every date the calendar offers',
  expects:
    'Across the booking horizon, every date returns used + remaining = total, ' +
    'no negative remainder, and a total that is usable and within the configured ' +
    'daily limit. Capacity is forecast-derived now, so the total is no longer a ' +
    'fixed number: each date is checked against what its own reported source is ' +
    'defined to produce, and the horizon as a whole has to be gated by the model ' +
    'rather than entirely by the static fallback.',
  async run({ api, config, log }) {
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const settings = await api.request('GET', '/settings', { token: adminToken });
    const configured = (settings.body as { dailyCapacity?: number } | null)?.dailyCapacity;

    const checks: Check[] = [];
    const sourcesSeen: string[] = [];

    for (let offset = 1; offset <= 14; offset += 1) {
      const date = addDays(offset);
      const response = await api.request('GET', `/ai/capacity/${date}`, { token: memberToken });

      if (!response.ok) {
        checks.push(
          check(`capacity for ${date} is available`, false, {
            expected: '200',
            actual: `${response.status} ${response.text.slice(0, 120)}`,
          }),
        );
        continue;
      }

      const body = response.body as CapacityResponse;
      const used = body.usedCapacity ?? 0;
      const remaining = body.remainingCapacity ?? 0;
      const total = body.totalCapacity ?? 0;
      const source = String(body.source);
      sourcesSeen.push(source);

      checks.push(
        check(`${date}: used + remaining = total`, used + remaining === total, {
          expected: `${total}`,
          actual: `${used} + ${remaining} = ${used + remaining}`,
        }),
        check(`${date}: remaining is not negative`, remaining >= 0, {
          expected: '>= 0',
          actual: String(remaining),
        }),
      );

      // The total is no longer the static limit - it is whatever the forecast
      // allows for that date - so the assertion is on the range the figure has
      // to sit in rather than on a number. A gate at zero would close the
      // calendar; a gate above the fleet limit would promise capacity the fleet
      // does not have.
      if (typeof configured === 'number') {
        checks.push(
          check(
            `${date}: total is a usable figure within the configured ceiling`,
            total > 0 && total <= configured,
            {
              expected: `0 < total <= ${configured}`,
              actual: `${total}`,
            },
          ),
        );
      }

      // And the figure has to agree with the story the endpoint tells about
      // where it came from. Each branch is checked against what that branch is
      // defined to produce, which is what keeps the range check above from
      // being satisfied by any number at all.
      if (source === 'prophet') {
        checks.push(
          check(
            `${date}: the prophet figure carries the demand it was derived from`,
            typeof body.forecastedDemand === 'number' && body.forecastedDemand >= 0,
            {
              expected: 'a forecastedDemand figure alongside source: prophet',
              actual: `forecastedDemand: ${String(body.forecastedDemand)}`,
            },
          ),
        );
      } else if (source === 'rule_based') {
        // The fallback has exactly one answer: the static limit, untouched.
        checks.push(
          check(
            `${date}: the fallback reports the configured limit unchanged`,
            typeof configured !== 'number' || total === configured,
            {
              expected: `${configured} (source: rule_based)`,
              actual: `${total}`,
            },
          ),
        );
      } else {
        checks.push(
          check(`${date}: names where the figure came from`, false, {
            expected: CAPACITY_SOURCES.join(' or '),
            actual: source,
          }),
        );
      }
    }

    const forecastDriven = sourcesSeen.filter((source) => source === 'prophet').length;
    log(
      `${forecastDriven} of ${sourcesSeen.length} dates are forecast-driven` +
        `, ${sourcesSeen.length - forecastDriven} on the static fallback`,
    );

    // Per-date, a `rule_based` answer is legitimate. Across the whole horizon it
    // is not: if no date the calendar offers is forecast-driven, the capacity
    // gate is the same static number it was before any model existed, and
    // objective 8's claim is being met by the fallback. RX-O8-TC-09 proves the
    // model is trained and serving; this proves it reaches the calendar.
    checks.push(
      check('at least one bookable date is gated by the model, not the fallback', forecastDriven > 0, {
        expected: 'one or more dates with source: prophet',
        actual: `${forecastDriven} of ${sourcesSeen.length} dates`,
      }),
    );

    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O8-TC-06b  The figure reflects real bookings
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O8-TC-06b',
  objective: 8,
  title: 'Used capacity reflects the bookings actually on that date',
  expects:
    'The used figure for a seeded date equals the number of live orders scheduled ' +
    'for it. A capacity gate computed from nothing gates nothing.',
  async run({ api, config }) {
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);
    const rows = listed.rows;

    // Group live orders by their delivery date.
    const live = rows.filter((row) => String(row.currentStatus) !== 'cancelled');
    const byDate = new Map<string, number>();
    for (const row of live) {
      const raw = row.preferredDeliveryDate;
      if (typeof raw !== 'string') continue;
      const date = raw.slice(0, 10);
      byDate.set(date, (byDate.get(date) ?? 0) + 1);
    }

    const busiest = [...byDate.entries()].sort((a, b) => b[1] - a[1])[0];
    if (!busiest) needs('no live bookings exist on any date; run `npm run seed` first');

    const [date, expected] = busiest;
    const response = await api.request('GET', `/ai/capacity/${date}`, { token: memberToken });
    const used = (response.body as CapacityResponse).usedCapacity ?? 0;

    return [
      check(
        `${date}: reported used capacity matches the live orders on that date`,
        used === expected,
        { expected: `${expected} orders`, actual: `${used} reported` },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O8-TC-09  Is the model actually answering?
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O8-TC-09',
  objective: 8,
  title: 'The Prophet model is trained and serving forecasts',
  expects:
    'GET /admin/ai/status reports the Prophet artifact as available, and ' +
    'GET /ai/forecast returns a usable forecast. A `rule_based` or `unavailable ' +
    'source means the objective’s AI claim is not being met by the running system, ' +
    'however well the fallback behaves.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const status = await api.request('GET', '/admin/ai/status', { token: adminToken });
    const prophet = (status.body as { prophet?: Record<string, unknown> } | null)?.prophet ?? {};
    const forecast = await api.request('GET', '/ai/forecast', { token: adminToken });
    const forecastBody = (forecast.body ?? {}) as Record<string, unknown>;

    return [
      check('the AI status endpoint answers', status.ok, {
        expected: '200',
        actual: String(status.status),
      }),
      check('a Prophet model artifact is present', prophet.model_available === true, {
        expected: 'model_available: true',
        actual: `model_available: ${String(prophet.model_available)}, phase: ${String(prophet.phase)}`,
      }),
      check('the forecast endpoint reports itself available', forecastBody.available === true, {
        expected: 'available: true',
        actual: `available: ${String(forecastBody.available)}, phase: ${String(forecastBody.phase)}`,
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O8-TC-11  Is there anything to train on?
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O8-TC-11',
  objective: 8,
  title: 'The training corpus holds the bundled historical dataset',
  expects:
    'The repository ships a year of operations - 6,806 deliveries across a ' +
    '365-day calendar - which AiTrainingSeederService loads on first boot. A ' +
    'corpus far smaller than that means the dataset never landed, and every ' +
    'accuracy figure the objective reports would be computed from a handful of ' +
    'days of live traffic instead.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const status = await api.request('GET', '/admin/ai/status', { token: adminToken });
    const body = (status.body ?? {}) as Record<string, unknown>;

    const rows = Number(body.trainingDataCount ?? 0);
    const days = Number(body.daysCollected ?? 0);

    log(`training rows: ${rows}, days collected: ${days}`);

    // The bundled dataset is 6,806 rows over 365 days. Anything in the low
    // thousands would still be a real corpus; a few dozen rows is not.
    return [
      check('the training corpus is larger than a few days of live traffic', rows >= 1000, {
        expected: '>= 1000 rows (bundled dataset is 6,806)',
        actual: `${rows} rows`,
      }),
      check('the calendar spans more than a couple of weeks', days >= 60, {
        expected: '>= 60 days (bundled calendar is 365)',
        actual: `${days} days`,
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O8-TC-07  The daily cap is enforced server-side
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O8-TC-07',
  objective: 8,
  title: 'The daily capacity cap holds under concurrent booking',
  expects:
    'With capacity lowered to exactly the orders already on a date, further ' +
    'bookings for that date are refused - including several fired at once. ' +
    'The cap must be enforced by the server, not by a greyed-out calendar cell.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);

    const settings = await api.request('GET', '/settings', { token: adminToken });
    const original = (settings.body as { dailyCapacity?: number } | null)?.dailyCapacity;
    if (typeof original !== 'number') needs('could not read the current daily capacity');

    const date = addDays(9);
    const before = await api.request('GET', `/ai/capacity/${date}`, { token: memberToken });
    const used = (before.body as CapacityResponse).usedCapacity ?? 0;

    // Leave room for exactly one booking, then ask for three at once.
    const limit = Math.max(1, used + 1);
    const checks: Check[] = [];

    try {
      const lowered = await api.request('PATCH', '/admin/settings/capacity', {
        token: adminToken,
        body: { limit },
      });
      checks.push(
        check('the capacity override is accepted', lowered.ok, {
          expected: '2xx',
          actual: `${lowered.status} ${lowered.text.slice(0, 160)}`,
        }),
      );
      if (!lowered.ok) return checks;

      log(`capacity for ${date} lowered to ${limit} (was ${original}), one slot free`);

      const booking = (index: number) => ({
        pickupAddress: 'Renier Express Hub, MacArthur Highway, Guiguinto, Bulacan',
        pickupLat: 14.7946,
        pickupLng: 120.8799,
        dropoffAddress: `Capacity Race Test ${index}, Malolos, Bulacan`,
        dropoffLat: 14.8433,
        dropoffLng: 120.8114,
        recipientName: 'Capacity Race Recipient',
        recipientContact: '09171000400',
        itemDescription: 'Capacity race condition probe parcel',
        timeWindowPreference: 'morning' as const,
        preferredPickupDate: `${date}T08:00:00.000Z`,
        preferredDeliveryDate: `${date}T17:00:00.000Z`,
      });

      const attempts = await Promise.all(
        [1, 2, 3].map((index) =>
          api.request('POST', '/bookings', { token: memberToken, body: booking(index) }),
        ),
      );

      const accepted = attempts.filter((attempt) => attempt.ok);
      const created = accepted
        .map((attempt) => (attempt.body as { id?: string } | null)?.id)
        .filter((id): id is string => Boolean(id));

      checks.push(
        check(
          'exactly one of three concurrent bookings is accepted for a date with one slot',
          accepted.length === 1,
          { expected: '1 accepted, 2 refused', actual: `${accepted.length} accepted` },
        ),
      );

      // Whatever got through has to go back, or the cap test leaves the date
      // permanently fuller than it found it.
      for (const id of created) {
        await api.request('PATCH', `/bookings/${id}/cancel`, {
          token: adminToken,
          body: { reason: 'QA capacity race probe' },
        });
      }
      log(`cancelled ${created.length} probe booking(s)`);
    } finally {
      const restored = await api.request('PATCH', '/admin/settings/capacity', {
        token: adminToken,
        body: { limit: original },
      });
      log(
        restored.ok
          ? `daily capacity restored to ${original}`
          : `WARNING: could not restore daily capacity to ${original} (${restored.status}) - set it by hand`,
      );
    }

    return checks;
  },
});
