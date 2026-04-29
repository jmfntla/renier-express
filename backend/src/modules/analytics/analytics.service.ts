import { Injectable } from '@nestjs/common';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';

@Injectable()
export class AnalyticsService {
  constructor(
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly trainingData: AiTrainingDataRepository,
  ) {}

  async dashboard() {
    const [orders, stops, batches, allRiders, allProfiles, trainingDataCount] =
      await Promise.all([
        this.orders.list(),
        this.stops.list(),
        this.batches.list(),
        this.riderProfiles.list(),
        this.profiles.list(),
        this.trainingData.count(),
      ]);
    const today = new Date().toISOString().slice(0, 10);
    const weeklyDates = Array.from({ length: 7 }, (_, index) => {
      const date = new Date();
      date.setDate(date.getDate() - (6 - index));
      return date.toISOString().slice(0, 10);
    });

    const deliveryStopByOrderId = new Map(
      stops
        .filter((stop) => stop.type === 'delivery')
        .map((stop) => [stop.orderId, stop] as const),
    );
    const batchById = new Map(batches.map((batch) => [batch.id, batch] as const));
    const riderById = new Map(allRiders.map((rider) => [rider.id, rider] as const));
    const profileById = new Map(
      allProfiles.map((profile) => [profile.id, profile] as const),
    );

    const leaderboard = new Map<
      string,
      { riderProfileId: string; riderName: string; completedDeliveries: number }
    >();

    for (const order of orders.filter((item) => item.currentStatus === 'delivered')) {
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

    const completedOrders = orders.filter((order) => order.currentStatus === 'delivered').length;
    const inTransitOrders = orders.filter((order) =>
      ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
    ).length;
    const failedOrders = orders.filter(
      (order) => order.currentStatus === 'failed_attempt',
    ).length;

    return {
      totalOrders: orders.length,
      completedOrders,
      inTransitOrders,
      failedOrders,
      trainingDataCount,
      todaysSummary: {
        date: today,
        ordersToday: orders.filter((order) => order.preferredDeliveryDate === today).length,
        completedToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today && order.currentStatus === 'delivered',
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
        orders.length === 0 ? 0 : Math.round((completedOrders / orders.length) * 100),
      weeklyVolume: weeklyDates.map((date) => ({
        date,
        orderCount: orders.filter((order) => order.preferredDeliveryDate === date).length,
      })),
      riderLeaderboard: [...leaderboard.values()].sort(
        (left, right) => right.completedDeliveries - left.completedDeliveries,
      ),
    };
  }
}
