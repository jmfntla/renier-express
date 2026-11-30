import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { PushDisabledReason, PushTransport } from './push-transport';
import {
  createPushTransport,
  PushTransportName,
} from './push-transport.factory';

/** @deprecated Kept as the published name of {@link PushDisabledReason}. */
export type FcmDisabledReason = PushDisabledReason;

export interface FcmStatus {
  /** Which transport is in use: `fcm` really sends, `log` never does. */
  transport: PushTransportName;
  configured: boolean;
  disabledReason: FcmDisabledReason | null;
  /**
   * What specifically is wrong — which variables are unset, why the key will
   * not parse. Never contains the credential itself.
   */
  disabledDetail: string | null;
  activeDeviceTokens: number;
  attempted: number;
  succeeded: number;
  failed: number;
  /**
   * Tokens FCM reported as permanently undeliverable and this process
   * retired. Counted apart from `failed` so that the first real send against
   * months of accumulated tokens — where a large share are uninstalls — reads
   * as cleanup rather than as a broken push channel.
   */
  retired: number;
  skippedDisabled: number;
  lastAttemptAt: string | null;
  lastSuccessAt: string | null;
  lastError: string | null;
}

@Injectable()
export class FcmService {
  private readonly logger = new Logger(FcmService.name);

  /**
   * Public so a test or the e2e suite running on `PUSH_TRANSPORT=log` can read
   * the outbox. Nothing in `src/` should reach past it to send.
   */
  readonly transport: PushTransport;

  /**
   * Per-send outcomes, in memory. Deliberately not a table: the question these
   * answer — "has a push ever actually left this process?" — only needs to be
   * answerable about the running instance, and a restart resetting them is
   * honest rather than lossy.
   */
  private attempted = 0;
  private succeeded = 0;
  private failed = 0;
  private retired = 0;
  private skippedDisabled = 0;
  private lastAttemptAt: string | null = null;
  private lastSuccessAt: string | null = null;
  private lastError: string | null = null;

  constructor(
    private readonly deviceTokens: DeviceTokenRepository,
    config: ConfigService,
    private readonly unitOfWork: UnitOfWork,
  ) {
    this.transport = createPushTransport(config);
  }

  /**
   * Whether push can be delivered at all, plus what has happened on this
   * instance. Exists because a disabled transport is otherwise invisible:
   * every caller still gets its 2xx and every in-app notification still
   * appears, so nothing short of reading the server log says the phones are
   * getting nothing.
   *
   * `attempted` always equals
   * `succeeded + failed + retired + skippedDisabled`.
   */
  async getStatus(): Promise<FcmStatus> {
    return {
      transport: this.transport.name,
      configured: this.transport.disabledReason === null,
      disabledReason: this.transport.disabledReason,
      disabledDetail: this.transport.disabledDetail,
      activeDeviceTokens: await this.deviceTokens.countActive(),
      attempted: this.attempted,
      succeeded: this.succeeded,
      failed: this.failed,
      retired: this.retired,
      skippedDisabled: this.skippedDisabled,
      lastAttemptAt: this.lastAttemptAt,
      lastSuccessAt: this.lastSuccessAt,
      lastError: this.lastError,
    };
  }

  /**
   * Gives `token` to `profileId` and takes it from everyone else. A phone has
   * one FCM token whoever is signed in, so the account that registered it most
   * recently is the only one whose pushes it should show (SQA BUG-007).
   *
   * The lock serializes two accounts registering the same token at once,
   * which could otherwise each deactivate the other and both end up active.
   */
  async registerToken(
    profileId: string,
    token: string,
    platform: 'android' | 'ios' | 'web',
  ) {
    return this.unitOfWork.run(async () => {
      await this.unitOfWork.lock(`device-token:${token}`);
      await this.deviceTokens.deactivateForOtherProfiles(token, profileId);
      return this.deviceTokens.upsert({ profileId, token, platform });
    });
  }

  /**
   * Stops pushes to `token` for the signed-out profile only. Signing out has
   * to do this itself: nothing else tells the server the phone changed hands.
   */
  async releaseToken(profileId: string, token: string): Promise<void> {
    await this.deviceTokens.deactivateForProfile(profileId, token);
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
    // Names who the push is for, so the app can drop one that reaches a
    // phone someone else has since signed in on. Set last so a caller's data
    // can never claim a different recipient.
    const payload = this.stringifyData({
      ...data,
      recipientProfileId: profileId,
    });

    for (const deviceToken of tokens) {
      this.attempted += 1;
      this.lastAttemptAt = new Date().toISOString();

      const disabledReason = this.transport.disabledReason;
      if (disabledReason) {
        this.skippedDisabled += 1;
        this.lastError = `FCM disabled (${disabledReason})`;
        this.logger.log(
          `[FCM disabled] Push to ${deviceToken.platform}/${deviceToken.token.slice(0, 8)}...: ${title}`,
        );
        continue;
      }

      try {
        await this.transport.send({
          token: deviceToken.token,
          platform: deviceToken.platform,
          title,
          body,
          data: payload,
        });
        this.succeeded += 1;
        this.lastSuccessAt = new Date().toISOString();
      } catch (error) {
        if (FcmService.isDeadTokenError(error)) {
          // The app was uninstalled or the token rotated. Retire it so every
          // later push stops paying for a delivery that can never land. Not
          // recorded in `lastError`: an admin reading the status endpoint
          // needs that field to mean "something here needs looking at".
          this.retired += 1;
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

        this.failed += 1;
        this.lastError = String(error);
        this.logger.error(
          `FCM send failed for token ${deviceToken.id}: ${error}`,
        );
      }
    }
  }

  /**
   * Whether FCM has told us this token can never be delivered to again, as
   * opposed to a send that failed for a reason worth retrying.
   *
   * Deliberately narrow. Every code here is a verdict about one token, so the
   * worst a false positive costs is that one device re-registering on next
   * launch. `messaging/mismatched-credential` is excluded for that reason: it
   * means the server is holding the wrong project's credentials, and retiring
   * on it would empty the whole table over a mistake in one Railway variable.
   */
  private static isDeadTokenError(error: unknown): boolean {
    const { code, message } = FcmService.describeError(error);

    if (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    ) {
      return true;
    }

    // The HTTP v1 API — the one firebase-admin v13 talks — reports a
    // malformed token as INVALID_ARGUMENT, which is also what an unusable
    // message payload produces. Only the server's own message tells them
    // apart, so retire on it only when the message names the token.
    return (
      code === 'messaging/invalid-argument' &&
      /registration token/i.test(message)
    );
  }

  /**
   * firebase-admin reports the code either on the error itself or nested under
   * `errorInfo`, depending on the failure path.
   */
  private static describeError(error: unknown): {
    code: string | undefined;
    message: string;
  } {
    if (typeof error !== 'object' || error === null) {
      return { code: undefined, message: String(error) };
    }
    const candidate = error as {
      code?: unknown;
      message?: unknown;
      errorInfo?: { code?: unknown; message?: unknown };
    };
    const code =
      typeof candidate.code === 'string'
        ? candidate.code
        : typeof candidate.errorInfo?.code === 'string'
          ? candidate.errorInfo.code
          : undefined;
    const message =
      typeof candidate.message === 'string'
        ? candidate.message
        : typeof candidate.errorInfo?.message === 'string'
          ? candidate.errorInfo.message
          : '';

    return { code, message };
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
