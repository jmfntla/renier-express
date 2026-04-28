import { Injectable, Logger } from '@nestjs/common';
import { NotificationRepository } from '../../repositories/notification.repository';
import { NotificationRecord } from '../../store/types';

@Injectable()
export class NotificationService {
  private readonly logger = new Logger(NotificationService.name);

  constructor(private readonly repository: NotificationRepository) {}

  notify(
    recipientId: string,
    title: string,
    body: string,
    data?: Record<string, unknown>,
    isPersistentAlert = false,
  ): void {
    void this.repository
      .create({ recipientId, title, body, data, isPersistentAlert })
      .catch((error: unknown) => {
        this.logger.error(
          `Failed to persist notification for ${recipientId}: ${
            error instanceof Error ? error.message : String(error)
          }`,
        );
      });
  }

  listForProfile(profileId: string): Promise<NotificationRecord[]> {
    return this.repository.listForRecipient(profileId);
  }

  markRead(notificationId: string): Promise<NotificationRecord | undefined> {
    return this.repository.markRead(notificationId);
  }
}
