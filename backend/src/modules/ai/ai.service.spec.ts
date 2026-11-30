import { BadRequestException } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import {
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { AiService } from './ai.service';
import { ModelStorageService } from './model-storage.service';
import { OrderStatus } from '../../store/types';

/**
 * Stands in for the real service so a model's availability is a fact of the
 * test, not of whatever happens to be in `python/models/` on the machine
 * running it. A model on disk now enables predictions, so the genuine
 * service would make these tests pass or fail depending on the developer's
 * last retrain.
 */
class FakeModelStorage {
  available = new Set<string>();
  hasLocalModel(file: string): boolean {
    return this.available.has(file);
  }
  persist(): Promise<void> {
    return Promise.resolve();
  }
  restoreAll(): Promise<void> {
    return Promise.resolve();
  }
}

describe('AiService', () => {
  let store: AppStore;
  let service: AiService;
  let models: FakeModelStorage;

  beforeEach(async () => {
    models = new FakeModelStorage();
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryAiTrainingDataRepositoryProvider,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryStopRepositoryProvider,
        AiService,
        { provide: ModelStorageService, useValue: models },
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(AiService);
  });

  let orderSeq = 0;

  /** An order at `status`, with the coordinates extractEtaFeatures reads. */
  function seedOrder(status: OrderStatus) {
    orderSeq += 1;
    return store.createOrder({
      referenceCode: `RE-20260911-${String(orderSeq).padStart(4, '0')}`,
      senderId: 'sender-1',
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-09-11',
      preferredDeliveryDate: '2026-09-12',
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: status,
      failedAttemptCount: 0,
    });
  }

  function seedFreshForecast(date: string, upper: number, predicted: number) {
    store.setSystemConfig('ai_demand_forecast', {
      generatedAt: new Date().toISOString(),
      days: [{ date, predicted_bookings: predicted, lower: 1, upper }],
    });
  }

  it('uses the static capacity limit when the Prophet model is unavailable', async () => {
    store.setSystemConfig('daily_capacity_limit', 40);

    const capacity = await service.getCapacity('2026-08-01');

    expect(capacity.totalCapacity).toBe(40);
    expect(capacity.source).toBe('rule_based');
  });

  it('derives the capacity threshold from the persisted forecast when Prophet is active', async () => {
    store.setSystemConfig('daily_capacity_limit', 150);
    models.available.add('prophet_model.pkl');
    seedFreshForecast('2026-08-01', 20, 17);

    const capacity = await service.getCapacity('2026-08-01');

    // ceil(20 * 1.2) = 24, below the static ceiling of 150.
    expect(capacity.totalCapacity).toBe(24);
    expect(capacity.source).toBe('prophet');
    expect(capacity.forecastedDemand).toBe(17);
  });

  it('never exceeds the static fleet limit even for high forecasts', async () => {
    store.setSystemConfig('daily_capacity_limit', 30);
    models.available.add('prophet_model.pkl');
    seedFreshForecast('2026-08-02', 500, 480);

    const capacity = await service.getCapacity('2026-08-02');

    expect(capacity.totalCapacity).toBe(30);
    expect(capacity.source).toBe('prophet');
  });

  it('falls back to the static limit for dates outside the forecast window', async () => {
    store.setSystemConfig('daily_capacity_limit', 60);
    models.available.add('prophet_model.pkl');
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

  it('returns the rule-based ETA when the XGBoost model is unavailable', async () => {
    store.setSystemConfig('default_delivery_window_minutes', 45);
    const order = seedOrder('out_for_delivery');

    const eta = await service.getEta(order.id);

    expect(eta.estimatedMinutes).toBe(45);
    expect(eta.source).toBe('rule_based');
    expect(eta.available).toBe(true);
  });

  describe('getEta placement (objective 9)', () => {
    // The estimate is minutes-until-arrival. Served before the parcel is in a
    // rider's hands it counts down a journey that has not started; served
    // after the delivery leg it describes one that is over. Both tell the
    // recipient something untrue, so the endpoint answers with an estimate at
    // out_for_delivery and nowhere else.

    beforeEach(() => {
      store.setSystemConfig('default_delivery_window_minutes', 45);
    });

    it('serves an estimate once the order is out for delivery', async () => {
      const order = seedOrder('out_for_delivery');

      const eta = await service.getEta(order.id);

      expect(eta.available).toBe(true);
      expect(eta.estimatedMinutes).toBe(45);
      expect(eta.source).toBe('rule_based');
      expect(eta.reason).toBeNull();
    });

    it.each(['confirmed', 'batched', 'assigned'] as const)(
      'offers no estimate at %s',
      async (status) => {
        const order = seedOrder(status);

        const eta = await service.getEta(order.id);

        expect(eta.available).toBe(false);
        expect(eta.estimatedMinutes).toBeNull();
        expect(eta.source).toBeNull();
        expect(eta.reason).toBe('not_yet_out_for_delivery');
        // The tracking page needs words, not just a null.
        expect(eta.message).toBe('Not yet out for delivery');
      },
    );

    it.each([
      'delivered',
      'cancelled',
      'returned_to_sender',
      'failed_attempt',
    ] as const)('offers no estimate at the terminal status %s', async (status) => {
      const order = seedOrder(status);

      const eta = await service.getEta(order.id);

      expect(eta.available).toBe(false);
      expect(eta.estimatedMinutes).toBeNull();
      expect(eta.reason).toBe('no_longer_out_for_delivery');
    });

    it('answers for an unknown order instead of throwing', async () => {
      const eta = await service.getEta('missing-order');

      expect(eta.available).toBe(false);
      expect(eta.estimatedMinutes).toBeNull();
      expect(eta.reason).toBe('unknown_order');
    });

    it('serves the ETA cached at dispatch instead of recomputing it', async () => {
      const order = seedOrder('out_for_delivery');
      store.saveOrder({
        ...store.getOrder(order.id)!,
        estimatedDeliveryMinutes: 38,
        etaSource: 'xgboost',
        etaComputedAt: new Date().toISOString(),
      });

      const eta = await service.getEta(order.id);

      // 45 would mean the rule-based path ran again and ignored the cache.
      expect(eta.estimatedMinutes).toBe(38);
      expect(eta.source).toBe('xgboost');
      expect(eta.confidence).toBe('model');
      expect(eta.available).toBe(true);
    });

    it('counts the cached estimate down as the trip progresses', async () => {
      // The column holds minutes-to-arrival as of etaComputedAt. Served
      // verbatim it would show the same number all trip, so a recipient who
      // checked twice would watch a frozen clock. Rebasing on the stored
      // instant is what makes it a countdown.
      const order = seedOrder('out_for_delivery');
      store.saveOrder({
        ...store.getOrder(order.id)!,
        estimatedDeliveryMinutes: 60,
        etaSource: 'xgboost',
        etaComputedAt: new Date(Date.now() - 25 * 60_000).toISOString(),
      });

      const eta = await service.getEta(order.id);

      expect(eta.estimatedMinutes).toBe(35);
      expect(eta.source).toBe('xgboost');
    });

    it('floors a cached estimate the rider has run past at one minute', async () => {
      // Late is ordinary and the parcel is still out for delivery, so the
      // documented invariant holds: a live order carries a number. A negative
      // countdown would be unrenderable and a null would read as "no estimate".
      const order = seedOrder('out_for_delivery');
      store.saveOrder({
        ...store.getOrder(order.id)!,
        estimatedDeliveryMinutes: 30,
        etaSource: 'xgboost',
        etaComputedAt: new Date(Date.now() - 90 * 60_000).toISOString(),
      });

      const eta = await service.getEta(order.id);

      expect(eta.estimatedMinutes).toBe(1);
      expect(eta.available).toBe(true);
    });

    it('caches the estimate on a read that missed, so the next read is free', async () => {
      // Covers orders dispatched before the column existed, and the window
      // between the status transition and its fire-and-forget write landing.
      const order = seedOrder('out_for_delivery');
      expect(store.getOrder(order.id)?.estimatedDeliveryMinutes).toBeUndefined();

      await service.getEta(order.id);
      await new Promise((resolve) => setImmediate(resolve));

      expect(store.getOrder(order.id)?.estimatedDeliveryMinutes).toBe(45);
      expect(store.getOrder(order.id)?.etaComputedAt).toBeDefined();
    });

    it('re-estimates a redispatched order rather than reusing the first trip', async () => {
      // A failed attempt that goes back out is a new journey. computeAndStoreEta
      // must not read its own cache, or the second trip would inherit the
      // first one's clock and count down from a time that has already passed.
      const order = seedOrder('out_for_delivery');
      store.saveOrder({
        ...store.getOrder(order.id)!,
        estimatedDeliveryMinutes: 30,
        etaSource: 'xgboost',
        etaComputedAt: new Date(Date.now() - 4 * 60 * 60_000).toISOString(),
      });

      await service.computeAndStoreEta(order.id);

      const stored = store.getOrder(order.id)!;
      expect(stored.estimatedDeliveryMinutes).toBe(45);
      expect(Date.parse(stored.etaComputedAt!)).toBeGreaterThan(
        Date.now() - 60_000,
      );
    });

    it('does not overwrite a cached ETA when the order is off the delivery leg', async () => {
      // computeAndStoreEta is fire-and-forget from the status transition. If a
      // later call wrote the null back, arriving at `delivered` would erase the
      // estimate the tracking page had been showing all along.
      const order = seedOrder('out_for_delivery');
      await service.computeAndStoreEta(order.id);
      expect(store.getOrder(order.id)?.estimatedDeliveryMinutes).toBe(45);

      store.saveOrder({ ...store.getOrder(order.id)!, currentStatus: 'delivered' });
      await service.computeAndStoreEta(order.id);

      expect(store.getOrder(order.id)?.estimatedDeliveryMinutes).toBe(45);
    });

    describe('stamping etaComputedAt (SQA BUG-003)', () => {
      // The stored minutes count from the moment the estimate was made. The
      // clock is process-global and the simulation harness moves it while a
      // fire-and-forget estimate is still in flight, so a stamp read at write
      // time can land days after the estimate it describes.
      const THREE_DAYS_MS = 3 * 24 * 60 * 60_000;
      let clock: ClockService;
      let previousSimulationFlag: string | undefined;

      beforeEach(() => {
        previousSimulationFlag = process.env.SIMULATION_ENABLED;
        process.env.SIMULATION_ENABLED = 'true';
        clock = (service as unknown as { clock: ClockService }).clock;
        clock.setOffsetMs(0, 'test');
      });

      afterEach(() => {
        clock.setOffsetMs(0, 'test');
        if (previousSimulationFlag === undefined) {
          delete process.env.SIMULATION_ENABLED;
        } else {
          process.env.SIMULATION_ENABLED = previousSimulationFlag;
        }
      });

      /** An estimator that lets the clock jump forward before it answers. */
      function estimatorThatAdvancesClock() {
        jest
          .spyOn(
            service as unknown as {
              computeEta: (order: { id: string }) => Promise<unknown>;
            },
            'computeEta',
          )
          .mockImplementation(async (order: { id: string }) => {
            await Promise.resolve();
            clock.setOffsetMs(THREE_DAYS_MS, 'test');
            return {
              orderId: order.id,
              estimatedMinutes: 88,
              source: 'rule_based',
              confidence: null,
              available: true,
              reason: null,
              message: null,
            };
          });
      }

      it('stamps the clock reading taken before the estimate, not after it', async () => {
        const order = seedOrder('out_for_delivery');
        estimatorThatAdvancesClock();

        const before = clock.now().getTime();
        await service.getEta(order.id);
        await new Promise((resolve) => setImmediate(resolve));

        const stored = store.getOrder(order.id)!;
        expect(stored.estimatedDeliveryMinutes).toBe(88);
        expect(
          Math.abs(Date.parse(stored.etaComputedAt!) - before),
        ).toBeLessThan(60_000);
      });

      it('stamps the pre-estimate reading on the dispatch path too', async () => {
        const order = seedOrder('out_for_delivery');
        estimatorThatAdvancesClock();

        const before = clock.now().getTime();
        await service.computeAndStoreEta(order.id);

        const stored = store.getOrder(order.id)!;
        expect(stored.estimatedDeliveryMinutes).toBe(88);
        expect(
          Math.abs(Date.parse(stored.etaComputedAt!) - before),
        ).toBeLessThan(60_000);
      });
    });
  });

  it('ignores the enabled flag when the model artifact is missing', async () => {
    // The flag is an admin kill-switch, not proof of a trained model: a
    // deploy that lost `python/models/` must read as unavailable rather than
    // firing a prediction that can only fail.
    store.setSystemConfig('ai_prophet_enabled', true);
    store.setSystemConfig('daily_capacity_limit', 40);
    seedFreshForecast('2026-08-01', 20, 17);

    const capacity = await service.getCapacity('2026-08-01');

    expect(capacity.source).toBe('rule_based');
    expect(capacity.totalCapacity).toBe(40);

    const status = await service.getStatus();
    expect(status.prophet.phase).toBe('unavailable');
    expect(status.prophet.enabled).toBe(false);
  });

  it('reports a missing model as unavailable when nothing is training it', async () => {
    // "Training" promises the admin a result. A deployment with AI_BOOTSTRAP
    // off, no Python, or a failed training run is never going to produce one,
    // and saying so is the difference between a degraded service and a
    // healthy-looking one.
    const status = await service.getStatus();

    expect(status.xgboost.phase).toBe('unavailable');
    expect(status.prophet.phase).toBe('unavailable');
    expect(status.forecastStatus).toBe('unavailable');
  });

  it('reports a model as training only while a run is actually in flight', async () => {
    const phasesDuringRun: string[] = [];
    jest
      .spyOn(service as unknown as { runPython: () => string }, 'runPython')
      .mockImplementation(() => {
        phasesDuringRun.push(
          (
            service as unknown as {
              phaseFor: (
                model: string,
                allowed: boolean,
                available: boolean,
              ) => string;
            }
          ).phaseFor('xgboost', true, false),
        );
        return JSON.stringify({ success: false, error: 'no python here' });
      });

    await service.retrain('xgboost');

    expect(phasesDuringRun).toEqual(['training']);
    // And the flag clears once the run is over, failure included.
    expect((await service.getStatus()).xgboost.phase).toBe('unavailable');
  });

  it('reports a model an admin turned off as disabled, not as collecting data', async () => {
    models.available.add('xgboost_model.pkl');
    store.setSystemConfig('ai_xgboost_enabled', false);

    const status = await service.getStatus();

    expect(status.xgboost.phase).toBe('disabled');
    expect(status.xgboost.model_available).toBe(true);
    expect(status.forecastStatus).not.toBe('collecting_data');
  });

  it('counts distinct booking dates for the status summary', async () => {
    await service.importTrainingRows([
      { bookingDate: '2026-05-01', bookingCountForDate: 12 },
      { bookingDate: '2026-05-01', bookingCountForDate: 12 },
      { bookingDate: '2026-05-02', bookingCountForDate: 18 },
    ]);

    const status = await service.getStatus();

    expect(status.trainingDataCount).toBe(3);
    expect(status.daysCollected).toBe(2);
  });

  describe('maybeRetrainOnDataGrowth (data-volume trigger)', () => {
    const addRows = (n: number) => {
      for (let i = 0; i < n; i++) {
        store.addAiTrainingData({
          orderId: `row-${i}`,
          bookingDate: '2026-01-01',
          bookingCountForDate: 1,
        });
      }
    };

    it('retrains once the new-row threshold is reached', async () => {
      const spy = jest.spyOn(service, 'retrain').mockResolvedValue({});
      addRows(60); // baseline 0, default threshold 50 -> delta 60

      await service.maybeRetrainOnDataGrowth();

      expect(spy).toHaveBeenCalledWith('all');
    });

    it('does not retrain below the threshold', async () => {
      const spy = jest.spyOn(service, 'retrain').mockResolvedValue({});
      store.setSystemConfig('ai_last_retrain_row_count', 40);
      addRows(50); // count 50 - baseline 40 = 10 < 50

      await service.maybeRetrainOnDataGrowth();

      expect(spy).not.toHaveBeenCalled();
    });

    it('does not retrain when auto-retrain is disabled', async () => {
      const spy = jest.spyOn(service, 'retrain').mockResolvedValue({});
      store.setSystemConfig('ai_retrain_auto_enabled', false);
      addRows(100);

      await service.maybeRetrainOnDataGrowth();

      expect(spy).not.toHaveBeenCalled();
    });
  });
});
