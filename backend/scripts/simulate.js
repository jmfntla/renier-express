/**
 * Thin CLI over the simulation endpoints.
 *
 * Deliberately thin: it holds no seeding logic of its own, it only calls the
 * same routes the control panel calls. A second implementation of "seed a
 * scenario" would drift from the first one within a week.
 *
 * Usage (from backend/):
 *   node scripts/simulate.js clock
 *   node scripts/simulate.js advance --days 3
 *   node scripts/simulate.js set --at 2026-09-20T09:00:00+08:00
 *   node scripts/simulate.js reset
 *   node scripts/simulate.js tick
 *   node scripts/simulate.js state
 *   node scripts/simulate.js actors
 *   node scripts/simulate.js seed --tag sim-2026-09-08-a --dry-run
 *   node scripts/simulate.js seed --tag sim-2026-09-08-a --days-back 14
 *   node scripts/simulate.js teardown --tag sim-2026-09-08-a
 *
 * Environment:
 *   SIM_API_URL        base URL (default http://localhost:3000)
 *   SIM_ADMIN_EMAIL    admin login
 *   SIM_ADMIN_PASSWORD admin password
 */

const BASE = (process.env.SIM_API_URL || 'http://localhost:3000').replace(
  /\/$/,
  '',
);

function parseArgs(argv) {
  const args = { _: [] };
  for (let index = 0; index < argv.length; index += 1) {
    const token = argv[index];
    if (!token.startsWith('--')) {
      args._.push(token);
      continue;
    }
    const key = token
      .slice(2)
      .replace(/-([a-z])/g, (_, letter) => letter.toUpperCase());
    const next = argv[index + 1];
    if (next === undefined || next.startsWith('--')) {
      args[key] = true;
    } else {
      args[key] = next;
      index += 1;
    }
  }
  return args;
}

function unwrap(body) {
  return body && typeof body === 'object' && 'data' in body ? body.data : body;
}

async function login() {
  const email = process.env.SIM_ADMIN_EMAIL;
  const password = process.env.SIM_ADMIN_PASSWORD;
  if (!email || !password) {
    throw new Error(
      'Set SIM_ADMIN_EMAIL and SIM_ADMIN_PASSWORD before using this CLI.',
    );
  }
  const response = await fetch(`${BASE}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(`Login failed: ${body.message || response.status}`);
  }
  const payload = unwrap(body);
  const token = payload.token || payload.accessToken || payload.access_token;
  if (!token) {
    throw new Error('Login succeeded but returned no token.');
  }
  return token;
}

async function call(token, path, method = 'GET', payload) {
  const response = await fetch(`${BASE}/simulation${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: payload ? JSON.stringify(payload) : undefined,
  });
  const text = await response.text();
  let body;
  try {
    body = text ? JSON.parse(text) : {};
  } catch {
    body = { raw: text };
  }
  if (!response.ok) {
    if (response.status === 404) {
      throw new Error(
        `${path} returned 404. SIMULATION_ENABLED is not "true" on ${BASE}, ` +
          'so the simulation routes are not registered there.',
      );
    }
    throw new Error(body.message || `HTTP ${response.status}`);
  }
  return unwrap(body);
}

async function pollRun(token, runId) {
  let seen = 0;
  let consecutiveFailures = 0;
  for (;;) {
    // Seeding drives Python subprocesses that can saturate the host, and a
    // single dropped poll used to abandon a run that was still going fine
    // server-side. Transient failures are retried; only a sustained outage
    // gives up.
    let run;
    try {
      run = await call(token, `/runs/${runId}`);
      consecutiveFailures = 0;
    } catch (error) {
      consecutiveFailures += 1;
      if (consecutiveFailures >= 10) {
        throw new Error(
          `Lost contact with the API while run ${runId} was in progress ` +
            `(${error.message}). The run may still be going — check ` +
            `\`node scripts/simulate.js state\` or the control panel.`,
        );
      }
      await new Promise((resolve) => setTimeout(resolve, 2000));
      continue;
    }
    for (const event of run.events.slice(seen)) {
      const mark = event.level === 'warn' ? '!' : event.level === 'error' ? 'x' : ' ';
      console.log(`  ${mark} ${event.message}`);
    }
    seen = run.events.length;
    if (run.status !== 'running') {
      console.log(`\n[${run.status}] ${JSON.stringify(run.counts)}`);
      if (run.error) {
        console.error(run.error);
        process.exitCode = 1;
      }
      return;
    }
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const command = args._[0];
  if (!command || command === 'help') {
    console.log(
      require('fs')
        .readFileSync(__filename, 'utf8')
        .split('*/')[0]
        .replace(/^\/\*\*?/, '')
        .replace(/^ \* ?/gm, ''),
    );
    return;
  }

  const token = await login();

  switch (command) {
    case 'clock':
      console.log(JSON.stringify(await call(token, '/clock'), null, 2));
      break;

    case 'advance': {
      const payload = {};
      if (args.days) payload.days = Number(args.days);
      if (args.hours) payload.hours = Number(args.hours);
      if (args.minutes) payload.minutes = Number(args.minutes);
      if (Object.keys(payload).length === 0) {
        throw new Error('Pass --days, --hours or --minutes.');
      }
      const result = await call(token, '/clock/advance', 'POST', payload);
      console.log(`Simulated now: ${result.simulatedNow} (${result.offsetLabel})`);
      for (const entry of result.caughtUp || []) {
        console.log(`  ${entry.ok ? '✓' : '✗'} ${entry.name} — ${entry.detail ?? ''}`);
      }
      break;
    }

    case 'set': {
      if (!args.at) throw new Error('Pass --at <ISO datetime>.');
      const result = await call(token, '/clock/set', 'POST', { target: args.at });
      console.log(`Simulated now: ${result.simulatedNow} (${result.offsetLabel})`);
      break;
    }

    case 'reset': {
      const result = await call(token, '/clock/reset', 'POST');
      console.log(`Clock reset. Simulated now: ${result.simulatedNow}`);
      break;
    }

    case 'tick': {
      const result = await call(token, '/tick', 'POST');
      for (const entry of result.caughtUp || []) {
        console.log(`  ${entry.ok ? '✓' : '✗'} ${entry.name} — ${entry.detail ?? ''}`);
      }
      break;
    }

    case 'state':
      console.log(JSON.stringify(await call(token, '/state'), null, 2));
      break;

    case 'actors': {
      const actors = await call(token, '/actors');
      for (const actor of actors) {
        console.log(
          `${actor.role.padEnd(7)} ${actor.email.padEnd(32)} ${actor.password}  ${actor.registrationStatus}`,
        );
      }
      break;
    }

    case 'seed': {
      if (!args.tag) throw new Error('Pass --tag <run-tag>.');
      const run = await call(token, '/runs', 'POST', {
        tag: args.tag,
        dryRun: args.dryRun === true,
        ...(args.seed ? { seed: Number(args.seed) } : {}),
        ...(args.daysBack ? { daysBack: Number(args.daysBack) } : {}),
        ...(args.daysForward ? { daysForward: Number(args.daysForward) } : {}),
        ...(args.members ? { memberCount: Number(args.members) } : {}),
        ...(args.perDay ? { ordersPerDay: Number(args.perDay) } : {}),
      });
      console.log(`Run ${run.id} started (tag ${run.tag}).\n`);
      await pollRun(token, run.id);
      break;
    }

    case 'teardown': {
      if (!args.tag) throw new Error('Pass --tag <run-tag>.');
      const result = await call(token, '/teardown', 'POST', {
        tag: args.tag,
        confirmTag: args.tag,
      });
      console.log(`Deleted ${result.total} row(s) tagged "${result.tag}":`);
      for (const [table, count] of Object.entries(result.counts)) {
        if (count > 0) console.log(`  ${table}: ${count}`);
      }
      break;
    }

    default:
      throw new Error(`Unknown command "${command}". Try: node scripts/simulate.js help`);
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
