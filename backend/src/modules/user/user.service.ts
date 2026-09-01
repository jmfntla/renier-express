import { Injectable, NotFoundException } from '@nestjs/common';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { NotificationService } from '../notification/notification.service';
import { UploadService } from '../upload/upload.service';

@Injectable()
export class UserService {
  constructor(
    private readonly profiles: ProfileRepository,
    private readonly orders: OrderRepository,
    private readonly notificationService: NotificationService,
    private readonly uploadService: UploadService,
  ) {}

  async pendingMembers() {
    const pending = await this.profiles.listByRegistrationStatus('pending');
    return pending.filter((profile) => profile.role === 'member');
  }

  async members() {
    const [profiles, orders] = await Promise.all([
      this.profiles.list(),
      this.orders.list(),
    ]);

    return profiles
      .filter((profile) => profile.role === 'member')
      .map((profile) => {
        const memberOrders = orders.filter(
          (order) => order.senderId === profile.id,
        );
        const lastBookingAt = memberOrders
          .map((order) => order.createdAt)
          .sort((left, right) => right.localeCompare(left))[0];

        const verificationMethod = profile.inviteLinkId
          ? 'invite_code'
          : profile.dcphIdPhotoPath
            ? 'dcph_id'
            : 'unknown';

        return {
          id: profile.id,
          fullName: profile.fullName,
          email: profile.email,
          contactNumber: profile.contactNumber,
          registrationStatus: profile.registrationStatus,
          isActive: profile.isActive,
          bookingCount: memberOrders.length,
          lastBookingAt,
          createdAt: profile.createdAt,
          dcphIdPhotoPath: profile.dcphIdPhotoPath ?? null,
          verificationMethod,
        };
      })
      .sort((left, right) => {
        const leftRank = this.memberSortRank(
          left.registrationStatus,
          left.isActive,
        );
        const rightRank = this.memberSortRank(
          right.registrationStatus,
          right.isActive,
        );
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }

        const leftDate = left.lastBookingAt ?? left.createdAt;
        const rightDate = right.lastBookingAt ?? right.createdAt;
        return rightDate.localeCompare(leftDate);
      });
  }

  private memberSortRank(
    registrationStatus: string,
    isActive: boolean,
  ): number {
    if (registrationStatus === 'pending') {
      return 0;
    }
    if (!isActive) {
      return 2;
    }
    return 1;
  }

  async getDcphPhotoUrl(profileId: string): Promise<{ url: string | null }> {
    const profile = await this.profiles.getById(profileId);
    if (!profile || !profile.dcphIdPhotoPath) {
      return { url: null };
    }
    const url = await this.uploadService.createSignedUrl(
      'dcph-ids',
      profile.dcphIdPhotoPath,
    );
    return { url: url ?? null };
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

  async suspendMember(profileId: string, reason?: string) {
    const profile = await this.profiles.getById(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }
    const updated = await this.profiles.update(profileId, {
      isActive: false,
      rejectionReason: reason ?? profile.rejectionReason,
    });
    // Without this the suspended user keeps working until their token expires.
    await this.profiles.bumpTokenVersion(profileId);
    this.notificationService.notify(
      updated.id,
      'Account suspended',
      reason ?? 'Your Renier Express account has been suspended.',
      { profileId: updated.id, suspended: true },
      true,
    );
    return updated;
  }

  async reactivateMember(profileId: string) {
    const profile = await this.profiles.getById(profileId);
    if (!profile) {
      throw new NotFoundException('Member not found');
    }
    const updated = await this.profiles.update(profileId, {
      isActive: true,
    });
    this.notificationService.notify(
      updated.id,
      'Account reactivated',
      'Your Renier Express account is active again.',
      { profileId: updated.id, suspended: false },
      true,
    );
    return updated;
  }
}
