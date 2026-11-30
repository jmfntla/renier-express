import { generateKeyPairSync } from 'node:crypto';
import { ConfigService } from '@nestjs/config';
import { deleteApp, getApps } from 'firebase-admin/app';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { InMemoryDeviceTokenRepository } from '../../repositories/device-token.repository.memory';
import { InMemoryUnitOfWork } from '../../repositories/unit-of-work.memory';
import { AppStore } from '../../store/app.store';
import { FcmService } from './fcm.service';
import { LogPushTransport } from './transports/log.transport';

/**
 * The placeholder that ships in backend/.env.example, verbatim. The guard in
 * createMessagingClient keys off the `...` elision inside it, so a change to
 * this string on either side must break this test rather than silently ship a
 * build that hands firebase-admin an unusable key.
 */
const PLACEHOLDER_KEY =
  '-----BEGIN PRIVATE KEY-----\\n...\\n-----END PRIVATE KEY-----\\n';

/** A structurally valid PKCS#8 key, so `cert()` has nothing to object to. */
function wellFormedKey(): string {
  const { privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
    publicKeyEncoding: { type: 'spki', format: 'pem' },
  });
  return privateKey;
}

function config(values: Record<string, string | undefined>): ConfigService {
  return { get: (key: string) => values[key] } as unknown as ConfigService;
}

function deviceTokens(activeCount = 0): DeviceTokenRepository {
  return {
    deleteForProfile: jest.fn(),
    upsert: jest.fn(),
    listForProfile: jest.fn().mockResolvedValue([]),
    listAllForProfile: jest.fn().mockResolvedValue([]),
    deactivate: jest.fn(),
    deactivateForOtherProfiles: jest.fn(),
    deactivateForProfile: jest.fn(),
    countActive: jest.fn().mockResolvedValue(activeCount),
    countExpired: jest.fn().mockResolvedValue(0),
    pruneExpired: jest.fn().mockResolvedValue(0),
  };
}

function build(
  values: Record<string, string | undefined>,
  activeCount = 0,
): FcmService {
  return new FcmService(
    deviceTokens(activeCount),
    config(values),
    new InMemoryUnitOfWork(),
  );
}

const CREDENTIALS = {
  FIREBASE_PROJECT_ID: 'renier-express-17c7d',
  FIREBASE_CLIENT_EMAIL:
    'firebase-adminsdk@renier-express-17c7d.iam.gserviceaccount.com',
};

describe('FcmService client configuration', () => {
  afterEach(async () => {
    // initializeApp registers a named app on a process-wide registry; leaving
    // it behind would let one test's client satisfy the next one's lookup.
    await Promise.all(
      getApps()
        .filter((app) => app.name === 'renier-express')
        .map((app) => deleteApp(app)),
    );
    jest.restoreAllMocks();
  });

  it('disables the client when the private key is the .env.example placeholder', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: PLACEHOLDER_KEY,
    });

    const status = await service.getStatus();
    expect(status.configured).toBe(false);
    expect(status.disabledReason).toBe('placeholder_private_key');
  });

  it('disables the client when the private key is absent', async () => {
    const service = build({ ...CREDENTIALS, FIREBASE_PRIVATE_KEY: undefined });

    const status = await service.getStatus();
    expect(status.configured).toBe(false);
    expect(status.disabledReason).toBe('missing_credentials');
  });

  it('disables the client when only the key is present', async () => {
    const service = build({ FIREBASE_PRIVATE_KEY: wellFormedKey() });

    const status = await service.getStatus();
    expect(status.configured).toBe(false);
    expect(status.disabledReason).toBe('missing_credentials');
  });

  it('builds a client from a well-formed key', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: wellFormedKey(),
    });

    const status = await service.getStatus();
    expect(status.configured).toBe(true);
    expect(status.disabledReason).toBeNull();
  });

  it('accepts a key whose newlines are `\\n` escapes, as Railway stores it', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: `"${wellFormedKey().replace(/\n/g, '\\n')}"`,
    });

    expect((await service.getStatus()).configured).toBe(true);
  });

  it('reports the token count so "nobody registered" is distinguishable', async () => {
    const service = build(
      { ...CREDENTIALS, FIREBASE_PRIVATE_KEY: PLACEHOLDER_KEY },
      37,
    );

    expect((await service.getStatus()).activeDeviceTokens).toBe(37);
  });
});

describe('FcmService delivery counters', () => {
  it('counts a skipped send while the client is disabled, and never a success', async () => {
    const repository = deviceTokens();
    (repository.listForProfile as jest.Mock).mockResolvedValue([
      { id: 't1', token: 'abcdef1234', platform: 'android' },
    ]);
    const service = new FcmService(
      repository,
      config({ ...CREDENTIALS, FIREBASE_PRIVATE_KEY: PLACEHOLDER_KEY }),
      new InMemoryUnitOfWork(),
    );

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    const status = await service.getStatus();
    expect(status.attempted).toBe(1);
    expect(status.skippedDisabled).toBe(1);
    expect(status.succeeded).toBe(0);
    expect(status.lastAttemptAt).not.toBeNull();
    expect(status.lastSuccessAt).toBeNull();
  });

  it('leaves every counter at zero when the profile has no tokens', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: PLACEHOLDER_KEY,
    });

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect((await service.getStatus()).attempted).toBe(0);
  });
});

/** Shaped like a FirebaseMessagingError: a `code`, and the server's message. */
function fcmError(code: string, message = ''): Error & { code: string } {
  return Object.assign(new Error(message), { code });
}

function tokenRow(id: string, token = `${id}-registration-token`) {
  return { id, token, platform: 'android' as const };
}

/**
 * A service on the log transport, with `send` under the test's control. The
 * transport choice only matters in that it is enabled — what is exercised here
 * is FcmService's handling of what a send throws.
 */
function serviceWithFailingSend(
  error: unknown,
  rows = [tokenRow('t1')],
): { service: FcmService; deactivate: jest.Mock } {
  const repository = deviceTokens();
  (repository.listForProfile as jest.Mock).mockResolvedValue(rows);
  // Assigned rather than read back off the repository: reading a method
  // reference to hand to `expect` is what unbound-method objects to.
  const deactivate: jest.Mock = jest.fn().mockResolvedValue(undefined);
  repository.deactivate = deactivate as DeviceTokenRepository['deactivate'];
  const service = new FcmService(
    repository,
    config({ PUSH_TRANSPORT: 'log', ...CREDENTIALS }),
    new InMemoryUnitOfWork(),
  );
  jest.spyOn(service.transport, 'send').mockRejectedValue(error);
  return { service, deactivate };
}

describe('FcmService rejects a key that cannot sign', () => {
  afterEach(async () => {
    await Promise.all(
      getApps()
        .filter((app) => app.name === 'renier-express')
        .map((app) => deleteApp(app)),
    );
  });

  /**
   * The shape a key takes when it is pasted into a Railway variable that was
   * already quoted: the stored value carries escaped quotes, and stripping the
   * single surrounding quote leaves them attached to the PEM.
   */
  it('refuses a key wrapped in a second layer of quoting', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: `\\"${wellFormedKey()}\\"`,
    });

    const status = await service.getStatus();
    // `cert()` accepts this happily; it never parses the key. Without the
    // check this is `configured: true` and every send fails at sign time.
    expect(status.configured).toBe(false);
    expect(status.disabledReason).toBe('malformed_private_key');
    expect(status.disabledDetail).toMatch(/PEM header/);
  });

  it('refuses a key whose newlines were flattened away', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: wellFormedKey().replace(/\n/g, ''),
    });

    const status = await service.getStatus();
    expect(status.disabledReason).toBe('malformed_private_key');
    expect(status.disabledDetail).toMatch(/single line/);
  });

  it('never puts the key itself in the detail', async () => {
    const key = wellFormedKey();
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: `\\"${key}\\"`,
    });

    const { disabledDetail } = await service.getStatus();
    const body = key.split('\n')[1];
    expect(body.length).toBeGreaterThan(20);
    expect(disabledDetail).not.toContain(body);
  });

  it('names which variables are unset rather than just "some of three"', async () => {
    const service = build({ FIREBASE_PRIVATE_KEY: wellFormedKey() });

    const status = await service.getStatus();
    expect(status.disabledReason).toBe('missing_credentials');
    expect(status.disabledDetail).toContain('FIREBASE_PROJECT_ID');
    expect(status.disabledDetail).toContain('FIREBASE_CLIENT_EMAIL');
    expect(status.disabledDetail).not.toContain('FIREBASE_PRIVATE_KEY');
  });

  it('still accepts the well-formed Railway form', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: `"${wellFormedKey().replace(/\n/g, '\\n')}"`,
    });

    const status = await service.getStatus();
    expect(status.configured).toBe(true);
    expect(status.disabledDetail).toBeNull();
  });
});

describe('FcmService transport selection', () => {
  afterEach(async () => {
    await Promise.all(
      getApps()
        .filter((app) => app.name === 'renier-express')
        .map((app) => deleteApp(app)),
    );
  });

  it('defaults to fcm, so a deployment that sets nothing still really sends', async () => {
    const service = build({
      ...CREDENTIALS,
      FIREBASE_PRIVATE_KEY: wellFormedKey(),
    });

    const status = await service.getStatus();
    expect(status.transport).toBe('fcm');
    expect(status.configured).toBe(true);
  });

  it('runs on the log transport when PUSH_TRANSPORT=log, with no Firebase key', async () => {
    const service = build({ PUSH_TRANSPORT: 'log' });

    const status = await service.getStatus();
    expect(status.transport).toBe('log');
    expect(status.configured).toBe(true);
    expect(status.disabledReason).toBeNull();
  });

  it('captures what it would have sent, so a suite can assert on intent', async () => {
    const repository = deviceTokens();
    (repository.listForProfile as jest.Mock).mockResolvedValue([
      tokenRow('t1', 'device-token-1'),
    ]);
    const service = new FcmService(
      repository,
      config({ PUSH_TRANSPORT: 'log' }),
      new InMemoryUnitOfWork(),
    );

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055', {
      orderId: 'order-1',
      attempt: 2,
    });

    const outbox = (service.transport as LogPushTransport).outbox;
    expect(outbox).toHaveLength(1);
    expect(outbox[0]).toMatchObject({
      token: 'device-token-1',
      platform: 'android',
      title: 'Out for delivery',
      body: 'RE-0055',
      // FCM data values are strings on the wire; the mobile app reads orderId
      // out of this map to route a tapped notification.
      data: { orderId: 'order-1', attempt: '2' },
    });
    expect((await service.getStatus()).succeeded).toBe(1);
  });

  it('refuses to boot on an unknown PUSH_TRANSPORT rather than silently picking one', () => {
    expect(() => build({ PUSH_TRANSPORT: 'apns' })).toThrow(
      /PUSH_TRANSPORT must be one of/,
    );
  });
});

describe('FcmService dead-token retirement', () => {
  afterEach(() => jest.restoreAllMocks());

  it.each([
    ['messaging/registration-token-not-registered', 'app uninstalled'],
    ['messaging/invalid-registration-token', 'token rotated'],
  ])('retires a token FCM reports as %s', async (code) => {
    const { service, deactivate } = serviceWithFailingSend(fcmError(code));

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect(deactivate).toHaveBeenCalledWith('t1-registration-token');
    const status = await service.getStatus();
    expect(status.retired).toBe(1);
    // Not a failure an admin needs to act on, so it must not look like one.
    expect(status.failed).toBe(0);
    expect(status.lastError).toBeNull();
  });

  it('reads the code from errorInfo when that is where firebase-admin put it', async () => {
    const { service, deactivate } = serviceWithFailingSend({
      errorInfo: { code: 'messaging/registration-token-not-registered' },
    });

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect(deactivate).toHaveBeenCalled();
    expect((await service.getStatus()).retired).toBe(1);
  });

  it('retires the invalid-argument the HTTP v1 API returns for a malformed token', async () => {
    const { service, deactivate } = serviceWithFailingSend(
      fcmError(
        'messaging/invalid-argument',
        'The registration token is not a valid FCM registration token',
      ),
    );

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect(deactivate).toHaveBeenCalled();
    expect((await service.getStatus()).retired).toBe(1);
  });

  it('keeps the token when invalid-argument is about the message, not the token', async () => {
    // Same code, different cause. Retiring on it indiscriminately would empty
    // the table the first time a caller sends an unusable payload.
    const { service, deactivate } = serviceWithFailingSend(
      fcmError(
        'messaging/invalid-argument',
        'Invalid JSON payload received. Unknown name "notificaton".',
      ),
    );

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect(deactivate).not.toHaveBeenCalled();
    const status = await service.getStatus();
    expect(status.retired).toBe(0);
    expect(status.failed).toBe(1);
    expect(status.lastError).toContain('Invalid JSON payload');
  });

  it('keeps every token when the server holds the wrong project credentials', async () => {
    // mismatched-credential is a verdict about the server, not the device: one
    // wrong Railway variable must not cost the whole device_tokens table.
    const { service, deactivate } = serviceWithFailingSend(
      fcmError('messaging/mismatched-credential', 'SenderId mismatch'),
      [tokenRow('t1'), tokenRow('t2'), tokenRow('t3')],
    );

    await service.sendPush('profile-1', 'Out for delivery', 'RE-0055');

    expect(deactivate).not.toHaveBeenCalled();
    expect((await service.getStatus()).failed).toBe(3);
  });

  it('carries on to the next token instead of throwing out of sendPush', async () => {
    const repository = deviceTokens();
    (repository.listForProfile as jest.Mock).mockResolvedValue([
      tokenRow('dead'),
      tokenRow('live'),
    ]);
    (repository.deactivate as jest.Mock).mockResolvedValue(undefined);
    const service = new FcmService(
      repository,
      config({ PUSH_TRANSPORT: 'log' }),
      new InMemoryUnitOfWork(),
    );
    jest
      .spyOn(service.transport, 'send')
      .mockRejectedValueOnce(
        fcmError('messaging/registration-token-not-registered'),
      )
      .mockResolvedValueOnce(undefined);

    await expect(
      service.sendPush('profile-1', 'Out for delivery', 'RE-0055'),
    ).resolves.toBeUndefined();

    const status = await service.getStatus();
    expect(status.retired).toBe(1);
    expect(status.succeeded).toBe(1);
    expect(status.lastSuccessAt).not.toBeNull();
    expect(status.attempted).toBe(
      status.succeeded +
        status.failed +
        status.retired +
        status.skippedDisabled,
    );
  });

  it('survives a deactivate that itself fails', async () => {
    const { service, deactivate } = serviceWithFailingSend(
      fcmError('messaging/registration-token-not-registered'),
    );
    deactivate.mockRejectedValue(new Error('database unavailable'));

    await expect(
      service.sendPush('profile-1', 'Out for delivery', 'RE-0055'),
    ).resolves.toBeUndefined();
    expect((await service.getStatus()).retired).toBe(1);
  });
});

/**
 * SQA BUG-007: a phone keeps one FCM token across every account that signs in
 * on it. While that token stayed active under each of them, the next person on
 * a shared phone received the previous person's account pushes.
 */
describe('FcmService device token ownership', () => {
  function realService() {
    const repository = new InMemoryDeviceTokenRepository(new AppStore());
    const service = new FcmService(
      repository,
      config({ PUSH_TRANSPORT: 'log' }),
      new InMemoryUnitOfWork(),
    );
    return { repository, service };
  }

  const PHONE = 'shared-phone-token';

  it('registering a token moves it off every other profile', async () => {
    const { repository, service } = realService();

    await service.registerToken('victor', PHONE, 'android');
    await service.registerToken('paolo', PHONE, 'android');
    await service.registerToken('admin', PHONE, 'android');

    // One token, one active owner: the profile that registered it last.
    expect(await repository.listForProfile('victor')).toEqual([]);
    expect(await repository.listForProfile('paolo')).toEqual([]);
    expect(
      (await repository.listForProfile('admin')).map((row) => row.token),
    ).toEqual([PHONE]);

    await service.sendPush('victor', 'Registration approved', 'Welcome');
    expect((service.transport as LogPushTransport).outbox).toHaveLength(0);
  });

  it("leaves the registering profile's other devices alone", async () => {
    const { repository, service } = realService();

    await service.registerToken('victor', 'victor-tablet', 'ios');
    await service.registerToken('victor', PHONE, 'android');

    expect(
      (await repository.listForProfile('victor'))
        .map((row) => row.token)
        .sort(),
    ).toEqual([PHONE, 'victor-tablet'].sort());
  });

  it('releasing a token stops pushes to it for the caller only', async () => {
    const { repository, service } = realService();
    await service.registerToken('victor', PHONE, 'android');
    await service.registerToken('paolo', 'paolo-phone', 'android');

    await service.releaseToken('victor', PHONE);
    // Someone else naming a token they do not own changes nothing.
    await service.releaseToken('victor', 'paolo-phone');

    expect(await repository.listForProfile('victor')).toEqual([]);
    expect(
      (await repository.listForProfile('paolo')).map((row) => row.token),
    ).toEqual(['paolo-phone']);
  });

  it('names the recipient in every push so the app can drop one meant for someone else', async () => {
    const { service } = realService();
    await service.registerToken('paolo', PHONE, 'android');

    await service.sendPush('paolo', 'Account suspended', 'Contact support');
    await service.sendPush('paolo', 'Out for delivery', 'RE-0055', {
      orderId: 'order-1',
    });

    const outbox = (service.transport as LogPushTransport).outbox;
    expect(outbox.map((message) => message.data?.recipientProfileId)).toEqual([
      'paolo',
      'paolo',
    ]);
    expect(outbox[1].data?.orderId).toBe('order-1');
  });
});
