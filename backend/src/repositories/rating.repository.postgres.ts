import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { Rating } from '../store/types';
import { CreateRatingInput, RatingRepository } from './rating.repository';

interface RatingRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  rider_id: string;
  by_profile_id: string;
  stars: number;
  comment: string | null;
  created_at: string;
}

function rowToRating(row: RatingRow): Rating {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    riderId: row.rider_id,
    byProfileId: row.by_profile_id,
    stars: row.stars,
    comment: row.comment ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresRatingRepository extends RatingRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async getForOrder(orderId: string): Promise<Rating | undefined> {
    const { rows } = await this.pg.query<RatingRow>(
      'SELECT * FROM ratings WHERE order_id = $1',
      [orderId],
    );
    return rows[0] ? rowToRating(rows[0]) : undefined;
  }

  async listForRider(riderId: string): Promise<Rating[]> {
    const { rows } = await this.pg.query<RatingRow>(
      'SELECT * FROM ratings WHERE rider_id = $1 ORDER BY created_at DESC',
      [riderId],
    );
    return rows.map(rowToRating);
  }

  async create(input: CreateRatingInput): Promise<Rating> {
    const { rows } = await this.pg.query<RatingRow>(
      `INSERT INTO ratings (test_run_id, order_id, rider_id, by_profile_id, stars, comment)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.orderId,
        input.riderId,
        input.byProfileId,
        input.stars,
        input.comment ?? null,
      ],
    );
    return rowToRating(rows[0]);
  }
}
