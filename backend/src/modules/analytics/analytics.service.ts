import { Injectable } from '@nestjs/common';
import { AppStore } from '../../store/app.store';

@Injectable()
export class AnalyticsService {
  constructor(private readonly store: AppStore) {}

  dashboard() {
    const orders = this.store.listOrders();
    const stops = this.store.listStops();
    const batches = this.store.listBatches();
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

      const riderProfile = this.store.getRiderProfile(batch.assignedRiderId);
      const riderUser = riderProfile
        ? this.store.getProfile(riderProfile.profileId)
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
      trainingDataCount: this.store.listAiTrainingData().length,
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
