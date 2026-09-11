/**
 * Objective 2 - centralized booking and order management with role-based
 * access control.
 *
 * The positive flows (a member can book, an admin can manage, a rider can see
 * their route) are covered by the app flows. What lives here is the half that
 * demonstrations always skip: proving each role CANNOT reach the other roles'
 * surfaces, at the API, where a hidden button is no defence at all.
 *
 * Every case here is read-only. Guards run before pipes and before the handler
 * in Nest, so a disallowed role is rejected on a route whose sample id does not
 * exist - which is exactly why the whole matrix can run against a live
 * environment without creating a single row.
 */

import {
  defineCase,
  check,
  needs,
  type Check,
  type CaseContext,
} from '../core/registry.ts';
import { ACCESS_MATRIX, type RoutePolicy } from '../data/access-matrix.ts';

const ROLES = ['admin', 'member', 'rider'] as const;
type Role = (typeof ROLES)[number];

/** Routes that carry a role restriction and are safe to probe. */
function restrictedRoutes(): RoutePolicy[] {
  return ACCESS_MATRIX.filter((route) => Array.isArray(route.policy) && !route.skip);
}


/**
 * True when a route exists in source but is not on the running build.
 *
 * Such a route answers 404 to everyone, including the role that owns it. That
 * is a deploy lag, not a broken guard, and reporting it as an authorization
 * failure cries wolf every time source runs ahead of the deployment.
 *
 * Only decidable for routes with no path parameters: elsewhere 404 is the
 * honest answer for a sample id that does not exist.
 */
async function isUndeployed(
  context: CaseContext,
  route: RoutePolicy,
  ownerToken: string | undefined,
): Promise<boolean> {
  if (route.path.includes(':') || !ownerToken) return false;
  const probe = await context.api.request(route.method, route.url, {
    token: ownerToken,
    body: route.method === 'GET' || route.method === 'DELETE' ? undefined : {},
  });
  return probe.status === 404;
}

async function tokens(context: CaseContext): Promise<Record<Role, string>> {
  const entries = await Promise.all(
    ROLES.map(async (role) => [
      role,
      await context.api.tokenFor(role, context.config.accounts[role]),
    ] as const),
  );
  return Object.fromEntries(entries) as Record<Role, string>;
}

// ---------------------------------------------------------------------------
// RX-O2-TC-04  The negative authorization matrix
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-04',
  objective: 2,
  title: 'Negative authorization matrix: every role is denied every other role’s routes',
  expects: 'Each role calling a route reserved for another role receives 403. No exceptions.',
  async run(context) {
    const auth = await tokens(context);
    const routes = restrictedRoutes();
    const checks: Check[] = [];

    let undeployed = 0;

    for (const route of routes) {
      const allowed = route.policy as Role[];

      const owner = allowed[0];
      if (await isUndeployed(context, route, owner ? auth[owner] : undefined)) {
        undeployed += 1;
        context.log(`not deployed, skipped: ${route.method} ${route.path} (${route.source})`);
        continue;
      }

      for (const role of ROLES) {
        if (allowed.includes(role)) continue;

        const response = await context.api.request(route.method, route.url, {
          token: auth[role],
          // Send an empty object for writes so a 400 body-validation failure
          // cannot be mistaken for the guard doing its job.
          body: route.method === 'GET' || route.method === 'DELETE' ? undefined : {},
        });

        checks.push(
          check(
            `${role} → ${route.method} ${route.path} (allowed: ${allowed.join('/')})`,
            response.status === 403,
            {
              expected: '403 Forbidden',
              actual: `${response.status} — ${route.source}`,
            },
          ),
        );
      }
    }

    context.log(
      `probed ${routes.length - undeployed} restricted routes × non-permitted roles` +
        (undeployed ? `; ${undeployed} in source but not on this build` : ''),
    );
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-04b  Positive half: the permitted role is NOT blocked by the guard
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-04b',
  objective: 2,
  title: 'Permitted roles pass the guard on their own routes',
  expects:
    'A role listed in a route’s policy is never answered 401 or 403 on it. ' +
    '404 and 400 are fine here - the sample id does not exist, which means the ' +
    'request got past the guard and reached the handler.',
  async run(context) {
    const auth = await tokens(context);
    const checks: Check[] = [];

    for (const route of restrictedRoutes()) {
      const allowed = route.policy as Role[];
      for (const role of allowed) {
        const response = await context.api.request(route.method, route.url, {
          token: auth[role],
          body: route.method === 'GET' || route.method === 'DELETE' ? undefined : {},
        });

        const blocked = response.status === 401 || response.status === 403;
        checks.push(
          check(`${role} → ${route.method} ${route.path}`, !blocked, {
            expected: 'anything but 401/403',
            actual: `${response.status} — ${route.source}`,
          }),
        );
      }
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-10  Unauthenticated access
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-10',
  objective: 2,
  title: 'Every guarded route rejects an anonymous caller',
  expects: 'A request with no token to any AuthGuard-protected route returns 401.',
  async run(context) {
    const auth = await tokens(context);
    const guarded = ACCESS_MATRIX.filter((route) => route.policy !== 'public' && !route.skip);
    const checks: Check[] = [];
    let undeployed = 0;

    for (const route of guarded) {
      const owner = Array.isArray(route.policy) ? route.policy[0] : 'admin';
      if (await isUndeployed(context, route, auth[owner as Role])) {
        undeployed += 1;
        context.log(`not deployed, skipped: ${route.method} ${route.path} (${route.source})`);
        continue;
      }

      const response = await context.api.request(route.method, route.url, {
        body: route.method === 'GET' || route.method === 'DELETE' ? undefined : {},
      });
      checks.push(
        check(`anonymous → ${route.method} ${route.path}`, response.status === 401, {
          expected: '401 Unauthorized',
          actual: `${response.status} — ${route.source}`,
        }),
      );
    }

    context.log(
      `probed ${guarded.length - undeployed} guarded routes with no credentials` +
        (undeployed ? `; ${undeployed} in source but not on this build` : ''),
    );
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-11  Malformed and tampered tokens
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-11',
  objective: 2,
  title: 'Tampered, malformed and foreign tokens are rejected',
  expects:
    'Garbage tokens, a token with a flipped signature, and the "none" algorithm ' +
    'trick are all answered 401 on an admin-only route.',
  async run(context) {
    const probe = { method: 'GET', url: '/admin/members' };
    const real = await context.api.tokenFor('admin', context.config.accounts.admin);

    // Same payload, last signature character changed - a valid-looking JWT
    // whose signature cannot verify.
    const parts = real.split('.');
    const tampered =
      parts.length === 3 && parts[2]
        ? `${parts[0]}.${parts[1]}.${parts[2].slice(0, -1)}${parts[2].slice(-1) === 'A' ? 'B' : 'A'}`
        : 'not-a-jwt';

    // alg:none with an admin claim - the classic JWT downgrade.
    const noneHeader = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
    const nonePayload = Buffer.from(
      JSON.stringify({ sub: 'qa', role: 'admin', exp: Math.floor(Date.now() / 1000) + 3600 }),
    ).toString('base64url');

    const attempts: Array<[string, string]> = [
      ['empty string', ''],
      ['random garbage', 'qa-not-a-token'],
      ['tampered signature', tampered],
      ['alg:none downgrade', `${noneHeader}.${nonePayload}.`],
      ['payload only, no signature', `${parts[0]}.${parts[1]}.`],
    ];

    const checks: Check[] = [];
    for (const [label, token] of attempts) {
      const response = await context.api.request(probe.method, probe.url, { token });
      checks.push(
        check(`${label} → ${probe.method} ${probe.url}`, response.status === 401, {
          expected: '401 Unauthorized',
          actual: String(response.status),
        }),
      );
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-05  Cross-member isolation
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-05',
  objective: 2,
  title: 'A member cannot read another member’s booking by id',
  expects:
    'Requesting a booking that belongs to someone else is refused (403/404), ' +
    'not merely hidden from the list.',
  async run(context) {
    const memberToken = await context.api.tokenFor('member', context.config.accounts.member);
    const adminToken = await context.api.tokenFor('admin', context.config.accounts.admin);

    const all = await context.api.request('GET', '/admin/bookings', { token: adminToken });
    const bookings = asList(all.body);
    if (!bookings) {
      return [
        check('admin booking list is readable, to source another member’s order', false, {
          expected: 'a list of bookings',
          actual: `${all.status} ${all.text.slice(0, 160)}`,
        }),
      ];
    }

    const me = await context.api.request('GET', '/me', { token: memberToken });
    const myId = (me.body as { id?: string } | null)?.id;

    // The admin list names the owner `senderId`.
    const foreign = bookings.find((booking) => {
      const owner = booking.senderId ?? booking.memberId ?? booking.createdBy;
      return typeof owner === 'string' && owner !== myId;
    });

    if (!foreign) {
      needs(
        `no booking owned by another member exists on this environment ` +
          `(${bookings.length} total). Run \`npm run seed\`, then re-run.`,
      );
    }

    const bookingId = String(foreign.id);
    const checks: Check[] = [];
    for (const path of [`/bookings/${bookingId}`, `/bookings/${bookingId}/tracking`]) {
      const response = await context.api.request('GET', path, { token: memberToken });
      checks.push(
        check(`member → GET ${path} (another member’s order)`, [403, 404].includes(response.status), {
          expected: '403 or 404',
          actual: String(response.status),
        }),
      );
    }
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-06  Token revocation
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-06',
  objective: 2,
  title: 'Logout-everywhere immediately revokes an already-issued token',
  expects:
    'After POST /auth/logout-all, the token held before the call is answered 401 ' +
    'on the next request.',
  mutates: true,
  async run(context) {
    const token = await context.api.tokenFor('member', context.config.accounts.member);

    // noRetry throughout: the point of this case is that the token stops
    // working, and a client that silently re-authenticates would report a pass
    // for a revocation that never happened.
    const before = await context.api.request('GET', '/me', { token, noRetry: true });
    const revoke = await context.api.request('POST', '/auth/logout-all', {
      token,
      body: {},
      noRetry: true,
    });
    const after = await context.api.request('GET', '/me', { token, noRetry: true });

    // The cached token is dead now; drop it so later cases re-authenticate.
    context.api.forget('member');

    return [
      check('the token works before logout-all', before.status === 200, {
        expected: '200',
        actual: String(before.status),
      }),
      check('logout-all is accepted', revoke.ok, {
        expected: '2xx',
        actual: `${revoke.status} ${revoke.text.slice(0, 120)}`,
      }),
      check('the same token is rejected after logout-all', after.status === 401, {
        expected: '401 Unauthorized',
        actual: String(after.status),
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O2-TC-12  Policy drift between the reviewed matrix and the source
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O2-TC-12',
  objective: 2,
  title: 'The reviewed access matrix still matches the decorators in source',
  expects:
    'Re-extracting roles from the controllers produces the same policy this ' +
    'suite asserts. A difference means someone changed access control, and the ' +
    'run should stop until that is intentional.',
  async run(context) {
    const { execFileSync } = await import('node:child_process');
    const { fileURLToPath } = await import('node:url');
    const { dirname, resolve } = await import('node:path');

    const here = dirname(fileURLToPath(import.meta.url));
    const script = resolve(here, '../../scripts/extract-routes.mjs');

    let extracted: Array<{ method: string; path: string; roles: string[] | null; guards: string[] }>;
    try {
      extracted = JSON.parse(execFileSync('node', [script], { encoding: 'utf8' }));
    } catch (error) {
      return [
        check('route extractor runs against the backend source', false, {
          expected: 'a JSON route catalog',
          actual: String(error).slice(0, 200),
        }),
      ];
    }

    const live = new Map(
      extracted.map((route) => {
        const authed = route.guards.some((guard) => /AuthGuard/.test(guard));
        const policy = !authed ? 'public' : route.roles ? [...route.roles].sort().join('+') : 'any-auth';
        return [`${route.method} ${route.path}`, policy];
      }),
    );

    const checks: Check[] = [];
    for (const route of ACCESS_MATRIX) {
      const key = `${route.method} ${route.path}`;
      const expected = Array.isArray(route.policy) ? [...route.policy].sort().join('+') : route.policy;
      const actual = live.get(key);
      checks.push(
        check(`policy unchanged: ${key}`, actual === expected, {
          expected,
          actual: actual ?? 'route no longer exists in source',
        }),
      );
    }

    for (const key of live.keys()) {
      if (!ACCESS_MATRIX.some((route) => `${route.method} ${route.path}` === key)) {
        checks.push(
          check(`new route is missing from the reviewed matrix: ${key}`, false, {
            expected: 'a reviewed entry in access-matrix.ts',
            actual: 'route exists in source but was never reviewed',
          }),
        );
      }
    }

    context.log(`compared ${ACCESS_MATRIX.length} reviewed policies against ${live.size} in source`);
    return checks;
  },
});

/**
 * List endpoints return either a bare array or a paginated envelope
 * ({ items, total, limit, offset, hasMore }). Callers here only want the rows.
 */
function asList(body: unknown): Array<Record<string, unknown>> | null {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return null;
}
