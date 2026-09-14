#!/usr/bin/env node
/**
 * Exports one CSV per objective: one row per individual test result.
 *
 *   node qa/scripts/export-evidence.mjs --run objdoc
 *   node qa/scripts/export-evidence.mjs --run objdoc --out somewhere/else
 *
 * These CSVs are the evidence behind the per-objective documents in
 * qa/objectives/. Every count quoted in prose there comes from here,
 * so the two cannot drift: regenerate and the numbers move together.
 *
 * Two layers feed in and they carry different granularity, which the `layer`
 * column records rather than papering over:
 *
 *   api     one row per assertion. RX-O2-TC-04 contributes 126 rows, one per
 *           role/route pair, each with what was expected and what happened.
 *   python  one row per test function. pytest's JUnit XML reports pass/fail
 *           per test, not per assertion inside it, so a test that checks
 *           thirty seeded scenarios arrives as a single row. The scenario
 *           count lives in the test's own printed output, not here.
 */

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const QA_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');

function option(name, fallback) {
  const index = process.argv.indexOf(`--${name}`);
  return index === -1 ? fallback : process.argv[index + 1];
}

/** RFC 4180: quote when the value holds a comma, quote or newline. */
function csvCell(value) {
  const text = String(value ?? '');
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

function csvRow(values) {
  return values.map(csvCell).join(',');
}

const HEADER = [
  'objective',
  'case_id',
  'case_title',
  'layer',
  'trial',
  'description',
  'expected',
  'actual',
  'verdict',
];

function objectiveOf(caseId) {
  return Number(caseId.match(/RX-O(\d+)-/)?.[1] ?? 0);
}

function readApi(path) {
  const run = JSON.parse(readFileSync(path, 'utf8'));
  const rows = [];

  for (const result of run.results) {
    if (result.checks.length === 0) {
      // A case that produced no assertions still deserves a row: an empty
      // section in the evidence is indistinguishable from a case nobody wrote,
      // and "not run" is a finding in its own right.
      rows.push({
        objective: result.objective,
        case_id: result.id,
        case_title: result.title,
        layer: 'api',
        trial: 0,
        description: result.skippedBecause ?? result.error ?? 'no assertions produced',
        expected: result.expects,
        actual: '',
        verdict: result.verdict === 'skip' ? 'not run' : result.verdict,
      });
      continue;
    }

    result.checks.forEach((check, index) => {
      rows.push({
        objective: result.objective,
        case_id: result.id,
        case_title: result.title,
        layer: 'api',
        trial: index + 1,
        description: check.what,
        expected: check.expected ?? '',
        actual: check.actual ?? '',
        verdict: check.pass ? 'pass' : 'fail',
      });
    });
  }

  return { rows, run };
}

function readJunit(path) {
  const xml = readFileSync(path, 'utf8');
  const rows = [];

  // Split on <testcase boundaries: a lazy match to the first "/>" ends on the
  // self-closing <property/> carrying the case id and hides every <failure>.
  const blocks = xml
    .split(/<testcase\b/)
    .slice(1)
    .map((chunk) => {
      const end = chunk.indexOf('</testsuite>');
      return end === -1 ? chunk : chunk.slice(0, end);
    });

  const counters = new Map();

  for (const block of blocks) {
    const name = block.match(/\bname="([^"]*)"/)?.[1] ?? 'unknown';
    const caseId = block.match(/<property name="case_id" value="([^"]*)"/)?.[1] ?? 'UNTAGGED';

    let verdict = 'pass';
    let actual = '';
    if (/<failure\b/.test(block)) {
      verdict = 'fail';
      actual = (block.match(/<failure[^>]*message="([^"]*)"/)?.[1] ?? '')
        .replace(/&quot;/g, '"')
        .replace(/&#10;/g, ' ')
        .replace(/&amp;/g, '&')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .slice(0, 300);
    } else if (/<error\b/.test(block)) {
      verdict = 'error';
    } else if (/<skipped\b/.test(block)) {
      verdict = 'not run';
      actual = block.match(/<skipped[^>]*message="([^"]*)"/)?.[1] ?? '';
    }

    const next = (counters.get(caseId) ?? 0) + 1;
    counters.set(caseId, next);

    rows.push({
      objective: objectiveOf(caseId),
      case_id: caseId,
      case_title: name.replace(/_/g, ' ').replace(/^test /, ''),
      layer: 'python',
      trial: next,
      description: name,
      expected: 'the assertions inside this test hold',
      actual,
      verdict,
    });
  }

  return rows;
}

function main() {
  const runId = option('run', 'objdoc');
  const outDir = resolve(QA_ROOT, option('out', 'objectives/data'));

  const { rows: apiRows, run } = readApi(resolve(QA_ROOT, 'results', `${runId}-api.json`));
  const pythonRows = readJunit(resolve(QA_ROOT, 'results', `${runId}-python.xml`));
  const all = [...apiRows, ...pythonRows];

  mkdirSync(outDir, { recursive: true });

  const byObjective = new Map();
  for (const row of all) {
    const bucket = byObjective.get(row.objective) ?? [];
    bucket.push(row);
    byObjective.set(row.objective, bucket);
  }

  const summary = [];

  for (const objective of [...byObjective.keys()].sort((a, b) => a - b)) {
    const rows = byObjective
      .get(objective)
      .sort((a, b) => a.case_id.localeCompare(b.case_id) || a.trial - b.trial);

    const file = resolve(outDir, `objective-${String(objective).padStart(2, '0')}.csv`);
    writeFileSync(
      file,
      [csvRow(HEADER), ...rows.map((r) => csvRow(HEADER.map((h) => r[h])))].join('\n') + '\n',
    );

    const counted = rows.filter((r) => r.verdict === 'pass' || r.verdict === 'fail');
    const passed = counted.filter((r) => r.verdict === 'pass').length;
    const notRun = rows.filter((r) => r.verdict === 'not run').length;

    summary.push({ objective, total: counted.length, passed, failed: counted.length - passed, notRun });
    console.log(
      `  objective ${String(objective).padStart(2)}  ${String(counted.length).padStart(4)} results  ` +
        `${String(passed).padStart(4)} passed  ${String(counted.length - passed).padStart(3)} failed` +
        (notRun ? `  (${notRun} not run)` : ''),
    );
  }

  // One summary row per objective, for the master document's table.
  const summaryHeader = ['objective', 'results', 'passed', 'failed', 'pass_rate', 'not_run'];
  writeFileSync(
    resolve(outDir, 'summary.csv'),
    [
      csvRow(summaryHeader),
      ...summary.map((s) =>
        csvRow([
          s.objective,
          s.total,
          s.passed,
          s.failed,
          s.total ? `${((s.passed / s.total) * 100).toFixed(2)}%` : '',
          s.notRun,
        ]),
      ),
    ].join('\n') + '\n',
  );

  // What produced these CSVs, recorded next to them. The workbook's cover
  // sheet used to carry a hand-typed run id and target, which is a label that
  // silently goes stale the moment evidence is regenerated from a different
  // run -- a report claiming one environment while holding numbers measured in
  // another. Written here so the two cannot disagree.
  writeFileSync(
    resolve(outDir, 'run-meta.json'),
    JSON.stringify(
      { runId: run.runId, baseUrl: run.baseUrl, startedAt: run.startedAt },
      null,
      2,
    ) + '\n',
  );

  const total = summary.reduce((sum, s) => sum + s.total, 0);
  const passed = summary.reduce((sum, s) => sum + s.passed, 0);
  console.log(
    `\n  ${passed}/${total} results across ${summary.length} objectives` +
      `\n  run ${run.runId} against ${run.baseUrl}, ${run.startedAt}` +
      `\n  written to ${outDir.replace(resolve(QA_ROOT, '..'), '.')}\n`,
  );
}

main();
