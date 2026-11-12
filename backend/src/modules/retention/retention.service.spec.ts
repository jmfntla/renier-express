import { PostgresSystemConfigRepository } from '../../repositories/system-config.repository.postgres';
import { SystemConfigRepository } from '../../repositories/system-config.repository';
import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DeleteObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { validate } from 'class-validator';
import { ClockService } from '../../common/clock/clock.service';
import { PgService } from '../../postgres/pg.service';
import { AppStore } from '../../store/app.store';
import { InMemoryNotificationRepository } from '../../repositories/notification.repository.memory';
import { InMemoryAuthCodeRepository } from '../../repositories/auth-code.repository.memory';
import { InMemoryDeviceTokenRepository } from '../../repositories/device-token.repository.memory';
import { InMemoryProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository.memory';
import { InMemoryProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository.memory';
import { InMemoryOrderRepository } from '../../repositories/order.repository.memory';
import { InMemoryStopRepository } from '../../repositories/stop.repository.memory';
import { InMemoryOrderStatusHistoryRepository } from '../../repositories/order-status-history.repository.memory';
import { InMemoryUnitOfWork } from '../../repositories/unit-of-work.memory';
import { InMemoryEncryptedArchiveRepository } from '../../repositories/encrypted-archive.repository.memory';
import { ArchiveCipher } from '../../common/crypto/archive-cipher';
import { UploadService } from '../upload/upload.service';
import { RetentionService } from './retention.service';
import { RetentionController } from './retention.controller';
import { RETENTION_SETTINGS, UpdateRetentionDto } from './retention.dto';
import { orderInput } from '../../../test/postgres/harness';

const NOW = new Date('2035-01-01T00:00:00Z');
const OLD = '2020-01-01T00:00:00Z';
const NEW = '2034-12-31T23:59:59Z';
const ARCHIVE_KEY = Buffer.alloc(32, 7).toString('base64');

describe('Data retention (memory)', () => {
  let store: AppStore;
  let service: RetentionService;
  let clock: ClockService;
  let notifications: InMemoryNotificationRepository;
  let auth: InMemoryAuthCodeRepository;
  let devices: InMemoryDeviceTokenRepository;
  let pod: InMemoryProofOfDeliveryRepository;
  let orders: InMemoryOrderRepository;
  let uow: InMemoryUnitOfWork;
  let upload: UploadService;
  let send: jest.SpyInstance;
  let pg: PgService;
  let config: ConfigService;
  let previousBucket: string | undefined;
  let dbConfig: Record<string, unknown>;
  let systemConfig: jest.Mocked<SystemConfigRepository>;
  let cipher: ArchiveCipher;
  let archives: InMemoryEncryptedArchiveRepository;

  beforeEach(() => {
    previousBucket = process.env.S3_BUCKET;
    delete process.env.S3_BUCKET;
    store = new AppStore();
    // Keep AppStore's baseline demo rows outside this fixture's cutoffs.
    for (const order of store.listOrders()) order.createdAt = NEW;
    for (const profile of store.listProfiles()) {
      for (const notification of store.listNotifications(profile.id))
        notification.createdAt = NEW;
    }
    for (const proof of store.listProofOfDelivery()) proof.createdAt = NEW;
    config = new ConfigService({ PERSISTENCE_MODE: 'memory' });
    clock = new ClockService(store);
    jest.spyOn(clock, 'realNow').mockReturnValue(NOW);
    notifications = new InMemoryNotificationRepository(store);
    auth = new InMemoryAuthCodeRepository(store);
    devices = new InMemoryDeviceTokenRepository(store);
    pod = new InMemoryProofOfDeliveryRepository(store);
    orders = new InMemoryOrderRepository(store);
    uow = new InMemoryUnitOfWork();
    upload = new UploadService(config);
    send = jest
      .spyOn(S3Client.prototype, 'send')
      .mockResolvedValue({} as never);
    pg = new PgService();
    dbConfig = {};
    systemConfig = {
      getAll: jest.fn(async () => ({ ...dbConfig })),
      getMany: jest.fn(async (keys) =>
        Object.fromEntries(
          keys
            .filter((key) => key in dbConfig)
            .map((key) => [key, dbConfig[key]]),
        ),
      ),
      set: jest.fn(async (key, value) => {
        dbConfig[key] = value;
      }),
    };
    service = new RetentionService(
      store,
      clock,
      config,
      pg,
      uow,
      notifications,
      auth,
      devices,
      pod,
      new InMemoryProofOfPickupRepository(store),
      orders,
      new InMemoryStopRepository(store),
      new InMemoryOrderStatusHistoryRepository(store),
      upload,
      systemConfig,
      (cipher = new ArchiveCipher(
        new ConfigService({ ARCHIVE_ENCRYPTION_KEY: ARCHIVE_KEY }),
      )),
      (archives = new InMemoryEncryptedArchiveRepository(store)),
    );
  });
  afterEach(() => {
    if (previousBucket === undefined) delete process.env.S3_BUCKET;
    else process.env.S3_BUCKET = previousBucket;
    jest.restoreAllMocks();
    service.onModuleDestroy();
  });
  async function enable() {
    await service.update({ enabled: true });
  }
  function fixture() {
    const notification = store.addNotification({
      recipientId: 'member',
      title: 'Private',
      body: 'Private',
      isPersistentAlert: false,
    });
    notification.createdAt = OLD;
    const code = store.createAuthCode({
      profileId: 'member',
      purpose: 'password_reset',
      targetEmail: 'x@example.test',
      codeHash: 'hash',
      expiresAt: OLD,
    });
    const device = store.upsertDeviceToken({
      profileId: 'member',
      token: 'old',
      platform: 'android',
    });
    device.updatedAt = OLD;
    const order = store.createOrder(
      orderInput('member', {
        currentStatus: 'delivered',
        itemPhotoPath: 'item.jpg',
        totalCollectionAmount: 125,
        handlingNotes: 'Private',
        cancellationReason: 'Private',
      }),
    );
    order.createdAt = OLD;
    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2020-01-01',
      address: 'Private',
      latitude: 14.5547,
      longitude: 121.0244,
      contactName: 'Private',
      contactNumber: '09',
      riderRemarks: 'Private',
      assignedHub: 'makati',
      isCompleted: true,
      isPriority: false,
      commissionPhp: 50,
    });
    const history = store.addOrderHistory({
      orderId: order.id,
      toStatus: 'delivered',
      remarks: 'Private',
    });
    const proof = store.createProofOfDelivery({
      orderId: order.id,
      stopId: stop.id,
      riderId: 'rider',
      photoPath: 'sim/pod/photo.jpg',
      signaturePath: 'sig.png',
      capturedAt: OLD,
      remarks: 'Private',
      latitude: 14.5,
      longitude: 121,
      paymentStatus: 'paid',
      amountCollected: 100,
      collectionShortfallReason: 'Short cash',
    });
    const pickup = store.createProofOfPickup({
      orderId: order.id,
      stopId: stop.id,
      riderId: 'rider',
      photoPath: 'pickup.jpg',
      capturedAt: OLD,
      remarks: 'Private',
      latitude: 14.5,
      longitude: 121,
    });
    proof.createdAt = pickup.createdAt = OLD;
    return { notification, code, device, order, stop, history, proof, pickup };
  }
  it('ships off, records a skipped run, and changes no data in any class', async () => {
    const f = fixture();
    const before = JSON.stringify(f);
    const preview = await service.preview();
    expect(await service.getSettings()).toEqual({
      enabled: false,
      settings: RETENTION_SETTINGS,
      lastRun: null,
      lastCheck: null,
    });
    const result = await service.run();
    expect(result.skippedReason).toBe('disabled');
    expect(JSON.stringify(f)).toBe(before);
    expect(await service.preview()).toEqual(preview);
    expect(send).not.toHaveBeenCalled();
    expect((await service.getSettings()).lastRun).toBeNull();
    expect((await service.getSettings()).lastCheck).toEqual({
      at: NOW.toISOString(),
      skippedReason: 'disabled',
    });
  });
  it('deletes older notifications, expired codes and stale devices; newer rows stay', async () => {
    fixture();
    await enable();
    const n = store.addNotification({
      recipientId: 'new',
      title: 'New',
      body: 'New',
      isPersistentAlert: false,
    });
    n.createdAt = NEW;
    store.createAuthCode({
      profileId: 'new',
      purpose: 'password_reset',
      targetEmail: 'new@example.test',
      codeHash: 'hash',
      expiresAt: NEW,
    });
    const d = store.upsertDeviceToken({
      profileId: 'new',
      platform: 'android',
      token: 'new',
    });
    d.updatedAt = NEW;
    const result = await service.run();
    expect(result.classes.notifications.deleted).toBe(1);
    expect(result.classes.authCodes.deleted).toBe(1);
    expect(result.classes.deviceTokens.deleted).toBe(1);
    expect(await notifications.listForRecipient('new')).toContainEqual(n);
    expect(await auth.findLatest('new', 'password_reset')).toBeDefined();
    expect(await auth.findLatest('member', 'password_reset')).toBeUndefined();
    expect(await devices.listForProfile('new')).toContainEqual(d);
    expect(await devices.listForProfile('member')).toEqual([]);
  });
  it('rechecks the switch between classes', async () => {
    fixture();
    await enable();
    jest
      .spyOn(notifications, 'pruneExpired')
      .mockImplementation(async (c, limit) => {
        const deleted = store.retentionNotification(c, limit);
        await service.update({ enabled: false });
        return deleted;
      });
    const result = await service.run();
    expect(result.classes.notifications.deleted).toBe(1);
    expect(result.classes.authCodes.deleted).toBe(0);
    expect(result.classes.deviceTokens.deleted).toBe(0);
    expect(result.classes.orders.anonymized).toBe(0);
    expect(result.skippedReason).toBe('disabled');
    expect(send).not.toHaveBeenCalled();
  });
  it('skips evidence entirely without storage', async () => {
    const f = fixture();
    f.order.createdAt = NEW;
    await enable();
    const before = JSON.stringify([f.proof, f.pickup]);
    const result = await service.run();
    expect(result.classes.evidence).toEqual({
      objectsDeleted: 0,
      rowsCleared: 0,
      skippedInvalidPath: 0,
      skippedReason: 'storage_not_configured',
    });
    expect(JSON.stringify([f.proof, f.pickup])).toBe(before);
  });
  it('deletes only exact evidence keys and keeps financial rows and newer evidence', async () => {
    const f = fixture();
    f.order.createdAt = NEW;
    await enable();
    process.env.S3_BUCKET = 'shared';
    const fresh = store.createProofOfDelivery({
      ...f.proof,
      orderId: 'new-order',
      capturedAt: NEW,
      photoPath: 'fresh.jpg',
    });
    fresh.createdAt = NEW;
    const totals = await pod.collectedTotalsByRider();
    const result = await service.run();
    expect(
      send.mock.calls.map(([command]) => {
        expect(command).toBeInstanceOf(DeleteObjectCommand);
        return command.input;
      }),
    ).toEqual([
      { Bucket: 'shared', Key: 'pod-photos/sim/pod/photo.jpg' },
      { Bucket: 'shared', Key: 'signatures/sig.png' },
      { Bucket: 'shared', Key: 'pickup-photos/pickup.jpg' },
    ]);
    expect(result.classes.evidence).toEqual({
      objectsDeleted: 3,
      rowsCleared: 2,
      skippedInvalidPath: 0,
    });
    expect(f.proof.photoPath).toBe('');
    expect(f.proof.signaturePath).toBe('');
    expect(f.pickup.photoPath).toBe('');
    expect(f.proof.remarks).toBeUndefined();
    expect(f.proof.latitude).toBeUndefined();
    expect(f.proof.collectionShortfallReason).toBe('Short cash');
    expect(await pod.collectedTotalsByRider()).toEqual(totals);
    expect(fresh.photoPath).toBe('fresh.jpg');
  });
  it('keeps failed paths, clears only successful paths, and retries on the next run', async () => {
    const f = fixture();
    f.order.createdAt = NEW;
    await enable();
    process.env.S3_BUCKET = 'shared';
    send.mockRejectedValueOnce(new Error('unavailable'));
    const result = await service.run();
    expect(result.classes.evidence.failed).toBeDefined();
    expect(f.proof.photoPath).toBe('sim/pod/photo.jpg');
    expect(f.proof.signaturePath).toBe('');
    await service.run();
    expect(f.proof.photoPath).toBe('');
  });
  it('anonymizes terminal orders atomically with related rows and preserves financials; repeat is a no-op', async () => {
    const f = fixture();
    await enable();
    const before = {
      referenceCode: f.order.referenceCode,
      senderId: f.order.senderId,
      totalCollectionAmount: f.order.totalCollectionAmount,
      currentStatus: f.order.currentStatus,
      createdAt: f.order.createdAt,
    };
    const active = store.createOrder(orderInput('member'));
    active.createdAt = OLD;
    const recent = store.createOrder(
      orderInput('member', { currentStatus: 'delivered' }),
    );
    recent.createdAt = NEW;
    const result = await service.run();
    expect(result.classes.orders.anonymized).toBe(1);
    expect(f.order).toMatchObject({
      ...before,
      recipientName: 'Anonymized',
      recipientContact: '',
      pickupAddress: 'Anonymized',
      dropoffAddress: 'Anonymized',
      itemDescription: 'Anonymized',
      pickupLatitude: 14.63,
      dropoffLongitude: 121.02,
      anonymizedAt: NOW.toISOString(),
      itemPhotoPath: 'item.jpg',
    });
    expect(f.order.handlingNotes).toBeUndefined();
    expect(f.order.cancellationReason).toBeUndefined();
    expect(f.stop).toMatchObject({
      contactName: 'Anonymized',
      contactNumber: '',
      address: 'Anonymized',
      latitude: 14.55,
      commissionPhp: 50,
      isCompleted: true,
    });
    expect(f.stop.riderRemarks).toBeUndefined();
    expect(f.history.remarks).toBeUndefined();
    expect(f.proof.remarks).toBeUndefined();
    expect(f.pickup.remarks).toBeUndefined();
    expect(f.proof.amountCollected).toBe(100);
    expect(f.proof.collectionShortfallReason).toBe('Short cash');
    expect(active.anonymizedAt).toBeUndefined();
    expect(recent.anonymizedAt).toBeUndefined();
    expect((await service.run()).classes.orders.anonymized).toBe(0);
  });
  it.each(['cancelled', 'returned_to_sender'] as const)(
    'anonymizes %s',
    async (currentStatus) => {
      const f = fixture();
      f.order.currentStatus = currentStatus;
      await enable();
      expect((await service.run()).classes.orders.anonymized).toBe(1);
    },
  );
  it.each([true, false])(
    'item photo deletion success=%s keeps text anonymization',
    async (success) => {
      const f = fixture();
      f.proof.createdAt = f.pickup.createdAt = NEW;
      process.env.S3_BUCKET = 'shared';
      await enable();
      if (!success) send.mockRejectedValue(new Error('unavailable'));
      await service.run();
      expect(f.order.itemPhotoPath).toBe(success ? '' : 'item.jpg');
      expect(f.order.recipientName).toBe('Anonymized');
      expect(send.mock.calls[0][0].input.Key).toBe('item-photos/item.jpg');
    },
  );
  it('uses real cutoffs despite a simulated clock offset; preview matches the following run', async () => {
    fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    jest.spyOn(clock, 'now').mockReturnValue(new Date('2099-01-01'));
    const before = await service.preview();
    const result = await service.run();
    expect(before).toEqual({
      notifications: result.classes.notifications.deleted,
      authCodes: result.classes.authCodes.deleted,
      deviceTokens: result.classes.deviceTokens.deleted,
      evidence: result.classes.evidence.rowsCleared,
      orders: result.classes.orders.anonymized,
    });
    expect(clock.now).not.toHaveBeenCalled();
  });
  it('uses at most 500 rows per transaction and loops', async () => {
    await enable();
    for (let i = 0; i < 1001; i++)
      store.addNotification({
        recipientId: 'old',
        title: 'old',
        body: 'old',
        isPersistentAlert: false,
      }).createdAt = OLD;
    const prune = jest.spyOn(notifications, 'pruneExpired');
    expect((await service.run()).classes.notifications.deleted).toBe(1001);
    expect(prune).toHaveBeenCalledTimes(3);
    expect(prune.mock.calls.every(([, limit]) => limit === 500)).toBe(true);
  });
  it('records class failures and continues later classes', async () => {
    fixture();
    await enable();
    jest.spyOn(auth, 'pruneExpired').mockRejectedValue(new Error('failure'));
    const result = await service.run();
    expect(result.classes.authCodes.failed).toBeDefined();
    expect(result.classes.deviceTokens.deleted).toBe(1);
    expect(result.classes.orders.anonymized).toBe(1);
  });
  it('skips postgres runs with an open restore point and tolerates absent function', async () => {
    fixture();
    await enable();
    dbConfig.retention_enabled = true;
    jest.spyOn(config, 'get').mockReturnValue('postgres');
    const query = jest
      .spyOn(pg, 'query')
      .mockResolvedValueOnce({ rows: [{ present: true }] } as never)
      .mockResolvedValueOnce({ rows: [{ id: 'open' }] } as never);
    expect((await service.run()).skippedReason).toBe('restore_point_open');
    expect(query.mock.calls[1][0]).toBe(
      'SELECT renier_sim_open_point_id() AS id',
    );
    query.mockResolvedValue({ rows: [{ present: false }] } as never);
    expect((await service.run()).classes.notifications.deleted).toBe(1);
  });
  it('does not run at boot and cleans up the six-hour timer', async () => {
    const worker = process.env.JEST_WORKER_ID;
    delete process.env.JEST_WORKER_ID;
    jest.useFakeTimers();
    try {
      const run = jest.spyOn(service, 'run').mockResolvedValue({} as never);
      const advance = jest.spyOn(clock, 'onAdvance');
      service.onModuleInit();
      expect(run).not.toHaveBeenCalled();
      expect(advance).not.toHaveBeenCalled();
      await jest.advanceTimersByTimeAsync(6 * 60 * 60 * 1000);
      expect(run).toHaveBeenCalledTimes(1);
      service.onModuleDestroy();
      await jest.advanceTimersByTimeAsync(6 * 60 * 60 * 1000);
      expect(run).toHaveBeenCalledTimes(1);
    } finally {
      if (worker !== undefined) process.env.JEST_WORKER_ID = worker;
      jest.useRealTimers();
    }
  });
  it('rejects overlapping runs', async () => {
    await enable();
    let resume!: () => void;
    jest.spyOn(notifications, 'pruneExpired').mockImplementation(
      () =>
        new Promise((resolve) => {
          resume = () => resolve(0);
        }),
    );
    const first = service.run();
    for (let i = 0; i < 100 && !resume; i++) await Promise.resolve();
    expect(resume).toBeDefined();
    await expect(service.run()).rejects.toThrow('already running');
    resume();
    await first;
  });
  it('run endpoint rejects when off', async () => {
    const controller = new RetentionController(service);
    await expect(controller.run()).rejects.toMatchObject({
      status: 409,
      message: 'Data retention is switched off.',
    });
  });
  it.each([
    ['retention_orders_anonymize_after_days', 364],
    ['retention_evidence_delete_after_days', 29],
    ['retention_notifications_delete_after_days', 6],
    ['retention_auth_codes_delete_after_hours', 721],
    ['retention_device_tokens_delete_after_days', 3651],
    ['enabled', 'true'],
  ])('validates %s', async (key, value) => {
    expect(
      (
        await validate(
          Object.assign(new UpdateRetentionDto(), { [key]: value }),
        )
      ).length,
    ).toBeGreaterThan(0);
  });
  it.each([0, -5, 'abc', 99999, 30.5])(
    'rejects unsafe persisted settings %s',
    async (value) => {
      const f = fixture();
      await enable();
      process.env.S3_BUCKET = 'shared';
      f.notification.createdAt =
        f.code.expiresAt =
        f.device.updatedAt =
        f.order.createdAt =
        f.proof.createdAt =
        f.pickup.createdAt =
          NEW;
      for (const key of Object.keys(RETENTION_SETTINGS))
        store.setSystemConfig(key, value);
      const warn = jest
        .spyOn(Logger.prototype, 'warn')
        .mockImplementation(() => undefined);
      expect((await service.getSettings()).settings).toEqual(
        RETENTION_SETTINGS,
      );
      const preview = await service.preview();
      expect(preview).toEqual({
        notifications: 0,
        authCodes: 0,
        deviceTokens: 0,
        evidence: 0,
        orders: 0,
      });
      const result = await service.run();
      expect(result.classes.notifications.deleted).toBe(0);
      expect(result.classes.authCodes.deleted).toBe(0);
      expect(result.classes.deviceTokens.deleted).toBe(0);
      expect(result.classes.evidence.rowsCleared).toBe(0);
      expect(result.classes.orders.anonymized).toBe(0);
      expect(f.order.recipientName).not.toBe('Anonymized');
      expect(send).not.toHaveBeenCalled();
      expect(warn).toHaveBeenCalled();
    },
  );
  it('keeps the last real run when a disabled tick records a check', async () => {
    await enable();
    const realRun = await service.run();
    await service.update({ enabled: false });
    await service.run();
    expect((await service.getSettings()).lastRun).toBe(realRun);
    expect((await service.getSettings()).lastCheck).toEqual({
      at: NOW.toISOString(),
      skippedReason: 'disabled',
    });
  });
  it('fails closed when the restore point check throws', async () => {
    fixture();
    await enable();
    dbConfig.retention_enabled = true;
    jest.spyOn(config, 'get').mockReturnValue('postgres');
    jest.spyOn(pg, 'query').mockRejectedValue(new Error('connection failed'));
    const preview = await service.preview();
    const result = await service.run();
    expect(result.skippedReason).toBe('restore_point_check_failed');
    expect((await service.getSettings()).lastRun).toBe(result);
    expect(await service.preview()).toEqual(preview);
    expect(send).not.toHaveBeenCalled();
  });
  it.each([true, false])(
    'retries retained item photos after storage failure/unset=%s',
    async (failed) => {
      const f = fixture();
      await enable();
      if (failed) {
        process.env.S3_BUCKET = 'shared';
        send.mockRejectedValue(new Error('storage failed'));
      }
      const first = await service.run();
      expect(first.classes.orders.anonymized).toBe(1);
      expect(first.classes.orders.photosDeleted).toBe(0);
      expect(f.order.itemPhotoPath).toBe('item.jpg');
      process.env.S3_BUCKET = 'shared';
      send.mockResolvedValue({});
      const second = await service.run();
      expect(second.classes.orders.anonymized).toBe(0);
      expect(second.classes.orders.photosDeleted).toBe(1);
      expect(f.order.itemPhotoPath).toBe('');
      expect((await service.run()).classes.orders.photosDeleted).toBe(0);
    },
  );
  it('deletes outside transactions and preserves concurrently replaced object paths', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    let inTransaction = false;
    jest.spyOn(uow, 'run').mockImplementation(async (fn) => {
      inTransaction = true;
      try {
        return await fn();
      } finally {
        inTransaction = false;
      }
    });
    send.mockImplementation(async (command) => {
      expect(inTransaction).toBe(false);
      if (command.input.Key === 'pod-photos/sim/pod/photo.jpg')
        f.proof.photoPath = 'replacement.jpg';
      if (command.input.Key === 'signatures/sig.png')
        f.proof.signaturePath = 'replacement.png';
      if (command.input.Key === 'pickup-photos/pickup.jpg')
        f.pickup.photoPath = 'replacement-pickup.jpg';
      if (command.input.Key === 'item-photos/item.jpg')
        f.order.itemPhotoPath = 'replacement-item.jpg';
      return {};
    });
    await service.run();
    expect(f.proof.photoPath).toBe('replacement.jpg');
    expect(f.proof.signaturePath).toBe('replacement.png');
    expect(f.pickup.photoPath).toBe('replacement-pickup.jpg');
    expect(f.order.itemPhotoPath).toBe('replacement-item.jpg');
  });
  it('keyset-pages object classes in batches of 50 without retry loops', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    for (let i = 0; i < 51; i++) {
      const proof = store.createProofOfDelivery({
        orderId: `proof-${i}`,
        stopId: f.stop.id,
        riderId: 'rider',
        photoPath: `photo-${i}.jpg`,
        signaturePath: 'sig.png',
        capturedAt: OLD,
        paymentStatus: 'paid',
      });
      proof.createdAt = OLD;
      const order = store.createOrder(
        orderInput('member', { itemPhotoPath: `item-${i}.jpg` }),
      );
      order.anonymizedAt = OLD;
    }
    const evidenceBatch = jest.spyOn(pod, 'evidenceBatch');
    const photoBatch = jest.spyOn(orders, 'retentionPhotoBatch');
    const result = await service.run();
    expect(result.classes.evidence.rowsCleared).toBe(53);
    expect(result.classes.orders.photosDeleted).toBe(52);
    expect(evidenceBatch).toHaveBeenCalledTimes(2);
    expect(photoBatch).toHaveBeenCalledTimes(2);
    for (const call of [
      ...evidenceBatch.mock.results,
      ...photoBatch.mock.results,
    ]) {
      expect((await call.value).length).toBeLessThanOrEqual(50);
    }
  });
  function postgres() {
    jest.spyOn(config, 'get').mockReturnValue('postgres');
    jest
      .spyOn(pg, 'query')
      .mockResolvedValue({ rows: [{ present: false }] } as never);
  }
  it('reads the DB switch rather than a stale enabled cache', async () => {
    const f = fixture();
    await enable();
    postgres();
    dbConfig.retention_enabled = false;
    const before = JSON.stringify(f);
    const beforePreview = await service.preview();
    expect(store.getSystemConfig('retention_enabled', false)).toBe(true);
    const result = await service.run();
    expect(result.enabled).toBe(false);
    expect(result.skippedReason).toBe('disabled');
    expect(JSON.stringify(f)).toBe(before);
    expect(await service.preview()).toEqual(beforePreview);
    expect(send).not.toHaveBeenCalled();
    expect(systemConfig.getMany).toHaveBeenCalledWith([
      'retention_enabled',
      ...Object.keys(RETENTION_SETTINGS),
    ]);
    expect(systemConfig.getAll).not.toHaveBeenCalled();
  });
  it('uses current DB settings for GET and preview, ignoring cached durations', async () => {
    const f = fixture();
    postgres();
    for (const key of Object.keys(RETENTION_SETTINGS)) {
      store.setSystemConfig(key, 1);
      dbConfig[key] =
        RETENTION_SETTINGS[key as keyof typeof RETENTION_SETTINGS];
    }
    dbConfig.retention_notifications_delete_after_days = 3650;
    f.notification.createdAt = new Date(
      NOW.getTime() - 200 * 86400000,
    ).toISOString();
    expect((await service.getSettings()).settings).toEqual({
      ...RETENTION_SETTINGS,
      retention_notifications_delete_after_days: 3650,
    });
    expect((await service.preview()).notifications).toBe(0);
  });
  it('refreshes the DB switch before later classes', async () => {
    fixture();
    await enable();
    postgres();
    dbConfig.retention_enabled = true;
    jest
      .spyOn(notifications, 'pruneExpired')
      .mockImplementation(async (cutoff, limit) => {
        dbConfig.retention_enabled = false;
        return store.retentionNotification(cutoff, limit);
      });
    const result = await service.run();
    expect(result.classes.notifications.deleted).toBe(1);
    expect(result.classes.authCodes.deleted).toBe(0);
    expect(result.classes.orders.anonymized).toBe(0);
    expect(result.classes.orders.skippedReason).toBe('disabled');
    expect(store.getSystemConfig('retention_enabled', false)).toBe(true);
  });
  it('fails a PATCH on DB failure and leaves the cache unchanged', async () => {
    postgres();
    store.setSystemConfig('retention_enabled', false);
    store.setSystemConfig('retention_notifications_delete_after_days', 90);
    const delegate = jest.fn();
    store.setConfigPersistenceDelegate(delegate);
    systemConfig.set.mockRejectedValue(new Error('DB unavailable'));
    const controller = new RetentionController(service);
    await expect(
      controller.update({
        enabled: true,
        retention_notifications_delete_after_days: 7,
      }),
    ).rejects.toMatchObject({
      status: 500,
      message: 'Could not save the retention settings.',
    });
    expect(store.getSystemConfig('retention_enabled', false)).toBe(false);
    expect(
      store.getSystemConfig('retention_notifications_delete_after_days', 90),
    ).toBe(90);
    expect(delegate).not.toHaveBeenCalled();
  });
  it('updates the cache only after the DB save completes, without write-through races', async () => {
    postgres();
    store.setSystemConfig('retention_enabled', false);
    const delegate = jest.fn();
    store.setConfigPersistenceDelegate(delegate);
    let release!: () => void;
    systemConfig.set.mockImplementation(
      (key, value) =>
        new Promise<void>((resolve) => {
          release = () => {
            dbConfig[key] = value;
            resolve();
          };
        }),
    );
    const pending = service.update({ enabled: true });
    expect(store.getSystemConfig('retention_enabled', false)).toBe(false);
    release();
    expect((await pending).enabled).toBe(true);
    expect(store.getSystemConfig('retention_enabled', false)).toBe(true);
    expect(delegate).not.toHaveBeenCalled();
  });
  it.each([
    '../outside',
    'folder/../outside',
    'folder//photo.jpg',
    'folder/https://photo',
    'folder\\photo.jpg',
    'https://legacy.example/photo.jpg',
    '/absolute',
    '.hidden',
    'bad path.jpg',
    '',
  ])('rejects unsafe delete path %s before any S3 call', async (path) => {
    process.env.S3_BUCKET = 'shared';
    await expect(
      upload.deleteRetentionObject('pod-photos', path),
    ).rejects.toThrow('Invalid retention object path');
    expect(send).not.toHaveBeenCalled();
  });
  it.each([
    '../outside',
    'folder//photo.jpg',
    'folder/https://photo',
    'folder\\photo.jpg',
    'https://legacy.example/photo.jpg',
  ])('preserves invalid paths and records skips for %s', async (path) => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    f.order.anonymizedAt = OLD;
    f.order.itemPhotoPath = path;
    f.proof.photoPath = path;
    f.proof.signaturePath = '';
    f.pickup.photoPath = '';
    const before = JSON.stringify([f.proof, f.order]);
    const result = await service.run();
    expect(result.classes.evidence.skippedInvalidPath).toBe(1);
    expect(result.classes.orders.skippedInvalidPath).toBe(1);
    expect(JSON.stringify([f.proof, f.order])).toBe(before);
    expect(send).not.toHaveBeenCalled();
  });
  it('advances object cursors past invalid rows and still deletes later valid paths', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    f.proof.photoPath = f.proof.signaturePath = f.pickup.photoPath = '';
    f.order.anonymizedAt = OLD;
    f.order.itemPhotoPath = '';
    for (let i = 0; i < 52; i++) {
      const id = `00000000-0000-0000-0000-${(i + 1).toString(16).padStart(12, '0')}`;
      const proof = store.createProofOfDelivery({
        orderId: `proof-${i}`,
        stopId: f.stop.id,
        riderId: 'rider',
        photoPath: i === 51 ? 'valid.jpg' : '../invalid',
        signaturePath: '',
        capturedAt: NEW,
        paymentStatus: 'paid',
      });
      proof.id = id;
      proof.createdAt = OLD;
      const order = store.createOrder(
        orderInput('member', {
          itemPhotoPath: i === 51 ? 'valid-item.jpg' : '../invalid',
        }),
      );
      order.id = id;
      order.anonymizedAt = OLD;
    }
    const result = await service.run();
    expect(result.classes.evidence.skippedInvalidPath).toBe(51);
    expect(result.classes.evidence.rowsCleared).toBe(1);
    expect(result.classes.orders.skippedInvalidPath).toBe(51);
    expect(result.classes.orders.photosDeleted).toBe(1);
    expect(send.mock.calls.map(([command]) => command.input.Key)).toEqual([
      'pod-photos/valid.jpg',
      'item-photos/valid-item.jpg',
    ]);
  });
  it('ages evidence on real creation time rather than the simulated capture time', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    f.order.createdAt = NEW;
    f.proof.createdAt = OLD;
    f.proof.capturedAt = '2099-01-01T00:00:00Z';
    f.pickup.createdAt = NEW;
    f.pickup.capturedAt = OLD;
    expect((await service.preview()).evidence).toBe(1);
    const result = await service.run();
    expect(result.classes.evidence.rowsCleared).toBe(1);
    expect(f.proof.photoPath).toBe('');
    expect(f.pickup.photoPath).toBe('pickup.jpg');
  });
  it('pauses remaining classes when a restore point opens between classes', async () => {
    fixture();
    await enable();
    postgres();
    dbConfig.retention_enabled = true;
    let open = false;
    jest.spyOn(pg, 'query').mockImplementation(
      async (sql) =>
        ({
          rows: sql.includes('to_regprocedure')
            ? [{ present: true }]
            : [{ id: open ? 'open' : null }],
        }) as never,
    );
    jest
      .spyOn(notifications, 'pruneExpired')
      .mockImplementation(async (cutoff, limit) => {
        open = true;
        return store.retentionNotification(cutoff, limit);
      });
    const result = await service.run();
    expect(result.classes.notifications.deleted).toBe(1);
    expect(result.skippedReason).toBe('restore_point_open');
    for (const name of [
      'authCodes',
      'deviceTokens',
      'evidence',
      'orders',
    ] as const)
      expect(result.classes[name].skippedReason).toBe('restore_point_open');
    expect(result.classes.orders.anonymized).toBe(0);
  });
  it('finishes an in-flight object batch then pauses before the next batch', async () => {
    const f = fixture();
    await enable();
    postgres();
    dbConfig.retention_enabled = true;
    process.env.S3_BUCKET = 'shared';
    let open = false;
    jest.spyOn(pg, 'query').mockImplementation(
      async (sql) =>
        ({
          rows: sql.includes('to_regprocedure')
            ? [{ present: true }]
            : [{ id: open ? 'open' : null }],
        }) as never,
    );
    send.mockImplementation(async () => {
      open = true;
      return {};
    });
    const result = await service.run();
    expect(f.proof.photoPath).toBe('');
    expect(f.proof.signaturePath).toBe('');
    expect(f.pickup.photoPath).toBe('pickup.jpg');
    expect(result.skippedReason).toBe('restore_point_open');
    expect(result.classes.evidence.skippedReason).toBe('restore_point_open');
    expect(result.classes.orders.skippedReason).toBe('restore_point_open');
    expect(result.classes.orders.anonymized).toBe(0);
  });
  it.each(['enabled', ...Object.keys(RETENTION_SETTINGS)])(
    'rejects null for %s',
    async (key) => {
      expect(
        (
          await validate(
            Object.assign(new UpdateRetentionDto(), { [key]: null }),
          )
        ).length,
      ).toBeGreaterThan(0);
    },
  );
  it('isolates a failing order, proceeds to later orders and retries photos independently', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    const good = store.createOrder(
      orderInput('member', { currentStatus: 'delivered' }),
    );
    good.createdAt = OLD;
    const later = store.createOrder(
      orderInput('member', { currentStatus: 'cancelled' }),
    );
    later.createdAt = OLD;
    const photo = store.createOrder(
      orderInput('member', { itemPhotoPath: 'retry.jpg' }),
    );
    photo.anonymizedAt = OLD;
    const original = orders.anonymizeBatch.bind(orders);
    const anonymize = jest
      .spyOn(orders, 'anonymizeBatch')
      .mockImplementation(async (ids, at) => {
        if (ids.includes(f.order.id)) throw new Error('broken order');
        return original(ids, at);
      });
    const result = await service.run();
    expect(result.classes.orders.failed).toBe(1);
    expect(result.classes.orders.anonymized).toBe(2);
    expect(result.classes.orders.photosDeleted).toBe(1);
    expect(f.order.anonymizedAt).toBeUndefined();
    expect(good.anonymizedAt).toBe(NOW.toISOString());
    expect(later.anonymizedAt).toBe(NOW.toISOString());
    expect(photo.itemPhotoPath).toBe('');
    expect(
      anonymize.mock.calls.filter(([ids]) => ids.includes(f.order.id)),
    ).toHaveLength(2);
    anonymize.mockRestore();
    const retry = await service.run();
    expect(retry.classes.orders.failed).toBe(0);
    expect(retry.classes.orders.anonymized).toBe(1);
    expect(f.order.itemPhotoPath).toBe('');
  });
  it('still runs the photo retry pass when order selection fails', async () => {
    const f = fixture();
    await enable();
    process.env.S3_BUCKET = 'shared';
    f.order.anonymizedAt = OLD;
    jest
      .spyOn(orders, 'retentionBatch')
      .mockRejectedValue(new Error('selection failed'));
    const result = await service.run();
    expect(result.classes.orders.failed).toBe(1);
    expect(result.classes.orders.photosDeleted).toBe(1);
    expect(f.order.itemPhotoPath).toBe('');
  });
  it('records an initial config read failure as a check and preserves the original exception', async () => {
    const f = fixture();
    postgres();
    const previous = { startedAt: OLD, finishedAt: OLD };
    dbConfig.retention_last_run = previous;
    const before = JSON.stringify(f);
    const readError = new Error('config unavailable');
    systemConfig.getMany.mockRejectedValue(readError);
    await expect(service.run()).rejects.toBe(readError);
    expect(dbConfig.retention_last_check).toEqual({
      at: NOW.toISOString(),
      skippedReason: 'config_read_failed',
    });
    expect(dbConfig.retention_last_run).toBe(previous);
    expect(JSON.stringify(f)).toBe(before);
    expect(send).not.toHaveBeenCalled();
  });
  it('records a later switch read failure in last_check rather than disabled or last_run', async () => {
    fixture();
    postgres();
    dbConfig.retention_enabled = true;
    const readError = new Error('switch read failed');
    jest
      .spyOn(notifications, 'pruneExpired')
      .mockImplementation(async (cutoff, limit) => {
        systemConfig.getMany.mockRejectedValue(readError);
        return store.retentionNotification(cutoff, limit);
      });
    await expect(service.run()).rejects.toBe(readError);
    expect(dbConfig.retention_last_check).toEqual({
      at: NOW.toISOString(),
      skippedReason: 'config_read_failed',
    });
    expect(dbConfig.retention_last_run).toBeUndefined();
    expect(await auth.findLatest('member', 'password_reset')).toBeDefined();
  });
  it('records config failure while reading class settings and stops before mutation', async () => {
    fixture();
    postgres();
    dbConfig.retention_enabled = true;
    const readError = new Error('settings read failed');
    systemConfig.getMany.mockImplementation(async (keys) => {
      if (keys.includes('retention_last_run')) throw readError;
      return { retention_enabled: true };
    });
    const prune = jest.spyOn(notifications, 'pruneExpired');
    await expect(service.run()).rejects.toBe(readError);
    expect(prune).not.toHaveBeenCalled();
    expect(dbConfig.retention_last_check).toEqual({
      at: NOW.toISOString(),
      skippedReason: 'config_read_failed',
    });
  });
  it.each([false, true])(
    'a bookkeeping write failure does not replace a run result (enabled=%s)',
    async (enabled) => {
      postgres();
      dbConfig.retention_enabled = enabled;
      const warn = jest
        .spyOn(Logger.prototype, 'warn')
        .mockImplementation(() => undefined);
      systemConfig.set.mockRejectedValue(new Error('bookkeeping write failed'));
      const result = await service.run();
      expect(result.enabled).toBe(enabled);
      expect(result.skippedReason).toBe(enabled ? undefined : 'disabled');
      expect(warn).toHaveBeenCalledWith(
        expect.stringContaining('Could not persist retention run/check'),
      );
      systemConfig.set.mockImplementation(async (key, value) => {
        dbConfig[key] = value;
      });
      await expect(service.run()).resolves.toMatchObject({ enabled });
    },
  );
  it('a bookkeeping write failure never replaces the original config exception', async () => {
    postgres();
    const readError = new Error('original read failure');
    const writeError = new Error('later persistence failure');
    systemConfig.getMany.mockRejectedValue(readError);
    systemConfig.set.mockRejectedValue(writeError);
    const warn = jest
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => undefined);
    await expect(service.run()).rejects.toBe(readError);
    expect(warn).toHaveBeenCalledWith(
      expect.stringContaining('later persistence failure'),
    );
    systemConfig.getMany.mockResolvedValue({ retention_enabled: false });
    systemConfig.set.mockResolvedValue();
    await expect(service.run()).resolves.toMatchObject({
      skippedReason: 'disabled',
    });
  });
  it('queries only requested config keys using getMany', async () => {
    const keys = ['retention_enabled', ...Object.keys(RETENTION_SETTINGS)];
    const query = jest.spyOn(pg, 'query').mockResolvedValue({
      rows: [
        { key: 'retention_enabled', value: false },
        { key: 'retention_notifications_delete_after_days', value: 90 },
      ],
    } as never);
    expect(await new PostgresSystemConfigRepository(pg).getMany(keys)).toEqual({
      retention_enabled: false,
      retention_notifications_delete_after_days: 90,
    });
    expect(query).toHaveBeenCalledWith(
      'SELECT key, value FROM system_config WHERE key = ANY($1)',
      [keys],
    );
  });
  describe('encrypted archive', () => {
    function withoutArchiveKey() {
      service.onModuleDestroy();
      service = new RetentionService(
        store,
        clock,
        config,
        pg,
        uow,
        notifications,
        auth,
        devices,
        pod,
        new InMemoryProofOfPickupRepository(store),
        orders,
        new InMemoryStopRepository(store),
        new InMemoryOrderStatusHistoryRepository(store),
        upload,
        systemConfig,
        new ArchiveCipher(new ConfigService({})),
        archives,
      );
    }
    async function opened(orderId: string) {
      const entries = await archives.listForOrder(orderId);
      return entries.map((entry) => ({
        subjectType: entry.subjectType,
        subjectId: entry.subjectId,
        payload: cipher.open(
          entry.subjectType,
          entry.subjectId,
          entry,
          entry.orderId,
        ),
      }));
    }

    it('seals the exact original order, stop, history and proof text before anonymizing', async () => {
      const f = fixture();
      await enable();
      const original = { ...f.order };
      const result = await service.run();
      expect(result.classes.orders.anonymized).toBe(1);
      expect(f.order.recipientName).toBe('Anonymized');
      expect(await opened(f.order.id)).toEqual([
        {
          subjectType: 'order',
          subjectId: f.order.id,
          payload: {
            order: {
              recipientName: original.recipientName,
              recipientContact: original.recipientContact,
              recipientId: null,
              pickupAddress: original.pickupAddress,
              dropoffAddress: original.dropoffAddress,
              pickupLatitude: 14.6349,
              pickupLongitude: 121.0312,
              dropoffLatitude: 14.5547,
              dropoffLongitude: 121.0244,
              itemDescription: original.itemDescription,
              handlingNotes: 'Private',
              cancellationReason: 'Private',
            },
            stops: [
              {
                stopId: f.stop.id,
                stopType: 'delivery',
                contactName: 'Private',
                contactNumber: '09',
                address: 'Private',
                riderRemarks: 'Private',
                latitude: 14.5547,
                longitude: 121.0244,
              },
            ],
            statusHistory: [
              {
                id: f.history.id,
                toStatus: 'delivered',
                createdAt: f.history.createdAt,
                remarks: 'Private',
              },
            ],
            proofOfDeliveryRemarks: 'Private',
            proofOfPickupRemarks: 'Private',
          },
        },
      ]);
      const [entry] = await archives.listForOrder(f.order.id);
      expect(entry.keyId).toBe('k1');
      expect(entry.nonce).toHaveLength(12);
      expect(entry.authTag).toHaveLength(16);
      expect(entry.ciphertext.toString('utf8')).not.toContain(
        original.recipientName,
      );
    });

    it('seals proof remarks and coordinates before the evidence sweep clears them', async () => {
      const f = fixture();
      await enable();
      process.env.S3_BUCKET = 'shared';
      const result = await service.run();
      expect(result.classes.evidence.rowsCleared).toBe(2);
      expect(f.proof.remarks).toBeUndefined();
      expect(f.pickup.latitude).toBeUndefined();
      const entries = await opened(f.order.id);
      expect(entries).toEqual(
        expect.arrayContaining([
          {
            subjectType: 'proof_of_delivery',
            subjectId: f.proof.id,
            payload: { remarks: 'Private', latitude: 14.5, longitude: 121 },
          },
          {
            subjectType: 'proof_of_pickup',
            subjectId: f.pickup.id,
            payload: { remarks: 'Private', latitude: 14.5, longitude: 121 },
          },
        ]),
      );
      // The evidence class ran first, so the order entry no longer has
      // proof remarks to carry; they live in the evidence entries.
      const order = entries.find((entry) => entry.subjectType === 'order');
      expect(order?.payload).toMatchObject({
        proofOfDeliveryRemarks: null,
        proofOfPickupRemarks: null,
      });
      expect(entries).toHaveLength(3);
    });

    it('does not seal an evidence entry when the proof has no text or coordinates', async () => {
      const f = fixture();
      f.order.createdAt = NEW;
      f.proof.remarks = f.proof.latitude = f.proof.longitude = undefined;
      await enable();
      process.env.S3_BUCKET = 'shared';
      await service.run();
      expect(f.proof.photoPath).toBe('');
      expect(
        (await opened(f.order.id)).map((entry) => entry.subjectType),
      ).toEqual(['proof_of_pickup']);
    });

    it('without an archive key skips evidence and orders, overwrites nothing, and still runs the other classes', async () => {
      const f = fixture();
      withoutArchiveKey();
      await enable();
      process.env.S3_BUCKET = 'shared';
      const before = JSON.stringify([f.order, f.stop, f.history, f.proof]);
      const pickupBefore = JSON.stringify(f.pickup);
      const result = await service.run();
      expect(result.skippedReason).toBeUndefined();
      expect(result.classes.evidence).toEqual({
        objectsDeleted: 0,
        rowsCleared: 0,
        skippedInvalidPath: 0,
        skippedReason: 'archive_key_missing',
      });
      expect(result.classes.orders).toEqual({
        anonymized: 0,
        photosDeleted: 0,
        skippedInvalidPath: 0,
        failed: 0,
        skippedReason: 'archive_key_missing',
      });
      expect(result.classes.notifications.deleted).toBe(1);
      expect(result.classes.authCodes.deleted).toBe(1);
      expect(result.classes.deviceTokens.deleted).toBe(1);
      expect(JSON.stringify([f.order, f.stop, f.history, f.proof])).toBe(
        before,
      );
      expect(JSON.stringify(f.pickup)).toBe(pickupBefore);
      expect(send).not.toHaveBeenCalled();
      expect(store.listEncryptedArchives()).toEqual([]);
      expect((await service.getSettings()).lastRun).toEqual(result);
    });

    it('leaves every original in place when the archive write fails', async () => {
      const f = fixture();
      await enable();
      jest
        .spyOn(archives, 'insertIfAbsent')
        .mockRejectedValue(new Error('archive unavailable'));
      const before = JSON.stringify([
        f.order,
        f.stop,
        f.history,
        f.proof,
        f.pickup,
      ]);
      const result = await service.run();
      expect(result.classes.orders.anonymized).toBe(0);
      expect(result.classes.orders.failed).toBeGreaterThan(0);
      expect(
        JSON.stringify([f.order, f.stop, f.history, f.proof, f.pickup]),
      ).toBe(before);
    });

    it('a retry keeps the first archived original instead of overwriting it', async () => {
      const f = fixture();
      await enable();
      await archives.insertIfAbsent({
        subjectType: 'order',
        subjectId: f.order.id,
        orderId: f.order.id,
        ...cipher.seal('order', f.order.id, { first: true }, f.order.id),
      });
      const result = await service.run();
      expect(result.classes.orders.anonymized).toBe(1);
      expect(await opened(f.order.id)).toEqual([
        {
          subjectType: 'order',
          subjectId: f.order.id,
          payload: { first: true },
        },
      ]);
    });
  });
});
