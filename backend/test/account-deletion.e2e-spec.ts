import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { ProfileRepository } from '../src/repositories/profile.repository';
import { AppStore } from '../src/store/app.store';
import { memberInput } from './postgres/harness';

describe('Account deletion HTTP flow (memory)', () => {
  let app: INestApplication;
  let token: string;
  let adminToken: string;
  let email: string;
  const oldMode = process.env.PERSISTENCE_MODE;
  beforeAll(async () => {
    process.env.PERSISTENCE_MODE = 'memory';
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
    const profiles = app.get(ProfileRepository);
    const member = await profiles.create(
      memberInput({ password: 'secret123' }),
    );
    email = member.email;
    const store = app.get(AppStore);
    token = store.createSession(member.id).token;
    adminToken = store.createSession(
      (await profiles.listByRole('admin'))[0].id,
    ).token;
  });
  afterAll(async () => {
    await app.close();
    if (oldMode === undefined) delete process.env.PERSISTENCE_MODE;
    else process.env.PERSISTENCE_MODE = oldMode;
  });
  it('refuses admin routes for members', async () => {
    await request(app.getHttpServer())
      .get('/admin/deletion-requests')
      .auth(token, { type: 'bearer' })
      .expect(403);
    for (const action of ['approve', 'reject'])
      await request(app.getHttpServer())
        .post(
          `/admin/deletion-requests/00000000-0000-4000-8000-000000000000/${action}`,
        )
        .auth(token, { type: 'bearer' })
        .send({ reason: 'test' })
        .expect(403);
  });
  it('requests, lists, approves, revokes the session, and rejects login with the old email', async () => {
    await request(app.getHttpServer())
      .post('/me/deletion-request')
      .auth(token, { type: 'bearer' })
      .send({ currentPassword: 'wrong' })
      .expect(401);
    const created = await request(app.getHttpServer())
      .post('/me/deletion-request')
      .auth(token, { type: 'bearer' })
      .send({ currentPassword: 'secret123', reason: '  Goodbye  ' })
      .expect(201);
    expect(created.body.reason).toBe('Goodbye');
    await request(app.getHttpServer())
      .get('/admin/deletion-requests?status=invalid')
      .auth(adminToken, { type: 'bearer' })
      .expect(400);
    const list = await request(app.getHttpServer())
      .get('/admin/deletion-requests')
      .auth(adminToken, { type: 'bearer' })
      .expect(200);
    expect(list.body).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ id: created.body.id, blockers: [] }),
      ]),
    );
    await request(app.getHttpServer())
      .post(`/admin/deletion-requests/${created.body.id}/approve`)
      .auth(adminToken, { type: 'bearer' })
      .expect(201);
    await request(app.getHttpServer())
      .get('/me')
      .auth(token, { type: 'bearer' })
      .expect(401);
    await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email, password: 'secret123' })
      .expect(401);
  });
});
