/**
 * CLI for seeding and tearing down a target environment.
 *
 *   npm run seed
 *   npm run seed -- --stage batched
 *   npm run seed -- --teardown results/<run-id>-seed.json
 */

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ApiClient } from './core/http.ts';
import {
  seed,
  seedSameDayDelivery,
  teardown,
  writeManifest,
  readManifest,
  type Stage,
} from './seed/seed.ts';

const HERE = dirname(fileURLToPath(import.meta.url));
const QA_ROOT = resolve(HERE, '..');

function loadEnvFile(): void {
  try {
    const text = readFileSync(resolve(QA_ROOT, '.env'), 'utf8');
    for (const line of text.split('\n')) {
      const match = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (!match || !match[1] || process.env[match[1]] !== undefined) continue;
      process.env[match[1]] = (match[2] ?? '').replace(/^["']|["']$/g, '');
    }
  } catch {
    /* shell env is fine */
  }
}

function flagPresent(name: string): boolean {
  return process.argv.includes(`--${name}`);
}

function option(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index === -1 ? undefined : process.argv[index + 1];
}

function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    console.error(`\n  Missing ${name}. Fill in qa/.env.\n`);
    process.exit(2);
  }
  return value;
}

async function main(): Promise<void> {
  loadEnvFile();

  const baseUrl = required('QA_BASE_URL');
  const accounts = {
    admin: { email: required('QA_ADMIN_EMAIL'), password: required('QA_ADMIN_PASSWORD') },
    member: { email: required('QA_MEMBER_EMAIL'), password: required('QA_MEMBER_PASSWORD') },
    rider: { email: required('QA_RIDER_EMAIL'), password: required('QA_RIDER_PASSWORD') },
  };

  // Seeded rows must be real rows: see the note at the top of seed/seed.ts.
  const api = new ApiClient({ baseUrl, runId: 'seed', scoped: false });
  const log = (message: string) => console.log(`  ${message}`);

  const teardownPath = option('teardown');
  if (teardownPath) {
    const manifest = readManifest(teardownPath);
    console.log(`\n  Tearing down ${manifest.runId} on ${manifest.baseUrl}\n`);
    if (manifest.baseUrl !== baseUrl) {
      console.error(
        `  Refusing: the manifest was seeded against ${manifest.baseUrl}, ` +
          `but QA_BASE_URL is ${baseUrl}.\n`,
      );
      process.exit(2);
    }
    await teardown(api, manifest, accounts, log);
    console.log();
    return;
  }

  const runId = option('run-id') ?? `seed-${Date.now().toString(36)}`;
  const stage = (option('stage') ?? 'out_for_delivery') as Stage;
  const daysAhead = option('days-ahead') ? Number(option('days-ahead')) : undefined;

  console.log(`\n  Seeding ${baseUrl}`);
  console.log(`  run id ${runId} · target stage ${stage}\n`);

  const manifest = await seed({ api, accounts, runId, baseUrl, stage, daysAhead, log });

  // Objective 6 needs a delivery that is live TODAY; see seedSameDayDelivery.
  if (flagPresent('same-day')) {
    const sameDay = await seedSameDayDelivery({ api, accounts, runId, baseUrl, stage, log });
    if (sameDay.orderId) {
      manifest.orderIds.push(sameDay.orderId);
      manifest.liveOrderIds.push(sameDay.orderId);
    }
    manifest.batchIds.push(...sameDay.batchIds);
    manifest.notes.push(...sameDay.notes);
  }

  const path = writeManifest(manifest);

  console.log();
  console.log(`  stage reached : ${manifest.stage}`);
  console.log(`  delivery date : ${manifest.deliveryDate}`);
  console.log(`  orders        : ${manifest.orderIds.length}`);
  console.log(`  batches       : ${manifest.batchIds.length}`);
  console.log(`  out for del.  : ${manifest.liveOrderIds.length}`);
  if (manifest.notes.length) {
    console.log(`\n  notes:`);
    for (const note of manifest.notes) console.log(`    - ${note}`);
  }
  console.log(`\n  manifest: ${path.replace(QA_ROOT, 'qa')}`);
  console.log(`  teardown: npm run seed -- --teardown ${path.replace(QA_ROOT + '/', '')}\n`);
}

main().catch((error) => {
  console.error(`\n  Seeding failed: ${error instanceof Error ? error.message : error}\n`);
  process.exit(1);
});
