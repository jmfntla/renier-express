import { Injectable, NotFoundException } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { getCurrentTestRunId } from '../common/request-context';
import { DeletionRequest, DeletionRequestStatus } from '../store/types';
import {
  DeletionRequestRepository,
  CreateDeletionRequestInput,
  DecideDeletionRequestInput,
} from './deletion-request.repository';
interface Row {
  id: string;
  profile_id: string;
  reason: string | null;
  status: DeletionRequestStatus;
  requested_at: string;
  decided_at: string | null;
  decided_by: string | null;
  decision_note: string | null;
  test_run_id: string | null;
}
function map(row: Row): DeletionRequest {
  return {
    id: row.id,
    profileId: row.profile_id,
    reason: row.reason,
    status: row.status,
    requestedAt: row.requested_at,
    decidedAt: row.decided_at,
    decidedBy: row.decided_by,
    decisionNote: row.decision_note,
    testRunId: row.test_run_id ?? undefined,
  };
}
@Injectable()
export class PostgresDeletionRequestRepository extends DeletionRequestRepository {
  constructor(private readonly pg: PgService) {
    super();
  }
  async listForProfile(profileId: string) {
    const { rows } = await this.pg.query<Row>(
      'SELECT * FROM deletion_requests WHERE profile_id=$1 ORDER BY requested_at',
      [profileId],
    );
    return rows.map(map);
  }
  async list() {
    const { rows } = await this.pg.query<Row>(
      'SELECT * FROM deletion_requests ORDER BY requested_at ASC',
    );
    return rows.map(map);
  }
  async getById(id: string) {
    const { rows } = await this.pg.query<Row>(
      'SELECT * FROM deletion_requests WHERE id = $1',
      [id],
    );
    return rows[0] ? map(rows[0]) : undefined;
  }
  async create(input: CreateDeletionRequestInput) {
    const { rows } = await this.pg.query<Row>(
      'INSERT INTO deletion_requests (profile_id, reason, test_run_id, requested_at) VALUES ($1,$2,$3,COALESCE($4::timestamptz,now())) RETURNING *',
      [
        input.profileId,
        input.reason,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.requestedAt ?? null,
      ],
    );
    return map(rows[0]);
  }
  async decide(id: string, patch: DecideDeletionRequestInput) {
    const { rows } = await this.pg.query<Row>(
      'UPDATE deletion_requests SET status=$2, decided_at=$3, decided_by=$4, decision_note=$5 WHERE id=$1 RETURNING *',
      [id, patch.status, patch.decidedAt, patch.decidedBy, patch.decisionNote],
    );
    if (!rows[0]) throw new NotFoundException('Deletion request not found');
    return map(rows[0]);
  }
}
