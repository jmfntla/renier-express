import { Injectable } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { AuthCode, AuthCodePurpose } from '../store/types';
import {
  AuthCodeRepository,
  CreateAuthCodeInput,
} from './auth-code.repository';

@Injectable()
export class InMemoryAuthCodeRepository extends AuthCodeRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    this.store.deleteAuthCodesForProfile(profileId);
  }

  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateAuthCodeInput): Promise<AuthCode> {
    return Promise.resolve(this.store.createAuthCode(input));
  }

  findLatest(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined> {
    return Promise.resolve(this.store.findLatestAuthCode(profileId, purpose));
  }

  findLive(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined> {
    return Promise.resolve(this.store.findLiveAuthCode(profileId, purpose));
  }

  recordAttempt(id: string): Promise<number> {
    return Promise.resolve(this.store.recordAuthCodeAttempt(id));
  }

  consume(id: string): Promise<void> {
    this.store.consumeAuthCode(id);
    return Promise.resolve();
  }

  invalidateAll(profileId: string, purpose: AuthCodePurpose): Promise<void> {
    this.store.invalidateAuthCodes(profileId, purpose);
    return Promise.resolve();
  }

  countExpired(cutoff: string): Promise<number> {
    return Promise.resolve(this.store.retentionAuthCode(cutoff));
  }

  pruneExpired(cutoff: string, limit: number): Promise<number> {
    return Promise.resolve(this.store.retentionAuthCode(cutoff, limit));
  }
}
