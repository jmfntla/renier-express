import { randomUUID } from 'crypto';
import { PgService } from '../../src/postgres/pg.service';
import { CreateProfileInput } from '../../src/repositories/profile.repository';
import { CreateOrderInput } from '../../src/repositories/order.repository';

/**
 * Shared plumbing for the Postgres integration suite.
 *
 * These tests exist because every jest suite under `src/` runs against the
 * in-memory repositories, leaving the Postgres mappers — the layer where the
 * node-postgres driver's runtime types meet the domain types — completely
 * unexercised. That gap is what let `GET /admin/members` ship a 500.
 */
export function createPgService(): PgService {
  return new PgService();
}

/** Empties every table, keeping the applied-migration ledger. */
export async function truncateAll(pg: PgService): Promise<void> {
  const { rows } = await pg.query<{ tablename: string }>(
    `SELECT tablename FROM pg_tables
     WHERE schemaname = 'public' AND tablename <> 'schema_migrations'`,
  );
  if (rows.length === 0) {
    return;
  }
  const tables = rows.map((row) => `"${row.tablename}"`).join(', ');
  await pg.query(`TRUNCATE ${tables} RESTART IDENTITY CASCADE`);
}

export async function closePg(pg: PgService): Promise<void> {
  await pg.onModuleDestroy();
}

/** A profile row good enough to hang orders off. */
export function memberInput(
  overrides: Partial<CreateProfileInput> = {},
): CreateProfileInput {
  // profiles.auth_id is UUID, so it has to be real hex — a base36 string is
  // not, and Postgres rejects it outright.
  const unique = randomUUID();
  return {
    authId: unique,
    role: 'member' as const,
    fullName: 'Integration Member',
    contactNumber: '09170000001',
    email: `member-${unique}@example.test`,
    registrationStatus: 'approved' as const,
    isActive: true,
    ...overrides,
  };
}

/** An order row good enough to exercise the mapper end to end. */
export function orderInput(
  senderId: string,
  overrides: Partial<CreateOrderInput> = {},
): CreateOrderInput {
  const unique = Math.random().toString(36).slice(2, 10).toUpperCase();
  return {
    referenceCode: `RE-TEST-${unique}`,
    senderId,
    recipientName: 'Integration Recipient',
    recipientContact: '09170000002',
    pickupAddress: '123 Quezon Ave, QC',
    pickupLatitude: 14.6349,
    pickupLongitude: 121.0312,
    dropoffAddress: '456 Ayala Ave, Makati',
    dropoffLatitude: 14.5547,
    dropoffLongitude: 121.0244,
    preferredPickupDate: '2026-09-07',
    preferredDeliveryDate: '2026-09-08',
    itemDescription: 'Integration parcel',
    paymentOnDelivery: false,
    assignedHub: 'makati' as const,
    currentStatus: 'confirmed' as const,
    failedAttemptCount: 0,
    ...overrides,
  };
}
