import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { DeviceToken } from '../store/types';
import {
  DeviceTokenRepository,
  UpsertDeviceTokenInput,
} from './device-token.repository';

@Injectable()
export class InMemoryDeviceTokenRepository extends DeviceTokenRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    this.store.deleteDeviceTokensForProfile(profileId);
  }

  constructor(private readonly store: AppStore) {
    super();
  }

  upsert(input: UpsertDeviceTokenInput): Promise<DeviceToken> {
    return Promise.resolve(
      this.store.upsertDeviceToken(withRequestTestRunId(input)),
    );
  }

  deactivate(token: string): Promise<void> {
    this.store.deactivateDeviceToken(token);
    return Promise.resolve();
  }

  deactivateForOtherProfiles(
    token: string,
    ownerProfileId: string,
  ): Promise<void> {
    this.store.deactivateDeviceTokenForOtherProfiles(token, ownerProfileId);
    return Promise.resolve();
  }

  deactivateForProfile(profileId: string, token: string): Promise<void> {
    this.store.deactivateDeviceTokenForProfile(profileId, token);
    return Promise.resolve();
  }

  async listAllForProfile(profileId: string): Promise<DeviceToken[]> {
    return this.store.getDeviceTokensForProfile(profileId).map((device) => ({
      ...device, isActive: true,
    }));
  }

  listForProfile(profileId: string): Promise<DeviceToken[]> {
    return Promise.resolve(this.store.getDeviceTokensForProfile(profileId));
  }

  countActive(): Promise<number> {
    return Promise.resolve(this.store.countDeviceTokens());
  }

  countExpired(cutoff: string): Promise<number> {
    return Promise.resolve(this.store.retentionDeviceToken(cutoff));
  }

  pruneExpired(cutoff: string, limit: number): Promise<number> {
    return Promise.resolve(this.store.retentionDeviceToken(cutoff, limit));
  }
}
