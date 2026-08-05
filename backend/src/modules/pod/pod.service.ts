import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { haversineKm } from '../../common/utils/haversine';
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
import { NotificationService } from '../notification/notification.service';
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
      throw new BadRequestException('Order must be out for delivery before POD');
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

    const amountCollected = dto.amountCollected == null
      ? undefined
      : this.roundMoney(dto.amountCollected);
    const expectedCollectionAmount = order.totalCollectionAmount ?? 0;
    if (expectedCollectionAmount > 0 && dto.paymentStatus === 'paid' && amountCollected == null) {
      throw new BadRequestException(
        'Enter the amount collected before completing delivery',
      );
    }

    const pod =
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
        capturedAt: new Date().toISOString(),
        latitude: dto.latitude,
        longitude: dto.longitude,
      }));

    await this.stops.update(stop.id, {
      isCompleted: true,
      completedAt: new Date().toISOString(),
      riderRemarks: dto.remarks,
    });

    const fromStatus = order.currentStatus;
    const updatedOrder = await this.orders.update(order.id, {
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

    const admin = (await this.profiles.list()).find(
      (profile) => profile.role === 'admin',
    );
    if (admin) {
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
    const ofdEntry = historyEntries.find((h) => h.toStatus === 'out_for_delivery');
    const deliveredEntry = historyEntries.find((h) => h.toStatus === 'delivered');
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
