import { getCurrentTestRunId } from './request-context';

/**
 * Simulation rows carry a `testRunId`; real rows do not. A request that carries
 * `x-test-run-id` sees only its own run, and an ordinary request sees only the
 * real rows. Applying this everywhere a list is read is what keeps counters
 * honest: batching already ignores tagged stops, so any screen that counts them
 * shows the admin work that batching will never do.
 */
export function isInCurrentTestRunScope(row: { testRunId?: string }): boolean {
  const currentTestRunId = getCurrentTestRunId();
  return currentTestRunId ? row.testRunId === currentTestRunId : !row.testRunId;
}

export function scopeToCurrentTestRun<T extends { testRunId?: string }>(
  rows: T[],
): T[] {
  return rows.filter((row) => isInCurrentTestRunScope(row));
}
