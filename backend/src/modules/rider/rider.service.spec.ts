import { ConfigService } from '@nestjs/config';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { AuthService } from '../auth/auth.service';
import { AuthCodeService } from '../auth/auth-code.service';
import { UserService } from '../user/user.service';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { RegisterDto } from '../auth/dto/register.dto';
import { BadRequestException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRatingRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { SettingsService } from '../settings/settings.service';
import { RiderCoverageService } from './rider-coverage.service';
import { RiderService } from './rider.service';

describe('RiderService', () => {
  let store: AppStore;
  let service: RiderService;
  let authCodes: AuthCodeService;
  let users: { suspendMember: jest.Mock };
  let uow: UnitOfWork;
  let riderProfiles: RiderProfileRepository;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        {
          provide: ConfigService,
          useValue: new ConfigService({ PERSISTENCE_MODE: 'memory' }),
        },
        {
          provide: UnitOfWork,
          useValue: {
            run: (fn: () => Promise<unknown>) => fn(),
            lock: () => Promise.resolve(),
          },
        },
        { provide: AuthService, useValue: { adminResetPassword: jest.fn() } },
        { provide: AuthCodeService, useValue: { issueAndSend: jest.fn() } },
        {
          provide: UserService,
          useValue: { reactivateMember: jest.fn(), suspendMember: jest.fn() },
        },
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryRatingRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        SettingsService,
        RiderCoverageService,
        RiderService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(RiderService);
    authCodes = moduleRef.get(AuthCodeService);
    users = moduleRef.get(UserService);
    uow = moduleRef.get(UnitOfWork);
    riderProfiles = moduleRef.get(RiderProfileRepository);
  });

  const input = {
    email: 'new.rider@example.test',
    fullName: 'New Rider',
    contactNumber: '09171234567',
    coverageZone: ['Makati'],
    vehiclePlate: 'ABC 123',
  };

  it('creates an approved active rider with linked profile and strong password', async () => {
    const result = await service.createRider(input);
    const profile = store.getProfile(result.profileId)!;
    expect(profile).toMatchObject({
      role: 'rider',
      registrationStatus: 'approved',
      isActive: true,
    });
    expect(store.getRiderProfile(result.id)).toMatchObject({
      profileId: profile.id,
      vehiclePlate: input.vehiclePlate,
    });
    expect(
      await validate(
        plainToInstance(RegisterDto, {
          email: input.email,
          fullName: input.fullName,
          contactNumber: input.contactNumber,
          password: result.temporaryPassword,
        }),
      ),
    ).toEqual([]);
    expect(profile.password).toBe(result.temporaryPassword);
    expect(result).not.toHaveProperty('password');
  });

  it('rejects duplicate emails', async () => {
    await service.createRider(input);
    await expect(service.createRider(input)).rejects.toThrow(
      'Email is already registered',
    );
  });

  it('keeps the rider account when email verification cannot be sent', async () => {
    jest
      .spyOn(authCodes, 'issueAndSend')
      .mockRejectedValueOnce(new Error('Mail unavailable'));
    const result = await service.createRider(input);
    expect(store.getProfile(result.profileId)?.role).toBe('rider');
  });

  it('edits rider details without changing email', async () => {
    const rider = await service.createRider(input);
    await service.updateRider(rider.id, {
      fullName: 'Edited Rider',
      contactNumber: '09179876543',
      vehiclePlate: 'XYZ 999',
    });
    expect(store.getProfile(rider.profileId)).toMatchObject({
      fullName: 'Edited Rider',
      contactNumber: '09179876543',
      email: input.email,
    });
    expect(store.getRiderProfile(rider.id)?.vehiclePlate).toBe('XYZ 999');
  });

  it('returns rider not found for unknown ids', async () => {
    await expect(service.updateRider('missing', {})).rejects.toThrow(
      'Rider not found',
    );
    await expect(service.reactivateRider('missing')).rejects.toThrow(
      'Rider not found',
    );
    await expect(service.resetRiderPassword('missing')).rejects.toThrow(
      'Rider not found',
    );
  });

  it('excludes draft rider batches from the rider delivery list', async () => {
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const riderUser = profilesByEmail.get('rider@renierexpress.local')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const confirmedOrder = store.createOrder({
      referenceCode: 'RE-20260510-3001',
      senderId: member.id,
      recipientName: 'Confirmed Rider Stop',
      recipientContact: '09170001001',
      pickupAddress: 'Pickup A',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'Dropoff A',
      dropoffLatitude: 14.61,
      dropoffLongitude: 121.07,
      preferredPickupDate: '2026-05-10',
      preferredDeliveryDate: '2026-05-10',
      itemDescription: 'Confirmed item',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });
    const draftOrder = store.createOrder({
      referenceCode: 'RE-20260510-3002',
      senderId: member.id,
      recipientName: 'Draft Rider Stop',
      recipientContact: '09170001002',
      pickupAddress: 'Pickup B',
      pickupLatitude: 14.56,
      pickupLongitude: 121.03,
      dropoffAddress: 'Dropoff B',
      dropoffLatitude: 14.62,
      dropoffLongitude: 121.08,
      preferredPickupDate: '2026-05-10',
      preferredDeliveryDate: '2026-05-10',
      itemDescription: 'Draft item',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });

    const confirmedBatch = store.createBatch({
      batchDate: '2026-05-10',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 1,
    });
    const draftBatch = store.createBatch({
      batchDate: '2026-05-10',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 1,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    });

    store.createStop({
      orderId: confirmedOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-10',
      address: confirmedOrder.dropoffAddress,
      latitude: confirmedOrder.dropoffLatitude,
      longitude: confirmedOrder.dropoffLongitude,
      contactName: confirmedOrder.recipientName,
      contactNumber: confirmedOrder.recipientContact,
      batchId: confirmedBatch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: draftOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-10',
      address: draftOrder.dropoffAddress,
      latitude: draftOrder.dropoffLatitude,
      longitude: draftOrder.dropoffLongitude,
      contactName: draftOrder.recipientName,
      contactNumber: draftOrder.recipientContact,
      batchId: draftBatch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const deliveries = await service.getDeliveries(riderUser);
    const matchingOrderIds = deliveries.deliveries
      .filter(
        (delivery) =>
          delivery.orderId === confirmedOrder.id ||
          delivery.orderId === draftOrder.id,
      )
      .map((delivery) => delivery.orderId);

    expect(matchingOrderIds).toContain(confirmedOrder.id);
    expect(matchingOrderIds).not.toContain(draftOrder.id);
  });

  describe('suspendRider', () => {
    // Gives the rider a confirmed batch with one delivery stop.
    const seedConfirmedDelivery = (riderId: string, isCompleted: boolean) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      const order = store.createOrder({
        referenceCode: 'RE-20260510-4001',
        senderId: member.id,
        recipientName: 'Suspend Stop',
        recipientContact: '09170004001',
        pickupAddress: 'Pickup S',
        pickupLatitude: 14.55,
        pickupLongitude: 121.02,
        dropoffAddress: 'Dropoff S',
        dropoffLatitude: 14.61,
        dropoffLongitude: 121.07,
        preferredPickupDate: '2026-05-10',
        preferredDeliveryDate: '2026-05-10',
        itemDescription: 'Suspend item',
        assignedHub: 'makati',
        currentStatus: isCompleted ? 'delivered' : 'assigned',
        failedAttemptCount: 0,
      });
      const batch = store.createBatch({
        batchDate: '2026-05-10',
        assignedHub: 'makati',
        assignedRiderId: riderId,
        clusterLabel: 0,
        isManuallyCreated: false,
        isConfirmed: true,
        isRouteOptimized: false,
        stopCount: 1,
      });
      store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-10',
        address: order.dropoffAddress,
        latitude: order.dropoffLatitude,
        longitude: order.dropoffLongitude,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        batchId: batch.id,
        assignedHub: 'makati',
        isCompleted,
        isPriority: false,
      });
    };

    it('suspends a rider through its profile id and clears availability', async () => {
      const rider = await service.createRider(input);
      await riderProfiles.updateAvailability(rider.id, true);
      expect(rider.profileId).not.toBe(rider.id);

      await service.suspendRider(rider.id, 'Repeated no-shows');

      expect(users.suspendMember).toHaveBeenCalledTimes(1);
      expect(users.suspendMember).toHaveBeenCalledWith(
        rider.profileId,
        'Repeated no-shows',
      );
      expect(users.suspendMember).not.toHaveBeenCalledWith(
        rider.id,
        expect.anything(),
      );
      expect(store.getRiderProfile(rider.id)?.isAvailable).toBe(false);
    });

    it('refuses to suspend a rider holding a confirmed batch with an incomplete delivery stop', async () => {
      const rider = await service.createRider(input);
      await riderProfiles.updateAvailability(rider.id, true);
      seedConfirmedDelivery(rider.id, false);

      const attempt = service.suspendRider(rider.id);
      await expect(attempt).rejects.toBeInstanceOf(BadRequestException);
      await expect(attempt).rejects.toThrow('active route');
      expect(users.suspendMember).not.toHaveBeenCalled();
      expect(store.getRiderProfile(rider.id)?.isAvailable).toBe(true);
    });

    it('suspends a rider whose confirmed batch is fully delivered', async () => {
      const rider = await service.createRider(input);
      seedConfirmedDelivery(rider.id, true);

      await service.suspendRider(rider.id);

      expect(users.suspendMember).toHaveBeenCalledWith(
        rider.profileId,
        undefined,
      );
    });

    it('rejects an unknown rider id', async () => {
      const updateAvailability = jest.spyOn(
        riderProfiles,
        'updateAvailability',
      );
      await expect(service.suspendRider('missing')).rejects.toThrow(
        'Rider not found',
      );
      expect(updateAvailability).not.toHaveBeenCalled();
      expect(users.suspendMember).not.toHaveBeenCalled();
    });

    it('clearing availability and suspending happen in one unit of work', async () => {
      const rider = await service.createRider(input);
      let inUnitOfWork = false;
      jest.spyOn(uow, 'run').mockImplementation(async (fn) => {
        inUnitOfWork = true;
        try {
          return await fn();
        } finally {
          inUnitOfWork = false;
        }
      });
      const writes: Array<[string, boolean]> = [];
      const updateAvailability =
        riderProfiles.updateAvailability.bind(riderProfiles);
      jest
        .spyOn(riderProfiles, 'updateAvailability')
        .mockImplementation((id, isAvailable) => {
          writes.push(['updateAvailability', inUnitOfWork]);
          return updateAvailability(id, isAvailable);
        });
      users.suspendMember.mockImplementation(() => {
        writes.push(['suspendMember', inUnitOfWork]);
        return Promise.resolve();
      });

      await service.suspendRider(rider.id);

      expect(writes).toEqual([
        ['updateAvailability', true],
        ['suspendMember', true],
      ]);
    });
  });
});
