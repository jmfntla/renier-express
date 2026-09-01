import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { toDateKey } from '../postgres/pg-helpers';
import { Remittance } from '../store/types';
import {
  CreateRemittanceInput,
  RemittanceRepository,
} from './remittance.repository';

interface RemittanceRow {
  id: string;
  test_run_id: string | null;
  rider_id: string;
  amount_php: number;
  remitted_on: string | Date;
  recorded_by: string;
  note: string | null;
  created_at: string;
}

function rowToRemittance(row: RemittanceRow): Remittance {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    riderId: row.rider_id,
    amountPhp: row.amount_php,
    remittedOn: toDateKey(row.remitted_on),
    recordedBy: row.recorded_by,
    note: row.note ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresRemittanceRepository extends RemittanceRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateRemittanceInput): Promise<Remittance> {
    const { rows } = await this.pg.query<RemittanceRow>(
      `INSERT INTO remittances
         (rider_id, test_run_id, amount_php, remitted_on, recorded_by, note)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [
        input.riderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.amountPhp,
        input.remittedOn,
        input.recordedBy,
        input.note ?? null,
      ],
    );
    return rowToRemittance(rows[0]);
  }

  async listForRider(riderId: string): Promise<Remittance[]> {
    const { rows } = await this.pg.query<RemittanceRow>(
      'SELECT * FROM remittances WHERE rider_id = $1 ORDER BY remitted_on DESC, created_at DESC',
      [riderId],
    );
    return rows.map(rowToRemittance);
  }

  async totalsByRider(): Promise<Record<string, number>> {
    // Aggregated in Postgres rather than by loading every remittance row.
    const { rows } = await this.pg.query<{ rider_id: string; total: number }>(
      'SELECT rider_id, SUM(amount_php)::numeric AS total FROM remittances GROUP BY rider_id',
    );
    return Object.fromEntries(rows.map((row) => [row.rider_id, row.total]));
  }
}
