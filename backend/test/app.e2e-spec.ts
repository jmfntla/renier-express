import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import { randomUUID } from 'crypto';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from './../src/app.module';
import { runWithRequestContext } from './../src/common/request-context';
import {
  addDaysToDateKey,
  philippineDateKey,
} from './../src/common/utils/philippine-time';
import { earliestBookablePickupDate } from './../src/common/utils/booking-cutoff';
import { AppStore } from './../src/store/app.store';
import {
  NotificationCategory,
  NotificationPreferences,
} from './../src/store/types';
import { MailTransport } from './../src/modules/mail/mail-transport';
import { LogMailTransport } from './../src/modules/mail/transports/log.transport';
import {
  FcmService,
  FcmStatus,
} from './../src/modules/notification/fcm.service';
import { LogPushTransport } from './../src/modules/notification/transports/log.transport';

/**
 * End-to-end integration tests.
 * All tests run against the full NestJS app with in-memory persistence —
 * no database, no Supabase, no external services required.
 *
 * Run: npm run test:e2e
 */
describe('Renier Express E2E', () => {
  let app: INestApplication<App>;
  let store: AppStore;
  // MAIL_TRANSPORT is unset in the suite, so the app builds the log transport
  // and every "sent" message is readable here -- which is how these tests get
  // at the codes a real member would read in their inbox.
  let mail: LogMailTransport;
  // PUSH_TRANSPORT is pinned to `log` below, so every push this suite triggers
  // lands in an in-memory outbox instead of needing a Firebase project.
  let push: LogPushTransport;
  let previousPushTransport: string | undefined;

  // Tokens and IDs populated during the auth flows and reused below.
  let memberToken: string;
  let riderToken: string;
  let adminToken: string;
  let createdBookingId: string;
  let createdBatchId: string;
  let previousPersistenceMode: string | undefined;

  // Bookings are refused for a pickup date earlier than the cutoff allows, so
  // hardcoding "tomorrow" made every booking test fail after 20:00 PH time.
  // Pin the cutoff (below, in beforeAll) and derive the dates from the same
  // rule the app applies, leaving no window where the suite disagrees with it.
  const CUTOFF_TIME = '23:59';
  const pickupDate = earliestBookablePickupDate(CUTOFF_TIME);
  const deliveryDate = addDaysToDateKey(pickupDate, 1);

  beforeAll(async () => {
    // PERSISTENCE_MODE wins over the legacy USE_IN_MEMORY_STORE flag, so a
    // developer's backend/.env (which sets postgres) silently pointed this
    // suite at a database it could not reach and every assertion became a 500.
    // Pin the mode instead of relying on the fallback.
    previousPersistenceMode = process.env.PERSISTENCE_MODE;
    process.env.PERSISTENCE_MODE = 'memory';
    process.env.USE_IN_MEMORY_STORE = 'true';

    // Unset, PUSH_TRANSPORT defaults to `fcm`, which without credentials
    // disables itself and skips every send -- so the assertions below would
    // pass against an app that pushes nothing. Pin it.
    previousPushTransport = process.env.PUSH_TRANSPORT;
    process.env.PUSH_TRANSPORT = 'log';

    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    store = moduleFixture.get(AppStore);
    mail = moduleFixture.get<LogMailTransport>(MailTransport);
    push = moduleFixture.get(FcmService).transport as LogPushTransport;
    store.setSystemConfig('daily_cutoff_time', CUTOFF_TIME);
    // Keep capacity rule-based for the whole suite. Predictions activate when
    // a trained artifact is present in python/models/, which is true on a
    // developer machine and false in CI — so leaving these on made the suite
    // pass or fail depending on the box: the forecast-derived limit (~58 for a
    // weekday) rejects the 60 same-day bookings the fleet test creates.
    store.setSystemConfig('ai_prophet_enabled', false);
    store.setSystemConfig('ai_xgboost_enabled', false);
    app = moduleFixture.createNestApplication();
    app.use((request: any, _response: any, next: () => void) => {
      const raw = request.headers['x-test-run-id'];
      const testRunId = Array.isArray(raw) ? raw[0] : raw;
      runWithRequestContext(
        {
          testRunId: testRunId?.trim() || undefined,
        },
        next,
      );
    });
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
      }),
    );
    await app.init();
  });

  afterAll(async () => {
    await app.close();
    delete process.env.USE_IN_MEMORY_STORE;
    if (previousPersistenceMode === undefined) {
      delete process.env.PERSISTENCE_MODE;
    } else {
      process.env.PERSISTENCE_MODE = previousPersistenceMode;
    }
    if (previousPushTransport === undefined) {
      delete process.env.PUSH_TRANSPORT;
    } else {
      process.env.PUSH_TRANSPORT = previousPushTransport;
    }
  });

  // ─── Health ────────────────────────────────────────────────────────────────

  describe('Health', () => {
    it('GET /health returns ok with in_memory persistence', async () => {
      const res = await request(app.getHttpServer()).get('/health').expect(200);
      expect(res.body.status).toBe('ok');
      expect(res.body.persistence).toBe('in_memory');
    });
  });

  // ─── Auth ──────────────────────────────────────────────────────────────────

  describe('Auth — login (seeded demo accounts)', () => {
    it('member logs in and receives an access token', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'member@renierexpress.local', password: 'member123' })
        .expect(201);

      expect(res.body.accessToken).toBeTruthy();
      expect(res.body.profile.role).toBe('member');
      memberToken = res.body.accessToken;
    });

    it('rider logs in and receives an access token', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'rider@renierexpress.local', password: 'rider123' })
        .expect(201);

      expect(res.body.accessToken).toBeTruthy();
      expect(res.body.profile.role).toBe('rider');
      riderToken = res.body.accessToken;
    });

    it('admin logs in and receives an access token', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'admin@renierexpress.local', password: 'admin123' })
        .expect(201);

      expect(res.body.accessToken).toBeTruthy();
      expect(res.body.profile.role).toBe('admin');
      adminToken = res.body.accessToken;
    });

    it('wrong password returns 401', async () => {
      await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'member@renierexpress.local', password: 'wrongpassword' })
        .expect(401);
    });

    it('unknown email returns 401', async () => {
      await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'ghost@nowhere.com', password: 'irrelevant' })
        .expect(401);
    });
  });

  describe('Auth — register', () => {
    it('registers a new member and puts them in pending_approval', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'New Tester',
          email: 'newtester@example.com',
          contactNumber: '09170001234',
          password: 'Testpass123!',
          dcphIdPhotoPath: 'dcph-ids/newtester.jpg',
        })
        .expect(201);

      expect(res.body.nextStep).toBe('pending_approval');
      expect(res.body.profile.registrationStatus).toBe('pending');
    });

    it('rejects duplicate email', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Duplicate',
          email: 'newtester@example.com',
          contactNumber: '09170001235',
          password: 'Testpass123!',
          dcphIdPhotoPath: 'dcph-ids/duplicate.jpg',
        })
        .expect(400);
    });

    it('rejects registration when neither DCPH photo nor invite code is provided', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'No Verification',
          email: 'no.verification@example.com',
          contactNumber: '09170001238',
          password: 'Testpass123!',
        })
        .expect(400);
    });

    it('rejects a full name with numbers', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Juan Dela Cruz 2',
          email: 'invalid.name@example.com',
          contactNumber: '09170001239',
          password: 'Testpass123!',
          dcphIdPhotoPath: 'dcph-ids/invalid-name.jpg',
        })
        .expect(400);
    });

    it('rejects an invalid email address', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Juan Dela Cruz',
          email: 'invalid-email',
          contactNumber: '09170001240',
          password: 'Testpass123!',
          dcphIdPhotoPath: 'dcph-ids/invalid-email.jpg',
        })
        .expect(400);
    });

    it('rejects a non-Philippine mobile number', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Juan Dela Cruz',
          email: 'invalid.phone@example.com',
          contactNumber: '08170001234',
          password: 'Testpass123!',
          dcphIdPhotoPath: 'dcph-ids/invalid-phone.jpg',
        })
        .expect(400);
    });

    it('rejects a weak password', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Juan Dela Cruz',
          email: 'weak.password@example.com',
          contactNumber: '09170001241',
          password: 'weakpass',
          dcphIdPhotoPath: 'dcph-ids/weak-password.jpg',
        })
        .expect(400);
    });
  });

  describe('Auth invite code registration', () => {
    let inviteCode = '';

    it('generates a one-time invite code for admin', async () => {
      const res = await request(app.getHttpServer())
        .post('/admin/invite-codes')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(201);

      expect(res.body.code).toMatch(
        /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)[A-Za-z\d]{10}$/,
      );
      expect(res.body.expiresInMinutes).toBe(20);
      inviteCode = res.body.code;
    });

    it('validates a fresh invite code', async () => {
      const res = await request(app.getHttpServer())
        .get(`/invite-codes/${inviteCode}`)
        .expect(200);

      expect(res.body.code).toBe(inviteCode);
      expect(res.body.valid).toBe(true);
      expect(res.body.reason).toBe('valid');
    });

    it('registers an invited member as approved immediately', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Invite Code Member',
          email: 'invite.code.member@example.com',
          contactNumber: '09170001236',
          password: 'Testpass123!',
          inviteCode,
        })
        .expect(201);

      expect(res.body.nextStep).toBe('login');
      expect(res.body.profile.registrationStatus).toBe('approved');
      expect(res.body.profile.inviteLinkId).toBeDefined();
    });

    it('rejects reuse of an invite code', async () => {
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Invite Code Reuse',
          email: 'invite.code.reuse@example.com',
          contactNumber: '09170001237',
          password: 'Testpass123!',
          inviteCode,
        })
        .expect(400);
    });

    it('reports used codes as invalid for future claims', async () => {
      const res = await request(app.getHttpServer())
        .get(`/invite-codes/${inviteCode}`)
        .expect(200);

      expect(res.body.valid).toBe(false);
      expect(res.body.reason).toBe('used');
    });
  });

  describe('Auth — forgot password', () => {
    const resetEmail = 'reset.target@renierexpress.local';
    const originalPassword = 'ResetMe123!';

    // A dedicated account: this block changes a password, and doing that to
    // the shared seeded member would break every later test that logs in as
    // them.
    beforeAll(async () => {
      await runWithRequestContext({ testRunId: undefined }, () =>
        request(app.getHttpServer())
          .post('/auth/register')
          .send({
            fullName: 'Reset Target',
            email: resetEmail,
            contactNumber: '09179998888',
            password: originalPassword,
            dcphIdPhotoPath: 'dcph-ids/reset-target.jpg',
          })
          .expect(201),
      );
    });

    // Not `resetEmail`: a request against it here would start its resend
    // cooldown, and the round-trip below would then be handed nothing to read.
    it('acknowledges a known email without saying whether it exists', async () => {
      const res = await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: 'member@renierexpress.local' })
        .expect(201);

      expect(res.body.message).toMatch(/6-digit reset code/i);
    });

    it('answers identically for an unknown email so accounts cannot be enumerated', async () => {
      const known = await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: 'member@renierexpress.local' })
        .expect(201);
      const unknown = await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: 'ghost@nowhere.com' })
        .expect(201);

      expect(unknown.body.message).toBe(known.body.message);
    });

    it('answers a suspended account like an unknown email and mails it nothing', async () => {
      const suspendedEmail = 'suspended.reset@renierexpress.local';
      await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Suspended Reset',
          email: suspendedEmail,
          contactNumber: '09179993434',
          password: 'Suspended123!',
          dcphIdPhotoPath: 'dcph-ids/suspended-reset.jpg',
        })
        .expect(201);
      store.getProfileByEmail(suspendedEmail)!.isActive = false;

      const unknown = await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: 'ghost@nowhere.com' })
        .expect(201);
      mail.clear();
      const suspended = await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: suspendedEmail })
        .expect(201);

      expect(suspended.body).toEqual(unknown.body);
      expect(mail.lastTo(suspendedEmail)).toBeUndefined();
    });

    it('mails a code that sets a new working password', async () => {
      mail.clear();
      await request(app.getHttpServer())
        .post('/auth/forgot-password')
        .send({ email: resetEmail })
        .expect(201);

      const sent = mail.lastTo(resetEmail);
      expect(sent).toBeDefined();
      const code = /\b(\d{6})\b/.exec(sent!.text)![1];

      await request(app.getHttpServer())
        .post('/auth/reset-password')
        .send({ email: resetEmail, code, newPassword: 'FreshPass456!' })
        .expect(201);

      await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: resetEmail, password: 'FreshPass456!' })
        .expect(201);

      await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: resetEmail, password: originalPassword })
        .expect(401);
    });

    it('rejects a wrong code', async () => {
      await request(app.getHttpServer())
        .post('/auth/reset-password')
        .send({
          email: resetEmail,
          code: '000000',
          newPassword: 'Whatever123!',
        })
        .expect(400);
    });
  });

  describe('Account - onboarding completion', () => {
    const email = 'onboarding.target@renierexpress.local';
    const password = 'Onboarding123!';
    let token: string;
    let completedAt: string;

    it('a freshly registered account reports no onboarding completion', async () => {
      const registered = await request(app.getHttpServer())
        .post('/auth/register')
        .send({
          fullName: 'Onboarding Target',
          email,
          password,
          contactNumber: '09179996666',
          dcphIdPhotoPath: 'dcph-ids/onboarding-target.jpg',
        })
        .expect(201);
      token = registered.body.accessToken;
      expect(registered.body.profile.onboardingCompletedAt).toBeNull();
      const me = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${token}`)
        .expect(200);
      expect(me.body.onboardingCompletedAt).toBeNull();
    });

    it('completes onboarding and exposes the timestamp in me and login', async () => {
      const completed = await request(app.getHttpServer())
        .post('/me/onboarding/complete')
        .set('Authorization', `Bearer ${token}`)
        .expect(201);
      completedAt = completed.body.onboardingCompletedAt;
      expect(completedAt).toEqual(expect.any(String));
      expect(new Date(completedAt).toISOString()).toBe(completedAt);
      const me = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${token}`)
        .expect(200);
      expect(me.body.onboardingCompletedAt).toBe(completedAt);
      const login = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email, password })
        .expect(201);
      expect(login.body.profile.onboardingCompletedAt).toBe(completedAt);
    });

    it('preserves the first timestamp on a second completion', async () => {
      await new Promise((resolve) => setTimeout(resolve, 10));
      const repeated = await request(app.getHttpServer())
        .post('/me/onboarding/complete')
        .set('Authorization', `Bearer ${token}`)
        .expect(201);
      expect(repeated.body.onboardingCompletedAt).toBe(completedAt);
      const me = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${token}`)
        .expect(200);
      expect(me.body.onboardingCompletedAt).toBe(completedAt);
    });

    it('rejects unauthenticated completion', async () => {
      await request(app.getHttpServer())
        .post('/me/onboarding/complete')
        .expect(401);
    });
  });

  describe('Account — email verification', () => {
    const verifyEmail = 'verify.target@renierexpress.local';
    let verifyToken: string;

    beforeAll(async () => {
      const res = await runWithRequestContext({ testRunId: undefined }, () =>
        request(app.getHttpServer())
          .post('/auth/register')
          .send({
            fullName: 'Verify Target',
            email: verifyEmail,
            contactNumber: '09179997777',
            password: 'VerifyMe123!',
            dcphIdPhotoPath: 'dcph-ids/verify-target.jpg',
          })
          .expect(201),
      );
      verifyToken = res.body.accessToken;
    });

    it('mails a confirmation code as part of registering', () => {
      expect(mail.lastTo(verifyEmail)).toBeDefined();
      expect(mail.lastTo(verifyEmail)!.subject).toMatch(/confirm your/i);
    });

    it('leaves the account usable while unverified', async () => {
      const res = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${verifyToken}`)
        .expect(200);

      // Unverified is a prompt in the app, not a locked door: admin approval
      // is the gate that decides what a member can actually do.
      expect(res.body.emailVerifiedAt).toBeFalsy();
    });

    it('confirms the address with the mailed code', async () => {
      const code = /\b(\d{6})\b/.exec(mail.lastTo(verifyEmail)!.text)![1];

      await request(app.getHttpServer())
        .post('/me/verify-email')
        .set('Authorization', `Bearer ${verifyToken}`)
        .send({ code })
        .expect(201);

      const res = await request(app.getHttpServer())
        .get('/me')
        .set('Authorization', `Bearer ${verifyToken}`)
        .expect(200);
      expect(res.body.emailVerifiedAt).toBeTruthy();
    });
  });

  // ─── Member — Booking ──────────────────────────────────────────────────────

  describe('Member — bookings', () => {
    it('requires auth', async () => {
      await request(app.getHttpServer()).get('/bookings').expect(401);
    });

    it('requires bounded parcel measurements on member, admin and intraday creation', async () => {
      const base = {
        pickupAddress: '123 Quezon Ave, QC',
        pickupLat: 14.6349,
        pickupLng: 121.0312,
        dropoffAddress: '456 Ayala Ave, Makati',
        dropoffLat: 14.5547,
        dropoffLng: 121.0244,
        pickupLatitude: 14.6349,
        pickupLongitude: 121.0312,
        dropoffLatitude: 14.5547,
        dropoffLongitude: 121.0244,
        recipientName: 'Test Recipient',
        recipientContact: '09170000099',
        preferredPickupDate: pickupDate,
        preferredDeliveryDate: deliveryDate,
        itemDescription: 'Validation parcel',
        itemLengthCm: 100,
        itemWidthCm: 100,
        itemHeightCm: 100,
        itemWeightKg: 2,
      };
      for (const [path, token] of [
        ['/bookings', memberToken],
        ['/admin/bookings', adminToken],
        ['/bookings/intraday', memberToken],
      ]) {
        for (const field of [
          'itemLengthCm',
          'itemWidthCm',
          'itemHeightCm',
          'itemWeightKg',
        ]) {
          const payload: Record<string, unknown> = { ...base };
          delete payload[field];
          const missing: { body: unknown } = await request(app.getHttpServer())
            .post(path)
            .set('Authorization', `Bearer ${token}`)
            .send(payload)
            .expect(400);
          expect(JSON.stringify(missing.body)).toContain('is required.');
          const oversized: { body: unknown } = await request(
            app.getHttpServer(),
          )
            .post(path)
            .set('Authorization', `Bearer ${token}`)
            .send({ ...base, [field]: field === 'itemWeightKg' ? 2.01 : 101 })
            .expect(400);
          expect(JSON.stringify(oversized.body)).toContain(
            field === 'itemWeightKg'
              ? 'Weight can be at most 2 kg.'
              : 'Each side can be at most 100 cm.',
          );
        }
      }
    });

    it('creates a booking', async () => {
      const res = await request(app.getHttpServer())
        .post('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({
          pickupAddress: '123 Quezon Ave, QC',
          pickupLat: 14.6349,
          pickupLng: 121.0312,
          dropoffAddress: '456 Ayala Ave, Makati',
          dropoffLat: 14.5547,
          dropoffLng: 121.0244,
          recipientName: 'Test Recipient',
          recipientContact: '09170000099',
          preferredPickupDate: pickupDate,
          preferredDeliveryDate: deliveryDate,
          itemDescription: 'Hot Wheels diecast x5',
          itemLengthCm: 30,
          itemWidthCm: 20,
          itemHeightCm: 15,
          itemWeightKg: 1.5,
          timeWindowPreference: 'morning',
        })
        .expect(201);

      // createBooking returns a BookingDetail directly (no wrapper)
      expect(res.body.id).toBeDefined();
      expect(res.body.currentStatus).toBe('confirmed');
      expect(res.body.recipientName).toBe('Test Recipient');
      createdBookingId = res.body.id;
    });

    it('lists bookings for the authenticated member as a page', async () => {
      const res = await request(app.getHttpServer())
        .get('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);

      // List endpoints return a bounded page plus the server-side total, so a
      // client never receives the whole table and page in memory.
      expect(Array.isArray(res.body.items)).toBe(true);
      expect(res.body.items.length).toBeGreaterThan(0);
      expect(res.body.total).toBeGreaterThanOrEqual(res.body.items.length);
      expect(typeof res.body.hasMore).toBe('boolean');
    });

    it('honours limit and offset on the booking list', async () => {
      const res = await request(app.getHttpServer())
        .get('/bookings?limit=1&offset=0')
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);

      expect(res.body.items.length).toBeLessThanOrEqual(1);
      expect(res.body.limit).toBe(1);
      expect(res.body.offset).toBe(0);
    });

    it('returns booking detail', async () => {
      const res = await request(app.getHttpServer())
        .get(`/bookings/${createdBookingId}`)
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);

      expect(res.body.id).toBe(createdBookingId);
      expect(res.body.recipientName).toBe('Test Recipient');
      expect(res.body.history).toBeDefined();
    });

    it('validates booking edit forms and routes both date forms and contacts', async () => {
      const path = `/bookings/${createdBookingId}`;
      for (const body of [
        {},
        { newDate: deliveryDate, pickupDate },
        { deliveryDate: null },
        { pickupDate: 'bad-date' },
      ]) {
        await request(app.getHttpServer())
          .patch(`${path}/reschedule`)
          .set('Authorization', `Bearer ${memberToken}`)
          .send(body)
          .expect(400);
      }
      for (const body of [
        {},
        { deliveryContactNumber: '123' },
        { pickupContactName: null },
        { recipientName: 'Forbidden Field' },
      ]) {
        await request(app.getHttpServer())
          .patch(`${path}/contacts`)
          .set('Authorization', `Bearer ${memberToken}`)
          .send(body)
          .expect(400);
      }
      await request(app.getHttpServer())
        .patch(`${path}/contacts`)
        .set('Authorization', `Bearer ${riderToken}`)
        .send({ deliveryContactName: 'New Recipient' })
        .expect(403);
      const moved = addDaysToDateKey(deliveryDate, 2);
      const rescheduled: {
        body: { preferredPickupDate: string; preferredDeliveryDate: string };
      } = await request(app.getHttpServer())
        .patch(`${path}/reschedule`)
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ deliveryDate: moved })
        .expect(200);
      expect(rescheduled.body.preferredPickupDate).toBe(pickupDate);
      expect(rescheduled.body.preferredDeliveryDate).toBe(moved);
      const legacy: { body: { preferredDeliveryDate: string } } = await request(
        app.getHttpServer(),
      )
        .patch(`${path}/reschedule`)
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ newDate: deliveryDate })
        .expect(200);
      expect(legacy.body.preferredDeliveryDate).toBe(deliveryDate);
      const contacts: {
        body: {
          recipientName: string;
          deliveryStop: { contactName: string };
          pickupStop: { contactNumber: string };
          editability: unknown;
        };
      } = await request(app.getHttpServer())
        .patch(`${path}/contacts`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          deliveryContactName: 'New Recipient',
          pickupContactNumber: '09173334444',
        })
        .expect(200);
      expect(contacts.body.recipientName).toBe('New Recipient');
      expect(contacts.body.deliveryStop.contactName).toBe('New Recipient');
      expect(contacts.body.pickupStop.contactNumber).toBe('09173334444');
      expect(contacts.body.editability).toEqual({
        pickup: { locked: false, reason: null },
        delivery: { locked: false, reason: null },
      });
    });

    it('cancels the booking', async () => {
      const res = await request(app.getHttpServer())
        .patch(`/bookings/${createdBookingId}/cancel`)
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);

      expect(res.body.currentStatus).toBe('cancelled');
    });

    it('cannot cancel an already-cancelled booking', async () => {
      await request(app.getHttpServer())
        .patch(`/bookings/${createdBookingId}/cancel`)
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(400);
    });

    it.each([
      ['member', 'order_placed', 200],
      ['member', 'confirmed', 200],
      ['member', 'batched', 400],
      ['member', 'assigned', 400],
      ['admin', 'batched', 200],
      ['admin', 'assigned', 200],
    ] as const)(
      '%s cancellation of %s returns %s',
      async (role, status, code) => {
        const order = store.saveOrder({
          ...store.getOrder(createdBookingId)!,
          id: randomUUID(),
          currentStatus: status,
          cancelledAt: undefined,
          cancelledBy: undefined,
        });

        const res = await request(app.getHttpServer())
          .patch(`/bookings/${order.id}/cancel`)
          .set(
            'Authorization',
            `Bearer ${role === 'member' ? memberToken : adminToken}`,
          )
          .expect(code);
        const body = res.body as { currentStatus?: string; message?: string };

        if (code === 200) {
          expect(body.currentStatus).toBe('cancelled');
        } else {
          expect(body.message).toBe('Booking can no longer be cancelled');
          expect(store.getOrder(order.id)!.currentStatus).toBe(status);
        }
      },
    );

    // `/member|/admin|/rider/bookings/:id` are deep-linkable, so a stale
    // notification id arrives here as ordinary traffic. Unvalidated it went
    // straight to a uuid column, where Postgres raised 22P02 and the caller
    // got a 5xx for their own bad link. `intraday` is the odd one: POST
    // /bookings/intraday exists, so a GET falls through to :id.
    describe('malformed booking ids', () => {
      const malformed = ['not-a-uuid', '12345', 'intraday', '%20'];

      it.each(malformed)('GET /bookings/%s is a 400, not a 500', async (id) => {
        await request(app.getHttpServer())
          .get(`/bookings/${id}`)
          .set('Authorization', `Bearer ${memberToken}`)
          .expect(400);
      });

      it.each(malformed)(
        'GET /bookings/%s/tracking is a 400, not a 500',
        async (id) => {
          await request(app.getHttpServer())
            .get(`/bookings/${id}/tracking`)
            .set('Authorization', `Bearer ${memberToken}`)
            .expect(400);
        },
      );

      it.each(malformed)(
        'PATCH /bookings/%s/cancel is a 400, not a 500',
        async (id) => {
          await request(app.getHttpServer())
            .patch(`/bookings/${id}/cancel`)
            .set('Authorization', `Bearer ${memberToken}`)
            .expect(400);
        },
      );

      it.each(malformed)(
        'PATCH /bookings/%s/reschedule is a 400, not a 500',
        async (id) => {
          await request(app.getHttpServer())
            .patch(`/bookings/${id}/reschedule`)
            .set('Authorization', `Bearer ${memberToken}`)
            .send({ newDate: deliveryDate })
            .expect(400);
        },
      );

      it('explains the problem instead of quoting the validator', async () => {
        const res = await request(app.getHttpServer())
          .get('/bookings/not-a-uuid')
          .set('Authorization', `Bearer ${memberToken}`)
          .expect(400);

        expect(res.body.message).toBe('That booking link is not valid.');
      });

      it('still returns 404 for a well-formed id that does not exist', async () => {
        await request(app.getHttpServer())
          .get(`/bookings/${randomUUID()}`)
          .set('Authorization', `Bearer ${memberToken}`)
          .expect(404);
      });
    });
  });

  // ─── Admin — Batch Generation ───────────────────────────────────────────────

  describe('Admin — batch generation', () => {
    it('requires admin auth', async () => {
      await request(app.getHttpServer())
        .post('/admin/batches/generate')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ date: pickupDate })
        .expect(403);
    });

    it('generates batches for a given date', async () => {
      // Create a booking first so there is something to batch
      await request(app.getHttpServer())
        .post('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({
          pickupAddress: 'Bulacan Hub Area',
          pickupLat: 14.7942,
          pickupLng: 120.8800,
          dropoffAddress: '789 Bulacan Street',
          dropoffLat: 14.8000,
          dropoffLng: 120.8900,
          recipientName: 'Batch Test Recipient',
          recipientContact: '09170000088',
          preferredPickupDate: pickupDate,
          preferredDeliveryDate: deliveryDate,
          itemDescription: 'Tomica diecast x3',
          itemLengthCm: 30,
          itemWidthCm: 20,
          itemHeightCm: 15,
          itemWeightKg: 1.5,
        });

      const res = await request(app.getHttpServer())
        .post('/admin/batches/generate')
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ date: deliveryDate })
        .expect(201);

      expect(Array.isArray(res.body.batches)).toBe(true);
      if (res.body.batches.length > 0) {
        createdBatchId = res.body.batches[0].id;
        expect(res.body.batches[0].stopCount).toBeGreaterThan(0);
      }
    }, 30_000);

    it('uses the full available rider fleet for 100+ random same-day stops across coverage areas', async () => {
      const testRunId = `e2e-full-fleet-${Date.now()}`;
      const today = philippineDateKey();
      const now = new Date().toISOString();
      const memberHeaders = {
        Authorization: `Bearer ${memberToken}`,
        'x-test-run-id': testRunId,
      };
      const adminHeaders = {
        Authorization: `Bearer ${adminToken}`,
        'x-test-run-id': testRunId,
      };

      const createExtraRider = (
        email: string,
        fullName: string,
        coverageZone: string[],
      ) => {
        const existingProfile = store.getProfileByEmail(email);
        if (existingProfile) {
          const existingRider = store.getRiderByProfileId(existingProfile.id);
          if (existingRider) {
            existingRider.isAvailable = true;
            return existingRider;
          }
        }

        const profile = store.createProfile({
          fullName,
          role: 'rider',
          email,
          password: 'rider123',
          contactNumber: '09179999999',
          registrationStatus: 'approved',
          isActive: true,
        });
        const riderProfile = {
          id: `e2e-${email}`,
          profileId: profile.id,
          coverageZone,
          isAvailable: true,
          vehiclePlate: 'E2E-0001',
          createdAt: now,
          updatedAt: now,
        };
        (store as any).riderProfiles.push(riderProfile);
        return riderProfile;
      };

      const riderProfiles = [
        createExtraRider('rider.north-luzon@renierexpress.local', 'North Luzon Rider', [
          'Bulacan',
          'Pampanga',
          'Malolos',
          'Meycauayan',
        ]),
        store.getRiderByProfileId(
          store.getProfileByEmail('rider.north@renierexpress.local')!.id,
        )!,
        store.getRiderByProfileId(
          store.getProfileByEmail('rider@renierexpress.local')!.id,
        )!,
        createExtraRider('rider.makati@renierexpress.local', 'Makati BGC Rider', [
          'Makati',
          'BGC',
          'Taguig',
          'Pasay',
        ]),
        store.getRiderByProfileId(
          store.getProfileByEmail('rider.south@renierexpress.local')!.id,
        )!,
        createExtraRider('rider.cavite@renierexpress.local', 'Cavite Rider', [
          'Cavite',
          'Imus',
          'Bacoor',
          'Dasmarinas',
        ]),
      ];
      riderProfiles.forEach((rider) => {
        rider.isAvailable = true;
      });

      const coveragePoints = [
        { label: 'Bulacan', lat: 14.847, lng: 120.811 },
        { label: 'North Metro', lat: 14.704, lng: 121.012 },
        { label: 'Central East', lat: 14.604, lng: 121.031 },
        { label: 'Makati BGC', lat: 14.555, lng: 121.045 },
        { label: 'South Laguna', lat: 14.42, lng: 121.03 },
        { label: 'Cavite', lat: 14.41, lng: 120.94 },
      ];

      for (let index = 0; index < 60; index += 1) {
        const point = coveragePoints[index % coveragePoints.length];
        const ring = Math.floor(index / coveragePoints.length);
        const lat = point.lat + (ring % 5) * 0.006 + (index % 2) * 0.001;
        const lng = point.lng + (ring % 4) * 0.006 + (index % 3) * 0.001;

        await request(app.getHttpServer())
          .post('/bookings')
          .set(memberHeaders)
          .send({
            pickupAddress: `${point.label} pickup ${index}`,
            pickupLat: lat,
            pickupLng: lng,
            dropoffAddress: `${point.label} dropoff ${index}`,
            dropoffLat: lat + 0.001,
            dropoffLng: lng + 0.001,
            recipientName: `Fleet Recipient ${index}`,
            recipientContact: `0917${String(9000000 + index).padStart(7, '0')}`,
            preferredPickupDate: today,
            preferredDeliveryDate: today,
            itemDescription: `Fleet balance parcel ${index}`,
            itemLengthCm: 30,
            itemWidthCm: 20,
            itemHeightCm: 15,
            itemWeightKg: 1.5,
          })
          .expect(201);
      }

      const preview = await request(app.getHttpServer())
        .get('/admin/batches/preview-summary')
        .query({ date: today })
        .set(adminHeaders)
        .expect(200);

      expect(preview.body.stopCount).toBe(120);

      const res = await request(app.getHttpServer())
        .post('/admin/batches/generate')
        .set(adminHeaders)
        .send({
          date: today,
          availableRiderIds: riderProfiles.map((rider) => rider.id),
        })
        .expect(201);

      const assignedRiderIds = new Set(
        res.body.batches.map((batch: { assignedRiderId?: string }) => batch.assignedRiderId),
      );
      const generatedStopCount = res.body.batches.reduce(
        (sum: number, batch: { stopCount: number }) => sum + batch.stopCount,
        0,
      );

      expect(res.body.batches).toHaveLength(6);
      expect(assignedRiderIds.size).toBe(6);
      expect(generatedStopCount).toBe(120);
    }, 90_000);

    it('lists batches', async () => {
      const res = await request(app.getHttpServer())
        .get('/admin/batches')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);

      expect(Array.isArray(res.body)).toBe(true);
    });
  });

  // ─── Admin — Member Management ─────────────────────────────────────────────

  describe('Admin — member management', () => {
    let pendingMemberId: string;

    it('lists all members', async () => {
      const res = await request(app.getHttpServer())
        .get('/admin/members')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);

      expect(Array.isArray(res.body)).toBe(true);
      const pending = res.body.find(
        (m: { registrationStatus: string }) => m.registrationStatus === 'pending',
      );
      if (pending) {
        pendingMemberId = pending.id;
      }
    });

    it('approves a pending member', async () => {
      if (!pendingMemberId) {
        // Register one so there's something to approve
        await request(app.getHttpServer())
          .post('/auth/register')
          .send({
            fullName: 'Pending Approver',
            email: 'pending.approver@example.com',
            contactNumber: '09170009999',
            password: 'Testpass123!',
            dcphIdPhotoPath: 'dcph-ids/pending-approver.jpg',
          });
        const listRes = await request(app.getHttpServer())
          .get('/admin/members')
          .set('Authorization', `Bearer ${adminToken}`);
        const pending = listRes.body.find(
          (m: { registrationStatus: string }) => m.registrationStatus === 'pending',
        );
        pendingMemberId = pending?.id;
      }

      if (pendingMemberId) {
        const res = await request(app.getHttpServer())
          .post(`/admin/members/${pendingMemberId}/verify`)
          .set('Authorization', `Bearer ${adminToken}`)
          .expect(201);

        expect(res.body.registrationStatus).toBe('approved');
      }
    });

    describe('rejecting a registration', () => {
      let rejectMemberId: string;

      beforeAll(async () => {
        await request(app.getHttpServer())
          .post('/auth/register')
          .send({
            fullName: 'Rejection Candidate',
            email: 'rejection.candidate@example.com',
            contactNumber: '09170008888',
            password: 'Testpass123!',
            dcphIdPhotoPath: 'dcph-ids/rejection-candidate.jpg',
          })
          .expect(201);
        const listRes = await request(app.getHttpServer())
          .get('/admin/members')
          .set('Authorization', `Bearer ${adminToken}`)
          .expect(200);
        rejectMemberId = listRes.body.find(
          (m: { email: string }) =>
            m.email === 'rejection.candidate@example.com',
        ).id;
      });

      it.each([
        ['no reason', {}],
        ['an empty reason', { rejectionReason: '' }],
        ['a blank reason', { rejectionReason: '   ' }],
      ])('refuses %s with 400', async (_label, body) => {
        const res = await request(app.getHttpServer())
          .post(`/admin/members/${rejectMemberId}/reject`)
          .set('Authorization', `Bearer ${adminToken}`)
          .send(body)
          .expect(400);

        expect(JSON.stringify(res.body)).toContain(
          'Give the reason for rejecting this registration',
        );
      });

      it('refuses a reason over 500 characters', async () => {
        await request(app.getHttpServer())
          .post(`/admin/members/${rejectMemberId}/reject`)
          .set('Authorization', `Bearer ${adminToken}`)
          .send({ rejectionReason: 'a'.repeat(501) })
          .expect(400);
      });

      it('leaves the member pending after a refused rejection', async () => {
        const listRes = await request(app.getHttpServer())
          .get('/admin/members')
          .set('Authorization', `Bearer ${adminToken}`)
          .expect(200);
        const member = listRes.body.find(
          (m: { id: string }) => m.id === rejectMemberId,
        );
        expect(member.registrationStatus).toBe('pending');
      });

      it('rejects with a trimmed reason', async () => {
        const res = await request(app.getHttpServer())
          .post(`/admin/members/${rejectMemberId}/reject`)
          .set('Authorization', `Bearer ${adminToken}`)
          .send({ rejectionReason: '  ID photo is blurry  ' })
          .expect(201);

        expect(res.body.registrationStatus).toBe('rejected');
        expect(res.body.rejectionReason).toBe('ID photo is blurry');
      });
    });
  });

  // ─── Rider — Route ─────────────────────────────────────────────────────────

  describe('Rider — route', () => {
    it('returns today route stops for the rider', async () => {
      const res = await request(app.getHttpServer())
        .get('/rider/route/today')
        .set('Authorization', `Bearer ${riderToken}`)
        .expect(200);

      expect(Array.isArray(res.body)).toBe(true);
    });

    it('requires rider auth', async () => {
      await request(app.getHttpServer())
        .get('/rider/route/today')
        .expect(401);
    });
  });

  // ─── Rider — Status Updates ────────────────────────────────────────────────

  describe('Rider — order status update', () => {
    let activeOrderId: string;

    beforeAll(async () => {
      // Create a booking and advance it to a state the rider can act on
        const bookingRes = await request(app.getHttpServer())
        .post('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({
          pickupAddress: 'Pickup for status test',
          pickupLat: 14.5,
          pickupLng: 121.0,
          dropoffAddress: 'Dropoff for status test',
          dropoffLat: 14.6,
          dropoffLng: 121.1,
          recipientName: 'Status Test Recipient',
          recipientContact: '09170000077',
          preferredPickupDate: pickupDate,
          preferredDeliveryDate: deliveryDate,
          itemDescription: 'Status test item',
          itemLengthCm: 30,
          itemWidthCm: 20,
          itemHeightCm: 15,
          itemWeightKg: 1.5,
        });

      activeOrderId = bookingRes.body.order?.id;
    });

    it('advances order status to picked_up', async () => {
      if (!activeOrderId) return;

      const res = await request(app.getHttpServer())
        .patch(`/orders/${activeOrderId}/status`)
        .set('Authorization', `Bearer ${riderToken}`)
        .send({ toStatus: 'picked_up', remarks: 'Picked up from sender' })
        .expect(200);

      expect(['picked_up', 'in_transit']).toContain(res.body.currentStatus);
    });
  });

  // ─── Notifications ─────────────────────────────────────────────────────────

  describe('Notifications', () => {
    let firstNotificationId: string;

    it('returns notification list for the member', async () => {
      const res = await request(app.getHttpServer())
        .get('/notifications')
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);

      expect(Array.isArray(res.body)).toBe(true);
      if (res.body.length > 0) {
        firstNotificationId = res.body[0].id;
      }
    });

    it('marks a notification as read', async () => {
      if (!firstNotificationId) return;

      await request(app.getHttpServer())
        .patch(`/notifications/${firstNotificationId}/read`)
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);
    });

    it('requires auth', async () => {
      await request(app.getHttpServer()).get('/notifications').expect(401);
    });
  });

  describe('Notification preferences', () => {
    it('returns default email preferences and updates only the requested flag', async () => {
      const before = await request(app.getHttpServer())
        .get('/me/notification-preferences')
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);
      const initial = before.body as NotificationPreferences;
      for (const category of Object.keys(initial) as NotificationCategory[]) {
        expect(initial[category].email).toBe(false);
      }
      const updated = await request(app.getHttpServer())
        .patch('/me/notification-preferences')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ booking: { email: true } })
        .expect(200);
      expect(updated.body).toEqual({
        ...initial,
        booking: { ...initial.booking, email: true },
      });
      const read = await request(app.getHttpServer())
        .get('/me/notification-preferences')
        .set('Authorization', `Bearer ${memberToken}`)
        .expect(200);
      expect(read.body).toEqual(updated.body);
      await request(app.getHttpServer())
        .patch('/me/notification-preferences')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ booking: { email: false } })
        .expect(200);
    });

    it.each(['true', 1, {}, [], null])(
      'rejects non-boolean email %j',
      async (email) => {
        await request(app.getHttpServer())
          .patch('/me/notification-preferences')
          .set('Authorization', `Bearer ${memberToken}`)
          .send({ booking: { email } })
          .expect(400);
      },
    );
  });

  // ─── Push notifications ────────────────────────────────────────────────────

  describe('Push notifications', () => {
    const deviceToken = `e2e-device-token-${randomUUID()}`;

    /**
     * `notify()` persists the in-app row and pushes afterwards, both off the
     * request's promise chain, so the HTTP response returns before either has
     * happened. Poll rather than sleep.
     */
    async function waitForPush(orderId: string, timeoutMs = 5000) {
      const deadline = Date.now() + timeoutMs;
      while (Date.now() < deadline) {
        const sent = push.outbox.find(
          (message) =>
            message.token === deviceToken && message.data?.orderId === orderId,
        );
        if (sent) return sent;
        await new Promise((resolve) => setTimeout(resolve, 25));
      }
      return undefined;
    }

    it('registers a device token for the member', async () => {
      await request(app.getHttpServer())
        .post('/notifications/device-token')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ token: deviceToken, platform: 'android' })
        .expect(201);
    });

    it('addresses a push to that device when the member books', async () => {
      push.clear();

      const booking = await request(app.getHttpServer())
        .post('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({
          pickupAddress: '88 Push Street, Malolos, Bulacan',
          pickupLat: 14.7942,
          pickupLng: 120.88,
          dropoffAddress: '12 Shade Avenue, Makati City',
          dropoffLat: 14.5547,
          dropoffLng: 121.0244,
          recipientName: 'Push Recipient',
          recipientContact: '09170000087',
          preferredPickupDate: pickupDate,
          preferredDeliveryDate: deliveryDate,
          itemDescription: 'Push notification test item',
          itemLengthCm: 30,
          itemWidthCm: 20,
          itemHeightCm: 15,
          itemWeightKg: 1.5,
        })
        .expect(201);

      // createBooking answers with the BookingDetail itself.
      const orderId = (booking.body as { id: string }).id;
      expect(orderId).toBeDefined();

      const sent = await waitForPush(orderId);
      expect(sent).toBeDefined();
      expect(sent?.platform).toBe('android');
      expect(sent?.title).toBe('Booking confirmed');
      // The mobile app routes a tapped notification off data.orderId, so a
      // push carrying the title but not the id opens the app at nothing in
      // particular. That is the half of tap-through a server can assert.
      expect(sent?.data?.orderId).toBe(orderId);
      // FCM only carries strings in `data`.
      for (const value of Object.values(sent?.data ?? {})) {
        expect(typeof value).toBe('string');
      }
    });

    it('reports the delivery on the admin status endpoint', async () => {
      const res = await request(app.getHttpServer())
        .get('/admin/notifications/status')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);

      const status = ((res.body as { data?: FcmStatus }).data ??
        res.body) as FcmStatus;
      expect(status.transport).toBe('log');
      expect(status.configured).toBe(true);
      expect(status.disabledReason).toBeNull();
      expect(status.succeeded).toBeGreaterThan(0);
      expect(status.lastSuccessAt).not.toBeNull();
      expect(status.skippedDisabled).toBe(0);
      // The invariant the counters are meant to hold.
      expect(status.attempted).toBe(
        status.succeeded +
          status.failed +
          status.retired +
          status.skippedDisabled,
      );
    });

    // SQA BUG-007: signing out has to release the phone's token, or the next
    // person to use the phone keeps receiving this account's pushes.
    it('DELETE /notifications/device-token stops pushes to that device', async () => {
      // 200/204 rather than 400 also proves the route is not swallowed by
      // DELETE /notifications/:id, whose id pipe rejects "device-token".
      const released = await request(app.getHttpServer())
        .delete('/notifications/device-token')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ token: deviceToken });
      expect([200, 204]).toContain(released.status);

      // A second device the member keeps is the positive control: it proves
      // the booking below really pushed, so silence on the released token is
      // meaningful rather than a push that never happened.
      const keptToken = `e2e-kept-device-${randomUUID()}`;
      await request(app.getHttpServer())
        .post('/notifications/device-token')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({ token: keptToken, platform: 'ios' })
        .expect(201);

      push.clear();
      const booking = await request(app.getHttpServer())
        .post('/bookings')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({
          pickupAddress: '90 Release Street, Malolos, Bulacan',
          pickupLat: 14.7942,
          pickupLng: 120.88,
          dropoffAddress: '14 Signed Out Avenue, Makati City',
          dropoffLat: 14.5547,
          dropoffLng: 121.0244,
          recipientName: 'Release Recipient',
          recipientContact: '09170000088',
          preferredPickupDate: pickupDate,
          preferredDeliveryDate: deliveryDate,
          itemDescription: 'Push release test item',
          itemLengthCm: 30,
          itemWidthCm: 20,
          itemHeightCm: 15,
          itemWeightKg: 1.5,
        })
        .expect(201);
      const orderId = (booking.body as { id: string }).id;

      const deadline = Date.now() + 5000;
      let kept: (typeof push.outbox)[number] | undefined;
      while (!kept && Date.now() < deadline) {
        kept = push.outbox.find(
          (message) =>
            message.token === keptToken && message.data?.orderId === orderId,
        );
        if (!kept) await new Promise((resolve) => setTimeout(resolve, 25));
      }
      expect(kept).toBeDefined();
      // sendPush walks the recipient's tokens in turn; let it finish.
      await new Promise((resolve) => setTimeout(resolve, 50));

      expect(
        push.outbox.filter((message) => message.token === deviceToken),
      ).toEqual([]);
    });

    it('rejects a release with no token', async () => {
      await request(app.getHttpServer())
        .delete('/notifications/device-token')
        .set('Authorization', `Bearer ${memberToken}`)
        .send({})
        .expect(400);
    });
  });

  // ─── AI Status ─────────────────────────────────────────────────────────────

  describe('AI status', () => {
    it('returns AI model phase info for admin', async () => {
      const res = await request(app.getHttpServer())
        .get('/admin/ai/status')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);

      // Phase moved under each model when the data-collection phase was
      // dropped; there is no top-level `phase` any more. These are the exact
      // fields AiStatusSummary.fromJson reads in
      // mobile/lib/models/app_models.dart, so this pins the contract the app
      // depends on rather than any one key.
      const phases = ['disabled', 'active', 'training'];
      expect(phases).toContain(res.body.forecastStatus);
      expect(phases).toContain(res.body.prophet.phase);
      expect(phases).toContain(res.body.xgboost.phase);
      expect(typeof res.body.prophetEnabled).toBe('boolean');
      expect(typeof res.body.xgboostEnabled).toBe('boolean');
    });
  });
  describe('Admin rider management', () => {
    beforeAll(async () => {
      for (const role of ['admin', 'member', 'rider']) {
        const response = await request(app.getHttpServer())
          .post('/auth/login')
          .send({
            email: `${role}@renierexpress.local`,
            password: `${role}123`,
          })
          .expect(201);
        if (role === 'admin')
          adminToken = (response.body as { accessToken: string }).accessToken;
        if (role === 'member')
          memberToken = (response.body as { accessToken: string }).accessToken;
        if (role === 'rider')
          riderToken = (response.body as { accessToken: string }).accessToken;
      }
    });
    const input = {
      fullName: 'New Rider',
      contactNumber: '+63 917-123-4567',
      email: ' NEW.RIDER@example.test ',
      coverageZone: [' Makati '],
      vehiclePlate: ' ABC 123 ',
    };
    let riderId: string;
    let temporaryPassword: string;

    it('creates a rider, preserving DTO normalization, and lists them', async () => {
      const response = await request(app.getHttpServer())
        .post('/admin/riders')
        .set('Authorization', `Bearer ${adminToken}`)
        .send(input)
        .expect(201);
      expect(response.body).toMatchObject({
        fullName: 'New Rider',
        email: 'new.rider@example.test',
        contactNumber: '09171234567',
        coverageZone: ['Makati / BGC'],
        vehiclePlate: 'ABC 123',
        isActive: true,
      });
      expect(response.body).not.toHaveProperty('password');
      riderId = (response.body as { id: string }).id;
      temporaryPassword = (response.body as { temporaryPassword: string })
        .temporaryPassword;
      const listed = await request(app.getHttpServer())
        .get('/admin/riders')
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(200);
      expect(
        (listed.body as { id: string }[]).find(
          (row: { id: string }) => row.id === riderId,
        ),
      ).toMatchObject({ email: 'new.rider@example.test', isActive: true });
      expect(JSON.stringify(listed.body)).not.toContain(temporaryPassword);
    });

    it('logs in using the generated password as a rider', async () => {
      const response = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'new.rider@example.test', password: temporaryPassword })
        .expect(201);
      expect(
        (response.body as { profile: { role: string } }).profile.role,
      ).toBe('rider');
    });

    it('rejects empty coverage and client-supplied passwords', async () => {
      for (const patch of [
        { coverageZone: [] },
        { coverageZone: ['   '] },
        { password: 'Injected123!' },
      ]) {
        await request(app.getHttpServer())
          .post('/admin/riders')
          .set('Authorization', `Bearer ${adminToken}`)
          .send({ ...input, email: 'other@example.test', ...patch })
          .expect(400);
      }
    });

    it('edits details and refuses an email edit', async () => {
      await request(app.getHttpServer())
        .patch(`/admin/riders/${riderId}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          fullName: 'Edited Rider',
          contactNumber: '09179876543',
          vehiclePlate: '',
        })
        .expect(200);
      await request(app.getHttpServer())
        .patch(`/admin/riders/${riderId}`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ email: 'changed@example.test' })
        .expect(400);
    });

    it.each([
      ['post', '/admin/riders'],
      ['patch', '/admin/riders/:id'],
      ['post', '/admin/riders/:id/reactivate'],
      ['post', '/admin/riders/:id/suspend'],
      ['post', '/admin/riders/:id/reset-password'],
    ])(
      'guards %s %s for every non-admin role and unauthenticated request',
      async (method, path) => {
        const url = path.replace(':id', riderId);
        for (const token of [undefined, memberToken, riderToken]) {
          const req =
            method === 'patch'
              ? request(app.getHttpServer()).patch(url)
              : request(app.getHttpServer()).post(url);
          if (token) req.set('Authorization', `Bearer ${token}`);
          await req.send({}).expect(token ? 403 : 401);
        }
      },
    );

    it('suspends a rider and reports it inactive', async () => {
      const login = await request(app.getHttpServer())
        .post('/auth/login')
        .send({ email: 'new.rider@example.test', password: temporaryPassword })
        .expect(201);
      const newRiderToken = (login.body as { accessToken: string }).accessToken;
      await request(app.getHttpServer())
        .patch('/rider/availability')
        .set('Authorization', `Bearer ${newRiderToken}`)
        .send({ isAvailable: true })
        .expect(200);

      type Row = { id: string; isActive: boolean; status: string };
      const rowFor = async () => {
        const listed = await request(app.getHttpServer())
          .get('/admin/riders')
          .set('Authorization', `Bearer ${adminToken}`)
          .expect(200);
        return (listed.body as Row[]).find((row) => row.id === riderId)!;
      };
      expect(await rowFor()).toMatchObject({
        isActive: true,
        status: 'available',
      });

      // No body at all: the mobile client sends none, so the optional DTO
      // has to pass the global ValidationPipe without one.
      const suspended = await request(app.getHttpServer())
        .post(`/admin/riders/${riderId}/suspend`)
        .set('Authorization', `Bearer ${adminToken}`)
        .expect(201);
      expect(suspended.body).toMatchObject({ id: riderId, isActive: false });

      const row = await rowFor();
      expect(row.isActive).toBe(false);
      expect(row.status).not.toBe('available');
    });
  });
});
