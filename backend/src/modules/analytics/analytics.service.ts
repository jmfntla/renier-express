import { Injectable } from '@nestjs/common';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';

@Injectable()
export class AnalyticsService {
  constructor(
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly trainingData: AiTrainingDataRepository,
    private readonly history: OrderStatusHistoryRepository,
  ) {}

  async dashboard() {
    const [
      orders,
      stops,
      batches,
      allRiders,
      allProfiles,
      trainingDataCount,
      historyByOrder,
    ] = await Promise.all([
      this.orders.list(),
      this.stops.list(),
      this.batches.list(),
      this.riderProfiles.list(),
      this.profiles.list(),
      this.trainingData.count(),
      this.orders.list().then(async (items) =>
        Promise.all(
          items.map(async (order) => ({
            order,
            history: await this.history.listForOrder(order.id),
          })),
        ),
      ),
    ]);
    const today = philippineDateKey();
    const sevenDaysAgoKey = addDaysToDateKey(today, -6);
    const weeklyDates = Array.from({ length: 7 }, (_, index) =>
      addDaysToDateKey(today, index - 6),
    );

    const deliveryStopByOrderId = new Map(
      stops
        .filter((stop) => stop.type === 'delivery')
        .map((stop) => [stop.orderId, stop] as const),
    );
    const batchById = new Map(
      batches.map((batch) => [batch.id, batch] as const),
    );
    const riderById = new Map(
      allRiders.map((rider) => [rider.id, rider] as const),
    );
    const profileById = new Map(
      allProfiles.map((profile) => [profile.id, profile] as const),
    );
    const stopCountByBatchId = new Map<string, number>();
    for (const stop of stops) {
      if (stop.batchId) {
        stopCountByBatchId.set(
          stop.batchId,
          (stopCountByBatchId.get(stop.batchId) ?? 0) + 1,
        );
      }
    }

    const leaderboard = new Map<
      string,
      { riderProfileId: string; riderName: string; completedDeliveries: number }
    >();

    for (const order of orders.filter(
      (item) => item.currentStatus === 'delivered',
    )) {
      const deliveryStop = deliveryStopByOrderId.get(order.id);
      if (!deliveryStop?.batchId) {
        continue;
      }

      const batch = batchById.get(deliveryStop.batchId);
      if (!batch?.assignedRiderId) {
        continue;
      }

      const riderProfile = riderById.get(batch.assignedRiderId);
      const riderUser = riderProfile
        ? profileById.get(riderProfile.profileId)
        : undefined;
      if (!riderProfile || !riderUser) {
        continue;
      }

      const current = leaderboard.get(riderProfile.id) ?? {
        riderProfileId: riderProfile.id,
        riderName: riderUser.fullName,
        completedDeliveries: 0,
      };
      current.completedDeliveries += 1;
      leaderboard.set(riderProfile.id, current);
    }

    const todaysDeliveryOrders = orders.filter(
      (order) => order.preferredDeliveryDate === today,
    );
    const todaysBatches = batches.filter((batch) => batch.batchDate === today);
    const activeBatches = todaysBatches.filter((batch) => {
      const batchStops = stops.filter((stop) => stop.batchId === batch.id);
      return (
        batchStops.length > 0 && batchStops.some((stop) => !stop.isCompleted)
      );
    }).length;
    const pendingBookings = orders.filter((order) => {
      if (order.preferredDeliveryDate < today) {
        return false;
      }
      const deliveryStop = deliveryStopByOrderId.get(order.id);
      if (!deliveryStop?.batchId) {
        return order.currentStatus === 'confirmed';
      }

      const batch = batchById.get(deliveryStop.batchId);
      return (
        batch != null &&
        !batch.isConfirmed &&
        ['confirmed', 'batched'].includes(order.currentStatus)
      );
    }).length;
    const recentActivity = historyByOrder
      .flatMap(({ order, history }) =>
        history.map((entry) => ({
          id: entry.id,
          orderId: order.id,
          referenceCode: order.referenceCode,
          fromStatus: entry.fromStatus,
          toStatus: entry.toStatus,
          remarks: entry.remarks,
          createdAt: entry.createdAt,
        })),
      )
      .sort((left, right) => right.createdAt.localeCompare(left.createdAt))
      .slice(0, 10);
    const recentBatches = batches.filter(
      (batch) => batch.batchDate >= sevenDaysAgoKey,
    );
    const averageStopsPerBatch =
      recentBatches.length === 0
        ? 0
        : Math.round(
            (recentBatches.reduce(
              (sum, batch) =>
                sum + (stopCountByBatchId.get(batch.id) ?? batch.stopCount),
              0,
            ) /
              recentBatches.length) *
              10,
          ) / 10;
    const riderActivity = [...leaderboard.values()].map((item) => ({
      riderProfileId: item.riderProfileId,
      riderName: item.riderName,
      completedDeliveries: stops.filter((stop) => {
        if (
          stop.type !== 'delivery' ||
          !stop.isCompleted ||
          !stop.completedAt ||
          stop.completedAt.slice(0, 10) < sevenDaysAgoKey ||
          !stop.batchId
        ) {
          return false;
        }
        return (
          batchById.get(stop.batchId)?.assignedRiderId === item.riderProfileId
        );
      }).length,
    }));

    const completedOrders = orders.filter(
      (order) => order.currentStatus === 'delivered',
    ).length;
    const inTransitOrders = orders.filter((order) =>
      ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
    ).length;
    const failedOrders = orders.filter(
      (order) => order.currentStatus === 'failed_attempt',
    ).length;

    return {
      totalDeliveriesToday: todaysDeliveryOrders.length,
      activeBatches,
      availableRiders: allRiders.filter((rider) => rider.isAvailable).length,
      pendingBookings,
      recentActivity,
      batchEfficiency: {
        averageStopsPerBatch,
        batchCount: recentBatches.length,
      },
      riderActivity,
      totalOrders: orders.length,
      completedOrders,
      inTransitOrders,
      failedOrders,
      trainingDataCount,
      todaysSummary: {
        date: today,
        ordersToday: orders.filter(
          (order) => order.preferredDeliveryDate === today,
        ).length,
        completedToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            order.currentStatus === 'delivered',
        ).length,
        inTransitToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
        ).length,
        failedToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            order.currentStatus === 'failed_attempt',
        ).length,
      },
      completionRatePercent:
        orders.length === 0
          ? 0
          : Math.round((completedOrders / orders.length) * 100),
      weeklyVolume: weeklyDates.map((date) => ({
        date,
        orderCount: orders.filter(
          (order) => order.preferredDeliveryDate === date,
        ).length,
      })),
      riderLeaderboard: [...leaderboard.values()].sort(
        (left, right) => right.completedDeliveries - left.completedDeliveries,
      ),
    };
  }
}
