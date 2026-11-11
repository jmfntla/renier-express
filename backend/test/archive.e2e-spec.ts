import { randomBytes, randomUUID } from 'crypto';
import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { AppStore } from '../src/store/app.store';
import { Order, Profile } from '../src/store/types';
import { ArchiveCipher } from '../src/common/crypto/archive-cipher';
import { EncryptedArchiveRepository } from '../src/repositories/encrypted-archive.repository';
import { OrderRepository } from '../src/repositories/order.repository';
import { ProfileRepository } from '../src/repositories/profile.repository';
import { BatchRepository } from '../src/repositories/batch.repository';
import { StopRepository } from '../src/repositories/stop.repository';
import { RiderProfileRepository } from '../src/repositories/rider-profile.repository';
import { memberInput, orderInput } from './postgres/harness';

// Typed so the matcher can sit in an object literal without an `any`.
const anyString = expect.any(String) as unknown as string;
const REASON = 'Customer disputes the delivery address';
const ARCHIVED_NAME = 'Archived Recipient Name';

describe('Encrypted archive HTTP (memory)', () => {
  let app: INestApplication;
  let adminToken: string;
  let memberToken: string;
  let riderToken: string;
  let member: Profile;
  let archived: Order;
  let plain: Order;
  const saved = {
    PERSISTENCE_MODE: process.env.PERSISTENCE_MODE,
    ARCHIVE_ENCRYPTION_KEY: process.env.ARCHIVE_ENCRYPTION_KEY,
    ARCHIVE_ENCRYPTION_KEY_ID: process.env.ARCHIVE_ENCRYPTION_KEY_ID,
  };

  beforeAll(async () => {
    process.env.PERSISTENCE_MODE = 'memory';
    process.env.ARCHIVE_ENCRYPTION_KEY = randomBytes(32).toString('base64');
    process.env.ARCHIVE_ENCRYPTION_KEY_ID = 'k1';
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = module.createNestApplication();
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
        transform: true,
      }),
    );
    await app.init();

    const store = app.get(AppStore);
    const profiles = app.get(ProfileRepository);
    const orders = app.get(OrderRepository);
    const stops = app.get(StopRepository);
    const token = (id: string) => store.createSession(id).token;
    adminToken = token(
      (await profiles.listByRole('admin')).find((p) => p.isActive)!.id,
    );
    member = await profiles.create(memberInput());
    memberToken = token(member.id);
    const riderProfile = await profiles.create(memberInput({ role: 'rider' }));
    riderToken = token(riderProfile.id);
    const rider = await app
      .get(RiderProfileRepository)
      .create({ profileId: riderProfile.id, coverageZone: ['makati'] });

    // What retention leaves behind: a blanked row plus its sealed original.
    archived = await orders.create(
      orderInput(member.id, {
        currentStatus: 'delivered',
        recipientName: 'Anonymized',
        recipientContact: '',
      }),
    );
    archived = await orders.update(archived.id, {
      anonymizedAt: '2026-01-02T03:04:05.000Z',
    });
    plain = await orders.create(
      orderInput(member.id, { currentStatus: 'delivered' }),
    );
    // Assign the rider to both bookings so the rider can read their detail.
    const batch = await app.get(BatchRepository).create({
      batchDate: '2026-01-01',
      assignedHub: 'makati',
      assignedRiderId: rider.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 2,
    });
    for (const order of [archived, plain]) {
      await stops.create({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-01-01',
        address: 'Anonymized',
        latitude: 14.55,
        longitude: 121.02,
        contactName: 'Anonymized',
        contactNumber: '',
        assignedHub: 'makati',
        isCompleted: true,
        isPriority: false,
        batchId: batch.id,
      });
    }
    const cipher = app.get(ArchiveCipher);
    await app.get(EncryptedArchiveRepository).insertIfAbsent({
      subjectType: 'order',
      subjectId: archived.id,
      orderId: archived.id,
      ...cipher.seal(
        'order',
        archived.id,
        {
          order: {
            recipientName: ARCHIVED_NAME,
            recipientContact: '09179998888',
            recipientId: null,
            pickupAddress: '1 Original Pickup Rd',
            dropoffAddress: '2 Original Dropoff Rd',
            pickupLatitude: 14.634912,
            pickupLongitude: 121.031234,
            dropoffLatitude: 14.554712,
            dropoffLongitude: 121.024456,
            itemDescription: 'Original item',
            handlingNotes: null,
            cancellationReason: null,
          },
          stops: [],
          statusHistory: [],
          proofOfDeliveryRemarks: null,
          proofOfPickupRemarks: null,
        },
        archived.id,
      ),
    });
  });
  afterAll(async () => {
    await app.close();
    for (const [name, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  });

  const unlockPath = (id: string) => `/admin/bookings/${id}/archive/unlock`;
  const historyPath = (id: string) => `/admin/bookings/${id}/archive/unlocks`;

  it('unlocks through HTTP and lists the unlock', async () => {
    const unlocked = await request(app.getHttpServer())
      .post(unlockPath(archived.id))
      .auth(adminToken, { type: 'bearer' })
      .send({ reason: `  ${REASON}  ` })
      .expect(200);
    expect(unlocked.body).toMatchObject({
      orderId: archived.id,
      referenceCode: archived.referenceCode,
      unlockedAt: anyString,
      order: {
        recipientName: ARCHIVED_NAME,
        recipientContact: '09179998888',
        pickupLatitude: 14.634912,
        dropoffLongitude: 121.024456,
      },
      stops: [],
      statusHistory: [],
      proofOfDelivery: null,
      proofOfPickup: null,
      archivedAt: {
        order: anyString,
        proofOfDelivery: null,
        proofOfPickup: null,
      },
    });
    const history = await request(app.getHttpServer())
      .get(historyPath(archived.id))
      .auth(adminToken, { type: 'bearer' })
      .expect(200);
    expect(history.body).toEqual([
      {
        id: anyString,
        adminId: anyString,
        adminName: anyString,
        reason: REASON,
        outcome: 'opened',
        createdAt: (unlocked.body as { unlockedAt: string }).unlockedAt,
      },
    ]);
  });

  it('rejects a short, long or missing reason with the contract message', async () => {
    for (const body of [
      {},
      { reason: '   too short   ' },
      { reason: 'x'.repeat(501) },
      { reason: 1234567890 },
    ]) {
      const response = await request(app.getHttpServer())
        .post(unlockPath(archived.id))
        .auth(adminToken, { type: 'bearer' })
        .send(body)
        .expect(400);
      expect((response.body as { message: unknown }).message).toEqual([
        'Enter a reason of at least 10 characters.',
      ]);
    }
    await request(app.getHttpServer())
      .post(unlockPath(archived.id))
      .auth(adminToken, { type: 'bearer' })
      .send({ reason: REASON, extra: true })
      .expect(400);
  });

  it('404s for a booking without an archive and 400s for a malformed id', async () => {
    for (const id of [plain.id, randomUUID()]) {
      const response = await request(app.getHttpServer())
        .post(unlockPath(id))
        .auth(adminToken, { type: 'bearer' })
        .send({ reason: REASON })
        .expect(404);
      expect((response.body as { message: unknown }).message).toBe(
        'This booking has no archived details.',
      );
    }
    await request(app.getHttpServer())
      .post(unlockPath('not-a-uuid'))
      .auth(adminToken, { type: 'bearer' })
      .send({ reason: REASON })
      .expect(400);
  });

  it('restricts both endpoints to admins', async () => {
    for (const token of [memberToken, riderToken]) {
      await request(app.getHttpServer())
        .post(unlockPath(archived.id))
        .auth(token, { type: 'bearer' })
        .send({ reason: REASON })
        .expect(403);
      await request(app.getHttpServer())
        .get(historyPath(archived.id))
        .auth(token, { type: 'bearer' })
        .expect(403);
    }
    await request(app.getHttpServer())
      .post(unlockPath(archived.id))
      .send({ reason: REASON })
      .expect(401);
  });

  it('adds anonymizedAt and hasArchive to the admin booking detail only', async () => {
    const detail = (token: string, id: string) =>
      request(app.getHttpServer())
        .get(`/bookings/${id}`)
        .auth(token, { type: 'bearer' })
        .expect(200);
    expect((await detail(adminToken, archived.id)).body).toMatchObject({
      anonymizedAt: '2026-01-02T03:04:05.000Z',
      hasArchive: true,
    });
    expect((await detail(adminToken, plain.id)).body).toMatchObject({
      anonymizedAt: null,
      hasArchive: false,
    });
    for (const token of [memberToken, riderToken]) {
      for (const id of [archived.id, plain.id]) {
        const body = (await detail(token, id)).body as Record<string, unknown>;
        expect(body).not.toHaveProperty('anonymizedAt');
        expect(body).not.toHaveProperty('hasArchive');
      }
    }
  });

  it('keeps archived details out of the member data export', async () => {
    const response = await request(app.getHttpServer())
      .get('/me/export')
      .auth(memberToken, { type: 'bearer' })
      .expect(200);
    const text = JSON.stringify(response.body);
    expect((response.body as { bookings: unknown[] }).bookings).toHaveLength(2);
    for (const leak of [
      ARCHIVED_NAME,
      '09179998888',
      'Original Pickup',
      'ciphertext',
      'hasArchive',
      'anonymizedAt',
      REASON,
    ]) {
      expect(text).not.toContain(leak);
    }
  });
});
