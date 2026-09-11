/**
 * Merges every layer's results into one table, keyed by the objective
 * verification plan's case ids.
 *
 *   npm run aggregate
 *   npm run aggregate -- --api results/defense-api.json --junit results/python.xml
 *
 * This is the artifact the paper's appendix wants: one row per case, the
 * verdict, and which layer produced it. Nothing here re-runs anything - it
 * reads what the layers already wrote, so the appendix can be regenerated
 * without a live environment.
 */

import { readFileSync, writeFileSync, readdirSync, mkdirSync, statSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const QA_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const RESULTS = resolve(QA_ROOT, 'results');

type Verdict = 'pass' | 'fail' | 'skip' | 'error';

interface Row {
  caseId: string;
  objective: number;
  title: string;
  verdict: Verdict;
  layer: 'API' | 'Python' | 'Device';
  detail: string;
}

function option(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index === -1 ? undefined : process.argv[index + 1];
}

function newest(suffix: string): string | undefined {
  try {
    // By modification time, not name: run ids are base36 timestamps that sort
    // lexicographically most of the time, and "most of the time" is how an
    // appendix ends up quoting the wrong run.
    const files = readdirSync(RESULTS)
      .filter((name) => name.endsWith(suffix))
      .map((name) => {
        const path = resolve(RESULTS, name);
        return { path, mtime: statSync(path).mtimeMs };
      })
      .sort((a, b) => a.mtime - b.mtime);
    return files.at(-1)?.path;
  } catch {
    return undefined;
  }
}

/** Objective number from a case id like RX-O10-TC-03. */
function objectiveOf(caseId: string): number {
  return Number(caseId.match(/RX-O(\d+)-/)?.[1] ?? 0);
}

function readApi(path: string): Row[] {
  const summary = JSON.parse(readFileSync(path, 'utf8')) as {
    results: Array<{
      id: string;
      objective: number;
      title: string;
      verdict: Verdict;
      checks: unknown[];
      failedChecks: unknown[];
      skippedBecause?: string;
      error?: string;
    }>;
  };

  return summary.results.map((result) => ({
    caseId: result.id,
    objective: result.objective,
    title: result.title,
    verdict: result.verdict,
    layer: 'API' as const,
    detail:
      result.verdict === 'skip'
        ? (result.skippedBecause ?? '')
        : result.error
          ? result.error
          : `${result.checks.length - result.failedChecks.length}/${result.checks.length} checks`,
  }));
}

/**
 * pytest's JUnit XML. Parsed with regex rather than an XML library: the shape
 * is fixed, the file is ours, and a dependency for one format is not worth it.
 */
function readJunit(path: string): Row[] {
  const xml = readFileSync(path, 'utf8');
  const rows: Row[] = [];

  // Split on <testcase boundaries rather than matching to the first "/>".
  //
  // A lazy match for `/>` ends on the self-closing <property/> that carries the
  // case id, truncating the block before its <failure> element - so every
  // failing test reads as a pass, which is the single worst way for a QA
  // report to be wrong.
  const testcases = xml
    .split(/<testcase\b/)
    .slice(1)
    .map((chunk) => {
      const end = chunk.indexOf('</testsuite>');
      return end === -1 ? chunk : chunk.slice(0, end);
    });

  for (const block of testcases) {
    const name = block.match(/\bname="([^"]*)"/)?.[1] ?? 'unknown';
    const classname = block.match(/\bclassname="([^"]*)"/)?.[1] ?? '';
    const caseId =
      block.match(/<property name="case_id" value="([^"]*)"/)?.[1] ??
      `UNTAGGED:${classname}.${name}`;

    let verdict: Verdict = 'pass';
    let detail = '';
    if (/<failure\b/.test(block)) {
      verdict = 'fail';
      detail = (block.match(/<failure[^>]*message="([^"]*)"/)?.[1] ?? '')
        .replace(/&quot;/g, '"')
        .replace(/&#10;/g, ' ')
        .slice(0, 160);
    } else if (/<error\b/.test(block)) {
      verdict = 'error';
    } else if (/<skipped\b/.test(block)) {
      verdict = 'skip';
      detail = block.match(/<skipped[^>]*message="([^"]*)"/)?.[1] ?? '';
    }

    rows.push({
      caseId,
      objective: objectiveOf(caseId),
      title: name.replace(/_/g, ' ').replace(/^test /, ''),
      verdict,
      layer: 'Python',
      detail,
    });
  }
  return rows;
}

/**
 * Collapses the several pytest functions that share one case id into a single
 * row: the worst verdict wins, because a case is only met if everything under
 * it held.
 */
function collapse(rows: Row[]): Row[] {
  const order: Record<Verdict, number> = { error: 0, fail: 1, skip: 2, pass: 3 };
  const byCase = new Map<string, Row[]>();
  for (const row of rows) {
    const bucket = byCase.get(row.caseId) ?? [];
    bucket.push(row);
    byCase.set(row.caseId, bucket);
  }

  return [...byCase.entries()].map(([caseId, group]) => {
    const worst = group.reduce((a, b) => (order[a.verdict] <= order[b.verdict] ? a : b));
    const counts = group.length > 1 ? ` (${group.length} tests)` : '';
    return { ...worst, caseId, detail: `${worst.detail}${counts}` };
  });
}

function main(): void {
  const apiPath = option('api') ?? newest('-api.json');
  const junitPath = option('junit') ?? newest('.xml');

  const rows: Row[] = [];
  const sources: string[] = [];

  if (apiPath) {
    rows.push(...readApi(apiPath));
    sources.push(`API layer: ${apiPath.replace(QA_ROOT, 'qa')}`);
  }
  if (junitPath) {
    rows.push(...collapse(readJunit(junitPath)));
    sources.push(`Python layer: ${junitPath.replace(QA_ROOT, 'qa')}`);
  }

  if (rows.length === 0) {
    console.error(
      '\n  Nothing to aggregate. Run the layers first:\n' +
        '    npm run qa\n' +
        '    cd python && ../../backend/python/.venv/bin/python -m pytest --junit-xml=../results/python.xml\n',
    );
    process.exit(2);
  }

  rows.sort((a, b) => a.objective - b.objective || a.caseId.localeCompare(b.caseId));

  const mark: Record<Verdict, string> = {
    pass: 'Pass',
    fail: '**Fail**',
    skip: 'Not run',
    error: '**Error**',
  };

  const counts = rows.reduce(
    (acc, row) => ({ ...acc, [row.verdict]: (acc[row.verdict] ?? 0) + 1 }),
    {} as Record<Verdict, number>,
  );

  const lines = [
    '# Objective verification — consolidated results',
    '',
    `Generated ${new Date().toISOString()}`,
    '',
    ...sources.map((source) => `- ${source}`),
    '',
    `**${counts.pass ?? 0} passed · ${counts.fail ?? 0} failed · ` +
      `${counts.error ?? 0} errored · ${counts.skip ?? 0} not run** ` +
      `across ${rows.length} cases.`,
    '',
    'A case marked "Not run" is neither a pass nor a failure: either it writes',
    'data and the run was read-only, or its precondition was not met. The',
    'reason is in the Detail column.',
    '',
  ];

  let currentObjective = -1;
  for (const row of rows) {
    if (row.objective !== currentObjective) {
      currentObjective = row.objective;
      lines.push('', `## Objective ${currentObjective}`, '', '| Case | Layer | Verdict | Detail |', '|---|---|---|---|');
    }
    const detail = row.detail.replace(/\|/g, '\\|').slice(0, 150);
    lines.push(`| \`${row.caseId}\` | ${row.layer} | ${mark[row.verdict]} | ${detail} |`);
  }
  lines.push('');

  mkdirSync(RESULTS, { recursive: true });
  const out = resolve(RESULTS, 'consolidated.md');
  writeFileSync(out, lines.join('\n'));

  console.log(`\n  ${rows.length} cases across ${sources.length} layer(s)`);
  console.log(
    `  ${counts.pass ?? 0} passed · ${counts.fail ?? 0} failed · ` +
      `${counts.error ?? 0} errored · ${counts.skip ?? 0} not run`,
  );
  console.log(`\n  written: qa/results/consolidated.md\n`);
}

main();
