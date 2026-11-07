import { ConflictException } from '@nestjs/common';
import { Profile, RegistrationStatus, UserRole } from '../store/types';

export type CreateProfileInput = Omit<
  Profile,
  'id' | 'authId' | 'createdAt' | 'updatedAt' | 'password' | 'tokenVersion'
> & {
  authId: string;
  password?: string;
  /** bcrypt hash — self-hosted (postgres) auth only. */
  passwordHash?: string;
};

export type UpdateProfileInput = Partial<
  Omit<
    Profile,
    | 'id'
    | 'authId'
    | 'createdAt'
    | 'emailVerifiedAt'
    | 'pendingEmail'
    | 'onboardingCompletedAt'
  >
> & {
  /**
   * `null` clears the column, `undefined` leaves it alone. Both of these are
   * genuinely cleared in normal use -- `pendingEmail` once a change is
   * confirmed or abandoned -- so "unset" has to be expressible.
   */
  emailVerifiedAt?: string | null;
  pendingEmail?: string | null;
  /** The completion endpoint preserves the first timestamp. */
  onboardingCompletedAt?: string | null;
};

/** Login-only credential lookup (never returned to clients). */
export interface ProfileWithHash {
  profile: Profile;
  passwordHash: string | null;
}

export abstract class ProfileRepository {
  abstract anonymize(id: string, deletedAt?: string): Promise<void>;
  abstract isImagePathReferenced(
    bucket: 'avatars' | 'dcph-ids',
    objectPath: string,
    excludingProfileId: string,
  ): Promise<boolean>;

  abstract list(): Promise<Profile[]>;
  abstract listByRegistrationStatus(
    status: RegistrationStatus,
  ): Promise<Profile[]>;

  /**
   * Every profile with a role. Exists so admin fan-out does not load the whole
   * profiles table to pick one row out of it.
   */
  abstract listByRole(role: UserRole): Promise<Profile[]>;
  abstract getById(id: string): Promise<Profile | undefined>;
  abstract getByAuthId(authId: string): Promise<Profile | undefined>;
  abstract getByEmail(email: string): Promise<Profile | undefined>;
  abstract create(input: CreateProfileInput): Promise<Profile>;
  abstract update(id: string, patch: UpdateProfileInput): Promise<Profile>;

  /**
   * Self-hosted auth (postgres mode) only — returns the profile plus its
   * stored bcrypt hash for login verification. Memory mode returns undefined
   * (it compares plaintext instead).
   */
  getByEmailWithHash(_email: string): Promise<ProfileWithHash | undefined> {
    return Promise.resolve(undefined);
  }

  /** Self-hosted auth (postgres mode) only. */
  setPasswordHash(_id: string, _passwordHash: string): Promise<void> {
    return Promise.resolve();
  }

  /**
   * Invalidates every token already issued for this profile by advancing its
   * version. Returns the new version.
   */
  abstract bumpTokenVersion(id: string): Promise<number>;
}

export function assertAccountNotDeleted(profile: Profile): void {
  if (profile.deletedAt) {
    throw new ConflictException({
      code: 'account_deleted',
      message: 'This account has been deleted.',
    });
  }
}
