import { randomBytes, randomUUID } from 'crypto';
import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test, TestingModule } from '@nestjs/testing';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { AppModule } from '../../app.module';
import { ArchiveCipher } from '../../common/crypto/archive-cipher';
import { EncryptedArchiveRepository } from '../../repositories/encrypted-archive.repository';
import { ArchiveUnlockRepository } from '../../repositories/archive-unlock.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { Order, Profile } from '../../store/types';
import { memberInput, orderInput } from '../../../test/postgres/harness';
import {
  ARCHIVE_ADMIN_REQUIRED_MESSAGE,
  ARCHIVE_DECRYPT_FAILED_MESSAGE,
  ARCHIVE_KEY_MISSING_MESSAGE,
  ARCHIVE_NOT_FOUND_MESSAGE,
  ArchiveService,
} from './archive.service';
import { ARCHIVE_REASON_MESSAGE, UnlockArchiveDto } from './archive-unlock.dto';

// ConfigService also reads process.env, which carries this suite's key.
function config(values: Record<string, string>): ConfigService {
  return { get: (name: string) => values[name] } as unknown as ConfigService;
}

const REASON = 'Customer dispute about the delivery address';

const ORIGINAL = {
  recipientName: 'Maria Santos',
  recipientContact: '09171112222',
  recipientId: null as string | null,
  pickupAddress: '12 Real Pickup St, Quezon City',
  dropoffAddress: '34 Real Dropoff Ave, Makati',
  pickupLatitude: 14.634912,
  pickupLongitude: 121.031234,
  dropoffLatitude: 14.554712,
  dropoffLongitude: 121.024456,
  itemDescription: 'Birthday cake',
  handlingNotes: 'Keep cold',
  cancellationReason: null,
};

describe('ArchiveService (memory)', () => {
  let module: TestingModule;
  let service: ArchiveService;
  let cipher: ArchiveCipher;
  let archives: EncryptedArchiveRepository;
  let unlocks: ArchiveUnlockRepository;
  let orders: OrderRepository;
  let profiles: ProfileRepository;
  let admin: Profile;
  let member: Profile;
  const oldMode = process.env.PERSISTENCE_MODE;
  const oldKey = process.env.ARCHIVE_ENCRYPTION_KEY;
  const oldKeyId = process.env.ARCHIVE_ENCRYPTION_KEY_ID;

  beforeAll(() => {
    process.env.PERSISTENCE_MODE = 'memory';
    process.env.ARCHIVE_ENCRYPTION_KEY = randomBytes(32).toString('base64');
    process.env.ARCHIVE_ENCRYPTION_KEY_ID = 'k1';
  });
  afterAll(() => {
    for (const [name, value] of [
      ['PERSISTENCE_MODE', oldMode],
      ['ARCHIVE_ENCRYPTION_KEY', oldKey],
      ['ARCHIVE_ENCRYPTION_KEY_ID', oldKeyId],
    ] as const) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  });
  beforeEach(async () => {
    module = await Test.createTestingModule({ imports: [AppModule] }).compile();
    service = module.get(ArchiveService);
    cipher = module.get(ArchiveCipher);
    archives = module.get(EncryptedArchiveRepository);
    unlocks = module.get(ArchiveUnlockRepository);
    orders = module.get(OrderRepository);
    profiles = module.get(ProfileRepository);
    admin = await profiles.create(
      memberInput({ role: 'admin', fullName: 'Audit Admin' }),
    );
    member = await profiles.create(memberInput());
  });
  afterEach(async () => {
    await module.close();
    jest.restoreAllMocks();
  });

  async function anonymizedOrder(): Promise<Order> {
    const order = await orders.create(
      orderInput(member.id, { currentStatus: 'delivered' }),
    );
    return orders.update(order.id, { anonymizedAt: new Date().toISOString() });
  }
  async function seal(
    subjectType: 'order' | 'proof_of_delivery' | 'proof_of_pickup',
    subjectId: string,
    orderId: string,
    payload: unknown,
    with_: ArchiveCipher = cipher,
  ) {
    await archives.insertIfAbsent({
      subjectType,
      subjectId,
      orderId,
      ...with_.seal(subjectType, subjectId, payload, orderId),
    });
  }
  function orderPayload(
    overrides: Partial<{
      proofOfDeliveryRemarks: string | null;
      proofOfPickupRemarks: string | null;
    }> = {},
  ) {
    return {
      order: ORIGINAL,
      stops: [
        {
          stopId: 'stop-1',
          stopType: 'delivery',
          contactName: 'Maria Santos',
          contactNumber: '09171112222',
          address: '34 Real Dropoff Ave, Makati',
          riderRemarks: 'Left with guard',
          latitude: 14.554712,
          longitude: 121.024456,
        },
      ],
      statusHistory: [
        {
          id: 'history-1',
          toStatus: 'delivered',
          createdAt: '2020-01-01T00:00:00.000Z',
          remarks: 'Handed to Maria',
        },
      ],
      proofOfDeliveryRemarks: 'Order-entry POD remark',
      proofOfPickupRemarks: null,
      ...overrides,
    };
  }

  it('opens every entry, returns the originals and records the unlock', async () => {
    const order = await anonymizedOrder();
    await seal('order', order.id, order.id, orderPayload());
    const podId = randomUUID();
    await seal('proof_of_delivery', podId, order.id, {
      remarks: 'Evidence POD remark',
      latitude: 14.554799,
      longitude: 121.024499,
    });

    const result = await service.unlock(admin, order.id, REASON);

    const entries = await archives.listForOrder(order.id);
    const at = (type: string) =>
      entries.find((entry) => entry.subjectType === type)!.createdAt;
    const [audit] = await unlocks.listForOrder(order.id);
    expect(result).toEqual({
      orderId: order.id,
      referenceCode: order.referenceCode,
      unlockedAt: audit.createdAt,
      order: ORIGINAL,
      stops: orderPayload().stops,
      statusHistory: orderPayload().statusHistory,
      proofOfDelivery: {
        remarks: 'Evidence POD remark',
        latitude: 14.554799,
        longitude: 121.024499,
      },
      proofOfPickup: null,
      archivedAt: {
        order: at('order'),
        proofOfDelivery: at('proof_of_delivery'),
        proofOfPickup: null,
      },
    });
    expect(audit).toMatchObject({
      orderId: order.id,
      adminId: admin.id,
      reason: REASON,
      outcome: 'opened',
    });
    expect(await service.history(admin, order.id)).toEqual([
      {
        id: audit.id,
        adminId: admin.id,
        adminName: 'Audit Admin',
        reason: REASON,
        outcome: 'opened',
        createdAt: audit.createdAt,
      },
    ]);
  });

  it('returns only the contract fields, whatever else a payload carries', async () => {
    const order = await anonymizedOrder();
    const payload = orderPayload();
    await seal('order', order.id, order.id, {
      ...payload,
      extra: 'secret',
      order: { ...payload.order, senderId: 'not-for-unlock' },
      stops: [{ ...payload.stops[0], batchId: 'internal' }],
    });
    const result = await service.unlock(admin, order.id, REASON);
    expect(JSON.stringify(result)).not.toContain('not-for-unlock');
    expect(JSON.stringify(result)).not.toContain('internal');
    expect(result).not.toHaveProperty('extra');
    expect(Object.keys(result.order!).sort()).toEqual(
      Object.keys(ORIGINAL).sort(),
    );
  });

  it('falls back to the order entry remarks for proof the evidence sweep never archived', async () => {
    const order = await anonymizedOrder();
    await seal(
      'order',
      order.id,
      order.id,
      orderPayload({
        proofOfDeliveryRemarks: 'From the order entry',
        proofOfPickupRemarks: 'Pickup from the order entry',
      }),
    );
    // Evidence entry without remarks: coordinates from it, remarks from the
    // order entry.
    await seal('proof_of_pickup', randomUUID(), order.id, {
      remarks: null,
      latitude: 14.6,
      longitude: 121.03,
    });
    const result = await service.unlock(admin, order.id, REASON);
    expect(result.proofOfDelivery).toEqual({
      remarks: 'From the order entry',
      latitude: null,
      longitude: null,
    });
    expect(result.proofOfPickup).toEqual({
      remarks: 'Pickup from the order entry',
      latitude: 14.6,
      longitude: 121.03,
    });
    expect(result.archivedAt.proofOfPickup).toEqual(expect.any(String));
    expect(result.archivedAt.proofOfDelivery).toBeNull();
  });

  it('returns a null order when only evidence was archived', async () => {
    const order = await orders.create(
      orderInput(member.id, { currentStatus: 'delivered' }),
    );
    await seal('proof_of_delivery', randomUUID(), order.id, {
      remarks: 'Evidence only',
      latitude: 1,
      longitude: 2,
    });
    const result = await service.unlock(admin, order.id, REASON);
    expect(result).toMatchObject({
      order: null,
      stops: [],
      statusHistory: [],
      proofOfDelivery: { remarks: 'Evidence only', latitude: 1, longitude: 2 },
      proofOfPickup: null,
      archivedAt: { order: null, proofOfPickup: null },
    });
  });

  it('404s without writing anything when there is no archive', async () => {
    const order = await anonymizedOrder();
    for (const id of [order.id, randomUUID()]) {
      await expect(service.unlock(admin, id, REASON)).rejects.toMatchObject({
        status: 404,
        message: ARCHIVE_NOT_FOUND_MESSAGE,
      });
      expect(await unlocks.listForOrder(id)).toEqual([]);
    }
  });

  it('503s without writing anything when no key is set up', async () => {
    const order = await anonymizedOrder();
    await seal('order', order.id, order.id, orderPayload());
    const keyless = new ArchiveService(
      new ArchiveCipher(config({})),
      archives,
      unlocks,
      orders,
      profiles,
    );
    const failure = await keyless
      .unlock(admin, order.id, REASON)
      .catch((error: unknown) => error);
    expect(failure).toMatchObject({ status: 503 });
    expect((failure as { message: string }).message).toBe(
      ARCHIVE_KEY_MISSING_MESSAGE,
    );
    expect(await unlocks.listForOrder(order.id)).toEqual([]);
  });

  it('records a failed unlock and 500s on a tampered entry, logging ids but never the payload', async () => {
    const order = await anonymizedOrder();
    await seal('order', order.id, order.id, orderPayload());
    const [entry] = await archives.listForOrder(order.id);
    entry.ciphertext[0] ^= 0xff;
    const log = jest
      .spyOn(Logger.prototype, 'error')
      .mockImplementation(() => undefined);

    const failure = await service
      .unlock(admin, order.id, REASON)
      .catch((error: unknown) => error);
    expect(failure).toMatchObject({ status: 500 });
    expect((failure as { message: string }).message).toBe(
      ARCHIVE_DECRYPT_FAILED_MESSAGE,
    );
    const [audit] = await unlocks.listForOrder(order.id);
    expect(audit).toMatchObject({
      adminId: admin.id,
      reason: REASON,
      outcome: 'failed',
    });
    const logged = log.mock.calls.map((call) => String(call[0])).join('\n');
    expect(logged).toContain(order.id);
    expect(logged).toContain('key "k1"');
    expect(logged).not.toContain('Maria');
    expect(logged).not.toContain(process.env.ARCHIVE_ENCRYPTION_KEY);
    expect((await service.history(admin, order.id))[0].outcome).toBe('failed');
  });

  it('records a failed unlock for an entry sealed under an unknown key id', async () => {
    const order = await anonymizedOrder();
    const other = new ArchiveCipher(
      config({
        ARCHIVE_ENCRYPTION_KEY: randomBytes(32).toString('base64'),
        ARCHIVE_ENCRYPTION_KEY_ID: 'retired',
      }),
    );
    await seal('order', order.id, order.id, orderPayload(), other);
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    await expect(service.unlock(admin, order.id, REASON)).rejects.toMatchObject(
      { status: 500 },
    );
    expect((await unlocks.listForOrder(order.id))[0].outcome).toBe('failed');
  });

  it.each([
    ['a member', { role: 'member' as const }],
    ['a pending admin', { registrationStatus: 'pending' as const }],
    ['a suspended admin', { isActive: false }],
    ['a deleted admin', { deletedAt: '2026-01-01T00:00:00.000Z' }],
  ])('refuses %s without writing anything', async (_label, patch) => {
    const order = await anonymizedOrder();
    await seal('order', order.id, order.id, orderPayload());
    const caller = await profiles.create(
      memberInput({ role: 'admin', ...patch }),
    );
    await expect(
      service.unlock(caller, order.id, REASON),
    ).rejects.toMatchObject({
      status: 403,
      message: ARCHIVE_ADMIN_REQUIRED_MESSAGE,
    });
    expect(await unlocks.listForOrder(order.id)).toEqual([]);
    await expect(service.history(caller, order.id)).rejects.toMatchObject({
      status: 403,
      message: ARCHIVE_ADMIN_REQUIRED_MESSAGE,
    });
  });

  it('refuses an entry moved onto another booking', async () => {
    const order = await anonymizedOrder();
    const other = await anonymizedOrder();
    await archives.insertIfAbsent({
      subjectType: 'order',
      subjectId: order.id,
      orderId: other.id,
      ...cipher.seal('order', order.id, orderPayload(), order.id),
    });
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    await expect(service.unlock(admin, other.id, REASON)).rejects.toMatchObject(
      { status: 500 },
    );
    expect((await unlocks.listForOrder(other.id))[0].outcome).toBe('failed');
  });

  it('lists unlock history newest first with the admin names', async () => {
    const order = await anonymizedOrder();
    await seal('order', order.id, order.id, orderPayload());
    const second = await profiles.create(
      memberInput({ role: 'admin', fullName: 'Second Admin' }),
    );
    await service.unlock(admin, order.id, 'First reason for unlocking');
    await service.unlock(second, order.id, 'Second reason for unlocking');
    const history = await service.history(admin, order.id);
    expect(history.map((row) => [row.adminName, row.reason])).toEqual([
      ['Second Admin', 'Second reason for unlocking'],
      ['Audit Admin', 'First reason for unlocking'],
    ]);
    expect(await service.history(admin, randomUUID())).toEqual([]);
  });
});

describe('UnlockArchiveDto', () => {
  async function errors(body: unknown) {
    const dto = plainToInstance(UnlockArchiveDto, body);
    return {
      dto,
      messages: (await validate(dto)).flatMap((error) =>
        Object.values(error.constraints ?? {}),
      ),
    };
  }
  it.each([
    [{}],
    [{ reason: null }],
    [{ reason: 12345678901 }],
    [{ reason: '' }],
    [{ reason: '   short   ' }],
    [{ reason: '123456789' }],
    [{ reason: `  ${'x'.repeat(9)}  ` }],
    [{ reason: 'x'.repeat(501) }],
  ])('rejects %j with one message', async (body) => {
    expect((await errors(body)).messages).toEqual([ARCHIVE_REASON_MESSAGE]);
  });
  it('accepts 10 and 500 characters after trimming, and trims', async () => {
    for (const reason of ['x'.repeat(10), 'x'.repeat(500)]) {
      expect((await errors({ reason: `  ${reason}  ` })).messages).toEqual([]);
    }
    expect((await errors({ reason: `  ${REASON}  ` })).dto.reason).toBe(REASON);
  });
});
