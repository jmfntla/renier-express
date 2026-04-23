import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { CreatePodDto } from './dto/create-pod.dto';

@Injectable()
export class PodService {
  constructor(private readonly store: AppStore) {}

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

    const pod = this.store.createProofOfDelivery({
      orderId,
      stopId: dto.stopId,
      riderId: rider.id,
      photoUrl: dto.photoUrl,
      signatureUrl: dto.signatureUrl,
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

    return {
      pod,
      order: this.store.getOrder(order.id),
    };
  }
}
