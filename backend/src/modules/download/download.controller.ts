import { Controller, Get, NotFoundException, Param, Res } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { ApiExcludeEndpoint, ApiOperation, ApiTags } from '@nestjs/swagger';
import { existsSync } from 'fs';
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
   * The link handed to testers. A walkthrough rather than a bare file, because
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
          action: '<p class="unavailable">GITHUB_RELEASE_TOKEN is not set.</p>',
        }),
      );
      return;
    }

    try {
      const apk = await this.downloads.resolveLatestApk();
      const sizeLabel = `${(apk.sizeBytes / (1024 * 1024)).toFixed(1)} MB`;
      response.type('html').send(
        renderDownloadPage({
          subtitle: `Version ${escapeHtml(apk.tag.replace(/^mobile-v/, ''))} · ${sizeLabel} · published ${escapeHtml(
            new Date(apk.publishedAt).toISOString().slice(0, 10),
          )}`,
          action:
            '<a class="cta" href="/download/android">Download the app</a>',
          sizeLabel,
        }),
      );
    } catch {
      response.type('html').send(
        renderDownloadPage({
          subtitle: 'No Android build is available right now.',
          action: '<p class="unavailable">Check back shortly.</p>',
        }),
      );
    }
  }

  /**
   * The app icon and walkthrough screenshots, served from the module's own
   * `public` directory (nest-cli.json copies it into dist). Matched against an
   * explicit allowlist rather than sanitised: the set is fixed and small, so
   * there is no traversal to reason about.
   */
  @Get('img/:name')
  @ApiExcludeEndpoint()
  asset(@Param('name') name: string, @Res() response: Response): void {
    // no-store first, upgraded only once the bytes are certain to be sent.
    // This was originally set the other way round, and a deploy where the
    // files were missing answered 500 while still carrying max-age=86400.
    // Every browser that loaded the page cached the error for a day, and no
    // redeploy could reach them: the browser had stopped asking. An error
    // must never be more cacheable than the success it replaces.
    response.setHeader('Cache-Control', 'no-store');

    if (!(ASSETS as readonly string[]).includes(name)) {
      throw new NotFoundException();
    }
    // A missing file is a 404, not a 500. sendFile's ENOENT surfaces as an
    // opaque server error, which is what made the original break hard to read.
    const file = join(__dirname, 'public', name);
    if (!existsSync(file)) {
      throw new NotFoundException();
    }

    // Immutable in practice: the URLs carry ASSET_REVISION, so a changed
    // screenshot arrives as a new URL rather than needing this to expire.
    response.setHeader('Cache-Control', 'public, max-age=86400');
    response.sendFile(file);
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
