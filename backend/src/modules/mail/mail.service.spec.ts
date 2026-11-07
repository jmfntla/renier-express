import { ConfigService } from '@nestjs/config';
import { MailMessage, MailTransport } from './mail-transport';
import { MailService } from './mail.service';

const BASE_URL = 'https://api.example.test';
const LOGO =
  '<img src="https://api.example.test/download/img/logo.png" ' +
  'alt="Renier Express" width="32" height="44"';

function setup(appBaseUrl: string | undefined) {
  const sent: MailMessage[] = [];
  const transport: MailTransport = {
    send: (message: MailMessage) => {
      sent.push(message);
      return Promise.resolve();
    },
  };
  const config = {
    get: (key: string) => (key === 'APP_BASE_URL' ? appBaseUrl : undefined),
  } as unknown as ConfigService;
  return { sent, mail: new MailService(transport, config) };
}

/** One of each frame, plus the other two users of the code layout. */
async function sendEveryMail(mail: MailService) {
  await mail.sendPasswordResetCode('a@example.test', 'A', '123456', 15);
  await mail.sendEmailVerificationCode('a@example.test', 'A', '123456', 15);
  await mail.sendEmailChangeCode('a@example.test', 'A', '123456', 15);
  await mail.sendNotificationEmail('a@example.test', 'Picked up', 'On its way');
}

describe('MailService logo header', () => {
  it('html mail includes the logo', async () => {
    const { sent, mail } = setup(BASE_URL);

    await sendEveryMail(mail);

    expect(sent).toHaveLength(4);
    for (const message of sent) {
      expect(message.html).toContain(LOGO);
    }
  });

  it('drops a trailing slash from the base url', async () => {
    const { sent, mail } = setup(`${BASE_URL}/`);

    await sendEveryMail(mail);

    for (const message of sent) {
      expect(message.html).toContain(LOGO);
    }
  });

  it.each([undefined, '', '   '])(
    'no base url omits the image (%j)',
    async (baseUrl) => {
      const { sent, mail } = setup(baseUrl);

      await sendEveryMail(mail);

      expect(sent).toHaveLength(4);
      for (const message of sent) {
        expect(message.html).not.toContain('<img');
      }
    },
  );

  it('text part has no image', async () => {
    const withLogo = setup(BASE_URL);
    const withoutLogo = setup(undefined);

    await sendEveryMail(withLogo.mail);
    await sendEveryMail(withoutLogo.mail);

    expect(withLogo.sent.map((message) => message.text)).toEqual(
      withoutLogo.sent.map((message) => message.text),
    );
    for (const message of withLogo.sent) {
      expect(message.text).not.toContain('logo.png');
      expect(message.text).not.toContain('<img');
    }
  });
});

describe('Account deletion mail', () => {
  it('sends deletion confirmation with the exact subject, retained-record explanation and logo', async () => {
    const { sent, mail } = setup(BASE_URL);
    expect(
      await mail.sendAccountDeleted('old@example.test', 'Original Name'),
    ).toBe(true);
    expect(sent[0]).toMatchObject({
      to: 'old@example.test',
      toName: 'Original Name',
      subject: 'Your Renier Express account has been deleted',
    });
    expect(sent[0].text).toContain(
      'Booking records are kept as required by law.',
    );
    expect(sent[0].html).toContain(LOGO);
  });
  it('escapes the rejection reason in HTML while preserving the plain text', async () => {
    const { sent, mail } = setup(BASE_URL);
    await mail.sendDeletionRejected(
      'member@example.test',
      'Member',
      '<script> & reason',
    );
    expect(sent[0].text).toContain(
      'Your account deletion request was not approved: <script> & reason',
    );
    expect(sent[0].html).toContain('&lt;script&gt; &amp; reason');
    expect(sent[0].html).not.toContain('<script>');
  });
});
