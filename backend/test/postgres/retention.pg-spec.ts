import { PostgresSystemConfigRepository } from '../../src/repositories/system-config.repository.postgres';
import {
  detachJournalTriggers,
  openRestorePoint,
  releaseRestorePoint,
} from '../../src/modules/simulation/restore-point';
import { ConfigService } from '@nestjs/config';
import { PgService } from '../../src/postgres/pg.service';
import { AppStore } from '../../src/store/app.store';
import { ClockService } from '../../src/common/clock/clock.service';
import { PostgresUnitOfWork } from '../../src/repositories/unit-of-work.postgres';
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
import { UploadService } from '../../src/modules/upload/upload.service';
import { RetentionService } from '../../src/modules/retention/retention.service';
import { ArchiveCipher } from '../../src/common/crypto/archive-cipher';
import { PostgresEncryptedArchiveRepository } from '../../src/repositories/encrypted-archive.repository.postgres';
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

describe('Data retention over Postgres', () => {
  let pg: PgService;
  let store: AppStore;
  let service: RetentionService;
  let orders: PostgresOrderRepository;
  let stops: PostgresStopRepository;
  let history: PostgresOrderStatusHistoryRepository;
  let pod: PostgresProofOfDeliveryRepository;
  let pickup: PostgresProofOfPickupRepository;
  let notifications: PostgresNotificationRepository;
  let codes: PostgresAuthCodeRepository;
  let devices: PostgresDeviceTokenRepository;
  let upload: UploadService;

  beforeAll(() => {
    pg = createPgService();
  });
  beforeEach(async () => {
    await detachJournalTriggers(pg);
    await truncateAll(pg);
    store = new AppStore();
    const config = new ConfigService({ PERSISTENCE_MODE: 'postgres' });
    const clock = new ClockService(store);
    jest.spyOn(clock, 'realNow').mockReturnValue(NOW);
    orders = new PostgresOrderRepository(pg);
    stops = new PostgresStopRepository(pg);
    history = new PostgresOrderStatusHistoryRepository(pg);
    pod = new PostgresProofOfDeliveryRepository(pg);
    pickup = new PostgresProofOfPickupRepository(pg);
    notifications = new PostgresNotificationRepository(pg);
    codes = new PostgresAuthCodeRepository(pg);
    devices = new PostgresDeviceTokenRepository(pg);
    upload = new UploadService(config);
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(true);
    jest.spyOn(upload, 'deleteRetentionObject').mockResolvedValue();
    service = new RetentionService(
      store,
      clock,
      config,
      pg,
      new PostgresUnitOfWork(pg),
      notifications,
      codes,
      devices,
      pod,
      pickup,
      orders,
      stops,
      history,
      upload,
      new PostgresSystemConfigRepository(pg),
      new ArchiveCipher(
        new ConfigService({
          ARCHIVE_ENCRYPTION_KEY: Buffer.alloc(32, 7).toString('base64'),
        }),
      ),
      new PostgresEncryptedArchiveRepository(pg),
    );
  });
  afterEach(async () => {
    await detachJournalTriggers(pg);
    jest.restoreAllMocks();
  });
  afterAll(async () => {
    await closePg(pg);
  });

  async function seed() {
    const profiles = new PostgresProfileRepository(pg);
    const member = await profiles.create(memberInput());
    const riderProfile = await profiles.create(memberInput({ role: 'rider' }));
    const rider = await new PostgresRiderProfileRepository(pg).create({
      profileId: riderProfile.id,
      coverageZone: ['makati'],
    });
    const order = await orders.create(
      orderInput(member.id, {
        currentStatus: 'delivered',
        recipientId: member.id,
        itemPhotoPath: 'item.jpg',
        handlingNotes: 'Private',
        cancellationReason: 'Private',
        totalCollectionAmount: 125,
      }),
    );
    const stop = await stops.create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2000-01-01',
      address: 'Private',
      latitude: 14.5547,
      longitude: 121.0244,
      contactName: 'Private',
      contactNumber: '09',
      assignedHub: 'makati',
      isCompleted: false,
      riderRemarks: 'Private',
      isPriority: false,
    });
    // POD completion uses update(), whose mapper persists these audit fields.
    await stops.update(stop.id, {
      isCompleted: true,
      completedAt: OLD,
      completedByRiderId: rider.id,
      commissionPhp: 50,
    });
    await history.create({
      orderId: order.id,
      toStatus: 'delivered',
      remarks: 'Private',
    });
    await pod.create({
      orderId: order.id,
      stopId: stop.id,
      riderId: rider.id,
      photoPath: 'pod.jpg',
      signaturePath: 'sig.png',
      remarks: 'Private',
      capturedAt: OLD,
      latitude: 14.5547,
      longitude: 121.0244,
      paymentStatus: 'paid',
      amountCollected: 100,
      collectionShortfallReason: 'Short cash',
    });
    await pickup.create({
      orderId: order.id,
      stopId: stop.id,
      riderId: rider.id,
      photoPath: 'pickup.jpg',
      remarks: 'Private',
      capturedAt: OLD,
      latitude: 14.5547,
      longitude: 121.0244,
    });
    await pg.query(
      'UPDATE proof_of_delivery SET created_at = $2 WHERE order_id = $1',
      [order.id, OLD],
    );
    await pg.query(
      'UPDATE proof_of_pickup SET created_at = $2 WHERE order_id = $1',
      [order.id, OLD],
    );
    for (const date of [OLD, NEW]) {
      const n = await notifications.create({
        recipientId: member.id,
        title: 'Private',
        body: 'Private',
        isPersistentAlert: false,
      });
      await pg.query('UPDATE notifications SET created_at = $2 WHERE id = $1', [
        n.id,
        date,
      ]);
      await codes.create({
        profileId: member.id,
        purpose: 'password_reset',
        targetEmail: member.email,
        codeHash: 'hash',
        expiresAt: date,
      });
      // Distinct profiles/platforms keep upsert from replacing the older row.
      const d = await devices.upsert({
        profileId: date === OLD ? member.id : riderProfile.id,
        platform: 'android',
        token: date,
      });
      await pg.query('UPDATE device_tokens SET updated_at = $2 WHERE id = $1', [
        d.id,
        date,
      ]);
    }
    await pg.query('UPDATE orders SET created_at = $2 WHERE id = $1', [
      order.id,
      OLD,
    ]);
    return { member, order, stop, rider };
  }
  it('ships disabled and leaves all five classes unchanged', async () => {
    await seed();
    const before = await service.preview();
    expect(before).toEqual({
      notifications: 1,
      authCodes: 1,
      deviceTokens: 1,
      evidence: 2,
      orders: 1,
    });
    expect((await service.run()).skippedReason).toBe('disabled');
    expect(await service.preview()).toEqual(before);
    expect(upload.deleteRetentionObject).not.toHaveBeenCalled();
  });
  it('runs every SQL class, preserving reconciliation totals and NOT NULL fields', async () => {
    const f = await seed();
    const active = await orders.create(orderInput(f.member.id));
    await pg.query('UPDATE orders SET created_at = $2 WHERE id = $1', [
      active.id,
      OLD,
    ]);
    const recent = await orders.create(
      orderInput(f.member.id, { currentStatus: 'delivered' }),
    );
    await pg.query('UPDATE orders SET created_at = $2 WHERE id = $1', [
      recent.id,
      NEW,
    ]);
    const auditBefore = (
      await pg.query(
        'SELECT commission_php, completed_by_rider_id, completed_at, is_completed FROM stops WHERE id = $1',
        [f.stop.id],
      )
    ).rows[0];
    expect(auditBefore.commission_php).toBe(50);
    expect(auditBefore.completed_by_rider_id).toBe(f.rider.id);
    const totals = await pod.collectedTotalsByRider();
    await service.update({ enabled: true });
    const result = await service.run();
    expect(result.classes).toEqual({
      notifications: { deleted: 1 },
      authCodes: { deleted: 1 },
      deviceTokens: { deleted: 1 },
      evidence: { objectsDeleted: 3, rowsCleared: 2, skippedInvalidPath: 0 },
      orders: {
        anonymized: 1,
        photosDeleted: 1,
        failed: 0,
        skippedInvalidPath: 0,
      },
    });
    expect(await pod.collectedTotalsByRider()).toEqual(totals);
    expect(totals[f.rider.id]).toBe(100);
    const anonymized = await orders.getById(f.order.id);
    expect(anonymized).toMatchObject({
      anonymizedAt: NOW.toISOString(),
      referenceCode: f.order.referenceCode,
      senderId: f.member.id,
      recipientName: 'Anonymized',
      recipientContact: '',
      pickupAddress: 'Anonymized',
      dropoffAddress: 'Anonymized',
      itemDescription: 'Anonymized',
      pickupLatitude: 14.63,
      pickupLongitude: 121.03,
      dropoffLatitude: 14.55,
      dropoffLongitude: 121.02,
      totalCollectionAmount: 125,
      itemPhotoPath: '',
    });
    expect(anonymized?.recipientId).toBeUndefined();
    expect(anonymized?.handlingNotes).toBeUndefined();
    expect(anonymized?.cancellationReason).toBeUndefined();
    expect(await stops.getById(f.stop.id)).toMatchObject({
      contactName: 'Anonymized',
      contactNumber: '',
      address: 'Anonymized',
      latitude: 14.55,
      longitude: 121.02,
      commissionPhp: 50,
      isCompleted: true,
    });
    expect((await stops.getById(f.stop.id))?.riderRemarks).toBeUndefined();
    const auditAfter = (
      await pg.query(
        'SELECT commission_php, completed_by_rider_id, completed_at, is_completed FROM stops WHERE id = $1',
        [f.stop.id],
      )
    ).rows[0];
    expect(auditAfter).toEqual(auditBefore);
    expect((await history.listForOrder(f.order.id))[0].remarks).toBeUndefined();
    expect(await pod.getForOrder(f.order.id)).toMatchObject({
      photoPath: '',
      signaturePath: '',
      amountCollected: 100,
      collectionShortfallReason: 'Short cash',
      riderId: f.rider.id,
    });
    expect((await pod.getForOrder(f.order.id))?.latitude).toBeUndefined();
    expect((await pickup.getForOrder(f.order.id))?.photoPath).toBe('');
    expect((await orders.getById(active.id))?.anonymizedAt).toBeUndefined();
    expect((await orders.getById(recent.id))?.anonymizedAt).toBeUndefined();
    expect(await service.preview()).toEqual({
      notifications: 0,
      authCodes: 0,
      deviceTokens: 0,
      evidence: 0,
      orders: 0,
    });
    expect((await service.run()).classes.orders.anonymized).toBe(0);
    expect(upload.deleteRetentionObject).toHaveBeenCalledWith(
      'item-photos',
      'item.jpg',
    );
  });
  it('rolls back all order-related changes when an order batch fails', async () => {
    const f = await seed();
    await service.update({ enabled: true });
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(false);
    jest
      .spyOn(orders, 'anonymizeBatch')
      .mockRejectedValue(new Error('write failed'));
    const result = await service.run();
    expect(result.classes.orders.failed).toBe(1);
    expect((await stops.getById(f.stop.id))?.contactName).toBe('Private');
    expect((await history.listForOrder(f.order.id))[0].remarks).toBe('Private');
    expect((await pod.getForOrder(f.order.id))?.remarks).toBe('Private');
    expect((await orders.getById(f.order.id))?.anonymizedAt).toBeUndefined();
  });
  it('preserves failed evidence paths and retries them later', async () => {
    const f = await seed();
    await service.update({ enabled: true });
    jest
      .spyOn(upload, 'deleteRetentionObject')
      .mockRejectedValue(new Error('storage unavailable'));
    const result = await service.run();
    expect(result.classes.evidence.failed).toBeDefined();
    expect((await pod.getForOrder(f.order.id))?.photoPath).toBe('pod.jpg');
    expect((await pod.getForOrder(f.order.id))?.signaturePath).toBe('sig.png');
    expect((await pickup.getForOrder(f.order.id))?.photoPath).toBe(
      'pickup.jpg',
    );
    expect((await orders.getById(f.order.id))?.itemPhotoPath).toBe('item.jpg');
    expect((await orders.getById(f.order.id))?.recipientName).toBe(
      'Anonymized',
    );
    jest.spyOn(upload, 'deleteRetentionObject').mockResolvedValue();
    const retry = await service.run();
    expect(retry.classes.evidence).toEqual({
      objectsDeleted: 3,
      rowsCleared: 2,
      skippedInvalidPath: 0,
    });
    expect(retry.classes.orders).toEqual({
      anonymized: 0,
      photosDeleted: 1,
      failed: 0,
      skippedInvalidPath: 0,
    });
    expect((await pod.getForOrder(f.order.id))?.photoPath).toBe('');
    expect((await pod.getForOrder(f.order.id))?.signaturePath).toBe('');
    expect((await pickup.getForOrder(f.order.id))?.photoPath).toBe('');
    expect((await orders.getById(f.order.id))?.itemPhotoPath).toBe('');
  });
  it('retries anonymized order photos after storage becomes configured', async () => {
    const f = await seed();
    await service.update({ enabled: true });
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(false);
    const first = await service.run();
    expect(first.classes.orders).toEqual({
      anonymized: 1,
      photosDeleted: 0,
      failed: 0,
      skippedInvalidPath: 0,
    });
    expect((await orders.getById(f.order.id))?.itemPhotoPath).toBe('item.jpg');
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(true);
    const second = await service.run();
    expect(second.classes.orders).toEqual({
      anonymized: 0,
      photosDeleted: 1,
      failed: 0,
      skippedInvalidPath: 0,
    });
    expect((await orders.getById(f.order.id))?.itemPhotoPath).toBe('');
  });
  it('detects an actual open restore point and resumes after release', async () => {
    await seed();
    await service.update({ enabled: true });
    const before = await service.preview();
    const point = await openRestorePoint(
      pg,
      'retention pause',
      'retention-spec',
      0,
    );
    try {
      expect((await service.run()).skippedReason).toBe('restore_point_open');
      expect((await service.getSettings()).lastRun?.skippedReason).toBe(
        'restore_point_open',
      );
      expect(await service.preview()).toEqual(before);
      expect(upload.deleteRetentionObject).not.toHaveBeenCalled();
    } finally {
      await releaseRestorePoint(pg, point.id, 'retention-spec');
    }
    expect((await service.run()).classes.orders.anonymized).toBe(1);
  });
  it('compare-and-set preserves object paths replaced after selection', async () => {
    const f = await seed();
    await service.update({ enabled: true });
    jest
      .spyOn(upload, 'deleteRetentionObject')
      .mockImplementation(async (bucket) => {
        if (bucket === 'pod-photos')
          await pg.query(
            "UPDATE proof_of_delivery SET photo_path = 'new-pod.jpg' WHERE order_id = $1",
            [f.order.id],
          );
        if (bucket === 'signatures')
          await pg.query(
            "UPDATE proof_of_delivery SET signature_path = 'new-sig.png' WHERE order_id = $1",
            [f.order.id],
          );
        if (bucket === 'pickup-photos')
          await pg.query(
            "UPDATE proof_of_pickup SET photo_path = 'new-pickup.jpg' WHERE order_id = $1",
            [f.order.id],
          );
        if (bucket === 'item-photos')
          await pg.query(
            "UPDATE orders SET item_photo_path = 'new-item.jpg' WHERE id = $1",
            [f.order.id],
          );
      });
    await service.run();
    expect((await pod.getForOrder(f.order.id))?.photoPath).toBe('new-pod.jpg');
    expect((await pod.getForOrder(f.order.id))?.signaturePath).toBe(
      'new-sig.png',
    );
    expect((await pickup.getForOrder(f.order.id))?.photoPath).toBe(
      'new-pickup.jpg',
    );
    expect((await orders.getById(f.order.id))?.itemPhotoPath).toBe(
      'new-item.jpg',
    );
  });
  it('retries a failed order batch individually and excludes the failing id from the next SQL selection', async () => {
    const f = await seed();
    const later = await orders.create(
      orderInput(f.member.id, { currentStatus: 'delivered' }),
    );
    const last = await orders.create(
      orderInput(f.member.id, { currentStatus: 'cancelled' }),
    );
    await pg.query(
      'UPDATE orders SET created_at = $2 WHERE id = ANY($1::uuid[])',
      [[later.id, last.id], OLD],
    );
    await service.update({ enabled: true });
    const original = orders.anonymizeBatch.bind(orders);
    const anonymize = jest
      .spyOn(orders, 'anonymizeBatch')
      .mockImplementation(async (ids, at) => {
        if (ids.includes(f.order.id))
          throw new Error('one order cannot be anonymized');
        return original(ids, at);
      });
    const select = jest.spyOn(orders, 'retentionBatch');
    const result = await service.run();
    expect(result.classes.orders.failed).toBe(1);
    expect(result.classes.orders.anonymized).toBe(2);
    expect((await orders.getById(f.order.id))?.anonymizedAt).toBeUndefined();
    expect((await stops.getById(f.stop.id))?.contactName).toBe('Private');
    expect((await orders.getById(later.id))?.anonymizedAt).toBe(
      NOW.toISOString(),
    );
    expect((await orders.getById(last.id))?.anonymizedAt).toBe(
      NOW.toISOString(),
    );
    const failedCalls = anonymize.mock.calls.filter(([ids]) =>
      ids.includes(f.order.id),
    );
    expect(failedCalls).toHaveLength(2);
    expect(failedCalls[0][0]).toHaveLength(3);
    expect(failedCalls[1][0]).toEqual([f.order.id]);
    const excludedQuery = select.mock.calls.findIndex(
      ([, excludedIds, onlyId]) => !onlyId && excludedIds?.includes(f.order.id),
    );
    expect(excludedQuery).toBeGreaterThanOrEqual(0);
    // The failed order is still eligible in SQL: only excludedIds keeps it out.
    expect(await orders.countRetainable('2025-01-01T00:00:00Z')).toBe(1);
    expect(await select.mock.results[excludedQuery].value).toEqual([]);
    for (const order of [later, last]) {
      expect(
        anonymize.mock.calls.some(
          ([ids]) => ids.length === 1 && ids[0] === order.id,
        ),
      ).toBe(true);
    }
  });
  it('advances past an entirely invalid evidence batch and processes the following valid row', async () => {
    const f = await seed();
    await orders.update(f.order.id, { itemPhotoPath: '' });
    await pg.query(
      "UPDATE proof_of_delivery SET photo_path = '', signature_path = '' WHERE order_id = $1",
      [f.order.id],
    );
    await pg.query(
      "UPDATE proof_of_pickup SET photo_path = '' WHERE order_id = $1",
      [f.order.id],
    );
    const proofId = (n: number) =>
      `00000000-0000-0000-0000-${n.toString(16).padStart(12, '0')}`;
    for (let n = 1; n <= 52; n++) {
      const order = await orders.create(orderInput(f.member.id));
      const stop = await stops.create({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2000-01-01',
        address: 'Test address',
        latitude: 14.5,
        longitude: 121,
        contactName: 'Test name',
        contactNumber: '09',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
      const proof = await pod.create({
        orderId: order.id,
        stopId: stop.id,
        riderId: f.rider.id,
        photoPath: n === 52 ? 'valid-after-invalid.jpg' : '../invalid.jpg',
        signaturePath: '',
        capturedAt: NEW,
        paymentStatus: 'paid',
        remarks: 'Kept until deletion',
      });
      await pg.query(
        'UPDATE proof_of_delivery SET id = $2, created_at = $3 WHERE id = $1',
        [proof.id, proofId(n), OLD],
      );
    }
    await service.update({ enabled: true });
    const batches = jest.spyOn(pod, 'evidenceBatch');
    const result = await service.run();
    expect(result.classes.evidence).toEqual({
      objectsDeleted: 1,
      rowsCleared: 1,
      skippedInvalidPath: 51,
    });
    expect(batches).toHaveBeenCalledTimes(2);
    const firstBatch = (await batches.mock.results[0].value) as Awaited<
      ReturnType<typeof pod.evidenceBatch>
    >;
    expect(firstBatch.length).toBe(50);
    expect(firstBatch.every((row) => row.photoPath === '../invalid.jpg')).toBe(
      true,
    );
    expect(batches.mock.calls[1][1]).toBe(proofId(50));
    expect(upload.deleteRetentionObject).toHaveBeenCalledTimes(1);
    expect(upload.deleteRetentionObject).toHaveBeenCalledWith(
      'pod-photos',
      'valid-after-invalid.jpg',
    );
    const invalid = await pg.query(
      "SELECT count(*)::int AS count FROM proof_of_delivery WHERE photo_path = '../invalid.jpg' AND remarks = 'Kept until deletion'",
    );
    expect(invalid.rows[0].count).toBe(51);
    const valid = await pg.query(
      'SELECT photo_path, remarks FROM proof_of_delivery WHERE id = $1',
      [proofId(52)],
    );
    expect(valid.rows[0]).toEqual({ photo_path: '', remarks: null });
  });
});
