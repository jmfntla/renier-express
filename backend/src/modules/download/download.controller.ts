import { Controller, Get, NotFoundException, Param, Res } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { ApiExcludeEndpoint, ApiOperation, ApiTags } from '@nestjs/swagger';
import { join } from 'path';
import type { Response } from 'express';
import { DownloadService } from './download.service';
import { ASSETS, escapeHtml, renderDownloadPage } from './download.page';

/**
 * Deliberately unauthenticated: testers have no account here, and the point of
 * the endpoint is that they need no GitHub account either. Guards are opt-in
 * per controller in this codebase, so simply not applying AuthGuard is enough —
 * but throttle it tighter than the global default, since this is the one route
 * strangers can reach. ThrottlerGuard is registered globally in AppModule; a
 * second @UseGuards(ThrottlerGuard) here would run it twice per request and
 * count every request as two hits, halving the limit below.
 *
 * The page pulls in the app icon and six screenshots, so the limit has to cover
 * a burst of image requests per visitor, not one request per visitor.
 */
@ApiTags('Downloads')
@Throttle({ default: { limit: 60, ttl: 60_000 } })
@Controller('download')
export class DownloadController {
  constructor(private readonly downloads: DownloadService) {}

  /**
   * The standalone install page. Steps rather than a bare file, because
   * every warning Android shows on the way in — Play Protect especially — looks
   * like malware detection if nobody told you it was coming.
   */
  @Get()
  @ApiExcludeEndpoint()
  async page(@Res() response: Response): Promise<void> {
    if (!this.downloads.isConfigured()) {
      response.type('html').send(
        renderDownloadPage({
          subtitle: 'Downloads are not configured on this server yet.',
          action: '<p class="unavailable">Download unavailable</p>',
          available: false,
        }),
      );
      return;
    }

    try {
      const apk = await this.downloads.resolveLatestApk();
      const sizeLabel = `${(apk.sizeBytes / (1024 * 1024)).toFixed(1)} MB`;
      const version = escapeHtml(apk.tag.replace(/^mobile-v/, ''));
      response.type('html').send(
        renderDownloadPage({
          subtitle: `Version ${version} &middot; ${sizeLabel}`,
          action: '<a class="cta" href="/download/android">Download</a>',
          available: true,
        }),
      );
    } catch {
      response.type('html').send(
        renderDownloadPage({
          subtitle: 'No Android build is available right now.',
          action: '<p class="unavailable">Download unavailable</p>',
          available: false,
        }),
      );
    }
  }

  /**
   * The app icon, logo and install screenshots, served from the module's own
   * `public` directory (nest-cli.json copies it into dist). Matched against an
   * explicit allowlist rather than sanitised: the set is fixed and small, so
   * there is no traversal to reason about.
   */
  @Get('img/:name')
  @ApiExcludeEndpoint()
  asset(@Param('name') name: string, @Res() response: Response): void {
    if (!(ASSETS as readonly string[]).includes(name)) {
      throw new NotFoundException();
    }
    // Immutable in practice — a new screenshot ships as a new deploy — but a
    // day is long enough to spare a tester re-fetching them while they read.
    response.setHeader('Cache-Control', 'public, max-age=86400');
    // Mail clients load the logo from another origin, and helmet's default of
    // same-origin would block it. Set here and not on helmet: only these
    // public images should be embeddable.
    response.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    // `root`, not one absolute path: without it Express treats any dot-folder
    // above the app as a dotfile and answers 404.
    response.sendFile(name, { root: join(__dirname, 'public') });
  }

  /**
   * 302 to a pre-signed GitHub URL rather than streaming the file, so the
   * container never carries the APK's bytes. The target expires in minutes,
   * hence `no-store` — a cached redirect would send testers to a dead URL.
   */
  @Get('android')
  @ApiOperation({ summary: 'Redirect to the latest Android APK (public)' })
  async android(@Res() response: Response): Promise<void> {
    const apk = await this.downloads.resolveLatestApk();
    response.setHeader('Cache-Control', 'no-store');
    response.redirect(302, apk.downloadUrl);
  }

  /** Lets the app (or a human) check what is published without downloading it. */
  @Get('android/latest.json')
  @ApiOperation({ summary: 'Metadata for the latest Android APK (public)' })
  async latest(@Res() response: Response): Promise<void> {
    const apk = await this.downloads.resolveLatestApk();
    response.setHeader('Cache-Control', 'no-store');
    response.json({
      tag: apk.tag,
      version: apk.tag.replace(/^mobile-v/, ''),
      fileName: apk.fileName,
      sizeBytes: apk.sizeBytes,
      publishedAt: apk.publishedAt,
    });
  }
}
