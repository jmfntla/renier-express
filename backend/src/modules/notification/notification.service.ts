import { Injectable } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { NotificationRecord } from '../../store/types';

@Injectable()
export class NotificationService {
  constructor(private readonly store: AppStore) {}

  notify(
    recipientId: string,
    title: string,
    body: string,
    data?: Record<string, unknown>,
    isPersistentAlert = false,
  ): NotificationRecord {
    return this.store.addNotification({
      recipientId,
      title,
      body,
      data,
      isPersistentAlert,
    });
  }

  listForProfile(profileId: string): NotificationRecord[] {
    return this.store.listNotifications(profileId);
  }

  markRead(notificationId: string): NotificationRecord | undefined {
    return this.store.markNotificationRead(notificationId);
  }
}
