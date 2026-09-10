/**
 * The onboarding page served at GET /download.
 *
 * Kept out of the controller because it is mostly prose and CSS: the routing
 * concerns are three lines and were getting lost inside a template literal.
 * Still a plain string rather than a view engine — one page does not justify
 * wiring Handlebars into the API, and the substitutions are two values.
 *
 * The styling is a port of the Flutter app's design system, not a fresh take:
 * every colour, radius, spacing step and type ramp below is copied from
 * mobile/lib/config/design_tokens.dart and mobile/lib/widgets/app_ui.dart, so a
 * tester who lands here and then opens the app sees one product. Notably the
 * app ships light-only (design_tokens.dart forces dark status-bar icons over a
 * light background), so this page is light-only too — a dark variant would be
 * inventing brand that does not exist. If the app gains a dark theme, port it
 * here rather than reaching for prefers-color-scheme.
 *
 * Constraints worth knowing before editing:
 *  - helmet sets `script-src 'self'`, so no inline <script>. Everything here is
 *    CSS-only on purpose; <details> gives the collapsibles without JS.
 *  - Inline <style> is fine, and helmet's `style-src`/`font-src` both allow
 *    https:, so the Google Fonts link works. The fallback stack matters anyway:
 *    a tester on a slow connection reads this page before the fonts land.
 *  - Images are same-origin under /download/img/*; helmet's `img-src 'self'`
 *    would block a CDN.
 */

/**
 * Cache-buster appended to every asset URL. Bump it when a file under
 * `public/` changes, and after any incident that could have cached a bad
 * response: the browsers affected will not re-request the old URL, so the only
 * way to reach them is to stop using it.
 *
 * At 2 because revision 1 was served by a deploy whose assets were missing,
 * and those 500s went out cacheable for 24 hours.
 */
export const ASSET_REVISION = 2;

/** Files the image route is allowed to serve, from this module's `public`. */
export const ASSETS = [
  'app-icon.png',
  '02-notification.jpg',
  '03-open-with.jpg',
  '04-play-protect.jpg',
  '05-install-anyway.jpg',
  '06-install.jpg',
] as const;

export interface DownloadPageState {
  /** Version, size and publish date, or why there is none. Already escaped. */
  subtitle: string;
  /** Either the download button or an error paragraph. Trusted HTML. */
  action: string;
  /**
   * Human-readable APK size, e.g. "61.0 MB". Absent when no build resolved, in
   * which case the walkthrough is left off — there is nothing to walk through.
   */
  sizeLabel?: string;
}

export function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Every screenshot is exported at this width; only the height varies. */
const SHOT_WIDTH = 640;

interface Step {
  title: string;
  body: string;
  /** Omitted for steps whose screen is self-explanatory or device-specific. */
  shot?: (typeof ASSETS)[number];
  /**
   * Intrinsic pixel height of `shot` (they are all 640 wide). Written into the
   * img tag so the browser reserves the right box before a lazy-loaded image
   * arrives — without it the page shifts under the reader's thumb as they
   * scroll, which on a walkthrough means losing your place mid-install.
   */
  shotHeight?: number;
  /** Alt text. Describes what the tester should see, not the file. */
  alt?: string;
  /**
   * Shown after the step, for screens that only appear on some phones. These
   * are the ones testers get stuck on, and they are conditional rather than
   * missing: a phone that has already granted the permission skips them.
   *
   * `lead` names the condition so a reader whose phone skipped the screen can
   * skip the paragraph. It carries that job typographically rather than with a
   * coloured left rule, which is a tired callout convention.
   */
  note?: { lead: string; body: string };
}

function buildSteps(sizeLabel: string): Step[] {
  return [
    {
      title: 'Tap “Download the app”',
      body: `The red button at the top of this page. The file is about ${sizeLabel}, so use Wi-Fi if you can.`,
      note: {
        lead: 'If Chrome warns you first.',
        body: 'It may say “this type of file can harm your device”. Tap <b>Download anyway</b>. Chrome says that about every APK, including this one.',
      },
    },
    {
      title: 'Open the finished download',
      body: 'Swipe down from the top of the screen and tap the “Download complete” notification.',
      shot: '02-notification.jpg',
      shotHeight: 305,
      alt: 'The Chrome download-complete notification in the notification shade, with an arrow pointing at it.',
    },
    {
      title: 'Open it with Package installer',
      body: 'If your phone asks which app to use, choose <b>Package installer</b>, then tap <b>Always</b>.',
      shot: '03-open-with.jpg',
      shotHeight: 458,
      alt: 'The “Open with” sheet, with Package installer and the Always button circled in red.',
      note: {
        lead: 'If Android sends you to Settings instead.',
        body: 'Turn on <b>Install unknown apps</b> (sometimes “Allow from this source”) for your browser, then press Back. Android only asks this the first time.',
      },
    },
    {
      title: 'Play Protect will block it. Tap “More details”',
      body: 'This is the warning that worries people. It appears because the app is not on the Play Store yet, not because anything is wrong with it.',
      shot: '04-play-protect.jpg',
      shotHeight: 786,
      alt: 'The Google Play Protect “App blocked to protect your device” dialog, with More details circled in red.',
    },
    {
      title: 'Tap “Install anyway”',
      body: 'It only appears once you have tapped “More details”. Do not tap “Got it”, which cancels the install.',
      shot: '05-install-anyway.jpg',
      shotHeight: 880,
      alt: 'The expanded Play Protect dialog, with the Install anyway link circled in red.',
    },
    {
      title: 'Tap “Install”',
      body: 'Check that the name says <b>Renier Express</b>, then confirm.',
      shot: '06-install.jpg',
      shotHeight: 300,
      alt: 'The “Do you want to install this app?” dialog, with Install circled in red.',
    },
    {
      title: 'Open the app',
      body: 'Installing takes a few seconds. When it finishes, tap <b>Open</b>, or find the red Renier Express icon in your app drawer.',
    },
  ];
}

function renderStep(step: Step, index: number): string {
  const figure = step.shot
    ? `<figure class="shot">
            <img src="/download/img/${step.shot}?v=${ASSET_REVISION}"
                 width="${SHOT_WIDTH}" height="${step.shotHeight ?? ''}"
                 alt="${escapeHtml(step.alt ?? '')}"
                 loading="lazy" decoding="async">
          </figure>`
    : '';
  const note = step.note
    ? `<p class="note"><b>${step.note.lead}</b> ${step.note.body}</p>`
    : '';
  return `<li class="step">
        <div class="rail"><span class="marker">${index + 1}</span></div>
        <div class="detail">
          <h3>${step.title}</h3>
          <p>${step.body}</p>
          ${figure}
          ${note}
        </div>
      </li>`;
}

function renderGuide(sizeLabel: string): string {
  return `
    <section class="guide" aria-labelledby="guide-heading">
      <h2 id="guide-heading">Installing it</h2>
      <p class="intro">
        Renier Express is not on the Play Store yet, so Android shows a few
        warnings on the way in. All of them are expected. Below is every screen
        you will see, and what to tap.
      </p>

      <p class="advisory">
        <b>Android only.</b> Open this page on the phone or tablet you want to
        install on. The file will not install on an iPhone, and copying it
        across from a computer afterwards is more work than opening this link
        there in the first place.
      </p>

      <ol class="steps">
${buildSteps(sizeLabel).map(renderStep).join('\n')}
      </ol>

      <div class="faq">
        <details>
          <summary>Why does Android call it unsafe?</summary>
          <div class="answer">
            <p>
              Play Protect flags any app it has not seen on the Play Store
              before. That is a statement about how the app reached your phone,
              not about what it does. A first build from any developer gets the
              same warning. The file comes from this server over HTTPS, and it
              is the build published by the project's release pipeline.
            </p>
            <p>
              If you would rather not install it this way, wait for the Play
              Store release. This page is for testers who need the build now.
            </p>
          </div>
        </details>

        <details>
          <summary>Something went wrong</summary>
          <div class="answer">
            <p>
              <b>The notification is gone.</b> Open your browser's downloads
              (⋮ → Downloads) or the Files app, and tap the
              <code>.apk</code> there.
            </p>
            <p>
              <b>“App not installed.”</b> Usually an older Renier Express build
              signed with a different key. Uninstall the copy you have, then
              install this one. It can also mean the download was cut short, in
              which case download it again.
            </p>
            <p>
              <b>Nothing happens when you tap the file.</b> No app on the phone
              is allowed to install packages. In Settings, search for “Install
              unknown apps” and turn it on for your browser or Files app.
            </p>
            <p>
              <b>You never saw the Play Protect warning.</b> That is fine. It
              means Play Protect is switched off, or it has seen this build
              already.
            </p>
          </div>
        </details>
      </div>
    </section>`;
}

/**
 * Ported from design_tokens.dart. Names match the Dart ones so the two can be
 * diffed by eye; the shadow is SurfaceCard's BoxShadow written in CSS.
 */
const STYLES = `
  :root {
    color-scheme: light;

    --primary: #D33F49;
    --primary-pressed: #B32D38;
    --primary-tint: #FADBDD;

    --amber: #F59E0B;
    --amber-tint: #FEF3C7;

    --background: #FEFCFC;
    --surface: #FFFFFF;
    --surface-alt: #F9F7F7;

    --text-primary: #3D2424;
    --text-secondary: #7A6363;
    --text-tertiary: #B8A8A8;

    --border: #F0E8E8;
    --border-strong: #E0D4D4;
    --shadow: 0 3px 10px rgba(61, 36, 36, .12);

    --radius-sm: 12px;
    --radius-md: 16px;
    --radius-lg: 24px;

    --heading: 'Plus Jakarta Sans', ui-sans-serif, system-ui, -apple-system,
               'Segoe UI', Roboto, sans-serif;
    --body: 'Be Vietnam Pro', ui-sans-serif, system-ui, -apple-system,
            'Segoe UI', Roboto, sans-serif;
  }

  * { box-sizing: border-box; }

  body {
    margin: 0;
    padding: 24px 16px 48px;
    background: var(--background);
    color: var(--text-primary);
    font: 400 15px/1.55 var(--body);
    -webkit-font-smoothing: antialiased;
  }

  main { width: 100%; max-width: 540px; margin: 0 auto; }

  h1, h2, h3 { font-family: var(--heading); color: var(--text-primary); }

  a { color: var(--primary-pressed); }

  /* ---- header, laid out like an app listing ---- */

  .masthead {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-md);
    box-shadow: var(--shadow);
    padding: 24px;
  }

  .identity { display: flex; align-items: center; gap: 16px; }

  .identity img {
    width: 72px; height: 72px; flex: 0 0 72px;
    border-radius: 22px;
    box-shadow: 0 10px 20px rgba(211, 63, 73, .2);
  }

  .identity h1 {
    margin: 0 0 4px;
    font-size: 24px;
    font-weight: 800;
    line-height: 1.15;
  }

  .release {
    margin: 0;
    font-size: 13px;
    color: var(--text-secondary);
  }

  .cta {
    display: block;
    margin-top: 24px;
    padding: 15px 16px;
    border-radius: var(--radius-sm);
    background: var(--primary);
    color: #fff;
    font: 700 16px/1.25 var(--heading);
    text-align: center;
    text-decoration: none;
  }
  .cta:active { background: var(--primary-pressed); }

  .unavailable {
    margin: 24px 0 0;
    padding: 12px 16px;
    border-radius: var(--radius-sm);
    background: var(--primary-tint);
    color: var(--primary-pressed);
    font-size: 14px;
  }

  /* ---- walkthrough ---- */

  .guide { margin-top: 32px; }

  .guide h2 {
    margin: 0 0 8px;
    font-size: 18px;
    font-weight: 700;
  }

  .intro { margin: 0 0 16px; color: var(--text-secondary); }

  .advisory {
    margin: 0 0 24px;
    padding: 12px 16px;
    border-radius: var(--radius-sm);
    background: var(--primary-tint);
    font-size: 14px;
  }

  .steps { list-style: none; margin: 0 0 32px; padding: 0; }

  .step {
    display: grid;
    grid-template-columns: 28px 1fr;
    gap: 16px;
    padding-bottom: 32px;
  }
  .step:last-child { padding-bottom: 0; }

  .rail { position: relative; }

  .marker {
    display: grid;
    place-items: center;
    width: 28px; height: 28px;
    border-radius: 999px;
    background: var(--primary-tint);
    color: var(--primary-pressed);
    font: 800 13px var(--heading);
  }

  /* Connects the markers into one thread, so the eye reads the steps as a
     sequence rather than as seven unrelated cards. */
  .rail::after {
    content: '';
    position: absolute;
    left: 13px;
    top: 36px;
    bottom: -32px;
    width: 2px;
    background: var(--border);
  }
  .step:last-child .rail::after { display: none; }

  .detail { min-width: 0; }

  .detail h3 {
    margin: 3px 0 4px;
    font-size: 16px;
    font-weight: 700;
    line-height: 1.35;
  }

  .detail > p { margin: 0; color: var(--text-secondary); }

  .shot {
    margin: 12px 0 0;
    padding: 8px;
    background: var(--surface-alt);
    border: 1px solid var(--border);
    border-radius: var(--radius-md);
  }
  .shot img {
    display: block;
    width: 100%; height: auto;
    border-radius: var(--radius-sm);
  }

  .note {
    margin: 12px 0 0;
    padding: 12px 14px;
    border-radius: var(--radius-sm);
    background: var(--amber-tint);
    font-size: 14px;
  }
  .note b { color: #7A4A00; }

  /* ---- collapsibles ---- */

  .faq { border-top: 1px solid var(--border); }

  details { border-bottom: 1px solid var(--border); }

  summary {
    position: relative;
    padding: 16px 32px 16px 0;
    cursor: pointer;
    list-style: none;
    font: 700 15px var(--heading);
  }
  summary::-webkit-details-marker { display: none; }

  summary::after {
    content: '';
    position: absolute;
    right: 8px; top: 21px;
    width: 8px; height: 8px;
    border-right: 2px solid var(--text-tertiary);
    border-bottom: 2px solid var(--text-tertiary);
    transform: rotate(45deg);
  }
  details[open] summary::after { transform: rotate(-135deg); top: 25px; }

  .answer { padding-bottom: 8px; }
  .answer p { margin: 0 0 12px; color: var(--text-secondary); font-size: 14px; }
  .answer p:last-child { margin-bottom: 0; }

  code {
    font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
    font-size: .9em;
    color: var(--text-primary);
  }
`;

export function renderDownloadPage(state: DownloadPageState): string {
  return `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Renier Express for Android</title>
<meta name="description" content="Download and install the Renier Express Android build.">
<meta name="theme-color" content="#FEFCFC">
<link rel="icon" href="/download/img/app-icon.png?v=${ASSET_REVISION}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Be+Vietnam+Pro:wght@400;600&family=Plus+Jakarta+Sans:wght@700;800&display=swap">
<style>${STYLES}</style>
</head><body>
<main>
  <header class="masthead">
    <div class="identity">
      <img src="/download/img/app-icon.png?v=${ASSET_REVISION}" alt="The Renier Express app icon: a white electric scooter on red.">
      <div>
        <h1>Renier Express</h1>
        <p class="release">${state.subtitle}</p>
      </div>
    </div>
    ${state.action}
  </header>
  ${state.sizeLabel ? renderGuide(state.sizeLabel) : ''}
</main>
</body></html>`;
}
