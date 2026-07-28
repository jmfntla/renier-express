import { NotificationRecord } from '../store/types';

export type CreateNotificationInput = Omit<
  NotificationRecord,
  'id' | 'createdAt' | 'isRead'
>;

export abstract class NotificationRepository {
  abstract create(input: CreateNotificationInput): Promise<NotificationRecord>;
  abstract listForRecipient(profileId: string): Promise<NotificationRecord[]>;
  /**
   * Marks a notification read only when it belongs to `recipientId`. Returns
   * undefined when the notification does not exist or is owned by someone else,
   * so callers cannot mark other users' notifications (IDOR).
   */
  abstract markRead(
    id: string,
    recipientId: string,
  ): Promise<NotificationRecord | undefined>;
  abstract markAllRead(profileId: string): Promise<number>;
}
