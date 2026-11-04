/**
 * The page served at GET /download.
 *
 * Kept out of the controller because it is mostly copy and CSS. Still a plain
 * string rather than a view engine: one page does not justify wiring Handlebars
 * into the API.
 *
 * Copy rule: state what to do, once. The reader can install an app; they only
 * need the screens Android makes unusual. No reassurance, no explaining a
 * button they can see.
 *
 * Screenshots sit behind a <details> on their step: most readers never need
 * them, and it takes no JS.
 *
 * Colours and type follow mobile/lib/config/design_tokens.dart. The page is
 * light-only because the app is. logo.png is the pin cropped tight and
 * transparent; app-icon.png is padded on white, so it is only the favicon.
 *
 * Constraints worth knowing before editing:
 *  - helmet sets `script-src 'self'`, so no inline <script>.
 *  - Inline <style> is fine, and helmet's `style-src`/`font-src` both allow
 *    https:, so the Google Fonts link works. Keep the fallback stack: a slow
 *    connection reads this page before the font lands.
 *  - Images are same-origin under /download/img/*; helmet's `img-src 'self'`
 *    would block a CDN.
 */

/** Files the image route is allowed to serve, from this module's `public`. */
export const ASSETS = [
  'app-icon.png',
  'logo.png',
  '02-notification.jpg',
  '03-open-with.jpg',
  '04-play-protect.jpg',
  '05-install-anyway.jpg',
  '06-install.jpg',
] as const;

export interface DownloadPageState {
  /** Version and size, or why there is none. Already escaped. */
  subtitle: string;
  /** Either the download button or an error paragraph. Trusted HTML. */
  action: string;
  /** False when no build resolved: there is nothing to install. */
  available: boolean;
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

interface Shot {
  file: (typeof ASSETS)[number];
  /** Intrinsic height, so the box is reserved before a lazy image arrives. */
  height: number;
  alt: string;
}

interface Step {
  title: string;
  body?: string;
  shots?: Shot[];
}

const STEPS: Step[] = [
  {
    title: 'Download the file',
    body: 'If Chrome warns you, tap <b>Download anyway</b>.',
  },
  {
    title: 'Open it',
    body: 'Tap the download notification. If asked, choose <b>Package installer</b>.',
    shots: [
      {
        file: '02-notification.jpg',
        height: 305,
        alt: 'The download complete notification.',
      },
      {
        file: '03-open-with.jpg',
        height: 458,
        alt: 'The Open with sheet with Package installer and Always circled.',
      },
    ],
  },
  {
    title: 'Allow the install',
    body: 'If Android asks, turn on <b>Install unknown apps</b> for your browser, then go back.',
  },
  {
    title: 'If Play Protect blocks it',
    body: 'Tap <b>More details</b>, then <b>Install anyway</b>.',
    shots: [
      {
        file: '04-play-protect.jpg',
        height: 786,
        alt: 'The Play Protect dialog with More details circled.',
      },
      {
        file: '05-install-anyway.jpg',
        height: 880,
        alt: 'The expanded Play Protect dialog with Install anyway circled.',
      },
    ],
  },
  {
    title: 'Tap Install',
    shots: [
      {
        file: '06-install.jpg',
        height: 300,
        alt: 'The install dialog with Install circled.',
      },
    ],
  },
];

const HELP: { question: string; answer: string }[] = [
  {
    question: 'Why does Android warn me?',
    answer: 'The app is not on the Play Store yet.',
  },
  {
    question: 'Updating',
    answer: 'Install the new version over the old one.',
  },
  {
    question: 'Can&#39;t find the file',
    answer: 'Check Downloads in your browser menu, or the Files app.',
  },
  {
    question: 'Nothing happens when I tap the file',
    answer:
      'In Settings, search for Install unknown apps and turn it on for your browser.',
  },
  {
    question: 'App not installed',
    answer:
      'Uninstall your current version and try again. If it still fails, download the file again.',
  },
];

function renderShot(shot: Shot): string {
  return `<img src="/download/img/${shot.file}"
               width="${SHOT_WIDTH}" height="${shot.height}"
               alt="${escapeHtml(shot.alt)}"
               loading="lazy" decoding="async">`;
}

function renderStep(step: Step): string {
  const body = step.body ? `<p>${step.body}</p>` : '';
  const label = step.shots?.length === 1 ? 'Screenshot' : 'Screenshots';
  const shots = step.shots
    ? `<details><summary>${label}</summary>${step.shots.map(renderShot).join('')}</details>`
    : '';
  return `<li><h3>${step.title}</h3>${body}${shots}</li>`;
}

function renderHelpItem(item: { question: string; answer: string }): string {
  return `<div><dt>${item.question}</dt><dd>${item.answer}</dd></div>`;
}

function renderGuide(): string {
  return `
  <div class="guide">
    <section aria-labelledby="install-heading">
      <h2 id="install-heading">Install</h2>
      <ol class="steps">
        ${STEPS.map(renderStep).join('\n        ')}
      </ol>
    </section>
    <section aria-labelledby="help-heading">
      <h2 id="help-heading">Help</h2>
      <dl class="help">
        ${HELP.map(renderHelpItem).join('\n        ')}
      </dl>
    </section>
  </div>`;
}

const STYLES = `
  :root {
    color-scheme: light;

    --primary: #D33F49;
    --primary-pressed: #B32D38;
    --ink: #172033;

    --surface: #FFFFFF;
    --surface-alt: #F1F3F5;

    --text-primary: #17191E;
    --text-secondary: #646872;

    --border: #E0E3E6;

    --font: 'Geist', ui-sans-serif, system-ui, -apple-system, 'Segoe UI',
            Roboto, sans-serif;
  }

  * { box-sizing: border-box; }

  body {
    margin: 0;
    background: var(--surface);
    color: var(--text-primary);
    font: 400 16px/1.5 var(--font);
    -webkit-font-smoothing: antialiased;
  }

  main {
    width: 100%;
    max-width: 480px;
    margin: 0 auto;
    padding: 32px 20px 56px;
  }

  h1, h2, h3, p, dl, dd, ol { margin: 0; padding: 0; }

  /* ---- download ---- */

  .brand { display: flex; align-items: center; gap: 14px; }

  .brand img { display: block; flex: none; width: 50px; height: auto; }

  h1 {
    font-size: 28px;
    font-weight: 700;
    line-height: 1.15;
    letter-spacing: -.02em;
  }

  .cta {
    display: block;
    margin-top: 24px;
    padding: 16px;
    border-radius: 12px;
    background: var(--primary);
    color: #fff;
    font-size: 18px;
    font-weight: 600;
    text-align: center;
    text-decoration: none;
  }
  .cta:hover { background: var(--primary-pressed); }
  .cta:focus-visible { outline: 3px solid var(--ink); outline-offset: 2px; }

  .release {
    margin-top: 12px;
    color: var(--text-secondary);
    font-size: 14px;
    text-align: center;
  }

  .unavailable { margin-top: 24px; font-weight: 600; }

  /* A phone can act on the button; a computer needs telling. */
  .desktop-only { display: none; }
  @media (hover: hover) and (pointer: fine) {
    .desktop-only { display: block; }
  }

  /* ---- install ---- */

  .guide { margin-top: 48px; }

  section + section { margin-top: 48px; }

  h2 { font-size: 22px; font-weight: 700; letter-spacing: -.01em; }

  .steps { margin-top: 20px; list-style: none; counter-reset: step; }

  .steps li {
    position: relative;
    padding: 0 0 28px 44px;
    counter-increment: step;
  }
  .steps li:last-child { padding-bottom: 0; }

  /* Numbered stops on a line, as on a rider's route in the app. */
  .steps li::before {
    content: counter(step);
    position: absolute;
    left: 0; top: 0;
    display: grid;
    place-items: center;
    width: 28px; height: 28px;
    border-radius: 999px;
    background: var(--ink);
    color: #fff;
    font-size: 14px;
    font-weight: 600;
  }
  .steps li::after {
    content: '';
    position: absolute;
    left: 13px; top: 28px; bottom: 0;
    width: 2px;
    background: var(--border);
  }
  .steps li:last-child::after { display: none; }

  h3 { padding-top: 2px; font-size: 17px; font-weight: 600; }

  .steps p { margin-top: 2px; color: var(--text-secondary); }
  .steps b { color: var(--text-primary); font-weight: 600; }

  summary {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    margin-top: 4px;
    padding: 6px 0;
    color: var(--ink);
    font-size: 15px;
    font-weight: 600;
    cursor: pointer;
    list-style: none;
  }
  summary::-webkit-details-marker { display: none; }
  summary::after {
    content: '';
    width: 7px; height: 7px;
    margin-top: -3px;
    border-right: 2px solid currentColor;
    border-bottom: 2px solid currentColor;
    transform: rotate(45deg);
  }
  details[open] summary::after { margin-top: 3px; transform: rotate(-135deg); }

  details img {
    display: block;
    width: 100%; height: auto;
    margin-top: 8px;
    border-radius: 12px;
    background: var(--surface-alt);
  }

  /* ---- help ---- */

  .help { margin-top: 8px; }

  .help div { padding: 14px 0; border-bottom: 1px solid var(--border); }
  .help div:last-child { border-bottom: 0; }

  dt { font-weight: 600; }
  dd { color: var(--text-secondary); }

  /* ---- wide screens: download stays put beside the steps ---- */

  @media (min-width: 880px) {
    main {
      display: grid;
      grid-template-columns: 340px minmax(0, 480px);
      justify-content: center;
      align-items: start;
      gap: 96px;
      max-width: none;
      padding: 72px 32px;
    }
    .download { position: sticky; top: 72px; }
    .guide { margin-top: 0; }
  }
`;

export function renderDownloadPage(state: DownloadPageState): string {
  return `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Renier Express for Android</title>
<meta name="description" content="Download the Renier Express app for Android.">
<meta name="theme-color" content="#FFFFFF">
<link rel="icon" href="/download/img/app-icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Geist:wght@400;600;700&display=swap">
<style>${STYLES}</style>
</head><body>
<main>
  <header class="download">
    <div class="brand">
      <img src="/download/img/logo.png" width="97" height="132" alt="">
      <h1>Renier Express<br>for Android</h1>
    </div>
    ${state.action}
    <p class="release">${state.subtitle}</p>
    ${state.available ? '<p class="release desktop-only">Open this page on your phone to install.</p>' : ''}
  </header>
  ${state.available ? renderGuide() : ''}
</main>
</body></html>`;
}
