import { PgService } from '../../src/postgres/pg.service';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { NotificationService } from '../../src/modules/notification/notification.service';
import { UploadService } from '../../src/modules/upload/upload.service';
import { UserService } from '../../src/modules/user/user.service';
import {
  closePg,
  createPgService,
  memberInput,
  orderInput,
  truncateAll,
} from './harness';

/**
 * The reported production failure, reproduced against a real database:
 *
 *   GET /admin/members -> 500
 *   TypeError: rightDate.localeCompare is not a function
 *
 * `UserService.members()` sorts on `lastBookingAt ?? createdAt`, both declared
 * `string`. In postgres mode those were `Date` objects, so the comparator threw
 * on any request. Nothing in the memory-mode suites could see it.
 */
describe('UserService.members over Postgres (integration)', () => {
  let pg: PgService;
  let profiles: PostgresProfileRepository;
  let orders: PostgresOrderRepository;
  let service: UserService;

  beforeAll(() => {
    pg = createPgService();
    profiles = new PostgresProfileRepository(pg);
    orders = new PostgresOrderRepository(pg);
    service = new UserService(
      profiles,
      orders,
      { notify: () => undefined } as unknown as NotificationService,
      {
        createSignedUrl: () => Promise.resolve(null),
      } as unknown as UploadService,
    );
  });

  beforeEach(async () => {
    await truncateAll(pg);
  });

  afterAll(async () => {
    await closePg(pg);
  });

  it('lists members without throwing', async () => {
    await profiles.create(memberInput());
    await profiles.create(memberInput({ registrationStatus: 'pending' }));

    const members = await service.members();

    expect(members).toHaveLength(2);
  });

  it('sorts members that have bookings', async () => {
    // The crash needed a member with orders: `lastBookingAt` came off the
    // orders table, and both sides of the comparator had to be non-null.
    const first = await profiles.create(memberInput());
    const second = await profiles.create(memberInput());
    await orders.create(orderInput(first.id));
    await orders.create(orderInput(second.id));

    const members = await service.members();

    expect(members).toHaveLength(2);
    for (const member of members) {
      expect(typeof member.lastBookingAt).toBe('string');
      expect(typeof member.createdAt).toBe('string');
      expect(member.bookingCount).toBe(1);
    }
  });

  it('puts pending registrations first, then active, then suspended', async () => {
    await profiles.create(memberInput({ registrationStatus: 'approved' }));
    await profiles.create(memberInput({ registrationStatus: 'pending' }));
    const suspended = await profiles.create(memberInput());
    await profiles.update(suspended.id, { isActive: false });

    const members = await service.members();

    expect(members.map((member) => member.registrationStatus)).toEqual([
      'pending',
      'approved',
      'approved',
    ]);
    expect(members[2].isActive).toBe(false);
  });

  it('reports the verification method from the stored columns', async () => {
    await profiles.create(memberInput({ dcphIdPhotoPath: 'dcph/some-id.jpg' }));

    const [member] = await service.members();

    expect(member.verificationMethod).toBe('dcph_id');
    expect(member.dcphIdPhotoPath).toBe('dcph/some-id.jpg');
  });

  it('excludes non-member roles', async () => {
    await profiles.create(memberInput());
    await profiles.create(memberInput({ role: 'rider' }));
    await profiles.create(memberInput({ role: 'admin' }));

    const members = await service.members();

    expect(members).toHaveLength(1);
  });
});
