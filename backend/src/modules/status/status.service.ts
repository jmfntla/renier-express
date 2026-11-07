import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  isPostPickupStatus,
  STATUS_TRANSITIONS,
} from '../../common/constants/status-transitions';
import { ClockService } from '../../common/clock/clock.service';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';
import { OrderStatus, Profile } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { AiService } from '../ai/ai.service';
import { SettingsService } from '../settings/settings.service';
import { UpdateStatusDto } from './dto/update-status.dto';

/**
 * Fallback only. The live value comes from `SettingsService`, which reads the
 * `max_failed_attempts` config key — that key existed but had no readers, so
 * changing it in the admin settings did nothing.
 */
export const MAX_FAILED_ATTEMPTS = 3;

@Injectable()
export class StatusService {
  constructor(
    private readonly clock: ClockService,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly profiles: ProfileRepository,
    private readonly batches: BatchRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly pickupProofs: ProofOfPickupRepository,
    private readonly notificationService: NotificationService,
    private readonly ai: AiService,
    private readonly settingsService: SettingsService,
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
      out_for_pickup: {
        title: 'Rider heading to pickup',
        body: `Your rider is on the way to pick up order ${referenceCode}. Please have it ready.`,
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
        `This delivery can’t move from "${currentStatus}" to "${toStatus}".`,
      );
    }
  }

  private async completePickupStop(
    orderId: string,
    remarks?: string,
  ): Promise<void> {
    const pickupStop = (await this.stops.listForOrder(orderId)).find(
      (stop) => stop.type === 'pickup',
    );
    if (!pickupStop || pickupStop.isCompleted) {
      return;
    }

    await this.stops.update(pickupStop.id, {
      isCompleted: true,
      completedAt: this.clock.now().toISOString(),
      // A note the rider already left on this stop outranks anything the
      // closing transition has to say about it.
      riderRemarks: pickupStop.riderRemarks?.trim()
        ? pickupStop.riderRemarks
        : remarks,
    });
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

    if (dto.toStatus === 'picked_up') {
      const pickupProof = await this.pickupProofs.getForOrder(order.id);
      if (!pickupProof) {
        throw new BadRequestException(
          'Submit proof of pickup before marking this stop as picked up',
        );
      }
    }

    // The pickup leg is over the moment the order reaches any post-pickup
    // status, not only when the rider walks the `picked_up`/`arrived_at_hub`
    // path. `assigned -> out_for_delivery` skips that path entirely, and an
    // order that took it left its pickup stop open forever: batch counters
    // kept it in "remaining", and the rider's stop screen offered no action
    // for it, because there is none for a pickup whose order has moved on.
    // That was the dead end in F40.
    if (isPostPickupStatus(dto.toStatus)) {
      await this.completePickupStop(
        order.id,
        // Remarks belong to the stop the rider was actually working on. Only
        // the two statuses that *are* the pickup step carry them across; a
        // leg closed by inference is annotated as such instead.
        dto.toStatus === 'picked_up' || dto.toStatus === 'arrived_at_hub'
          ? dto.remarks
          : `Closed automatically: the order advanced to ${dto.toStatus} without a separate pickup step.`,
      );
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
        (profile) =>
          profile.role === 'admin' &&
          profile.id !== actor.id &&
          profile.isActive &&
          profile.registrationStatus === 'approved' &&
          !profile.deletedAt,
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

    // Compute and cache the delivery ETA once, at dispatch. Fire-and-forget so
    // the status update stays fast; the member/rider screens read the stored
    // value. Dispatch-time features (hour, batch, stop sequence) also match the
    // XGBoost training distribution better than a wall-clock request time.
    if (updatedOrder.currentStatus === 'out_for_delivery') {
      void this.ai.computeAndStoreEta(updatedOrder.id);
    }

    // Auto-chain: picked_up automatically advances to in_transit
    if (updatedOrder.currentStatus === 'picked_up') {
      return this.applyUpdate(updatedOrder, actor, {
        toStatus: 'in_transit',
        remarks: 'Auto-advanced from picked up',
      });
    }

    // Auto-chain: after 3 failed delivery attempts the parcel is returned
    // to the sender (client operational protocol).
    const maxFailedAttempts = this.settingsService.getMaxFailedAttempts();
    if (
      updatedOrder.currentStatus === 'failed_attempt' &&
      updatedOrder.failedAttemptCount >= maxFailedAttempts
    ) {
      return this.applyUpdate(updatedOrder, actor, {
        toStatus: 'returned_to_sender',
        remarks: `Automatically returned to sender after ${maxFailedAttempts} failed delivery attempts`,
      });
    }

    return updatedOrder;
  }

  async markBatchArrivedAtHub(batchId: string, actor: Profile) {
    const rider = await this.riderProfiles.getByProfileId(actor.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const batch = await this.batches.getById(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    if (batch.assignedRiderId !== rider.id) {
      throw new ForbiddenException('This batch is not assigned to you');
    }

    const pickedUpStops = (await this.stops.list()).filter(
      (stop) =>
        stop.batchId === batch.id && stop.type === 'pickup' && stop.isCompleted,
    );
    const orderIds = [...new Set(pickedUpStops.map((stop) => stop.orderId))];
    const updatedOrders: import('../../store/types').Order[] = [];

    for (const orderId of orderIds) {
      const order = await this.orders.getById(orderId);
      if (!order) {
        continue;
      }

      const allowed = STATUS_TRANSITIONS[order.currentStatus] ?? [];
      if (!allowed.includes('arrived_at_hub')) {
        continue;
      }

      const updated = await this.applyUpdate(order, actor, {
        toStatus: 'arrived_at_hub',
        remarks: 'Bulk marked arrived at hub',
      });
      updatedOrders.push(updated);
    }

    if (updatedOrders.length === 0) {
      throw new BadRequestException(
        'No picked-up orders are ready to be marked arrived at hub',
      );
    }

    return {
      batchId: batch.id,
      updatedCount: updatedOrders.length,
      orderIds: updatedOrders.map((order) => order.id),
    };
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

    return this.applyUpdate(order, actor, dto);
  }
}
