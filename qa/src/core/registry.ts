/**
 * Test case registry.
 *
 * Every case carries the ID from the objective verification plan, so the run
 * output can be pasted into the paper's appendix without re-keying anything.
 * A case returns checks rather than throwing, so one case can report several
 * assertions (the access matrix reports one per role/route pair) and a single
 * failure does not hide the ones behind it.
 */

import type { ApiClient } from './http.ts';

export type Verdict = 'pass' | 'fail' | 'skip' | 'error';

export interface Check {
  /** What this specific assertion was checking, in plain words. */
  what: string;
  pass: boolean;
  /** What the system actually did - only rendered when the check fails. */
  actual?: string;
  expected?: string;
}

export interface CaseContext {
  api: ApiClient;
  config: SuiteConfig;
  /** Values published by earlier cases in the same run (ids, tokens, dates). */
  shared: Map<string, unknown>;
  log: (message: string) => void;
}

/**
 * Thrown by a case that cannot run for want of a precondition - no booking
 * exists to test isolation against, no rider is out for delivery yet.
 *
 * This is deliberately distinct from a failure. "The environment had nothing
 * to test" and "the system behaved wrongly" must never share a verdict, or the
 * report stops meaning anything.
 */
export class Unmet extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = 'Unmet';
  }
}

/** Aborts the current case as skipped, with the reason shown in the report. */
export function needs(reason: string): never {
  throw new Unmet(reason);
}

export interface TestCase {
  /** e.g. "RX-O2-TC-04" - must match the objective verification plan. */
  id: string;
  objective: number;
  title: string;
  /** The condition the plan says makes this a pass. */
  expects: string;
  /** Cases that must pass first; skipped if a dependency failed. */
  needs?: string[];
  /** Set when the case writes data to the environment. */
  mutates?: boolean;
  run: (context: CaseContext) => Promise<Check[]>;
}

export interface SuiteConfig {
  baseUrl: string;
  runId: string;
  accounts: Record<'admin' | 'member' | 'rider', { email: string; password: string }>;
  /** Allow cases that create data on the target environment. */
  allowMutations: boolean;
}

export interface CaseResult {
  id: string;
  objective: number;
  title: string;
  expects: string;
  verdict: Verdict;
  checks: Check[];
  failedChecks: Check[];
  durationMs: number;
  error?: string;
  skippedBecause?: string;
  logs: string[];
}

const registry: TestCase[] = [];

export function defineCase(testCase: TestCase): void {
  if (registry.some((existing) => existing.id === testCase.id)) {
    throw new Error(`Duplicate test case id: ${testCase.id}`);
  }
  registry.push(testCase);
}

export function allCases(): readonly TestCase[] {
  return registry;
}

/** Convenience for the common "one assertion" case. */
export function check(what: string, pass: boolean, detail?: { actual?: string; expected?: string }): Check {
  return { what, pass, ...detail };
}

export async function runCases(
  cases: readonly TestCase[],
  context: Omit<CaseContext, 'log'>,
): Promise<CaseResult[]> {
  const results: CaseResult[] = [];
  const verdicts = new Map<string, Verdict>();

  for (const testCase of cases) {
    const blockedBy = (testCase.needs ?? []).find(
      (id) => verdicts.has(id) && verdicts.get(id) !== 'pass',
    );
    if (blockedBy) {
      const result: CaseResult = {
        id: testCase.id,
        objective: testCase.objective,
        title: testCase.title,
        expects: testCase.expects,
        verdict: 'skip',
        checks: [],
        failedChecks: [],
        durationMs: 0,
        skippedBecause: `depends on ${blockedBy}, which did not pass`,
        logs: [],
      };
      verdicts.set(testCase.id, 'skip');
      results.push(result);
      continue;
    }

    if (testCase.mutates && !context.config.allowMutations) {
      const result: CaseResult = {
        id: testCase.id,
        objective: testCase.objective,
        title: testCase.title,
        expects: testCase.expects,
        verdict: 'skip',
        checks: [],
        failedChecks: [],
        durationMs: 0,
        skippedBecause: 'writes data; re-run with --allow-mutations',
        logs: [],
      };
      verdicts.set(testCase.id, 'skip');
      results.push(result);
      continue;
    }

    const logs: string[] = [];
    const started = performance.now();
    let checks: Check[] = [];
    let verdict: Verdict = 'pass';
    let error: string | undefined;
    let unmet: string | undefined;

    try {
      checks = await testCase.run({ ...context, log: (message) => logs.push(message) });
      verdict = checks.length === 0 || checks.some((item) => !item.pass) ? 'fail' : 'pass';
      if (checks.length === 0) {
        error = 'case produced no assertions';
      }
    } catch (thrown) {
      if (thrown instanceof Unmet) {
        verdict = 'skip';
        unmet = thrown.message;
      } else {
        verdict = 'error';
        error = thrown instanceof Error ? `${thrown.message}` : String(thrown);
      }
    }

    verdicts.set(testCase.id, verdict);
    results.push({
      id: testCase.id,
      objective: testCase.objective,
      title: testCase.title,
      expects: testCase.expects,
      verdict,
      checks,
      failedChecks: checks.filter((item) => !item.pass),
      durationMs: Math.round(performance.now() - started),
      error,
      skippedBecause: unmet,
      logs,
    });
  }

  return results;
}
