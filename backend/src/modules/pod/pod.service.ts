import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { CreatePodDto } from './dto/create-pod.dto';

@Injectable()
export class PodService {
  constructor(
    private readonly store: AppStore,
    private readonly notificationService: NotificationService,
  ) {}

  create(orderId: string, actor: Profile, dto: CreatePodDto) {
    const rider = this.store.getRiderByProfileId(actor.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const order = this.store.getOrder(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    if (order.currentStatus !== 'out_for_delivery') {
      throw new BadRequestException('Order must be out for delivery before POD');
    }

    const stop = this.store.getStop(dto.stopId);
    if (!stop || stop.orderId !== orderId) {
      throw new NotFoundException('Delivery stop not found');
    }

    const photoPath = dto.photoPath ?? dto.photoUrl;
    const signaturePath = dto.signaturePath ?? dto.signatureUrl;
    if (!photoPath || !signaturePath) {
      throw new BadRequestException('POD photo and signature are required');
    }

    const pod = this.store.createProofOfDelivery({
      orderId,
      stopId: dto.stopId,
      riderId: rider.id,
      photoPath,
      signaturePath,
      remarks: dto.remarks,
      paymentStatus: dto.paymentStatus,
      capturedAt: new Date().toISOString(),
      latitude: dto.latitude,
      longitude: dto.longitude,
    });

    stop.isCompleted = true;
    stop.completedAt = new Date().toISOString();
    stop.riderRemarks = dto.remarks;
    this.store.saveStop(stop);

    order.paymentStatus = dto.paymentStatus;
    this.store.saveOrder(order);
    this.store.transitionOrder(order.id, 'delivered', actor.id, dto.remarks);

    this.notificationService.notify(
      order.senderId,
      'Delivery completed',
      `Order ${order.referenceCode} has been delivered with proof of delivery.`,
      { orderId: order.id, podId: pod.id, paymentStatus: dto.paymentStatus },
    );

    if (order.recipientId && order.recipientId !== order.senderId) {
      this.notificationService.notify(
        order.recipientId,
        'Delivery completed',
        `Order ${order.referenceCode} has been delivered.`,
        { orderId: order.id, podId: pod.id, paymentStatus: dto.paymentStatus },
      );
    }

    const admin = this.store.listProfiles().find((profile) => profile.role === 'admin');
    if (admin) {
      this.notificationService.notify(
        admin.id,
        'POD submitted',
        `Rider ${actor.fullName} submitted POD for order ${order.referenceCode}.`,
        { orderId: order.id, podId: pod.id },
      );
    }

    return {
      pod,
      order: this.store.getOrder(order.id),
    };
  }
}
