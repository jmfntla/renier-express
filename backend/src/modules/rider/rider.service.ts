import { Injectable, NotFoundException } from '@nestjs/common';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';
import {
  addDaysToDateKey,
  matchesPhilippineDate,
  philippineDateKey,
} from '../../common/utils/philippine-time';

const RATE_PER_DELIVERY_PHP = 50;

@Injectable()
export class RiderService {
  constructor(
    private readonly riderProfiles: RiderProfileRepository,
    private readonly batches: BatchRepository,
    private readonly stops: StopRepository,
    private readonly orders: OrderRepository,
    private readonly profiles: ProfileRepository,
  ) {}

  async adminList() {
    const [riderProfiles, profiles, batches, stops] = await Promise.all([
      this.riderProfiles.list(),
      this.profiles.list(),
      this.batches.list(),
      this.stops.list(),
    ]);

    const today = philippineDateKey();
    const profileById = new Map(
      profiles.map((profile) => [profile.id, profile] as const),
    );

    return riderProfiles
      .map((rider) => {
        const profile = profileById.get(rider.profileId);
        const assignedBatches = batches.filter(
          (batch) => batch.assignedRiderId === rider.id,
        );

        const currentBatch = assignedBatches.find((batch) => {
          const deliveryStops = stops.filter(
            (stop) => stop.batchId === batch.id && stop.type === 'delivery',
          );
          return deliveryStops.some((stop) => !stop.isCompleted);
        });

        const currentBatchStops =
          currentBatch == null
            ? []
            : stops.filter(
                (stop) =>
                  stop.batchId === currentBatch.id && stop.type === 'delivery',
              );
        const remainingStops = currentBatchStops.filter(
          (stop) => !stop.isCompleted,
        ).length;
        const completedToday = stops.filter((stop) => {
          return (
            stop.type === 'delivery' &&
            stop.isCompleted &&
            matchesPhilippineDate(stop.completedAt, today) &&
            assignedBatches.some((batch) => batch.id === stop.batchId)
          );
        }).length;

        const status =
          currentBatch != null
            ? 'on_route'
            : rider.isAvailable
              ? 'available'
              : 'offline';

        return {
          id: rider.id,
          profileId: rider.profileId,
          fullName: profile?.fullName ?? 'Rider',
          email: profile?.email ?? '',
          contactNumber: profile?.contactNumber ?? '',
          coverageZone: rider.coverageZone,
          isAvailable: rider.isAvailable,
          status,
          currentBatchId: currentBatch?.id,
          currentBatchStopCount: currentBatchStops.length,
          remainingStops,
          completedToday,
        };
      })
      .sort((left, right) => {
        const leftRank = this.riderSortRank(left.status);
        const rightRank = this.riderSortRank(right.status);
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }
        return left.fullName.localeCompare(right.fullName);
      });
  }

  private riderSortRank(status: string): number {
    switch (status) {
      case 'on_route':
        return 0;
      case 'available':
        return 1;
      default:
        return 2;
    }
  }

  async getEarnings(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const allBatches = await this.batches.listForRider(rider.id);
    const batchIds = new Set(allBatches.map((b) => b.id));
    const allStops = await this.stops.list();

    const completedDeliveryStops = allStops.filter(
      (s) =>
        s.type === 'delivery' &&
        s.isCompleted &&
        s.batchId != null &&
        batchIds.has(s.batchId),
    );

    const today = philippineDateKey();
    const todayStops = completedDeliveryStops.filter((s) =>
      matchesPhilippineDate(s.completedAt, today),
    );

    const last7Days = Array.from({ length: 7 }, (_, i) =>
      addDaysToDateKey(today, i - 6),
    );

    const history = last7Days.map((date) => {
      const count = completedDeliveryStops.filter((s) =>
        matchesPhilippineDate(s.completedAt, date),
      ).length;
      return {
        date,
        completed: count,
        earnings_php: count * RATE_PER_DELIVERY_PHP,
      };
    });

    return {
      total_completed: completedDeliveryStops.length,
      total_earnings_php: completedDeliveryStops.length * RATE_PER_DELIVERY_PHP,
      today_completed: todayStops.length,
      today_earnings_php: todayStops.length * RATE_PER_DELIVERY_PHP,
      history,
    };
  }

  async getDeliveries(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const batches = await this.batches.listForRider(rider.id);
    const batchIds = new Set(batches.map((batch) => batch.id));
    const batchById = new Map(batches.map((batch) => [batch.id, batch]));
    const orders = await this.orders.list();
    const orderById = new Map(orders.map((order) => [order.id, order]));
    const assignedDeliveryStops = (await this.stops.list()).filter(
      (stop) =>
        stop.type === 'delivery' &&
        stop.batchId != null &&
        batchIds.has(stop.batchId),
    );

    const deliveries = assignedDeliveryStops
      .filter((stop) => stop.isCompleted || stop.completedAt != null)
      .map((stop) => {
        const order = orderById.get(stop.orderId);
        const batch = stop.batchId ? batchById.get(stop.batchId) : undefined;
        return {
          orderId: stop.orderId,
          stopId: stop.id,
          batchId: stop.batchId,
          referenceCode: order?.referenceCode ?? stop.orderId,
          pickupAddress: order?.pickupAddress ?? '',
          dropoffAddress: order?.dropoffAddress ?? stop.address,
          recipientName: order?.recipientName ?? stop.contactName,
          recipientContact: order?.recipientContact ?? stop.contactNumber,
          status: order?.currentStatus ?? 'delivered',
          completedAt: stop.completedAt,
          scheduledDate: stop.scheduledDate,
          earningsPhp: RATE_PER_DELIVERY_PHP,
          hub: batch?.assignedHub,
          paymentStatus: order?.paymentStatus,
        };
      })
      .sort((a, b) => {
        const left = a.completedAt ?? a.scheduledDate;
        const right = b.completedAt ?? b.scheduledDate;
        return right.localeCompare(left);
      });

    const failed = assignedDeliveryStops.filter((stop) => {
      const order = orderById.get(stop.orderId);
      return ['failed_attempt', 'returned_to_sender'].includes(
        order?.currentStatus ?? '',
      );
    }).length;

    return {
      total: assignedDeliveryStops.length,
      completed: deliveries.length,
      failed,
      deliveries,
    };
  }
}
