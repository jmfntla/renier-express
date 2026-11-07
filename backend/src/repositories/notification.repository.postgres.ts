import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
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
export class PostgresNotificationRepository extends NotificationRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateNotificationInput): Promise<NotificationRecord> {
    const { rows } = await this.pg.query<NotificationRow>(
      `INSERT INTO notifications
         (recipient_id, test_run_id, title, body, data, is_persistent_alert)
       VALUES ($1,$2,$3,$4,$5::jsonb,$6)
       RETURNING *`,
      [
        input.recipientId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.title,
        input.body,
        input.data ? JSON.stringify(input.data) : null,
        input.isPersistentAlert,
      ],
    );
    return rowToRecord(rows[0]);
  }

  async listForRecipient(
    profileId: string,
    options?: ListNotificationsOptions,
  ): Promise<NotificationRecord[]> {
    const params: unknown[] = [profileId];
    let sql =
      'SELECT * FROM notifications WHERE recipient_id = $1 ORDER BY created_at DESC';
    if (options?.limit !== undefined) {
      params.push(options.limit);
      sql += ` LIMIT $${params.length}`;
      params.push(options.offset ?? 0);
      sql += ` OFFSET $${params.length}`;
    }
    const { rows } = await this.pg.query<NotificationRow>(sql, params);
    return rows.map(rowToRecord);
  }

  async markRead(
    id: string,
    recipientId: string,
  ): Promise<NotificationRecord | undefined> {
    // Scope to the owner so one member can't mark another's notification read.
    const { rows } = await this.pg.query<NotificationRow>(
      'UPDATE notifications SET is_read = true WHERE id = $1 AND recipient_id = $2 RETURNING *',
      [id, recipientId],
    );
    return rows[0] ? rowToRecord(rows[0]) : undefined;
  }

  async markAllRead(profileId: string): Promise<number> {
    const { rowCount } = await this.pg.query(
      'UPDATE notifications SET is_read = true WHERE recipient_id = $1 AND is_read = false',
      [profileId],
    );
    return rowCount ?? 0;
  }

  async deleteForRecipient(profileId: string, id: string): Promise<boolean> {
    const { rowCount } = await this.pg.query(
      'DELETE FROM notifications WHERE recipient_id = $1 AND id = $2',
      [profileId, id],
    );
    return (rowCount ?? 0) > 0;
  }

  async deleteAll(profileId: string): Promise<number> {
    const { rowCount } = await this.pg.query(
      'DELETE FROM notifications WHERE recipient_id = $1',
      [profileId],
    );
    return rowCount ?? 0;
  }

  async countExpired(cutoff: string): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      'SELECT count(*)::int AS count FROM notifications WHERE created_at < $1',
      [cutoff],
    );
    return rows[0].count;
  }

  async pruneExpired(cutoff: string, limit: number): Promise<number> {
    const { rowCount } = await this.pg.query(
      `DELETE FROM notifications WHERE id IN (SELECT id FROM notifications
       WHERE created_at < $1 ORDER BY id LIMIT $2 FOR UPDATE SKIP LOCKED)`,
      [cutoff, Math.min(limit, 500)],
    );
    return rowCount ?? 0;
  }
}
