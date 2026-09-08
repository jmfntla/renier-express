import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { haversineKm } from '../../common/utils/haversine';
import { ClockService } from '../../common/clock/clock.service';
import {
  philippineDayOfWeek,
  philippineHourOfDay,
} from '../../common/utils/philippine-time';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { NotificationService } from '../notification/notification.service';
import { SettingsService } from '../settings/settings.service';
import { AiService } from '../ai/ai.service';
import { CreatePodDto } from './dto/create-pod.dto';

@Injectable()
export class PodService {
  private readonly logger = new Logger(PodService.name);

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  private formatPhp(amount: number): string {
    return `PHP ${amount.toFixed(2)}`;
  }

  constructor(
    private readonly clock: ClockService,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly pods: ProofOfDeliveryRepository,
    private readonly trainingData: AiTrainingDataRepository,
    private readonly notificationService: NotificationService,
    private readonly ai: AiService,
    private readonly settingsService: SettingsService,
    private readonly unitOfWork: UnitOfWork,
  ) {}

  async create(orderId: string, actor: Profile, dto: CreatePodDto) {
    const rider = await this.riderProfiles.getByProfileId(actor.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    const existingPod = await this.pods.getForOrder(orderId);
    if (existingPod && order.currentStatus === 'delivered') {
      return {
        pod: existingPod,
        order,
      };
    }

    if (order.currentStatus !== 'out_for_delivery') {
      throw new BadRequestException(
        'Order must be out for delivery before POD',
      );
    }

    const stop = await this.stops.getById(dto.stopId);
    if (!stop || stop.orderId !== orderId) {
      throw new NotFoundException('Delivery stop not found');
    }

    const photoPath = dto.photoPath ?? dto.photoUrl;
    const signaturePath = dto.signaturePath ?? dto.signatureUrl;
    if (!photoPath || !signaturePath) {
      throw new BadRequestException('POD photo and signature are required');
    }

    const amountCollected =
      dto.amountCollected == null
        ? undefined
        : this.roundMoney(dto.amountCollected);
    const expectedCollectionAmount = order.totalCollectionAmount ?? 0;
    if (
      expectedCollectionAmount > 0 &&
      dto.paymentStatus === 'paid' &&
      amountCollected == null
    ) {
      throw new BadRequestException(
        'Enter the amount collected before completing delivery',
      );
    }

    // A short payment is a real operational event, but it must be a recorded
    // exception rather than a silent one: previously any figure the rider
    // typed was stored and never compared to what the order was worth.
    const shortfallReason = dto.collectionShortfallReason?.trim();
    if (
      expectedCollectionAmount > 0 &&
      dto.paymentStatus === 'paid' &&
      amountCollected != null
    ) {
      if (amountCollected > expectedCollectionAmount) {
        throw new BadRequestException(
          `Amount collected (${this.formatPhp(amountCollected)}) is more than the ` +
            `${this.formatPhp(expectedCollectionAmount)} due on this order.`,
        );
      }
      if (amountCollected < expectedCollectionAmount && !shortfallReason) {
        throw new BadRequestException(
          `Only ${this.formatPhp(amountCollected)} of ${this.formatPhp(
            expectedCollectionAmount,
          )} was collected. Give a reason for the shortfall to continue.`,
        );
      }
    }

    const fromStatus = order.currentStatus;
    const { pod, updatedOrder } = await this.unitOfWork.run(async () => {
      const createdPod =
        existingPod ??
        (await this.pods.create({
          orderId,
          stopId: dto.stopId,
          riderId: rider.id,
          photoPath,
          signaturePath,
          remarks: dto.remarks,
          paymentStatus: dto.paymentStatus,
          amountCollected,
          collectionShortfallReason:
            amountCollected != null &&
            amountCollected < expectedCollectionAmount
              ? shortfallReason
              : undefined,
          capturedAt: this.clock.now().toISOString(),
          latitude: dto.latitude,
          longitude: dto.longitude,
        }));

      await this.stops.update(stop.id, {
        isCompleted: true,
        completedAt: this.clock.now().toISOString(),
        riderRemarks: dto.remarks,
        // Snapshot who delivered it and what the work was worth. Both were
        // previously derived at read time from the batch assignment and the
        // live commission setting, so reassigning a batch moved past earnings
        // and a rate change rewrote them.
        completedByRiderId: rider.id,
        commissionPhp: this.settingsService.getRiderCommissionPhp(),
      });

      const order2 = await this.orders.update(order.id, {
        paymentStatus: dto.paymentStatus,
        currentStatus: 'delivered',
      });
      await this.history.create({
        orderId: order.id,
        fromStatus,
        toStatus: 'delivered',
        changedBy: actor.id,
        remarks: dto.remarks,
      });

      return { pod: createdPod, updatedOrder: order2 };
    });

    this.writeTrainingData(order.id, stop.id).catch((err: unknown) => {
      this.logger.error(`Failed to write training data: ${err}`);
    });

    this.notificationService.notify(
      order.senderId,
      'Delivery completed',
      `Order ${order.referenceCode} has been delivered with proof of delivery.`,
      {
        orderId: order.id,
        podId: pod.id,
        paymentStatus: dto.paymentStatus,
        amountCollected,
        totalCollectionAmount: order.totalCollectionAmount,
      },
    );

    if (order.recipientId && order.recipientId !== order.senderId) {
      this.notificationService.notify(
        order.recipientId,
        'Delivery completed',
        `Order ${order.referenceCode} has been delivered.`,
        {
          orderId: order.id,
          podId: pod.id,
          paymentStatus: dto.paymentStatus,
          amountCollected,
          totalCollectionAmount: order.totalCollectionAmount,
        },
      );
    }

    // Every admin, not whichever row the database happened to return first:
    // with more than one admin the others were never told, and which one was
    // picked could change between deploys.
    for (const admin of await this.profiles.listByRole('admin')) {
      this.notificationService.notify(
        admin.id,
        'POD submitted',
        `Rider ${actor.fullName} submitted POD for order ${order.referenceCode}.`,
        { orderId: order.id, podId: pod.id },
      );

      if (expectedCollectionAmount > 0) {
        if (dto.paymentStatus === 'unpaid') {
          this.notificationService.notify(
            admin.id,
            'Payment not collected',
            `Rider ${actor.fullName} delivered order ${order.referenceCode} without collecting ${this.formatPhp(expectedCollectionAmount)}.`,
            {
              orderId: order.id,
              podId: pod.id,
              paymentStatus: dto.paymentStatus,
              amountCollected,
              totalCollectionAmount: order.totalCollectionAmount,
            },
            true,
          );
        } else if (
          amountCollected != null &&
          Math.abs(amountCollected - expectedCollectionAmount) > 0.009
        ) {
          this.notificationService.notify(
            admin.id,
            'Payment discrepancy',
            `Order ${order.referenceCode} expected ${this.formatPhp(expectedCollectionAmount)} but rider recorded ${this.formatPhp(amountCollected)}.`,
            {
              orderId: order.id,
              podId: pod.id,
              paymentStatus: dto.paymentStatus,
              amountCollected,
              totalCollectionAmount: order.totalCollectionAmount,
            },
            true,
          );
        }
      }
    }

    return {
      pod,
      order: updatedOrder,
    };
  }

  private async writeTrainingData(orderId: string, stopId: string) {
    const order = await this.orders.getById(orderId);
    if (!order) return;

    const historyEntries = await this.history.listForOrder(orderId);
    const ofdEntry = historyEntries.find(
      (h) => h.toStatus === 'out_for_delivery',
    );
    const deliveredEntry = historyEntries.find(
      (h) => h.toStatus === 'delivered',
    );
    if (!ofdEntry || !deliveredEntry) return;

    const durationMs =
      new Date(deliveredEntry.createdAt).getTime() -
      new Date(ofdEntry.createdAt).getTime();
    const durationMinutes = Math.round(durationMs / 60000);

    const distanceKm = haversineKm(
      order.pickupLatitude,
      order.pickupLongitude,
      order.dropoffLatitude,
      order.dropoffLongitude,
    );

    const ofdDate = new Date(ofdEntry.createdAt);
    const stop = await this.stops.getById(stopId);
    const allStops = stop?.batchId
      ? (await this.stops.list()).filter((s) => s.batchId === stop.batchId)
      : [];
    const batch = stop?.batchId
      ? await this.batches.getById(stop.batchId)
      : undefined;

    await this.trainingData.create({
      orderId,
      bookingDate: order.preferredDeliveryDate,
      bookingCountForDate: 1,
      distanceKm: Math.round(distanceKm * 100) / 100,
      dayOfWeek: philippineDayOfWeek(ofdDate),
      hourOfDay: philippineHourOfDay(ofdDate),
      areaCluster: batch?.clusterLabel,
      batchSize: allStops.length || undefined,
      stopSequencePosition: stop?.routeSequenceIndex,
      actualDeliveryDurationMinutes: durationMinutes,
    });

    // A completed delivery is new labeled signal — refresh models if enough
    // has accumulated since the last retrain.
    void this.ai.maybeRetrainOnDataGrowth();
  }
}
