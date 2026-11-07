import { NotificationRecord } from '../store/types';

export type CreateNotificationInput = Omit<
  NotificationRecord,
  'id' | 'createdAt' | 'isRead'
>;

export interface ListNotificationsOptions {
  limit?: number;
  offset?: number;
}

export abstract class NotificationRepository {
  abstract create(input: CreateNotificationInput): Promise<NotificationRecord>;
  abstract listForRecipient(
    profileId: string,
    options?: ListNotificationsOptions,
  ): Promise<NotificationRecord[]>;
  abstract markRead(
    id: string,
    recipientId: string,
  ): Promise<NotificationRecord | undefined>;
  abstract markAllRead(profileId: string): Promise<number>;
  abstract deleteForRecipient(profileId: string, id: string): Promise<boolean>;
  abstract deleteAll(profileId: string): Promise<number>;

  abstract countExpired(cutoff: string): Promise<number>;
  abstract pruneExpired(cutoff: string, limit: number): Promise<number>;
}
