import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { ProfileRepository } from '../src/repositories/profile.repository';
import { OrderRepository } from '../src/repositories/order.repository';
import { AppStore } from '../src/store/app.store';
import { CURRENT_TERMS_VERSION } from '../src/common/legal/terms';
import { memberInput, orderInput } from './postgres/harness';

describe('Terms acceptance and personal export HTTP (memory)', () => {
  let app: INestApplication;
  let token: string;
  const oldMode = process.env.PERSISTENCE_MODE;
  beforeAll(async () => {
    process.env.PERSISTENCE_MODE = 'memory';
    const module = await Test.createTestingModule({ imports: [AppModule] })
      .compile();
    app = module.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({
      whitelist: true, transform: true, forbidNonWhitelisted: true,
    }));
    await app.init();
    const profiles = app.get(ProfileRepository);
    const member = await profiles.create(memberInput({ password: 'Secret123!' }));
    const other = await profiles.create(memberInput());
    token = app.get(AppStore).createSession(member.id).token;
    await app.get(OrderRepository).create(orderInput(member.id, {
      referenceCode: 'MY-EXPORT-ORDER',
    }));
    await app.get(OrderRepository).create(orderInput(other.id, {
      referenceCode: 'OTHER-EXPORT-ORDER',
    }));
  });
  afterAll(async () => {
    await app.close();
    if (oldMode === undefined) delete process.env.PERSISTENCE_MODE;
    else process.env.PERSISTENCE_MODE = oldMode;
  });

  it('exports only sender-owned bookings and requires authentication', async () => {
    await request(app.getHttpServer()).get('/me/export').expect(401);
    const result = await request(app.getHttpServer()).get('/me/export')
      .auth(token, { type: 'bearer' }).expect(200);
    expect(result.body.bookings.map((item: { referenceCode: string }) =>
      item.referenceCode)).toEqual(['MY-EXPORT-ORDER']);
    expect(JSON.stringify(result.body)).not.toContain('OTHER-EXPORT-ORDER');
    expect(JSON.stringify(result.body)).not.toContain('password');
  });

  it('rejects outdated terms, records acceptance, preserves retry timestamp',
    async () => {
      const before = await request(app.getHttpServer()).get('/me')
        .auth(token, { type: 'bearer' }).expect(200);
      expect(before.body.termsAcceptanceRequired).toBe(true);
      const conflict = await request(app.getHttpServer())
        .post('/me/accept-terms').auth(token, { type: 'bearer' })
        .send({ version: 'old' }).expect(409);
      expect(conflict.body).toMatchObject({
        code: 'terms_version_outdated', currentVersion: CURRENT_TERMS_VERSION,
        message: 'These terms have changed. Please review the latest version.',
      });
      const first = await request(app.getHttpServer())
        .post('/me/accept-terms').auth(token, { type: 'bearer' })
        .send({ version: CURRENT_TERMS_VERSION }).expect(201);
      const retry = await request(app.getHttpServer())
        .post('/me/accept-terms').auth(token, { type: 'bearer' })
        .send({ version: CURRENT_TERMS_VERSION }).expect(201);
      expect(first.body.termsAcceptanceRequired).toBe(false);
      expect(retry.body.termsAcceptedAt).toBe(first.body.termsAcceptedAt);
    });

  it('records registration consent, supports old builds and rejects stale consent',
    async () => {
      const base = {
        fullName: 'Legal Member', password: 'SecurePass123!',
        contactNumber: '09171234567', dcphIdPhotoPath: 'ids/example.jpg',
      };
      const invalid = await request(app.getHttpServer()).post('/auth/register')
        .send({ ...base, email: 'stale-terms@example.test',
          acceptedTermsVersion: 'old' }).expect(400);
      expect(invalid.body.message).toBe('Please accept the current terms to register.');
      for (const accepted of [true, false]) {
        const email = `legal-${accepted}@example.test`;
        const result = await request(app.getHttpServer()).post('/auth/register')
          .send({ ...base, email,
            ...(accepted ? { acceptedTermsVersion: CURRENT_TERMS_VERSION } : {}),
          }).expect(201);
        expect(result.body.profile.termsAcceptanceRequired).toBe(!accepted);
        const profile = await app.get(ProfileRepository).getByEmail(email);
        expect(profile?.termsVersionAccepted ?? null)
          .toBe(accepted ? CURRENT_TERMS_VERSION : null);
        if (accepted) expect(profile?.termsAcceptedAt).toEqual(expect.any(String));
        const login = await request(app.getHttpServer()).post('/auth/login')
          .send({ email, password: base.password }).expect(201);
        expect(login.body.profile.currentTermsVersion).toBe(CURRENT_TERMS_VERSION);
        expect(login.body.profile.termsAcceptanceRequired).toBe(!accepted);
      }
    });
});
