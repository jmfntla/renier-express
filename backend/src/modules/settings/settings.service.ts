import { Injectable } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import {
  earliestBookablePickupDate,
  isPastDailyCutoff,
} from '../../common/utils/booking-cutoff';
import {
  CoverageArea,
  DEFAULT_COVERAGE_AREAS,
} from '../../common/utils/coverage-zone';
import {
  DEFAULT_ADJACENT_AREAS,
  DEFAULT_AREA_ANCHORS,
} from '../../common/constants/service-areas';
import { UpdateSettingsDto } from './dto/update-settings.dto';

export interface BusinessSettings {
  deliveryFeePhp: number;
  riderCommissionPhp: number;
  cutoffTime: string;
  dailyCapacity: number;
  maxFailedAttempts: number;
  minStopsPerBatch: number;
  maxStopsPerBatch: number;
  dbscanEpsKm: number;
  dbscanMinSamples: number;
  gpsRetentionHours: number;
  /** Circles the service delivers within, served so clients never hardcode them. */
  coverageAreas: CoverageArea[];
  /** True when the current PH time is past today's booking cutoff. */
  isPastCutoff: boolean;
  /** Earliest pickup date a member can book right now (cutoff-aware). */
  earliestBookablePickupDate: string;
}

/**
 * Single source of truth for configurable business rules (A8 / X4).
 *
 * Wraps the key/value `systemConfig` store so that pricing, the booking
 * cutoff, and capacity all resolve through one typed surface instead of
 * being hardcoded in disconnected places.
 */
@Injectable()
export class SettingsService {
  constructor(
    private readonly store: AppStore,
    private readonly clock: ClockService,
  ) {}

  getDeliveryFeePhp(): number {
    return this.store.getSystemConfig<number>('delivery_fee_php', 100);
  }

  getRiderCommissionPhp(): number {
    return this.store.getSystemConfig<number>('rider_commission_php', 50);
  }

  getCutoffTime(): string {
    return this.store.getSystemConfig<string>('daily_cutoff_time', '20:00');
  }

  getDailyCapacity(): number {
    return this.store.getSystemConfig<number>('daily_capacity_limit', 150);
  }

  /**
   * Failed delivery attempts before a parcel is returned to sender. This was a
   * hardcoded constant while the config key of the same name sat unread, so
   * editing the setting did nothing.
   */
  getMaxFailedAttempts(): number {
    return this.store.getSystemConfig<number>('max_failed_attempts', 3);
  }

  getMinStopsPerBatch(): number {
    return this.store.getSystemConfig<number>('min_stops_per_batch', 2);
  }

  getMaxStopsPerBatch(): number {
    return this.store.getSystemConfig<number>('max_stops_per_batch', 25);
  }

  getDbscanEpsKm(): number {
    return this.store.getSystemConfig<number>('dbscan_eps_km', 2);
  }

  getDbscanMinSamples(): number {
    return this.store.getSystemConfig<number>('dbscan_min_samples', 2);
  }

  getGpsRetentionHours(): number {
    return this.store.getSystemConfig<number>('gps_retention_hours', 48);
  }

  /**
   * Anchor coordinates for each rider area bucket, and which areas border
   * which. Used by batch planning to score riders against clusters. Held in
   * config so opening a new service area is an operations change rather than
   * a source edit and redeploy.
   */
  getAreaAnchors(): Record<string, { latitude: number; longitude: number }> {
    return this.store.getSystemConfig('area_anchors', DEFAULT_AREA_ANCHORS);
  }

  getAdjacentAreas(): Record<string, string[]> {
    return this.store.getSystemConfig('adjacent_areas', DEFAULT_ADJACENT_AREAS);
  }

  /**
   * Where the business delivers. Held in config and served to clients so the
   * area can change without a code edit in two languages and an app release.
   */
  getCoverageAreas(): CoverageArea[] {
    const configured = this.store.getSystemConfig<CoverageArea[] | undefined>(
      'coverage_areas',
      undefined,
    );
    return Array.isArray(configured) && configured.length > 0
      ? configured
      : DEFAULT_COVERAGE_AREAS;
  }

  getBusinessSettings(): BusinessSettings {
    const cutoffTime = this.getCutoffTime();
    return {
      deliveryFeePhp: this.getDeliveryFeePhp(),
      riderCommissionPhp: this.getRiderCommissionPhp(),
      cutoffTime,
      dailyCapacity: this.getDailyCapacity(),
      maxFailedAttempts: this.getMaxFailedAttempts(),
      minStopsPerBatch: this.getMinStopsPerBatch(),
      maxStopsPerBatch: this.getMaxStopsPerBatch(),
      dbscanEpsKm: this.getDbscanEpsKm(),
      dbscanMinSamples: this.getDbscanMinSamples(),
      gpsRetentionHours: this.getGpsRetentionHours(),
      coverageAreas: this.getCoverageAreas(),
      isPastCutoff: isPastDailyCutoff(cutoffTime, this.clock.now()),
      earliestBookablePickupDate: earliestBookablePickupDate(cutoffTime, this.clock.now()),
    };
  }

  updateBusinessSettings(dto: UpdateSettingsDto): BusinessSettings {
    if (dto.deliveryFeePhp != null) {
      this.store.setSystemConfig('delivery_fee_php', dto.deliveryFeePhp);
    }
    if (dto.riderCommissionPhp != null) {
      this.store.setSystemConfig(
        'rider_commission_php',
        dto.riderCommissionPhp,
      );
    }
    if (dto.cutoffTime != null) {
      this.store.setSystemConfig('daily_cutoff_time', dto.cutoffTime);
    }
    if (dto.dailyCapacity != null) {
      this.store.setSystemConfig('daily_capacity_limit', dto.dailyCapacity);
    }
    if (dto.maxFailedAttempts != null) {
      this.store.setSystemConfig('max_failed_attempts', dto.maxFailedAttempts);
    }
    if (dto.minStopsPerBatch != null) {
      this.store.setSystemConfig('min_stops_per_batch', dto.minStopsPerBatch);
    }
    if (dto.maxStopsPerBatch != null) {
      this.store.setSystemConfig('max_stops_per_batch', dto.maxStopsPerBatch);
    }
    if (dto.dbscanEpsKm != null) {
      this.store.setSystemConfig('dbscan_eps_km', dto.dbscanEpsKm);
    }
    if (dto.dbscanMinSamples != null) {
      this.store.setSystemConfig('dbscan_min_samples', dto.dbscanMinSamples);
    }
    if (dto.gpsRetentionHours != null) {
      this.store.setSystemConfig('gps_retention_hours', dto.gpsRetentionHours);
    }
    return this.getBusinessSettings();
  }
}
