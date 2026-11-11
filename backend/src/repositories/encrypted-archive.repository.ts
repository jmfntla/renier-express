import {
  ArchiveSubjectType,
  SealedEntry,
} from '../common/crypto/archive-cipher';

/** One sealed original, as stored in `encrypted_archives`. */
export interface EncryptedArchive extends SealedEntry {
  id: string;
  subjectType: ArchiveSubjectType;
  subjectId: string;
  orderId: string;
  createdAt: string;
}

export type InsertEncryptedArchiveInput = Omit<
  EncryptedArchive,
  'id' | 'createdAt'
>;

export abstract class EncryptedArchiveRepository {
  /**
   * Stores an entry unless one already exists for the same subject, so a
   * retried sweep keeps the first original instead of the blanked values.
   */
  abstract insertIfAbsent(entry: InsertEncryptedArchiveInput): Promise<void>;
  /** Every entry for the order (order entry and evidence entries), oldest first. */
  abstract listForOrder(orderId: string): Promise<EncryptedArchive[]>;
  abstract existsForOrder(orderId: string): Promise<boolean>;
}
