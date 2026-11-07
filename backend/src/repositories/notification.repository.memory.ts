import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { NotificationRecord } from '../store/types';
import {
  CreateNotificationInput,
  ListNotificationsOptions,
  NotificationRepository,
} from './notification.repository';

@Injectable()
export class InMemoryNotificationRepository extends NotificationRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateNotificationInput): Promise<NotificationRecord> {
    return Promise.resolve(
      this.store.addNotification(withRequestTestRunId(input)),
    );
  }

  listForRecipient(
    profileId: string,
    options?: ListNotificationsOptions,
  ): Promise<NotificationRecord[]> {
    return Promise.resolve(this.store.listNotifications(profileId, options));
  }

  markRead(
    id: string,
    recipientId: string,
  ): Promise<NotificationRecord | undefined> {
    return Promise.resolve(this.store.markNotificationRead(id, recipientId));
  }

  markAllRead(profileId: string): Promise<number> {
    return Promise.resolve(this.store.markAllNotificationsRead(profileId));
  }

  deleteForRecipient(profileId: string, id: string): Promise<boolean> {
    return Promise.resolve(this.store.deleteNotification(profileId, id));
  }

  deleteAll(profileId: string): Promise<number> {
    return Promise.resolve(this.store.deleteAllNotifications(profileId));
  }

  countExpired(cutoff: string): Promise<number> {
    return Promise.resolve(this.store.retentionNotification(cutoff));
  }

  pruneExpired(cutoff: string, limit: number): Promise<number> {
    return Promise.resolve(this.store.retentionNotification(cutoff, limit));
  }
}
