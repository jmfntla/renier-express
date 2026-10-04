import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { haversineKm } from '../../common/utils/haversine';
import {
  isSameLocation,
  SAME_ADDRESS_MESSAGE,
} from '../../common/utils/distinct-addresses';
import {
  getCurrentTestRunId,
  isSeedingRun,
} from '../../common/request-context';
import { ClockService } from '../../common/clock/clock.service';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { RiderLocationRepository } from '../../repositories/rider-location.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { ReferenceCodeRepository } from '../../repositories/reference-code.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { Order, Profile, HubId } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import { SettingsService } from '../settings/settings.service';
import { CreateIntradayDto } from './dto/create-intraday.dto';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import { isPastDailyCutoff } from '../../common/utils/booking-cutoff';
import {
  isWithinRenierExpressCoverage,
  RENIER_EXPRESS_COVERAGE_MESSAGE,
} from '../../common/utils/coverage-zone';

const PROXIMITY_RADIUS_KM = 15;

/**
 * How recent a rider's GPS fix must be to prove they are near the pickup
 * *now*. `rider_locations` keeps a last-known fix indefinitely, so without a
 * bound a row from days ago would qualify a rider who is nowhere near. Riders
 * broadcast every 30 seconds while on a route, so 15 minutes still tolerates a
 * long signal gap. This is a trust window on the fix, not the
 * `gps_retention_hours` data-retention setting.
 */
const LOCATION_FRESHNESS_MINUTES = 15;
const FLAT_DELIVERY_FEE_PHP = 100;
export const INSERTION_RESPONSE_TTL_MS = 10 * 60 * 1000;
const EXPIRY_SWEEP_INTERVAL_MS = 60 * 1000;

@Injectable()
export class IntradayService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(IntradayService.name);
  private expirySweepTimer?: NodeJS.Timeout;

  onModuleInit() {
    // A clock jump passes the 10-minute insertion TTL without any wall-clock
    // interval firing, so expiry runs as catch-up work too.
    this.clock.onAdvance('intraday.expireOverdueInsertions', async () => {
      const expired = await this.expireOverdueInsertions();
      return `expired ${expired} insertion request(s)`;
    });

    // Background sweep that auto-declines timed-out insertion requests.
    // Disabled under jest; specs call expireOverdueInsertions() directly.
    if (process.env.JEST_WORKER_ID !== undefined) {
      return;
    }
    this.expirySweepTimer = setInterval(() => {
      void this.expireOverdueInsertions().catch((error) =>
        this.logger.warn(`Intra-day expiry sweep failed: ${error}`),
      );
    }, EXPIRY_SWEEP_INTERVAL_MS);
    this.expirySweepTimer.unref();
  }

  onModuleDestroy() {
    if (this.expirySweepTimer) {
      clearInterval(this.expirySweepTimer);
    }
  }

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  private normalizePaymentOnDelivery(
    dto: Pick<
      CreateIntradayDto,
      'paymentOnDelivery' | 'codAmount' | 'deliveryFeeAmount'
    >,
  ) {
    const paymentOnDelivery = dto.paymentOnDelivery === true;
    const codAmount =
      dto.codAmount == null ? 0 : this.roundMoney(dto.codAmount);
    const deliveryFeeAmount = FLAT_DELIVERY_FEE_PHP;

    if (!paymentOnDelivery) {
      return {
        paymentOnDelivery: false,
        codAmount: undefined,
        deliveryFeeAmount,
        totalCollectionAmount: deliveryFeeAmount,
      };
    }

    if (codAmount <= 0) {
      throw new BadRequestException(
        'Enter the item amount to collect when payment on delivery is enabled',
      );
    }
    return {
      paymentOnDelivery: true,
      codAmount,
      deliveryFeeAmount,
      totalCollectionAmount: this.roundMoney(codAmount + deliveryFeeAmount),
    };
  }

  constructor(
    private readonly clock: ClockService,
    private readonly store: AppStore,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly riderLocations: RiderLocationRepository,
    private readonly profiles: ProfileRepository,
    private readonly referenceCodes: ReferenceCodeRepository,
    private readonly notificationService: NotificationService,
    private readonly routeService: RouteService,
    private readonly settingsService: SettingsService,
  ) {}

  /**
   * Draws from the same per-day counter as booking.service. Counting the
   * day's orders instead handed out numbers the counter would later issue
   * again, and the next regular booking died on orders_reference_code_key.
   */
  private async generateReferenceCode(date: Date): Promise<string> {
    const dateToken = philippineDateKey(date).replace(/-/g, '');
    const sequence = await this.referenceCodes.nextSequence(dateToken);
    return `RE-${dateToken}-${String(sequence).padStart(4, '0')}`;
  }

  async createIntraday(user: Profile, dto: CreateIntradayDto) {
    if (
      user.role !== 'member' ||
      user.registrationStatus !== 'approved' ||
      !user.isActive
    ) {
      throw new BadRequestException(
        'Only approved members can create intra-day bookings',
      );
    }

    if (
      !isWithinRenierExpressCoverage(dto.pickupLatitude, dto.pickupLongitude) ||
      !isWithinRenierExpressCoverage(dto.dropoffLatitude, dto.dropoffLongitude)
    ) {
      throw new BadRequestException(RENIER_EXPRESS_COVERAGE_MESSAGE);
    }

    if (
      isSameLocation(
        dto.pickupAddress,
        dto.pickupLatitude,
        dto.pickupLongitude,
        dto.dropoffAddress,
        dto.dropoffLatitude,
        dto.dropoffLongitude,
      )
    ) {
      throw new BadRequestException(SAME_ADDRESS_MESSAGE);
    }

    const declaredSides = [dto.itemLengthCm, dto.itemWidthCm, dto.itemHeightCm];
    const declaredSideCount = declaredSides.filter(
      (side) => side != null,
    ).length;
    if (declaredSideCount > 0 && declaredSideCount < declaredSides.length) {
      throw new BadRequestException(
        'Declare all three parcel dimensions (length, width and height) or leave them all blank',
      );
    }

    const now = this.clock.now();
    const cutoffTime = this.settingsService.getCutoffTime();

    // Same-day pickup lives under the same daily cutoff as a regular booking:
    // once the cutoff passes, today's routes are closed and the regular path
    // already pushes pickup to a later day. The simulation harness books
    // against its own clock, so it skips the cutoff exactly as
    // BookingService.validateBookingDates does.
    // Same exemption as the pickup-date rule in BookingService, and for the
    // same two callers: a tagged request over HTTP, and the scenario runner,
    // which needs it even when it is writing untagged rows.
    const simulating = isSeedingRun() || !!getCurrentTestRunId();
    if (!simulating && isPastDailyCutoff(cutoffTime, now)) {
      throw new BadRequestException(
        `Same-day pickup closes at the daily ${cutoffTime} cutoff. Please book a scheduled pickup instead.`,
      );
    }

    const today = philippineDateKey(now);
    const deliveryDate = dto.preferredDeliveryDate?.slice(0, 10) ?? today;
    if (deliveryDate < today) {
      throw new BadRequestException(
        'Delivery date must be today or a future date',
      );
    }
    const riders = await this.riderProfiles.list();
    const freshLocationCutoffMs =
      now.getTime() - LOCATION_FRESHNESS_MINUTES * 60 * 1000;
    // Counted so the refusal can say which condition failed: nobody on the
    // road at all reads very differently to "out, but not near you".
    let ridersOnRouteToday = 0;
    let eligibleRider:
      | {
          riderId: string;
          profileId: string;
          distanceKm: number;
          targetBatchId: string;
        }
      | undefined;

    for (const rider of riders) {
      if (!rider.isAvailable) continue;
      const todayBatches = await this.batches.listForRider(rider.id, today);
      if (todayBatches.length === 0) continue;
      ridersOnRouteToday += 1;

      const location = await this.riderLocations.getLatest(rider.id);
      if (!location) continue;

      // A last-known fix never expires in storage, so only a recent one is
      // evidence of where the rider is standing right now.
      const recordedAtMs = Date.parse(location.recordedAt);
      if (
        !Number.isFinite(recordedAtMs) ||
        recordedAtMs < freshLocationCutoffMs
      ) {
        continue;
      }

      const distanceKm = haversineKm(
        dto.pickupLatitude,
        dto.pickupLongitude,
        location.latitude,
        location.longitude,
      );

      if (distanceKm <= PROXIMITY_RADIUS_KM) {
        const targetBatch = [...todayBatches].sort(
          (left, right) => left.stopCount - right.stopCount,
        )[0];
        if (!eligibleRider || distanceKm < eligibleRider.distanceKm) {
          eligibleRider = {
            riderId: rider.id,
            profileId: rider.profileId,
            distanceKm,
            targetBatchId: targetBatch.id,
          };
        }
      }
    }

    if (!eligibleRider) {
      throw new ConflictException(
        ridersOnRouteToday === 0
          ? 'No rider is out on a route today, so a same-day pickup cannot be added. Please book a pickup for tomorrow.'
          : 'Riders are out today, but none is close enough to your pickup address right now. Please try again in a few minutes or book a pickup for tomorrow.',
      );
    }

    const assignedHub: HubId = dto.pickupLatitude > 14.7 ? 'bulacan' : 'makati';
    const paymentOnDelivery = this.normalizePaymentOnDelivery(dto);
    const insertionExpiresAt = new Date(
      Date.now() + INSERTION_RESPONSE_TTL_MS,
    ).toISOString();

    const order = await this.orders.create({
      referenceCode: await this.generateReferenceCode(this.clock.now()),
      senderId: user.id,
      recipientName: dto.recipientName,
      recipientContact: dto.recipientContact,
      pickupAddress: dto.pickupAddress,
      pickupLatitude: dto.pickupLatitude,
      pickupLongitude: dto.pickupLongitude,
      dropoffAddress: dto.dropoffAddress,
      dropoffLatitude: dto.dropoffLatitude,
      dropoffLongitude: dto.dropoffLongitude,
      preferredPickupDate: today,
      preferredDeliveryDate: deliveryDate,
      itemDescription: dto.itemDescription,
      itemLengthCm: dto.itemLengthCm,
      itemWidthCm: dto.itemWidthCm,
      itemHeightCm: dto.itemHeightCm,
      itemWeightKg: dto.itemWeightKg,
      isFragile: dto.isFragile === true,
      isPerishable: dto.isPerishable === true,
      keepUpright: dto.keepUpright === true,
      handlingNotes: dto.handlingNotes,
      assignedHub,
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
      intradayExpiresAt: insertionExpiresAt,
      paymentOnDelivery: paymentOnDelivery.paymentOnDelivery,
      codAmount: paymentOnDelivery.codAmount,
      deliveryFeeAmount: paymentOnDelivery.deliveryFeeAmount,
      totalCollectionAmount: paymentOnDelivery.totalCollectionAmount,
    });

    await this.history.create({
      orderId: order.id,
      toStatus: 'order_placed',
    });

    this.notificationService.notify(
      eligibleRider.profileId,
      'Intra-day pickup request',
      `New same-day pickup at ${dto.pickupAddress}. Accept within 10 minutes.`,
      {
        orderId: order.id,
        batchId: eligibleRider.targetBatchId,
        type: 'intraday_insertion',
        pickupAddress: dto.pickupAddress,
        distanceKm: Math.round(eligibleRider.distanceKm * 10) / 10,
        expiresAt: insertionExpiresAt,
      },
      true,
    );

    return {
      order,
      assignedRider: {
        riderId: eligibleRider.riderId,
        distanceKm: Math.round(eligibleRider.distanceKm * 10) / 10,
      },
    };
  }

  async acceptInsertion(batchId: string, orderId: string, user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) throw new NotFoundException('Rider profile not found');

    const batch = await this.batches.getById(batchId);
    if (!batch) throw new NotFoundException('Batch not found');
    if (batch.assignedRiderId !== rider.id) {
      throw new ForbiddenException('This batch is not assigned to you');
    }

    const order = await this.orders.getById(orderId);
    if (!order) throw new NotFoundException('Order not found');
    if (order.currentStatus !== 'order_placed') {
      throw new ConflictException('Insertion request is no longer pending');
    }
    if (
      order.intradayExpiresAt &&
      new Date(order.intradayExpiresAt).getTime() < Date.now()
    ) {
      await this.expireInsertion(order);
      throw new ConflictException(
        'Insertion request expired and has been queued for next-day batching',
      );
    }

    const existingStops = await this.stops.listForOrder(order.id);
    if (existingStops.some((stop) => stop.batchId === batch.id)) {
      throw new ConflictException(
        'Insertion is already attached to this batch',
      );
    }

    const today = philippineDateKey(this.clock.now());

    // A stop's contact is whoever the rider meets at that stop, so the pickup
    // stop belongs to the sender. This wrote the recipient onto both stops,
    // which is what left every screen unable to tell the two legs apart.
    const sender = await this.profiles.getById(order.senderId);

    const pickupStop = await this.stops.create({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: today,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: sender?.fullName ?? order.recipientName,
      contactNumber: sender?.contactNumber ?? order.recipientContact,
      batchId: batch.id,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const isSameDayDelivery = order.preferredDeliveryDate === today;
    const deliveryStop = await this.stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      batchId: isSameDayDelivery ? batch.id : undefined,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    await this.orders.update(order.id, {
      currentStatus: 'confirmed',
      intradayExpiresAt: null,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: 'order_placed',
      toStatus: 'confirmed',
      changedBy: user.id,
      remarks: 'Intra-day insertion accepted by rider',
    });
    await this.batches.update(batch.id, {
      stopCount: batch.stopCount + (isSameDayDelivery ? 2 : 1),
      isRouteOptimized: false,
    });

    let routeOptimization:
      | Awaited<ReturnType<RouteService['optimize']>>
      | { success: false; message: string };
    try {
      routeOptimization = await this.routeService.optimize(batch.id);
    } catch (error) {
      routeOptimization = {
        success: false,
        message: error instanceof Error ? error.message : String(error),
      };
      this.logger.warn(
        `Insertion accepted but route optimization failed for batch ${batch.id}: ${routeOptimization.message}`,
      );
    }

    this.notificationService.notify(
      order.senderId,
      'Pickup accepted',
      `Your same-day pickup for order ${order.referenceCode} has been accepted.`,
      { orderId: order.id },
    );

    return { order, pickupStop, deliveryStop, routeOptimization };
  }

  async declineInsertion(orderId: string, reason: string, user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) throw new NotFoundException('Rider profile not found');

    const order = await this.orders.getById(orderId);
    if (!order) throw new NotFoundException('Order not found');
    if (order.currentStatus !== 'order_placed') {
      throw new ConflictException('Insertion request is no longer pending');
    }

    const tomorrow = addDaysToDateKey(philippineDateKey(this.clock.now()), 1);
    const deliveryDate =
      order.preferredDeliveryDate < tomorrow
        ? tomorrow
        : order.preferredDeliveryDate;
    await this.orders.update(order.id, {
      currentStatus: 'confirmed',
      preferredPickupDate: tomorrow,
      preferredDeliveryDate: deliveryDate,
      intradayExpiresAt: null,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: 'order_placed',
      toStatus: 'confirmed',
      changedBy: user.id,
      remarks: `Intra-day insertion declined: ${reason}`,
    });

    this.notificationService.notify(
      order.senderId,
      'Pickup rescheduled',
      `Your same-day pickup was not available. Rescheduled for ${tomorrow}.`,
      { orderId: order.id },
    );

    const admins = (await this.profiles.list()).filter(
      (p) => p.role === 'admin',
    );
    for (const admin of admins) {
      this.notificationService.notify(
        admin.id,
        'Intra-day insertion declined',
        `Rider declined insertion for order ${order.referenceCode}: ${reason}`,
        { orderId: order.id },
      );
    }

    return { order, rescheduledTo: tomorrow };
  }

  /**
   * Auto-declines a pending insertion whose 10-minute response window has
   * lapsed: the order is confirmed for the next day so the regular batch
   * generation picks it up (same outcome as a rider decline).
   */
  private async expireInsertion(order: Order) {
    const tomorrow = addDaysToDateKey(philippineDateKey(this.clock.now()), 1);
    const deliveryDate =
      order.preferredDeliveryDate < tomorrow
        ? tomorrow
        : order.preferredDeliveryDate;
    await this.orders.update(order.id, {
      currentStatus: 'confirmed',
      preferredPickupDate: tomorrow,
      preferredDeliveryDate: deliveryDate,
      intradayExpiresAt: null,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: 'order_placed',
      toStatus: 'confirmed',
      remarks:
        'Intra-day insertion timed out with no rider response; queued for next-day batching',
    });

    this.notificationService.notify(
      order.senderId,
      'Pickup rescheduled',
      `No rider was able to accept your same-day pickup in time. Order ${order.referenceCode} was rescheduled for ${tomorrow}.`,
      { orderId: order.id },
    );

    const admins = (await this.profiles.list()).filter(
      (p) => p.role === 'admin',
    );
    for (const admin of admins) {
      this.notificationService.notify(
        admin.id,
        'Intra-day insertion expired',
        `Insertion request for order ${order.referenceCode} timed out and was queued for ${tomorrow}.`,
        { orderId: order.id },
      );
    }

    return {
      order: await this.orders.getById(order.id),
      rescheduledTo: tomorrow,
    };
  }

  /** Sweeps all pending insertions past their response deadline. */
  async expireOverdueInsertions(): Promise<number> {
    const now = this.clock.now().getTime();
    const overdue = (await this.orders.list()).filter(
      (order) =>
        order.currentStatus === 'order_placed' &&
        order.intradayExpiresAt &&
        new Date(order.intradayExpiresAt).getTime() < now,
    );

    for (const order of overdue) {
      try {
        await this.expireInsertion(order);
      } catch (error) {
        this.logger.warn(
          `Failed to expire insertion for order ${order.id}: ${error}`,
        );
      }
    }

    return overdue.length;
  }
}
