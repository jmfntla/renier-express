import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { getCurrentTestRunId } from '../../common/request-context';
import { ConfigService } from '@nestjs/config';
import { assignNearestHub } from '../../common/utils/hub-assignment';
import {
  isWithinRenierExpressCoverage,
  RENIER_EXPRESS_COVERAGE_MESSAGE,
} from '../../common/utils/coverage-zone';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';
import { RatingRepository } from '../../repositories/rating.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { HubId, Order, OrderStatus, Profile } from '../../store/types';
import { AiService } from '../ai/ai.service';
import { NotificationService } from '../notification/notification.service';
import { SettingsService } from '../settings/settings.service';
import { UploadService } from '../upload/upload.service';
import { CreateBookingDto } from './dto/create-booking.dto';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import {
  earliestBookablePickupDate,
  isPastDailyCutoff,
} from '../../common/utils/booking-cutoff';

@Injectable()
export class BookingService {
  constructor(
    private readonly store: AppStore,
    private readonly batches: BatchRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly pods: ProofOfDeliveryRepository,
    private readonly pickupProofs: ProofOfPickupRepository,
    private readonly ratings: RatingRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly profiles: ProfileRepository,
    private readonly trainingData: AiTrainingDataRepository,
    private readonly configService: ConfigService,
    private readonly notificationService: NotificationService,
    private readonly settingsService: SettingsService,
    private readonly uploadService: UploadService,
    private readonly aiService: AiService,
  ) {}

  private getHubCoordinates(): Record<
    HubId,
    { latitude: number; longitude: number }
  > {
    return {
      bulacan: {
        latitude: Number(this.configService.get('HUB_BULACAN_LAT', '14.7946')),
        longitude: Number(
          this.configService.get('HUB_BULACAN_LNG', '120.8799'),
        ),
      },
      makati: {
        latitude: Number(this.configService.get('HUB_MAKATI_LAT', '14.5547')),
        longitude: Number(this.configService.get('HUB_MAKATI_LNG', '121.0244')),
      },
    };
  }

  private validateBookingDates(pickupDate: string, deliveryDate: string): void {
    const pickupDateKey = pickupDate.slice(0, 10);
    const deliveryDateKey = deliveryDate.slice(0, 10);
    const today = philippineDateKey();
    const cutoffTime = this.settingsService.getCutoffTime();
    const minimumPickupDate = getCurrentTestRunId()
      ? today
      : earliestBookablePickupDate(cutoffTime);

    if (pickupDateKey < minimumPickupDate) {
      throw new BadRequestException(
        isPastDailyCutoff(cutoffTime) &&
        pickupDateKey >= addDaysToDateKey(today, 1)
          ? `Bookings placed after the daily ${cutoffTime} cutoff start on ${minimumPickupDate}. Please choose a later pickup date.`
          : 'Pickup date must be at least tomorrow',
      );
    }

    if (deliveryDateKey < pickupDateKey) {
      throw new BadRequestException(
        'Delivery date must be on or after pickup date',
      );
    }
  }

  private requireApprovedMember(user: Profile): void {
    if (
      user.role !== 'member' ||
      user.registrationStatus !== 'approved' ||
      !user.isActive
    ) {
      throw new BadRequestException(
        'Only approved members can create bookings',
      );
    }
  }

  private validateCoverageArea(
    pickupLat: number,
    pickupLng: number,
    dropoffLat: number,
    dropoffLng: number,
  ): void {
    if (
      !isWithinRenierExpressCoverage(pickupLat, pickupLng) ||
      !isWithinRenierExpressCoverage(dropoffLat, dropoffLng)
    ) {
      throw new BadRequestException(RENIER_EXPRESS_COVERAGE_MESSAGE);
    }
  }

  private async generateReferenceCode(date: Date): Promise<string> {
    const dateToken = philippineDateKey(date).replace(/-/g, '');
    const count = await this.orders.countCreatedOnDate(date);
    return `RE-${dateToken}-${String(count + 1).padStart(4, '0')}`;
  }

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  private normalizePaymentOnDelivery(
    dto: Pick<
      CreateBookingDto,
      'paymentOnDelivery' | 'codAmount' | 'deliveryFeeAmount'
    >,
  ) {
    const paymentOnDelivery = dto.paymentOnDelivery === true;
    const codAmount =
      dto.codAmount == null ? 0 : this.roundMoney(dto.codAmount);
    const deliveryFeeAmount = this.settingsService.getDeliveryFeePhp();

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

  private async transitionOrder(
    order: Order,
    status: OrderStatus,
    changedBy?: string,
    remarks?: string,
  ): Promise<Order> {
    const updated = await this.orders.update(order.id, {
      currentStatus: status,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: order.currentStatus,
      toStatus: status,
      changedBy,
      remarks,
    });
    return updated;
  }

  listOwnBookings(user: Profile) {
    return this.listBookings({ senderId: user.id });
  }

  listAllBookings() {
    return this.listBookings();
  }

  async getBooking(user: Profile, bookingId: string) {
    const order = await this.orders.getById(bookingId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }

    if (user.role === 'member' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }

    const stops = await this.stops.listForOrder(order.id);
    const pod = await this.pods.getForOrder(order.id);
    const pickupProof = await this.pickupProofs.getForOrder(order.id);
    if (user.role === 'rider') {
      const rider = await this.riderProfiles.getByProfileId(user.id);
      if (!rider) {
        throw new NotFoundException('Booking not found');
      }

      const assignedBatchIds = [
        ...new Set(
          stops
            .map((stop) => stop.batchId)
            .filter((id): id is string => !!id),
        ),
      ];
      const assignedBatches = await Promise.all(
        assignedBatchIds.map((batchId) => this.batches.getById(batchId)),
      );
      const isAssignedRider = assignedBatches.some(
        (batch) => batch?.assignedRiderId === rider.id,
      );
      const hasSubmittedProof =
        pod?.riderId === rider.id || pickupProof?.riderId === rider.id;
      if (!isAssignedRider && !hasSubmittedProof) {
        throw new NotFoundException('Booking not found');
      }
    }

    const pickupStop = stops.find((stop) => stop.type === 'pickup');
    const deliveryStop = stops.find((stop) => stop.type === 'delivery');
    const rating = await this.ratings.getForOrder(order.id);
    const orderedBy = await this.profiles.getById(order.senderId);
    const assignedBatch = deliveryStop?.batchId
      ? await this.batches.getById(deliveryStop.batchId)
      : undefined;
    const podWithSignedUrls = pod
      ? {
          ...pod,
          photoUrl: await this.uploadService.createSignedUrl(
            'pod-photos',
            pod.photoPath,
          ),
          signatureUrl: await this.uploadService.createSignedUrl(
            'signatures',
            pod.signaturePath,
          ),
        }
      : undefined;
    const pickupProofWithSignedUrl = pickupProof
      ? {
          ...pickupProof,
          photoUrl: await this.uploadService.createSignedUrl(
            'pickup-photos',
            pickupProof.photoPath,
          ),
        }
      : undefined;

    return {
      ...order,
      history: await this.history.listForOrder(order.id),
      pickupStop,
      deliveryStop,
      pickupProof: pickupProofWithSignedUrl,
      pod: podWithSignedUrls,
      rating,
      canRate:
        user.role === 'member' &&
        order.senderId === user.id &&
        order.currentStatus === 'delivered' &&
        !rating &&
        !!pod?.riderId,
      assignedRiderId: assignedBatch?.isConfirmed
        ? assignedBatch.assignedRiderId
        : undefined,
      orderedByName: orderedBy?.fullName,
      orderedByContact: orderedBy?.contactNumber,
    };
  }

  async createBooking(user: Profile, dto: CreateBookingDto) {
    this.requireApprovedMember(user);
    this.validateBookingDates(
      dto.preferredPickupDate,
      dto.preferredDeliveryDate,
    );
    this.validateCoverageArea(
      dto.pickupLat,
      dto.pickupLng,
      dto.dropoffLat,
      dto.dropoffLng,
    );

    const deliveryDate = dto.preferredDeliveryDate.slice(0, 10);
    const dailyCapacityLimit = (
      await this.aiService.getEffectiveDailyCapacity(deliveryDate)
    ).limit;
    if (
      (await this.orders.countForDeliveryDate(deliveryDate)) >=
      dailyCapacityLimit
    ) {
      throw new BadRequestException('Selected delivery date is at capacity');
    }

    const assignedHub = assignNearestHub(
      dto.dropoffLat,
      dto.dropoffLng,
      this.getHubCoordinates(),
    );
    const referenceCode = await this.generateReferenceCode(new Date());
    const paymentOnDelivery = this.normalizePaymentOnDelivery(dto);

    const order = await this.orders.create({
      referenceCode,
      senderId: user.id,
      recipientId: dto.recipientId,
      recipientName: dto.recipientName,
      recipientContact: dto.recipientContact,
      pickupAddress: dto.pickupAddress,
      pickupLatitude: dto.pickupLat,
      pickupLongitude: dto.pickupLng,
      dropoffAddress: dto.dropoffAddress,
      dropoffLatitude: dto.dropoffLat,
      dropoffLongitude: dto.dropoffLng,
      preferredPickupDate: dto.preferredPickupDate.slice(0, 10),
      preferredDeliveryDate: dto.preferredDeliveryDate.slice(0, 10),
      timeWindowPreference: dto.timeWindowPreference,
      itemDescription: dto.itemDescription,
      itemPhotoPath: dto.itemPhotoPath ?? dto.itemPhotoUrl,
      assignedHub,
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
      paymentOnDelivery: paymentOnDelivery.paymentOnDelivery,
      codAmount: paymentOnDelivery.codAmount,
      deliveryFeeAmount: paymentOnDelivery.deliveryFeeAmount,
      totalCollectionAmount: paymentOnDelivery.totalCollectionAmount,
    });

    await this.stops.create({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: order.preferredPickupDate,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: user.fullName,
      contactNumber: user.contactNumber,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    await this.stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    const confirmed = await this.transitionOrder(
      order,
      'confirmed',
      user.id,
      'Booking confirmed',
    );
    await this.trainingData.create({
      orderId: order.id,
      bookingDate: order.preferredDeliveryDate,
      bookingCountForDate: await this.orders.countForDeliveryDate(
        order.preferredDeliveryDate,
      ),
    });
    void this.aiService.maybeRetrainOnDataGrowth();

    const admin = (await this.profiles.list()).find(
      (profile) => profile.role === 'admin',
    );
    if (admin) {
      this.notificationService.notify(
        admin.id,
        'New booking',
        `Booking ${order.referenceCode} was created by ${user.fullName}`,
        { orderId: order.id },
        false,
        'booking',
      );
    }
    this.notificationService.notify(
      user.id,
      'Booking confirmed',
      `Your booking ${order.referenceCode} is confirmed.`,
      { orderId: order.id },
      false,
      'booking',
    );

    return this.getBooking(user, confirmed.id);
  }

  async createAdminBooking(admin: Profile, dto: CreateBookingDto) {
    // Admins can book for any date including today; capacity cap still applies
    this.validateCoverageArea(
      dto.pickupLat,
      dto.pickupLng,
      dto.dropoffLat,
      dto.dropoffLng,
    );
    const deliveryDate = dto.preferredDeliveryDate.slice(0, 10);
    const dailyCapacityLimit = (
      await this.aiService.getEffectiveDailyCapacity(deliveryDate)
    ).limit;
    if (
      (await this.orders.countForDeliveryDate(deliveryDate)) >=
      dailyCapacityLimit
    ) {
      throw new BadRequestException('Selected delivery date is at capacity');
    }

    const assignedHub = assignNearestHub(
      dto.dropoffLat,
      dto.dropoffLng,
      this.getHubCoordinates(),
    );
    const referenceCode = await this.generateReferenceCode(new Date());
    const paymentOnDelivery = this.normalizePaymentOnDelivery(dto);

    const order = await this.orders.create({
      referenceCode,
      senderId: admin.id,
      recipientId: dto.recipientId,
      recipientName: dto.recipientName,
      recipientContact: dto.recipientContact,
      pickupAddress: dto.pickupAddress,
      pickupLatitude: dto.pickupLat,
      pickupLongitude: dto.pickupLng,
      dropoffAddress: dto.dropoffAddress,
      dropoffLatitude: dto.dropoffLat,
      dropoffLongitude: dto.dropoffLng,
      preferredPickupDate: dto.preferredPickupDate.slice(0, 10),
      preferredDeliveryDate: deliveryDate,
      timeWindowPreference: dto.timeWindowPreference,
      itemDescription: dto.itemDescription ?? 'Admin-created delivery',
      itemPhotoPath: dto.itemPhotoPath ?? dto.itemPhotoUrl,
      assignedHub,
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
      paymentOnDelivery: paymentOnDelivery.paymentOnDelivery,
      codAmount: paymentOnDelivery.codAmount,
      deliveryFeeAmount: paymentOnDelivery.deliveryFeeAmount,
      totalCollectionAmount: paymentOnDelivery.totalCollectionAmount,
    });

    await this.stops.create({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: order.preferredPickupDate,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: dto.senderName ?? admin.fullName,
      contactNumber: dto.senderContact ?? admin.contactNumber,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    await this.stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    const confirmed = await this.transitionOrder(
      order,
      'confirmed',
      admin.id,
      'Admin-created booking',
    );
    await this.trainingData.create({
      orderId: order.id,
      bookingDate: order.preferredDeliveryDate,
      bookingCountForDate: await this.orders.countForDeliveryDate(
        order.preferredDeliveryDate,
      ),
    });
    void this.aiService.maybeRetrainOnDataGrowth();

    return this.getBooking(admin, confirmed.id);
  }

  async cancelBooking(user: Profile, bookingId: string) {
    const order = await this.orders.getById(bookingId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }

    if (user.role === 'member' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }

    const cancellableStatuses = [
      'order_placed',
      'confirmed',
      'batched',
      'assigned',
    ];
    if (!cancellableStatuses.includes(order.currentStatus)) {
      throw new BadRequestException('Booking can no longer be cancelled');
    }

    // Remove stops from their batch before cancelling
    if (['batched', 'assigned'].includes(order.currentStatus)) {
      const orderStops = await this.stops.listForOrder(order.id);
      const affectedBatchIds = new Set<string>();

      for (const stop of orderStops) {
        if (stop.batchId) {
          affectedBatchIds.add(stop.batchId);
          await this.stops.update(stop.id, {
            batchId: null,
            routeSequenceIndex: null,
          });
        }
      }

      // Recalculate stop count for each affected batch
      for (const batchId of affectedBatchIds) {
        const batch = await this.batches.getById(batchId);
        if (!batch) continue;
        const remainingStops = (await this.stops.list()).filter(
          (s) => s.batchId === batchId,
        );
        await this.batches.update(batchId, {
          stopCount: remainingStops.length,
          isRouteOptimized: false,
        });
      }
    }

    const updated = await this.orders.update(order.id, {
      currentStatus: 'cancelled',
      cancelledAt: new Date().toISOString(),
      cancelledBy: user.id,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: order.currentStatus,
      toStatus: 'cancelled',
      changedBy: user.id,
      remarks: 'Booking cancelled',
    });
    return updated;
  }

  async rescheduleBooking(
    user: Profile,
    bookingId: string,
    newDateRaw: string,
  ) {
    const order = await this.orders.getById(bookingId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }

    if (user.role === 'member' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }

    const reschedulableStatuses = [
      'confirmed',
      'batched',
      'assigned',
      'failed_attempt',
    ];
    if (!reschedulableStatuses.includes(order.currentStatus)) {
      throw new BadRequestException(
        'This booking can no longer be rescheduled',
      );
    }

    const newDate = newDateRaw.slice(0, 10);
    const today = philippineDateKey();
    if (newDate < today) {
      throw new BadRequestException('New delivery date cannot be in the past');
    }
    if (newDate === order.preferredDeliveryDate) {
      throw new BadRequestException(
        'Select a different date to reschedule to',
      );
    }

    const dailyCapacityLimit = (
      await this.aiService.getEffectiveDailyCapacity(newDate)
    ).limit;
    if (
      (await this.orders.countForDeliveryDate(newDate)) >= dailyCapacityLimit
    ) {
      throw new BadRequestException('Selected delivery date is at capacity');
    }

    // Detach stops from any batch and move them to the new date so the whole
    // booking re-enters batching cleanly (the model enforces delivery >= pickup).
    const orderStops = await this.stops.listForOrder(order.id);
    const affectedBatchIds = new Set<string>();
    for (const stop of orderStops) {
      if (stop.batchId) {
        affectedBatchIds.add(stop.batchId);
      }
      await this.stops.update(stop.id, {
        batchId: null,
        routeSequenceIndex: null,
        scheduledDate: newDate,
        isCompleted: false,
        completedAt: null,
      });
    }

    for (const batchId of affectedBatchIds) {
      const batch = await this.batches.getById(batchId);
      if (!batch) continue;
      const remainingStops = (await this.stops.list()).filter(
        (s) => s.batchId === batchId,
      );
      await this.batches.update(batchId, {
        stopCount: remainingStops.length,
        isRouteOptimized: false,
      });
    }

    const updatedOrder = await this.orders.update(order.id, {
      preferredPickupDate: newDate,
      preferredDeliveryDate: newDate,
      failedAttemptCount: 0,
    });
    const rescheduled = await this.transitionOrder(
      updatedOrder,
      'rescheduled',
      user.id,
      `Rescheduled to ${newDate}`,
    );
    await this.transitionOrder(
      rescheduled,
      'confirmed',
      user.id,
      'Re-entered batching after reschedule',
    );

    this.notificationService.notify(
      order.senderId,
      'Booking rescheduled',
      `Your booking ${order.referenceCode} is now scheduled for ${newDate}.`,
      { orderId: order.id },
      false,
      'booking',
    );

    return this.getBooking(user, order.id);
  }

  private async listBookings({ senderId }: { senderId?: string } = {}) {
    const [orders, profiles, stops] = await Promise.all([
      senderId ? this.orders.listForSender(senderId) : this.orders.list(),
      this.profiles.list(),
      this.stops.list(),
    ]);

    const profileById = new Map(
      profiles.map((profile) => [profile.id, profile] as const),
    );
    const deliveryStopByOrderId = new Map(
      stops
        .filter((stop) => stop.type === 'delivery')
        .map((stop) => [stop.orderId, stop] as const),
    );

    return [...orders]
      .sort((left, right) =>
        right.preferredDeliveryDate.localeCompare(left.preferredDeliveryDate),
      )
      .map((order) => ({
        ...order,
        senderName: profileById.get(order.senderId)?.fullName,
        batchId: deliveryStopByOrderId.get(order.id)?.batchId,
      }));
  }
}
