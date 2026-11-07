import { AuthCode, AuthCodePurpose } from '../store/types';

export type CreateAuthCodeInput = Omit<
  AuthCode,
  'id' | 'createdAt' | 'attempts' | 'consumedAt'
>;

/**
 * Short-lived numeric codes proving control of an email address, backing
 * password reset, registration verification and change-email.
 *
 * There is at most one live code per (profile, purpose): issuing a new one
 * invalidates whatever came before it, so "the code" is never ambiguous and a
 * user who taps resend twice cannot be locked out by entering the code from
 * the first mail.
 */
export abstract class AuthCodeRepository {
  abstract deleteForProfile(profileId: string): Promise<void>;
  abstract create(input: CreateAuthCodeInput): Promise<AuthCode>;

  /**
   * The newest code for this profile and purpose whether or not it is still
   * usable. Drives the resend cooldown, which has to count from the last mail
   * actually sent rather than the last usable one.
   */
  abstract findLatest(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined>;

  /** The outstanding code: unconsumed and not yet expired, or undefined. */
  abstract findLive(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined>;

  /** Records a failed guess and returns the new attempt count. */
  abstract recordAttempt(id: string): Promise<number>;

  /** Marks a code used. Single-use is what stops a shoulder-surfed code. */
  abstract consume(id: string): Promise<void>;

  /**
   * Retires every outstanding code for a profile and purpose. Called before
   * issuing a replacement, and after a password reset lands.
   */
  abstract invalidateAll(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<void>;

  abstract countExpired(cutoff: string): Promise<number>;
  abstract pruneExpired(cutoff: string, limit: number): Promise<number>;
}
