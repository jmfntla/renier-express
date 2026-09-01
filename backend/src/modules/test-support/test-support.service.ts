import { Injectable, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { PgService } from '../../postgres/pg.service';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';

interface ResetCounts {
  aiTrainingData: number;
  proofOfDelivery: number;
  proofOfPickup: number;
  ratings: number;
  orderStatusHistory: number;
  notifications: number;
  riderLocations: number;
  deviceTokens: number;
  remittances: number;
  stops: number;
  batches: number;
  orders: number;
  profiles: number;
}

export interface TestResetResult {
  ok: true;
  mode: PersistenceMode;
  testRunId: string | null;
  counts: ResetCounts;
}

/**
 * Tables cleared by a reset, in dependency order: children before the rows
 * they reference, so foreign keys never block a delete.
 */
const RESET_TABLES: ReadonlyArray<[keyof ResetCounts, string]> = [
  ['aiTrainingData', 'ai_training_data'],
  ['proofOfDelivery', 'proof_of_delivery'],
  ['proofOfPickup', 'proof_of_pickup'],
  ['ratings', 'ratings'],
  ['orderStatusHistory', 'order_status_history'],
  ['notifications', 'notifications'],
  ['riderLocations', 'rider_locations'],
  ['deviceTokens', 'device_tokens'],
  ['remittances', 'remittances'],
  ['stops', 'stops'],
  ['batches', 'batches'],
  ['orders', 'orders'],
  ['profiles', 'profiles'],
];

function emptyCounts(): ResetCounts {
  return {
    aiTrainingData: 0,
    proofOfDelivery: 0,
    proofOfPickup: 0,
    ratings: 0,
    orderStatusHistory: 0,
    notifications: 0,
    riderLocations: 0,
    deviceTokens: 0,
    remittances: 0,
    stops: 0,
    batches: 0,
    orders: 0,
    profiles: 0,
  };
}

/**
 * Clears data tagged with a test run id.
 *
 * Only rows carrying a `test_run_id` are touched, so a reset can never remove
 * real records even if the endpoint is somehow reachable. Guarded further by
 * `TestResetGuard` (feature flag plus a shared secret).
 */
@Injectable()
export class TestSupportService {
  private readonly mode: PersistenceMode;

  constructor(
    private readonly configService: ConfigService,
    private readonly store: AppStore,
    private readonly pg: PgService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  async reset(testRunId?: string): Promise<TestResetResult> {
    this.ensureEnabled();

    if (this.mode === 'memory') {
      return {
        ok: true,
        mode: this.mode,
        testRunId: testRunId ?? null,
        counts: { ...emptyCounts(), ...this.store.resetTestRun(testRunId) },
      };
    }

    const counts = emptyCounts();

    // One transaction: a reset that stops halfway would leave the database in
    // a state no test can rely on.
    await this.pg.withTransaction(async () => {
      // Stops reference batches, so detach them before batches are deleted —
      // a tagged stop can sit on an untagged batch and vice versa.
      await this.pg.query(
        testRunId
          ? 'UPDATE stops SET batch_id = NULL WHERE test_run_id = $1'
          : 'UPDATE stops SET batch_id = NULL WHERE test_run_id IS NOT NULL',
        testRunId ? [testRunId] : [],
      );

      for (const [key, table] of RESET_TABLES) {
        const { rowCount } = await this.pg.query(
          testRunId
            ? `DELETE FROM ${table} WHERE test_run_id = $1`
            : `DELETE FROM ${table} WHERE test_run_id IS NOT NULL`,
          testRunId ? [testRunId] : [],
        );
        counts[key] = rowCount ?? 0;
      }
    });

    return {
      ok: true,
      mode: this.mode,
      testRunId: testRunId ?? null,
      counts,
    };
  }

  private ensureEnabled(): void {
    const raw = this.configService.get<string>('ENABLE_TEST_RESET');
    if ((raw ?? '').trim().toLowerCase() !== 'true') {
      throw new NotFoundException();
    }
  }
}
