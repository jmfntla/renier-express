import { AsyncLocalStorage } from 'async_hooks';

export interface RequestContextState {
  testRunId?: string;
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
