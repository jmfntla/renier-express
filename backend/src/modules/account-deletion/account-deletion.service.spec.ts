import { ClockService } from '../../common/clock/clock.service';
import { UserService } from '../user/user.service';
import { RiderService } from '../rider/rider.service';
import { AuthService } from '../auth/auth.service';
import { Test, TestingModule } from '@nestjs/testing';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { AppModule } from '../../app.module';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { DeletionRequestRepository } from '../../repositories/deletion-request.repository';
import { AddressRepository } from '../../repositories/address.repository';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { AuthCodeRepository } from '../../repositories/auth-code.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { NotificationService } from '../notification/notification.service';
import { MailService } from '../mail/mail.service';
import { UploadService } from '../upload/upload.service';
import {
  RiderCoverageService,
  RIDER_COVERAGE_LOCK,
} from '../rider/rider-coverage.service';
import { ReconciliationService } from '../reconciliation/reconciliation.service';
import { AccountDeletionService } from './account-deletion.service';
import {
  CreateDeletionRequestDto,
  RejectDeletionRequestDto,
  ListDeletionRequestsDto,
} from './deletion-request.dto';
import { memberInput, orderInput } from '../../../test/postgres/harness';

describe('Account deletion requests (memory)', () => {
  let module: TestingModule;
  let service: AccountDeletionService;
  let profiles: ProfileRepository;
  let requests: DeletionRequestRepository;
  let store: AppStore;
  let member: Profile;
  let admin: Profile;
  let notify: jest.SpyInstance;
  let deletedMail: jest.SpyInstance;
  let rejectedMail: jest.SpyInstance;
  let deleteObject: jest.SpyInstance;
  const oldMode = process.env.PERSISTENCE_MODE;
  beforeAll(() => {
    process.env.PERSISTENCE_MODE = 'memory';
  });
  afterAll(() => {
    if (oldMode === undefined) delete process.env.PERSISTENCE_MODE;
    else process.env.PERSISTENCE_MODE = oldMode;
  });
  beforeEach(async () => {
    module = await Test.createTestingModule({ imports: [AppModule] }).compile();
    service = module.get(AccountDeletionService);
    profiles = module.get(ProfileRepository);
    requests = module.get(DeletionRequestRepository);
    store = module.get(AppStore);
    member = await profiles.create(
      memberInput({ password: 'secret', fullName: 'Delete Me' }),
    );
    admin = (await profiles.listByRole('admin'))[0];
    notify = jest
      .spyOn(module.get(NotificationService), 'notify')
      .mockImplementation(() => undefined);
    deletedMail = jest
      .spyOn(module.get(MailService), 'sendAccountDeleted')
      .mockResolvedValue(true);
    rejectedMail = jest
      .spyOn(module.get(MailService), 'sendDeletionRejected')
      .mockResolvedValue(true);
    deleteObject = jest
      .spyOn(module.get(UploadService), 'deleteObject')
      .mockResolvedValue(true);
  });
  afterEach(async () => {
    await module.close();
    jest.restoreAllMocks();
  });
  const request = () =>
    service.request(member, {
      currentPassword: 'secret',
      reason: '  Goodbye  ',
    });
  it('requires the current password', async () => {
    await expect(
      service.request(member, { currentPassword: 'wrong' }),
    ).rejects.toMatchObject({
      status: 401,
      message: 'Current password is incorrect',
    });
    expect(await service.latest(member.id)).toBeNull();
  });
  it('trims the reason, gets the latest, notifies every other admin, and refuses duplicates', async () => {
    const second = await profiles.create(memberInput({ role: 'admin' }));
    const row = await request();
    expect(row.reason).toBe('Goodbye');
    expect(await service.latest(member.id)).toEqual(row);
    for (const id of [admin.id, second.id])
      expect(notify).toHaveBeenCalledWith(
        id,
        'Account deletion request',
        'Delete Me (member) asked to delete their account.',
        { deletionRequestId: row.id },
        true,
        'account',
      );
    await expect(request()).rejects.toMatchObject({
      status: 409,
      response: {
        code: 'deletion_request_pending',
        message: 'You already have a deletion request waiting for review.',
      },
    });
  });
  it('does not notify an admin about their own request', async () => {
    await profiles.update(admin.id, { password: 'secret' });
    await service.request(admin, { currentPassword: 'secret' });
    expect(notify.mock.calls.some((args) => args[0] === admin.id)).toBe(false);
  });
  it('cancels only a pending request and permits resubmission', async () => {
    await expect(service.cancel(member)).rejects.toMatchObject({ status: 404 });
    const row = await request();
    const cancelled = await service.cancel(member);
    expect(cancelled).toMatchObject({
      id: row.id,
      status: 'cancelled',
      decidedBy: member.id,
    });
    expect(cancelled.decidedAt).toBeTruthy();
    await expect(service.cancel(member)).rejects.toMatchObject({ status: 404 });
    expect((await request()).status).toBe('pending');
  });
  it('anonymizes every personal field, removes private rows, preserves the ledger and mails the OLD address after commit', async () => {
    await profiles.update(member.id, {
      avatarPath: '1700000000000.jpg',
      dcphIdPhotoPath: '1700000000001.jpg',
      pendingEmail: 'new@example.test',
      emailVerifiedAt: '2026-01-01T00:00:00Z',
      rejectionReason: 'old reason',
    });
    const oldEmail = member.email;
    const token = store.createSession(member.id).token;
    const addressRepo = module.get(AddressRepository);
    await addressRepo.create({
      profileId: member.id,
      label: 'Home',
      formattedAddress: 'Private address',
      latitude: 14,
      longitude: 121,
      isDefault: true,
    });
    await module
      .get(DeviceTokenRepository)
      .upsert({ profileId: member.id, token: 'device', platform: 'android' });
    store.setNotificationPreferences(member.id, {
      account: { inApp: false, push: false, email: true },
    });
    await module.get(AuthCodeRepository).create({
      profileId: member.id,
      purpose: 'password_reset',
      codeHash: 'hash',
      targetEmail: oldEmail,
      expiresAt: new Date(Date.now() + 600000).toISOString(),
    });
    await module.get(NotificationRepository).create({
      recipientId: member.id,
      title: 'old',
      body: 'private',
      isPersistentAlert: true,
    });
    const order = await module
      .get(OrderRepository)
      .create(orderInput(member.id, { currentStatus: 'cancelled' }));
    const row = await request();
    let committed = false;
    const uow = module.get(UnitOfWork);
    jest.spyOn(uow, 'run').mockImplementation(async (fn) => {
      const value = await fn();
      committed = true;
      return value;
    });
    const effectsAfterCommit: boolean[] = [];
    deleteObject.mockImplementation(async () => {
      effectsAfterCommit.push(committed);
      return true;
    });
    deletedMail.mockImplementation(async () => {
      effectsAfterCommit.push(committed);
      return true;
    });
    expect((await service.approve(row.id, admin)).status).toBe('approved');
    const p = (await profiles.getById(member.id))!;
    expect(p).toMatchObject({
      fullName: 'Deleted user',
      contactNumber: '',
      email: `deleted-${p.id}@deleted.invalid`,
      password: undefined,
      registrationStatus: 'rejected',
      deletedAt: expect.any(String),
      isActive: false,
      tokenVersion: 1,
    });
    for (const field of [
      'pendingEmail',
      'emailVerifiedAt',
      'avatarPath',
      'dcphIdPhotoPath',
      'rejectionReason',
    ] as const)
      expect(p[field]).toBeUndefined();
    expect(store.getSession(token)).toBeUndefined();
    expect(await addressRepo.listForProfile(p.id)).toEqual([]);
    expect(
      await module.get(DeviceTokenRepository).listForProfile(p.id),
    ).toEqual([]);
    expect(
      await module.get(AuthCodeRepository).findLatest(p.id, 'password_reset'),
    ).toBeUndefined();
    expect(
      await module.get(NotificationRepository).listForRecipient(p.id),
    ).toEqual([]);
    expect(store.getNotificationPreferences(p.id).account.email).toBe(false);
    expect(await module.get(OrderRepository).getById(order.id)).toEqual(order);
    expect(deleteObject.mock.calls).toEqual([
      ['avatars', '1700000000000.jpg'],
      ['dcph-ids', '1700000000001.jpg'],
    ]);
    expect(deletedMail).toHaveBeenCalledTimes(1);
    expect(deletedMail).toHaveBeenCalledWith(oldEmail, 'Delete Me');
    expect(effectsAfterCommit).toEqual([true, true, true]);
  });
  it('leaves everything unchanged when blocked', async () => {
    await module
      .get(OrderRepository)
      .create(orderInput(member.id, { currentStatus: 'failed_attempt' }));
    const row = await request();
    const before = { ...member };
    await expect(service.approve(row.id, admin)).rejects.toMatchObject({
      status: 409,
      response: {
        code: 'deletion_blocked',
        message: 'This account cannot be deleted yet.',
        blockers: [
          {
            code: 'bookings_in_progress',
            message: 'Has 1 booking(s) that are not finished yet.',
          },
        ],
      },
    });
    expect(await profiles.getById(member.id)).toEqual(before);
    expect((await requests.getById(row.id))?.status).toBe('pending');
    expect(deletedMail).not.toHaveBeenCalled();
    expect(deleteObject).not.toHaveBeenCalled();
  });
  it('lists member booking and COD blockers, with terminal orders excluded', async () => {
    await module.get(OrderRepository).create(
      orderInput(member.id, {
        currentStatus: 'delivered',
        paymentOnDelivery: true,
        paymentStatus: 'unpaid',
      }),
    );
    await module
      .get(OrderRepository)
      .create(orderInput(member.id, { currentStatus: 'returned_to_sender' }));
    await request();
    const list = await service.list();
    expect(list[0]).toMatchObject({
      profile: { id: member.id, email: member.email },
      daysWaiting: 0,
      blockers: [
        {
          code: 'cod_unsettled',
          message:
            'Has 1 delivered cash-on-delivery booking(s) that are not marked paid.',
        },
      ],
    });
    await service.reject(list[0].id, admin, 'finish payment');
    expect((await service.list('rejected'))[0].blockers).toEqual([]);
  });
  it('includes draft batches, outstanding cash and coverage gaps for riders', async () => {
    const riderUser = await profiles.create(
      memberInput({ role: 'rider', password: 'secret' }),
    );
    const rider = await module
      .get(RiderProfileRepository)
      .create({ profileId: riderUser.id, coverageZone: ['Laguna'] });
    jest
      .spyOn(module.get(RiderCoverageService), 'newGaps')
      .mockResolvedValue(['Laguna']);
    jest
      .spyOn(module.get(ReconciliationService), 'cashPositions')
      .mockResolvedValue({
        positions: [
          {
            riderProfileId: rider.id,
            riderName: 'Rider',
            collectedPhp: 100,
            remittedPhp: 0,
            outstandingPhp: 100,
          },
        ],
        totalOutstandingPhp: 100,
      });
    const batch = await module
      .get(BatchRepository)
      .create({ assignedRiderId: rider.id, isConfirmed: false } as Parameters<
        BatchRepository['create']
      >[0]);
    await module.get(StopRepository).create({
      batchId: batch.id,
      orderId: (await module.get(OrderRepository).create(orderInput(member.id)))
        .id,
      isCompleted: false,
    } as Parameters<StopRepository['create']>[0]);
    await service.request(riderUser, { currentPassword: 'secret' });
    const list = await service.list();
    expect(list[0].blockers).toEqual([
      {
        code: 'rider_has_batches',
        message: 'Is assigned to 1 batch(es) with deliveries still to do.',
      },
      {
        code: 'rider_cash_outstanding',
        message:
          'Still holds PHP 100.00 of collected cash that has not been remitted.',
      },
      {
        code: 'coverage_gap',
        message: 'Is the only active rider for: Laguna.',
      },
    ]);
  });
  it('takes the coverage lock first and clears nullable rider personal fields on approval', async () => {
    const riderUser = await profiles.create(
      memberInput({ role: 'rider', password: 'secret' }),
    );
    const riders = module.get(RiderProfileRepository);
    const rider = await riders.create({
      profileId: riderUser.id,
      coverageZone: [],
      vehiclePlate: 'SECRET',
    });
    await riders.updateAvailability(rider.id, true);
    const row = await service.request(riderUser, { currentPassword: 'secret' });
    const lock = jest.spyOn(module.get(UnitOfWork), 'lock');
    await service.approve(row.id, admin);
    expect(lock.mock.calls[0]).toEqual([RIDER_COVERAGE_LOCK]);
    expect(await riders.getById(rider.id)).toMatchObject({
      isAvailable: false,
      vehiclePlate: undefined,
      availabilityUpdatedAt: undefined,
    });
  });
  it('blocks removing the last active approved admin', async () => {
    for (const p of await profiles.listByRole('admin'))
      if (p.id !== admin.id) await profiles.update(p.id, { isActive: false });
    await profiles.update(admin.id, { password: 'secret' });
    await service.request(admin, { currentPassword: 'secret' });
    expect((await service.list())[0].blockers).toContainEqual({
      code: 'last_admin',
      message: 'Is the only active administrator.',
    });
  });
  it.each(['approve', 'reject'] as const)('refuses self-%s', async (action) => {
    await profiles.update(admin.id, { password: 'secret' });
    const row = await service.request(admin, { currentPassword: 'secret' });
    await expect(
      service[action](row.id, admin, 'reason'),
    ).rejects.toMatchObject({
      status: 403,
      message: 'Another administrator must handle your own deletion request.',
    });
  });
  it.each(['approved', 'rejected', 'cancelled'] as const)(
    'refuses both decisions on a %s request',
    async (status) => {
      const row = await request();
      await requests.decide(row.id, {
        status,
        decidedAt: new Date().toISOString(),
        decidedBy: admin.id,
        decisionNote: null,
      });
      for (const action of ['approve', 'reject'] as const)
        await expect(
          service[action](row.id, admin, 'reason'),
        ).rejects.toMatchObject({
          status: 409,
          response: {
            code: 'deletion_request_closed',
            message: 'This request has already been handled.',
          },
        });
    },
  );
  it('rejects with a trimmed reason, notifies and mails, then allows another request', async () => {
    const row = await request();
    expect(
      await service.reject(row.id, admin, '  Please settle cash  '),
    ).toMatchObject({
      status: 'rejected',
      decisionNote: 'Please settle cash',
      decidedBy: admin.id,
    });
    expect(notify).toHaveBeenCalledWith(
      member.id,
      'Deletion request not approved',
      'Your account deletion request was not approved: Please settle cash',
      { deletionRequestId: row.id, audience: 'requester' },
      true,
    );
    expect(rejectedMail).toHaveBeenCalledWith(
      member.email,
      member.fullName,
      'Please settle cash',
    );
    expect((await request()).id).not.toBe(row.id);
  });
  it('does not throw when mail delivery fails after approval', async () => {
    deletedMail.mockRejectedValue(new Error('mail offline'));
    const row = await request();
    expect((await service.approve(row.id, admin)).status).toBe('approved');
  });
  it('validates trimmed required rejection reasons, maximum lengths and list status', async () => {
    expect(
      await validate(
        plainToInstance(RejectDeletionRequestDto, { reason: '   ' }),
      ),
    ).not.toHaveLength(0);
    expect(
      await validate(
        plainToInstance(RejectDeletionRequestDto, { reason: 'x'.repeat(501) }),
      ),
    ).not.toHaveLength(0);
    expect(
      await validate(
        plainToInstance(CreateDeletionRequestDto, {
          currentPassword: 'secret',
          reason: 'x'.repeat(501),
        }),
      ),
    ).not.toHaveLength(0);
    expect(
      await validate(
        plainToInstance(ListDeletionRequestsDto, { status: 'wrong' }),
      ),
    ).not.toHaveLength(0);
    expect(
      plainToInstance(CreateDeletionRequestDto, {
        currentPassword: 'secret',
        reason: '  hello  ',
      }).reason,
    ).toBe('hello');
  });
  it.each([
    '../1700000000000.jpg',
    'member/1700000000000.jpg',
    ' 1700000000000.jpg',
    '1700000000000.jpg ',
    '1700000000000.jpg\n',
    'avatar.jpg',
    '1700000000000.png',
    '..',
    '001.jpg',
  ])('skips untrusted image path %j', async (path) => {
    await profiles.update(member.id, {
      avatarPath: path,
      dcphIdPhotoPath: path,
    });
    const row = await request();
    await service.approve(row.id, admin);
    expect(deleteObject).not.toHaveBeenCalled();
  });
  it('skips images shared by another profile in the same bucket', async () => {
    const other = await profiles.create(memberInput());
    await profiles.update(member.id, {
      avatarPath: '1700000000000.jpg',
      dcphIdPhotoPath: '1700000000001.jpg',
    });
    await profiles.update(other.id, {
      avatarPath: '1700000000000.jpg',
      dcphIdPhotoPath: '1700000000001.jpg',
    });
    const row = await request();
    await service.approve(row.id, admin);
    expect(deleteObject).not.toHaveBeenCalled();
    expect(
      await profiles.isImagePathReferenced(
        'avatars',
        '1700000000000.jpg',
        member.id,
      ),
    ).toBe(true);
    expect(
      await profiles.isImagePathReferenced(
        'dcph-ids',
        '1700000000001.jpg',
        other.id,
      ),
    ).toBe(false);
  });
  it.each(['returned_to_sender', 'cancelled', 'delivered'] as const)(
    'ignores incomplete stops of %s orders',
    async (status) => {
      const riderUser = await profiles.create(memberInput({ role: 'rider' }));
      const rider = await module
        .get(RiderProfileRepository)
        .create({ profileId: riderUser.id, coverageZone: [] });
      const batch = await module
        .get(BatchRepository)
        .create({ assignedRiderId: rider.id, isConfirmed: false } as Parameters<
          BatchRepository['create']
        >[0]);
      const order = await module
        .get(OrderRepository)
        .create(orderInput(member.id, { currentStatus: status }));
      await module.get(StopRepository).create({
        batchId: batch.id,
        orderId: order.id,
        type: 'delivery',
        isCompleted: false,
      } as Parameters<StopRepository['create']>[0]);
      expect(
        (await service.blockers(riderUser)).map((b) => b.code),
      ).not.toContain('rider_has_batches');
    },
  );
  it('uses isCompleted rather than completedAt for rider stops', async () => {
    const riderUser = await profiles.create(memberInput({ role: 'rider' }));
    const rider = await module
      .get(RiderProfileRepository)
      .create({ profileId: riderUser.id, coverageZone: [] });
    const batch = await module
      .get(BatchRepository)
      .create({ assignedRiderId: rider.id } as Parameters<
        BatchRepository['create']
      >[0]);
    const order = await module
      .get(OrderRepository)
      .create(orderInput(member.id));
    const stop = await module.get(StopRepository).create({
      batchId: batch.id,
      orderId: order.id,
      type: 'delivery',
      isCompleted: true,
    } as Parameters<StopRepository['create']>[0]);
    expect(
      (await service.blockers(riderUser)).map((b) => b.code),
    ).not.toContain('rider_has_batches');
    await module.get(StopRepository).update(stop.id, {
      isCompleted: false,
      completedAt: '2026-01-01T00:00:00Z',
    });
    expect((await service.blockers(riderUser)).map((b) => b.code)).toContain(
      'rider_has_batches',
    );
  });
  it('refuses every listed administrative action on a deleted member', async () => {
    await profiles.anonymize(member.id);
    const users = module.get(UserService);
    const actions = [
      () => users.verifyMember(member.id),
      () => users.rejectMember(member.id, 'Reason'),
      () => users.reactivateMember(member.id),
      () => users.suspendMember(member.id),
      () => users.suspendNonRider(member.id),
      () =>
        module.get(AuthService).adminResetPassword(member.id, 'new-password'),
    ];
    for (const action of actions) {
      await expect(action()).rejects.toMatchObject({
        status: 409,
        response: {
          code: 'account_deleted',
          message: 'This account has been deleted.',
        },
      });
    }
    expect(notify).not.toHaveBeenCalled();
    expect((await profiles.getById(member.id))?.isActive).toBe(false);
  });
  it('refuses rider reactivation, suspension and password reset after deletion', async () => {
    const p = await profiles.create(memberInput({ role: 'rider' }));
    const rider = await module
      .get(RiderProfileRepository)
      .create({ profileId: p.id, coverageZone: [] });
    await profiles.anonymize(p.id);
    const riders = module.get(RiderService);
    for (const action of [
      () => riders.reactivateRider(rider.id),
      () => riders.updateRider(rider.id, { fullName: 'Restored name' }),
      () => riders.setCoverageZone(rider.id, { coverageZone: ['Laguna'] }),
      () => riders.suspendRider(rider.id),
      () => riders.resetRiderPassword(rider.id),
    ]) {
      await expect(action()).rejects.toMatchObject({
        status: 409,
        response: { code: 'account_deleted' },
      });
    }
  });
  it('filters deleted members, pending registrations, riders, coverage counts and admin alert rosters', async () => {
    await profiles.update(member.id, {
      deletedAt: '2026-01-01T00:00:00Z',
      registrationStatus: 'pending',
    });
    const users = module.get(UserService);
    expect((await users.members()).some((p) => p.id === member.id)).toBe(false);
    expect((await users.pendingMembers()).some((p) => p.id === member.id)).toBe(
      false,
    );
    const p = await profiles.create(
      memberInput({ role: 'rider', deletedAt: '2026-01-01T00:00:00Z' }),
    );
    const rider = await module.get(RiderProfileRepository).create({
      profileId: p.id,
      coverageZone: [
        (await module.get(RiderCoverageService).report()).areas[0].name,
      ],
    });
    expect(
      (await module.get(RiderService).adminList()).some(
        (r) => r.id === rider.id,
      ),
    ).toBe(false);
    const report = await module.get(RiderCoverageService).report();
    const coverageRows = report.areas
      .flatMap((area) => area.riders)
      .filter((entry) => entry.id === rider.id);
    expect(coverageRows).not.toHaveLength(0);
    expect(coverageRows.every((entry) => !entry.isActive)).toBe(true);
    await profiles.update(admin.id, { deletedAt: '2026-01-01T00:00:00Z' });
    expect(
      (await profiles.listByRole('admin')).some((p) => p.id === admin.id),
    ).toBe(false);
  });
  it.each([
    { isActive: false },
    { registrationStatus: 'pending' as const },
    { deletedAt: '2026-01-01T00:00:00Z' },
  ])('rechecks approving admin inside the transaction: %j', async (patch) => {
    const row = await request();
    jest.spyOn(module.get(UnitOfWork), 'run').mockImplementation(async (fn) => {
      await profiles.update(admin.id, patch);
      return fn();
    });
    await expect(service.approve(row.id, admin)).rejects.toMatchObject({
      status: 403,
    });
    expect((await requests.getById(row.id))?.status).toBe('pending');
    expect((await profiles.getById(member.id))?.deletedAt).toBeUndefined();
    expect(deleteObject).not.toHaveBeenCalled();
  });
  it('skips a missing requester and purges test-profile requests on reset', async () => {
    const tagged = await profiles.create(
      memberInput({ testRunId: 'deletion-test-reset' }),
    );
    const row = await requests.create({ profileId: tagged.id, reason: null });
    const get = jest.spyOn(profiles, 'getById').mockResolvedValue(undefined);
    expect(await service.list()).toEqual([]);
    get.mockRestore();
    store.resetTestRun('deletion-test-reset');
    expect(await requests.getById(row.id)).toBeUndefined();
  });
  it('notifies only other active approved non-deleted admins', async () => {
    const active = await profiles.create(memberInput({ role: 'admin' }));
    await profiles.create(memberInput({ role: 'admin', isActive: false }));
    await profiles.create(
      memberInput({ role: 'admin', registrationStatus: 'pending' }),
    );
    await profiles.create(
      memberInput({ role: 'admin', deletedAt: '2026-01-01T00:00:00Z' }),
    );
    await profiles.update(admin.id, { password: 'secret' });
    await service.request(admin, { currentPassword: 'secret' });
    expect(notify.mock.calls.map((args) => args[0])).toEqual([active.id]);
  });
  it('uses the business clock for requests, waiting days, decisions and deletion', async () => {
    const clock = jest
      .spyOn(module.get(ClockService), 'now')
      .mockReturnValue(new Date('2030-02-01T00:00:00Z'));
    const row = await request();
    expect(row.requestedAt).toBe('2030-02-01T00:00:00.000Z');
    clock.mockReturnValue(new Date('2030-02-04T00:00:00Z'));
    expect((await service.list())[0].daysWaiting).toBe(3);
    const approved = await service.approve(row.id, admin);
    expect(approved.decidedAt).toBe('2030-02-04T00:00:00.000Z');
    expect((await profiles.getById(member.id))?.deletedAt).toBe(
      approved.decidedAt,
    );
    const other = await profiles.create(memberInput({ password: 'secret' }));
    const pending = await service.request(other, { currentPassword: 'secret' });
    const cancelled = await service.cancel(other);
    expect(cancelled.decidedAt).toBe(approved.decidedAt);
    const second = await service.request(other, { currentPassword: 'secret' });
    expect((await service.reject(second.id, admin, 'reason')).decidedAt).toBe(
      approved.decidedAt,
    );
    expect(pending.id).not.toBe(second.id);
  });
  it('memory anonymization is a no-op for a missing profile', async () => {
    await expect(profiles.anonymize('missing')).resolves.toBeUndefined();
  });
  it('sends only the dedicated rejection mail when account notification email is enabled', async () => {
    await profiles.update(member.id, {
      emailVerifiedAt: '2026-01-01T00:00:00Z',
    });
    store.setNotificationPreferences(member.id, {
      account: { inApp: true, push: false, email: true },
    });
    const row = await request();
    notify.mockRestore();
    const genericMail = jest
      .spyOn(module.get(MailService), 'sendNotificationEmail')
      .mockResolvedValue(true);
    await service.reject(row.id, admin, 'Settle payment');
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(rejectedMail).toHaveBeenCalledTimes(1);
    expect(genericMail).not.toHaveBeenCalled();
    expect(
      (
        await module.get(NotificationRepository).listForRecipient(member.id)
      ).map((n) => n.title),
    ).toContain('Deletion request not approved');
  });
});
