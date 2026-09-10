export interface MailMessage {
  to: string;
  toName?: string;
  subject: string;
  /** Plain text body. Always populated — some clients never render the HTML. */
  text: string;
  html: string;
}

/**
 * How a message actually leaves the process.
 *
 * Deliberately the same shape as the repository abstractions: the vendor is a
 * `MAIL_TRANSPORT` config value, not a code change, and the test suite runs
 * against an implementation that never opens a socket.
 */
export abstract class MailTransport {
  abstract send(message: MailMessage): Promise<void>;
}
