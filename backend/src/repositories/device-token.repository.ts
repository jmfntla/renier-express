import { DeviceToken } from '../store/types';

export type UpsertDeviceTokenInput = Omit<
  DeviceToken,
  'id' | 'createdAt' | 'updatedAt'
>;

export abstract class DeviceTokenRepository {
  abstract upsert(input: UpsertDeviceTokenInput): Promise<DeviceToken>;
  abstract listForProfile(profileId: string): Promise<DeviceToken[]>;
}
