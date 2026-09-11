/**
 * Entry point for the API layer of the objective verification suite.
 *
 *   npm run qa                          every case, read-only
 *   npm run qa -- --objective 2         one objective
 *   npm run qa -- --only RX-O2-TC-04    one case
 *   npm run qa -- --allow-mutations     include cases that write data
 *
 * Target and credentials come from the environment (see qa/.env.example).
 * Nothing here defaults to a live URL: pointing a test run at the wrong host
 * should fail loudly, not quietly succeed somewhere it was not meant to.
 */

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ApiClient } from './core/http.ts';
import { allCases, runCases, type SuiteConfig } from './core/registry.ts';
import { printConsole, summarize, writeJson, writeMarkdown } from './core/report.ts';

// Cases self-register on import.
import './cases/o2-access.ts';
import './cases/o5-notifications.ts';
import './cases/o6-gps.ts';
import './cases/o7-verification.ts';
import './cases/o8-forecast.ts';
import './cases/o9-eta.ts';
import './cases/o10-dashboard.ts';

const HERE = dirname(fileURLToPath(import.meta.url));
const QA_ROOT = resolve(HERE, '..');

function loadEnvFile(): void {
  try {
    const text = readFileSync(resolve(QA_ROOT, '.env'), 'utf8');
    for (const line of text.split('\n')) {
      const match = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (!match || !match[1]) continue;
      if (process.env[match[1]] !== undefined) continue; // real env wins
      process.env[match[1]] = (match[2] ?? '').replace(/^["']|["']$/g, '');
    }
  } catch {
    // No .env file is fine as long as the variables come from the shell.
  }
}

function flag(name: string): boolean {
  return process.argv.includes(`--${name}`);
}

function option(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index === -1 ? undefined : process.argv[index + 1];
}

function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    console.error(`\n  Missing ${name}.`);
    console.error(`  Copy qa/.env.example to qa/.env and fill it in.\n`);
    process.exit(2);
  }
  return value;
}

async function main(): Promise<void> {
  loadEnvFile();

  const runId = option('run-id') ?? process.env.TEST_RUN_ID ?? `qa-${Date.now().toString(36)}`;
  const config: SuiteConfig = {
    baseUrl: required('QA_BASE_URL'),
    runId,
    accounts: {
      admin: { email: required('QA_ADMIN_EMAIL'), password: required('QA_ADMIN_PASSWORD') },
      member: { email: required('QA_MEMBER_EMAIL'), password: required('QA_MEMBER_PASSWORD') },
      rider: { email: required('QA_RIDER_EMAIL'), password: required('QA_RIDER_PASSWORD') },
    },
    allowMutations: flag('allow-mutations'),
  };

  const objective = option('objective');
  const only = option('only');
  let selected = [...allCases()];
  if (objective) {
    selected = selected.filter((item) => String(item.objective) === objective);
  }
  if (only) {
    const wanted = only.split(',').map((id) => id.trim().toUpperCase());
    selected = selected.filter((item) => wanted.includes(item.id.toUpperCase()));
  }

  if (selected.length === 0) {
    console.error(`\n  No cases matched. Registered: ${allCases().map((c) => c.id).join(', ')}\n`);
    process.exit(2);
  }

  const api = new ApiClient({
    baseUrl: config.baseUrl,
    runId: config.runId,
    // Opt-in only: see the note on ClientOptions.scoped. Tagged rows are
    // invisible to ordinary queries and are skipped by batch generation.
    scoped: flag('scoped'),
  });

  // Fail fast and clearly if the target is not reachable.
  const health = await api.request('GET', '/health');
  if (!health.ok) {
    console.error(`\n  ${config.baseUrl} is not answering /health (${health.status}).`);
    console.error(`  ${health.text.slice(0, 200)}\n`);
    process.exit(2);
  }

  const startedAt = new Date();
  const results = await runCases(selected, { api, config, shared: new Map() });
  const summary = summarize(results, config, startedAt);

  printConsole(summary);

  const stem = resolve(QA_ROOT, 'results', `${config.runId}-api`);
  writeJson(summary, `${stem}.json`);
  writeMarkdown(summary, `${stem}.md`);
  console.log(`  report: qa/results/${config.runId}-api.md\n`);

  const failed = summary.counts.fail + summary.counts.error;
  process.exit(failed > 0 ? 1 : 0);
}

main().catch((error) => {
  console.error(`\n  Suite could not run: ${error instanceof Error ? error.message : error}\n`);
  process.exit(2);
});
