import { DeviceToken } from '../store/types';

export type UpsertDeviceTokenInput = Omit<
  DeviceToken,
  'id' | 'createdAt' | 'updatedAt'
>;

export abstract class DeviceTokenRepository {
  abstract deleteForProfile(profileId: string): Promise<void>;
  abstract upsert(input: UpsertDeviceTokenInput): Promise<DeviceToken>;
  abstract listAllForProfile(profileId: string): Promise<DeviceToken[]>;
  abstract listForProfile(profileId: string): Promise<DeviceToken[]>;

  /**
   * Retires a token FCM has told us is dead (app uninstalled, token rotated).
   * Without this, unreachable tokens are retried on every push forever.
   */
  abstract deactivate(token: string): Promise<void>;

  /**
   * Takes `token` away from every profile except `ownerProfileId`. A phone
   * has one FCM token whoever is signed in, so without this every account
   * that ever signed in on a shared phone keeps receiving its pushes there
   * (SQA BUG-007). Postgres flags the rows inactive, like {@link deactivate},
   * so retention still prunes them on its own schedule.
   */
  abstract deactivateForOtherProfiles(
    token: string,
    ownerProfileId: string,
  ): Promise<void>;

  /**
   * Stops pushes to `token` for `profileId` only: what signing out on that
   * device means. Never touches another profile's row, so a caller cannot
   * silence someone else's device by naming its token.
   */
  abstract deactivateForProfile(
    profileId: string,
    token: string,
  ): Promise<void>;

  /**
   * How many tokens push could currently be delivered to. Reported by
   * `GET /admin/notifications/status` so "nobody received it" can be told
   * apart from "nobody is registered".
   */
  abstract countActive(): Promise<number>;

  abstract countExpired(cutoff: string): Promise<number>;
  abstract pruneExpired(cutoff: string, limit: number): Promise<number>;
}
