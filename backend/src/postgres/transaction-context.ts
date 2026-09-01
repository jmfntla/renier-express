import { AsyncLocalStorage } from 'async_hooks';
import { PoolClient } from 'pg';

/**
 * Carries the active transaction's client for the duration of a request.
 *
 * Repositories keep taking `PgService` and stay unaware of transactions;
 * `PgService.query` transparently routes to this client when one is present.
 * That is what lets an existing multi-step service method become atomic by
 * being wrapped, with no signature changes at any of its call sites.
 */
const storage = new AsyncLocalStorage<{ client: PoolClient }>();

export function runInTransactionContext<T>(
  client: PoolClient,
  callback: () => Promise<T>,
): Promise<T> {
  return storage.run({ client }, callback);
}

export function getTransactionClient(): PoolClient | undefined {
  return storage.getStore()?.client;
}
