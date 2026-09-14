/**
 * Objective 9 - AI-assisted delivery time estimation on the tracking page.
 *
 * Same split as objective 8: whether an estimate appears where it should is one
 * question, and whether a trained model produced it is another. The endpoint
 * names its own `source`, so both are answerable.
 *
 * MAE and the share of predictions within 30 minutes come from a held-out
 * split in the Python layer. What the API can prove is placement, gating,
 * plausibility and provenance.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';
import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const QA_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

interface EtaResponse {
  orderId?: string;
  estimatedMinutes?: number;
  estimatedArrival?: string;
  windowStart?: string;
  windowEnd?: string;
  source?: string;
  confidence?: number | null;
}

function asList(body: unknown): Array<Record<string, unknown>> {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return [];
}

/**
 * An order currently at out_for_delivery. Prefers the seed manifest, falls
 * back to scanning, so the case works on an environment this suite did not
 * seed itself.
 */
async function liveOrder(api: {
  request: (m: string, p: string, o?: { token?: string }) => Promise<{ body: unknown; ok: boolean }>;
}, adminToken: string): Promise<string> {
  try {
    const manifest = JSON.parse(
      readFileSync(resolve(QA_ROOT, 'results', 'qa-seed-seed.json'), 'utf8'),
    ) as { liveOrderIds?: string[] };
    const fromManifest = manifest.liveOrderIds?.[0];
    if (fromManifest) {
      const order = await api.request('GET', `/bookings/${fromManifest}`, { token: adminToken });
      if ((order.body as { currentStatus?: string } | null)?.currentStatus === 'out_for_delivery') {
        return fromManifest;
      }
    }
  } catch {
    // No manifest here; fall through to scanning.
  }

  const listed = await api.request('GET', '/admin/bookings?limit=200', { token: adminToken });
  const found = asList(listed.body).find((row) => row.currentStatus === 'out_for_delivery');
  if (!found) {
    needs(
      'no order is currently out for delivery. Run `npm run seed` to put one there, ' +
        'then re-run.',
    );
  }
  return String(found.id);
}

// ---------------------------------------------------------------------------
// RX-O9-TC-04  The estimate appears at out_for_delivery
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O9-TC-04',
  objective: 9,
  title: 'An estimated delivery window is served once an order is out for delivery',
  expects:
    'The tracking surface can obtain an estimate for an order at out_for_delivery, ' +
    'and the estimate is a usable number rather than a placeholder.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const orderId = await liveOrder(api, adminToken);

    const response = await api.request('GET', `/ai/eta/${orderId}`, { token: memberToken });
    const eta = (response.body ?? {}) as EtaResponse;
    log(`order ${orderId}: ${JSON.stringify(eta)}`);

    const minutes = eta.estimatedMinutes;

    return [
      check('the estimate endpoint answers for a live order', response.ok, {
        expected: '200',
        actual: `${response.status ?? '?'} ${JSON.stringify(response.body).slice(0, 140)}`,
      }),
      check('it names the order it is estimating', eta.orderId === orderId, {
        expected: orderId,
        actual: String(eta.orderId),
      }),
      check('an estimate in minutes is present', typeof minutes === 'number', {
        expected: 'a number',
        actual: String(minutes),
      }),
      check(
        'the estimate is plausible for a same-day delivery leg (1 minute to 12 hours)',
        typeof minutes === 'number' && minutes > 0 && minutes <= 720,
        { expected: '0 < minutes <= 720', actual: String(minutes) },
      ),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O9-TC-04b  It does not appear earlier
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O9-TC-04b',
  objective: 9,
  title: 'No delivery estimate is offered before the order is out for delivery',
  expects:
    'The objective places the estimate at the out-for-delivery stage. An order ' +
    'still sitting at confirmed or assigned should not be handed a window - a ' +
    'recipient shown an arrival time for a parcel nobody has picked up yet has ' +
    'been told something untrue.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);

    const listed = await api.request('GET', '/admin/bookings?limit=200', { token: adminToken });
    const early = asList(listed.body).filter((row) =>
      ['confirmed', 'batched', 'assigned'].includes(String(row.currentStatus)),
    );
    if (early.length === 0) needs('no order sits before out_for_delivery; run `npm run seed` first');

    const checks: Check[] = [];
    for (const order of early.slice(0, 5)) {
      const response = await api.request('GET', `/ai/eta/${order.id}`, { token: memberToken });
      const eta = (response.body ?? {}) as EtaResponse;
      const offered = response.ok && typeof eta.estimatedMinutes === 'number';

      checks.push(
        check(
          `${String(order.currentStatus)} order is not given an arrival estimate`,
          !offered,
          {
            expected: 'no estimate before out_for_delivery',
            actual: offered ? `${eta.estimatedMinutes} minutes (source: ${eta.source})` : 'none',
          },
        ),
      );
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O9-TC-06  Only entitled parties can read it
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O9-TC-06',
  objective: 9,
  title: 'A delivery estimate is not readable by an unrelated caller',
  expects: 'An anonymous caller cannot obtain an estimate for someone else’s order.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const orderId = await liveOrder(api, adminToken);

    const anonymous = await api.request('GET', `/ai/eta/${orderId}`);
    const asRider = await api.request('GET', `/ai/eta/${orderId}`, {
      token: await api.tokenFor('rider', config.accounts.rider),
    });

    return [
      check('anonymous callers are rejected', anonymous.status === 401, {
        expected: '401',
        actual: String(anonymous.status),
      }),
      // The route is declared member-only; this asserts the declaration holds
      // on the live service for a role that is not on it.
      check('a rider is refused the member-only estimate route', asRider.status === 403, {
        expected: '403',
        actual: String(asRider.status),
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O9-TC-07  Is the model actually answering?
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O9-TC-07',
  objective: 9,
  title: 'The XGBoost model is trained and producing the estimate',
  expects:
    'The XGBoost artifact is present and the estimate’s own `source` names the ' +
    'model. `rule_based` means a flat fallback answered - which may be a ' +
    'perfectly sensible default, but it is not delivery time estimation by a ' +
    'trained model, and the objective claims the latter.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);

    const status = await api.request('GET', '/admin/ai/status', { token: adminToken });
    const xgboost = (status.body as { xgboost?: Record<string, unknown> } | null)?.xgboost ?? {};

    const orderId = await liveOrder(api, adminToken);
    const eta = ((await api.request('GET', `/ai/eta/${orderId}`, { token: memberToken })).body ??
      {}) as EtaResponse;

    log(`xgboost: ${JSON.stringify(xgboost)}`);
    log(`estimate source: ${String(eta.source)}`);

    return [
      check('an XGBoost model artifact is present', xgboost.model_available === true, {
        expected: 'model_available: true',
        actual: `model_available: ${String(xgboost.model_available)}, phase: ${String(xgboost.phase)}`,
      }),
      check('the served estimate comes from the model, not the flat fallback', eta.source !== 'rule_based', {
        expected: 'a model-backed source',
        actual: String(eta.source),
      }),
      check('the model reports a measured error figure', xgboost.mae !== null && xgboost.mae !== undefined, {
        expected: 'a MAE in minutes',
        actual: String(xgboost.mae),
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O9-TC-08  Response time
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O9-TC-08',
  objective: 9,
  title: 'The estimate is served fast enough for a tracking page',
  expects:
    'Ten consecutive requests. The estimate is fetched while a recipient is ' +
    'watching a map, not in a batch job, so the steady-state figure a polling ' +
    'page actually sees is held to a tight bar, and the slowest request to a ' +
    'looser one.',
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);
    const memberToken = await api.tokenFor('member', config.accounts.member);
    const orderId = await liveOrder(api, adminToken);

    const timings: number[] = [];
    for (let i = 0; i < 10; i += 1) {
      const response = await api.request('GET', `/ai/eta/${orderId}`, { token: memberToken });
      timings.push(response.durationMs);
    }
    timings.sort((a, b) => a - b);
    const worst = timings[timings.length - 1] ?? 0;
    const median = timings[Math.floor(timings.length / 2)] ?? 0;
    log(`estimate latency: median ${median}ms, worst ${worst}ms over ${timings.length} requests`);

    // Two bars, because two different faults are being watched for.
    //
    // The median is the figure a tracking page lives on: it polls, so almost
    // every request it makes is a repeat. The estimate is computed once at
    // dispatch and served from the order thereafter, which measures in the low
    // hundreds of milliseconds - the same class as /settings and /bookings.
    // Should anyone reintroduce a Python subprocess per request, *every*
    // request pays for an interpreter start and an XGBoost artifact load and
    // the median lands near three seconds, so this bar catches that
    // regression outright rather than by a hair.
    //
    // The slowest request keeps the original looser bound. An order with no
    // cached estimate - dispatched before the cache column existed, or read in
    // the gap before the write at dispatch lands - legitimately computes on
    // the spot and takes seconds. That is a cold start, not the defect, and a
    // single one should not fail the suite.
    return [
      check(`typical latency under 1s (median was ${median}ms)`, median < 1000, {
        expected: '< 1000ms',
        actual: `${median}ms`,
      }),
      check(`worst-case latency under 3s (was ${worst}ms)`, worst < 3000, {
        expected: '< 3000ms',
        actual: `${worst}ms`,
      }),
    ];
  },
});
