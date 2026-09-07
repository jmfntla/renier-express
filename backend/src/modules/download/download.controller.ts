import { Controller, Get, Res } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { ApiExcludeEndpoint, ApiOperation, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import { DownloadService } from './download.service';

/**
 * Deliberately unauthenticated: testers have no account here, and the point of
 * the endpoint is that they need no GitHub account either. Guards are opt-in
 * per controller in this codebase, so simply not applying AuthGuard is enough —
 * but throttle it tighter than the global default, since this is the one route
 * strangers can reach. ThrottlerGuard is registered globally in AppModule; a
 * second @UseGuards(ThrottlerGuard) here would run it twice per request and
 * count every request as two hits, halving the limit below.
 */
@ApiTags('Downloads')
@Throttle({ default: { limit: 30, ttl: 60_000 } })
@Controller('download')
export class DownloadController {
  constructor(private readonly downloads: DownloadService) {}

  /**
   * The link handed to testers. A human-readable page rather than a bare file,
   * because the "Install unknown apps" prompt Android shows next looks like a
   * malware warning if nobody warned you it was coming.
   */
  @Get()
  @ApiExcludeEndpoint()
  async page(@Res() response: Response): Promise<void> {
    let subtitle: string;
    let action: string;

    if (!this.downloads.isConfigured()) {
      subtitle = 'Downloads are not configured on this server yet.';
      action = '<p class="err">GITHUB_RELEASE_TOKEN is not set.</p>';
    } else {
      try {
        const apk = await this.downloads.resolveLatestApk();
        const mb = (apk.sizeBytes / (1024 * 1024)).toFixed(1);
        subtitle = `Version ${escapeHtml(apk.tag.replace(/^mobile-v/, ''))} · ${mb} MB · published ${escapeHtml(
          new Date(apk.publishedAt).toISOString().slice(0, 10),
        )}`;
        action = '<a class="btn" href="/download/android">Download the app</a>';
      } catch {
        subtitle = 'No Android build is available right now.';
        action = '<p class="err">Check back shortly.</p>';
      }
    }

    // Rendered as a string, not a template engine: this is the only HTML the
    // API serves and adding a view layer for one page is not worth it.
    response.type('html').send(`<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Renier Express — Android app</title>
<style>
  :root { color-scheme: light dark; }
  body { margin:0; min-height:100vh; display:grid; place-items:center;
         font:16px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;
         background:#f6f7f9; color:#14181f; padding:24px; }
  @media (prefers-color-scheme: dark) { body { background:#12151a; color:#e7eaf0; } }
  .card { width:100%; max-width:420px; background:#fff; border-radius:16px;
          padding:32px; box-shadow:0 1px 3px rgba(0,0,0,.1),0 8px 24px rgba(0,0,0,.06); }
  @media (prefers-color-scheme: dark) { .card { background:#1a1f27; box-shadow:none;
          border:1px solid #2a313c; } }
  h1 { margin:0 0 4px; font-size:22px; }
  .sub { margin:0 0 24px; opacity:.7; font-size:14px; }
  .btn { display:block; text-align:center; background:#1668e3; color:#fff;
         text-decoration:none; padding:14px; border-radius:10px; font-weight:600; }
  .err { color:#b3261e; font-size:14px; }
  ol { padding-left:20px; font-size:14px; opacity:.8; }
  li { margin:8px 0; }
  hr { border:0; border-top:1px solid rgba(128,128,128,.25); margin:24px 0; }
</style>
</head><body>
  <div class="card">
    <h1>Renier Express</h1>
    <p class="sub">${subtitle}</p>
    ${action}
    <hr>
    <ol>
      <li>Open this page on the Android phone you want to install on.</li>
      <li>Tap Download, then open the downloaded file.</li>
      <li>Android will ask you to allow "Install unknown apps" for your browser. This is expected — allow it, then tap Install.</li>
    </ol>
  </div>
</body></html>`);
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

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}
