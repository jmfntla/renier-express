import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../../src/app.module';
import { PgService } from '../../src/postgres/pg.service';
import { RiderProfileRepository } from '../../src/repositories/rider-profile.repository';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { memberInput, truncateAll } from './harness';

describe('Admin rider management over Postgres', () => {
  let app: INestApplication<App>;
  let pg: PgService;
  let riders: RiderProfileRepository;
  let adminToken: string;
  const input = {
    fullName: 'New Rider',
    email: 'new.rider@example.test',
    contactNumber: '09171234567',
    coverageZone: ['Makati'],
    vehiclePlate: 'ABC 123',
  };
  const previousSecret = process.env.JWT_SECRET;
  const previousPush = process.env.PUSH_TRANSPORT;

  beforeAll(async () => {
    process.env.JWT_SECRET = 'rider-pg-test-secret';
    process.env.PUSH_TRANSPORT = 'log';
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = module.createNestApplication();
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
      }),
    );
    await app.init();
    pg = module.get(PgService);
    riders = module.get(RiderProfileRepository);
  });

  beforeEach(async () => {
    await truncateAll(pg);
    await new PostgresProfileRepository(pg).create(
      memberInput({
        role: 'admin',
        email: 'admin@example.test',
        passwordHash: await bcrypt.hash('Admin123!', 10),
      }),
    );
    const login = await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: 'admin@example.test', password: 'Admin123!' })
      .expect(201);
    adminToken = (login.body as { accessToken: string }).accessToken;
  });

  afterEach(() => jest.restoreAllMocks());
  afterAll(async () => {
    await app.close();
    if (previousSecret === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = previousSecret;
    if (previousPush === undefined) delete process.env.PUSH_TRANSPORT;
    else process.env.PUSH_TRANSPORT = previousPush;
  });

  async function createRider() {
    const response = await request(app.getHttpServer())
      .post('/admin/riders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send(input)
      .expect(201);
    return response.body as {
      id: string;
      profileId: string;
      temporaryPassword: string;
    };
  }

  it('persists the hash, role, approval, active flag and vehicle plate', async () => {
    const body = await createRider();
    const { rows } = await pg.query<{ password_hash: string }>(
      'SELECT p.*, r.vehicle_plate FROM profiles p JOIN rider_profiles r ON r.profile_id = p.id WHERE r.id = $1',
      [body.id],
    );
    expect(rows[0]).toMatchObject({
      role: 'rider',
      registration_status: 'approved',
      is_active: true,
      vehicle_plate: 'ABC 123',
    });
    expect(rows[0].password_hash).not.toBe(body.temporaryPassword);
    expect(
      await bcrypt.compare(body.temporaryPassword, rows[0].password_hash),
    ).toBe(true);
    expect(body).not.toHaveProperty('passwordHash');
    const login = await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: input.email, password: body.temporaryPassword })
      .expect(201);
    expect((login.body as { profile: { role: string } }).profile.role).toBe(
      'rider',
    );
    await request(app.getHttpServer())
      .patch(`/admin/riders/${body.id}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        fullName: 'Edited Rider',
        contactNumber: '09179876543',
        vehiclePlate: 'XYZ 999',
      })
      .expect(200);
    const edited = await pg.query(
      'SELECT p.full_name, p.contact_number, p.email, r.vehicle_plate FROM profiles p JOIN rider_profiles r ON r.profile_id = p.id WHERE r.id = $1',
      [body.id],
    );
    expect(edited.rows[0]).toMatchObject({
      full_name: 'Edited Rider',
      contact_number: '09179876543',
      email: input.email,
      vehicle_plate: 'XYZ 999',
    });
  });

  it('rolls back the profile if the linked rider insert fails', async () => {
    // Force a real SQL failure after the profile INSERT on the same transaction client.
    jest.spyOn(riders, 'create').mockImplementation(async () => {
      await pg.query('INSERT INTO rider_profiles (profile_id) VALUES ($1)', [
        '00000000-0000-0000-0000-000000000000',
      ]);
      throw new Error('Expected foreign key failure');
    });
    await request(app.getHttpServer())
      .post('/admin/riders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send(input)
      .expect(500);
    const result = await pg.query('SELECT id FROM profiles WHERE email = $1', [
      input.email,
    ]);
    expect(result.rows).toEqual([]);
  });

  it('reset revokes the old token and replaces the password', async () => {
    const body = await createRider();
    const oldLogin = await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: input.email, password: body.temporaryPassword })
      .expect(201);
    const reset = await request(app.getHttpServer())
      .post(`/admin/riders/${body.id}/reset-password`)
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(201);
    await request(app.getHttpServer())
      .get('/rider/profile')
      .set(
        'Authorization',
        `Bearer ${(oldLogin.body as { accessToken: string }).accessToken}`,
      )
      .expect(401);
    await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: input.email, password: body.temporaryPassword })
      .expect(401);
    await request(app.getHttpServer())
      .post('/auth/login')
      .send({
        email: input.email,
        password: (reset.body as { temporaryPassword: string })
          .temporaryPassword,
      })
      .expect(201);
    const notifications = await pg.query(
      'SELECT * FROM notifications WHERE recipient_id = $1',
      [body.profileId],
    );
    expect(JSON.stringify(notifications.rows)).not.toContain(
      (reset.body as { temporaryPassword: string }).temporaryPassword,
    );
  });

  describe('coverage fail-safe', () => {
    const addRider = async (email: string, coverageZone: string[]) => {
      const response = await request(app.getHttpServer())
        .post('/admin/riders')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ ...input, email, coverageZone })
        .expect(201);
      return (response.body as { id: string }).id;
    };
    const patchZones = (id: string, coverageZone: string[]) =>
      request(app.getHttpServer())
        .patch(`/admin/riders/${id}/coverage-zone`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ coverageZone });
    const suspend = (id: string, body: object = {}) =>
      request(app.getHttpServer())
        .post(`/admin/riders/${id}/suspend`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send(body);

    it('reports coverage from stored rows, town names included', async () => {
      const id = await addRider('a@example.test', ['Laguna']);
      await riders.updateCoverageZone(id, ['Calamba', 'South Metro']);
      const response = await request(app.getHttpServer())
        .get('/admin/coverage')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);
      const body = response.body as {
        isFullyCovered: boolean;
        uncoveredAreas: string[];
        ridersNeedingReview: { unrecognizedZones: string[] }[];
      };
      expect(body.isFullyCovered).toBe(false);
      expect(body.uncoveredAreas).not.toContain('Laguna');
      expect(body.uncoveredAreas).toContain('Cavite');
      expect(body.ridersNeedingReview[0].unrecognizedZones).toEqual([
        'South Metro',
      ]);
    });

    // The advisory lock does nothing in memory mode, so only this proves it.
    it('never lets concurrent edits empty an area', async () => {
      for (let round = 0; round < 5; round += 1) {
        await pg.query('DELETE FROM rider_profiles');
        const first = await addRider(`a${round}@example.test`, [
          'Laguna',
          'Cavite',
        ]);
        const second = await addRider(`b${round}@example.test`, [
          'Laguna',
          'Pampanga',
        ]);
        const results = await Promise.all([
          patchZones(first, ['Cavite']),
          patchZones(second, ['Pampanga']),
        ]);
        expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
        const rows = await riders.list();
        expect(
          rows.filter((rider) => rider.coverageZone.includes('Laguna')),
        ).toHaveLength(1);
      }
    });

    it('never lets an edit and a suspension race an area empty', async () => {
      for (let round = 0; round < 5; round += 1) {
        await pg.query('DELETE FROM rider_profiles');
        const first = await addRider(`c${round}@example.test`, [
          'Laguna',
          'Cavite',
        ]);
        const second = await addRider(`d${round}@example.test`, ['Laguna']);
        const results = await Promise.all([
          patchZones(first, ['Cavite']),
          suspend(second),
        ]);
        const statuses = results.map((r) => r.status);
        expect(statuses.filter((status) => status === 409)).toHaveLength(1);
      }
    });

    it('keeps the suspension gate through the members route', async () => {
      const id = await addRider('e@example.test', ['Laguna']);
      const rider = await riders.getById(id);
      await request(app.getHttpServer())
        .post(`/admin/members/${rider!.profileId}/suspend`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({})
        .expect(400);
      await suspend(id).expect(409);
      await suspend(id, { acknowledgeCoverageGap: true }).expect(201);
    });
  });
});
