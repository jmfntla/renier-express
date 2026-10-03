import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { BatchRepository } from '../../repositories/batch.repository';
import { ClockService } from '../../common/clock/clock.service';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderLocationRepository } from '../../repositories/rider-location.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { Profile, RiderLocation } from '../../store/types';
import { RecordLocationDto } from './dto/record-location.dto';

const ACTIVE_CHECK_TTL_MS = 30_000;
/** How far ahead of our own clock a phone's stamp may sit and still be trusted. */
const CLOCK_SKEW_TOLERANCE_MS = 2 * 60 * 1000;
/** An ISO-8601 string is only unambiguous with a zone designator: Z, +HH:MM, -HHMM. */
const HAS_ZONE_DESIGNATOR = /(?:Z|[+-]\d{2}:?\d{2})$/i;
const RETENTION_SWEEP_INTERVAL_MS = 60 * 60 * 1000;

@Injectable()
export class GpsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(GpsService.name);
  private retentionTimer?: NodeJS.Timeout;
  private readonly activeDeliveryCache = new Map<
    string,
    { until: number; active: boolean }
  >();

  constructor(
    private readonly clock: ClockService,
    private readonly store: AppStore,
    private readonly locations: RiderLocationRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly batches: BatchRepository,
    private readonly stops: StopRepository,
    private readonly orders: OrderRepository,
  ) {}

  onModuleInit() {
    // Fast-forwarding the clock skips however many hourly ticks the jump
    // covered, so the sweep is also registered as catch-up work.
    this.clock.onAdvance('gps.pruneOldLocations', async () => {
      const removed = await this.pruneOldLocations();
      return `pruned ${removed} location rows`;
    });

    // Hourly retention sweep; live tracking only needs recent history.
    // Disabled under jest; specs call pruneOldLocations() directly.
    if (process.env.JEST_WORKER_ID !== undefined) {
      return;
    }
    this.retentionTimer = setInterval(() => {
      void this.pruneOldLocations().catch((error) =>
        this.logger.warn(`GPS retention sweep failed: ${error}`),
      );
    }, RETENTION_SWEEP_INTERVAL_MS);
    this.retentionTimer.unref();
  }

  onModuleDestroy() {
    if (this.retentionTimer) {
      clearInterval(this.retentionTimer);
    }
  }

  /**
   * Live tracking is scoped to the Out for Delivery status: a rider's
   * position is recorded only while at least one delivery stop in one of
   * their confirmed, assigned batches belongs to an out-for-delivery order.
   * Batch dates are scheduling targets; a delivery worked late still needs
   * tracking. Confirmation keeps recording aligned with the tracking read gate.
   */
  private async hasActiveOutForDelivery(riderId: string): Promise<boolean> {
    const cached = this.activeDeliveryCache.get(riderId);
    if (cached && cached.until > Date.now()) {
      return cached.active;
    }

    let active = false;
    const riderBatches = await this.batches.listForRider(riderId);
    const confirmedBatches = riderBatches.filter((batch) => batch.isConfirmed);
    if (confirmedBatches.length > 0) {
      const batchIds = new Set(confirmedBatches.map((batch) => batch.id));
      const openDeliveryStops = (await this.stops.list()).filter(
        (stop) =>
          stop.batchId &&
          batchIds.has(stop.batchId) &&
          stop.type === 'delivery' &&
          !stop.isCompleted,
      );
      for (const orderId of new Set(
        openDeliveryStops.map((stop) => stop.orderId),
      )) {
        const order = await this.orders.getById(orderId);
        if (order?.currentStatus === 'out_for_delivery') {
          active = true;
          break;
        }
      }
    }

    this.activeDeliveryCache.set(riderId, {
      until: Date.now() + ACTIVE_CHECK_TTL_MS,
      active,
    });
    return active;
  }

  async recordLocation(
    user: Profile,
    dto: RecordLocationDto,
  ): Promise<RiderLocation> {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    if (!(await this.hasActiveOutForDelivery(rider.id))) {
      throw new BadRequestException(
        'Live GPS tracking is recorded only while a delivery is out for delivery',
      );
    }

    return this.locations.create({
      riderId: rider.id,
      latitude: dto.lat,
      longitude: dto.lng,
      accuracy: dto.accuracy,
      heading: dto.heading,
      speed: dto.speed,
      recordedAt: this.resolveRecordedAt(dto.recordedAt),
    });
  }

  /**
   * Decides which timestamp a fix is stored under.
   *
   * A client-supplied `recordedAt` is only worth honouring when it is
   * unambiguous, and for a long while it was not. Dart's
   * `DateTime.now().toIso8601String()` returns naive local wall-clock time
   * with no zone designator - "2026-09-13T21:55:10.000" - and Postgres reads
   * a naive string in the server's own zone. A phone in UTC+8 therefore
   * stamped every fix eight hours into the future, and those fixes won every
   * `ORDER BY recorded_at DESC` until the clock caught up: the recipient's
   * tracking view and the admin fleet view both showed a stale position as
   * the live one, silently and with no error anywhere.
   *
   * So anything ambiguous, unparseable, or implausibly far ahead falls back
   * to server time. Falling back rather than refusing is deliberate - a rider
   * running an older build should keep reporting a position, stamped by the
   * clock we trust, instead of going dark mid-delivery.
   */
  private resolveRecordedAt(raw: string | undefined): string {
    const now = this.clock.now();
    if (raw === undefined) {
      return now.toISOString();
    }

    const candidate = raw.trim();
    if (!HAS_ZONE_DESIGNATOR.test(candidate)) {
      this.logger.warn(
        `Ignoring recordedAt "${candidate}": no timezone designator, so the instant it names is ambiguous`,
      );
      return now.toISOString();
    }

    const parsed = new Date(candidate);
    if (Number.isNaN(parsed.getTime())) {
      this.logger.warn(`Ignoring recordedAt "${candidate}": not a valid date`);
      return now.toISOString();
    }

    if (parsed.getTime() > now.getTime() + CLOCK_SKEW_TOLERANCE_MS) {
      this.logger.warn(
        `Ignoring recordedAt "${candidate}": ahead of server time, which would outrank every real fix until the clock catches up`,
      );
      return now.toISOString();
    }

    return parsed.toISOString();
  }

  async getLatest(riderId: string): Promise<RiderLocation | undefined> {
    return this.locations.getLatest(riderId);
  }

  /** Deletes stale GPS history while keeping each rider's latest fix. */
  async pruneOldLocations(): Promise<number> {
    const retentionHours = this.store.getSystemConfig<number>(
      'gps_retention_hours',
      48,
    );
    const cutoffIso = new Date(
      this.clock.now().getTime() - retentionHours * 60 * 60 * 1000,
    ).toISOString();
    const removed = await this.locations.pruneOlderThan(cutoffIso);
    if (removed > 0) {
      this.logger.log(`Pruned ${removed} rider location rows`);
    }
    return removed;
  }
}
