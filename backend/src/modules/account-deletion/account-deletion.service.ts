import { ClockService } from '../../common/clock/clock.service';
import {
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { Profile, DeletionRequestStatus } from '../../store/types';
import { AppStore } from '../../store/app.store';
import { ProfileRepository } from '../../repositories/profile.repository';
import { DeletionRequestRepository } from '../../repositories/deletion-request.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { AddressRepository } from '../../repositories/address.repository';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { NotificationPreferencesRepository } from '../../repositories/notification-preferences.repository';
import { AuthCodeRepository } from '../../repositories/auth-code.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { AccountService } from '../account/account.service';
import { NotificationService } from '../notification/notification.service';
import { MailService } from '../mail/mail.service';
import { UploadService } from '../upload/upload.service';
import {
  RiderCoverageService,
  RIDER_COVERAGE_LOCK,
} from '../rider/rider-coverage.service';
import { ReconciliationService } from '../reconciliation/reconciliation.service';
import { CreateDeletionRequestDto } from './deletion-request.dto';
export interface Blocker {
  code: string;
  message: string;
}
@Injectable()
export class AccountDeletionService {
  private readonly logger = new Logger(AccountDeletionService.name);
  constructor(
    private readonly requests: DeletionRequestRepository,
    private readonly profiles: ProfileRepository,
    private readonly orders: OrderRepository,
    private readonly batches: BatchRepository,
    private readonly stops: StopRepository,
    private readonly riders: RiderProfileRepository,
    private readonly addresses: AddressRepository,
    private readonly tokens: DeviceTokenRepository,
    private readonly preferences: NotificationPreferencesRepository,
    private readonly codes: AuthCodeRepository,
    private readonly notifications: NotificationRepository,
    private readonly uow: UnitOfWork,
    private readonly account: AccountService,
    private readonly notifier: NotificationService,
    private readonly mail: MailService,
    private readonly uploads: UploadService,
    private readonly coverage: RiderCoverageService,
    private readonly reconciliation: ReconciliationService,
    private readonly store: AppStore,
    private readonly clock: ClockService,
  ) {}
  async latest(profileId: string) {
    return (
      (await this.requests.list())
        .filter((r) => r.profileId === profileId)
        .sort(
          (a, b) =>
            new Date(b.requestedAt).getTime() -
            new Date(a.requestedAt).getTime(),
        )
        .at(0) ?? null
    );
  }
  async request(user: Profile, dto: CreateDeletionRequestDto) {
    await this.account.verifyPassword(user, dto.currentPassword);
    const request = await this.uow.run(async () => {
      await this.uow.lock(`deletion-request:${user.id}`);
      if (
        (await this.requests.list()).some(
          (r) => r.profileId === user.id && r.status === 'pending',
        )
      ) {
        throw new ConflictException({
          code: 'deletion_request_pending',
          message: 'You already have a deletion request waiting for review.',
        });
      }
      return this.requests.create({
        profileId: user.id,
        reason: dto.reason?.trim() || null,
        testRunId: user.testRunId,
        requestedAt: this.clock.now().toISOString(),
      });
    });
    for (const admin of await this.profiles.listByRole('admin')) {
      if (
        admin.id !== user.id &&
        admin.isActive &&
        admin.registrationStatus === 'approved' &&
        !admin.deletedAt
      )
        this.notifier.notify(
          admin.id,
          'Account deletion request',
          `${user.fullName} (${user.role}) asked to delete their account.`,
          { deletionRequestId: request.id },
          true,
          'account',
        );
    }
    return request;
  }
  async cancel(user: Profile) {
    return this.uow.run(async () => {
      await this.uow.lock(`deletion-request:${user.id}`);
      const request = (await this.requests.list()).find(
        (r) => r.profileId === user.id && r.status === 'pending',
      );
      if (!request)
        throw new NotFoundException(
          'You have no deletion request waiting for review.',
        );
      return this.requests.decide(request.id, {
        status: 'cancelled',
        decidedAt: this.clock.now().toISOString(),
        decidedBy: user.id,
        decisionNote: null,
      });
    });
  }
  async blockers(profile: Profile): Promise<Blocker[]> {
    const blockers: Blocker[] = [];
    const orders = await this.orders.listForSender(profile.id);
    const unfinished = orders.filter(
      (o) =>
        !['delivered', 'returned_to_sender', 'cancelled'].includes(
          o.currentStatus,
        ),
    ).length;
    if (unfinished)
      blockers.push({
        code: 'bookings_in_progress',
        message: `Has ${unfinished} booking(s) that are not finished yet.`,
      });
    if (profile.role === 'member') {
      const unpaid = orders.filter(
        (o) =>
          o.paymentOnDelivery &&
          o.currentStatus === 'delivered' &&
          o.paymentStatus !== 'paid',
      ).length;
      if (unpaid)
        blockers.push({
          code: 'cod_unsettled',
          message: `Has ${unpaid} delivered cash-on-delivery booking(s) that are not marked paid.`,
        });
    }
    if (profile.role === 'rider') {
      const rider = await this.riders.getByProfileId(profile.id);
      if (rider) {
        const [batches, stops, cash, gaps, allOrders] = await Promise.all([
          this.batches.list(),
          this.stops.list(),
          this.reconciliation.cashPositions(),
          this.coverage.newGaps({ riderId: rider.id, suspending: true }),
          this.orders.list(),
        ]);
        const incomplete = batches.filter(
          (b) =>
            b.assignedRiderId === rider.id &&
            stops.some(
              (s) =>
                s.batchId === b.id &&
                !s.isCompleted &&
                allOrders.some(
                  (o) =>
                    o.id === s.orderId &&
                    !['delivered', 'returned_to_sender', 'cancelled'].includes(
                      o.currentStatus,
                    ),
                ),
            ),
        ).length;
        if (incomplete)
          blockers.push({
            code: 'rider_has_batches',
            message: `Is assigned to ${incomplete} batch(es) with deliveries still to do.`,
          });
        const amount =
          cash.positions.find((p) => p.riderProfileId === rider.id)
            ?.outstandingPhp ?? 0;
        if (amount > 0)
          blockers.push({
            code: 'rider_cash_outstanding',
            message: `Still holds PHP ${amount.toFixed(2)} of collected cash that has not been remitted.`,
          });
        if (gaps.length)
          blockers.push({
            code: 'coverage_gap',
            message: `Is the only active rider for: ${gaps.join(', ')}.`,
          });
      }
    }
    if (
      profile.role === 'admin' &&
      !(await this.profiles.listByRole('admin')).some(
        (p) =>
          p.id !== profile.id &&
          p.isActive &&
          p.registrationStatus === 'approved',
      )
    ) {
      blockers.push({
        code: 'last_admin',
        message: 'Is the only active administrator.',
      });
    }
    return blockers;
  }
  async list(status: DeletionRequestStatus = 'pending') {
    const rows = (await this.requests.list())
      .filter((r) => r.status === status)
      .sort(
        (a, b) =>
          new Date(a.requestedAt).getTime() - new Date(b.requestedAt).getTime(),
      );
    const results = await Promise.all(
      rows.map(async (r) => {
        const p = await this.profiles.getById(r.profileId);
        if (!p) {
          this.logger.warn('Skipping deletion request with a missing profile');
          return null;
        }
        return {
          id: r.id,
          status: r.status,
          reason: r.reason,
          requestedAt: r.requestedAt,
          decidedAt: r.decidedAt,
          decisionNote: r.decisionNote,
          daysWaiting: Math.max(
            0,
            Math.floor(
              (this.clock.now().getTime() - new Date(r.requestedAt).getTime()) /
                86400000,
            ),
          ),
          profile: {
            id: p.id,
            fullName: p.fullName,
            email: p.email,
            role: p.role,
            contactNumber: p.contactNumber,
          },
          blockers: status === 'pending' ? await this.blockers(p) : [],
        };
      }),
    );
    return results.filter((row) => row !== null);
  }
  private async pending(id: string, admin: Profile) {
    const request = await this.requests.getById(id);
    if (!request) throw new NotFoundException('Deletion request not found');
    if (request.status !== 'pending')
      throw new ConflictException({
        code: 'deletion_request_closed',
        message: 'This request has already been handled.',
      });
    if (request.profileId === admin.id)
      throw new ForbiddenException(
        'Another administrator must handle your own deletion request.',
      );
    return request;
  }
  async approve(id: string, admin: Profile) {
    const original = await this.pending(id, admin);
    const profile = await this.profiles.getById(original.profileId);
    if (!profile) throw new NotFoundException('Profile not found');
    const result = await this.uow.run(async () => {
      if (profile.role === 'rider') await this.uow.lock(RIDER_COVERAGE_LOCK);
      // Serialize administrator removals as well, preserving at least one active admin.
      if (profile.role === 'admin') await this.uow.lock('deletion-last-admin');
      await this.uow.lock(`deletion-request:${profile.id}`);
      await this.pending(id, admin);
      const approvingAdmin = await this.profiles.getById(admin.id);
      if (
        !approvingAdmin ||
        approvingAdmin.role !== 'admin' ||
        !approvingAdmin.isActive ||
        approvingAdmin.registrationStatus !== 'approved' ||
        approvingAdmin.deletedAt
      ) {
        throw new ForbiddenException(
          'An active, approved administrator must handle this request.',
        );
      }
      const current = (await this.profiles.getById(profile.id))!;
      const blockers = await this.blockers(current);
      if (blockers.length)
        throw new ConflictException({
          code: 'deletion_blocked',
          blockers,
          message: 'This account cannot be deleted yet.',
        });
      const old = {
        email: current.email,
        fullName: current.fullName,
        avatarPath: current.avatarPath,
        dcphIdPhotoPath: current.dcphIdPhotoPath,
      };
      await this.profiles.anonymize(current.id, this.clock.now().toISOString());
      if (current.role === 'rider') await this.riders.anonymize(current.id);
      await this.profiles.bumpTokenVersion(current.id);
      await this.addresses.deleteForProfile(current.id);
      await this.tokens.deleteForProfile(current.id);
      await this.preferences.deleteForProfile(current.id);
      await this.codes.deleteForProfile(current.id);
      await this.notifications.deleteAll(current.id);
      const request = await this.requests.decide(id, {
        status: 'approved',
        decidedAt: this.clock.now().toISOString(),
        decidedBy: admin.id,
        decisionNote: null,
      });
      return { old, request };
    });
    this.store.deleteNotificationPreferencesForProfile(profile.id);
    await this.deletePersonalImage(
      'avatars',
      result.old.avatarPath,
      profile.id,
    );
    await this.deletePersonalImage(
      'dcph-ids',
      result.old.dcphIdPhotoPath,
      profile.id,
    );
    await this.safeMail(() =>
      this.mail.sendAccountDeleted(result.old.email, result.old.fullName),
    );
    return result.request;
  }
  async reject(id: string, admin: Profile, reason: string) {
    const original = await this.pending(id, admin);
    const request = await this.uow.run(async () => {
      await this.uow.lock(`deletion-request:${original.profileId}`);
      await this.pending(id, admin);
      return this.requests.decide(id, {
        status: 'rejected',
        decidedAt: this.clock.now().toISOString(),
        decidedBy: admin.id,
        decisionNote: reason.trim(),
      });
    });
    const p = (await this.profiles.getById(request.profileId))!;
    this.notifier.notify(
      p.id,
      'Deletion request not approved',
      `Your account deletion request was not approved: ${reason.trim()}`,
      { deletionRequestId: id, audience: 'requester' },
      true,
    );
    await this.safeMail(() =>
      this.mail.sendDeletionRejected(p.email, p.fullName, reason.trim()),
    );
    return request;
  }
  private async deletePersonalImage(
    bucket: 'avatars' | 'dcph-ids',
    path: string | undefined,
    profileId: string,
  ): Promise<void> {
    if (!path) return;
    // Personal image uploads have no order/stop prefix and are always JPEG:
    // buildObjectPath emits the decimal millisecond timestamp followed by .jpg.
    if (path !== path.trim() || !/^(?:0|[1-9][0-9]*)\.jpg$/.test(path)) {
      this.logger.warn(
        `Skipping ${bucket} deletion: unrecognized personal image path`,
      );
      return;
    }
    try {
      if (await this.profiles.isImagePathReferenced(bucket, path, profileId)) {
        this.logger.warn(
          `Skipping ${bucket} deletion: another profile references the image`,
        );
        return;
      }
      await this.uploads.deleteObject(bucket, path);
    } catch {
      this.logger.warn(
        `Skipping ${bucket} deletion: reference check unavailable`,
      );
    }
  }

  private async safeMail(send: () => Promise<boolean>) {
    try {
      if (!(await send()))
        this.logger.warn('Account deletion mail was not delivered');
    } catch (error) {
      this.logger.error('Account deletion mail failed', error);
    }
  }
}
