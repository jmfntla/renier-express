import { Injectable, NotFoundException } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { InviteLink } from '../store/types';
import {
  CreateInviteLinkInput,
  InviteLinkRepository,
} from './invite-link.repository';

interface InviteLinkRow {
  id: string;
  created_by: string | null;
  token: string;
  expires_at: string;
  used_by: string | null;
  used_at: string | null;
  created_at: string;
}

function rowToInvite(row: InviteLinkRow): InviteLink {
  return {
    id: row.id,
    createdBy: row.created_by ?? '',
    token: row.token,
    expiresAt: row.expires_at,
    usedBy: row.used_by ?? undefined,
    usedAt: row.used_at ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresInviteLinkRepository extends InviteLinkRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateInviteLinkInput): Promise<InviteLink> {
    const { rows } = await this.pg.query<InviteLinkRow>(
      `INSERT INTO invite_links (created_by, token, expires_at, used_by, used_at)
       VALUES ($1,$2,$3,$4,$5) RETURNING *`,
      [
        input.createdBy,
        input.token,
        input.expiresAt,
        input.usedBy ?? null,
        input.usedAt ?? null,
      ],
    );
    return rowToInvite(rows[0]);
  }

  async list(): Promise<InviteLink[]> {
    const { rows } = await this.pg.query<InviteLinkRow>(
      'SELECT * FROM invite_links ORDER BY created_at DESC',
    );
    return rows.map(rowToInvite);
  }

  async findByToken(token: string): Promise<InviteLink | undefined> {
    const { rows } = await this.pg.query<InviteLinkRow>(
      'SELECT * FROM invite_links WHERE token = $1',
      [token],
    );
    return rows[0] ? rowToInvite(rows[0]) : undefined;
  }

  async markUsed(id: string, usedBy: string): Promise<InviteLink> {
    const { rows } = await this.pg.query<InviteLinkRow>(
      `UPDATE invite_links SET used_by = $1, used_at = now() WHERE id = $2 RETURNING *`,
      [usedBy, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Invite not found');
    }
    return rowToInvite(rows[0]);
  }
}
