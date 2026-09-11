/**
 * Run output, in three shapes:
 *   - a console summary, for the person watching the run
 *   - JSON, for the aggregator that merges this with the Maestro and Python layers
 *   - Markdown, which is what goes into the paper's appendix unedited
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import type { CaseResult, SuiteConfig, Verdict } from './registry.ts';

const MARK: Record<Verdict, string> = { pass: 'PASS', fail: 'FAIL', skip: 'SKIP', error: 'ERR ' };
const COLOR: Record<Verdict, string> = {
  pass: '\x1b[32m',
  fail: '\x1b[31m',
  skip: '\x1b[33m',
  error: '\x1b[35m',
};
const RESET = '\x1b[0m';
const DIM = '\x1b[2m';

const useColor = process.stdout.isTTY && !process.env.NO_COLOR;
const paint = (text: string, code: string) => (useColor ? `${code}${text}${RESET}` : text);

export interface RunSummary {
  runId: string;
  baseUrl: string;
  startedAt: string;
  finishedAt: string;
  durationMs: number;
  counts: Record<Verdict, number>;
  checksTotal: number;
  checksFailed: number;
  results: CaseResult[];
}

export function summarize(
  results: CaseResult[],
  config: SuiteConfig,
  startedAt: Date,
): RunSummary {
  const counts: Record<Verdict, number> = { pass: 0, fail: 0, skip: 0, error: 0 };
  let checksTotal = 0;
  let checksFailed = 0;
  for (const result of results) {
    counts[result.verdict] += 1;
    checksTotal += result.checks.length;
    checksFailed += result.failedChecks.length;
  }
  const finished = new Date();
  return {
    runId: config.runId,
    baseUrl: config.baseUrl,
    startedAt: startedAt.toISOString(),
    finishedAt: finished.toISOString(),
    durationMs: finished.getTime() - startedAt.getTime(),
    counts,
    checksTotal,
    checksFailed,
    results,
  };
}

/** How many failing checks to print per case before truncating. */
const FAILURE_DETAIL_LIMIT = 12;

export function printConsole(summary: RunSummary): void {
  const byObjective = new Map<number, CaseResult[]>();
  for (const result of summary.results) {
    const bucket = byObjective.get(result.objective) ?? [];
    bucket.push(result);
    byObjective.set(result.objective, bucket);
  }

  console.log();
  console.log(paint(`  Renier Express — objective verification run`, '\x1b[1m'));
  console.log(paint(`  ${summary.baseUrl}`, DIM));
  console.log(paint(`  run id ${summary.runId}`, DIM));
  console.log();

  for (const objective of [...byObjective.keys()].sort((a, b) => a - b)) {
    console.log(paint(`  Objective ${objective}`, '\x1b[1m'));
    for (const result of byObjective.get(objective) ?? []) {
      const mark = paint(MARK[result.verdict], COLOR[result.verdict]);
      const checkCount =
        result.checks.length > 0
          ? paint(
              ` ${result.checks.length - result.failedChecks.length}/${result.checks.length} checks`,
              DIM,
            )
          : '';
      const timing = paint(` ${result.durationMs}ms`, DIM);
      console.log(`    ${mark}  ${result.id.padEnd(14)} ${result.title}${checkCount}${timing}`);

      if (result.skippedBecause) {
        console.log(paint(`          ${result.skippedBecause}`, DIM));
      }
      if (result.error) {
        console.log(paint(`          ${result.error}`, COLOR.error));
      }
      for (const failure of result.failedChecks.slice(0, FAILURE_DETAIL_LIMIT)) {
        console.log(paint(`          ✗ ${failure.what}`, COLOR.fail));
        if (failure.expected !== undefined || failure.actual !== undefined) {
          console.log(
            paint(`            expected ${failure.expected} · got ${failure.actual}`, DIM),
          );
        }
      }
      if (result.failedChecks.length > FAILURE_DETAIL_LIMIT) {
        console.log(
          paint(
            `          … and ${result.failedChecks.length - FAILURE_DETAIL_LIMIT} more (see the JSON report)`,
            DIM,
          ),
        );
      }
    }
    console.log();
  }

  const { pass, fail, skip, error } = summary.counts;
  const parts = [
    paint(`${pass} passed`, COLOR.pass),
    fail ? paint(`${fail} failed`, COLOR.fail) : null,
    error ? paint(`${error} errored`, COLOR.error) : null,
    skip ? paint(`${skip} skipped`, COLOR.skip) : null,
  ].filter(Boolean);

  console.log(`  ${parts.join(paint(' · ', DIM))}`);
  console.log(
    paint(
      `  ${summary.checksTotal - summary.checksFailed}/${summary.checksTotal} assertions · ${Math.round(summary.durationMs / 100) / 10}s`,
      DIM,
    ),
  );
  console.log();
}

export function writeJson(summary: RunSummary, path: string): void {
  const full = resolve(path);
  mkdirSync(dirname(full), { recursive: true });
  writeFileSync(full, JSON.stringify(summary, null, 2));
}

export function writeMarkdown(summary: RunSummary, path: string): void {
  const full = resolve(path);
  mkdirSync(dirname(full), { recursive: true });

  const rows = summary.results.map((result) => {
    const verdict = result.verdict === 'pass' ? 'Pass' : result.verdict === 'fail' ? '**Fail**' : result.verdict === 'skip' ? 'Skipped' : '**Error**';
    const checks = result.checks.length
      ? `${result.checks.length - result.failedChecks.length}/${result.checks.length}`
      : '—';
    return `| ${result.id} | ${result.title} | ${checks} | ${verdict} |`;
  });

  const failures = summary.results
    .filter((result) => result.failedChecks.length > 0 || result.error)
    .map((result) => {
      const lines = [`### ${result.id} — ${result.title}`, '', `Expected: ${result.expects}`, ''];
      if (result.error) lines.push(`Error: \`${result.error}\``, '');
      for (const failure of result.failedChecks) {
        lines.push(`- ${failure.what}`);
        if (failure.expected !== undefined) {
          lines.push(`  - expected \`${failure.expected}\`, got \`${failure.actual}\``);
        }
      }
      return lines.join('\n');
    });

  const body = [
    `# Objective verification run — API layer`,
    '',
    `| | |`,
    `|---|---|`,
    `| Run id | \`${summary.runId}\` |`,
    `| Target | ${summary.baseUrl} |`,
    `| Started | ${summary.startedAt} |`,
    `| Duration | ${Math.round(summary.durationMs / 1000)}s |`,
    `| Cases | ${summary.counts.pass} passed, ${summary.counts.fail} failed, ${summary.counts.error} errored, ${summary.counts.skip} skipped |`,
    `| Assertions | ${summary.checksTotal - summary.checksFailed} of ${summary.checksTotal} passed |`,
    '',
    '## Results',
    '',
    '| Case | Title | Checks | Verdict |',
    '|---|---|---|---|',
    ...rows,
    '',
    ...(failures.length ? ['## Failures', '', ...failures] : ['All executed cases passed.']),
    '',
  ].join('\n');

  writeFileSync(full, body);
}
