import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { AiTrainingData } from '../store/types';
import {
  AiTrainingDataRepository,
  CreateAiTrainingDataInput,
} from './ai-training-data.repository';

@Injectable()
export class InMemoryAiTrainingDataRepository extends AiTrainingDataRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  list(): Promise<AiTrainingData[]> {
    return Promise.resolve(this.store.listAiTrainingData());
  }

  count(): Promise<number> {
    return Promise.resolve(this.store.listAiTrainingData().length);
  }

  countDistinctBookingDates(): Promise<number> {
    const dates = new Set(
      this.store
        .listAiTrainingData()
        .map((row) => row.bookingDate)
        .filter((date) => date && date.trim().length > 0),
    );
    return Promise.resolve(dates.size);
  }

  deleteByOrderIdPrefix(prefix: string): Promise<number> {
    return Promise.resolve(
      this.store.removeAiTrainingDataByOrderIdPrefix(prefix),
    );
  }

  create(input: CreateAiTrainingDataInput): Promise<AiTrainingData> {
    return Promise.resolve(
      this.store.addAiTrainingData(withRequestTestRunId(input)),
    );
  }
}
