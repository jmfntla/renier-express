import { Profile, RegistrationStatus } from '../store/types';

export type CreateProfileInput = Omit<
  Profile,
  'id' | 'authId' | 'createdAt' | 'updatedAt' | 'password'
> & {
  authId: string;
  password?: string;
};

export type UpdateProfileInput = Partial<
  Omit<Profile, 'id' | 'authId' | 'createdAt'>
>;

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
}
