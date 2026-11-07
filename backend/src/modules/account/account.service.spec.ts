import { Test } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { plainToInstance } from 'class-transformer';
import { UpdateNotificationPreferencesDto } from './dto/update-notification-preferences.dto';
import { CURRENT_TERMS_VERSION } from '../../common/legal/terms';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import { NotificationPreferences, Profile } from '../../store/types';
import {
  inMemoryAuthCodeRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryUnitOfWorkProvider,
} from '../../repositories/testing';
import { AuthCodeService } from '../auth/auth-code.service';
import { MailService } from '../mail/mail.service';
import { MailTransport } from '../mail/mail-transport';
import { LogMailTransport } from '../mail/transports/log.transport';
import { UploadService } from '../upload/upload.service';
import { AccountService } from './account.service';

const logMailTransportProvider = {
  provide: MailTransport,
  useClass: LogMailTransport,
};

describe('AccountService — email verification and change', () => {
  let store: AppStore;
  let service: AccountService;
  let mail: LogMailTransport;
  let member: Profile;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryProfileRepositoryProvider,
        inMemoryUnitOfWorkProvider,
        inMemoryAuthCodeRepositoryProvider,
        logMailTransportProvider,
        MailService,
        AuthCodeService,
        UploadService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string) =>
              key === 'USE_IN_MEMORY_STORE' ? 'true' : undefined,
          },
        },
        AccountService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(AccountService);
    mail = moduleRef.get<LogMailTransport>(MailTransport);
    member = store.listProfiles().find((p) => p.role === 'member')!;
  });

  it('reports terms state, accepts idempotently and rejects an old version',
    async () => {
      expect(await service.getMe(member)).toMatchObject({
        currentTermsVersion: CURRENT_TERMS_VERSION,
        termsAcceptanceRequired: true,
      });
      await expect(service.acceptTerms(member, 'old')).rejects.toMatchObject({
        response: {
          code: 'terms_version_outdated',
          currentVersion: CURRENT_TERMS_VERSION,
          message: 'These terms have changed. Please review the latest version.',
        },
        status: 409,
      });
      const accepted = await service.acceptTerms(member, CURRENT_TERMS_VERSION);
      expect(accepted.termsAcceptedAt).toEqual(expect.any(String));
      expect(accepted.termsAcceptanceRequired).toBe(false);
      const retry = await service.acceptTerms(member, CURRENT_TERMS_VERSION);
      expect(retry.termsAcceptedAt).toBe(accepted.termsAcceptedAt);
    });

  /** Digits out of the mail the member would have opened. */
  function codeSentTo(email: string): string {
    return /\b(\d{6})\b/.exec(mail.lastTo(email)!.text)![1];
  }

  describe('notification preferences', () => {
    it('defaults email to false for every category', () => {
      const prefs = service.getNotificationPreferences(member);
      expect(Object.values(prefs).map((channels) => channels.email)).toEqual([
        false,
        false,
        false,
        false,
      ]);
    });

    it('hydrates legacy stored rows with email disabled', () => {
      const legacy = {
        booking: { inApp: false, push: true },
        delivery: { inApp: true, push: false },
        account: { inApp: true, push: true },
        marketing: { inApp: false, push: false },
      };
      store.hydrateNotificationPreferences({
        [member.id]: legacy as NotificationPreferences,
      });
      const prefs = service.getNotificationPreferences(member);
      for (const category of Object.keys(legacy) as (keyof typeof legacy)[]) {
        expect(prefs[category]).toEqual({ ...legacy[category], email: false });
      }
    });

    it('patches only email and writes the full preferences through', () => {
      const persist = jest.fn();
      store.setNotificationPreferencesPersistenceDelegate(persist);
      const before = service.getNotificationPreferences(member);
      const dto = plainToInstance(UpdateNotificationPreferencesDto, {
        booking: { email: true },
      });
      const after = service.updateNotificationPreferences(member, dto);
      expect(after).toEqual({
        ...before,
        booking: { ...before.booking, email: true },
      });
      expect(persist).toHaveBeenCalledWith(member.id, after);
      service.updateNotificationPreferences(member, {
        booking: { push: false },
      });
      expect(service.getNotificationPreferences(member).booking).toEqual({
        ...before.booking,
        email: true,
        push: false,
      });
    });
  });

  describe('verifyEmail', () => {
    it('confirms the address with the mailed code', async () => {
      await service.resendVerification(member);
      const code = codeSentTo(member.email);

      const result = await service.verifyEmail(member, { code });

      expect(result.emailVerifiedAt).toBeTruthy();
      expect(store.getProfile(member.id)!.emailVerifiedAt).toBeTruthy();
    });

    it('rejects a wrong code', async () => {
      await service.resendVerification(member);
      const code = codeSentTo(member.email);
      const wrong = code === '000000' ? '111111' : '000000';

      await expect(
        service.verifyEmail(member, { code: wrong }),
      ).rejects.toThrow(/incorrect or has expired/i);
      expect(store.getProfile(member.id)!.emailVerifiedAt).toBeFalsy();
    });

    it('holds the resend cooldown', async () => {
      await service.resendVerification(member);

      await expect(service.resendVerification(member)).rejects.toThrow(
        /wait \d+ more second/i,
      );
    });
  });

  describe('changeEmail', () => {
    const currentPassword = 'member123';

    it('parks the new address instead of writing it through', async () => {
      const result = await service.changeEmail(member, {
        newEmail: 'New.Address@example.com',
        currentPassword,
      });

      expect(result.pendingEmail).toBe('new.address@example.com');
      const stored = store.getProfile(member.id)!;
      // The live address is untouched until the code comes back. That is the
      // whole point: a typo here used to orphan the account.
      expect(stored.email).toBe(member.email);
      expect(stored.pendingEmail).toBe('new.address@example.com');
    });

    it('sends the code to the new address, not the old one', async () => {
      await service.changeEmail(member, {
        newEmail: 'new.address@example.com',
        currentPassword,
      });

      expect(mail.lastTo('new.address@example.com')).toBeDefined();
      expect(mail.lastTo(member.email)).toBeUndefined();
    });

    it('needs the current password', async () => {
      await expect(
        service.changeEmail(member, {
          newEmail: 'new.address@example.com',
          currentPassword: 'not-the-password',
        }),
      ).rejects.toThrow(/current password is incorrect/i);
    });

    it('refuses an address another account already holds', async () => {
      const other = store.listProfiles().find((p) => p.id !== member.id)!;

      await expect(
        service.changeEmail(member, {
          newEmail: other.email,
          currentPassword,
        }),
      ).rejects.toThrow(/already registered/i);
    });

    it('moves the address and marks it verified on confirm', async () => {
      await service.changeEmail(member, {
        newEmail: 'new.address@example.com',
        currentPassword,
      });
      const code = codeSentTo('new.address@example.com');

      const result = await service.confirmEmailChange(member, { code });

      expect(result.email).toBe('new.address@example.com');
      const stored = store.getProfile(member.id)!;
      expect(stored.email).toBe('new.address@example.com');
      expect(stored.pendingEmail).toBeUndefined();
      expect(stored.emailVerifiedAt).toBeTruthy();
    });

    it('refuses a confirm with nothing pending', async () => {
      await expect(
        service.confirmEmailChange(member, { code: '000000' }),
      ).rejects.toThrow(/no email change waiting/i);
    });

    it('drops the pending address on cancel', async () => {
      await service.changeEmail(member, {
        newEmail: 'new.address@example.com',
        currentPassword,
      });

      await service.cancelEmailChange(member);

      expect(store.getProfile(member.id)!.pendingEmail).toBeUndefined();
      const code = codeSentTo('new.address@example.com');
      await expect(
        service.confirmEmailChange(member, { code }),
      ).rejects.toThrow(/no email change waiting/i);
    });
  });
});
