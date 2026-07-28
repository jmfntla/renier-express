import { Injectable } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { Rating } from '../store/types';
import { CreateRatingInput, RatingRepository } from './rating.repository';

@Injectable()
export class InMemoryRatingRepository extends RatingRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  getForOrder(orderId: string): Promise<Rating | undefined> {
    return Promise.resolve(this.store.getRatingForOrder(orderId));
  }

  listForRider(riderId: string): Promise<Rating[]> {
    return Promise.resolve(this.store.listRatingsForRider(riderId));
  }

  create(input: CreateRatingInput): Promise<Rating> {
    return Promise.resolve(this.store.createRating(input));
  }
}
