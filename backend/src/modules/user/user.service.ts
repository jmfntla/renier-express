import { Injectable, NotFoundException } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';

@Injectable()
export class UserService {
  constructor(
    private readonly store: AppStore,
    private readonly notificationService: NotificationService,
  ) {}

  pendingMembers() {
    return this.store
      .listProfiles()
      .filter((profile) => profile.role === 'member' && profile.registrationStatus === 'pending');
  }

  verifyMember(profileId: string) {
    const profile = this.store.getProfile(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }

    profile.registrationStatus = 'approved';
    profile.updatedAt = new Date().toISOString();
    this.store.saveProfile(profile);
    this.notificationService.notify(
      profile.id,
      'Registration approved',
      'Your Renier Express registration has been approved.',
      { profileId: profile.id },
    );
    return profile;
  }

  rejectMember(profileId: string, reason?: string) {
    const profile = this.store.getProfile(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }

    profile.registrationStatus = 'rejected';
    profile.rejectionReason = reason;
    profile.updatedAt = new Date().toISOString();
    this.store.saveProfile(profile);
    this.notificationService.notify(
      profile.id,
      'Registration rejected',
      reason ?? 'Your registration needs revision before approval.',
      { profileId: profile.id },
    );
    return profile;
  }
}
