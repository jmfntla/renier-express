import { Injectable, Logger } from '@nestjs/common';
import { MailMessage, MailTransport } from '../mail-transport';

const BREVO_ENDPOINT = 'https://api.brevo.com/v3/smtp/email';

export interface BrevoTransportOptions {
  apiKey: string;
  fromEmail: string;
  fromName: string;
}

/**
 * Brevo's transactional endpoint, over HTTPS rather than SMTP.
 *
 * The choice of HTTP matters operationally: container hosts commonly block or
 * throttle outbound 587/465, and a blocked SMTP port fails as a hang rather
 * than an error. It also means no dependency — `fetch` is built in.
 *
 * Brevo allows a verified single sender with no DNS records, which is why it
 * is the transport this deployment starts on. Moving to a domain-authenticated
 * sender later changes `MAIL_FROM_EMAIL` and nothing else.
 */
@Injectable()
export class BrevoMailTransport extends MailTransport {
  private readonly logger = new Logger(BrevoMailTransport.name);

  constructor(private readonly options: BrevoTransportOptions) {
    super();
  }

  async send(message: MailMessage): Promise<void> {
    const response = await fetch(BREVO_ENDPOINT, {
      method: 'POST',
      headers: {
        'api-key': this.options.apiKey,
        'content-type': 'application/json',
        accept: 'application/json',
      },
      body: JSON.stringify({
        sender: {
          name: this.options.fromName,
          email: this.options.fromEmail,
        },
        to: [{ email: message.to, name: message.toName ?? message.to }],
        subject: message.subject,
        htmlContent: message.html,
        textContent: message.text,
      }),
    });

    if (!response.ok) {
      // Brevo puts the useful part in the body (an unverified sender and a
      // bad key both come back as 401, distinguishable only by the message),
      // so it goes in the log rather than just the status code.
      const detail = await response.text().catch(() => '');
      this.logger.error(
        `Brevo rejected a message to ${message.to}: ${response.status} ${detail}`,
      );
      throw new Error(`Brevo send failed with status ${response.status}`);
    }
  }
}
