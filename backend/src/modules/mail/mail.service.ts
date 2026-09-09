import { Injectable, Logger } from '@nestjs/common';
import { MailMessage, MailTransport } from './mail-transport';

const APP_NAME = 'Renier Express';

/**
 * Wraps a code in the same frame for all three flows, so the three mails read
 * as coming from one system. Inline styles only: every mail client worth
 * supporting strips a <style> block.
 */
function layout(heading: string, intro: string, code: string, outro: string) {
  const text = [
    `${heading}`,
    '',
    intro,
    '',
    `    ${code}`,
    '',
    outro,
    '',
    `-- ${APP_NAME}`,
  ].join('\n');

  const html = `
<div style="font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;color:#1a1a1a">
  <h1 style="font-size:20px;margin:0 0 16px">${heading}</h1>
  <p style="font-size:15px;line-height:1.5;margin:0 0 20px">${intro}</p>
  <p style="font-size:32px;letter-spacing:8px;font-weight:700;text-align:center;background:#f4f4f5;border-radius:12px;padding:16px;margin:0 0 20px">${code}</p>
  <p style="font-size:14px;line-height:1.5;color:#555;margin:0 0 24px">${outro}</p>
  <p style="font-size:13px;color:#888;margin:0">-- ${APP_NAME}</p>
</div>`.trim();

  return { text, html };
}

/**
 * Composes the account mails. Owns the wording; the transport owns delivery.
 *
 * Every method answers "did it go out?" rather than throwing, because the
 * callers all have something sensible to do when mail is down — password
 * reset falls back to alerting the admins, which is how the flow worked
 * before there was any mail at all.
 */
@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);

  constructor(private readonly transport: MailTransport) {}

  sendPasswordResetCode(
    to: string,
    name: string,
    code: string,
    ttlMinutes: number,
  ): Promise<boolean> {
    const { text, html } = layout(
      'Reset your password',
      `Enter this code in the ${APP_NAME} app to set a new password.`,
      code,
      `The code expires in ${ttlMinutes} minutes and can be used once. ` +
        'If you did not ask to reset your password, you can ignore this ' +
        'email -- nothing has changed on your account.',
    );
    return this.deliver({
      to,
      toName: name,
      subject: `Your ${APP_NAME} password reset code`,
      text,
      html,
    });
  }

  sendEmailVerificationCode(
    to: string,
    name: string,
    code: string,
    ttlMinutes: number,
  ): Promise<boolean> {
    const { text, html } = layout(
      'Confirm your email address',
      `Enter this code in the ${APP_NAME} app to confirm this is your email.`,
      code,
      `The code expires in ${ttlMinutes} minutes. Confirming your email is ` +
        'what lets you reset your own password later.',
    );
    return this.deliver({
      to,
      toName: name,
      subject: `Confirm your ${APP_NAME} email`,
      text,
      html,
    });
  }

  sendEmailChangeCode(
    to: string,
    name: string,
    code: string,
    ttlMinutes: number,
  ): Promise<boolean> {
    const { text, html } = layout(
      'Confirm your new email address',
      `Someone asked to move a ${APP_NAME} account to this address. Enter ` +
        'this code in the app to finish the change.',
      code,
      `The code expires in ${ttlMinutes} minutes. Until it is entered, the ` +
        'account keeps its current email address.',
    );
    return this.deliver({
      to,
      toName: name,
      subject: `Confirm your new ${APP_NAME} email`,
      text,
      html,
    });
  }

  private async deliver(message: MailMessage): Promise<boolean> {
    try {
      await this.transport.send(message);
      return true;
    } catch (error) {
      this.logger.error(
        `Could not send "${message.subject}" to ${message.to}: ${
          error instanceof Error ? error.message : String(error)
        }`,
      );
      return false;
    }
  }
}
