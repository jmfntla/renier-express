import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { AppStore } from './app.store';
import { NotificationPreferencesRepository } from '../repositories/notification-preferences.repository';

/**
 * Makes per-user notification channel preferences durable:
 *  - on boot, hydrates AppStore with every persisted preference row, so a
 *    restart or redeploy no longer silently resets everyone's push/in-app
 *    toggles back to the defaults;
 *  - attaches a write-through delegate so every later change is persisted.
 *
 * In memory mode the repository is a no-op, so behaviour is unchanged.
 * Mirrors SystemConfigBootstrapService.
 */
@Injectable()
export class NotificationPreferencesBootstrapService implements OnApplicationBootstrap {
  private readonly logger = new Logger(
    NotificationPreferencesBootstrapService.name,
  );

  constructor(
    private readonly store: AppStore,
    private readonly preferences: NotificationPreferencesRepository,
  ) {}

  async onApplicationBootstrap(): Promise<void> {
    try {
      const persisted = await this.preferences.getAll();
      const count = Object.keys(persisted).length;
      this.store.hydrateNotificationPreferences(persisted);
      if (count > 0) {
        this.logger.log(
          `Hydrated notification preferences for ${count} profile(s).`,
        );
      }
    } catch (error) {
      this.logger.warn(
        `Notification preference hydration skipped: ${(error as Error).message}`,
      );
    }

    this.store.setNotificationPreferencesPersistenceDelegate(
      (profileId, next) => {
        void this.preferences.set(profileId, next).catch((error) => {
          this.logger.warn(
            `Persisting notification preferences for ${profileId} failed: ${
              (error as Error).message
            }`,
          );
        });
      },
    );
  }
}
