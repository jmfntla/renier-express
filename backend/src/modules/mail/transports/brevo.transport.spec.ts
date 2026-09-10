import { BrevoMailTransport } from './brevo.transport';
import { MailMessage } from '../mail-transport';

/**
 * The Brevo request shape, pinned.
 *
 * This is the only code in the project that talks to a third party, and a
 * wrong field name here fails as "no mail ever arrives" — silently, because
 * `MailService` deliberately swallows send failures so a mail outage cannot
 * take down password reset. Nothing else would catch it.
 */
describe('BrevoMailTransport', () => {
  const message: MailMessage = {
    to: 'member@example.test',
    toName: 'Juan Dela Cruz',
    subject: 'Your Renier Express password reset code',
    text: 'Reset your password\n\n    048213\n',
    html: '<p>048213</p>',
  };

  function transport() {
    return new BrevoMailTransport({
      apiKey: 'test-key',
      fromEmail: 'no-reply@example.test',
      fromName: 'Renier Express',
    });
  }

  let fetchMock: jest.SpyInstance;

  afterEach(() => {
    fetchMock?.mockRestore();
  });

  function stubFetch(response: Partial<Response>) {
    fetchMock = jest
      .spyOn(globalThis, 'fetch')
      .mockResolvedValue(response as Response);
    return fetchMock;
  }

  it('posts the message in the shape the API documents', async () => {
    stubFetch({ ok: true, status: 201 });

    await transport().send(message);

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as [string, RequestInit];
    expect(url).toBe('https://api.brevo.com/v3/smtp/email');
    expect(init.method).toBe('POST');
    expect(init.headers).toMatchObject({
      'api-key': 'test-key',
      'content-type': 'application/json',
    });
    expect(JSON.parse(init.body as string)).toEqual({
      sender: { name: 'Renier Express', email: 'no-reply@example.test' },
      to: [{ email: 'member@example.test', name: 'Juan Dela Cruz' }],
      subject: 'Your Renier Express password reset code',
      htmlContent: '<p>048213</p>',
      textContent: 'Reset your password\n\n    048213\n',
    });
  });

  it('accepts 201, which is what a successful send actually returns', async () => {
    stubFetch({ ok: true, status: 201 });

    await expect(transport().send(message)).resolves.toBeUndefined();
  });

  it('falls back to the address when no name is given', async () => {
    stubFetch({ ok: true, status: 201 });

    await transport().send({ ...message, toName: undefined });

    const [, init] = fetchMock.mock.calls[0] as [string, RequestInit];
    const body = JSON.parse(init.body as string) as {
      to: { email: string; name: string }[];
    };
    expect(body.to[0].name).toBe('member@example.test');
  });

  it('throws on a rejection so the caller can fall back', async () => {
    // An unverified sender and a bad key both come back as 401, which is why
    // the body is logged rather than just the status.
    stubFetch({
      ok: false,
      status: 401,
      text: () => Promise.resolve('{"message":"Key not found"}'),
    });

    await expect(transport().send(message)).rejects.toThrow(/status 401/);
  });

  it('still throws when the error body cannot be read', async () => {
    stubFetch({
      ok: false,
      status: 500,
      text: () => Promise.reject(new Error('stream closed')),
    });

    await expect(transport().send(message)).rejects.toThrow(/status 500/);
  });
});
