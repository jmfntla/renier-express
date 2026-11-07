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
   * How many tokens push could currently be delivered to. Reported by
   * `GET /admin/notifications/status` so "nobody received it" can be told
   * apart from "nobody is registered".
   */
  abstract countActive(): Promise<number>;

  abstract countExpired(cutoff: string): Promise<number>;
  abstract pruneExpired(cutoff: string, limit: number): Promise<number>;
}
