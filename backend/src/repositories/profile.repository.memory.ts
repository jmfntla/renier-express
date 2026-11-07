import { ClockService } from '../common/clock/clock.service';
import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { Profile, RegistrationStatus, UserRole } from '../store/types';
import {
  CreateProfileInput,
  ProfileRepository,
  UpdateProfileInput,
} from './profile.repository';

@Injectable()
export class InMemoryProfileRepository extends ProfileRepository {
  constructor(
    private readonly store: AppStore,
    @Optional() private readonly clock: ClockService = new ClockService(store),
  ) {
    super();
  }

  async anonymize(id: string, deletedAt?: string): Promise<void> {
    this.store.anonymizeProfile(
      id,
      deletedAt ?? this.clock.now().toISOString(),
    );
  }

  async isImagePathReferenced(
    bucket: 'avatars' | 'dcph-ids',
    objectPath: string,
    excludingProfileId: string,
  ): Promise<boolean> {
    const field = bucket === 'avatars' ? 'avatarPath' : 'dcphIdPhotoPath';
    return this.store
      .listProfiles()
      .some((p) => p.id !== excludingProfileId && p[field] === objectPath);
  }

  list(): Promise<Profile[]> {
    return Promise.resolve(this.store.listProfiles());
  }

  listByRegistrationStatus(status: RegistrationStatus): Promise<Profile[]> {
    return Promise.resolve(
      this.store
        .listProfiles()
        .filter(
          (profile) =>
            profile.registrationStatus === status && !profile.deletedAt,
        ),
    );
  }

  bumpTokenVersion(id: string): Promise<number> {
    return Promise.resolve(this.store.bumpProfileTokenVersion(id));
  }

  listByRole(role: UserRole): Promise<Profile[]> {
    return Promise.resolve(
      this.store
        .listProfiles()
        .filter((profile) => profile.role === role && !profile.deletedAt),
    );
  }

  getById(id: string): Promise<Profile | undefined> {
    return Promise.resolve(this.store.getProfile(id));
  }

  getByAuthId(authId: string): Promise<Profile | undefined> {
    return Promise.resolve(
      this.store.listProfiles().find((profile) => profile.authId === authId),
    );
  }

  getByEmail(email: string): Promise<Profile | undefined> {
    return Promise.resolve(this.store.getProfileByEmail(email));
  }

  create(input: CreateProfileInput): Promise<Profile> {
    const taggedInput = withRequestTestRunId(input);
    const profile = this.store.createProfile({
      role: taggedInput.role,
      fullName: taggedInput.fullName,
      contactNumber: taggedInput.contactNumber,
      email: taggedInput.email,
      password: taggedInput.password ?? '',
      registrationStatus: taggedInput.registrationStatus,
      dcphIdPhotoPath: taggedInput.dcphIdPhotoPath,
      avatarPath: taggedInput.avatarPath,
      rejectionReason: taggedInput.rejectionReason,
      inviteLinkId: taggedInput.inviteLinkId,
      isActive: taggedInput.isActive,
      deletedAt: taggedInput.deletedAt,
      testRunId: taggedInput.testRunId,
      emailVerifiedAt: taggedInput.emailVerifiedAt,
      onboardingCompletedAt: taggedInput.onboardingCompletedAt ?? null,
      termsVersionAccepted: taggedInput.termsVersionAccepted ?? null,
      termsAcceptedAt: taggedInput.termsAcceptedAt ?? null,
    });
    profile.authId = taggedInput.authId;
    this.store.saveProfile(profile);
    return Promise.resolve(profile);
  }

  update(id: string, patch: UpdateProfileInput): Promise<Profile> {
    const profile = this.store.getProfile(id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    Object.assign(profile, patch);
    // `null` is UpdateProfileInput's "clear this" signal; the in-memory model
    // spells absent as undefined, so translate rather than storing a null the
    // Profile type does not admit.
    if (patch.emailVerifiedAt === null) profile.emailVerifiedAt = undefined;
    if (patch.pendingEmail === null) profile.pendingEmail = undefined;
    profile.updatedAt = new Date().toISOString();
    this.store.saveProfile(profile);
    return Promise.resolve(profile);
  }
}
