import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { ArchiveSubjectType } from '../common/crypto/archive-cipher';
import {
  EncryptedArchive,
  EncryptedArchiveRepository,
  InsertEncryptedArchiveInput,
} from './encrypted-archive.repository';

interface Row {
  id: string;
  subject_type: ArchiveSubjectType;
  subject_id: string;
  order_id: string;
  key_id: string;
  nonce: Buffer;
  ciphertext: Buffer;
  auth_tag: Buffer;
  created_at: string;
}

function map(row: Row): EncryptedArchive {
  return {
    id: row.id,
    subjectType: row.subject_type,
    subjectId: row.subject_id,
    orderId: row.order_id,
    keyId: row.key_id,
    nonce: row.nonce,
    ciphertext: row.ciphertext,
    authTag: row.auth_tag,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresEncryptedArchiveRepository extends EncryptedArchiveRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async insertIfAbsent(entry: InsertEncryptedArchiveInput): Promise<void> {
    await this.pg.query(
      `INSERT INTO encrypted_archives
         (subject_type, subject_id, order_id, key_id, nonce, ciphertext, auth_tag)
       VALUES ($1, $2, $3, $4, $5, $6, $7)
       ON CONFLICT (subject_type, subject_id) DO NOTHING`,
      [
        entry.subjectType,
        entry.subjectId,
        entry.orderId,
        entry.keyId,
        entry.nonce,
        entry.ciphertext,
        entry.authTag,
      ],
    );
  }

  async listForOrder(orderId: string): Promise<EncryptedArchive[]> {
    const { rows } = await this.pg.query<Row>(
      `SELECT * FROM encrypted_archives
        WHERE order_id = $1
        ORDER BY created_at ASC, id ASC`,
      [orderId],
    );
    return rows.map(map);
  }

  async existsForOrder(orderId: string): Promise<boolean> {
    const { rows } = await this.pg.query<{ exists: boolean }>(
      'SELECT EXISTS (SELECT 1 FROM encrypted_archives WHERE order_id = $1) AS exists',
      [orderId],
    );
    return rows[0]?.exists === true;
  }
}
