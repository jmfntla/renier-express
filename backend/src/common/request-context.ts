import { AsyncLocalStorage } from 'async_hooks';

export interface RequestContextState {
  testRunId?: string;
  /**
   * Set only by the scenario seeder, never from a header.
   *
   * A couple of business rules have to bend for seeding — the seeder books
   * "today" for a simulated day, and books intra-day insertions past the
   * cutoff — and they used to bend for `testRunId` instead, because in tagged
   * mode the two are the same thing. They are not the same thing: once a run
   * can write untagged rows, keying the exemption off the tag means the seeder
   * silently cannot book a single same-day order, and every settled day,
   * batch and proof of delivery it would have produced quietly does not
   * happen.
   *
   * Unreachable from outside the process on purpose. The tag arrives on a
   * header, so keying a cutoff exemption off it let any caller grant itself
   * one; this flag has no such path in.
   */
  seeding?: boolean;
}

const storage = new AsyncLocalStorage<RequestContextState>();

export function runWithRequestContext<T>(
  state: RequestContextState,
  callback: () => T,
): T {
  return storage.run(state, callback);
}

export function getRequestContext(): RequestContextState | undefined {
  return storage.getStore();
}

export function getCurrentTestRunId(): string | undefined {
  return getRequestContext()?.testRunId;
}

/** True while the scenario seeder is writing. See {@link RequestContextState}. */
export function isSeedingRun(): boolean {
  return getRequestContext()?.seeding === true;
}

export function withRequestTestRunId<T extends { testRunId?: string }>(
  input: T,
): T {
  if (input.testRunId !== undefined) {
    return input;
  }

  const testRunId = getCurrentTestRunId();
  if (!testRunId) {
    return input;
  }

  return {
    ...input,
    testRunId,
  };
}
