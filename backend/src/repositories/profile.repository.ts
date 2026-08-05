import { Profile, RegistrationStatus } from '../store/types';

export type CreateProfileInput = Omit<
  Profile,
  'id' | 'authId' | 'createdAt' | 'updatedAt' | 'password'
> & {
  authId: string;
  password?: string;
  /** bcrypt hash — self-hosted (postgres) auth only. */
  passwordHash?: string;
};

export type UpdateProfileInput = Partial<
  Omit<Profile, 'id' | 'authId' | 'createdAt'>
>;

/** Login-only credential lookup (never returned to clients). */
export interface ProfileWithHash {
  profile: Profile;
  passwordHash: string | null;
}

export abstract class ProfileRepository {
  abstract list(): Promise<Profile[]>;
  abstract listByRegistrationStatus(
    status: RegistrationStatus,
  ): Promise<Profile[]>;
  abstract getById(id: string): Promise<Profile | undefined>;
  abstract getByAuthId(authId: string): Promise<Profile | undefined>;
  abstract getByEmail(email: string): Promise<Profile | undefined>;
  abstract create(input: CreateProfileInput): Promise<Profile>;
  abstract update(id: string, patch: UpdateProfileInput): Promise<Profile>;

  /**
   * Self-hosted auth (postgres mode) only — returns the profile plus its
   * stored bcrypt hash for login verification. Other modes return undefined
   * (they authenticate via their own path: memory plaintext, supabase GoTrue).
   */
  getByEmailWithHash(_email: string): Promise<ProfileWithHash | undefined> {
    return Promise.resolve(undefined);
  }

  /** Self-hosted auth (postgres mode) only. */
  setPasswordHash(_id: string, _passwordHash: string): Promise<void> {
    return Promise.resolve();
  }
}
