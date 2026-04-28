import { Injectable, NotFoundException } from '@nestjs/common';
import { ProfileRepository } from '../../repositories/profile.repository';
import { NotificationService } from '../notification/notification.service';

@Injectable()
export class UserService {
  constructor(
    private readonly profiles: ProfileRepository,
    private readonly notificationService: NotificationService,
  ) {}

  async pendingMembers() {
    const pending = await this.profiles.listByRegistrationStatus('pending');
    return pending.filter((profile) => profile.role === 'member');
  }

  async verifyMember(profileId: string) {
    const profile = await this.profiles.getById(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }
    const updated = await this.profiles.update(profileId, {
      registrationStatus: 'approved',
    });
    this.notificationService.notify(
      updated.id,
      'Registration approved',
      'Your Renier Express registration has been approved.',
      { profileId: updated.id },
    );
    return updated;
  }

  async rejectMember(profileId: string, reason?: string) {
    const profile = await this.profiles.getById(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }
    const updated = await this.profiles.update(profileId, {
      registrationStatus: 'rejected',
      rejectionReason: reason,
    });
    this.notificationService.notify(
      updated.id,
      'Registration rejected',
      reason ?? 'Your registration needs revision before approval.',
      { profileId: updated.id },
    );
    return updated;
  }
}
