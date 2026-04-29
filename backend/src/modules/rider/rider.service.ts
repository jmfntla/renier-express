import { Injectable, NotFoundException } from '@nestjs/common';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';

const RATE_PER_DELIVERY_PHP = 50;

@Injectable()
export class RiderService {
  constructor(
    private readonly riderProfiles: RiderProfileRepository,
    private readonly batches: BatchRepository,
    private readonly stops: StopRepository,
    private readonly orders: OrderRepository,
  ) {}

  async getEarnings(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const allBatches = await this.batches.listForRider(rider.id);
    const batchIds = new Set(allBatches.map((b) => b.id));
    const allStops = await this.stops.list();

    const completedDeliveryStops = allStops.filter(
      (s) =>
        s.type === 'delivery' &&
        s.isCompleted &&
        s.batchId != null &&
        batchIds.has(s.batchId),
    );

    const today = new Date().toISOString().slice(0, 10);
    const todayStops = completedDeliveryStops.filter(
      (s) => s.completedAt?.startsWith(today),
    );

    const last7Days = Array.from({ length: 7 }, (_, i) => {
      const d = new Date();
      d.setDate(d.getDate() - (6 - i));
      return d.toISOString().slice(0, 10);
    });

    const history = last7Days.map((date) => {
      const count = completedDeliveryStops.filter(
        (s) => s.completedAt?.startsWith(date),
      ).length;
      return {
        date,
        completed: count,
        earnings_php: count * RATE_PER_DELIVERY_PHP,
      };
    });

    return {
      total_completed: completedDeliveryStops.length,
      total_earnings_php: completedDeliveryStops.length * RATE_PER_DELIVERY_PHP,
      today_completed: todayStops.length,
      today_earnings_php: todayStops.length * RATE_PER_DELIVERY_PHP,
      history,
    };
  }
}
