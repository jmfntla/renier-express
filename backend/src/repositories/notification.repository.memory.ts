import { Injectable } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { NotificationRecord } from '../store/types';
import {
  CreateNotificationInput,
  NotificationRepository,
} from './notification.repository';

@Injectable()
export class InMemoryNotificationRepository extends NotificationRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateNotificationInput): Promise<NotificationRecord> {
    return Promise.resolve(this.store.addNotification(input));
  }

  listForRecipient(profileId: string): Promise<NotificationRecord[]> {
    return Promise.resolve(this.store.listNotifications(profileId));
  }

  markRead(id: string): Promise<NotificationRecord | undefined> {
    return Promise.resolve(this.store.markNotificationRead(id));
  }
}
