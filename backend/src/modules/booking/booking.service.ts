import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { getLegEditability } from './booking-edit-rules';
import { RescheduleBookingDto } from './dto/reschedule-booking.dto';
import { UpdateBookingContactsDto } from './dto/update-booking-contacts.dto';
import {
  getCurrentTestRunId,
  isSeedingRun,
} from '../../common/request-context';
import { ClockService } from '../../common/clock/clock.service';
import { ConfigService } from '@nestjs/config';
import { assignNearestHub } from '../../common/utils/hub-assignment';
import {
  isWithinCoverage,
  RENIER_EXPRESS_COVERAGE_MESSAGE,
} from '../../common/utils/coverage-zone';
import {
  isSameLocation,
  SAME_ADDRESS_MESSAGE,
} from '../../common/utils/distinct-addresses';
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
import { ReferenceCodeRepository } from '../../repositories/reference-code.repository';
import { RiderLocationRepository } from '../../repositories/rider-location.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { EncryptedArchiveRepository } from '../../repositories/encrypted-archive.repository';
import { AppStore } from '../../store/app.store';
import {
  HubId,
  Order,
  OrderStatus,
  Profile,
  Stop,
  Batch,
} from '../../store/types';
import { AiService } from '../ai/ai.service';
import { NotificationService } from '../notification/notification.service';
import { SettingsService } from '../settings/settings.service';
import { UploadService } from '../upload/upload.service';
import {
  buildPage,
  DEFAULT_PAGE_LIMIT,
  PaginationQueryDto,
} from '../../common/dto/pagination.dto';
import { CreateBookingDto } from './dto/create-booking.dto';
import { isNumber } from 'class-validator';
import {
  ItemHandlingDto,
  ITEM_DIMENSION_MAX_CM,
  ITEM_WEIGHT_MAX_KG,
  optionalNumber,
} from './dto/item-handling.dto';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import {
  earliestBookablePickupDate,
  isPastDailyCutoff,
} from '../../common/utils/booking-cutoff';

/** Validate internal callers as well as HTTP clients before storing a parcel. */
export function normalizeItemHandling(dto: ItemHandlingDto) {
  const measurement = (
    raw: unknown,
    label: string,
    minimum: number,
    maximum: number,
    unit: string,
  ): number => {
    const value = optionalNumber({ value: raw });
    if (value == null) {
      throw new BadRequestException(`${label} is required.`);
    }
    const decimalPlaces = unit === 'kg' ? 3 : 2;
    if (!isNumber(value, { maxDecimalPlaces: decimalPlaces })) {
      throw new BadRequestException(
        `${label} must be a number with at most ${decimalPlaces} decimal places.`,
      );
    }
    const number = value;
    if (number < minimum) {
      throw new BadRequestException(
        `${label} must be at least ${minimum} ${unit}.`,
      );
    }
    if (number > maximum) {
      throw new BadRequestException(
        unit === 'kg'
          ? `Weight can be at most ${ITEM_WEIGHT_MAX_KG} kg.`
          : `Each side can be at most ${ITEM_DIMENSION_MAX_CM} cm.`,
      );
    }
    return number;
  };

  return {
    itemLengthCm: measurement(
      dto.itemLengthCm,
      'Length',
      0.1,
      ITEM_DIMENSION_MAX_CM,
      'cm',
    ),
    itemWidthCm: measurement(
      dto.itemWidthCm,
      'Width',
      0.1,
      ITEM_DIMENSION_MAX_CM,
      'cm',
    ),
    itemHeightCm: measurement(
      dto.itemHeightCm,
      'Height',
      0.1,
      ITEM_DIMENSION_MAX_CM,
      'cm',
    ),
    itemWeightKg: measurement(
      dto.itemWeightKg,
      'Weight',
      0.01,
      ITEM_WEIGHT_MAX_KG,
      'kg',
    ),
    isFragile: dto.isFragile === true,
    isPerishable: dto.isPerishable === true,
    keepUpright: dto.keepUpright === true,
    handlingNotes: dto.handlingNotes,
  };
}

@Injectable()
export class BookingService {
  constructor(
    private readonly clock: ClockService,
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
    private readonly referenceCodes: ReferenceCodeRepository,
    private readonly unitOfWork: UnitOfWork,
    private readonly riderLocations: RiderLocationRepository,
    private readonly archives: EncryptedArchiveRepository,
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
    this.validatePickupDate(pickupDate);
    if (deliveryDate.slice(0, 10) < pickupDateKey) {
      throw new BadRequestException(
        'Delivery date must be on or after pickup date',
      );
    }
  }

  private validatePickupDate(pickupDate: string): void {
    const pickupDateKey = pickupDate.slice(0, 10);
    const today = philippineDateKey(this.clock.now());
    const cutoffTime = this.settingsService.getCutoffTime();
    // Simulation books "today" for each simulated day, so it is exempt from
    // the earliest-bookable rule.
    //
    // Two conditions, not one. The run tag covers a caller driving the API
    // over HTTP — the e2e and QA suites building a same-day fleet scenario —
    // and is only readable at all while SIMULATION_ENABLED is on, because the
    // middleware that reads the header is gated on the same flag. The seeding
    // flag covers the scenario runner, which needs the exemption whether or
    // not it is tagging its rows: a live-visibility run writes untagged rows,
    // and keyed on the tag alone it would silently book nothing for the
    // current day and produce no settled history, batches or proofs at all.
    const simulating = isSeedingRun() || !!getCurrentTestRunId();
    const minimumPickupDate = simulating
      ? today
      : earliestBookablePickupDate(cutoffTime, this.clock.now());

    if (pickupDateKey < minimumPickupDate) {
      throw new BadRequestException(
        isPastDailyCutoff(cutoffTime, this.clock.now()) &&
          pickupDateKey >= addDaysToDateKey(today, 1)
          ? `Bookings placed after the daily ${cutoffTime} cutoff start on ${minimumPickupDate}. Please choose a later pickup date.`
          : 'Pickup date must be at least tomorrow',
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
    const areas = this.settingsService.getCoverageAreas();
    if (
      !isWithinCoverage(pickupLat, pickupLng, areas) ||
      !isWithinCoverage(dropoffLat, dropoffLng, areas)
    ) {
      throw new BadRequestException(RENIER_EXPRESS_COVERAGE_MESSAGE);
    }
  }

  /**
   * A booking whose pickup and drop-off are one place is not a delivery. The
   * check lives here rather than only in the mobile form because the form is
   * one client of this endpoint, not its gate.
   */
  private validateDistinctAddresses(
    dto: Pick<
      CreateBookingDto,
      | 'pickupAddress'
      | 'pickupLat'
      | 'pickupLng'
      | 'dropoffAddress'
      | 'dropoffLat'
      | 'dropoffLng'
    >,
  ): void {
    if (
      isSameLocation(
        dto.pickupAddress,
        dto.pickupLat,
        dto.pickupLng,
        dto.dropoffAddress,
        dto.dropoffLat,
        dto.dropoffLng,
      )
    ) {
      throw new BadRequestException(SAME_ADDRESS_MESSAGE);
    }
  }

  private async generateReferenceCode(date: Date): Promise<string> {
    const dateKey = philippineDateKey(date);
    const sequence = await this.referenceCodes.nextSequence(
      dateKey.replace(/-/g, ''),
    );
    return `RE-${dateKey.replace(/-/g, '')}-${String(sequence).padStart(4, '0')}`;
  }

  /**
   * Serializes bookings for one delivery date so the capacity check and the
   * insert cannot interleave. Without it two concurrent bookings at the limit
   * both read a passing count and both commit, putting the day over capacity.
   */
  private async reserveCapacity(deliveryDate: string): Promise<void> {
    await this.unitOfWork.lock(`booking-capacity:${deliveryDate}`);
    const limit = (await this.aiService.getEffectiveDailyCapacity(deliveryDate))
      .limit;
    if ((await this.orders.countForDeliveryDate(deliveryDate)) >= limit) {
      throw new BadRequestException('Selected delivery date is at capacity');
    }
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

  listOwnBookings(user: Profile, query: PaginationQueryDto = {}) {
    return this.listBookingsPage(query, user.id);
  }

  listAllBookings(query: PaginationQueryDto = {}) {
    return this.listBookingsPage(query);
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
          stops.map((stop) => stop.batchId).filter((id): id is string => !!id),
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

    // When retention ran and whether the original details were archived is
    // for admins only; members and riders get the booking without either.
    const { anonymizedAt, ...bookingFields } = order;
    const archiveState =
      user.role === 'admin'
        ? {
            anonymizedAt: anonymizedAt ?? null,
            hasArchive: await this.archives.existsForOrder(order.id),
          }
        : {};

    return {
      ...bookingFields,
      ...archiveState,
      history: await this.history.listForOrder(order.id),
      pickupStop,
      deliveryStop,
      editability: getLegEditability(
        order,
        pickupStop,
        deliveryStop,
        await this.editBatches(stops),
      ),
      pickupProof: pickupProofWithSignedUrl,
      pod: podWithSignedUrls,
      rating,
      canRate:
        user.role === 'member' &&
        order.senderId === user.id &&
        order.currentStatus === 'delivered' &&
        !rating &&
        !!pod?.riderId,
      // Whether a rider is assigned is useful to the client; which rider is
      // not, and handing out the id is what made rider tracking enumerable.
      // Identity now comes from GET /bookings/:id/tracking, scoped per order.
      hasAssignedRider: Boolean(
        assignedBatch?.isConfirmed && assignedBatch.assignedRiderId,
      ),
      orderedByName: orderedBy?.fullName,
      orderedByContact: orderedBy?.contactNumber,
    };
  }

  /**
   * Live tracking for one booking.
   *
   * The rider is resolved server-side from the booking, so the client never
   * receives a rider id and cannot ask about a rider it has no relationship
   * with. The previous `GET /gps/rider/:riderId/latest` route accepted any id
   * from any member, which let anyone who had ever been delivered to follow
   * that rider indefinitely.
   *
   * Tracking is available only while the order is out for delivery — the same
   * window in which the rider app is permitted to report a position.
   */
  async getTracking(user: Profile, bookingId: string) {
    // Reuses the booking's own authorization: members see only their own
    // orders, riders only ones they are assigned to.
    const detail = await this.getBooking(user, bookingId);

    const unavailable = {
      available: false as const,
      status: detail.currentStatus,
      rider: null,
      location: null,
    };

    if (detail.currentStatus !== 'out_for_delivery') {
      return unavailable;
    }

    const deliveryStop = (await this.stops.listForOrder(bookingId)).find(
      (stop) => stop.type === 'delivery',
    );
    const batch = deliveryStop?.batchId
      ? await this.batches.getById(deliveryStop.batchId)
      : undefined;
    if (!batch?.isConfirmed || !batch.assignedRiderId) {
      return unavailable;
    }

    const riderProfile = await this.riderProfiles.getById(
      batch.assignedRiderId,
    );
    const riderUser = riderProfile
      ? await this.profiles.getById(riderProfile.profileId)
      : undefined;
    if (!riderProfile || !riderUser) {
      return unavailable;
    }

    const [ratings, location, photoUrl] = await Promise.all([
      this.ratings.listForRider(riderProfile.id),
      this.riderLocations.getLatest(riderProfile.id),
      riderUser.avatarPath
        ? this.uploadService.createSignedUrl('avatars', riderUser.avatarPath)
        : Promise.resolve(undefined),
    ]);

    const ratingCount = ratings.length;
    const ratingAverage =
      ratingCount === 0
        ? null
        : Math.round(
            (ratings.reduce((sum, rating) => sum + rating.stars, 0) /
              ratingCount) *
              100,
          ) / 100;

    return {
      available: true as const,
      status: detail.currentStatus,
      rider: {
        // A customer needs to recognise who is at the door and be able to
        // reach them; a bare UUID told them nothing.
        firstName: riderUser.fullName.split(' ')[0],
        fullName: riderUser.fullName,
        contactNumber: riderUser.contactNumber,
        vehiclePlate: riderProfile.vehiclePlate ?? null,
        photoUrl: photoUrl ?? null,
        ratingAverage,
        ratingCount,
      },
      location: location
        ? {
            latitude: location.latitude,
            longitude: location.longitude,
            accuracy: location.accuracy ?? null,
            heading: location.heading ?? null,
            speed: location.speed ?? null,
            recordedAt: location.recordedAt,
          }
        : null,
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
    this.validateDistinctAddresses(dto);
    const handling = normalizeItemHandling(dto);

    const deliveryDate = dto.preferredDeliveryDate.slice(0, 10);

    // Everything from here to the training-data write is one unit: an order
    // that reaches the database without both of its stops is invisible to
    // routing and can never be batched.
    const { order, confirmed } = await this.unitOfWork.run(async () => {
      await this.reserveCapacity(deliveryDate);

      const assignedHub = assignNearestHub(
        dto.dropoffLat,
        dto.dropoffLng,
        this.getHubCoordinates(),
      );
      const referenceCode = await this.generateReferenceCode(this.clock.now());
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
        ...handling,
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

      return { order, confirmed };
    });

    // Side effects run only once the booking is durably committed, so a
    // rolled-back attempt can never leave a notification behind for an order
    // that does not exist.
    void this.aiService.maybeRetrainOnDataGrowth();

    for (const admin of await this.profiles.listByRole('admin')) {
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
      { orderId: order.id, status: 'confirmed' },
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
    this.validateDistinctAddresses(dto);
    const handling = normalizeItemHandling(dto);
    const deliveryDate = dto.preferredDeliveryDate.slice(0, 10);

    const confirmed = await this.unitOfWork.run(async () => {
      await this.reserveCapacity(deliveryDate);

      const assignedHub = assignNearestHub(
        dto.dropoffLat,
        dto.dropoffLng,
        this.getHubCoordinates(),
      );
      const referenceCode = await this.generateReferenceCode(this.clock.now());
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
        ...handling,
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

      const created = await this.transitionOrder(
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

      return created;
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

    const memberCancellableStatuses = ['order_placed', 'confirmed'];
    const adminCancellableStatuses = [
      'order_placed',
      'confirmed',
      'batched',
      'assigned',
    ];
    const cancellableStatuses =
      user.role === 'member'
        ? memberCancellableStatuses
        : adminCancellableStatuses;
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
      cancelledAt: this.clock.now().toISOString(),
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

  private async editBatches(stops: Stop[]): Promise<Batch[]> {
    const ids = [
      ...new Set(stops.flatMap((stop) => (stop.batchId ? [stop.batchId] : []))),
    ];
    const batches = await Promise.all(
      ids.map((id) => this.batches.getById(id)),
    );
    return batches.filter((batch): batch is Batch => !!batch);
  }

  private async editableBooking(user: Profile, bookingId: string) {
    const order = await this.orders.getById(bookingId);
    if (!order || (user.role === 'member' && order.senderId !== user.id)) {
      throw new NotFoundException('Booking not found');
    }
    const stops = await this.stops.listForOrder(order.id);
    const pickup = stops.find((stop) => stop.type === 'pickup');
    const delivery = stops.find((stop) => stop.type === 'delivery');
    const batches = await this.editBatches(stops);
    return {
      order,
      stops,
      pickup,
      delivery,
      batches,
      editability: getLegEditability(order, pickup, delivery, batches),
    };
  }

  async rescheduleBooking(
    user: Profile,
    bookingId: string,
    newDateRaw: string,
  ) {
    return this.rescheduleCore(user, bookingId, { newDate: newDateRaw });
  }

  async rescheduleBookingLegs(
    user: Profile,
    bookingId: string,
    dto: RescheduleBookingDto,
  ) {
    return this.rescheduleCore(user, bookingId, dto);
  }

  private async rescheduleCore(
    user: Profile,
    bookingId: string,
    dto: RescheduleBookingDto,
  ) {
    const legacy = dto.newDate !== undefined;
    if (
      (legacy &&
        (dto.pickupDate !== undefined || dto.deliveryDate !== undefined)) ||
      (!legacy &&
        dto.pickupDate === undefined &&
        dto.deliveryDate === undefined)
    ) {
      throw new BadRequestException(
        'Use newDate alone or pickupDate and/or deliveryDate',
      );
    }
    const order = await this.unitOfWork.run(async () => {
      const { order, stops, editability, batches } = await this.editableBooking(
        user,
        bookingId,
      );
      if (dto.pickupDate !== undefined && editability.pickup.locked) {
        throw new BadRequestException('Pickup can no longer be rescheduled');
      }
      if (
        (legacy || dto.deliveryDate !== undefined) &&
        editability.delivery.locked
      ) {
        throw new BadRequestException('Delivery can no longer be rescheduled');
      }
      const today = philippineDateKey(this.clock.now());
      let pickupDate =
        dto.pickupDate?.slice(0, 10) ?? order.preferredPickupDate;
      const deliveryDate =
        (dto.newDate ?? dto.deliveryDate)?.slice(0, 10) ??
        order.preferredDeliveryDate;
      if (dto.pickupDate !== undefined) this.validatePickupDate(pickupDate);
      // Batch generation matches dates exactly, so an open past pickup would be stranded.
      if (!editability.pickup.locked) {
        if (pickupDate < today) pickupDate = today;
        if (legacy && pickupDate > deliveryDate) pickupDate = deliveryDate;
      }
      if (deliveryDate < today) {
        throw new BadRequestException(
          'New delivery date cannot be in the past',
        );
      }
      if (deliveryDate < pickupDate) {
        throw new BadRequestException(
          'Delivery date must be on or after pickup date',
        );
      }
      if (
        pickupDate === order.preferredPickupDate &&
        deliveryDate === order.preferredDeliveryDate
      ) {
        throw new BadRequestException(
          'Select a different date to reschedule to',
        );
      }
      if (deliveryDate !== order.preferredDeliveryDate)
        await this.reserveCapacity(deliveryDate);
      // Only a leg whose date this request changed is touched. Comparing with
      // the stop instead would catch a locked stop whose date has drifted from
      // the order's, and strip it of its batch and its completed flag.
      const pickupMoved = pickupDate !== order.preferredPickupDate;
      const deliveryMoved = deliveryDate !== order.preferredDeliveryDate;
      const affectedBatchIds = new Set<string>();
      for (const stop of stops) {
        if (!(stop.type === 'pickup' ? pickupMoved : deliveryMoved)) continue;
        const date = stop.type === 'pickup' ? pickupDate : deliveryDate;
        if (stop.batchId) affectedBatchIds.add(stop.batchId);
        await this.stops.update(stop.id, {
          scheduledDate: date,
          batchId: null,
          routeSequenceIndex: null,
          isCompleted: false,
          completedAt: null,
        });
      }
      for (const batchId of affectedBatchIds) {
        if (!batches.some((batch) => batch.id === batchId)) continue;
        const remaining = (await this.stops.list()).filter(
          (stop) => stop.batchId === batchId,
        );
        await this.batches.update(batchId, {
          stopCount: remaining.length,
          isRouteOptimized: false,
        });
      }
      // A completed stop stays on its batch for the record, so it says nothing
      // about work still to come. Counting it would hold a delivery-phase order
      // at `batched`, a status batch generation never picks up.
      const stillConfirmed = (await this.stops.listForOrder(order.id)).some(
        (stop) =>
          !stop.isCompleted &&
          batches.some(
            (batch) => batch.id === stop.batchId && batch.isConfirmed,
          ),
      );
      // A confirmed pickup still needs the rider's assigned -> out_for_pickup edge.
      const reset =
        order.currentStatus === 'failed_attempt' ||
        (['confirmed', 'batched', 'assigned'].includes(order.currentStatus) &&
          !stillConfirmed);
      const updated = await this.orders.update(order.id, {
        preferredPickupDate: pickupDate,
        preferredDeliveryDate: deliveryDate,
        ...(order.currentStatus === 'failed_attempt'
          ? { failedAttemptCount: 0 }
          : {}),
      });
      if (reset) {
        const rescheduled = await this.transitionOrder(
          updated,
          'rescheduled',
          user.id,
          `Rescheduled: pickup ${pickupDate}, delivery ${deliveryDate}`,
        );
        await this.transitionOrder(
          rescheduled,
          'confirmed',
          user.id,
          'Re-entered batching after reschedule',
        );
      }
      return updated;
    });
    this.notificationService.notify(
      order.senderId,
      'Booking rescheduled',
      `Your booking ${order.referenceCode} is now scheduled for pickup on ${order.preferredPickupDate} and delivery on ${order.preferredDeliveryDate}.`,
      { orderId: order.id },
      false,
      'booking',
    );
    return this.getBooking(user, order.id);
  }

  async updateBookingContacts(
    user: Profile,
    bookingId: string,
    dto: UpdateBookingContactsDto,
  ) {
    const pickupNamed =
      dto.pickupContactName !== undefined ||
      dto.pickupContactNumber !== undefined;
    const deliveryNamed =
      dto.deliveryContactName !== undefined ||
      dto.deliveryContactNumber !== undefined;
    if (!pickupNamed && !deliveryNamed)
      throw new BadRequestException('At least one contact field is required');
    const order = await this.unitOfWork.run(async () => {
      const { order, pickup, delivery, editability } =
        await this.editableBooking(user, bookingId);
      if (pickupNamed && editability.pickup.locked)
        throw new BadRequestException('Pickup contact is locked');
      if (deliveryNamed && editability.delivery.locked)
        throw new BadRequestException('Delivery contact is locked');
      const pickupChanged =
        pickupNamed &&
        ((dto.pickupContactName !== undefined &&
          dto.pickupContactName !== pickup?.contactName) ||
          (dto.pickupContactNumber !== undefined &&
            dto.pickupContactNumber !== pickup?.contactNumber));
      const deliveryChanged =
        deliveryNamed &&
        ((dto.deliveryContactName !== undefined &&
          dto.deliveryContactName !== delivery?.contactName) ||
          (dto.deliveryContactNumber !== undefined &&
            dto.deliveryContactNumber !== delivery?.contactNumber));
      if (!pickupChanged && !deliveryChanged)
        throw new BadRequestException('Contact details have not changed');
      if (pickupChanged && pickup)
        await this.stops.update(pickup.id, {
          ...(dto.pickupContactName !== undefined
            ? { contactName: dto.pickupContactName }
            : {}),
          ...(dto.pickupContactNumber !== undefined
            ? { contactNumber: dto.pickupContactNumber }
            : {}),
        });
      if (deliveryChanged && delivery) {
        await this.stops.update(delivery.id, {
          ...(dto.deliveryContactName !== undefined
            ? { contactName: dto.deliveryContactName }
            : {}),
          ...(dto.deliveryContactNumber !== undefined
            ? { contactNumber: dto.deliveryContactNumber }
            : {}),
        });
        await this.orders.update(order.id, {
          ...(dto.deliveryContactName !== undefined
            ? { recipientName: dto.deliveryContactName }
            : {}),
          ...(dto.deliveryContactNumber !== undefined
            ? { recipientContact: dto.deliveryContactNumber }
            : {}),
        });
      }
      return order;
    });
    if (user.role === 'admin' && order.senderId !== user.id)
      this.notificationService.notify(
        order.senderId,
        'Booking contacts updated',
        `Contact details for your booking ${order.referenceCode} were updated.`,
        { orderId: order.id },
        false,
        'booking',
      );
    return this.getBooking(user, order.id);
  }

  /**
   * One bounded page of bookings, with the search applied in the database.
   * The list endpoints previously returned every order and the admin screen
   * paged and searched what it had already downloaded.
   */
  private async listBookingsPage(query: PaginationQueryDto, senderId?: string) {
    const limit = query.limit ?? DEFAULT_PAGE_LIMIT;
    const offset = query.offset ?? 0;

    const { items: orders, total } = await this.orders.listPage({
      limit,
      offset,
      search: query.search,
      senderId,
    });

    // Only the senders and stops for this page, not every profile and stop
    // in the system.
    const [senders, stopLists] = await Promise.all([
      Promise.all(
        [...new Set(orders.map((order) => order.senderId))].map((id) =>
          this.profiles.getById(id),
        ),
      ),
      Promise.all(orders.map((order) => this.stops.listForOrder(order.id))),
    ]);

    const senderById = new Map(
      senders
        .filter((profile): profile is Profile => Boolean(profile))
        .map((profile) => [profile.id, profile] as const),
    );
    const deliveryBatchByOrderId = new Map(
      orders.map((order, index) => [
        order.id,
        stopLists[index].find((stop) => stop.type === 'delivery')?.batchId,
      ]),
    );

    return buildPage(
      orders.map((order) => ({
        ...order,
        senderName: senderById.get(order.senderId)?.fullName,
        batchId: deliveryBatchByOrderId.get(order.id),
      })),
      total,
      { limit, offset },
    );
  }
}
