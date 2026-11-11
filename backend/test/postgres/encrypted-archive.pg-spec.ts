import { randomBytes } from 'crypto';
import { ConfigService } from '@nestjs/config';
import { PgService } from '../../src/postgres/pg.service';
import { AppStore } from '../../src/store/app.store';
import { ClockService } from '../../src/common/clock/clock.service';
import { ArchiveCipher } from '../../src/common/crypto/archive-cipher';
import { PostgresUnitOfWork } from '../../src/repositories/unit-of-work.postgres';
import { PostgresSystemConfigRepository } from '../../src/repositories/system-config.repository.postgres';
import { PostgresNotificationRepository } from '../../src/repositories/notification.repository.postgres';
import { PostgresAuthCodeRepository } from '../../src/repositories/auth-code.repository.postgres';
import { PostgresDeviceTokenRepository } from '../../src/repositories/device-token.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { PostgresStopRepository } from '../../src/repositories/stop.repository.postgres';
import { PostgresOrderStatusHistoryRepository } from '../../src/repositories/order-status-history.repository.postgres';
import { PostgresProofOfDeliveryRepository } from '../../src/repositories/proof-of-delivery.repository.postgres';
import { PostgresProofOfPickupRepository } from '../../src/repositories/proof-of-pickup.repository.postgres';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresRiderProfileRepository } from '../../src/repositories/rider-profile.repository.postgres';
import { PostgresEncryptedArchiveRepository } from '../../src/repositories/encrypted-archive.repository.postgres';
import { PostgresArchiveUnlockRepository } from '../../src/repositories/archive-unlock.repository.postgres';
import { UploadService } from '../../src/modules/upload/upload.service';
import { RetentionService } from '../../src/modules/retention/retention.service';
import {
  detachJournalTriggers,
  openRestorePoint,
  rollbackRestorePoint,
} from '../../src/modules/simulation/restore-point';
import { teardownSeededRun } from '../../src/modules/simulation/teardown';
import {
  closePg,
  createPgService,
  memberInput,
  orderInput,
  truncateAll,
} from './harness';

const OLD = '2000-01-01T00:00:00Z';
const NOW = new Date('2030-01-01T00:00:00Z');
const NEW = '2029-12-31T23:59:59Z';
const KEY = Buffer.alloc(32, 9).toString('base64');

/**
 * The archive only matters if the original survives the real SQL path: the
 * row locks, the transaction that ties the archive insert to the overwrite,
 * the bytea columns and the simulation journal. None of that runs in memory
 * mode.
 */
describe('Encrypted booking archive over Postgres', () => {
  let pg: PgService;
  let cipher: ArchiveCipher;
  let service: RetentionService;
  let archives: PostgresEncryptedArchiveRepository;
  let unlocks: PostgresArchiveUnlockRepository;
  let orders: PostgresOrderRepository;
  let stops: PostgresStopRepository;
  let history: PostgresOrderStatusHistoryRepository;
  let pod: PostgresProofOfDeliveryRepository;
  let pickup: PostgresProofOfPickupRepository;
  let upload: UploadService;
  let deleteObject: jest.SpyInstance;
  let makeService: (c: ArchiveCipher) => RetentionService;

  beforeAll(() => {
    pg = createPgService();
  });
  beforeEach(async () => {
    await detachJournalTriggers(pg);
    await truncateAll(pg);
    const store = new AppStore();
    const config = new ConfigService({ PERSISTENCE_MODE: 'postgres' });
    const clock = new ClockService(store);
    jest.spyOn(clock, 'realNow').mockReturnValue(NOW);
    cipher = new ArchiveCipher(
      new ConfigService({ ARCHIVE_ENCRYPTION_KEY: KEY }),
    );
    archives = new PostgresEncryptedArchiveRepository(pg);
    unlocks = new PostgresArchiveUnlockRepository(pg);
    orders = new PostgresOrderRepository(pg);
    stops = new PostgresStopRepository(pg);
    history = new PostgresOrderStatusHistoryRepository(pg);
    pod = new PostgresProofOfDeliveryRepository(pg);
    pickup = new PostgresProofOfPickupRepository(pg);
    upload = new UploadService(config);
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(true);
    deleteObject = jest
      .spyOn(upload, 'deleteRetentionObject')
      .mockResolvedValue();
    makeService = (c) =>
      new RetentionService(
        store,
        clock,
        config,
        pg,
        new PostgresUnitOfWork(pg),
        new PostgresNotificationRepository(pg),
        new PostgresAuthCodeRepository(pg),
        new PostgresDeviceTokenRepository(pg),
        pod,
        pickup,
        orders,
        stops,
        history,
        upload,
        new PostgresSystemConfigRepository(pg),
        c,
        archives,
      );
    service = makeService(cipher);
  });
  afterEach(async () => {
    await detachJournalTriggers(pg);
    jest.restoreAllMocks();
  });
  afterAll(async () => {
    await closePg(pg);
  });

  async function seed(testRunId?: string) {
    const profiles = new PostgresProfileRepository(pg);
    const member = await profiles.create(memberInput({ testRunId }));
    const riderProfile = await profiles.create(memberInput({ role: 'rider' }));
    const rider = await new PostgresRiderProfileRepository(pg).create({
      profileId: riderProfile.id,
      coverageZone: ['makati'],
    });
    const order = await orders.create(
      orderInput(member.id, {
        currentStatus: 'delivered',
        recipientId: member.id,
        recipientName: 'Maria Santos',
        recipientContact: '09171234567',
        pickupAddress: '12 Kalayaan Ave, Quezon City',
        dropoffAddress: '88 Paseo de Roxas, Makati',
        pickupLatitude: 14.634917,
        pickupLongitude: 121.031245,
        dropoffLatitude: 14.554731,
        dropoffLongitude: 121.024402,
        itemDescription: 'Birthday cake',
        handlingNotes: 'Keep cold',
        cancellationReason: 'Changed mind',
        testRunId,
      }),
    );
    const pickupStop = await stops.create({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2000-01-01',
      address: '12 Kalayaan Ave, Quezon City',
      latitude: 14.634917,
      longitude: 121.031245,
      contactName: 'Jose Cruz',
      contactNumber: '09170000011',
      assignedHub: 'makati',
      isCompleted: true,
      isPriority: false,
    });
    const deliveryStop = await stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2000-01-01',
      address: '88 Paseo de Roxas, Makati',
      latitude: 14.554731,
      longitude: 121.024402,
      contactName: 'Maria Santos',
      contactNumber: '09171234567',
      assignedHub: 'makati',
      isCompleted: true,
      riderRemarks: 'Left with guard',
      isPriority: false,
    });
    const placed = await history.create({
      orderId: order.id,
      toStatus: 'order_placed',
    });
    const delivered = await history.create({
      orderId: order.id,
      toStatus: 'delivered',
      remarks: 'Recipient asked to call first',
    });
    const proof = await pod.create({
      orderId: order.id,
      stopId: deliveryStop.id,
      riderId: rider.id,
      photoPath: 'pod.jpg',
      signaturePath: 'sig.png',
      remarks: 'Signed by guard',
      capturedAt: OLD,
      latitude: 14.554799,
      longitude: 121.024499,
      paymentStatus: 'paid',
      amountCollected: 100,
    });
    const pickupProof = await pickup.create({
      orderId: order.id,
      stopId: pickupStop.id,
      riderId: rider.id,
      photoPath: 'pickup.jpg',
      remarks: 'Sealed box',
      capturedAt: OLD,
      latitude: 14.634999,
      longitude: 121.031299,
    });
    await pg.query('UPDATE orders SET created_at = $2 WHERE id = $1', [
      order.id,
      OLD,
    ]);
    // Evidence starts inside its retention window; ageEvidence() moves it out.
    await setEvidenceCreatedAt(order.id, NEW);
    return {
      member,
      order,
      pickupStop,
      deliveryStop,
      placed,
      delivered,
      proof,
      pickupProof,
    };
  }

  async function setEvidenceCreatedAt(orderId: string, at: string) {
    for (const table of ['proof_of_delivery', 'proof_of_pickup'])
      await pg.query(
        `UPDATE ${table} SET created_at = $2 WHERE order_id = $1`,
        [orderId, at],
      );
  }
  function ageEvidence(orderId: string) {
    return setEvidenceCreatedAt(orderId, OLD);
  }

  async function opened(orderId: string) {
    const entries = await archives.listForOrder(orderId);
    return Object.fromEntries(
      entries.map((entry) => [
        entry.subjectType,
        cipher.open(entry.subjectType, entry.subjectId, entry, entry.orderId),
      ]),
    );
  }

  it('seals the exact originals in the same transaction, then overwrites them', async () => {
    const f = await seed();
    await service.update({ enabled: true });
    const result = await service.run();
    expect(result.classes.orders).toMatchObject({ anonymized: 1, failed: 0 });

    const anonymized = await orders.getById(f.order.id);
    expect(anonymized).toMatchObject({
      recipientName: 'Anonymized',
      recipientContact: '',
      pickupLatitude: 14.63,
      dropoffLongitude: 121.02,
    });
    expect(anonymized?.recipientId).toBeUndefined();

    // Proof remarks were still present when the order was anonymized here
    // (evidence is newer than its cutoff), so the order entry carries them.
    expect(await opened(f.order.id)).toEqual({
      order: {
        order: {
          recipientName: 'Maria Santos',
          recipientContact: '09171234567',
          recipientId: f.member.id,
          pickupAddress: '12 Kalayaan Ave, Quezon City',
          dropoffAddress: '88 Paseo de Roxas, Makati',
          pickupLatitude: 14.634917,
          pickupLongitude: 121.031245,
          dropoffLatitude: 14.554731,
          dropoffLongitude: 121.024402,
          itemDescription: 'Birthday cake',
          handlingNotes: 'Keep cold',
          cancellationReason: 'Changed mind',
        },
        stops: expect.arrayContaining<unknown>([
          {
            stopId: f.pickupStop.id,
            stopType: 'pickup',
            contactName: 'Jose Cruz',
            contactNumber: '09170000011',
            address: '12 Kalayaan Ave, Quezon City',
            riderRemarks: null,
            latitude: 14.634917,
            longitude: 121.031245,
          },
          {
            stopId: f.deliveryStop.id,
            stopType: 'delivery',
            contactName: 'Maria Santos',
            contactNumber: '09171234567',
            address: '88 Paseo de Roxas, Makati',
            riderRemarks: 'Left with guard',
            latitude: 14.554731,
            longitude: 121.024402,
          },
        ]) as unknown,
        statusHistory: [
          {
            id: f.delivered.id,
            toStatus: 'delivered',
            createdAt: f.delivered.createdAt,
            remarks: 'Recipient asked to call first',
          },
        ],
        proofOfDeliveryRemarks: 'Signed by guard',
        proofOfPickupRemarks: 'Sealed box',
      },
    });
    const { rows } = await pg.query<{ remarks: string | null }>(
      'SELECT remarks FROM proof_of_delivery WHERE id = $1',
      [f.proof.id],
    );
    expect(rows[0].remarks).toBeNull();
  });

  it('seals evidence remarks and exact coordinates before the evidence sweep clears them', async () => {
    const f = await seed();
    await ageEvidence(f.order.id);
    await service.update({ enabled: true });
    const result = await service.run();
    expect(result.classes.evidence.rowsCleared).toBe(2);
    const sealed = await opened(f.order.id);
    expect(sealed.proof_of_delivery).toEqual({
      remarks: 'Signed by guard',
      latitude: 14.554799,
      longitude: 121.024499,
    });
    expect(sealed.proof_of_pickup).toEqual({
      remarks: 'Sealed box',
      latitude: 14.634999,
      longitude: 121.031299,
    });
    expect(sealed.order).toMatchObject({
      proofOfDeliveryRemarks: null,
      proofOfPickupRemarks: null,
    });
    const entries = await archives.listForOrder(f.order.id);
    expect(
      entries.find((entry) => entry.subjectType === 'proof_of_delivery')
        ?.subjectId,
    ).toBe(f.proof.id);
    const { rows } = await pg.query<{
      remarks: string | null;
      latitude: number | null;
    }>('SELECT remarks, latitude FROM proof_of_pickup WHERE id = $1', [
      f.pickupProof.id,
    ]);
    expect(rows[0]).toEqual({ remarks: null, latitude: null });
  });

  it.each([
    [
      'stops',
      () => jest.spyOn(PostgresStopRepository.prototype, 'anonymizeForOrders'),
    ],
    [
      'orders',
      () => jest.spyOn(PostgresOrderRepository.prototype, 'anonymizeBatch'),
    ],
  ])(
    'a failure after the archive insert (%s overwrite) rolls back the archive and every original',
    async (_label, spy) => {
      const f = await seed();
      spy().mockRejectedValue(new Error('overwrite failed'));
      await service.update({ enabled: true });
      const result = await service.run();
      expect(result.classes.orders.anonymized).toBe(0);
      expect(result.classes.orders.failed).toBeGreaterThan(0);
      expect(await archives.existsForOrder(f.order.id)).toBe(false);
      const order = await orders.getById(f.order.id);
      expect(order).toMatchObject({
        recipientName: 'Maria Santos',
        pickupLatitude: 14.634917,
        handlingNotes: 'Keep cold',
      });
      expect(order?.anonymizedAt).toBeUndefined();
      const stop = await stops.getById(f.deliveryStop.id);
      expect(stop).toMatchObject({
        contactName: 'Maria Santos',
        riderRemarks: 'Left with guard',
      });
      const { rows } = await pg.query<{ remarks: string | null }>(
        'SELECT remarks FROM order_status_history WHERE id = $1',
        [f.delivered.id],
      );
      expect(rows[0].remarks).toBe('Recipient asked to call first');
    },
  );

  it('without a key skips orders and evidence and writes nothing', async () => {
    const f = await seed();
    await ageEvidence(f.order.id);
    service = makeService(new ArchiveCipher(new ConfigService({})));
    await service.update({ enabled: true });
    const result = await service.run();
    expect(result.classes.orders.skippedReason).toBe('archive_key_missing');
    expect(result.classes.evidence.skippedReason).toBe('archive_key_missing');
    expect(result.classes.notifications.skippedReason).toBeUndefined();
    expect(deleteObject).not.toHaveBeenCalled();
    expect(await archives.existsForOrder(f.order.id)).toBe(false);
    expect((await orders.getById(f.order.id))?.recipientName).toBe(
      'Maria Santos',
    );
    const stored = await new PostgresSystemConfigRepository(pg).getMany([
      'retention_last_run',
    ]);
    expect(stored.retention_last_run).toMatchObject({
      classes: {
        orders: { skippedReason: 'archive_key_missing' },
        evidence: { skippedReason: 'archive_key_missing' },
      },
    });
  });

  it('round-trips every column and keeps the first entry on conflict', async () => {
    const f = await seed();
    const entry = {
      subjectType: 'order' as const,
      subjectId: f.order.id,
      orderId: f.order.id,
      keyId: 'k-roundtrip',
      nonce: randomBytes(12),
      ciphertext: randomBytes(57),
      authTag: randomBytes(16),
    };
    expect(await archives.existsForOrder(f.order.id)).toBe(false);
    await archives.insertIfAbsent(entry);
    await archives.insertIfAbsent({
      ...entry,
      keyId: 'k-second',
      ciphertext: randomBytes(5),
    });
    const [stored, ...rest] = await archives.listForOrder(f.order.id);
    expect(rest).toEqual([]);
    expect(stored).toEqual({
      ...entry,
      id: expect.any(String) as string,
      createdAt: expect.any(String) as string,
    });
    expect(Buffer.isBuffer(stored.nonce)).toBe(true);
    expect(new Date(stored.createdAt).toISOString()).toBe(stored.createdAt);
    expect(await archives.existsForOrder(f.order.id)).toBe(true);

    const admin = await new PostgresProfileRepository(pg).create(
      memberInput({ role: 'admin' }),
    );
    const first = await unlocks.create({
      orderId: f.order.id,
      adminId: admin.id,
      reason: 'Dispute about the drop-off',
      outcome: 'failed',
    });
    expect(first).toEqual({
      id: expect.any(String) as string,
      orderId: f.order.id,
      adminId: admin.id,
      reason: 'Dispute about the drop-off',
      outcome: 'failed',
      createdAt: expect.any(String) as string,
    });
    const second = await unlocks.create({
      orderId: f.order.id,
      adminId: admin.id,
      reason: 'Second look at the dispute',
      outcome: 'opened',
    });
    await pg.query('UPDATE archive_unlocks SET created_at = $2 WHERE id = $1', [
      first.id,
      '2001-01-01T00:00:00Z',
    ]);
    expect((await unlocks.listForOrder(f.order.id)).map((u) => u.id)).toEqual([
      second.id,
      first.id,
    ]);
  });

  it('rejects an unknown subject type and an order that does not exist', async () => {
    const f = await seed();
    const sealed = cipher.seal('order', f.order.id, {}, f.order.id);
    await expect(
      pg.query(
        `INSERT INTO encrypted_archives
           (subject_type, subject_id, order_id, key_id, nonce, ciphertext, auth_tag)
         VALUES ('photo', $1, $1, 'k1', $2, $3, $4)`,
        [f.order.id, sealed.nonce, sealed.ciphertext, sealed.authTag],
      ),
    ).rejects.toThrow(/check constraint/);
    await expect(
      archives.insertIfAbsent({
        subjectType: 'order',
        subjectId: f.member.id,
        orderId: f.member.id,
        ...sealed,
      }),
    ).rejects.toThrow(/foreign key/);
  });

  it('a restore point rollback removes archive and unlock rows created after it and keeps earlier ones', async () => {
    const f = await seed();
    const other = await orders.create(orderInput(f.member.id));
    await archives.insertIfAbsent({
      subjectType: 'order',
      subjectId: f.order.id,
      orderId: f.order.id,
      ...cipher.seal('order', f.order.id, { before: true }, f.order.id),
    });
    const admin = await new PostgresProfileRepository(pg).create(
      memberInput({ role: 'admin' }),
    );

    const point = await openRestorePoint(pg, 'archive spec', 'spec', 0);
    await archives.insertIfAbsent({
      subjectType: 'order',
      subjectId: other.id,
      orderId: other.id,
      ...cipher.seal('order', other.id, { during: true }, other.id),
    });
    await archives.insertIfAbsent({
      subjectType: 'proof_of_delivery',
      subjectId: f.proof.id,
      orderId: f.order.id,
      ...cipher.seal(
        'proof_of_delivery',
        f.proof.id,
        { during: true },
        f.order.id,
      ),
    });
    await unlocks.create({
      orderId: f.order.id,
      adminId: admin.id,
      reason: 'Opened inside the window',
      outcome: 'opened',
    });
    const { rows: journaled } = await pg.query<{ table_name: string }>(
      `SELECT DISTINCT table_name FROM simulation_journal
        WHERE table_name IN ('encrypted_archives', 'archive_unlocks')
        ORDER BY table_name`,
    );
    expect(journaled.map((row) => row.table_name)).toEqual([
      'archive_unlocks',
      'encrypted_archives',
    ]);

    await rollbackRestorePoint(pg, point.id, 'spec');

    expect(await archives.existsForOrder(other.id)).toBe(false);
    const remaining = await archives.listForOrder(f.order.id);
    expect(remaining.map((entry) => entry.subjectType)).toEqual(['order']);
    expect(cipher.open('order', f.order.id, remaining[0], f.order.id)).toEqual({
      before: true,
    });
    expect(await unlocks.listForOrder(f.order.id)).toEqual([]);
  });

  it('tag teardown removes archives and unlocks hanging off seeded orders', async () => {
    const tag = 'archive-teardown-run';
    const f = await seed(tag);
    await archives.insertIfAbsent({
      subjectType: 'order',
      subjectId: f.order.id,
      orderId: f.order.id,
      ...cipher.seal('order', f.order.id, {}, f.order.id),
    });
    const admin = await new PostgresProfileRepository(pg).create(
      memberInput({ role: 'admin' }),
    );
    await unlocks.create({
      orderId: f.order.id,
      adminId: admin.id,
      reason: 'Seeded dispute check',
      outcome: 'opened',
    });
    const counts = await teardownSeededRun(pg, tag);
    expect(counts).toMatchObject({
      encrypted_archives: 1,
      archive_unlocks: 1,
      orders: 1,
    });
    expect(await orders.getById(f.order.id)).toBeUndefined();
  });
});
