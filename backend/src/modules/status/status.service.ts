import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { OrderStatus, Profile } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { UpdateStatusDto } from './dto/update-status.dto';

@Injectable()
export class StatusService {
  constructor(
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly profiles: ProfileRepository,
    private readonly notificationService: NotificationService,
  ) {}

  private getStatusMessage(status: OrderStatus, referenceCode: string) {
    const labels: Record<OrderStatus, { title: string; body: string }> = {
      order_placed: {
        title: 'Order placed',
        body: `Order ${referenceCode} has been placed.`,
      },
      confirmed: {
        title: 'Booking confirmed',
        body: `Order ${referenceCode} has been confirmed.`,
      },
      batched: {
        title: 'Order batched',
        body: `Order ${referenceCode} has been grouped into a delivery batch.`,
      },
      assigned: {
        title: 'Rider assigned',
        body: `Order ${referenceCode} has been assigned to a rider.`,
      },
      picked_up: {
        title: 'Pickup completed',
        body: `Order ${referenceCode} has been picked up.`,
      },
      in_transit: {
        title: 'Order in transit',
        body: `Order ${referenceCode} is currently in transit.`,
      },
      arrived_at_hub: {
        title: 'Arrived at hub',
        body: `Order ${referenceCode} has arrived at the sorting hub.`,
      },
      out_for_delivery: {
        title: 'Out for delivery',
        body: `Order ${referenceCode} is out for delivery.`,
      },
      delivered: {
        title: 'Delivered',
        body: `Order ${referenceCode} has been delivered.`,
      },
      failed_attempt: {
        title: 'Delivery attempt failed',
        body: `Order ${referenceCode} had a failed delivery attempt.`,
      },
      rescheduled: {
        title: 'Delivery rescheduled',
        body: `Order ${referenceCode} has been rescheduled for another attempt.`,
      },
      returned_to_sender: {
        title: 'Returning to sender',
        body: `Order ${referenceCode} is being returned to the sender.`,
      },
      cancelled: {
        title: 'Order cancelled',
        body: `Order ${referenceCode} has been cancelled.`,
      },
    };

    return labels[status];
  }

  private ensureTransitionAllowed(
    currentStatus: OrderStatus,
    toStatus: OrderStatus,
  ): void {
    const allowed = STATUS_TRANSITIONS[currentStatus] ?? [];
    if (!allowed.includes(toStatus)) {
      throw new BadRequestException(
        `Transition ${currentStatus} -> ${toStatus} is not allowed`,
      );
    }
  }

  private async applyUpdate(
    order: import('../../store/types').Order,
    actor: Profile,
    dto: UpdateStatusDto,
  ): Promise<import('../../store/types').Order> {
    this.ensureTransitionAllowed(order.currentStatus, dto.toStatus);
    if (dto.toStatus === 'failed_attempt') {
      order.failedAttemptCount += 1;
    }

    if (dto.toStatus === 'rescheduled') {
      const deliveryStop = (await this.stops.listForOrder(order.id)).find(
        (stop) => stop.type === 'delivery',
      );
      if (deliveryStop) {
        const nextDate = new Date(deliveryStop.scheduledDate);
        nextDate.setDate(nextDate.getDate() + 1);
        await this.stops.update(deliveryStop.id, {
          scheduledDate: nextDate.toISOString().slice(0, 10),
          isPriority: true,
          batchId: null,
          routeSequenceIndex: null,
        });
      }
    }

    const updatedOrder = await this.orders.update(order.id, {
      currentStatus: dto.toStatus,
      failedAttemptCount: order.failedAttemptCount,
    });
    await this.history.create({
      orderId: order.id,
      fromStatus: order.currentStatus,
      toStatus: dto.toStatus,
      changedBy: actor.id,
      remarks: dto.remarks,
    });

    const message = this.getStatusMessage(
      updatedOrder.currentStatus,
      updatedOrder.referenceCode,
    );
    this.notificationService.notify(
      updatedOrder.senderId,
      message.title,
      message.body,
      { orderId: updatedOrder.id, status: updatedOrder.currentStatus },
    );

    if (
      ['failed_attempt', 'rescheduled', 'returned_to_sender'].includes(
        updatedOrder.currentStatus,
      )
    ) {
      const admin = (await this.profiles.list()).find(
        (profile) => profile.role === 'admin' && profile.id !== actor.id,
      );
      if (admin) {
        this.notificationService.notify(
          admin.id,
          message.title,
          `${message.body} Updated by ${actor.fullName}.`,
          { orderId: updatedOrder.id, status: updatedOrder.currentStatus },
          true,
        );
      }
    }

    // Auto-chain: picked_up automatically advances to in_transit
    if (updatedOrder.currentStatus === 'picked_up') {
      return this.applyUpdate(updatedOrder, actor, {
        toStatus: 'in_transit' as OrderStatus,
        remarks: 'Auto-advanced from picked up',
      });
    }

    return updatedOrder;
  }

  private async updateBatchOutForDelivery(
    order: import('../../store/types').Order,
    actor: Profile,
    dto: UpdateStatusDto,
  ): Promise<import('../../store/types').Order> {
    const deliveryStop = (await this.stops.listForOrder(order.id)).find(
      (stop) => stop.type === 'delivery',
    );
    const batchId = deliveryStop?.batchId;

    if (!batchId) {
      return this.applyUpdate(order, actor, dto);
    }

    const deliveryStops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batchId && stop.type === 'delivery',
    );
    const touchedOrderIds = [...new Set(deliveryStops.map((stop) => stop.orderId))];
    const updates = new Map<string, import('../../store/types').Order>();

    for (const touchedOrderId of touchedOrderIds) {
      const candidateOrder = await this.orders.getById(touchedOrderId);
      if (!candidateOrder) {
        continue;
      }

      const candidateAllowed = STATUS_TRANSITIONS[candidateOrder.currentStatus] ?? [];
      if (!candidateAllowed.includes(dto.toStatus)) {
        continue;
      }

      const updated = await this.applyUpdate(candidateOrder, actor, dto);
      updates.set(updated.id, updated);
    }

    return updates.get(order.id) ?? order;
  }

  async update(
    orderId: string,
    actor: Profile,
    dto: UpdateStatusDto,
  ): Promise<import('../../store/types').Order> {
    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    if (dto.toStatus === 'out_for_delivery') {
      return this.updateBatchOutForDelivery(order, actor, dto);
    }

    return this.applyUpdate(order, actor, dto);
  }
}
