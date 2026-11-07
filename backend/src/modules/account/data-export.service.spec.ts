import { InMemoryProfileRepository } from '../../repositories/profile.repository.memory';
import { InMemoryOrderRepository } from '../../repositories/order.repository.memory';
import { InMemoryNotificationRepository } from '../../repositories/notification.repository.memory';
import { InMemoryDeviceTokenRepository } from '../../repositories/device-token.repository.memory';
import { InMemoryDeletionRequestRepository } from '../../repositories/deletion-request.repository.memory';
import { InMemoryRiderProfileRepository } from '../../repositories/rider-profile.repository.memory';
import { InMemoryRatingRepository } from '../../repositories/rating.repository.memory';
import { InMemoryRemittanceRepository } from '../../repositories/remittance.repository.memory';
import { InMemoryProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository.memory';
import { InMemoryProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository.memory';
import { InMemoryOrderStatusHistoryRepository } from '../../repositories/order-status-history.repository.memory';
import { InMemoryAddressRepository } from '../../repositories/address.repository.memory';
import { InMemoryStopRepository } from '../../repositories/stop.repository.memory';
import { Test, TestingModule } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';

import { AppStore } from '../../store/app.store';
import { ProfileRepository } from '../../repositories/profile.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { DeletionRequestRepository } from '../../repositories/deletion-request.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { RatingRepository } from '../../repositories/rating.repository';
import { RemittanceRepository } from '../../repositories/remittance.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { AddressRepository } from '../../repositories/address.repository';
import { StopRepository } from '../../repositories/stop.repository';

import { DataExportService } from './data-export.service';
import { Profile } from '../../store/types';

// The repository factories must use the same memory mode as the other unit
// suites; these checks exercise real filtering, not mocked owner-scoped reads.
describe('Personal data export', () => {
  let module: TestingModule;
  let service: DataExportService;
  let member: Profile;
  let other: Profile;
  let orderId: string;
  beforeEach(async () => {
    module = await Test.createTestingModule({
      providers: [
        AppStore, DataExportService,
        { provide: ConfigService, useValue: { get: () => undefined } },
        { provide: ProfileRepository, useClass: InMemoryProfileRepository },
        { provide: OrderRepository, useClass: InMemoryOrderRepository },
        { provide: NotificationRepository, useClass: InMemoryNotificationRepository },
        { provide: DeviceTokenRepository, useClass: InMemoryDeviceTokenRepository },
        { provide: DeletionRequestRepository, useClass: InMemoryDeletionRequestRepository },
        { provide: RiderProfileRepository, useClass: InMemoryRiderProfileRepository },
        { provide: RatingRepository, useClass: InMemoryRatingRepository },
        { provide: RemittanceRepository, useClass: InMemoryRemittanceRepository },
        { provide: ProofOfDeliveryRepository, useClass: InMemoryProofOfDeliveryRepository },
        { provide: ProofOfPickupRepository, useClass: InMemoryProofOfPickupRepository },
        { provide: OrderStatusHistoryRepository, useClass: InMemoryOrderStatusHistoryRepository },
        { provide: AddressRepository, useClass: InMemoryAddressRepository },
        { provide: StopRepository, useClass: InMemoryStopRepository },
      ],
    })
      .compile();
    service = module.get(DataExportService);
    const profiles = module.get(ProfileRepository);
    member = await profiles.create({
      authId: 'member-auth', role: 'member', fullName: 'Export Member',
      contactNumber: '09170000000', email: 'export@example.test',
      password: 'SECRET-PASSWORD', registrationStatus: 'approved',
      avatarPath: 'PRIVATE/avatar.jpg', dcphIdPhotoPath: 'PRIVATE/id.jpg',
      isActive: true,
    });
    other = await profiles.create({
      authId: 'other-auth', role: 'member', fullName: 'Other Person',
      contactNumber: '09170000001', email: 'other@example.test',
      registrationStatus: 'approved', isActive: true,
    });
    const orders = module.get(OrderRepository);
    const input = {
      referenceCode: 'MY-REFERENCE', senderId: member.id,
      recipientName: 'Recipient', recipientContact: '09170000002',
      pickupAddress: 'Pickup', pickupLatitude: 14, pickupLongitude: 121,
      dropoffAddress: 'Dropoff', dropoffLatitude: 14, dropoffLongitude: 121,
      preferredPickupDate: '2026-11-09', preferredDeliveryDate: '2026-11-10',
      timeWindowPreference: 'morning' as const, paymentOnDelivery: true,
      cancelledAt: '2026-11-08T12:00:00.000Z',
      itemDescription: 'Parcel', itemPhotoPath: 'PRIVATE/item.jpg',
      itemLengthCm: 10, itemWeightKg: 2, isFragile: true,
      assignedHub: 'makati' as const, currentStatus: 'confirmed' as const,
      failedAttemptCount: 0,
    };
    orderId = (await orders.create(input)).id;
    await orders.create({ ...input, senderId: other.id,
      referenceCode: 'OTHER-REFERENCE' });
    await module.get(AddressRepository).create({
      profileId: other.id, label: 'OTHER-ADDRESS', formattedAddress: 'Private',
      latitude: 14, longitude: 121, isDefault: false,
    });
    const devices = module.get(DeviceTokenRepository);
    await devices.upsert({ profileId: member.id, token: 'SECRET-TOKEN',
      platform: 'android' });
    await devices.upsert({ profileId: member.id, token: 'RETIRED-TOKEN',
      platform: 'ios' });
    await devices.deactivate('RETIRED-TOKEN');
    await devices.upsert({ profileId: other.id, token: 'OTHER-TOKEN',
      platform: 'ios' });
    await module.get(DeletionRequestRepository).create({
      profileId: other.id, reason: 'OTHER-DELETION',
    });
    await module.get(NotificationRepository).create({
      recipientId: other.id, title: 'OTHER-NOTIFICATION', body: 'Private',
      isPersistentAlert: false,
    });
  });
  afterEach(async () => { await module.close(); });

  it('exports more than 200 notifications and only caller-owned data without secrets',
    async () => {
      const notifications = module.get(NotificationRepository);
      for (let i = 0; i < 205; i++) {
        await notifications.create({ recipientId: member.id,
          title: `Notice ${i}`, body: 'Body', isPersistentAlert: false });
      }
      const rider = (await module.get(RiderProfileRepository).list())[0];
      await module.get(ProofOfDeliveryRepository).create({
        orderId, stopId: 'delivery-stop', riderId: rider.id,
        photoPath: 'PRIVATE/pod.jpg', signaturePath: 'PRIVATE/signature.jpg',
        capturedAt: new Date().toISOString(), paymentStatus: 'paid',
        amountCollected: 150,
      });
      await module.get(ProofOfPickupRepository).create({
        orderId, stopId: 'pickup-stop', riderId: rider.id,
        photoPath: 'PRIVATE/pop.jpg', capturedAt: new Date().toISOString(),
      });
      await module.get(OrderStatusHistoryRepository).create({
        orderId, toStatus: 'confirmed', changedBy: other.id,
      });
      await module.get(RatingRepository).create({
        orderId, riderId: rider.id, byProfileId: member.id, stars: 5,
      });
      const readNotifications = jest.spyOn(notifications, 'listForRecipient');
      const result = await service.export(member);
      expect(readNotifications).toHaveBeenCalledTimes(1);
      expect(readNotifications).toHaveBeenCalledWith(member.id);
      expect(result.format).toBe('renier-express-data-export/1');
      expect(result.profile).toMatchObject({ hasAvatar: true, hasIdPhoto: true });
      expect(result.notifications).toHaveLength(205);
      expect(result.bookings).toHaveLength(1);
      expect(result.bookings[0]).toMatchObject({
        referenceCode: 'MY-REFERENCE', status: 'confirmed',
        itemLengthCm: 10, itemWeightKg: 2, isFragile: true,
        preferredPickupDate: '2026-11-09',
        timeWindowPreference: 'morning', paymentOnDelivery: true,
        cancelledAt: '2026-11-08T12:00:00.000Z',
        proofOfDelivery: { hasPhoto: true, hasSignature: true },
        proofOfPickup: { hasPhoto: true }, rating: { stars: 5 },
      });
      expect(result.devices).toEqual([expect.objectContaining({
        platform: 'android', isActive: true,
      })]);
      expect(result).not.toHaveProperty('rider');
      const json = JSON.stringify(result);
      for (const forbidden of [
        'password', 'passwordHash', 'password_hash', 'tokenVersion',
        'token_version', 'SECRET-', 'PRIVATE/', 'OTHER-', other.id,
        'avatarPath', 'photoPath', 'signaturePath', 'authId',
      ]) expect(json).not.toContain(forbidden);
    });

  it('waits for each chunk of 20 bookings before starting the next', async () => {
    const orders = module.get(OrderRepository);
    const { id, createdAt, updatedAt, ...input } =
      (await orders.listForSender(member.id))[0];
    void id; void createdAt; void updatedAt;
    for (let i = 1; i < 41; i++) {
      await orders.create({ ...input, referenceCode: `CHUNK-${i}` });
    }
    const pending: Array<() => void> = [];
    const history = jest.spyOn(module.get(OrderStatusHistoryRepository),
      'listForOrder').mockImplementation(() => new Promise((resolve) => {
        pending.push(() => resolve([]));
      }));
    const result = service.export(member);
    const flush = async () => {
      for (let i = 0; i < 20; i++) await Promise.resolve();
    };
    await flush();
    expect(history).toHaveBeenCalledTimes(20);
    pending.splice(0).forEach((resolve) => resolve());
    await flush();
    expect(history).toHaveBeenCalledTimes(40);
    pending.splice(0).forEach((resolve) => resolve());
    await flush();
    expect(history).toHaveBeenCalledTimes(41);
    pending.splice(0).forEach((resolve) => resolve());
    expect((await result).bookings).toHaveLength(41);
  });

  it('adds rider-only records, owned ratings and configured retention', async () => {
    const profiles = module.get(ProfileRepository);
    const riderUser = await profiles.update(member.id, { role: 'rider' });
    const rider = await module.get(RiderProfileRepository).create({
      profileId: member.id, coverageZone: ['makati'], vehiclePlate: 'ABC123',
    });
    await module.get(RemittanceRepository).create({
      riderId: rider.id, amountPhp: 300, remittedOn: '2026-11-08',
      recordedBy: other.id, note: 'Cash received',
    });
    await module.get(RatingRepository).create({
      orderId, riderId: rider.id, byProfileId: other.id,
      stars: 4, comment: 'Thanks',
    });
    await module.get(StopRepository).create({
      orderId, type: 'delivery', scheduledDate: '2026-11-08',
      address: 'Dropoff', latitude: 14, longitude: 121,
      contactName: 'Recipient', contactNumber: '09170000002',
      assignedHub: 'makati', isCompleted: true,
      completedByRiderId: rider.id, completedAt: new Date().toISOString(),
      isPriority: false,
    });
    module.get(AppStore).setSystemConfig('gps_retention_hours', 24);
    const result = await service.export(riderUser);
    expect(result.rider).toMatchObject({
      vehiclePlate: 'ABC123', coverageZone: ['makati'],
      completedDeliveries: 1,
      remittances: [{ amountPhp: 300, notes: 'Cash received',
        recordedAt: '2026-11-08' }],
      ratingsReceived: [{ stars: 4, comment: 'Thanks' }],
      locationHistoryNote:
        'Location points are kept for 24 hours and are not included.',
    });
    expect(JSON.stringify(result)).not.toContain(other.id);
  });
});
