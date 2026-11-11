/** One admin attempt to open a booking's archive, as stored in `archive_unlocks`. */
export interface ArchiveUnlock {
  id: string;
  orderId: string;
  adminId: string;
  reason: string;
  outcome: 'opened' | 'failed';
  createdAt: string;
}

export type CreateArchiveUnlockInput = Omit<ArchiveUnlock, 'id' | 'createdAt'>;

export abstract class ArchiveUnlockRepository {
  abstract create(input: CreateArchiveUnlockInput): Promise<ArchiveUnlock>;
  /** Newest first. */
  abstract listForOrder(orderId: string): Promise<ArchiveUnlock[]>;
}
