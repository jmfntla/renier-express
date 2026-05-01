import { NotificationRecord } from '../store/types';

export type CreateNotificationInput = Omit<
  NotificationRecord,
  'id' | 'createdAt' | 'isRead'
>;

export abstract class NotificationRepository {
  abstract create(input: CreateNotificationInput): Promise<NotificationRecord>;
  abstract listForRecipient(profileId: string): Promise<NotificationRecord[]>;
  abstract markRead(id: string): Promise<NotificationRecord | undefined>;
  abstract markAllRead(profileId: string): Promise<number>;
}
