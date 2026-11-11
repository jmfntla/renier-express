import { Injectable } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { AppStore } from '../store/app.store';
import {
  ArchiveUnlock,
  ArchiveUnlockRepository,
  CreateArchiveUnlockInput,
} from './archive-unlock.repository';

@Injectable()
export class InMemoryArchiveUnlockRepository extends ArchiveUnlockRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateArchiveUnlockInput): Promise<ArchiveUnlock> {
    const unlock: ArchiveUnlock = {
      ...input,
      id: randomUUID(),
      // Infrastructure time, like the Postgres column default.
      createdAt: new Date().toISOString(),
    };
    this.store.addArchiveUnlock(unlock);
    return Promise.resolve({ ...unlock });
  }

  listForOrder(orderId: string): Promise<ArchiveUnlock[]> {
    // Insertion order breaks createdAt ties, so a burst within one
    // millisecond still lists newest first.
    const rows = this.store
      .listArchiveUnlocks()
      .map((item, index) => ({ item, index }))
      .filter(({ item }) => item.orderId === orderId);
    rows.sort(
      (a, b) =>
        b.item.createdAt.localeCompare(a.item.createdAt) || b.index - a.index,
    );
    return Promise.resolve(rows.map(({ item }) => ({ ...item })));
  }
}
