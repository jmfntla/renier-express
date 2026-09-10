import { Global, Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { MailModule, resolveMailTransport } from './mail.module';
import { MailTransport } from './mail-transport';
import { BrevoMailTransport } from './transports/brevo.transport';
import { LogMailTransport } from './transports/log.transport';

function config(values: Record<string, string | undefined>): ConfigService {
  return {
    get: (key: string) => values[key],
  } as unknown as ConfigService;
}

/**
 * Builds the module the way Nest does at boot, so the factory really runs.
 *
 * ConfigService is handed over by a global stub because that is how the real
 * app supplies it — `ConfigModule.forRoot({ isGlobal: true })` in AppModule —
 * and MailModule therefore does not import it itself.
 */
function build(values: Record<string, string | undefined>) {
  @Global()
  @Module({
    providers: [{ provide: ConfigService, useValue: config(values) }],
    exports: [ConfigService],
  })
  class StubConfigModule {}

  return Test.createTestingModule({
    imports: [StubConfigModule, MailModule],
  }).compile();
}

describe('MailModule transport selection', () => {
  describe('resolveMailTransport', () => {
    it('defaults to log when unset', () => {
      expect(resolveMailTransport(config({}))).toBe('log');
    });

    it('rejects an unknown value instead of falling back', () => {
      // Same posture as resolvePersistenceMode: a typo in MAIL_TRANSPORT must
      // stop the boot, not quietly route every code into the log where nobody
      // is reading it.
      expect(() => resolveMailTransport(config({ MAIL_TRANSPORT: 'sendgrid' })))
        .toThrow(/MAIL_TRANSPORT must be one of/);
    });

    it('tolerates surrounding whitespace', () => {
      expect(resolveMailTransport(config({ MAIL_TRANSPORT: ' brevo ' }))).toBe(
        'brevo',
      );
    });
  });

  describe('the provider', () => {
    it('builds the log transport by default', async () => {
      const moduleRef = await build({});

      expect(moduleRef.get(MailTransport)).toBeInstanceOf(LogMailTransport);
    });

    it('builds the Brevo transport when configured', async () => {
      const moduleRef = await build({
        MAIL_TRANSPORT: 'brevo',
        BREVO_API_KEY: 'test-key',
        MAIL_FROM_EMAIL: 'no-reply@example.test',
      });

      expect(moduleRef.get(MailTransport)).toBeInstanceOf(BrevoMailTransport);
    });

    it('refuses to boot on brevo without an API key', async () => {
      await expect(
        build({
          MAIL_TRANSPORT: 'brevo',
          MAIL_FROM_EMAIL: 'no-reply@example.test',
        }),
      ).rejects.toThrow(/requires BREVO_API_KEY and MAIL_FROM_EMAIL/);
    });

    it('refuses to boot on brevo without a sender address', async () => {
      // Brevo rejects an unverified sender at send time with a 401 that reads
      // like a bad key, so catching a missing one at boot is worth the noise.
      await expect(
        build({ MAIL_TRANSPORT: 'brevo', BREVO_API_KEY: 'test-key' }),
      ).rejects.toThrow(/requires BREVO_API_KEY and MAIL_FROM_EMAIL/);
    });
  });
});
