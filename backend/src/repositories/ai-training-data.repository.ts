import { AiTrainingData } from '../store/types';

export type CreateAiTrainingDataInput = Omit<
  AiTrainingData,
  'id' | 'createdAt'
>;

export abstract class AiTrainingDataRepository {
  abstract list(): Promise<AiTrainingData[]>;
  abstract count(): Promise<number>;
  abstract create(input: CreateAiTrainingDataInput): Promise<AiTrainingData>;
}
