import { BadRequestException, Injectable, Logger } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { execFile } from 'child_process';
import { promisify } from 'util';
import { join } from 'path';
import { tmpdir } from 'os';
import { writeFileSync, unlinkSync } from 'fs';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { haversineKm } from '../../common/utils/haversine';
import { pythonCommand } from '../../common/utils/python';
import { ModelStorageService } from './model-storage.service';
import {
  philippineDayOfWeek,
  philippineHourOfDay,
} from '../../common/utils/philippine-time';
import { ImportTrainingRowDto } from './dto/import-training-data.dto';
import { OrderStatus } from '../../store/types';

export interface ForecastDay {
  date: string;
  predicted_bookings: number;
  lower: number;
  upper: number;
}

interface StoredForecast {
  generatedAt: string;
  days: ForecastDay[];
}

export type EtaUnavailableReason =
  | 'not_yet_out_for_delivery'
  | 'no_longer_out_for_delivery'
  | 'unknown_order';

/**
 * Wording a tracking surface can show as-is. Deliberately phrased about the
 * parcel rather than about the estimator, because that is what is true: the
 * estimate is missing because of where the order is, not because anything
 * failed.
 */
const ETA_UNAVAILABLE_MESSAGES: Record<EtaUnavailableReason, string> = {
  not_yet_out_for_delivery: 'Not yet out for delivery',
  no_longer_out_for_delivery: 'No longer out for delivery',
  unknown_order: 'No estimate available for this order',
};

/**
 * Statuses past the delivery leg, where an arrival time would describe a trip
 * that has already ended. `failed_attempt` belongs here: the rider tried and
 * the parcel is not en route. Should it be rescheduled it passes back through
 * `confirmed`/`batched` and the estimate returns with the next dispatch.
 */
const ETA_TERMINAL_STATUSES: OrderStatus[] = [
  'delivered',
  'cancelled',
  'returned_to_sender',
  'failed_attempt',
];

export interface EtaEstimate {
  orderId: string;
  /** Minutes until arrival, or null when no estimate is being offered. */
  estimatedMinutes: number | null;
  source: 'xgboost' | 'rule_based' | null;
  confidence: 'model' | null;
  /** False means no estimate is on offer; `reason` says why. */
  available: boolean;
  reason: EtaUnavailableReason | null;
  message: string | null;
  features?: Record<string, number>;
}

const execFileAsync = promisify(execFile);

const FORECAST_CONFIG_KEY = 'ai_demand_forecast';
const FORECAST_STALE_MS = 12 * 60 * 60 * 1000;

@Injectable()
export class AiService {
  private readonly logger = new Logger(AiService.name);
  private forecastRefreshInFlight?: Promise<void>;
  // Guards the data-volume auto-retrain path against concurrent triggers.
  private autoRetrainInFlight = false;
  // Models with a training run actually under way. Without this a missing
  // artifact read as "training" forever, so the admin screen announced work
  // that nothing was doing on a deployment where nothing ever would be.
  private readonly trainingInFlight = new Set<'prophet' | 'xgboost'>();

  constructor(
    private readonly clock: ClockService,
    private readonly store: AppStore,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly trainingData: AiTrainingDataRepository,
    private readonly modelStorage: ModelStorageService,
  ) {}

  /**
   * Arguments for a Prophet prediction. The forecast window is anchored to the
   * service clock (which a simulation can shift), not to the Python process's
   * system date or to the last row of training data.
   */
  private forecastPredictArgs(): string[] {
    return [
      '--mode',
      'predict',
      '--from',
      this.clock.now().toISOString().slice(0, 10),
    ];
  }

  /**
   * Run a Python model script and resolve with its stdout.
   *
   * Asynchronous on purpose. The synchronous variant this replaced blocked the
   * Node event loop for the whole subprocess - interpreter start, artifact
   * load and all - so a single prediction did not merely make its own caller
   * wait, it stalled every other request the API was serving, including rider
   * status updates. Rejects on a non-zero exit, same as before, so the
   * existing try/catch fallbacks around each call site still apply.
   */
  private async runPython(script: string, args: string[]): Promise<string> {
    const scriptPath = join(process.cwd(), 'python', script);
    const { stdout } = await execFileAsync(
      pythonCommand(),
      [scriptPath, ...args],
      {
        encoding: 'utf8',
        timeout: 120_000,
      },
    );
    return stdout;
  }

  /**
   * Whether a model may serve predictions: the admin kill-switch is on AND the
   * artifact is actually on disk. Gating on the flag alone was how a lost model
   * turned into "trained" in the UI and a failed subprocess on every request.
   */
  private isModelActive(model: 'prophet' | 'xgboost'): boolean {
    const allowed = this.store.getSystemConfig<boolean>(
      model === 'prophet' ? 'ai_prophet_enabled' : 'ai_xgboost_enabled',
      true,
    );
    return (
      allowed &&
      this.modelStorage.hasLocalModel(
        model === 'prophet' ? 'prophet_model.pkl' : 'xgboost_model.pkl',
      )
    );
  }

  private isProphetEnabled(): boolean {
    return this.isModelActive('prophet');
  }

  /**
   * What the admin screen should say about one model. "Training" is reserved
   * for a run that is genuinely in flight: a model that is simply absent —
   * bootstrap turned off, Python unavailable, a training run that failed —
   * reports `unavailable`, because telling an admin to wait for work nobody
   * is doing is how a broken deployment looks healthy.
   */
  private phaseFor(
    model: 'prophet' | 'xgboost',
    allowed: boolean,
    available: boolean,
  ): 'disabled' | 'active' | 'training' | 'unavailable' {
    if (!allowed) {
      return 'disabled';
    }
    if (available) {
      return 'active';
    }
    return this.trainingInFlight.has(model) ? 'training' : 'unavailable';
  }

  private getStoredForecast(): StoredForecast | undefined {
    const stored = this.store.getSystemConfig<StoredForecast | undefined>(
      FORECAST_CONFIG_KEY,
      undefined,
    );
    if (!stored || !Array.isArray(stored.days)) {
      return undefined;
    }
    return stored;
  }

  private persistForecast(days: ForecastDay[]): StoredForecast {
    const stored: StoredForecast = {
      generatedAt: this.clock.now().toISOString(),
      days,
    };
    this.store.setSystemConfig(FORECAST_CONFIG_KEY, stored);
    return stored;
  }

  /**
   * Regenerates the persisted 14-day demand forecast from the trained
   * Prophet model when it is missing or stale. Failures are swallowed so
   * capacity lookups always fall back to the static limit.
   */
  private refreshForecastIfStale(): Promise<void> {
    if (!this.isProphetEnabled()) {
      return Promise.resolve();
    }
    const stored = this.getStoredForecast();
    if (
      stored &&
      Date.now() - new Date(stored.generatedAt).getTime() < FORECAST_STALE_MS
    ) {
      return Promise.resolve();
    }
    if (this.forecastRefreshInFlight) {
      return this.forecastRefreshInFlight;
    }

    this.forecastRefreshInFlight = Promise.resolve()
      .then(async () => {
        const raw = await this.runPython(
          'forecast.py',
          this.forecastPredictArgs(),
        );
        const result = JSON.parse(raw) as {
          success: boolean;
          forecast?: ForecastDay[];
        };
        if (result.success && result.forecast) {
          this.persistForecast(result.forecast);
        }
      })
      .catch((error) => {
        this.logger.warn(`Prophet forecast refresh failed: ${error}`);
      })
      .finally(() => {
        this.forecastRefreshInFlight = undefined;
      });
    return this.forecastRefreshInFlight;
  }

  /**
   * Cutoff for a delivery date: the static admin limit in Phase 1; once the
   * Prophet model is active, a forecast-derived threshold (projected upper
   * demand plus a safety buffer, never above the static fleet limit).
   */
  async getEffectiveDailyCapacity(date: string): Promise<{
    limit: number;
    source: 'rule_based' | 'prophet';
    forecastedDemand?: number;
  }> {
    const staticLimit = this.store.getSystemConfig<number>(
      'daily_capacity_limit',
      150,
    );

    if (!this.isProphetEnabled()) {
      return { limit: staticLimit, source: 'rule_based' };
    }

    try {
      await this.refreshForecastIfStale();
      const day = this.getStoredForecast()?.days.find(
        (entry) => entry.date === date,
      );
      if (!day) {
        return { limit: staticLimit, source: 'rule_based' };
      }

      const bufferPct = this.store.getSystemConfig<number>(
        'ai_capacity_buffer_pct',
        1.2,
      );
      const minLimit = this.store.getSystemConfig<number>(
        'ai_capacity_min_limit',
        5,
      );
      const forecastLimit = Math.ceil(day.upper * bufferPct);
      const limit = Math.min(staticLimit, Math.max(minLimit, forecastLimit));
      return {
        limit,
        source: 'prophet',
        forecastedDemand: day.predicted_bookings,
      };
    } catch (error) {
      this.logger.warn(`Forecast capacity lookup failed: ${error}`);
      return { limit: staticLimit, source: 'rule_based' };
    }
  }

  async getCapacity(date: string) {
    const capacity = await this.getEffectiveDailyCapacity(date);
    const used = await this.orders.countForDeliveryDate(date);
    return {
      date,
      remainingCapacity: Math.max(capacity.limit - used, 0),
      totalCapacity: capacity.limit,
      usedCapacity: used,
      source: capacity.source,
      forecastedDemand: capacity.forecastedDemand,
    };
  }

  updateDailyCapacity(limit: number) {
    this.store.setSystemConfig('daily_capacity_limit', limit);
    return { daily_capacity_limit: limit };
  }

  /**
   * Builds the XGBoost feature vector for an order from live route data,
   * mirroring the semantics of the training rows written at POD time
   * (pod.service): straight-line pickup→dropoff distance, the batch's
   * DBSCAN cluster label, the batch stop count, and the optimized route
   * position of the delivery stop.
   */
  private async extractEtaFeatures(order: {
    id: string;
    pickupLatitude: number;
    pickupLongitude: number;
    dropoffLatitude: number;
    dropoffLongitude: number;
  }) {
    const orderStops = await this.stops.listForOrder(order.id);
    const deliveryStop = orderStops.find((stop) => stop.type === 'delivery');
    const batch = deliveryStop?.batchId
      ? await this.batches.getById(deliveryStop.batchId)
      : undefined;
    const batchStops = deliveryStop?.batchId
      ? (await this.stops.list()).filter(
          (stop) => stop.batchId === deliveryStop.batchId,
        )
      : [];

    const distanceKm = haversineKm(
      order.pickupLatitude,
      order.pickupLongitude,
      order.dropoffLatitude,
      order.dropoffLongitude,
    );

    return {
      distanceKm: Math.round(distanceKm * 100) / 100,
      dayOfWeek: philippineDayOfWeek(this.clock.now()),
      hourOfDay: philippineHourOfDay(this.clock.now()),
      areaCluster: batch?.clusterLabel ?? 0,
      batchSize: batchStops.length || 1,
      stopSequencePosition: deliveryStop?.routeSequenceIndex ?? 0,
    };
  }

  /**
   * Serve an arrival estimate only for a parcel that is actually on its way.
   *
   * Objective 9 places the estimate "on the tracking page at the out-for-
   * delivery status", and that placement is not decoration: the number this
   * endpoint returns is minutes-until-arrival. For an order still at
   * `confirmed`, `batched` or `assigned` nobody has picked the parcel up, so
   * there is no journey for those minutes to count down, and a recipient shown
   * "~60 min" has been told something untrue. The same holds on the far side —
   * an arrival time for an order already `delivered`, `cancelled`,
   * `returned_to_sender` or sitting at `failed_attempt` describes a trip that
   * is over or abandoned.
   *
   * Hence the single gate below: `out_for_delivery` and nothing else. Note
   * this is a placement rule, independent of *which* source answers — a
   * `rule_based` fallback in the wrong stage is as wrong as a model one.
   *
   * Why 200-with-a-null rather than 404 or an error: the order exists and the
   * caller is entitled to read it, so 404 would be a lie of a different kind,
   * and an error status would make "no estimate yet" indistinguishable from
   * "the estimator is down" at the one layer that can tell them apart. The
   * response instead always carries `available`, plus a `reason` code and a
   * renderable `message`, so a tracking surface can say "not yet out for
   * delivery" in its own words. `available: false` today means only that the
   * order is in the wrong stage; a live order always gets a number, because
   * the rule-based default answers whenever the model cannot.
   *
   * An unknown order takes the same shape rather than throwing, so the one
   * documented contract covers every call.
   *
   * This is a read path and it reads: the estimate is computed once, when the
   * order goes out for delivery, and served from the order's own columns
   * thereafter. See `storedEta` for why serving the cache costs no accuracy,
   * and why the stored minutes have to be rebased on every read.
   */
  async getEta(orderId: string): Promise<EtaEstimate> {
    const order = await this.orders.getById(orderId);
    if (!order) {
      return this.etaUnavailable(orderId, 'unknown_order');
    }
    if (order.currentStatus !== 'out_for_delivery') {
      return this.etaUnavailable(
        orderId,
        ETA_TERMINAL_STATUSES.includes(order.currentStatus)
          ? 'no_longer_out_for_delivery'
          : 'not_yet_out_for_delivery',
      );
    }

    const stored = this.storedEta(order);
    if (stored) {
      return stored;
    }

    // Cache miss: an order dispatched before this column existed, or one whose
    // fire-and-forget write at dispatch has not landed yet. Compute it here and
    // backfill, so only the first reader pays the subprocess.
    const computedAt = this.estimateTimestamp();
    const computed = await this.computeEta(order);
    void this.storeEta(orderId, computed, computedAt);
    return computed;
  }

  /**
   * Serve the estimate cached at dispatch, as minutes remaining from now.
   *
   * The stored column is minutes-to-arrival *as of `etaComputedAt`*, so it
   * cannot be handed back verbatim - a recipient who opened the tracking page
   * twenty minutes into the trip would be shown the same "45 min" they saw at
   * dispatch, a number frozen in place. Reconstituting the absolute arrival
   * instant and subtracting the current time gives a figure that counts down
   * on its own, which is what a tracking page is for.
   *
   * This is not a loss of accuracy over recomputing per request. The feature
   * vector - straight-line distance, cluster, batch size, route position - is
   * fixed at dispatch, and the model takes no input describing where the rider
   * currently is, so a fresh prediction mid-trip returns the same journey
   * length again rather than a revised one. Per-request recomputation was
   * paying for a Python interpreter to re-answer a settled question.
   *
   * Returns null when nothing usable is stored, leaving the caller to compute.
   */
  private storedEta(order: {
    id: string;
    estimatedDeliveryMinutes?: number;
    etaSource?: string;
    etaComputedAt?: string;
  }): EtaEstimate | null {
    const minutes = order.estimatedDeliveryMinutes;
    if (typeof minutes !== 'number' || !order.etaComputedAt) {
      return null;
    }
    const computedAtMs = Date.parse(order.etaComputedAt);
    if (Number.isNaN(computedAtMs)) {
      return null;
    }

    const arrivalMs = computedAtMs + minutes * 60_000;
    const elapsedRemaining = Math.round(
      (arrivalMs - this.clock.now().getTime()) / 60_000,
    );
    // Floored at one minute rather than allowed to reach zero or go negative.
    // A rider running past the estimate is ordinary, and the order is still
    // out for delivery, so the documented invariant holds - a live order
    // always carries a number. "1 min" overstating a late arrival is the
    // lesser fault against a countdown that would otherwise read "-12".
    const remaining = Math.max(1, elapsedRemaining);

    const source: EtaEstimate['source'] =
      order.etaSource === 'xgboost' ? 'xgboost' : 'rule_based';

    return {
      orderId: order.id,
      estimatedMinutes: remaining,
      source,
      confidence: source === 'xgboost' ? 'model' : null,
      available: true,
      reason: null,
      message: null,
    };
  }

  /**
   * A fresh prediction for an order already known to be out for delivery.
   * Spawns Python; callers are responsible for not doing so per page view.
   */
  private async computeEta(order: {
    id: string;
    pickupLatitude: number;
    pickupLongitude: number;
    dropoffLatitude: number;
    dropoffLongitude: number;
  }): Promise<EtaEstimate> {
    const orderId = order.id;
    const defaultMinutes = this.store.getSystemConfig<number>(
      'default_delivery_window_minutes',
      60,
    );
    const ruleBased: EtaEstimate = {
      orderId,
      estimatedMinutes: defaultMinutes,
      source: 'rule_based',
      confidence: null,
      available: true,
      reason: null,
      message: null,
    };

    if (!this.isModelActive('xgboost')) {
      return ruleBased;
    }

    try {
      const features = await this.extractEtaFeatures(order);

      const inputPath = join(tmpdir(), `renier-eta-${Date.now()}.json`);
      writeFileSync(inputPath, JSON.stringify(features));

      try {
        const raw = await this.runPython('estimate.py', [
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
            available: true,
            reason: null,
            message: null,
            features,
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

    return ruleBased;
  }

  private etaUnavailable(
    orderId: string,
    reason: EtaUnavailableReason,
  ): EtaEstimate {
    return {
      orderId,
      estimatedMinutes: null,
      source: null,
      confidence: null,
      available: false,
      reason,
      message: ETA_UNAVAILABLE_MESSAGES[reason],
    };
  }

  /**
   * Compute the ETA once (at dispatch) and cache it on the order so member/rider
   * screens read a stored value instead of spawning a Python process per view.
   * Fire-and-forget: never throws, so it can't block a status transition.
   *
   * Deliberately computes fresh rather than going through `getEta`, which now
   * prefers the cache: a parcel that is dispatched, fails, and goes back out
   * must be re-estimated for the new trip, and reading the old column here
   * would pin it to the first one forever.
   */
  async computeAndStoreEta(orderId: string): Promise<void> {
    try {
      const order = await this.orders.getById(orderId);
      // Only a live order gets an estimate. Writing a null back would wipe the
      // value cached at dispatch, so a caller that reaches here off the
      // delivery leg leaves the stored ETA alone.
      if (!order || order.currentStatus !== 'out_for_delivery') {
        this.logger.log(
          `No ETA to store for order ${orderId} (${order ? order.currentStatus : 'unknown order'})`,
        );
        return;
      }
      const computedAt = this.estimateTimestamp();
      const eta = await this.computeEta(order);
      if (!eta.available || eta.estimatedMinutes === null) {
        this.logger.log(
          `No ETA to store for order ${orderId} (${eta.reason ?? 'unavailable'})`,
        );
        return;
      }
      await this.storeEta(orderId, eta, computedAt);
      this.logger.log(
        `Stored ETA ${eta.estimatedMinutes} min (${eta.source}) for order ${orderId}`,
      );
    } catch (error) {
      this.logger.warn(`computeAndStoreEta failed for ${orderId}: ${error}`);
    }
  }

  /**
   * The instant an estimate is made, read before `computeEta` starts.
   *
   * The stored minutes are relative to the moment the features were read, so
   * that is the moment `etaComputedAt` has to record. Reading the clock after
   * the subprocess returns is not the same thing: `ClockService` is
   * process-global, and the simulation harness moves it while fire-and-forget
   * estimates are still in flight, which once stamped an order dispatched on
   * Nov 28 with Dec 1 09:00 and showed its member an arrival three days out
   * (SQA BUG-003). Capture this before the await and pass it through.
   */
  private estimateTimestamp(): string {
    return this.clock.now().toISOString();
  }

  /**
   * Write an estimate to the order's cache columns. `computedAt` is the
   * reading taken before the estimate ran (see `estimateTimestamp`); the pair
   * is what lets a later read count down instead of repeating itself.
   */
  private async storeEta(
    orderId: string,
    eta: EtaEstimate,
    computedAt: string,
  ): Promise<void> {
    if (!eta.available || eta.estimatedMinutes === null) {
      return;
    }
    // The model predicts a fraction (139.5); the column is whole minutes.
    // Rounding here rather than letting Postgres round the cast keeps the
    // in-memory store - which unit tests run against - holding the same value
    // the database would, so the two cannot disagree about what was cached.
    const minutes = Math.round(eta.estimatedMinutes);

    // Mirrors the column's CHECK constraint. A prediction outside a plausible
    // same-day leg is not worth caching, and catching it here means a broken
    // model degrades to the slow-but-correct compute path instead of throwing
    // a constraint violation on every dispatch.
    if (minutes <= 0 || minutes > 720) {
      this.logger.warn(
        `Refusing to cache implausible ETA ${minutes} min for order ${orderId}`,
      );
      return;
    }

    try {
      await this.orders.update(orderId, {
        estimatedDeliveryMinutes: minutes,
        etaSource: eta.source ?? undefined,
        etaComputedAt: computedAt,
      });
    } catch (error) {
      this.logger.warn(`Caching ETA for ${orderId} failed: ${error}`);
    }
  }

  async getStatus() {
    const [trainingDataCount, daysCollected] = await Promise.all([
      this.trainingData.count(),
      this.trainingData.countDistinctBookingDates(),
    ]);
    const prophetAllowed = this.store.getSystemConfig<boolean>(
      'ai_prophet_enabled',
      true,
    );
    const xgboostAllowed = this.store.getSystemConfig<boolean>(
      'ai_xgboost_enabled',
      true,
    );
    const lastRetrain = this.store.getSystemConfig<string | null>(
      'ai_last_retrain_date',
      null,
    );
    const prophetMape = this.store.getSystemConfig<number | null>(
      'ai_prophet_mape',
      null,
    );
    const prophetMae = this.store.getSystemConfig<number | null>(
      'ai_prophet_mae',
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

    // A flag saying "trained" is not proof the artifact is on disk: report
    // whether the .pkl is actually there so a lost model is visible instead of
    // failing silently at predict time.
    const prophetModelAvailable =
      this.modelStorage.hasLocalModel('prophet_model.pkl');
    const xgboostModelAvailable =
      this.modelStorage.hasLocalModel('xgboost_model.pkl');

    // There is no data-collection phase any more: the bundled dataset is
    // seeded and trained on first boot, so a model is either serving, turned
    // off by an admin, still coming up, or absent with nothing building it.

    return {
      prophet: {
        enabled: prophetAllowed && prophetModelAvailable,
        allowed: prophetAllowed,
        model_available: prophetModelAvailable,
        phase: this.phaseFor('prophet', prophetAllowed, prophetModelAvailable),
        days_collected: daysCollected,
        last_retrain: lastRetrain,
        mape: prophetMape,
        mae: prophetMae,
      },
      xgboost: {
        enabled: xgboostAllowed && xgboostModelAvailable,
        allowed: xgboostAllowed,
        model_available: xgboostModelAvailable,
        phase: this.phaseFor('xgboost', xgboostAllowed, xgboostModelAvailable),
        deliveries_collected: trainingDataCount,
        last_retrain: lastRetrain,
        mae: xgboostMae,
        within_30min_pct: xgboostWithin30,
      },
      trainingDataCount,
      daysCollected,
      prophetEnabled: prophetAllowed && prophetModelAvailable,
      xgboostEnabled: xgboostAllowed && xgboostModelAvailable,
      forecastStatus: this.phaseFor(
        'prophet',
        prophetAllowed,
        prophetModelAvailable,
      ),
    };
  }

  async getForecast() {
    const status = await this.getStatus();
    if (!status.prophet.enabled) {
      return {
        available: false,
        phase: status.prophet.phase,
        days_collected: status.prophet.days_collected,
      };
    }

    try {
      const raw = await this.runPython(
        'forecast.py',
        this.forecastPredictArgs(),
      );
      const result = JSON.parse(raw);
      if (result.success) {
        const stored = this.persistForecast(result.forecast as ForecastDay[]);
        return {
          available: true,
          forecast: stored.days,
          generatedAt: stored.generatedAt,
          days_collected: status.prophet.days_collected,
        };
      }
    } catch (error) {
      this.logger.warn(`Prophet forecast failed: ${error}`);
    }

    // Serve the last persisted forecast when the model runtime is
    // temporarily unavailable so the dashboard chart keeps working.
    const stored = this.getStoredForecast();
    if (stored) {
      return {
        available: true,
        forecast: stored.days,
        generatedAt: stored.generatedAt,
        stale: true,
        days_collected: status.prophet.days_collected,
      };
    }

    return {
      available: false,
      phase: status.prophet.phase,
      days_collected: status.prophet.days_collected,
    };
  }

  /**
   * Bulk-loads historical operational records (the client's dataset) into
   * the training data store so the models can be trained before the
   * platform has accumulated its own history.
   */
  async importTrainingRows(rows: ImportTrainingRowDto[]) {
    if (!rows.length) {
      throw new BadRequestException('No training rows provided');
    }
    if (rows.length > 10_000) {
      throw new BadRequestException(
        'Import is limited to 10,000 rows per request',
      );
    }

    const created = await this.trainingData.createMany(
      rows.map((row, index) => ({
        orderId: row.orderId ?? `imported-${index}`,
        bookingDate: row.bookingDate,
        bookingCountForDate: row.bookingCountForDate ?? 1,
        distanceKm: row.distanceKm,
        dayOfWeek: row.dayOfWeek,
        hourOfDay: row.hourOfDay,
        areaCluster: row.areaCluster,
        batchSize: row.batchSize,
        stopSequencePosition: row.stopSequencePosition,
        actualDeliveryDurationMinutes: row.actualDeliveryDurationMinutes,
      })),
    );
    const imported = created.length;

    const status = await this.getStatus();
    return {
      imported,
      trainingDataCount: status.trainingDataCount,
      daysCollected: status.daysCollected,
    };
  }

  async retrain(target: 'all' | 'prophet' | 'xgboost') {
    const trainingRows = await this.trainingData.list();
    const inputPath = join(tmpdir(), `renier-training-${Date.now()}.json`);
    const targets: Array<'prophet' | 'xgboost'> =
      target === 'all' ? ['prophet', 'xgboost'] : [target];
    for (const model of targets) {
      this.trainingInFlight.add(model);
    }

    const result: Record<string, unknown> = {};

    try {
      writeFileSync(inputPath, JSON.stringify(trainingRows));

      if (target === 'all' || target === 'prophet') {
        try {
          const raw = await this.runPython('forecast.py', [
            '--mode',
            'train',
            '--input',
            inputPath,
          ]);
          const prophetResult = JSON.parse(raw);
          result.prophet = prophetResult;
          if (prophetResult.success) {
            // Mirror the artifact to object storage first: the container's
            // filesystem does not survive a redeploy.
            await this.modelStorage.persist('prophet_model.pkl');
            this.store.setSystemConfig('ai_prophet_enabled', true);
            this.store.setSystemConfig('ai_prophet_mape', prophetResult.mape);
            this.store.setSystemConfig('ai_prophet_mae', prophetResult.mae);
            this.store.setSystemConfig(
              'ai_last_retrain_date',
              this.clock.now().toISOString(),
            );
            // Refresh the persisted forecast immediately so capacity
            // thresholds reflect the newly trained model.
            try {
              const forecastRaw = await this.runPython(
                'forecast.py',
                this.forecastPredictArgs(),
              );
              const forecastResult = JSON.parse(forecastRaw);
              if (forecastResult.success) {
                this.persistForecast(forecastResult.forecast as ForecastDay[]);
              }
            } catch (error) {
              this.logger.warn(
                `Forecast refresh after training failed: ${error}`,
              );
            }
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
          const raw = await this.runPython('estimate.py', [
            '--mode',
            'train',
            '--input',
            inputPath,
          ]);
          const xgboostResult = JSON.parse(raw);
          result.xgboost = xgboostResult;
          if (xgboostResult.success) {
            await this.modelStorage.persist('xgboost_model.pkl');
            this.store.setSystemConfig('ai_xgboost_enabled', true);
            this.store.setSystemConfig('ai_xgboost_mae', xgboostResult.mae);
            this.store.setSystemConfig(
              'ai_xgboost_within_30min_pct',
              xgboostResult.within_30min_pct,
            );
            this.store.setSystemConfig(
              'ai_last_retrain_date',
              this.clock.now().toISOString(),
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
      for (const model of targets) {
        this.trainingInFlight.delete(model);
      }
      try {
        unlinkSync(inputPath);
      } catch {
        /* ignore */
      }
    }

    // Reset the auto-retrain baseline to the row count just trained on, so the
    // next retrain only fires after another `threshold` rows accumulate.
    this.store.setSystemConfig(
      'ai_last_retrain_row_count',
      trainingRows.length,
    );

    return result;
  }

  /**
   * Data-volume retrain trigger: retrain once enough new training rows have
   * accumulated since the last retrain. Called fire-and-forget after each
   * booking/POD training write, so the models refresh on new signal rather than
   * on a fixed schedule. Never throws.
   */
  async maybeRetrainOnDataGrowth(): Promise<void> {
    if (this.autoRetrainInFlight) {
      return;
    }
    if (!this.store.getSystemConfig<boolean>('ai_retrain_auto_enabled', true)) {
      return;
    }
    try {
      const count = await this.trainingData.count();
      // Re-check the guard after the await (see class field note) so concurrent
      // writes can't both start a retrain.
      if (this.autoRetrainInFlight) {
        return;
      }
      const baseline = this.store.getSystemConfig<number>(
        'ai_last_retrain_row_count',
        0,
      );
      const threshold = this.store.getSystemConfig<number>(
        'ai_retrain_new_rows_threshold',
        50,
      );
      if (count - baseline < threshold) {
        return;
      }
      this.autoRetrainInFlight = true;
      this.logger.log(
        `Auto-retrain: ${count - baseline} new training rows since last retrain (threshold ${threshold}).`,
      );
      await this.retrain('all');
    } catch (error) {
      this.logger.warn(`Auto-retrain check failed: ${error}`);
    } finally {
      this.autoRetrainInFlight = false;
    }
  }
}
