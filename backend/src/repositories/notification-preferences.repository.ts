import { NotificationPreferences } from '../store/types';

/**
 * Durable storage for per-user notification channel preferences.
 *
 * AppStore stays the read path (hot, synchronous, used inside
 * NotificationService.notify). This repository hydrates it on boot and
 * write-through persists every change, so toggles survive restarts and
 * redeploys. In memory mode it is a no-op: AppStore's map is the only store.
 */
export abstract class NotificationPreferencesRepository {
  abstract deleteForProfile(profileId: string): Promise<void>;
  abstract getAll(): Promise<Record<string, NotificationPreferences>>;
  abstract set(
    profileId: string,
    preferences: NotificationPreferences,
  ): Promise<void>;
}
