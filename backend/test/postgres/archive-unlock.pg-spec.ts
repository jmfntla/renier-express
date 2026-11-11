import { randomBytes } from 'crypto';
import { Logger } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import * as bcrypt from 'bcryptjs';
import { AppModule } from '../../src/app.module';
import { PgService } from '../../src/postgres/pg.service';
import { ArchiveService } from '../../src/modules/archive/archive.service';
import { RetentionService } from '../../src/modules/retention/retention.service';
import { BookingService } from '../../src/modules/booking/booking.service';
import { AccountDeletionService } from '../../src/modules/account-deletion/account-deletion.service';
import { MailService } from '../../src/modules/mail/mail.service';
import { UploadService } from '../../src/modules/upload/upload.service';
import { detachJournalTriggers } from '../../src/modules/simulation/restore-point';
import { EncryptedArchiveRepository } from '../../src/repositories/encrypted-archive.repository';
import { ProfileRepository } from '../../src/repositories/profile.repository';
import { OrderRepository } from '../../src/repositories/order.repository';
import { StopRepository } from '../../src/repositories/stop.repository';
import { OrderStatusHistoryRepository } from '../../src/repositories/order-status-history.repository';
import { ProofOfDeliveryRepository } from '../../src/repositories/proof-of-delivery.repository';
import { ProofOfPickupRepository } from '../../src/repositories/proof-of-pickup.repository';
import { RiderProfileRepository } from '../../src/repositories/rider-profile.repository';
import { Profile } from '../../src/store/types';
import { closePg, memberInput, orderInput, truncateAll } from './harness';

const OLD = '2000-01-01T00:00:00.000Z';
// Typed so the matcher can sit in an object literal without an `any`.
const anyString = expect.any(String) as unknown as string;
const REASON = 'Dispute about where the parcel was left';

/**
 * The unlock path end to end over Postgres: the real retention sweep seals and
 * blanks the rows, then the unlock decrypts what the sweep sealed. Exact
 * coordinates matter here because the sweep rounds the live ones.
 */
describe('Archive unlock over Postgres', () => {
  let module: TestingModule;
  let pg: PgService;
  let service: ArchiveService;
  let profiles: ProfileRepository;
  let admin: Profile;
  const saved = {
    PERSISTENCE_MODE: process.env.PERSISTENCE_MODE,
    JWT_SECRET: process.env.JWT_SECRET,
    ARCHIVE_ENCRYPTION_KEY: process.env.ARCHIVE_ENCRYPTION_KEY,
    ARCHIVE_ENCRYPTION_KEY_ID: process.env.ARCHIVE_ENCRYPTION_KEY_ID,
  };

  beforeAll(async () => {
    process.env.PERSISTENCE_MODE = 'postgres';
    process.env.JWT_SECRET = 'archive-unlock-pg-test-secret';
    process.env.ARCHIVE_ENCRYPTION_KEY = randomBytes(32).toString('base64');
    process.env.ARCHIVE_ENCRYPTION_KEY_ID = 'k1';
    module = await Test.createTestingModule({ imports: [AppModule] }).compile();
    pg = module.get(PgService);
    service = module.get(ArchiveService);
    profiles = module.get(ProfileRepository);
  });
  beforeEach(async () => {
    await detachJournalTriggers(pg);
    await truncateAll(pg);
    admin = await profiles.create(
      memberInput({ role: 'admin', fullName: 'Archive Admin' }),
    );
    const upload = module.get(UploadService);
    jest.spyOn(upload, 'isStorageConfigured').mockReturnValue(true);
    jest.spyOn(upload, 'deleteRetentionObject').mockResolvedValue();
    jest.spyOn(upload, 'deleteObject').mockResolvedValue(true);
    jest
      .spyOn(module.get(MailService), 'sendAccountDeleted')
      .mockResolvedValue(true);
  });
  afterEach(() => jest.restoreAllMocks());
  afterAll(async () => {
    await closePg(pg);
    await module.close();
    for (const [name, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  });

  async function seedFinishedBooking(senderPassword?: string) {
    const member = await profiles.create(
      memberInput(
        senderPassword
          ? { passwordHash: await bcrypt.hash(senderPassword, 4) }
          : {},
      ),
    );
    const riderProfile = await profiles.create(memberInput({ role: 'rider' }));
    const rider = await module
      .get(RiderProfileRepository)
      .create({ profileId: riderProfile.id, coverageZone: ['makati'] });
    const order = await module.get(OrderRepository).create(
      orderInput(member.id, {
        currentStatus: 'delivered',
        recipientName: 'Original Recipient',
        recipientContact: '09171234567',
        recipientId: member.id,
        pickupAddress: '12 Original Pickup St, QC',
        dropoffAddress: '34 Original Dropoff Ave, Makati',
        pickupLatitude: 14.634912,
        pickupLongitude: 121.031234,
        dropoffLatitude: 14.554712,
        dropoffLongitude: 121.024456,
        itemDescription: 'Original parcel',
        handlingNotes: 'Original handling',
      }),
    );
    const stop = await module.get(StopRepository).create({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2000-01-01',
      address: '34 Original Dropoff Ave, Makati',
      latitude: 14.554712,
      longitude: 121.024456,
      contactName: 'Original Recipient',
      contactNumber: '09171234567',
      assignedHub: 'makati',
      isCompleted: true,
      riderRemarks: 'Original rider remark',
      isPriority: false,
    });
    const history = await module.get(OrderStatusHistoryRepository).create({
      orderId: order.id,
      toStatus: 'delivered',
      remarks: 'Original status remark',
    });
    await module.get(ProofOfDeliveryRepository).create({
      orderId: order.id,
      stopId: stop.id,
      riderId: rider.id,
      photoPath: 'pod.jpg',
      signaturePath: 'sig.png',
      remarks: 'Original POD remark',
      capturedAt: OLD,
      latitude: 14.554799,
      longitude: 121.024499,
      paymentStatus: 'paid',
      amountCollected: 100,
    });
    await module.get(ProofOfPickupRepository).create({
      orderId: order.id,
      stopId: stop.id,
      riderId: rider.id,
      photoPath: 'pickup.jpg',
      remarks: 'Original pickup remark',
      capturedAt: OLD,
      latitude: 14.634999,
      longitude: 121.031299,
    });
    for (const table of ['orders', 'proof_of_delivery', 'proof_of_pickup'])
      await pg.query(
        `UPDATE ${table} SET created_at = $2 WHERE ${table === 'orders' ? 'id' : 'order_id'} = $1`,
        [order.id, OLD],
      );
    return { member, order, stop, history };
  }

  async function sweep() {
    const retention = module.get(RetentionService);
    await retention.update({ enabled: true });
    const run = await retention.run();
    expect(run.classes.orders).toMatchObject({ anonymized: 1, failed: 0 });
    expect(run.classes.evidence).toMatchObject({ rowsCleared: 2 });
  }

  it('unlocks the exact originals that a real sweep sealed and blanked', async () => {
    const { order, stop, history } = await seedFinishedBooking();
    await sweep();
    const live = (
      await pg.query<{
        recipient_name: string;
        pickup_latitude: number;
        anonymized_at: string;
      }>(
        'SELECT recipient_name, pickup_latitude, anonymized_at FROM orders WHERE id = $1',
        [order.id],
      )
    ).rows[0];
    expect(live.recipient_name).toBe('Anonymized');
    expect(Number(live.pickup_latitude)).toBe(14.63);

    const result = await service.unlock(admin, order.id, REASON);
    expect(result).toEqual({
      orderId: order.id,
      referenceCode: order.referenceCode,
      unlockedAt: anyString,
      order: {
        recipientName: 'Original Recipient',
        recipientContact: '09171234567',
        recipientId: order.recipientId,
        pickupAddress: '12 Original Pickup St, QC',
        dropoffAddress: '34 Original Dropoff Ave, Makati',
        pickupLatitude: 14.634912,
        pickupLongitude: 121.031234,
        dropoffLatitude: 14.554712,
        dropoffLongitude: 121.024456,
        itemDescription: 'Original parcel',
        handlingNotes: 'Original handling',
        cancellationReason: null,
      },
      stops: [
        {
          stopId: stop.id,
          stopType: 'delivery',
          contactName: 'Original Recipient',
          contactNumber: '09171234567',
          address: '34 Original Dropoff Ave, Makati',
          riderRemarks: 'Original rider remark',
          latitude: 14.554712,
          longitude: 121.024456,
        },
      ],
      statusHistory: [
        {
          id: history.id,
          toStatus: 'delivered',
          createdAt: history.createdAt,
          remarks: 'Original status remark',
        },
      ],
      // The evidence sweep ran first and sealed remarks with coordinates.
      proofOfDelivery: {
        remarks: 'Original POD remark',
        latitude: 14.554799,
        longitude: 121.024499,
      },
      proofOfPickup: {
        remarks: 'Original pickup remark',
        latitude: 14.634999,
        longitude: 121.031299,
      },
      archivedAt: {
        order: anyString,
        proofOfDelivery: anyString,
        proofOfPickup: anyString,
      },
    });
    expect(Number.isNaN(Date.parse(result.unlockedAt))).toBe(false);
    expect(await service.history(admin, order.id)).toEqual([
      {
        id: anyString,
        adminId: admin.id,
        adminName: 'Archive Admin',
        reason: REASON,
        outcome: 'opened',
        createdAt: result.unlockedAt,
      },
    ]);

    const detail = await module.get(BookingService).getBooking(admin, order.id);
    expect(detail).toMatchObject({
      anonymizedAt: live.anonymized_at,
      hasArchive: true,
    });
  });

  it('persists a failed unlock when the stored ciphertext was tampered with', async () => {
    const { order } = await seedFinishedBooking();
    await sweep();
    await pg.query(
      `UPDATE encrypted_archives SET ciphertext = set_byte(ciphertext, 0, get_byte(ciphertext, 0) # 255)
       WHERE subject_type = 'order' AND order_id = $1`,
      [order.id],
    );
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    await expect(service.unlock(admin, order.id, REASON)).rejects.toMatchObject(
      { status: 500 },
    );
    const { rows } = await pg.query(
      'SELECT admin_id, reason, outcome FROM archive_unlocks WHERE order_id = $1',
      [order.id],
    );
    expect(rows).toEqual([
      { admin_id: admin.id, reason: REASON, outcome: 'failed' },
    ]);
  });

  it('writes no unlock row for a booking without an archive', async () => {
    const { order } = await seedFinishedBooking();
    await expect(service.unlock(admin, order.id, REASON)).rejects.toMatchObject(
      { status: 404 },
    );
    const { rows } = await pg.query('SELECT 1 FROM archive_unlocks');
    expect(rows).toEqual([]);
  });

  it('leaves archives and the unlock history untouched by account deletion', async () => {
    const { member, order } = await seedFinishedBooking('secret');
    await sweep();
    await service.unlock(admin, order.id, REASON);
    const snapshot = async () =>
      (
        await pg.query(
          `SELECT id, subject_type, subject_id, order_id, key_id, nonce, ciphertext, auth_tag, created_at
             FROM encrypted_archives ORDER BY id`,
        )
      ).rows;
    const before = await snapshot();
    expect(before).toHaveLength(3);
    expect(
      await module.get(EncryptedArchiveRepository).existsForOrder(order.id),
    ).toBe(true);

    // The member who placed the booking deletes their account...
    const deletion = module.get(AccountDeletionService);
    const request = await deletion.request(member, {
      currentPassword: 'secret',
    });
    await deletion.approve(request.id, admin);
    expect((await profiles.getById(member.id))?.deletedAt).toBeTruthy();
    // ...and so does the admin who unlocked it, by another admin's approval.
    await pg.query('UPDATE profiles SET password_hash = $2 WHERE id = $1', [
      admin.id,
      await bcrypt.hash('secret', 4),
    ]);
    const other = await profiles.create(memberInput({ role: 'admin' }));
    const adminRequest = await deletion.request(admin, {
      currentPassword: 'secret',
    });
    await deletion.approve(adminRequest.id, other);

    expect(await snapshot()).toEqual(before);
    const history = await service.history(other, order.id);
    expect(history).toEqual([
      expect.objectContaining({
        adminId: admin.id,
        adminName: 'Deleted user',
        reason: REASON,
        outcome: 'opened',
      }),
    ]);
    // Still readable by a remaining admin.
    const reopened = await service.unlock(other, order.id, REASON);
    expect(reopened.order?.recipientName).toBe('Original Recipient');
  });
});
