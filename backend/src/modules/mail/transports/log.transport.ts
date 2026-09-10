import { Injectable, Logger } from '@nestjs/common';
import { MailMessage, MailTransport } from '../mail-transport';

/**
 * Writes mail to the log instead of sending it, and keeps what it "sent" in
 * memory.
 *
 * This is what local development and the test suite run on: no API key, no
 * network, and the e2e specs read the outbox to find the code a user would
 * have received. It is also the default, so a deployment that forgets to
 * configure a real transport fails visibly (nobody gets their mail) rather
 * than by silently dropping messages.
 */
@Injectable()
export class LogMailTransport extends MailTransport {
  private readonly logger = new Logger(LogMailTransport.name);

  /** Everything sent this process, oldest first. Test-facing. */
  readonly outbox: MailMessage[] = [];

  send(message: MailMessage): Promise<void> {
    this.outbox.push(message);
    this.logger.log(
      `[mail:log] to=${message.to} subject="${message.subject}"\n${message.text}`,
    );
    return Promise.resolve();
  }

  /** The most recent message sent to an address, if any. */
  lastTo(email: string): MailMessage | undefined {
    const normalized = email.trim().toLowerCase();
    return [...this.outbox]
      .reverse()
      .find((message) => message.to.toLowerCase() === normalized);
  }

  clear(): void {
    this.outbox.length = 0;
  }
}
