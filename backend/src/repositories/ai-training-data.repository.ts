import { AiTrainingData } from '../store/types';

export type CreateAiTrainingDataInput = Omit<
  AiTrainingData,
  'id' | 'createdAt'
>;

export abstract class AiTrainingDataRepository {
  abstract list(): Promise<AiTrainingData[]>;
  abstract count(): Promise<number>;
  abstract create(input: CreateAiTrainingDataInput): Promise<AiTrainingData>;

  /**
   * Bulk insert. Default is sequential creates; backends that support a native
   * bulk insert (Supabase) override this for far fewer round-trips.
   */
  async createMany(
    inputs: CreateAiTrainingDataInput[],
  ): Promise<AiTrainingData[]> {
    const out: AiTrainingData[] = [];
    for (const input of inputs) {
      out.push(await this.create(input));
    }
    return out;
  }
}
