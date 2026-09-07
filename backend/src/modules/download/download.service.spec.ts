import { ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DownloadService } from './download.service';

function configWith(values: Record<string, string>): ConfigService {
  return {
    get: (key: string) => values[key],
  } as unknown as ConfigService;
}

function release(tag: string, assets: unknown[], draft = false) {
  return { tag_name: tag, draft, published_at: '2026-09-01T00:00:00Z', assets };
}

const APK = { id: 7, name: 'renier-express-mobile-v1.0.1.apk', size: 1024, url: 'https://api.github.com/assets/7' };

describe('DownloadService', () => {
  let service: DownloadService;
  let fetchMock: jest.Mock;

  beforeEach(() => {
    service = new DownloadService(
      configWith({ GITHUB_RELEASE_TOKEN: 'tok', GITHUB_RELEASE_REPO: 'o/r' }),
    );
    fetchMock = jest.fn();
    global.fetch = fetchMock as unknown as typeof fetch;
  });

  const listOk = (body: unknown[]) => ({
    ok: true,
    status: 200,
    json: () => Promise.resolve(body),
  });
  const redirectTo = (location: string | null) => ({
    status: 302,
    headers: { get: (h: string) => (h === 'location' ? location : null) },
  });

  it('reports whether a token is configured', () => {
    expect(service.isConfigured()).toBe(true);
    expect(
      new DownloadService(configWith({})).isConfigured(),
    ).toBe(false);
  });

  it('resolves the newest matching release and returns the signed URL', async () => {
    fetchMock
      .mockResolvedValueOnce(listOk([release('mobile-v1.0.1', [APK])]))
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    const apk = await service.resolveLatestApk();

    expect(apk).toMatchObject({
      downloadUrl: 'https://objects.example/signed',
      tag: 'mobile-v1.0.1',
      fileName: 'renier-express-mobile-v1.0.1.apk',
      sizeBytes: 1024,
    });
  });

  it('does not follow the asset redirect itself, so the bearer token is not resent', async () => {
    fetchMock
      .mockResolvedValueOnce(listOk([release('mobile-v1.0.1', [APK])]))
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await service.resolveLatestApk();

    expect(fetchMock.mock.calls[1][1]).toMatchObject({
      redirect: 'manual',
      headers: expect.objectContaining({ Accept: 'application/octet-stream' }),
    });
  });

  it('skips drafts, foreign tag prefixes, and releases with no APK', async () => {
    fetchMock
      .mockResolvedValueOnce(
        listOk([
          release('mobile-v9.9.9', [APK], true),
          release('backend-v2.0.0', [APK]),
          release('mobile-v1.0.2', [{ ...APK, name: 'notes.txt' }]),
          release('mobile-v1.0.1', [APK]),
        ]),
      )
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      tag: 'mobile-v1.0.1',
    });
  });

  it('caches release metadata across calls but re-mints the signed URL', async () => {
    fetchMock
      .mockResolvedValueOnce(listOk([release('mobile-v1.0.1', [APK])]))
      .mockResolvedValueOnce(redirectTo('https://objects.example/one'))
      .mockResolvedValueOnce(redirectTo('https://objects.example/two'));

    expect((await service.resolveLatestApk()).downloadUrl).toBe(
      'https://objects.example/one',
    );
    expect((await service.resolveLatestApk()).downloadUrl).toBe(
      'https://objects.example/two',
    );
    // One listing, two asset lookups.
    expect(fetchMock).toHaveBeenCalledTimes(3);
  });

  it('surfaces a 503 when GitHub rejects the listing', async () => {
    fetchMock.mockResolvedValueOnce({ ok: false, status: 401, statusText: 'Unauthorized' });
    await expect(service.resolveLatestApk()).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
  });

  it('surfaces a 503 when nothing is published yet', async () => {
    fetchMock.mockResolvedValueOnce(listOk([]));
    await expect(service.resolveLatestApk()).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
  });

  it('drops the cache when a cached asset stops resolving', async () => {
    fetchMock
      .mockResolvedValueOnce(listOk([release('mobile-v1.0.1', [APK])]))
      .mockResolvedValueOnce(redirectTo(null))
      .mockResolvedValueOnce(listOk([release('mobile-v1.0.1', [APK])]))
      .mockResolvedValueOnce(redirectTo('https://objects.example/fresh'));

    await expect(service.resolveLatestApk()).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      downloadUrl: 'https://objects.example/fresh',
    });
  });
});
