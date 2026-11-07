import { randomUUID } from 'crypto';
import * as bcrypt from 'bcryptjs';
import { ConfigService } from '@nestjs/config';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { generateTemporaryPassword } from '../../common/utils/temporary-password';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { AuthService } from '../auth/auth.service';
import { AuthCodeService } from '../auth/auth-code.service';
import { UserService } from '../user/user.service';
import { CreateRiderDto } from './dto/create-rider.dto';
import { UpdateRiderDto } from './dto/update-rider.dto';
import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import {
  ProfileRepository,
  assertAccountNotDeleted,
} from '../../repositories/profile.repository';
import { RatingRepository } from '../../repositories/rating.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';
import { SettingsService } from '../settings/settings.service';
import { SetCoverageZoneDto } from './dto/set-coverage-zone.dto';
import {
  listAreaNames,
  RIDER_COVERAGE_LOCK,
  RiderCoverageService,
} from './rider-coverage.service';
import {
  addDaysToDateKey,
  matchesPhilippineDate,
  philippineDateKey,
} from '../../common/utils/philippine-time';

@Injectable()
export class RiderService {
  constructor(
    private readonly riderProfiles: RiderProfileRepository,
    private readonly batches: BatchRepository,
    private readonly stops: StopRepository,
    private readonly orders: OrderRepository,
    private readonly profiles: ProfileRepository,
    private readonly ratings: RatingRepository,
    private readonly settingsService: SettingsService,
    private readonly uow: UnitOfWork,
    private readonly config: ConfigService,
    private readonly auth: AuthService,
    private readonly authCodes: AuthCodeService,
    private readonly users: UserService,
    private readonly coverage: RiderCoverageService,
  ) {}

  async createRider(dto: CreateRiderDto) {
    const zones = this.coverage.normaliseSelection(dto.coverageZone);
    const temporaryPassword = generateTemporaryPassword();
    const mode = resolvePersistenceMode(this.config);
    const { profile, rider } = await this.uow.run(async () => {
      await this.uow.lock(`rider-email:${dto.email}`);
      if (await this.profiles.getByEmail(dto.email)) {
        throw new BadRequestException('Email is already registered');
      }
      const profile = await this.profiles.create({
        authId: randomUUID(),
        role: 'rider',
        registrationStatus: 'approved',
        isActive: true,
        email: dto.email,
        fullName: dto.fullName,
        contactNumber: dto.contactNumber,
        password: mode === 'memory' ? temporaryPassword : undefined,
        passwordHash:
          mode === 'postgres'
            ? await bcrypt.hash(temporaryPassword, 10)
            : undefined,
      });
      const rider = await this.riderProfiles.create({
        profileId: profile.id,
        coverageZone: zones,
        vehiclePlate: dto.vehiclePlate,
      });
      return { profile, rider };
    });
    // Send after commit: a transport failure must not abort an account transaction.
    try {
      await this.authCodes.issueAndSend(profile, 'email_verify');
    } catch {
      // Verification can be retried from the rider's Account screen.
    }
    return { ...(await this.adminRow(rider.id)), temporaryPassword };
  }

  private async requireRider(riderId: string) {
    const rider = await this.riderProfiles.getById(riderId);
    if (!rider || !(await this.profiles.getById(rider.profileId))) {
      throw new NotFoundException('Rider not found');
    }
    return rider;
  }

  /**
   * A rider is on an active route while they hold a confirmed batch with at
   * least one delivery stop still incomplete. Those parcels have no other
   * owner, so the rider may neither go offline nor be suspended until the
   * batch is finished, reassigned or unconfirmed. Draft batches and fully
   * delivered ones do not count: keying off "has a batch" would lock out any
   * rider with delivery history.
   */
  private async isOnActiveRoute(riderId: string): Promise<boolean> {
    const riderBatches = await this.batches.listForRider(riderId);
    const confirmedBatchIds = new Set(
      riderBatches.filter((b) => b.isConfirmed).map((b) => b.id),
    );
    if (confirmedBatchIds.size === 0) return false;
    const allStops = await this.stops.list();
    return allStops.some(
      (stop) =>
        stop.batchId != null &&
        confirmedBatchIds.has(stop.batchId) &&
        stop.type === 'delivery' &&
        !stop.isCompleted,
    );
  }

  private async adminRow(riderId: string) {
    return (await this.adminList()).find((row) => row.id === riderId)!;
  }

  async updateRider(riderId: string, dto: UpdateRiderDto) {
    const zones =
      dto.coverageZone != null
        ? this.coverage.normaliseSelection(dto.coverageZone)
        : undefined;
    await this.uow.run(async () => {
      const rider = await this.requireRider(riderId);
      await this.assertRiderNotDeleted(rider.profileId);
      if (zones) await this.applyCoverage(rider.id, zones);
      const patch = {
        ...(dto.fullName != null ? { fullName: dto.fullName } : {}),
        ...(dto.contactNumber != null
          ? { contactNumber: dto.contactNumber }
          : {}),
      };
      if (Object.keys(patch).length > 0)
        await this.profiles.update(rider.profileId, patch);
      if (dto.vehiclePlate != null)
        await this.riderProfiles.updateVehiclePlate(rider.id, dto.vehiclePlate);
    });
    return this.adminRow(riderId);
  }

  async reactivateRider(riderId: string) {
    const rider = await this.requireRider(riderId);
    await this.users.reactivateMember(rider.profileId);
    return this.adminRow(riderId);
  }

  async suspendRider(
    riderId: string,
    reason?: string,
    acknowledgeCoverageGap = false,
  ) {
    await this.uow.run(async () => {
      await this.uow.lock(RIDER_COVERAGE_LOCK);
      const rider = await this.requireRider(riderId);
      await this.assertRiderNotDeleted(rider.profileId);
      if (await this.isOnActiveRoute(rider.id)) {
        throw new BadRequestException(
          'Cannot suspend a rider who is on an active route. Reassign or unconfirm their batch first.',
        );
      }
      // A suspension can be urgent, so unlike an area edit it may go ahead,
      // but only once the admin has seen which areas it empties.
      const gaps = await this.coverage.newGaps({
        riderId: rider.id,
        suspending: true,
      });
      if (gaps.length > 0 && !acknowledgeCoverageGap) {
        throw new ConflictException({
          code: 'coverage_gap',
          areas: gaps,
          message: `${listAreaNames(gaps)} will have no rider if you suspend this rider.`,
        });
      }
      // Clear availability too, or a rider suspended while online reports
      // "available" in the admin list and snaps back online on reactivation.
      await this.riderProfiles.updateAvailability(rider.id, false);
      // profiles.is_active is what assignment and auth read, and suspendMember
      // bumps the token version so live rider sessions are revoked.
      await this.users.suspendMember(rider.profileId, reason);
    });
    return this.adminRow(riderId);
  }

  async resetRiderPassword(riderId: string) {
    const rider = await this.requireRider(riderId);
    const temporaryPassword = generateTemporaryPassword();
    await this.uow.run(() =>
      this.auth.adminResetPassword(rider.profileId, temporaryPassword),
    );
    return {
      message: 'Password reset. Give the new password to the rider.',
      temporaryPassword,
    };
  }

  private async assertRiderNotDeleted(profileId: string): Promise<void> {
    const profile = await this.profiles.getById(profileId);
    if (profile) {
      assertAccountNotDeleted(profile);
    }
  }

  async setCoverageZone(riderId: string, dto: SetCoverageZoneDto) {
    const zones = this.coverage.normaliseSelection(dto.coverageZone);
    return this.uow.run(async () => {
      const rider = await this.requireRider(riderId);
      await this.assertRiderNotDeleted(rider.profileId);
      return this.applyCoverage(rider.id, zones);
    });
  }

  /**
   * The one write path for a rider's areas. Must run inside a unit of work:
   * the lock is what keeps the check and the write together.
   */
  private async applyCoverage(riderId: string, zones: string[]) {
    await this.uow.lock(RIDER_COVERAGE_LOCK);
    const gaps = await this.coverage.newGaps({ riderId, coverageZone: zones });
    if (gaps.length > 0) {
      throw new ConflictException({
        code: 'coverage_gap',
        areas: gaps,
        message: `${listAreaNames(gaps)} would have no rider. Add ${
          gaps.length === 1 ? 'that area' : 'those areas'
        } to another rider first.`,
      });
    }
    const updated = await this.riderProfiles.updateCoverageZone(riderId, zones);
    if (!updated) {
      throw new NotFoundException('Rider not found');
    }
    return updated;
  }

  private async ratingSummaryFor(
    riderId: string,
  ): Promise<{ ratingAverage: number; ratingCount: number }> {
    const ratings = await this.ratings.listForRider(riderId);
    const ratingCount = ratings.length;
    const ratingAverage =
      ratingCount === 0
        ? 0
        : Math.round(
            (ratings.reduce((sum, r) => sum + r.stars, 0) / ratingCount) * 100,
          ) / 100;
    return { ratingAverage, ratingCount };
  }

  async adminList() {
    const [riderProfiles, profiles, batches, stops] = await Promise.all([
      this.riderProfiles.list(),
      this.profiles.list(),
      this.batches.list(),
      this.stops.list(),
    ]);

    const today = philippineDateKey();
    const profileById = new Map(
      profiles.map((profile) => [profile.id, profile] as const),
    );

    return riderProfiles
      .filter((rider) => !profileById.get(rider.profileId)?.deletedAt)
      .map((rider) => {
        const profile = profileById.get(rider.profileId);
        const assignedBatches = batches.filter(
          (batch) => batch.assignedRiderId === rider.id && batch.isConfirmed,
        );

        const currentBatch = assignedBatches.find((batch) => {
          const deliveryStops = stops.filter(
            (stop) => stop.batchId === batch.id && stop.type === 'delivery',
          );
          return deliveryStops.some((stop) => !stop.isCompleted);
        });

        const currentBatchStops =
          currentBatch == null
            ? []
            : stops.filter(
                (stop) =>
                  stop.batchId === currentBatch.id && stop.type === 'delivery',
              );
        const remainingStops = currentBatchStops.filter(
          (stop) => !stop.isCompleted,
        ).length;
        const completedToday = stops.filter((stop) => {
          return (
            stop.type === 'delivery' &&
            stop.isCompleted &&
            matchesPhilippineDate(stop.completedAt, today) &&
            assignedBatches.some((batch) => batch.id === stop.batchId)
          );
        }).length;

        const status =
          currentBatch != null
            ? 'on_route'
            : rider.isAvailable
              ? 'available'
              : 'offline';

        return {
          id: rider.id,
          profileId: rider.profileId,
          fullName: profile?.fullName ?? 'Rider',
          email: profile?.email ?? '',
          contactNumber: profile?.contactNumber ?? '',
          coverageZone: rider.coverageZone,
          isAvailable: rider.isAvailable,
          isActive: profile?.isActive === true,
          vehiclePlate: rider.vehiclePlate,
          status,
          currentBatchId: currentBatch?.id,
          currentBatchStopCount: currentBatchStops.length,
          remainingStops,
          completedToday,
        };
      })
      .sort((left, right) => {
        const leftRank = this.riderSortRank(left.status);
        const rightRank = this.riderSortRank(right.status);
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }
        return left.fullName.localeCompare(right.fullName);
      });
  }

  private riderSortRank(status: string): number {
    switch (status) {
      case 'on_route':
        return 0;
      case 'available':
        return 1;
      default:
        return 2;
    }
  }

  async getProfile(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const ratingSummary = await this.ratingSummaryFor(rider.id);
    return {
      id: rider.id,
      profileId: rider.profileId,
      coverageZone: rider.coverageZone,
      isAvailable: rider.isAvailable,
      vehiclePlate: rider.vehiclePlate,
      ...ratingSummary,
    };
  }

  async setAvailability(user: Profile, dto: { isAvailable: boolean }) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    if (!dto.isAvailable && (await this.isOnActiveRoute(rider.id))) {
      throw new BadRequestException(
        'Cannot go offline while on an active route',
      );
    }

    const updated = await this.riderProfiles.updateAvailability(
      rider.id,
      dto.isAvailable,
    );
    return {
      id: updated!.id,
      profileId: updated!.profileId,
      isAvailable: updated!.isAvailable,
      availabilityUpdatedAt: updated!.availabilityUpdatedAt,
    };
  }

  private batchCodeFor(batch: {
    batchDate: string;
    assignedHub: string;
    clusterLabel: number;
  }) {
    const datePart = batch.batchDate.replace(/-/g, '').slice(0, 8);
    const hubPart = batch.assignedHub === 'makati' ? 'MKT' : 'BUL';
    const seqPart = String(batch.clusterLabel + 1).padStart(2, '0');
    return `RE-${datePart}-${hubPart}-${seqPart}`;
  }

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  async getEarnings(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    // Read the rate that was in force when each delivery was completed, not
    // the rate that happens to be configured right now — otherwise every past
    // delivery is revalued whenever the commission setting changes. Stops
    // completed before the snapshot columns existed fall back to the current
    // rate, which is the best available answer for them.
    const currentRatePhp = this.settingsService.getRiderCommissionPhp();
    const earnedOn = (stop: { commissionPhp?: number }) =>
      stop.commissionPhp ?? currentRatePhp;

    // Scoped to this rider by `completed_by_rider_id` rather than loading
    // every stop in the system and filtering in JS.
    const completedDeliveryStops = (
      await this.stops.listCompletedForRider(rider.id)
    ).filter((stop) => stop.type === 'delivery');

    const today = philippineDateKey();
    const todayStops = completedDeliveryStops.filter((s) =>
      matchesPhilippineDate(s.completedAt, today),
    );

    const last7Days = Array.from({ length: 7 }, (_, i) =>
      addDaysToDateKey(today, i - 6),
    );

    const sumEarnings = (stops: typeof completedDeliveryStops) =>
      this.roundMoney(stops.reduce((total, stop) => total + earnedOn(stop), 0));

    const history = last7Days.map((date) => {
      const dayStops = completedDeliveryStops.filter((s) =>
        matchesPhilippineDate(s.completedAt, date),
      );
      return {
        date,
        completed: dayStops.length,
        earnings_php: sumEarnings(dayStops),
      };
    });

    return {
      total_completed: completedDeliveryStops.length,
      total_earnings_php: sumEarnings(completedDeliveryStops),
      today_completed: todayStops.length,
      today_earnings_php: sumEarnings(todayStops),
      rate_php: currentRatePhp,
      history,
    };
  }

  async getDeliveries(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const ratePerDeliveryPhp = this.settingsService.getRiderCommissionPhp();
    const batches = await this.batches.listForRider(rider.id);
    const batchIds = new Set(batches.map((batch) => batch.id));
    const batchById = new Map(batches.map((batch) => [batch.id, batch]));
    const orders = await this.orders.list();
    const orderById = new Map(orders.map((order) => [order.id, order]));
    const allStops = await this.stops.list();
    const assignedStops = allStops.filter(
      (stop) => stop.batchId != null && batchIds.has(stop.batchId),
    );
    const pickupStopByOrderId = new Map(
      allStops
        .filter((stop) => stop.type === 'pickup')
        .map((stop) => [stop.orderId, stop] as const),
    );

    const deliveries = assignedStops
      .map((stop) => {
        const order = orderById.get(stop.orderId);
        const batch = stop.batchId ? batchById.get(stop.batchId) : undefined;
        return {
          orderId: stop.orderId,
          stopId: stop.id,
          batchId: stop.batchId,
          batchCode: batch ? this.batchCodeFor(batch) : undefined,
          batchDate: batch?.batchDate ?? stop.scheduledDate,
          referenceCode: order?.referenceCode ?? stop.orderId,
          stopType: stop.type,
          pickupAddress: order?.pickupAddress ?? '',
          dropoffAddress: order?.dropoffAddress ?? stop.address,
          recipientName: order?.recipientName ?? stop.contactName,
          recipientContact: order?.recipientContact ?? stop.contactNumber,
          // The stop's own target, so a history row for a pickup stop names
          // the sender it collected from rather than the order's recipient.
          senderName: pickupStopByOrderId.get(stop.orderId)?.contactName,
          stopContactName: stop.contactName,
          stopContactNumber: stop.contactNumber,
          stopAddress: stop.address,
          status: order?.currentStatus ?? 'delivered',
          isCompleted: stop.isCompleted,
          completedAt: stop.completedAt,
          scheduledDate: stop.scheduledDate,
          earningsPhp: ratePerDeliveryPhp,
          hub: batch?.assignedHub,
          paymentOnDelivery: order?.paymentOnDelivery,
          codAmount: order?.codAmount,
          deliveryFeeAmount: order?.deliveryFeeAmount,
          totalCollectionAmount: order?.totalCollectionAmount,
          paymentStatus: order?.paymentStatus,
        };
      })
      .sort((a, b) => {
        const rightBatchDate = b.batchDate;
        const leftBatchDate = a.batchDate;
        if (rightBatchDate !== leftBatchDate) {
          return rightBatchDate.localeCompare(leftBatchDate);
        }
        return (b.completedAt ?? b.scheduledDate).localeCompare(
          a.completedAt ?? a.scheduledDate,
        );
      });

    const failed = assignedStops.filter((stop) => {
      const order = orderById.get(stop.orderId);
      return ['failed_attempt', 'returned_to_sender'].includes(
        order?.currentStatus ?? '',
      );
    }).length;
    const completed = assignedStops.filter((stop) => {
      const order = orderById.get(stop.orderId);
      return stop.isCompleted || order?.currentStatus === 'delivered';
    }).length;

    return {
      total: assignedStops.length,
      completed,
      failed,
      deliveries,
    };
  }
}
