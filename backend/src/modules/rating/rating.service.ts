import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { getCurrentTestRunId } from '../../common/request-context';
import { OrderRepository } from '../../repositories/order.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { RatingRepository } from '../../repositories/rating.repository';
import { Profile, Rating } from '../../store/types';
import { CreateRatingDto } from './dto/create-rating.dto';

export interface RiderRatingSummary {
  riderId: string;
  average: number;
  count: number;
}

@Injectable()
export class RatingService {
  constructor(
    private readonly ratings: RatingRepository,
    private readonly orders: OrderRepository,
    private readonly pods: ProofOfDeliveryRepository,
  ) {}

  async getForOrder(
    user: Profile,
    orderId: string,
  ): Promise<Rating | undefined> {
    // Enforce object-level authorization: a member may only read the rating of
    // an order they sent. Admins may read any. Return 404 (not 403) on mismatch
    // so order IDs cannot be enumerated for existence.
    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }
    if (user.role !== 'admin' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }
    return this.ratings.getForOrder(orderId);
  }

  async rateBooking(user: Profile, orderId: string, dto: CreateRatingDto) {
    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }
    if (order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }
    if (order.currentStatus !== 'delivered') {
      throw new BadRequestException(
        'Only delivered bookings can be rated',
      );
    }

    const existing = await this.ratings.getForOrder(orderId);
    if (existing) {
      throw new BadRequestException('This booking has already been rated');
    }

    const pod = await this.pods.getForOrder(orderId);
    if (!pod?.riderId) {
      throw new BadRequestException(
        'No delivering rider is recorded for this booking yet',
      );
    }

    return this.ratings.create({
      testRunId: getCurrentTestRunId(),
      orderId,
      riderId: pod.riderId,
      byProfileId: user.id,
      stars: dto.stars,
      comment: dto.comment,
    });
  }

  async getRiderSummary(riderId: string): Promise<RiderRatingSummary> {
    const ratings = await this.ratings.listForRider(riderId);
    const count = ratings.length;
    const average =
      count === 0
        ? 0
        : Math.round(
            (ratings.reduce((sum, rating) => sum + rating.stars, 0) / count) *
              100,
          ) / 100;
    return { riderId, average, count };
  }
}
