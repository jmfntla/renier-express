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
   * Removes every row whose `orderId` starts with `prefix`, and reports how
   * many went. Used by the dataset seeder to clear a previous copy of the
   * bundled rows — which carry synthetic `seed-…` labels — before writing a
   * new one, so re-seeding converges on exactly one copy instead of stacking
   * duplicates. Live rows store a real order UUID and never match.
   */
  abstract deleteByOrderIdPrefix(prefix: string): Promise<number>;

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
