import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

/**
 * Public APK distribution.
 *
 * The APK itself is NOT stored here. Railway's container filesystem is
 * ephemeral — anything written to it is gone on the next deploy or restart, and
 * the release workflow has no way to write into a running container regardless.
 * So the GitHub Release asset stays the single source of truth and this service
 * only resolves a short-lived, unauthenticated download URL for it.
 *
 * That is what makes the repo's privacy a non-issue for testers: the backend
 * holds the token, the tester holds nothing.
 */

export interface ResolvedApk {
  /** Short-lived, pre-signed URL. Do not cache or log this. */
  downloadUrl: string;
  tag: string;
  fileName: string;
  sizeBytes: number;
  publishedAt: string;
}

interface GithubAsset {
  id: number;
  name: string;
  size: number;
  url: string;
}

interface GithubRelease {
  tag_name: string;
  draft: boolean;
  published_at: string;
  assets: GithubAsset[];
}

/** Metadata is cheap to re-fetch but pointless to re-fetch per click. */
const METADATA_TTL_MS = 5 * 60 * 1000;

@Injectable()
export class DownloadService {
  private readonly logger = new Logger(DownloadService.name);
  private cached?: { at: number; release: GithubRelease; asset: GithubAsset };

  constructor(private readonly config: ConfigService) {}

  isConfigured(): boolean {
    return Boolean(this.token());
  }

  private token(): string {
    return (this.config.get<string>('GITHUB_RELEASE_TOKEN') ?? '').trim();
  }

  private repo(): string {
    return (
      this.config.get<string>('GITHUB_RELEASE_REPO') ?? 'jmfntla/renier-express'
    ).trim();
  }

  /** Tag prefix the mobile release workflow uses. */
  private tagPrefix(): string {
    return (
      this.config.get<string>('GITHUB_RELEASE_TAG_PREFIX') ?? 'mobile-v'
    ).trim();
  }

  private headers(): Record<string, string> {
    return {
      Authorization: `Bearer ${this.token()}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      // GitHub rejects API requests without one.
      'User-Agent': 'renier-express-backend',
    };
  }

  /** Numeric version segments of a tag, e.g. `mobile-v1.0.10` -> [1, 0, 10]. */
  private versionKey(tagName: string): number[] {
    const raw = tagName.slice(this.tagPrefix().length);
    // Read only the leading numeric run, so a suffix like `-rc1` cannot poison
    // the comparison with NaN. Such a tag then sorts with its own release and
    // the publish timestamp breaks the tie.
    const core = /^\d+(?:\.\d+)*/.exec(raw)?.[0];
    return core ? core.split('.').map(Number) : [];
  }

  /** Comparator putting the newest release first. */
  private byNewestFirst(a: GithubRelease, b: GithubRelease): number {
    const left = this.versionKey(a.tag_name);
    const right = this.versionKey(b.tag_name);
    for (let i = 0; i < Math.max(left.length, right.length); i += 1) {
      const diff = (right[i] ?? 0) - (left[i] ?? 0);
      if (diff !== 0) {
        return diff;
      }
    }
    // Equal, or neither tag carried a version: fall back to when each was
    // published. NaN from an unparseable timestamp would make the sort
    // incoherent, so it degrades to "leave these two alone" instead.
    return Date.parse(b.published_at) - Date.parse(a.published_at) || 0;
  }

  /**
   * Newest non-draft release whose tag matches the mobile prefix.
   *
   * Deliberately not `/releases/latest`: that endpoint ignores prereleases and
   * is blind to tag prefixes, so a backend or docs tag would shadow the APK.
   *
   * The version comparison is ours and not the listing's order. GitHub does
   * not document `/releases` as newest-first, and it is not: with 1.0.10
   * published 31 minutes after 1.0.9, the list came back 1.0.9, 1.0.10, 1.0.8,
   * and taking the first match served testers 1.0.9 for a release that had
   * already shipped. Every release up to 1.0.9 happened to come back first, so
   * reading the order held by luck until the patch number reached two digits -
   * which is also why a string comparison is not the fix here.
   */
  private async findRelease(): Promise<{
    release: GithubRelease;
    asset: GithubAsset;
  }> {
    const fresh = this.cached && Date.now() - this.cached.at < METADATA_TTL_MS;
    if (fresh && this.cached) {
      return { release: this.cached.release, asset: this.cached.asset };
    }

    const response = await fetch(
      `https://api.github.com/repos/${this.repo()}/releases?per_page=30`,
      { headers: this.headers() },
    );
    if (!response.ok) {
      this.logger.error(
        `GitHub releases lookup failed: ${response.status} ${response.statusText}`,
      );
      throw new ServiceUnavailableException(
        'Could not reach the release store. Try again in a moment.',
      );
    }

    const releases = (await response.json()) as GithubRelease[];
    const prefix = this.tagPrefix();
    const candidates = releases
      .filter(
        (release) => !release.draft && release.tag_name.startsWith(prefix),
      )
      .map((release) => ({
        release,
        asset: release.assets.find((candidate) =>
          candidate.name.toLowerCase().endsWith('.apk'),
        ),
      }))
      // A release whose APK never uploaded is not a candidate, so it cannot
      // win the sort and strand the previous build behind it.
      .filter(
        (candidate): candidate is { release: GithubRelease; asset: GithubAsset } =>
          Boolean(candidate.asset),
      )
      .sort((a, b) => this.byNewestFirst(a.release, b.release));

    const newest = candidates[0];
    if (!newest) {
      throw new ServiceUnavailableException(
        'No Android build has been published yet.',
      );
    }

    this.cached = {
      at: Date.now(),
      release: newest.release,
      asset: newest.asset,
    };
    return { release: newest.release, asset: newest.asset };
  }

  /**
   * Resolve a URL the tester's browser can fetch with no credentials.
   *
   * Asking for the asset with `Accept: application/octet-stream` makes GitHub
   * answer 302 with a pre-signed object URL. We hand that back rather than
   * streaming the bytes: proxying a ~50MB APK through the container would tie
   * up a Node worker per download and risk the platform's response timeout.
   *
   * `redirect: 'manual'` matters. Following it here would re-send the
   * Authorization header to the object host, which rejects a request carrying
   * both its signature and a bearer token.
   */
  async resolveLatestApk(): Promise<ResolvedApk> {
    const { release, asset } = await this.findRelease();

    const response = await fetch(asset.url, {
      headers: { ...this.headers(), Accept: 'application/octet-stream' },
      redirect: 'manual',
    });

    const downloadUrl = response.headers.get('location');
    if (!downloadUrl) {
      // A cached asset id can go stale if a release is deleted or re-cut.
      this.cached = undefined;
      this.logger.error(
        `Asset ${asset.id} returned ${response.status} with no redirect.`,
      );
      throw new ServiceUnavailableException(
        'The published build could not be resolved. Try again in a moment.',
      );
    }

    return {
      downloadUrl,
      tag: release.tag_name,
      fileName: asset.name,
      sizeBytes: asset.size,
      publishedAt: release.published_at,
    };
  }
}
