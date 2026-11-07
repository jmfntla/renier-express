import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { AppStore } from '../src/store/app.store';
import { RETENTION_SETTINGS } from '../src/modules/retention/retention.dto';

describe('Admin retention API', () => {
  let app: INestApplication;
  let admin: string;
  let member: string;
  let rider: string;
  let previousMode: string | undefined;
  beforeAll(async () => {
    previousMode = process.env.PERSISTENCE_MODE;
    process.env.PERSISTENCE_MODE = 'memory';
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    const store = module.get(AppStore);
    const token = (role: string) =>
      store.createSession(store.listProfiles().find((p) => p.role === role)!.id)
        .token;
    admin = token('admin');
    member = token('member');
    rider = token('rider');
    app = module.createNestApplication();
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
        transform: true,
      }),
    );
    await app.init();
  });
  afterAll(async () => {
    await app.close();
    if (previousMode === undefined) delete process.env.PERSISTENCE_MODE;
    else process.env.PERSISTENCE_MODE = previousMode;
  });
  it('defaults off, previews while off, and rejects a manual run', async () => {
    const response = await request(app.getHttpServer())
      .get('/admin/retention')
      .set('Authorization', `Bearer ${admin}`)
      .expect(200);
    expect(response.body).toEqual({
      enabled: false,
      settings: RETENTION_SETTINGS,
      lastRun: null,
      lastCheck: null,
    });
    await request(app.getHttpServer())
      .post('/admin/retention/preview')
      .set('Authorization', `Bearer ${admin}`)
      .expect(201);
    const run = await request(app.getHttpServer())
      .post('/admin/retention/run')
      .set('Authorization', `Bearer ${admin}`)
      .expect(409);
    expect(run.body.message).toBe('Data retention is switched off.');
  });
  it.each(['GET', 'PATCH', 'PREVIEW', 'RUN'])(
    'restricts %s to admins',
    async (action) => {
      for (const token of [member, rider]) {
        const endpoint =
          '/admin/retention' +
          (action === 'PREVIEW' ? '/preview' : action === 'RUN' ? '/run' : '');
        const agent = request(app.getHttpServer());
        const req =
          action === 'GET'
            ? agent.get(endpoint)
            : action === 'PATCH'
              ? agent.patch(endpoint).send({ enabled: true })
              : agent.post(endpoint);
        await req.set('Authorization', `Bearer ${token}`).expect(403);
      }
    },
  );
  it('validates bounds, integers, booleans and unknown properties', async () => {
    for (const data of [
      { enabled: 'true' },
      { enabled: null },
      ...Object.keys(RETENTION_SETTINGS).map((key) => ({ [key]: null })),
      { retention_orders_anonymize_after_days: 364 },
      { retention_evidence_delete_after_days: 29 },
      { retention_notifications_delete_after_days: 6 },
      { retention_auth_codes_delete_after_hours: 721 },
      { retention_device_tokens_delete_after_days: 6 },
      { retention_orders_anonymize_after_days: 365.5 },
      { unknown: true },
    ]) {
      await request(app.getHttpServer())
        .patch('/admin/retention')
        .set('Authorization', `Bearer ${admin}`)
        .send(data)
        .expect(400);
    }
  });
  it('never exposes retention through the shared settings endpoint', async () => {
    const response = await request(app.getHttpServer())
      .get('/settings')
      .set('Authorization', `Bearer ${member}`)
      .expect(200);
    expect(JSON.stringify(response.body)).not.toContain('retention');
  });
  it('saves explicit opt-in, runs and reports the last run', async () => {
    const response = await request(app.getHttpServer())
      .patch('/admin/retention')
      .set('Authorization', `Bearer ${admin}`)
      .send({ enabled: true, retention_notifications_delete_after_days: 7 })
      .expect(200);
    expect(response.body.enabled).toBe(true);
    expect(
      response.body.settings.retention_notifications_delete_after_days,
    ).toBe(7);
    const run = await request(app.getHttpServer())
      .post('/admin/retention/run')
      .set('Authorization', `Bearer ${admin}`)
      .expect(201);
    expect(run.body.enabled).toBe(true);
    expect(run.body.finishedAt).toBeDefined();
    const last = await request(app.getHttpServer())
      .get('/admin/retention')
      .set('Authorization', `Bearer ${admin}`)
      .expect(200);
    expect(last.body.lastRun).toEqual(run.body);
    await request(app.getHttpServer())
      .patch('/admin/retention')
      .set('Authorization', `Bearer ${admin}`)
      .send({ enabled: false })
      .expect(200);
  });
});
