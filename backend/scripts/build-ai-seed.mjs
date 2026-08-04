// Build the AI training seed that ships with the backend.
//
// Reads the synthetic operations dataset (one row per delivered parcel) and
// projects each row to EXACTLY the 10 fields accepted by ImportTrainingRowDto.
// The global ValidationPipe runs with { whitelist: true, forbidNonWhitelisted:
// true }, so any extra field (transactionId, sellerId, rainClass, ...) would be
// rejected — we strip them here and at the seeder.
//
// Usage:
//   node scripts/build-ai-seed.mjs [sourceJsonPath]
//
// Default source is the sibling synthetic-data repo; the projected result is
// written to backend/data/ai-training-seed.json (committed, self-contained).

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const backendRoot = resolve(__dirname, '..');

const DEFAULT_SOURCE = resolve(
  backendRoot,
  '..',
  '..',
  'renier-express-syntheticData-v2',
  'synthetic_deliveries.json',
);

const sourcePath = process.argv[2] ? resolve(process.argv[2]) : DEFAULT_SOURCE;
const outPath = join(backendRoot, 'data', 'ai-training-seed.json');

// Whitelisted DTO fields with their coercion. Missing/invalid -> omitted
// (bookingDate is the only required field).
const asInt = (v) => (v === null || v === undefined ? undefined : Math.trunc(Number(v)));
const asNum = (v) => (v === null || v === undefined ? undefined : Number(v));
const asStr = (v) => (v === null || v === undefined ? undefined : String(v));

function projectRow(r) {
  const out = {
    orderId: asStr(r.orderId),
    bookingDate: asStr(r.bookingDate),
    bookingCountForDate: asInt(r.bookingCountForDate),
    distanceKm: asNum(r.distanceKm),
    dayOfWeek: asInt(r.dayOfWeek),
    hourOfDay: asInt(r.hourOfDay),
    areaCluster: asInt(r.areaCluster),
    batchSize: asInt(r.batchSize),
    stopSequencePosition: asInt(r.stopSequencePosition),
    actualDeliveryDurationMinutes: asNum(r.actualDeliveryDurationMinutes),
  };
  // Drop undefined keys so the payload stays clean.
  for (const k of Object.keys(out)) if (out[k] === undefined) delete out[k];
  return out;
}

function main() {
  const raw = JSON.parse(readFileSync(sourcePath, 'utf-8'));
  const rows = Array.isArray(raw) ? raw : raw.rows;
  if (!Array.isArray(rows)) {
    throw new Error(`Expected an array or { rows: [...] } in ${sourcePath}`);
  }

  const projected = rows
    .filter((r) => r && /^\d{4}-\d{2}-\d{2}$/.test(String(r.bookingDate ?? '')))
    .map(projectRow);

  const withTarget = projected.filter(
    (r) => typeof r.actualDeliveryDurationMinutes === 'number' && r.actualDeliveryDurationMinutes > 0,
  ).length;
  const uniqueDays = new Set(projected.map((r) => r.bookingDate)).size;

  const seed = {
    // Bump `version` whenever the projected rows change; the seeder re-imports
    // when the persisted `ai_dataset_seeded` marker differs from this value.
    version: `synthetic-v${raw?.meta?.version ?? 'x'}-${projected.length}`,
    generatedAt: new Date().toISOString(),
    source: 'synthetic_deliveries.json (generate_synthetic_deliveries.py)',
    rowCount: projected.length,
    uniqueDays,
    rowsWithDurationTarget: withTarget,
    rows: projected,
  };

  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, JSON.stringify(seed));

  console.log(`Read ${rows.length} source rows from ${sourcePath}`);
  console.log(`Wrote ${projected.length} projected rows -> ${outPath}`);
  console.log(`  version: ${seed.version}`);
  console.log(`  uniqueDays: ${uniqueDays} (Prophet needs >= 90)`);
  console.log(`  rowsWithDurationTarget: ${withTarget} (XGBoost needs >= 200)`);
}

main();
