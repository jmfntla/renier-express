import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationCategory, Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { inMemoryNotificationRepositoryProvider } from '../../repositories/testing';
import { MailService } from '../mail/mail.service';
import { MailTransport } from '../mail/mail-transport';
import { LogMailTransport } from '../mail/transports/log.transport';
import { FcmService } from './fcm.service';
import { NotificationService } from './notification.service';

describe('NotificationService email channel', () => {
  let store: AppStore;
  let member: Profile;
  let service: NotificationService;
  let repository: NotificationRepository;
  let mailService: MailService;
  let transport: LogMailTransport;
  let config: ConfigService;
  const getById = jest.fn<Promise<Profile | undefined>, [string]>();
  const push = jest.fn().mockResolvedValue(undefined);
  const flush = () => new Promise<void>((resolve) => setImmediate(resolve));

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        AppStore,
        {
          provide: ConfigService,
          useValue: new ConfigService({ USE_IN_MEMORY_STORE: 'true' }),
        },
        inMemoryNotificationRepositoryProvider,
        { provide: ProfileRepository, useValue: { getById } },
        { provide: MailTransport, useClass: LogMailTransport },
        MailService,
        { provide: FcmService, useValue: { sendPush: push } },
        NotificationService,
      ],
    }).compile();
    store = moduleRef.get(AppStore);
    member = store.listProfiles().find((profile) => profile.role === 'member')!;
    member.emailVerifiedAt = '2026-10-29T00:00:00.000Z';
    getById
      .mockReset()
      .mockImplementation((id) => Promise.resolve(store.getProfile(id)));
    service = moduleRef.get(NotificationService);
    repository = moduleRef.get(NotificationRepository);
    mailService = moduleRef.get(MailService);
    transport = moduleRef.get<LogMailTransport>(MailTransport);
    config = moduleRef.get(ConfigService);
    jest.spyOn(config, 'get').mockImplementation(() => undefined);
    push.mockClear();
  });
  afterEach(() => jest.restoreAllMocks());

  function notify(
    category: NotificationCategory = 'booking',
    data?: Record<string, unknown>,
  ) {
    service.notify(
      member.id,
      'Booking ready',
      'Your order is ready.',
      data,
      false,
      category,
    );
  }

  it.each<NotificationCategory>([
    'booking',
    'delivery',
    'account',
    'marketing',
  ])('emails a confirmed current address opted into %s', async (category) => {
    member.pendingEmail = 'pending@example.test';
    store.setNotificationPreferences(member.id, {
      [category]: { email: true },
    });
    notify(category);
    await flush();
    expect(transport.outbox).toHaveLength(1);
    expect(transport.outbox[0]).toMatchObject({
      to: member.email,
      subject: 'Renier Express: Booking ready',
    });
    expect(transport.outbox[0].text).toBe(
      'Booking ready\n\nYour order is ready.\n\nYou can turn off these emails in your notification settings.',
    );
    expect(await repository.listForRecipient(member.id)).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ title: 'Booking ready' }),
      ]),
    );
    expect(push).toHaveBeenCalledTimes(category === 'marketing' ? 0 : 1);
  });

  it('emails a confirmed repository profile absent from AppStore', async () => {
    const profile: Profile = {
      ...member,
      id: '11111111-1111-4111-8111-111111111111',
      email: 'repository-only@example.test',
    };
    expect(store.getProfile(profile.id)).toBeUndefined();
    getById.mockImplementation(() => {
      expect(push).toHaveBeenCalledTimes(1);
      return Promise.resolve(profile);
    });
    store.setNotificationPreferences(profile.id, { booking: { email: true } });
    service.notify(
      profile.id,
      'Booking ready',
      'Your order is ready.',
      undefined,
      false,
      'booking',
    );
    await flush();
    expect(getById).toHaveBeenCalledWith(profile.id);
    expect(transport.outbox).toHaveLength(1);
    expect(transport.outbox[0].to).toBe(profile.email);
  });

  it('logs repository lookup failure without throwing or stopping in-app/push', async () => {
    const error = jest.spyOn(Logger.prototype, 'error').mockImplementation();
    getById.mockRejectedValue(new Error('profile lookup failed'));
    store.setNotificationPreferences(member.id, { booking: { email: true } });
    expect(() => notify()).not.toThrow();
    await flush();
    expect(getById).toHaveBeenCalledWith(member.id);
    expect(error).toHaveBeenCalledWith(
      expect.stringContaining('profile lookup failed'),
    );
    expect(transport.outbox).toHaveLength(0);
    expect(push).toHaveBeenCalledTimes(1);
    expect(await repository.listForRecipient(member.id)).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ title: 'Booking ready' }),
      ]),
    );
  });

  it('does not email by default', async () => {
    notify();
    await flush();
    expect(transport.outbox).toHaveLength(0);
    expect(push).toHaveBeenCalledTimes(1);
  });

  it.each([undefined, 'pending@example.test'])(
    'skips unconfirmed addresses with pendingEmail=%s',
    async (pendingEmail) => {
      member.emailVerifiedAt = undefined;
      member.pendingEmail = pendingEmail;
      const debug = jest.spyOn(Logger.prototype, 'debug').mockImplementation();
      store.setNotificationPreferences(member.id, { booking: { email: true } });
      notify();
      await flush();
      expect(transport.outbox).toHaveLength(0);
      expect(debug).toHaveBeenCalledWith(
        expect.stringContaining('unconfirmed'),
      );
    },
  );

  it('never emails an uncategorized notification', async () => {
    store.setNotificationPreferences(member.id, { booking: { email: true } });
    service.notify(member.id, 'Title', 'Body');
    await flush();
    expect(transport.outbox).toHaveLength(0);
    expect(push).toHaveBeenCalledTimes(1);
  });

  it('supports email as the only enabled channel', async () => {
    store.setNotificationPreferences(member.id, {
      booking: { email: true, inApp: false, push: false },
    });
    const create = jest.spyOn(repository, 'create');
    notify();
    await flush();
    expect(transport.outbox).toHaveLength(1);
    expect(create).not.toHaveBeenCalled();
    expect(push).not.toHaveBeenCalled();
  });

  it('does nothing when every channel is off', async () => {
    store.setNotificationPreferences(member.id, {
      booking: { email: false, inApp: false, push: false },
    });
    const create = jest.spyOn(repository, 'create');
    notify();
    await flush();
    expect(transport.outbox).toHaveLength(0);
    expect(create).not.toHaveBeenCalled();
    expect(push).not.toHaveBeenCalled();
  });

  it.each([
    [undefined, 'order/1', undefined],
    ['https://renierexpress.jmtf.dev/', undefined, undefined],
    [
      'https://renierexpress.jmtf.dev/',
      'order/1 ?&',
      'https://renierexpress.jmtf.dev/member/bookings/order%2F1%20%3F%26',
    ],
  ])(
    'includes an order link only with base=%s and id=%s',
    async (base, orderId, expected) => {
      jest.spyOn(config, 'get').mockReturnValue(base);
      store.setNotificationPreferences(member.id, { booking: { email: true } });
      notify('booking', { orderId });
      await flush();
      const message = transport.outbox[0];
      if (expected) {
        expect(message.text).toContain(`View order: ${expected}`);
        expect(message.html).toContain(`href="${expected}"`);
        expect(message.html).toContain('>View order</a>');
      } else {
        expect(message.text).not.toContain('View order');
        expect(message.html).not.toContain('<a ');
      }
    },
  );

  it('escapes title and body in HTML while preserving plain text', async () => {
    const title = '<script>"Hello" & \'world\'</script>';
    const body = '<img src=x> & "body"';
    store.setNotificationPreferences(member.id, { booking: { email: true } });
    service.notify(member.id, title, body, undefined, false, 'booking');
    await flush();
    const message = transport.outbox[0];
    expect(message.subject).toBe(`Renier Express: ${title}`);
    expect(message.text).toContain(title);
    expect(message.text).toContain(body);
    expect(message.html).toContain(
      '&lt;script&gt;&quot;Hello&quot; &amp; &#39;world&#39;&lt;/script&gt;',
    );
    expect(message.html).toContain('&lt;img src=x&gt; &amp; &quot;body&quot;');
    expect(message.html).not.toContain('<script>');
  });

  it('logs transport failure without throwing or stopping in-app/push', async () => {
    const error = jest.spyOn(Logger.prototype, 'error').mockImplementation();
    jest
      .spyOn(transport, 'send')
      .mockRejectedValue(new Error('transport down'));
    store.setNotificationPreferences(member.id, { booking: { email: true } });
    expect(() => notify()).not.toThrow();
    await flush();
    expect(error).toHaveBeenCalledWith(
      expect.stringContaining('transport down'),
    );
    expect(push).toHaveBeenCalledTimes(1);
    expect(await repository.listForRecipient(member.id)).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ title: 'Booking ready' }),
      ]),
    );
  });

  it('catches unexpected mail errors after in-app/push work completes', async () => {
    const error = jest.spyOn(Logger.prototype, 'error').mockImplementation();
    jest.spyOn(mailService, 'sendNotificationEmail').mockImplementation(() => {
      expect(push).toHaveBeenCalledTimes(1);
      throw new Error('unexpected mail failure');
    });
    store.setNotificationPreferences(member.id, { booking: { email: true } });
    notify();
    await flush();
    expect(error).toHaveBeenCalledWith(
      expect.stringContaining('unexpected mail failure'),
    );
  });
});
