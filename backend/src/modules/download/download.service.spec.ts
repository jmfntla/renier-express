import { ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DownloadService } from './download.service';

function configWith(values: Record<string, string>): ConfigService {
  return {
    get: (key: string) => values[key],
  } as unknown as ConfigService;
}

function release(
  tag: string,
  assets: unknown[],
  draft = false,
  publishedAt = '2026-09-01T00:00:00Z',
) {
  return { tag_name: tag, draft, published_at: publishedAt, assets };
}

function apkNamed(tag: string) {
  return { ...APK, name: `renier-express-${tag}.apk` };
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

  // The live regression: 1.0.10 published 31 minutes after 1.0.9, GitHub listed
  // it second, and the download page served 1.0.9 for a release that had
  // already shipped.
  it('picks the highest version, not whichever release GitHub listed first', async () => {
    fetchMock
      .mockResolvedValueOnce(
        listOk([
          release('mobile-v1.0.9', [apkNamed('mobile-v1.0.9')], false, '2026-10-04T00:40:36Z'),
          release('mobile-v1.0.10', [apkNamed('mobile-v1.0.10')], false, '2026-10-04T01:11:51Z'),
          release('mobile-v1.0.8', [apkNamed('mobile-v1.0.8')], false, '2026-10-03T18:09:18Z'),
        ]),
      )
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      tag: 'mobile-v1.0.10',
      fileName: 'renier-express-mobile-v1.0.10.apk',
    });
  });

  it('orders by version segment, so 1.0.10 beats 1.0.9 and 1.1.0 beats both', async () => {
    fetchMock
      .mockResolvedValueOnce(
        listOk([
          release('mobile-v1.0.9', [apkNamed('mobile-v1.0.9')]),
          release('mobile-v1.1.0', [apkNamed('mobile-v1.1.0')]),
          release('mobile-v1.0.10', [apkNamed('mobile-v1.0.10')]),
          release('mobile-v2.0.0', [apkNamed('mobile-v2.0.0')], true),
        ]),
      )
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      tag: 'mobile-v1.1.0',
    });
  });

  it('falls back to the publish date when two tags carry the same version', async () => {
    fetchMock
      .mockResolvedValueOnce(
        listOk([
          release('mobile-v1.0.10', [apkNamed('mobile-v1.0.10')], false, '2026-10-01T00:00:00Z'),
          release('mobile-v1.0.10-hotfix', [apkNamed('mobile-v1.0.10-hotfix')], false, '2026-10-02T00:00:00Z'),
        ]),
      )
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      tag: 'mobile-v1.0.10-hotfix',
    });
  });

  // A higher version with no uploaded asset must not shadow a lower one that
  // has a usable APK - otherwise a failed release run takes the page down.
  it('ignores a newer release whose APK never uploaded', async () => {
    fetchMock
      .mockResolvedValueOnce(
        listOk([
          release('mobile-v1.0.11', [{ ...APK, name: 'notes.txt' }]),
          release('mobile-v1.0.10', [apkNamed('mobile-v1.0.10')]),
        ]),
      )
      .mockResolvedValueOnce(redirectTo('https://objects.example/signed'));

    await expect(service.resolveLatestApk()).resolves.toMatchObject({
      tag: 'mobile-v1.0.10',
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
