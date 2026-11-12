import { ConfigService } from '@nestjs/config';
import {
  ArchiveCipher,
  ArchiveDecryptError,
  ArchiveKeyMissingError,
  SealedEntry,
} from './archive-cipher';

const KEY_A = Buffer.alloc(32, 1).toString('base64');
const KEY_B = Buffer.alloc(32, 2).toString('base64');
const ORDER = '11111111-1111-4111-8111-111111111111';
const OTHER = '22222222-2222-4222-8222-222222222222';
const PAYLOAD = { order: { recipientName: 'Maria Santos', lat: 14.6349 } };

function cipher(env: Record<string, string>): ArchiveCipher {
  return new ArchiveCipher(new ConfigService(env));
}

function flip(buffer: Buffer, index = 0): Buffer {
  const copy = Buffer.from(buffer);
  copy[index] ^= 0x01;
  return copy;
}

describe('ArchiveCipher', () => {
  const saved: Record<string, string | undefined> = {};
  const names = [
    'ARCHIVE_ENCRYPTION_KEY',
    'ARCHIVE_ENCRYPTION_KEY_ID',
    'ARCHIVE_ENCRYPTION_PREVIOUS_KEYS',
  ];
  beforeAll(() => {
    // ConfigService prefers process.env; keep the host's values out.
    for (const name of names) {
      saved[name] = process.env[name];
      delete process.env[name];
    }
  });
  afterAll(() => {
    for (const name of names)
      if (saved[name] !== undefined) process.env[name] = saved[name];
  });

  it('round-trips a payload with a fresh 12-byte nonce per entry', () => {
    const c = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A });
    expect(c.isConfigured()).toBe(true);
    const first = c.seal('order', ORDER, PAYLOAD, ORDER);
    const second = c.seal('order', ORDER, PAYLOAD, ORDER);
    expect(first.keyId).toBe('k1');
    expect(first.nonce).toHaveLength(12);
    expect(first.authTag).toHaveLength(16);
    expect(first.nonce.equals(second.nonce)).toBe(false);
    expect(first.ciphertext.equals(second.ciphertext)).toBe(false);
    expect(first.ciphertext.toString('utf8')).not.toContain('Maria');
    expect(c.open('order', ORDER, first, ORDER)).toEqual(PAYLOAD);
    expect(c.open('order', ORDER, second, ORDER)).toEqual(PAYLOAD);
  });

  it('records the configured key id', () => {
    const c = cipher({
      ARCHIVE_ENCRYPTION_KEY: KEY_A,
      ARCHIVE_ENCRYPTION_KEY_ID: '2026-11',
    });
    expect(c.seal('order', ORDER, null, ORDER).keyId).toBe('2026-11');
  });

  describe('rejects tampering', () => {
    const c = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A });
    const entry = c.seal('order', ORDER, PAYLOAD, ORDER);
    it.each<[string, () => unknown]>([
      [
        'a flipped ciphertext byte',
        () =>
          c.open(
            'order',
            ORDER,
            {
              ...entry,
              ciphertext: flip(entry.ciphertext, 3),
            },
            ORDER,
          ),
      ],
      [
        'a flipped tag byte',
        () =>
          c.open(
            'order',
            ORDER,
            { ...entry, authTag: flip(entry.authTag) },
            ORDER,
          ),
      ],
      [
        'a flipped nonce byte',
        () =>
          c.open('order', ORDER, { ...entry, nonce: flip(entry.nonce) }, ORDER),
      ],
      ['a different subject id', () => c.open('order', OTHER, entry, ORDER)],
      ['a different order id', () => c.open('order', ORDER, entry, OTHER)],
      [
        'a different subject type',
        () => c.open('proof_of_delivery', ORDER, entry, ORDER),
      ],
      [
        'a truncated tag',
        () =>
          c.open(
            'order',
            ORDER,
            {
              ...entry,
              authTag: entry.authTag.subarray(0, 8),
            },
            ORDER,
          ),
      ],
    ])('%s', (_label, attempt) => {
      expect(attempt).toThrow(ArchiveDecryptError);
    });
  });

  it('opens entries sealed under a previous key after rotation', () => {
    const before = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A });
    const old = before.seal(
      'proof_of_pickup',
      ORDER,
      { remarks: 'Gate 2' },
      ORDER,
    );
    const after = cipher({
      ARCHIVE_ENCRYPTION_KEY: KEY_B,
      ARCHIVE_ENCRYPTION_KEY_ID: 'k2',
      ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `k1:${KEY_A}`,
    });
    expect(after.open('proof_of_pickup', ORDER, old, ORDER)).toEqual({
      remarks: 'Gate 2',
    });
    const fresh = after.seal('proof_of_pickup', ORDER, { remarks: 'x' }, ORDER);
    expect(fresh.keyId).toBe('k2');
    // Without the previous key the old entry is unreadable.
    expect(() =>
      cipher({
        ARCHIVE_ENCRYPTION_KEY: KEY_B,
        ARCHIVE_ENCRYPTION_KEY_ID: 'k2',
      }).open('proof_of_pickup', ORDER, old, ORDER),
    ).toThrow(ArchiveDecryptError);
  });

  it('fails as a decrypt error when the right id holds the wrong key', () => {
    const entry = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A }).seal(
      'order',
      ORDER,
      PAYLOAD,
      ORDER,
    );
    expect(() =>
      cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_B }).open(
        'order',
        ORDER,
        entry,
        ORDER,
      ),
    ).toThrow(ArchiveDecryptError);
  });

  it('opens with previous keys only, but cannot seal', () => {
    const entry = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A }).seal(
      'order',
      ORDER,
      PAYLOAD,
      ORDER,
    );
    const readOnly = cipher({
      ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `k1:${KEY_A}`,
    });
    expect(readOnly.isConfigured()).toBe(false);
    expect(readOnly.open('order', ORDER, entry, ORDER)).toEqual(PAYLOAD);
    expect(() => readOnly.seal('order', ORDER, PAYLOAD, ORDER)).toThrow(
      ArchiveKeyMissingError,
    );
  });

  it('without a key reports unconfigured and refuses to seal or open', () => {
    const entry: SealedEntry = cipher({ ARCHIVE_ENCRYPTION_KEY: KEY_A }).seal(
      'order',
      ORDER,
      PAYLOAD,
      ORDER,
    );
    for (const c of [cipher({}), cipher({ ARCHIVE_ENCRYPTION_KEY: '  ' })]) {
      expect(c.isConfigured()).toBe(false);
      expect(() => c.seal('order', ORDER, PAYLOAD, ORDER)).toThrow(
        ArchiveKeyMissingError,
      );
      expect(() => c.open('order', ORDER, entry, ORDER)).toThrow(
        ArchiveKeyMissingError,
      );
    }
  });

  it.each<[string, Record<string, string>, RegExp]>([
    [
      'a key of the wrong length',
      { ARCHIVE_ENCRYPTION_KEY: Buffer.alloc(16, 1).toString('base64') },
      /exactly 32 bytes/,
    ],
    [
      'a key that is not base64',
      { ARCHIVE_ENCRYPTION_KEY: 'not base64 at all!' },
      /not valid base64/,
    ],
    [
      'a key with broken padding',
      { ARCHIVE_ENCRYPTION_KEY: KEY_A.slice(0, -1) },
      /not valid base64/,
    ],
    [
      'a previous key reusing the current id',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_A,
        ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `k1:${KEY_B}`,
      },
      /more than once/,
    ],
    [
      'two previous keys with the same id',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_A,
        ARCHIVE_ENCRYPTION_KEY_ID: 'k3',
        ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `k1:${KEY_A},k1:${KEY_B}`,
      },
      /more than once/,
    ],
    [
      'a previous key without an id',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_A,
        ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: KEY_B,
      },
      /id:base64/,
    ],
    [
      'a previous key of the wrong length',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_A,
        ARCHIVE_ENCRYPTION_KEY_ID: 'k2',
        ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `k1:${Buffer.alloc(31).toString('base64')}`,
      },
      /exactly 32 bytes/,
    ],
    [
      'an invalid key id',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_A,
        ARCHIVE_ENCRYPTION_KEY_ID: 'bad id:with spaces',
      },
      /invalid key id/,
    ],
    [
      'a key pasted into the key id',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_B,
        ARCHIVE_ENCRYPTION_KEY_ID: KEY_A,
      },
      /invalid key id/,
    ],
    [
      'a swapped key:id pair in the previous keys',
      {
        ARCHIVE_ENCRYPTION_KEY: KEY_B,
        ARCHIVE_ENCRYPTION_KEY_ID: 'k2',
        ARCHIVE_ENCRYPTION_PREVIOUS_KEYS: `${KEY_A}:k1`,
      },
      /invalid key id/,
    ],
  ])(
    'aborts construction on %s without echoing key material',
    (_l, env, message) => {
      let thrown: unknown;
      try {
        cipher(env);
      } catch (error) {
        thrown = error;
      }
      expect(thrown).toBeInstanceOf(Error);
      const text = (thrown as Error).message;
      expect(text).toMatch(message);
      expect(text).not.toContain(KEY_A);
      expect(text).not.toContain(KEY_B);
    },
  );
});
