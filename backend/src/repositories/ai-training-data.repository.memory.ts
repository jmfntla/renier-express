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

  create(input: CreateAiTrainingDataInput): Promise<AiTrainingData> {
    return Promise.resolve(
      this.store.addAiTrainingData(withRequestTestRunId(input)),
    );
  }
}
