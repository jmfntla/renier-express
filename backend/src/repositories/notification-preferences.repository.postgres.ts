import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { NotificationPreferences } from '../store/types';
import { NotificationPreferencesRepository } from './notification-preferences.repository';

interface NotificationPreferencesRow {
  profile_id: string;
  preferences: NotificationPreferences;
}

@Injectable()
export class PostgresNotificationPreferencesRepository extends NotificationPreferencesRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async deleteForProfile(profileId: string): Promise<void> {
    await this.pg.query(
      'DELETE FROM notification_preferences WHERE profile_id = $1',
      [profileId],
    );
  }

  async getAll(): Promise<Record<string, NotificationPreferences>> {
    const { rows } = await this.pg.query<NotificationPreferencesRow>(
      'SELECT profile_id, preferences FROM notification_preferences',
    );
    const out: Record<string, NotificationPreferences> = {};
    for (const row of rows) {
      out[row.profile_id] = row.preferences;
    }
    return out;
  }

  async set(
    profileId: string,
    preferences: NotificationPreferences,
  ): Promise<void> {
    await this.pg.query(
      `INSERT INTO notification_preferences (profile_id, preferences, updated_at)
       VALUES ($1, $2::jsonb, now())
       ON CONFLICT (profile_id)
       DO UPDATE SET preferences = $2::jsonb, updated_at = now()`,
      [profileId, JSON.stringify(preferences)],
    );
  }
}
