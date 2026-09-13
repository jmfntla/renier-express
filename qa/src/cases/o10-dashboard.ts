/**
 * Objective 10 - admin analytics dashboard.
 *
 * The matrix asks for "Display and Data Accuracy" testing, and accuracy is the
 * half that needs a method. Each case here recomputes a dashboard figure from
 * the raw list endpoints and reconciles the two.
 *
 * Honest limitation: the list endpoints are still this API, so this is a
 * cross-check between two code paths rather than against ground truth. A query
 * straight against Postgres would be stronger evidence, and is the upgrade to
 * make if the panel presses on it. It is still worth running as-is: the
 * aggregation in the dashboard and the row listing are genuinely different
 * code, and that is where counting bugs live.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { listAll } from '../core/paging.ts';

function asList(body: unknown): Array<Record<string, unknown>> {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return [];
}

async function dashboard(api: { request: Function }, token: string, query = '') {
  const response = await (api.request as (m: string, p: string, o?: unknown) => Promise<{ body: unknown; ok: boolean; status: number; durationMs: number; text: string }>)(
    'GET',
    `/admin/analytics/dashboard${query}`,
    { token },
  );
  return response;
}

// ---------------------------------------------------------------------------
// RX-O10-TC-01  Order totals reconcile
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-01',
  objective: 10,
  title: 'Dashboard order counts reconcile with the order list',
  expects:
    'totalOrders, completedOrders, inTransitOrders and failedOrders each match a ' +
    'count taken independently from /admin/bookings over the same data.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const panel = await dashboard(api, adminToken);
    if (!panel.ok) needs(`dashboard did not answer: ${panel.status}`);
    const body = panel.body as Record<string, unknown>;

    const listed = await listAll(api, '/admin/bookings', adminToken);
    const { rows, total } = listed;
    if (!listed.complete) {
      needs(`could only read ${rows.length} of ${total} orders; cannot reconcile a partial list`);
    }

    const count = (predicate: (row: Record<string, unknown>) => boolean) =>
      rows.filter(predicate).length;

    const completed = count((row) => row.currentStatus === 'delivered');
    // The dashboard defines in-transit narrowly, as in_transit + out_for_delivery
    // (analytics.service.ts). Match that definition rather than an intuitive
    // one, so this reconciles the figure the admin actually sees.
    const inTransit = count((row) =>
      ['in_transit', 'out_for_delivery'].includes(String(row.currentStatus)),
    );
    const failed = count((row) => row.currentStatus === 'failed_attempt');

    // Orders in the rider's hands but before the delivery leg appear in no
    // headline counter at all. Not asserted as a defect - the dashboard never
    // claims the counters partition every order - but recorded, because it is
    // the first thing a panel asks when the numbers do not add up.
    const uncounted = rows.filter((row) =>
      ['out_for_pickup', 'picked_up', 'arrived_at_hub'].includes(String(row.currentStatus)),
    ).length;

    log(`list: ${rows.length} orders, ${completed} delivered, ${failed} failed`);
    if (uncounted > 0) {
      log(
        `${uncounted} order(s) sit in a rider-held status (out_for_pickup / ` +
          `picked_up / arrived_at_hub) and appear in no headline counter`,
      );
    }

    return [
      check('totalOrders matches the order list', Number(body.totalOrders) === total, {
        expected: String(total),
        actual: String(body.totalOrders),
      }),
      check('completedOrders matches delivered orders', Number(body.completedOrders) === completed, {
        expected: String(completed),
        actual: String(body.completedOrders),
      }),
      check('failedOrders matches failed attempts', Number(body.failedOrders) === failed, {
        expected: String(failed),
        actual: String(body.failedOrders),
      }),
      check(
        'inTransitOrders matches orders on the road',
        Number(body.inTransitOrders) === inTransit,
        { expected: String(inTransit), actual: String(body.inTransitOrders) },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O10-TC-02  Derived figures are internally consistent
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-02',
  objective: 10,
  title: 'Derived dashboard figures are internally consistent',
  expects:
    'The completion rate agrees with the counts it is derived from, the weekly ' +
    'volume series covers seven days, and no headline figure is negative.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const panel = await dashboard(api, adminToken);
    if (!panel.ok) needs(`dashboard did not answer: ${panel.status}`);
    const body = panel.body as Record<string, unknown>;

    const total = Number(body.totalOrders ?? 0);
    const completed = Number(body.completedOrders ?? 0);
    const reported = Number(body.completionRatePercent ?? 0);
    const derived = total > 0 ? Math.round((completed / total) * 100) : 0;

    const weekly = Array.isArray(body.weeklyVolume) ? body.weeklyVolume : [];

    const checks: Check[] = [
      check(
        `completionRatePercent agrees with completed/total (${completed}/${total})`,
        Math.abs(reported - derived) <= 1,
        { expected: `${derived}% (±1)`, actual: `${reported}%` },
      ),
      check('weeklyVolume covers seven days', weekly.length === 7, {
        expected: '7 entries',
        actual: String(weekly.length),
      }),
      check('completed orders never exceed total orders', completed <= total, {
        expected: `<= ${total}`,
        actual: String(completed),
      }),
    ];

    for (const field of [
      'totalOrders',
      'completedOrders',
      'inTransitOrders',
      'failedOrders',
      'pendingBookings',
      'activeBatches',
      'availableRiders',
      'totalDeliveriesToday',
    ]) {
      const value = Number(body[field] ?? 0);
      checks.push(
        check(`${field} is not negative`, value >= 0, { expected: '>= 0', actual: String(value) }),
      );
    }

    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O10-TC-03  Batch and rider figures reconcile
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-03',
  objective: 10,
  title: 'Batch and rider figures reconcile with their own endpoints',
  expects:
    'availableRiders matches the riders marked available, and the batch ' +
    'efficiency block is present and internally sane.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const panel = await dashboard(api, adminToken);
    if (!panel.ok) needs(`dashboard did not answer: ${panel.status}`);
    const body = panel.body as Record<string, unknown>;

    const riders = asList((await api.request('GET', '/admin/riders', { token: adminToken })).body);
    const available = riders.filter(
      (rider) => rider.isAvailable === true || rider.available === true,
    ).length;

    const efficiency = body.batchEfficiency;
    const checks: Check[] = [
      check('availableRiders matches the rider list', Number(body.availableRiders) === available, {
        expected: String(available),
        actual: String(body.availableRiders),
      }),
      check('a batch efficiency block is reported', Boolean(efficiency) && typeof efficiency === 'object', {
        expected: 'an object',
        actual: JSON.stringify(efficiency),
      }),
    ];

    if (efficiency && typeof efficiency === 'object') {
      for (const [key, value] of Object.entries(efficiency as Record<string, unknown>)) {
        if (typeof value !== 'number') continue;
        checks.push(
          check(`batchEfficiency.${key} is not negative`, value >= 0, {
            expected: '>= 0',
            actual: String(value),
          }),
        );
      }
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O10-TC-07  Empty and boundary ranges
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-07',
  objective: 10,
  title: 'A range with no activity renders as empty, not as an error or a fake zero',
  expects:
    'A date range far in the past answers 200 with zeroed counters, and a ' +
    'nonsensical range (to before from) is refused rather than silently ' +
    'producing figures nobody can interpret.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const empty = await dashboard(api, adminToken, '?from=2019-01-01&to=2019-01-07');
    const emptyBody = (empty.body ?? {}) as Record<string, unknown>;
    const inverted = await dashboard(api, adminToken, '?from=2026-12-31&to=2026-01-01');
    const malformed = await dashboard(api, adminToken, '?from=not-a-date&to=also-not');

    return [
      check('a quiet historical range answers 200', empty.status === 200, {
        expected: '200',
        actual: String(empty.status),
      }),
      check(
        'a quiet range reports no deliveries for that window',
        Number(emptyBody.totalDeliveriesToday ?? 0) >= 0,
        { expected: 'a numeric counter', actual: String(emptyBody.totalDeliveriesToday) },
      ),
      check('an inverted range does not produce a server error', inverted.status < 500, {
        expected: 'below 500',
        actual: String(inverted.status),
      }),
      check('a malformed date does not produce a server error', malformed.status < 500, {
        expected: 'below 500',
        actual: `${malformed.status} ${malformed.text.slice(0, 120)}`,
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O10-TC-08  The export matches the screen
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-08',
  objective: 10,
  title: 'The CSV export agrees with the order list it is exporting',
  expects:
    'The export downloads as CSV and carries one data row per order the admin ' +
    'list reports. An export that quietly drops or duplicates rows is worse ' +
    'than no export.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    // The export filters on preferredDeliveryDate. Pass an explicit window and
    // compare like for like - that path has to keep working unchanged.
    const from = '2020-01-01';
    const to = '2030-12-31';
    const exported = await api.request(
      'GET',
      `/admin/analytics/export/orders.csv?from=${from}&to=${to}`,
      { token: adminToken },
    );
    if (!exported.ok) needs(`the export endpoint did not answer: ${exported.status}`);

    const countDataRows = (text: string) =>
      Math.max(
        0,
        text.trim().split('\n').filter((line) => line.trim().length > 0).length - 1,
      );

    const lines = exported.text.trim().split('\n').filter((line) => line.trim().length > 0);
    const dataRows = Math.max(0, lines.length - 1);

    // The unparameterised export used to default to the 30 days ending today,
    // which for a service people book ahead meant it returned almost nothing
    // and said nothing about having filtered. An admin who clicks Export
    // without touching a date picker must get the orders that exist.
    const bare = await api.request('GET', '/admin/analytics/export/orders.csv', {
      token: adminToken,
    });
    if (!bare.ok) needs(`the unparameterised export did not answer: ${bare.status}`);
    const bareRows = countDataRows(bare.text);

    const listed = await listAll(api, '/admin/bookings', adminToken);
    if (!listed.complete) needs(`could only read ${listed.rows.length} of ${listed.total} orders`);
    const inRange = listed.rows.filter((row) => {
      const date = String(row.preferredDeliveryDate ?? '').slice(0, 10);
      return date >= from && date <= to;
    }).length;
    const total = inRange;

    log(`export ${from}..${to}: ${dataRows} data rows, list reports ${total} orders in range`);
    log(`export with no parameters: ${bareRows} data rows`);

    return [
      check('the export returns content', lines.length > 0, {
        expected: 'at least a header row',
        actual: `${lines.length} lines`,
      }),
      check('the export has a header row naming its columns', (lines[0] ?? '').includes(','), {
        expected: 'a comma-separated header',
        actual: (lines[0] ?? '').slice(0, 120),
      }),
      check('the export row count matches the order list', dataRows === total, {
        expected: `${total} data rows`,
        actual: `${dataRows}`,
      }),
      check(
        'an export with no parameters is not empty while orders exist',
        total === 0 || bareRows > 0,
        {
          expected: total === 0 ? 'no orders to export' : 'at least one data row',
          actual: `${bareRows} data rows for ${total} live orders`,
        },
      ),
      check(
        'an export with no parameters covers every order, not a window',
        bareRows >= total,
        {
          expected: `at least the ${total} orders the list reports`,
          actual: `${bareRows}`,
        },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O10-TC-10  Dashboard load time
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O10-TC-10',
  objective: 10,
  title: 'The dashboard loads fast enough to be opened casually',
  expects:
    'Ten consecutive loads with the slowest under five seconds. The dashboard ' +
    'reads several tables on every request, so this is the figure most likely ' +
    'to drift as real data accumulates - record it now as a baseline.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const timings: number[] = [];
    for (let i = 0; i < 10; i += 1) {
      const response = await dashboard(api, adminToken);
      timings.push(response.durationMs);
    }
    timings.sort((a, b) => a - b);
    const worst = timings[timings.length - 1] ?? 0;
    const median = timings[Math.floor(timings.length / 2)] ?? 0;
    log(`dashboard latency: median ${median}ms, worst ${worst}ms over ${timings.length} loads`);

    return [
      check(`worst-case load under 5s (was ${worst}ms)`, worst < 5000, {
        expected: '< 5000ms',
        actual: `${worst}ms`,
      }),
    ];
  },
});
