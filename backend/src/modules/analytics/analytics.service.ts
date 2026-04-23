import { Injectable } from '@nestjs/common';
import { AppStore } from '../../store/app.store';

@Injectable()
export class AnalyticsService {
  constructor(private readonly store: AppStore) {}

  dashboard() {
    const orders = this.store.listOrders();
    return {
      totalOrders: orders.length,
      completedOrders: orders.filter((order) => order.currentStatus === 'delivered').length,
      inTransitOrders: orders.filter((order) =>
        ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
      ).length,
      failedOrders: orders.filter((order) => order.currentStatus === 'failed_attempt').length,
      trainingDataCount: this.store.listAiTrainingData().length,
    };
  }
}
