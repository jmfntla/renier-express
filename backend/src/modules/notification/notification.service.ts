import {
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import {
  ListNotificationsOptions,
  NotificationRepository,
} from '../../repositories/notification.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { AppStore } from '../../store/app.store';
import { NotificationCategory, NotificationRecord } from '../../store/types';
import { MailService } from '../mail/mail.service';
import { FcmService } from './fcm.service';

@Injectable()
export class NotificationService {
  private readonly logger = new Logger(NotificationService.name);

  constructor(
    private readonly repository: NotificationRepository,
    private readonly store: AppStore,
    private readonly mailService: MailService,
    private readonly profiles: ProfileRepository,
    @Optional() private readonly fcmService?: FcmService,
  ) {}

  /**
   * Dispatch a notification, respecting the recipient's per-category channel
   * preferences (X5). When `category` is omitted the notification is always
   * delivered in-app and by push (preserves existing behaviour for untagged
   * call sites). Email always requires an explicit category opt-in.
   */
  notify(
    recipientId: string,
    title: string,
    body: string,
    data?: Record<string, unknown>,
    isPersistentAlert = false,
    category?: NotificationCategory,
  ): void {
    const prefs = category
      ? this.store.getNotificationPreferences(recipientId)[category]
      : undefined;
    const allowInApp = prefs ? prefs.inApp : true;
    const allowPush = prefs ? prefs.push : true;

    const allowEmail = prefs?.email === true;

    if (!allowInApp && !allowPush && !allowEmail) {
      return;
    }

    const persist = allowInApp
      ? this.repository.create({
          recipientId,
          title,
          body,
          data,
          isPersistentAlert,
        })
      : Promise.resolve(undefined);

    void persist
      .then(() => {
        return allowPush
          ? this.fcmService?.sendPush(recipientId, title, body, data)
          : undefined;
      })
      .catch((error: unknown) => {
        this.logger.error(
          `Failed to persist notification for ${recipientId}: ${
            error instanceof Error ? error.message : String(error)
          }`,
        );
      })
      .then(async () => {
        if (!allowEmail) {
          return;
        }
        const profile = await this.profiles.getById(recipientId);
        if (!profile?.emailVerifiedAt) {
          this.logger.debug(
            `Skipping notification email for unconfirmed profile ${recipientId}`,
          );
          return;
        }
        await this.mailService.sendNotificationEmail(
          profile.email,
          title,
          body,
          data,
        );
      })
      .catch((error: unknown) => {
        this.logger.error(
          `Failed to email notification for ${recipientId}: ${
            error instanceof Error ? error.message : String(error)
          }`,
        );
      });
  }

  listForProfile(
    profileId: string,
    options?: ListNotificationsOptions,
  ): Promise<NotificationRecord[]> {
    return this.repository.listForRecipient(profileId, options);
  }

  async markRead(
    notificationId: string,
    recipientId: string,
  ): Promise<NotificationRecord> {
    const updated = await this.repository.markRead(notificationId, recipientId);
    if (!updated) {
      // Not found, or owned by another user — do not distinguish the two.
      throw new NotFoundException('Notification not found');
    }
    return updated;
  }

  markAllRead(profileId: string): Promise<number> {
    return this.repository.markAllRead(profileId);
  }

  deleteNotification(
    profileId: string,
    notificationId: string,
  ): Promise<boolean> {
    return this.repository.deleteForRecipient(profileId, notificationId);
  }

  deleteAllForProfile(profileId: string): Promise<number> {
    return this.repository.deleteAll(profileId);
  }
}
