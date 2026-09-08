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
   * Number of distinct booking dates on record — the "days of history" figure
   * behind the Prophet status. Counted in the backend rather than derived from
   * list() so the status endpoint never has to page the whole training table.
   */
  abstract countDistinctBookingDates(): Promise<number>;

  /**
   * Bulk insert. Default is sequential creates; backends that support a native
   * bulk insert override this for far fewer round-trips.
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
