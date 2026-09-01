import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';

@Injectable()
export class FcmService {
  private readonly logger = new Logger(FcmService.name);
  private readonly messaging?: Messaging;

  constructor(
    private readonly deviceTokens: DeviceTokenRepository,
    private readonly config: ConfigService,
  ) {
    this.messaging = this.createMessagingClient();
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
      try {
        if (!this.messaging) {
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
      } catch (error) {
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
      this.logger.log(
        'Firebase Admin credentials not configured; FCM disabled.',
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
      this.logger.warn(
        `Firebase Admin initialization failed; FCM disabled. ${String(error)}`,
      );
      return undefined;
    }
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
