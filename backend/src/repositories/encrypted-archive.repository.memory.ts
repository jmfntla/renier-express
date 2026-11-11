import { Injectable } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { AppStore } from '../store/app.store';
import {
  EncryptedArchive,
  EncryptedArchiveRepository,
  InsertEncryptedArchiveInput,
} from './encrypted-archive.repository';

@Injectable()
export class InMemoryEncryptedArchiveRepository extends EncryptedArchiveRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  insertIfAbsent(entry: InsertEncryptedArchiveInput): Promise<void> {
    const exists = this.store
      .listEncryptedArchives()
      .some(
        (item) =>
          item.subjectType === entry.subjectType &&
          item.subjectId === entry.subjectId,
      );
    if (!exists) {
      this.store.addEncryptedArchive({
        ...entry,
        nonce: Buffer.from(entry.nonce),
        ciphertext: Buffer.from(entry.ciphertext),
        authTag: Buffer.from(entry.authTag),
        id: randomUUID(),
        // Infrastructure time, like the Postgres column default.
        createdAt: new Date().toISOString(),
      });
    }
    return Promise.resolve();
  }

  listForOrder(orderId: string): Promise<EncryptedArchive[]> {
    return Promise.resolve(
      this.store
        .listEncryptedArchives()
        .filter((item) => item.orderId === orderId),
    );
  }

  existsForOrder(orderId: string): Promise<boolean> {
    return Promise.resolve(
      this.store
        .listEncryptedArchives()
        .some((item) => item.orderId === orderId),
    );
  }
}
