import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import {
  PushDisabledReason,
  PushMessage,
  PushTransport,
} from '../push-transport';
import { privateKeyProblem } from './key-problem';

/**
 * Delivers through Firebase Cloud Messaging.
 *
 * Building the client is the whole of the configuration story: if the three
 * `FIREBASE_*` variables are not all present and real, `disabledReason` is set
 * and every send is skipped by the caller. See
 * docs/workflow/PUSH-NOTIFICATIONS.md.
 */
export class FcmPushTransport extends PushTransport {
  readonly name = 'fcm' as const;

  private readonly logger = new Logger(FcmPushTransport.name);
  private readonly messaging?: Messaging;
  private reason: PushDisabledReason | null = null;
  private detail: string | null = null;

  constructor(private readonly config: ConfigService) {
    super();
    this.messaging = this.createMessagingClient();
  }

  get disabledReason(): PushDisabledReason | null {
    return this.reason;
  }

  get disabledDetail(): string | null {
    return this.detail;
  }

  async send(message: PushMessage): Promise<void> {
    if (!this.messaging) {
      throw new Error(`FCM disabled (${this.reason ?? 'unknown'})`);
    }

    await this.messaging.send({
      token: message.token,
      notification: { title: message.title, body: message.body },
      data: message.data,
    });
  }

  private createMessagingClient(): Messaging | undefined {
    const projectId = this.config.get<string>('FIREBASE_PROJECT_ID');
    const clientEmail = this.config.get<string>('FIREBASE_CLIENT_EMAIL');
    const privateKey = this.config
      .get<string>('FIREBASE_PRIVATE_KEY')
      ?.replace(/\\n/g, '\n')
      .replace(/^"|"$/g, '');

    if (privateKey?.includes('...')) {
      // `...` is the elision in the .env.example placeholder key. Treating it
      // as "unset" is what keeps a developer copy of .env.example from
      // handing firebase-admin a key it would only reject at send time.
      this.reason = 'placeholder_private_key';
      this.reportDisabled(
        'FIREBASE_PRIVATE_KEY is still the .env.example placeholder',
      );
      return undefined;
    }

    // Name the ones that are actually missing. All three share one reason, so
    // without this an admin reading `missing_credentials` has to go and check
    // three variables to find out which one they forgot.
    const missing = [
      ['FIREBASE_PROJECT_ID', projectId],
      ['FIREBASE_CLIENT_EMAIL', clientEmail],
      ['FIREBASE_PRIVATE_KEY', privateKey],
    ]
      .filter(([, value]) => !value)
      .map(([name]) => name as string);

    if (missing.length > 0 || !privateKey) {
      this.reason = 'missing_credentials';
      this.detail = `unset: ${missing.join(', ')}`;
      this.reportDisabled(`${missing.join(', ')} must be set`);
      return undefined;
    }

    // firebase-admin's `cert()` checks only that the key is a non-empty
    // string; it never parses it, so a mangled PEM builds a client that
    // reports itself configured and then fails on every send when it tries to
    // sign a token. Parse it here, where the failure is still attributable.
    const keyProblem = privateKeyProblem(privateKey);
    if (keyProblem) {
      this.reason = 'malformed_private_key';
      this.detail = keyProblem;
      this.reportDisabled(`FIREBASE_PRIVATE_KEY ${keyProblem}`);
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
      this.reason = 'initialization_failed';
      this.detail = String(error);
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
}
