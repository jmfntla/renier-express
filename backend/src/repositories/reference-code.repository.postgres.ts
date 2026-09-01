import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { ReferenceCodeRepository } from './reference-code.repository';

@Injectable()
export class PostgresReferenceCodeRepository extends ReferenceCodeRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async nextSequence(dateKey: string): Promise<number> {
    // A single statement: the upsert both creates the day's counter and
    // increments it, and RETURNING gives back the value this caller owns.
    // Concurrent callers serialize on the primary key, so no two can be
    // handed the same number.
    const { rows } = await this.pg.query<{ next_value: number }>(
      `INSERT INTO reference_code_counters (date_key, next_value)
       VALUES ($1, 1)
       ON CONFLICT (date_key)
       DO UPDATE SET next_value = reference_code_counters.next_value + 1
       RETURNING next_value`,
      [dateKey],
    );
    return rows[0].next_value;
  }
}
