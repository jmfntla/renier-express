import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import {
  ArchiveUnlock,
  ArchiveUnlockRepository,
  CreateArchiveUnlockInput,
} from './archive-unlock.repository';

interface Row {
  id: string;
  order_id: string;
  admin_id: string;
  reason: string;
  outcome: ArchiveUnlock['outcome'];
  created_at: string;
}

function map(row: Row): ArchiveUnlock {
  return {
    id: row.id,
    orderId: row.order_id,
    adminId: row.admin_id,
    reason: row.reason,
    outcome: row.outcome,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresArchiveUnlockRepository extends ArchiveUnlockRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateArchiveUnlockInput): Promise<ArchiveUnlock> {
    const { rows } = await this.pg.query<Row>(
      `INSERT INTO archive_unlocks (order_id, admin_id, reason, outcome)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [input.orderId, input.adminId, input.reason, input.outcome],
    );
    return map(rows[0]);
  }

  async listForOrder(orderId: string): Promise<ArchiveUnlock[]> {
    const { rows } = await this.pg.query<Row>(
      `SELECT * FROM archive_unlocks
        WHERE order_id = $1
        ORDER BY created_at DESC, id DESC`,
      [orderId],
    );
    return rows.map(map);
  }
}
