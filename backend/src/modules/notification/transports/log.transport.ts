import { Logger } from '@nestjs/common';
import { PushMessage, PushTransport } from '../push-transport';

/**
 * Writes pushes to the log instead of sending them, and keeps what it "sent"
 * in memory.
 *
 * The same idea as LogMailTransport: local development and the test suite get
 * a channel they can assert on without a Firebase project, a service-account
 * key or a handset. What it cannot tell you is whether a real device would
 * have shown the notification — only qa/device/push-check.mjs answers that.
 */
export class LogPushTransport extends PushTransport {
  readonly name = 'log' as const;

  /** Always deliverable: there is nothing to configure. */
  readonly disabledReason = null;
  readonly disabledDetail = null;

  private readonly logger = new Logger(LogPushTransport.name);

  /** Everything sent this process, oldest first. Test-facing. */
  readonly outbox: PushMessage[] = [];

  send(message: PushMessage): Promise<void> {
    this.outbox.push(message);
    this.logger.log(
      `[push:log] to=${message.platform}/${message.token.slice(0, 8)}... ` +
        `title="${message.title}" data=${JSON.stringify(message.data ?? {})}\n${message.body}`,
    );
    return Promise.resolve();
  }

  /** The most recent message sent to a device token, if any. */
  lastTo(token: string): PushMessage | undefined {
    return [...this.outbox].reverse().find((sent) => sent.token === token);
  }

  clear(): void {
    this.outbox.length = 0;
  }
}
