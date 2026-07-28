import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { NotificationRecord } from '../store/types';
import {
  CreateNotificationInput,
  ListNotificationsOptions,
  NotificationRepository,
} from './notification.repository';

interface NotificationRow {
  id: string;
  test_run_id: string | null;
  recipient_id: string;
  title: string;
  body: string;
  data: Record<string, unknown> | null;
  is_read: boolean;
  is_persistent_alert: boolean;
  created_at: string;
}

function rowToRecord(row: NotificationRow): NotificationRecord {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    recipientId: row.recipient_id,
    title: row.title,
    body: row.body,
    data: row.data ?? undefined,
    isRead: row.is_read,
    isPersistentAlert: row.is_persistent_alert,
    createdAt: row.created_at,
  };
}

@Injectable()
export class SupabaseNotificationRepository extends NotificationRepository {
  constructor(private readonly supabase: SupabaseService) {
    super();
    if (!supabase.client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured. Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY, or set USE_IN_MEMORY_STORE=true.',
      );
    }
  }

  private get client(): SupabaseClient {
    return this.supabase.client!;
  }

  async create(input: CreateNotificationInput): Promise<NotificationRecord> {
    const { data, error } = await this.client
      .from('notifications')
      .insert({
        recipient_id: input.recipientId,
        test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
        title: input.title,
        body: input.body,
        data: input.data ?? null,
        is_persistent_alert: input.isPersistentAlert,
      })
      .select('*')
      .single<NotificationRow>();

    if (error || !data) {
      throw new InternalServerErrorException(
        `Failed to create notification: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToRecord(data);
  }

  async listForRecipient(
    profileId: string,
    options?: ListNotificationsOptions,
  ): Promise<NotificationRecord[]> {
    let query = this.client
      .from('notifications')
      .select('*')
      .eq('recipient_id', profileId)
      .order('created_at', { ascending: false });

    if (options?.limit !== undefined) {
      const offset = options.offset ?? 0;
      query = query.range(offset, offset + options.limit - 1);
    }

    const { data, error } = await query.returns<NotificationRow[]>();

    if (error) {
      throw new InternalServerErrorException(
        `Failed to list notifications: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToRecord);
  }

  async markRead(
    id: string,
    recipientId: string,
  ): Promise<NotificationRecord | undefined> {
    const { data, error } = await this.client
      .from('notifications')
      .update({ is_read: true })
      .eq('id', id)
      .eq('recipient_id', recipientId)
      .select('*')
      .maybeSingle<NotificationRow>();

    if (error) {
      throw new InternalServerErrorException(
        `Failed to mark notification read: ${error.message}`,
      );
    }
    return data ? rowToRecord(data) : undefined;
  }

  async markAllRead(profileId: string): Promise<number> {
    const { data, error } = await this.client
      .from('notifications')
      .update({ is_read: true })
      .eq('recipient_id', profileId)
      .eq('is_read', false)
      .select('id');

    if (error) {
      throw new InternalServerErrorException(
        `Failed to mark all notifications read: ${error.message}`,
      );
    }

    return data?.length ?? 0;
  }

  async deleteForRecipient(profileId: string, id: string): Promise<boolean> {
    const { data, error } = await this.client
      .from('notifications')
      .delete()
      .eq('recipient_id', profileId)
      .eq('id', id)
      .select('id');

    if (error) {
      throw new InternalServerErrorException(
        `Failed to delete notification: ${error.message}`,
      );
    }

    return (data?.length ?? 0) > 0;
  }

  async deleteAll(profileId: string): Promise<number> {
    const { data, error } = await this.client
      .from('notifications')
      .delete()
      .eq('recipient_id', profileId)
      .select('id');

    if (error) {
      throw new InternalServerErrorException(
        `Failed to clear notifications: ${error.message}`,
      );
    }

    return data?.length ?? 0;
  }
}
