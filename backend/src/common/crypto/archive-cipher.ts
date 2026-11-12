import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createCipheriv, createDecipheriv, randomBytes } from 'crypto';

/**
 * Seals the personal text that retention removes from old bookings, so an
 * admin can still recover it for a dispute after the live row is blanked.
 *
 * AES-256-GCM with a random 12-byte nonce per entry. The additional
 * authenticated data is `${subjectType}:${subjectId}`, so a ciphertext copied
 * onto another record fails authentication instead of decrypting there.
 *
 * Keys come from the environment:
 * - `ARCHIVE_ENCRYPTION_KEY`: base64 of exactly 32 bytes, used to seal.
 * - `ARCHIVE_ENCRYPTION_KEY_ID`: the id stored with each entry (default `k1`).
 * - `ARCHIVE_ENCRYPTION_PREVIOUS_KEYS`: `id:base64,id:base64`, for opening
 *   entries sealed before a rotation.
 *
 * A key that is present but malformed throws from the constructor, which
 * aborts boot: running with a bad key would seal entries nobody can open. An
 * absent key does not abort boot; `isConfigured()` reports it and the retention
 * sweeper skips the classes that would need it. Keys and plaintext are never
 * logged, and the error messages never include either.
 */

export type ArchiveSubjectType =
  | 'order'
  | 'proof_of_delivery'
  | 'proof_of_pickup';

export interface SealedEntry {
  keyId: string;
  nonce: Buffer;
  ciphertext: Buffer;
  authTag: Buffer;
}

export class ArchiveKeyMissingError extends Error {
  constructor(message = 'The archive encryption key is not configured.') {
    super(message);
    this.name = 'ArchiveKeyMissingError';
  }
}

export class ArchiveDecryptError extends Error {
  constructor(message = 'The archive entry could not be decrypted.') {
    super(message);
    this.name = 'ArchiveDecryptError';
  }
}

const ALGORITHM = 'aes-256-gcm';
const KEY_BYTES = 32;
const NONCE_BYTES = 12;
const TAG_BYTES = 16;
const DEFAULT_KEY_ID = 'k1';
const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/;
const KEY_ID = /^[A-Za-z0-9._-]{1,64}$/;

function decodeKey(name: string, raw: string): Buffer {
  const value = raw.trim();
  if (!BASE64.test(value) || value.length % 4 !== 0) {
    throw new Error(`${name} is not valid base64.`);
  }
  const key = Buffer.from(value, 'base64');
  if (key.length !== KEY_BYTES) {
    throw new Error(
      `${name} must decode to exactly ${KEY_BYTES} bytes (got ${key.length}). Generate one with: openssl rand -base64 32`,
    );
  }
  return key;
}

function checkKeyId(name: string, id: string): string {
  if (!KEY_ID.test(id)) {
    throw new Error(
      // The value is left out: a key pasted into the id slot (or a swapped
      // id:key pair) must never reach the boot log.
      `${name} has an invalid key id (use letters, digits, ".", "_" or "-", at most 64 characters).`,
    );
  }
  return id;
}

/** Parses the archive key settings. Exported for the unit tests. */
export function parseArchiveKeys(read: (name: string) => string | undefined): {
  currentKeyId: string | null;
  keys: Map<string, Buffer>;
} {
  const keys = new Map<string, Buffer>();
  const rawKey = read('ARCHIVE_ENCRYPTION_KEY')?.trim() ?? '';
  const rawId = read('ARCHIVE_ENCRYPTION_KEY_ID')?.trim() || DEFAULT_KEY_ID;
  const rawPrevious = read('ARCHIVE_ENCRYPTION_PREVIOUS_KEYS')?.trim() ?? '';

  let currentKeyId: string | null = null;
  if (rawKey) {
    currentKeyId = checkKeyId('ARCHIVE_ENCRYPTION_KEY_ID', rawId);
    keys.set(currentKeyId, decodeKey('ARCHIVE_ENCRYPTION_KEY', rawKey));
  }

  if (rawPrevious) {
    for (const part of rawPrevious.split(',')) {
      const item = part.trim();
      if (!item) continue;
      const separator = item.indexOf(':');
      if (separator <= 0) {
        throw new Error(
          'ARCHIVE_ENCRYPTION_PREVIOUS_KEYS must be a comma-separated list of id:base64 pairs.',
        );
      }
      const id = checkKeyId(
        'ARCHIVE_ENCRYPTION_PREVIOUS_KEYS',
        item.slice(0, separator).trim(),
      );
      if (keys.has(id)) {
        throw new Error(
          `Archive key id "${id}" is configured more than once. Each key needs its own id.`,
        );
      }
      keys.set(
        id,
        decodeKey(
          `ARCHIVE_ENCRYPTION_PREVIOUS_KEYS entry "${id}"`,
          item.slice(separator + 1),
        ),
      );
    }
  }

  return { currentKeyId, keys };
}

// The order id is bound in too, so an entry moved to another booking's
// order_id (or a proof entry filed under the wrong order) fails to open
// instead of showing one booking's recipient under another booking.
function aad(
  subjectType: ArchiveSubjectType,
  subjectId: string,
  orderId: string,
): Buffer {
  return Buffer.from(`${subjectType}:${subjectId}:${orderId}`, 'utf8');
}

@Injectable()
export class ArchiveCipher {
  private readonly currentKeyId: string | null;
  private readonly keys: Map<string, Buffer>;

  constructor(config: ConfigService) {
    const parsed = parseArchiveKeys((name) => config.get<string>(name));
    this.currentKeyId = parsed.currentKeyId;
    this.keys = parsed.keys;
  }

  /** True when a current key is set, so new entries can be sealed. */
  isConfigured(): boolean {
    return this.currentKeyId !== null;
  }

  seal(
    subjectType: ArchiveSubjectType,
    subjectId: string,
    payload: unknown,
    orderId: string,
  ): SealedEntry {
    if (this.currentKeyId === null) {
      throw new ArchiveKeyMissingError();
    }
    const key = this.keys.get(this.currentKeyId) as Buffer;
    const nonce = randomBytes(NONCE_BYTES);
    const cipher = createCipheriv(ALGORITHM, key, nonce, {
      authTagLength: TAG_BYTES,
    });
    cipher.setAAD(aad(subjectType, subjectId, orderId));
    const plaintext = Buffer.from(JSON.stringify(payload ?? null), 'utf8');
    const ciphertext = Buffer.concat([
      cipher.update(plaintext),
      cipher.final(),
    ]);
    return {
      keyId: this.currentKeyId,
      nonce,
      ciphertext,
      authTag: cipher.getAuthTag(),
    };
  }

  open(
    subjectType: ArchiveSubjectType,
    subjectId: string,
    entry: SealedEntry,
    orderId: string,
  ): unknown {
    if (this.keys.size === 0) {
      throw new ArchiveKeyMissingError();
    }
    const key = this.keys.get(entry.keyId);
    if (!key) {
      throw new ArchiveDecryptError(
        `No archive key with id "${entry.keyId}" is configured.`,
      );
    }
    if (
      entry.nonce.length !== NONCE_BYTES ||
      entry.authTag.length !== TAG_BYTES
    ) {
      throw new ArchiveDecryptError();
    }
    let plaintext: Buffer;
    try {
      const decipher = createDecipheriv(ALGORITHM, key, entry.nonce, {
        authTagLength: TAG_BYTES,
      });
      decipher.setAAD(aad(subjectType, subjectId, orderId));
      decipher.setAuthTag(entry.authTag);
      plaintext = Buffer.concat([
        decipher.update(entry.ciphertext),
        decipher.final(),
      ]);
    } catch {
      throw new ArchiveDecryptError();
    }
    try {
      return JSON.parse(plaintext.toString('utf8')) as unknown;
    } catch {
      throw new ArchiveDecryptError();
    }
  }
}
