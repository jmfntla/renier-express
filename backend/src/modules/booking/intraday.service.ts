import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { haversineKm } from '../../common/utils/haversine';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { RiderLocationRepository } from '../../repositories/rider-location.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { Profile, HubId } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import { CreateIntradayDto } from './dto/create-intraday.dto';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import {
  isWithinRenierExpressCoverage,
  RENIER_EXPRESS_COVERAGE_MESSAGE,
} from '../../common/utils/coverage-zone';

const PROXIMITY_RADIUS_KM = 15;
const FLAT_DELIVERY_FEE_PHP = 100;

@Injectable()
export class IntradayService {
  private readonly logger = new Logger(IntradayService.name);

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  private normalizePaymentOnDelivery(dto: Pick<
    CreateIntradayDto,
    'paymentOnDelivery' | 'codAmount' | 'deliveryFeeAmount'
  >) {
    const paymentOnDelivery = dto.paymentOnDelivery === true;
    const codAmount = dto.codAmount == null ? 0 : this.roundMoney(dto.codAmount);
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
    private readonly store: AppStore,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly riderLocations: RiderLocationRepository,
    private readonly notificationService: NotificationService,
    private readonly routeService: RouteService,
  ) {}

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
      !isWithinRenierExpressCoverage(
        dto.pickupLatitude,
        dto.pickupLongitude,
      ) ||
      !isWithinRenierExpressCoverage(
        dto.dropoffLatitude,
        dto.dropoffLongitude,
      )
    ) {
      throw new BadRequestException(RENIER_EXPRESS_COVERAGE_MESSAGE);
    }

    const today = philippineDateKey();
    const riders = await this.riderProfiles.list();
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

      const location = await this.riderLocations.getLatest(rider.id);
      if (!location) continue;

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
        'No nearby rider is available for same-day pickup right now. Please schedule for tomorrow or later.',
      );
    }

    const assignedHub: HubId = dto.pickupLatitude > 14.7 ? 'bulacan' : 'makati';
    const paymentOnDelivery = this.normalizePaymentOnDelivery(dto);

    const order = await this.orders.create({
      referenceCode: this.store.generateReferenceCode(new Date()),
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
      preferredDeliveryDate: today,
      itemDescription: dto.itemDescription,
      assignedHub,
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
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
        expiresAt: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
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

    const existingStops = await this.stops.listForOrder(order.id);
    if (existingStops.some((stop) => stop.batchId === batch.id)) {
      throw new ConflictException(
        'Insertion is already attached to this batch',
      );
    }

    const today = philippineDateKey();

    const pickupStop = await this.stops.create({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: today,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      batchId: batch.id,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const deliveryStop = await this.stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: today,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      batchId: batch.id,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    await this.orders.update(order.id, { currentStatus: 'confirmed' });
    await this.history.create({
      orderId: order.id,
      fromStatus: 'order_placed',
      toStatus: 'confirmed',
      changedBy: user.id,
      remarks: 'Intra-day insertion accepted by rider',
    });
    await this.batches.update(batch.id, {
      stopCount: batch.stopCount + 2,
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

    const tomorrow = addDaysToDateKey(philippineDateKey(), 1);
    await this.orders.update(order.id, {
      currentStatus: 'confirmed',
      preferredPickupDate: tomorrow,
      preferredDeliveryDate: tomorrow,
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

    const admins = (await this.store.listProfiles()).filter(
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
}
