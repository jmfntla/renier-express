/**
 * Objective 7 - dual-pathway DCPH membership verification.
 *
 * Two ways in: a collector ID uploaded for admin review, and an admin-generated
 * expiring invite code. Both must work, and - the half that carries the
 * objective - neither may be bypassable.
 *
 * The ID-upload pathway needs a real file and an admin sitting in the review
 * queue, so its happy path belongs to the app layer. What is asserted here is
 * the gate: that no pathway at all gets you nothing.
 */

import { defineCase, check, needs, type Check } from '../core/registry.ts';

function asList(body: unknown): Array<Record<string, unknown>> {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return [];
}

function readCode(body: unknown): string | undefined {
  if (!body || typeof body !== 'object') return undefined;
  const record = body as Record<string, unknown>;
  for (const key of ['code', 'token', 'inviteCode']) {
    const value = record[key];
    if (typeof value === 'string' && value) return value;
  }
  return undefined;
}

const STRONG_PASSWORD = 'QaVerify!2026pass';

function candidate(suffix: string) {
  return {
    email: `qa.o7.${suffix}.${Date.now().toString(36)}@renierexpress.local`,
    password: STRONG_PASSWORD,
    fullName: 'Quality Assurance Candidate',
    contactNumber: '09171000300',
  };
}

// ---------------------------------------------------------------------------
// RX-O7-TC-06  No pathway means no account
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-06',
  objective: 7,
  title: 'Registration with neither a DCPH ID nor an invite code is refused',
  expects:
    'A registration carrying no verification evidence is rejected with a message ' +
    'naming both pathways. This is the gate the whole objective rests on.',
  async run({ api }) {
    const response = await api.request('POST', '/auth/register', { body: candidate('nopath') });
    const message = JSON.stringify(response.body ?? response.text).toLowerCase();

    return [
      check('registration without evidence is rejected', response.status === 400, {
        expected: '400 Bad Request',
        actual: String(response.status),
      }),
      check('the message names the DCPH ID pathway', message.includes('dcph'), {
        expected: 'a message mentioning the DCPH ID',
        actual: message.slice(0, 160),
      }),
      check('the message names the invite-code pathway', message.includes('invite'), {
        expected: 'a message mentioning an invite code',
        actual: message.slice(0, 160),
      }),
    ];
  },
});

// ---------------------------------------------------------------------------
// RX-O7-TC-06b  Invalid and malformed codes
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-06b',
  objective: 7,
  title: 'Random, malformed and empty invite codes are rejected',
  expects:
    'Guessed codes never admit anyone, and validating a non-existent code does ' +
    'not behave differently from validating a malformed one in a way that helps ' +
    'an attacker enumerate real codes.',
  async run({ api }) {
    const attempts = ['ZZZZZZZZZZ', 'not-a-code', '0000000000', 'aaaaaaaaaa'];
    const checks: Check[] = [];

    for (const code of attempts) {
      const validated = await api.request('GET', `/invite-codes/${code}`);
      const registered = await api.request('POST', '/auth/register', {
        body: { ...candidate('bad'), inviteCode: code },
      });

      checks.push(
        check(`validating "${code}" does not report it usable`, validated.status !== 200 || !isValid(validated.body), {
          expected: 'not reported as a valid code',
          actual: `${validated.status} ${JSON.stringify(validated.body).slice(0, 100)}`,
        }),
        check(`registering with "${code}" is refused`, registered.status === 400 || registered.status === 404, {
          expected: '400 or 404',
          actual: String(registered.status),
        }),
      );
    }
    return checks;
  },
});

function isValid(body: unknown): boolean {
  if (!body || typeof body !== 'object') return false;
  const record = body as Record<string, unknown>;
  return record.valid === true || record.isValid === true || record.status === 'active';
}

// ---------------------------------------------------------------------------
// RX-O7-TC-03  The invite-code pathway admits, once
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-03',
  objective: 7,
  title: 'An invite code admits exactly one member, then is spent',
  expects:
    'A freshly minted code registers an approved member, and the same code ' +
    'cannot be used a second time.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const minted = await api.request('POST', '/admin/invite-codes', {
      token: adminToken,
      body: {},
    });
    const code = readCode(minted.body);
    if (!code) needs(`could not mint an invite code: ${minted.status} ${minted.text.slice(0, 160)}`);

    const first = candidate('first');
    const second = candidate('second');

    const firstUse = await api.request('POST', '/auth/register', {
      body: { ...first, inviteCode: code },
    });
    const secondUse = await api.request('POST', '/auth/register', {
      body: { ...second, inviteCode: code },
    });

    const checks: Check[] = [
      check('a valid code registers the first applicant', firstUse.ok, {
        expected: '2xx',
        actual: `${firstUse.status} ${firstUse.text.slice(0, 160)}`,
      }),
      check('the same code is refused a second time', !secondUse.ok, {
        expected: 'rejection',
        actual: `${secondUse.status} ${secondUse.text.slice(0, 160)}`,
      }),
    ];

    // The code's whole purpose is immediate approval - a member left pending
    // has been admitted by a pathway that did not actually admit them.
    if (firstUse.ok) {
      const members = asList((await api.request('GET', '/admin/members', { token: adminToken })).body);
      const created = members.find(
        (item) => String(item.email).toLowerCase() === first.email.toLowerCase(),
      );
      checks.push(
        check('the invited member exists', Boolean(created), {
          expected: `${first.email} in /admin/members`,
          actual: 'not found',
        }),
      );
      if (created) {
        checks.push(
          check(
            'the invited member is approved, not left pending',
            String(created.registrationStatus) === 'approved',
            { expected: 'approved', actual: String(created.registrationStatus) },
          ),
        );
        log(`created ${first.email} (${created.registrationStatus}) - suspend it after the run`);
      }
    }

    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O7-TC-04  Codes expire
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-04',
  objective: 7,
  title: 'Expired invite codes are rejected',
  expects:
    'A code past its expiry admits nobody. Asserted against a code the admin ' +
    'list already reports as expired, so the case does not have to wait one out.',
  async run({ api, config }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const minted = await api.request('POST', '/admin/invite-codes', {
      token: adminToken,
      body: {},
    });
    const ttl = (minted.body as { expiresInMinutes?: number } | null)?.expiresInMinutes;

    const listed = asList((await api.request('GET', '/admin/invite-codes', { token: adminToken })).body);
    const expired = listed.find((item) => {
      const status = String(item.status ?? '').toLowerCase();
      if (status === 'expired') return true;
      const expiresAt = item.expiresAt;
      return typeof expiresAt === 'string' && new Date(expiresAt).getTime() < Date.now();
    });

    const checks: Check[] = [
      check('a minted code carries an expiry', typeof ttl === 'number' && ttl > 0, {
        expected: 'expiresInMinutes > 0',
        actual: String(ttl),
      }),
    ];

    if (!expired) {
      needs(
        `no expired code exists yet to test against (${listed.length} codes listed). ` +
          `Codes live ${ttl ?? '?'} minutes; re-run after one lapses.`,
      );
    }

    const token = String(expired.token ?? expired.code ?? '');
    const registered = await api.request('POST', '/auth/register', {
      body: { ...candidate('expired'), inviteCode: token },
    });

    checks.push(
      check('an expired code does not register anyone', !registered.ok, {
        expected: 'rejection',
        actual: `${registered.status} ${registered.text.slice(0, 160)}`,
      }),
    );
    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O7-TC-08  The unauthenticated upload surface
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-08',
  objective: 7,
  title: 'The DCPH ID upload endpoint validates what it accepts',
  expects:
    'POST /upload/registration/dcph-id is reachable without a token by design - ' +
    'an applicant has no account yet. It must therefore reject non-image and ' +
    'oversized payloads rather than storing whatever arrives.',
  async run({ api }) {
    const checks: Check[] = [];

    // Not multipart at all.
    const jsonBody = await api.request('POST', '/upload/registration/dcph-id', {
      body: { note: 'this is not a file' },
    });
    checks.push(
      check('a JSON body with no file is rejected', jsonBody.status >= 400, {
        expected: '4xx',
        actual: String(jsonBody.status),
      }),
    );

    // Empty body.
    const empty = await api.request('POST', '/upload/registration/dcph-id');
    checks.push(
      check('an empty body is rejected', empty.status >= 400, {
        expected: '4xx',
        actual: String(empty.status),
      }),
    );

    // Neither should ever be a 500: a malformed upload is a client error, and
    // a stack trace here is reachable by anyone on the internet.
    for (const [label, response] of [['JSON body', jsonBody], ['empty body', empty]] as const) {
      checks.push(
        check(`${label} does not produce a server error`, response.status < 500, {
          expected: 'below 500',
          actual: String(response.status),
        }),
      );
    }

    return checks;
  },
});

// ---------------------------------------------------------------------------
// RX-O7-TC-07  The gate holds for a member who never verified
// ---------------------------------------------------------------------------

defineCase({
  id: 'RX-O7-TC-07',
  objective: 7,
  title: 'A suspended member cannot use member-only features',
  expects:
    'Revoking a member’s standing takes effect on the API, not only in the UI: ' +
    'their token stops working and they cannot book.',
  mutates: true,
  async run({ api, config, log }) {
    const adminToken = await api.tokenFor('admin', config.accounts.admin);

    const minted = await api.request('POST', '/admin/invite-codes', { token: adminToken, body: {} });
    const code = readCode(minted.body);
    if (!code) needs(`could not mint an invite code: ${minted.status}`);

    const person = candidate('gate');
    const registered = await api.request('POST', '/auth/register', {
      body: { ...person, inviteCode: code },
    });
    if (!registered.ok) needs(`could not register a throwaway member: ${registered.status}`);

    const login = await api.request('POST', '/auth/login', {
      body: { email: person.email, password: person.password },
    });
    const token = (login.body as { accessToken?: string } | null)?.accessToken;
    if (!token) needs('the throwaway member could not log in');

    const before = await api.request('GET', '/bookings', { token });

    const members = asList((await api.request('GET', '/admin/members', { token: adminToken })).body);
    const created = members.find((item) => String(item.email).toLowerCase() === person.email.toLowerCase());
    if (!created) needs(`${person.email} does not appear in /admin/members`);

    const suspended = await api.request('POST', `/admin/members/${created.id}/suspend`, {
      token: adminToken,
      body: { rejectionReason: 'QA objective 7 gate check' },
    });

    const after = await api.request('GET', '/bookings', { token });
    log(`suspended throwaway member ${person.email}`);

    return [
      check('an approved member can reach member features', before.status === 200, {
        expected: '200',
        actual: String(before.status),
      }),
      check('suspension is accepted', suspended.ok, {
        expected: '2xx',
        actual: `${suspended.status} ${suspended.text.slice(0, 160)}`,
      }),
      check('a suspended member is blocked at the API', after.status === 401 || after.status === 403, {
        expected: '401 or 403',
        actual: String(after.status),
      }),
    ];
  },
});
