import { AppStore } from '../store/app.store';
import { Injectable } from '@nestjs/common';
import { NotificationPreferencesRepository } from './notification-preferences.repository';
import { NotificationPreferences } from '../store/types';

/**
 * Memory mode keeps preferences in AppStore's map, so there is nothing
 * external to hydrate from or persist to.
 */
@Injectable()
export class InMemoryNotificationPreferencesRepository extends NotificationPreferencesRepository {
  constructor(private readonly store: AppStore) {
    super();
  }
  async deleteForProfile(profileId: string): Promise<void> {
    this.store.deleteNotificationPreferencesForProfile(profileId);
  }

  getAll(): Promise<Record<string, NotificationPreferences>> {
    return Promise.resolve({});
  }

  set(): Promise<void> {
    return Promise.resolve();
  }
}
