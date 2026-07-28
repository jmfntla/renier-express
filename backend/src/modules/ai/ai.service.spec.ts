import { BadRequestException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import {
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { AiService } from './ai.service';

describe('AiService', () => {
  let store: AppStore;
  let service: AiService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        AppStore,
        inMemoryAiTrainingDataRepositoryProvider,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryStopRepositoryProvider,
        AiService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(AiService);
  });

  function seedFreshForecast(date: string, upper: number, predicted: number) {
    store.setSystemConfig('ai_demand_forecast', {
      generatedAt: new Date().toISOString(),
      days: [{ date, predicted_bookings: predicted, lower: 1, upper }],
    });
  }

  it('uses the static capacity limit while Prophet is cold-starting', async () => {
    store.setSystemConfig('daily_capacity_limit', 40);

    const capacity = await service.getCapacity('2026-08-01');

    expect(capacity.totalCapacity).toBe(40);
    expect(capacity.source).toBe('rule_based');
  });

  it('derives the capacity threshold from the persisted forecast when Prophet is active', async () => {
    store.setSystemConfig('daily_capacity_limit', 150);
    store.setSystemConfig('ai_prophet_enabled', true);
    seedFreshForecast('2026-08-01', 20, 17);

    const capacity = await service.getCapacity('2026-08-01');

    // ceil(20 * 1.2) = 24, below the static ceiling of 150.
    expect(capacity.totalCapacity).toBe(24);
    expect(capacity.source).toBe('prophet');
    expect(capacity.forecastedDemand).toBe(17);
  });

  it('never exceeds the static fleet limit even for high forecasts', async () => {
    store.setSystemConfig('daily_capacity_limit', 30);
    store.setSystemConfig('ai_prophet_enabled', true);
    seedFreshForecast('2026-08-02', 500, 480);

    const capacity = await service.getCapacity('2026-08-02');

    expect(capacity.totalCapacity).toBe(30);
    expect(capacity.source).toBe('prophet');
  });

  it('falls back to the static limit for dates outside the forecast window', async () => {
    store.setSystemConfig('daily_capacity_limit', 60);
    store.setSystemConfig('ai_prophet_enabled', true);
    seedFreshForecast('2026-08-01', 20, 17);

    const capacity = await service.getCapacity('2026-09-15');

    expect(capacity.totalCapacity).toBe(60);
    expect(capacity.source).toBe('rule_based');
  });

  it('imports historical training rows in bulk', async () => {
    const result = await service.importTrainingRows([
      {
        bookingDate: '2026-05-01',
        bookingCountForDate: 12,
      },
      {
        bookingDate: '2026-05-02',
        bookingCountForDate: 18,
        distanceKm: 9.4,
        actualDeliveryDurationMinutes: 42,
      },
    ]);

    expect(result.imported).toBe(2);
    expect(result.trainingDataCount).toBeGreaterThanOrEqual(2);
  });

  it('rejects an empty import payload', async () => {
    await expect(service.importTrainingRows([])).rejects.toThrow(
      BadRequestException,
    );
  });

  it('returns the rule-based ETA while XGBoost is cold-starting', async () => {
    store.setSystemConfig('default_delivery_window_minutes', 45);

    const eta = await service.getEta('missing-order');

    expect(eta.estimatedMinutes).toBe(45);
    expect(eta.source).toBe('rule_based');
  });
});
