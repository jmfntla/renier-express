import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { SupabaseService } from '../../supabase/supabase.service';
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
  stops: number;
  batches: number;
  orders: number;
  profiles: number;
}

interface TestProfileRow {
  id: string;
  auth_id: string | null;
}

interface TestBatchRow {
  id: string;
}

interface TestIdRow {
  id: string;
}

interface SupabaseLikeError {
  message?: string;
  code?: string;
  details?: string;
  hint?: string;
}

export interface TestResetResult {
  ok: true;
  mode: PersistenceMode;
  testRunId: string | null;
  counts: ResetCounts;
  authUsersDeleted: number;
}

@Injectable()
export class TestSupportService {
  private readonly mode: PersistenceMode;

  constructor(
    private readonly configService: ConfigService,
    private readonly store: AppStore,
    private readonly supabase: SupabaseService,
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
        counts: this.store.resetTestRun(testRunId),
        authUsersDeleted: 0,
      };
    }

    const client = this.supabase.client;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }

    const { data: profiles, error: profilesError } = await this.scopeQuery(
      client.from('profiles').select('id, auth_id'),
      testRunId,
    ).returns<TestProfileRow[]>();

    if (profilesError) {
      if (this.isSkippableSchemaError(profilesError)) {
        return {
          ok: true,
          mode: this.mode,
          testRunId: testRunId ?? null,
          counts: {
            aiTrainingData: 0,
            proofOfDelivery: 0,
            proofOfPickup: 0,
            ratings: 0,
            orderStatusHistory: 0,
            notifications: 0,
            riderLocations: 0,
            deviceTokens: 0,
            stops: 0,
            batches: 0,
            orders: 0,
            profiles: 0,
          },
          authUsersDeleted: 0,
        };
      }
      throw new InternalServerErrorException(
        `reset test profiles: ${this.describeSupabaseError(profilesError)}`,
      );
    }

    const taggedBatchIds = await this.listTaggedBatchIds(testRunId);
    await this.clearBatchReferences(taggedBatchIds);

    const counts: ResetCounts = {
      aiTrainingData: await this.deleteTaggedRows(
        'ai_training_data',
        testRunId,
      ),
      proofOfDelivery: await this.deleteTaggedRows(
        'proof_of_delivery',
        testRunId,
      ),
      proofOfPickup: await this.deleteTaggedRows('proof_of_pickup', testRunId),
      ratings: await this.deleteTaggedRows('ratings', testRunId),
      orderStatusHistory: await this.deleteTaggedRows(
        'order_status_history',
        testRunId,
      ),
      notifications: await this.deleteTaggedRows('notifications', testRunId),
      riderLocations: await this.deleteTaggedRows('rider_locations', testRunId),
      deviceTokens: await this.deleteTaggedRows('device_tokens', testRunId),
      stops: await this.deleteTaggedRows('stops', testRunId),
      batches: await this.deleteTaggedRows('batches', testRunId),
      orders: await this.deleteTaggedRows('orders', testRunId),
      profiles: await this.deleteTaggedRows('profiles', testRunId),
    };

    let authUsersDeleted = 0;
    for (const profile of profiles ?? []) {
      if (!profile.auth_id) {
        continue;
      }

      const { error } = await client.auth.admin.deleteUser(profile.auth_id);
      if (error) {
        throw new InternalServerErrorException(
          `delete Supabase auth user ${profile.auth_id}: ${error.message}`,
        );
      }
      authUsersDeleted += 1;
    }

    return {
      ok: true,
      mode: this.mode,
      testRunId: testRunId ?? null,
      counts,
      authUsersDeleted,
    };
  }

  private ensureEnabled(): void {
    const raw = this.configService.get<string>('ENABLE_TEST_RESET');
    if ((raw ?? '').trim().toLowerCase() !== 'true') {
      throw new NotFoundException();
    }
  }

  private scopeQuery<T extends { eq?: Function; not?: Function }>(
    query: T,
    testRunId?: string,
  ): T {
    if (testRunId) {
      return query.eq?.('test_run_id', testRunId) ?? query;
    }
    return query.not?.('test_run_id', 'is', null) ?? query;
  }

  private async deleteTaggedRows(
    table: string,
    testRunId?: string,
  ): Promise<number> {
    const client = this.supabase.client;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }

    const { data, error: listError } = await this.scopeQuery(
      client.from(table).select('id'),
      testRunId,
    ).returns<TestIdRow[]>();

    if (listError) {
      if (this.isSkippableSchemaError(listError)) {
        return 0;
      }
      throw new InternalServerErrorException(
        `list test rows from ${table}: ${this.describeSupabaseError(listError)}`,
      );
    }

    const ids = (data ?? []).map((row) => row.id);
    if (ids.length === 0) {
      return 0;
    }

    const { count, error: deleteError } = await client
      .from(table)
      .delete({ count: 'exact' })
      .in('id', ids);

    if (deleteError) {
      if (this.isSkippableSchemaError(deleteError)) {
        return 0;
      }
      throw new InternalServerErrorException(
        `delete test rows from ${table}: ${this.describeSupabaseError(deleteError)}`,
      );
    }

    return count ?? ids.length;
  }

  private async listTaggedBatchIds(testRunId?: string): Promise<string[]> {
    const client = this.supabase.client;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }

    const { data, error } = await this.scopeQuery(
      client.from('batches').select('id'),
      testRunId,
    ).returns<TestBatchRow[]>();

    if (error) {
      if (this.isSkippableSchemaError(error)) {
        return [];
      }
      throw new InternalServerErrorException(
        `list tagged batches: ${this.describeSupabaseError(error)}`,
      );
    }

    return (data ?? []).map((row) => row.id);
  }

  private async clearBatchReferences(batchIds: string[]): Promise<void> {
    if (batchIds.length === 0) {
      return;
    }

    const client = this.supabase.client;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }

    const { error } = await client
      .from('stops')
      .update({ batch_id: null })
      .in('batch_id', batchIds);

    if (error) {
      if (this.isSkippableSchemaError(error)) {
        return;
      }
      throw new InternalServerErrorException(
        `clear stop batch references: ${this.describeSupabaseError(error)}`,
      );
    }
  }

  private describeSupabaseError(
    error: SupabaseLikeError | null | undefined,
  ): string {
    if (!error) {
      return 'unknown error';
    }

    return [
      error.message?.trim(),
      error.code ? `code=${error.code}` : undefined,
      error.details?.trim(),
      error.hint?.trim(),
    ]
      .filter((part): part is string => Boolean(part))
      .join(' | ');
  }

  private isSkippableSchemaError(
    error: SupabaseLikeError | null | undefined,
  ): boolean {
    const text = this.describeSupabaseError(error).toLowerCase();
    return (
      text.includes('could not find the table') ||
      (text.includes('relation') && text.includes('does not exist')) ||
      (text.includes('column') && text.includes('does not exist')) ||
      text.includes('schema cache')
    );
  }
}
