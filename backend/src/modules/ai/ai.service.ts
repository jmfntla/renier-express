import { Injectable } from '@nestjs/common';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { AppStore } from '../../store/app.store';

@Injectable()
export class AiService {
  constructor(
    private readonly store: AppStore,
    private readonly orders: OrderRepository,
    private readonly trainingData: AiTrainingDataRepository,
  ) {}

  async getCapacity(date: string) {
    const dailyLimit = this.store.getSystemConfig<number>(
      'daily_capacity_limit',
      150,
    );
    const used = await this.orders.countForDeliveryDate(date);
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

  async getStatus() {
    const trainingRows = await this.trainingData.list();
    const trainingDataCount = trainingRows.length;
    const prophetThreshold = 90;
    const xgboostThreshold = 200;
    const daysCollected = new Set(
      trainingRows
        .map((row) => row.bookingDate)
        .filter((date) => date && date.trim().length > 0),
    ).size;
    const prophetEnabled = this.store.getSystemConfig<boolean>(
      'ai_prophet_enabled',
      false,
    );
    const xgboostEnabled = this.store.getSystemConfig<boolean>(
      'ai_xgboost_enabled',
      false,
    );
    const lastRetrain = this.store.getSystemConfig<string | null>(
      'ai_last_retrain_date',
      null,
    );
    const prophetMape = this.store.getSystemConfig<number | null>(
      'ai_prophet_mape',
      null,
    );
    const xgboostMae = this.store.getSystemConfig<number | null>(
      'ai_xgboost_mae',
      null,
    );
    const xgboostWithin30 = this.store.getSystemConfig<number | null>(
      'ai_xgboost_within_30min_pct',
      null,
    );
    const progressPercentage = Math.min(
      100,
      Math.round((daysCollected / prophetThreshold) * 100),
    );

    return {
      prophet: {
        enabled: prophetEnabled,
        phase: prophetEnabled ? 'active' : 'cold_start',
        days_collected: daysCollected,
        threshold_days: prophetThreshold,
        last_retrain: lastRetrain,
        mape: prophetMape,
      },
      xgboost: {
        enabled: xgboostEnabled,
        phase: xgboostEnabled ? 'active' : 'cold_start',
        deliveries_collected: trainingDataCount,
        threshold_deliveries: xgboostThreshold,
        last_retrain: lastRetrain,
        mae: xgboostMae,
        within_30min_pct: xgboostWithin30,
      },
      phase: 1,
      prophetEnabled,
      xgboostEnabled,
      trainingDataCount,
      prophetThreshold,
      xgboostThreshold,
      remainingForProphet: Math.max(prophetThreshold - daysCollected, 0),
      remainingForXgboost: Math.max(xgboostThreshold - trainingDataCount, 0),
      progressPercentage,
      forecastStatus:
        prophetEnabled
          ? 'active'
          : daysCollected >= prophetThreshold
            ? 'ready_for_prophet'
            : 'collecting_data',
    };
  }

  async getForecast() {
    const status = await this.getStatus();
    if (!status.prophet.enabled) {
      return {
        available: false,
        days_collected: status.prophet.days_collected,
        threshold: status.prophet.threshold_days,
      };
    }

    return {
      available: false,
      message: 'Prophet model prediction is not implemented yet.',
      days_collected: status.prophet.days_collected,
      threshold: status.prophet.threshold_days,
    };
  }
}
