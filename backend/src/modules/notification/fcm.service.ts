import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';

/**
 * Why the messaging client could not be built. Reported verbatim by
 * `GET /admin/notifications/status`, so each value names the fix.
 */
export type FcmDisabledReason =
  | 'placeholder_private_key'
  | 'missing_credentials'
  | 'initialization_failed';

export interface FcmStatus {
  configured: boolean;
  disabledReason: FcmDisabledReason | null;
  activeDeviceTokens: number;
  attempted: number;
  succeeded: number;
  failed: number;
  skippedDisabled: number;
  lastAttemptAt: string | null;
  lastSuccessAt: string | null;
  lastError: string | null;
}

@Injectable()
export class FcmService {
  private readonly logger = new Logger(FcmService.name);
  private readonly messaging?: Messaging;
  private disabledReason: FcmDisabledReason | null = null;

  /**
   * Per-send outcomes, in memory. Deliberately not a table: the question these
   * answer — "has a push ever actually left this process?" — only needs to be
   * answerable about the running instance, and a restart resetting them is
   * honest rather than lossy.
   */
  private attempted = 0;
  private succeeded = 0;
  private failed = 0;
  private skippedDisabled = 0;
  private lastAttemptAt: string | null = null;
  private lastSuccessAt: string | null = null;
  private lastError: string | null = null;

  constructor(
    private readonly deviceTokens: DeviceTokenRepository,
    private readonly config: ConfigService,
  ) {
    this.messaging = this.createMessagingClient();
  }

  /**
   * Whether push can be delivered at all, plus what has happened on this
   * instance. Exists because a disabled FCM client is otherwise invisible:
   * every caller still gets its 2xx and every in-app notification still
   * appears, so nothing short of reading the server log says the phones are
   * getting nothing.
   */
  async getStatus(): Promise<FcmStatus> {
    return {
      configured: Boolean(this.messaging),
      disabledReason: this.disabledReason,
      activeDeviceTokens: await this.deviceTokens.countActive(),
      attempted: this.attempted,
      succeeded: this.succeeded,
      failed: this.failed,
      skippedDisabled: this.skippedDisabled,
      lastAttemptAt: this.lastAttemptAt,
      lastSuccessAt: this.lastSuccessAt,
      lastError: this.lastError,
    };
  }

  async registerToken(
    profileId: string,
    token: string,
    platform: 'android' | 'ios' | 'web',
  ) {
    return this.deviceTokens.upsert({ profileId, token, platform });
  }

  async sendPush(
    profileId: string,
    title: string,
    body: string,
    data?: Record<string, unknown>,
  ): Promise<void> {
    const tokens = await this.deviceTokens.listForProfile(profileId);
    if (tokens.length === 0) {
      return;
    }

    for (const deviceToken of tokens) {
      this.attempted += 1;
      this.lastAttemptAt = new Date().toISOString();

      try {
        if (!this.messaging) {
          this.skippedDisabled += 1;
          this.lastError = `FCM disabled (${this.disabledReason ?? 'unknown'})`;
          this.logger.log(
            `[FCM disabled] Push to ${deviceToken.platform}/${deviceToken.token.slice(0, 8)}...: ${title}`,
          );
          continue;
        }

        await this.messaging.send({
          token: deviceToken.token,
          notification: { title, body },
          data: this.stringifyData(data),
        });
        this.succeeded += 1;
        this.lastSuccessAt = new Date().toISOString();
      } catch (error) {
        this.failed += 1;
        this.lastError = String(error);

        if (FcmService.isDeadTokenError(error)) {
          // The app was uninstalled or the token rotated. Retire it so every
          // later push stops paying for a delivery that can never land.
          this.logger.log(
            `Retiring unreachable FCM token ${deviceToken.id} for ${profileId}`,
          );
          await this.deviceTokens
            .deactivate(deviceToken.token)
            .catch((deactivateError: unknown) => {
              this.logger.warn(
                `Could not deactivate token ${deviceToken.id}: ${String(deactivateError)}`,
              );
            });
          continue;
        }

        this.logger.error(
          `FCM send failed for token ${deviceToken.id}: ${error}`,
        );
      }
    }
  }

  /**
   * firebase-admin reports a permanently undeliverable token either on the
   * error itself or nested under `errorInfo`, depending on the failure path.
   */
  private static isDeadTokenError(error: unknown): boolean {
    if (typeof error !== 'object' || error === null) {
      return false;
    }
    const candidate = error as {
      code?: unknown;
      errorInfo?: { code?: unknown };
    };
    const code =
      typeof candidate.code === 'string'
        ? candidate.code
        : typeof candidate.errorInfo?.code === 'string'
          ? candidate.errorInfo.code
          : undefined;

    return (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    );
  }

  private createMessagingClient(): Messaging | undefined {
    const projectId = this.config.get<string>('FIREBASE_PROJECT_ID');
    const clientEmail = this.config.get<string>('FIREBASE_CLIENT_EMAIL');
    const privateKey = this.config
      .get<string>('FIREBASE_PRIVATE_KEY')
      ?.replace(/\\n/g, '\n')
      .replace(/^"|"$/g, '');

    if (
      !projectId ||
      !clientEmail ||
      !privateKey ||
      privateKey.includes('...')
    ) {
      // `...` is the elision in the .env.example placeholder key. Treating it
      // as "unset" is what keeps a developer copy of .env.example from
      // handing firebase-admin a key it would only reject at send time.
      this.disabledReason = privateKey?.includes('...')
        ? 'placeholder_private_key'
        : 'missing_credentials';
      this.reportDisabled(
        this.disabledReason === 'placeholder_private_key'
          ? 'FIREBASE_PRIVATE_KEY is still the .env.example placeholder'
          : 'FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL and FIREBASE_PRIVATE_KEY must all be set',
      );
      return undefined;
    }

    try {
      const app =
        getApps().find((candidate) => candidate.name === 'renier-express') ??
        initializeApp(
          {
            credential: cert({ projectId, clientEmail, privateKey }),
          },
          'renier-express',
        );

      return getMessaging(app);
    } catch (error) {
      this.disabledReason = 'initialization_failed';
      this.reportDisabled(
        `Firebase Admin rejected the credentials: ${String(error)}`,
      );
      return undefined;
    }
  }

  /**
   * Says the consequence, not just the condition. In production this is an
   * error: an environment serving real users with a dead push channel is a
   * misconfiguration, not a development convenience.
   */
  private reportDisabled(cause: string): void {
    const message = `FCM disabled: push notifications will not be delivered. ${cause}. See docs/workflow/PUSH-NOTIFICATIONS.md.`;

    if (process.env.NODE_ENV === 'production') {
      this.logger.error(message);
      return;
    }
    this.logger.warn(message);
  }

  private stringifyData(
    data?: Record<string, unknown>,
  ): Record<string, string> | undefined {
    if (!data) {
      return undefined;
    }

    return Object.fromEntries(
      Object.entries(data).map(([key, value]) => [
        key,
        typeof value === 'string' ? value : JSON.stringify(value),
      ]),
    );
  }
}
