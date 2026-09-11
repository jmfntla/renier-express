import { generateKeyPairSync } from 'node:crypto';
import { ConfigService } from '@nestjs/config';
import { deleteApp, getApps } from 'firebase-admin/app';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { FcmService } from './fcm.service';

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
    upsert: jest.fn(),
    listForProfile: jest.fn().mockResolvedValue([]),
    deactivate: jest.fn(),
    countActive: jest.fn().mockResolvedValue(activeCount),
  };
}

function build(
  values: Record<string, string | undefined>,
  activeCount = 0,
): FcmService {
  return new FcmService(deviceTokens(activeCount), config(values));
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
