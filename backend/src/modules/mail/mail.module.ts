import { Global, Module, Provider } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { MailService } from './mail.service';
import { MailTransport } from './mail-transport';
import { BrevoMailTransport } from './transports/brevo.transport';
import { LogMailTransport } from './transports/log.transport';

export type MailTransportName = 'brevo' | 'log';

const SUPPORTED: readonly MailTransportName[] = ['brevo', 'log'];

/**
 * Resolves MAIL_TRANSPORT the way resolvePersistenceMode handles
 * PERSISTENCE_MODE: an unknown value is a boot failure, not a silent fallback.
 * Unset means `log`, which is the right default for a checkout with no
 * credentials -- mail is visibly not sent rather than invisibly dropped.
 */
export function resolveMailTransport(config: ConfigService): MailTransportName {
  const raw = (config.get<string>('MAIL_TRANSPORT') ?? 'log').trim();
  if (!SUPPORTED.includes(raw as MailTransportName)) {
    throw new Error(
      `MAIL_TRANSPORT must be one of ${SUPPORTED.join(' | ')} (got "${raw}")`,
    );
  }
  return raw as MailTransportName;
}

const transportProvider: Provider = {
  provide: MailTransport,
  inject: [ConfigService],
  useFactory: (config: ConfigService): MailTransport => {
    if (resolveMailTransport(config) === 'log') {
      return new LogMailTransport();
    }

    const apiKey = config.get<string>('BREVO_API_KEY')?.trim();
    const fromEmail = config.get<string>('MAIL_FROM_EMAIL')?.trim();
    if (!apiKey || !fromEmail) {
      throw new Error(
        'MAIL_TRANSPORT=brevo requires BREVO_API_KEY and MAIL_FROM_EMAIL. ' +
          'MAIL_FROM_EMAIL must be an address verified as a sender in Brevo.',
      );
    }

    return new BrevoMailTransport({
      apiKey,
      fromEmail,
      fromName:
        config.get<string>('MAIL_FROM_NAME')?.trim() || 'Renier Express',
    });
  },
};

@Global()
@Module({
  providers: [transportProvider, MailService],
  exports: [MailService, MailTransport],
})
export class MailModule {}
