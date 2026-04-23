import { Injectable } from '@nestjs/common';
import { AppStore } from '../../store/app.store';

@Injectable()
export class AiService {
  constructor(private readonly store: AppStore) {}

  getCapacity(date: string) {
    const dailyLimit = this.store.getSystemConfig<number>('daily_capacity_limit', 150);
    const used = this.store.countOrdersForDeliveryDate(date);
    return {
      date,
      remainingCapacity: Math.max(dailyLimit - used, 0),
      totalCapacity: dailyLimit,
      usedCapacity: used,
      source: 'rule_based',
    };
  }

  getEta(orderId: string) {
    return {
      orderId,
      estimatedMinutes: this.store.getSystemConfig<number>(
        'default_delivery_window_minutes',
        60,
      ),
      source: 'rule_based',
      confidence: null,
    };
  }

  getStatus() {
    return {
      phase: 1,
      prophetEnabled: false,
      xgboostEnabled: false,
      trainingDataCount: this.store.listAiTrainingData().length,
      prophetThreshold: 365,
      xgboostThreshold: 500,
    };
  }
}
