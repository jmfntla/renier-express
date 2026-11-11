import {
  ForbiddenException,
  Injectable,
  InternalServerErrorException,
  Logger,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import {
  ArchiveCipher,
  ArchiveDecryptError,
  ArchiveKeyMissingError,
  ArchiveSubjectType,
} from '../../common/crypto/archive-cipher';
import {
  EncryptedArchive,
  EncryptedArchiveRepository,
} from '../../repositories/encrypted-archive.repository';
import { exposedServerError } from '../../common/filters/http-exception.filter';
import { ArchiveUnlockRepository } from '../../repositories/archive-unlock.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { Profile } from '../../store/types';

export const ARCHIVE_NOT_FOUND_MESSAGE =
  'This booking has no archived details.';
export const ARCHIVE_KEY_MISSING_MESSAGE =
  'Archived details cannot be opened because the archive key is not set up.';
export const ARCHIVE_DECRYPT_FAILED_MESSAGE =
  'Archived details could not be decrypted.';
export const ARCHIVE_ADMIN_REQUIRED_MESSAGE =
  'Only an active, approved administrator can unlock archived details.';

// Positive field lists: whatever else a payload carries, an unlock returns
// exactly the fields the retention sweep clears and nothing more.
const ORDER_FIELDS = [
  'recipientName',
  'recipientContact',
  'recipientId',
  'pickupAddress',
  'dropoffAddress',
  'pickupLatitude',
  'pickupLongitude',
  'dropoffLatitude',
  'dropoffLongitude',
  'itemDescription',
  'handlingNotes',
  'cancellationReason',
] as const;
const STOP_FIELDS = [
  'stopId',
  'stopType',
  'contactName',
  'contactNumber',
  'address',
  'riderRemarks',
  'latitude',
  'longitude',
] as const;
const HISTORY_FIELDS = ['id', 'toStatus', 'createdAt', 'remarks'] as const;
const PROOF_FIELDS = ['remarks', 'latitude', 'longitude'] as const;

type Fields<K extends string> = Record<K, unknown>;
type Proof = Fields<(typeof PROOF_FIELDS)[number]>;

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === 'object'
    ? (value as Record<string, unknown>)
    : {};
}
function pick<K extends string>(value: unknown, keys: readonly K[]) {
  const source = record(value);
  return Object.fromEntries(
    keys.map((key) => [key, source[key] ?? null]),
  ) as Fields<K>;
}
function list(value: unknown): unknown[] {
  return Array.isArray(value) ? (value as unknown[]) : [];
}
function text(value: unknown): string | null {
  return typeof value === 'string' ? value : null;
}

export interface ArchiveUnlockResult {
  orderId: string;
  referenceCode: string;
  unlockedAt: string;
  order: Fields<(typeof ORDER_FIELDS)[number]> | null;
  stops: Fields<(typeof STOP_FIELDS)[number]>[];
  statusHistory: Fields<(typeof HISTORY_FIELDS)[number]>[];
  proofOfDelivery: Proof | null;
  proofOfPickup: Proof | null;
  archivedAt: {
    order: string | null;
    proofOfDelivery: string | null;
    proofOfPickup: string | null;
  };
}

export interface ArchiveUnlockView {
  id: string;
  adminId: string;
  adminName: string;
  reason: string;
  outcome: 'opened' | 'failed';
  createdAt: string;
}

/**
 * Opens the encrypted archive that retention leaves behind when it removes
 * the personal text from an old booking.
 *
 * Every attempt that reaches the ciphertext is recorded: `opened` when it
 * decrypts, `failed` when it does not. A booking with no archive (404) or a
 * server without a key (503) never touches the ciphertext, so nothing is
 * recorded for those. No notification is sent; the record is the audit.
 */
@Injectable()
export class ArchiveService {
  private readonly logger = new Logger(ArchiveService.name);

  constructor(
    private readonly cipher: ArchiveCipher,
    private readonly archives: EncryptedArchiveRepository,
    private readonly unlocks: ArchiveUnlockRepository,
    private readonly orders: OrderRepository,
    private readonly profiles: ProfileRepository,
  ) {}

  async unlock(
    admin: Profile,
    orderId: string,
    reason: string,
  ): Promise<ArchiveUnlockResult> {
    const current = await this.requireActiveAdmin(admin);
    const order = await this.orders.getById(orderId);
    const entries = order ? await this.archives.listForOrder(orderId) : [];
    if (!order || entries.length === 0) {
      throw new NotFoundException(ARCHIVE_NOT_FOUND_MESSAGE);
    }

    const opened = new Map<ArchiveSubjectType, unknown>();
    for (const entry of entries) {
      try {
        opened.set(
          entry.subjectType,
          this.cipher.open(entry.subjectType, entry.subjectId, entry, orderId),
        );
      } catch (error) {
        if (error instanceof ArchiveKeyMissingError) {
          throw new ServiceUnavailableException(
            exposedServerError(ARCHIVE_KEY_MISSING_MESSAGE),
          );
        }
        // Order, subject and key id only: the payload and the key stay out
        // of the logs whatever went wrong.
        this.logger.error(
          `Archive entry could not be decrypted: order ${orderId}, ` +
            `${entry.subjectType} ${entry.subjectId}, ` +
            `key ${JSON.stringify(entry.keyId.slice(0, 64))}` +
            (error instanceof ArchiveDecryptError ? '' : ' (unexpected error)'),
        );
        await this.unlocks.create({
          orderId,
          adminId: current.id,
          reason,
          outcome: 'failed',
        });
        throw new InternalServerErrorException(
          exposedServerError(ARCHIVE_DECRYPT_FAILED_MESSAGE),
        );
      }
    }

    const audit = await this.unlocks.create({
      orderId,
      adminId: current.id,
      reason,
      outcome: 'opened',
    });
    return {
      orderId,
      referenceCode: order.referenceCode,
      unlockedAt: audit.createdAt,
      ...this.build(opened),
      archivedAt: {
        order: createdAt(entries, 'order'),
        proofOfDelivery: createdAt(entries, 'proof_of_delivery'),
        proofOfPickup: createdAt(entries, 'proof_of_pickup'),
      },
    };
  }

  /**
   * The guard proves the role and, in postgres mode, that the account is
   * active. Approval and deletion are re-read here so a stale session can
   * never open personal data, or read the reasons other admins gave.
   */
  private async requireActiveAdmin(admin: Profile): Promise<Profile> {
    const current = await this.profiles.getById(admin.id);
    if (
      !current ||
      current.role !== 'admin' ||
      !current.isActive ||
      current.registrationStatus !== 'approved' ||
      current.deletedAt
    ) {
      throw new ForbiddenException(ARCHIVE_ADMIN_REQUIRED_MESSAGE);
    }
    return current;
  }

  async history(admin: Profile, orderId: string): Promise<ArchiveUnlockView[]> {
    await this.requireActiveAdmin(admin);
    const rows = await this.unlocks.listForOrder(orderId);
    const names = new Map<string, string>();
    for (const adminId of new Set(rows.map((row) => row.adminId))) {
      const profile = await this.profiles.getById(adminId);
      names.set(adminId, profile?.fullName ?? 'Unknown admin');
    }
    return rows.map((row) => ({
      id: row.id,
      adminId: row.adminId,
      adminName: names.get(row.adminId)!,
      reason: row.reason,
      outcome: row.outcome,
      createdAt: row.createdAt,
    }));
  }

  private build(opened: Map<ArchiveSubjectType, unknown>) {
    const hasOrder = opened.has('order');
    const orderEntry = record(opened.get('order'));
    // Evidence entries carry what the evidence sweep cleared. When the order
    // sweep ran first (or the evidence entry has no remarks) the remarks live
    // in the order entry instead.
    const proof = (
      subject: 'proof_of_delivery' | 'proof_of_pickup',
      fallbackRemarks: unknown,
    ): Proof | null => {
      const remarks = text(fallbackRemarks);
      if (opened.has(subject)) {
        const entry = pick(opened.get(subject), PROOF_FIELDS);
        return { ...entry, remarks: entry.remarks ?? remarks };
      }
      return remarks === null
        ? null
        : { remarks, latitude: null, longitude: null };
    };
    return {
      order: hasOrder ? pick(orderEntry.order, ORDER_FIELDS) : null,
      stops: list(orderEntry.stops).map((stop) => pick(stop, STOP_FIELDS)),
      statusHistory: list(orderEntry.statusHistory).map((item) =>
        pick(item, HISTORY_FIELDS),
      ),
      proofOfDelivery: proof(
        'proof_of_delivery',
        orderEntry.proofOfDeliveryRemarks,
      ),
      proofOfPickup: proof('proof_of_pickup', orderEntry.proofOfPickupRemarks),
    };
  }
}

function createdAt(
  entries: EncryptedArchive[],
  subject: ArchiveSubjectType,
): string | null {
  return (
    entries.find((entry) => entry.subjectType === subject)?.createdAt ?? null
  );
}
