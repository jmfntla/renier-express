import { Injectable, Logger } from '@nestjs/common';
import { execFileSync } from 'child_process';
import { join } from 'path';
import { tmpdir } from 'os';
import { writeFileSync, unlinkSync } from 'fs';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { AppStore } from '../../store/app.store';
import {
  philippineDayOfWeek,
  philippineHourOfDay,
} from '../../common/utils/philippine-time';

@Injectable()
export class AiService {
  private readonly logger = new Logger(AiService.name);

  constructor(
    private readonly store: AppStore,
    private readonly orders: OrderRepository,
    private readonly trainingData: AiTrainingDataRepository,
  ) {}

  private get pythonCommand() {
    return process.platform === 'win32' ? 'python' : 'python3';
  }

  private runPython(script: string, args: string[]): string {
    const scriptPath = join(process.cwd(), 'python', script);
    return execFileSync(this.pythonCommand, [scriptPath, ...args], {
      encoding: 'utf8',
      timeout: 120_000,
    });
  }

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

  updateDailyCapacity(limit: number) {
    this.store.setSystemConfig('daily_capacity_limit', limit);
    return { daily_capacity_limit: limit };
  }

  async getEta(orderId: string) {
    const xgboostEnabled = this.store.getSystemConfig<boolean>(
      'ai_xgboost_enabled',
      false,
    );
    const defaultMinutes = this.store.getSystemConfig<number>(
      'default_delivery_window_minutes',
      60,
    );

    if (!xgboostEnabled) {
      return {
        orderId,
        estimatedMinutes: defaultMinutes,
        source: 'rule_based',
        confidence: null,
      };
    }

    try {
      const order = await this.orders.getById(orderId);
      if (!order) {
        return {
          orderId,
          estimatedMinutes: defaultMinutes,
          source: 'rule_based',
          confidence: null,
        };
      }

      const features = {
        distanceKm: 0,
        dayOfWeek: philippineDayOfWeek(),
        hourOfDay: philippineHourOfDay(),
        areaCluster: 0,
        batchSize: 1,
        stopSequencePosition: 0,
      };

      const inputPath = join(tmpdir(), `renier-eta-${Date.now()}.json`);
      writeFileSync(inputPath, JSON.stringify(features));

      try {
        const raw = this.runPython('estimate.py', [
          '--mode',
          'predict',
          '--input',
          inputPath,
        ]);
        const result = JSON.parse(raw);
        if (result.success) {
          return {
            orderId,
            estimatedMinutes: result.estimated_minutes,
            source: 'xgboost',
            confidence: 'model',
          };
        }
      } finally {
        try {
          unlinkSync(inputPath);
        } catch {
          /* ignore */
        }
      }
    } catch (error) {
      this.logger.warn(`XGBoost ETA failed, falling back: ${error}`);
    }

    return {
      orderId,
      estimatedMinutes: defaultMinutes,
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
      forecastStatus: prophetEnabled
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

    try {
      const raw = this.runPython('forecast.py', ['--mode', 'predict']);
      const result = JSON.parse(raw);
      if (result.success) {
        return {
          available: true,
          forecast: result.forecast,
          days_collected: status.prophet.days_collected,
          threshold: status.prophet.threshold_days,
        };
      }
    } catch (error) {
      this.logger.warn(`Prophet forecast failed: ${error}`);
    }

    return {
      available: false,
      days_collected: status.prophet.days_collected,
      threshold: status.prophet.threshold_days,
    };
  }

  async retrain(target: 'all' | 'prophet' | 'xgboost') {
    const trainingRows = await this.trainingData.list();
    const inputPath = join(tmpdir(), `renier-training-${Date.now()}.json`);
    writeFileSync(inputPath, JSON.stringify(trainingRows));

    const result: Record<string, unknown> = {};

    try {
      if (target === 'all' || target === 'prophet') {
        try {
          const raw = this.runPython('forecast.py', [
            '--mode',
            'train',
            '--input',
            inputPath,
          ]);
          const prophetResult = JSON.parse(raw);
          result.prophet = prophetResult;
          if (prophetResult.success) {
            this.store.setSystemConfig('ai_prophet_enabled', true);
            this.store.setSystemConfig('ai_prophet_mape', prophetResult.mape);
            this.store.setSystemConfig(
              'ai_last_retrain_date',
              new Date().toISOString(),
            );
          }
        } catch (error) {
          this.logger.error(`Prophet training failed: ${error}`);
          result.prophet = {
            success: false,
            error: `${error}`,
          };
        }
      }

      if (target === 'all' || target === 'xgboost') {
        try {
          const raw = this.runPython('estimate.py', [
            '--mode',
            'train',
            '--input',
            inputPath,
          ]);
          const xgboostResult = JSON.parse(raw);
          result.xgboost = xgboostResult;
          if (xgboostResult.success) {
            this.store.setSystemConfig('ai_xgboost_enabled', true);
            this.store.setSystemConfig('ai_xgboost_mae', xgboostResult.mae);
            this.store.setSystemConfig(
              'ai_xgboost_within_30min_pct',
              xgboostResult.within_30min_pct,
            );
            this.store.setSystemConfig(
              'ai_last_retrain_date',
              new Date().toISOString(),
            );
          }
        } catch (error) {
          this.logger.error(`XGBoost training failed: ${error}`);
          result.xgboost = {
            success: false,
            error: `${error}`,
          };
        }
      }
    } finally {
      try {
        unlinkSync(inputPath);
      } catch {
        /* ignore */
      }
    }

    return result;
  }
}
