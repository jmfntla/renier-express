import { Rating } from '../store/types';

export type CreateRatingInput = Omit<Rating, 'id' | 'createdAt'>;

export abstract class RatingRepository {
  abstract getForOrder(orderId: string): Promise<Rating | undefined>;
  abstract listForRider(riderId: string): Promise<Rating[]>;
  abstract create(input: CreateRatingInput): Promise<Rating>;
}
