import { Injectable } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import {
  earliestBookablePickupDate,
  isPastDailyCutoff,
} from '../../common/utils/booking-cutoff';
import { UpdateSettingsDto } from './dto/update-settings.dto';

export interface BusinessSettings {
  deliveryFeePhp: number;
  riderCommissionPhp: number;
  cutoffTime: string;
  dailyCapacity: number;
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
  constructor(private readonly store: AppStore) {}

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

  getBusinessSettings(): BusinessSettings {
    const cutoffTime = this.getCutoffTime();
    return {
      deliveryFeePhp: this.getDeliveryFeePhp(),
      riderCommissionPhp: this.getRiderCommissionPhp(),
      cutoffTime,
      dailyCapacity: this.getDailyCapacity(),
      isPastCutoff: isPastDailyCutoff(cutoffTime),
      earliestBookablePickupDate: earliestBookablePickupDate(cutoffTime),
    };
  }

  updateBusinessSettings(dto: UpdateSettingsDto): BusinessSettings {
    if (dto.deliveryFeePhp != null) {
      this.store.setSystemConfig('delivery_fee_php', dto.deliveryFeePhp);
    }
    if (dto.riderCommissionPhp != null) {
      this.store.setSystemConfig('rider_commission_php', dto.riderCommissionPhp);
    }
    if (dto.cutoffTime != null) {
      this.store.setSystemConfig('daily_cutoff_time', dto.cutoffTime);
    }
    if (dto.dailyCapacity != null) {
      this.store.setSystemConfig('daily_capacity_limit', dto.dailyCapacity);
    }
    return this.getBusinessSettings();
  }
}
