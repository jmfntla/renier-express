import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { UpdateStatusDto } from './dto/update-status.dto';

@Injectable()
export class StatusService {
  constructor(private readonly store: AppStore) {}

  update(orderId: string, actor: Profile, dto: UpdateStatusDto) {
    const order = this.store.getOrder(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    const allowed = STATUS_TRANSITIONS[order.currentStatus] ?? [];
    if (!allowed.includes(dto.toStatus)) {
      throw new BadRequestException(
        `Transition ${order.currentStatus} -> ${dto.toStatus} is not allowed`,
      );
    }

    if (dto.toStatus === 'failed_attempt') {
      order.failedAttemptCount += 1;
    }

    if (dto.toStatus === 'rescheduled') {
      order.currentStatus = 'failed_attempt';
      this.store.saveOrder(order);
      const deliveryStop = this.store
        .listStops()
        .find((stop) => stop.orderId === order.id && stop.type === 'delivery');
      if (deliveryStop) {
        const nextDate = new Date(deliveryStop.scheduledDate);
        nextDate.setDate(nextDate.getDate() + 1);
        deliveryStop.scheduledDate = nextDate.toISOString().slice(0, 10);
        deliveryStop.isPriority = true;
        deliveryStop.batchId = undefined;
        deliveryStop.routeSequenceIndex = undefined;
        this.store.saveStop(deliveryStop);
      }
    }

    const updatedOrder = this.store.transitionOrder(order.id, dto.toStatus, actor.id, dto.remarks);
    if (!updatedOrder) {
      throw new NotFoundException('Order not found');
    }
    return updatedOrder;
  }
}
