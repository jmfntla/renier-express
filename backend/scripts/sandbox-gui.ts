/**
 * Sandbox GUI — lightweight local web interface for sandbox commands.
 *
 * Usage: npm run sandbox:gui
 * Then open http://localhost:3333
 *
 * The server streams command output to the browser in real time.
 * All sandbox commands (start, advance, seed, end) are available as buttons.
 */

import { createServer, IncomingMessage, ServerResponse } from 'http';
import { spawn } from 'child_process';
import { existsSync, readFileSync } from 'fs';
import { join } from 'path';

const PORT = process.env['SANDBOX_GUI_PORT']
  ? parseInt(process.env['SANDBOX_GUI_PORT'])
  : 3333;

const BACKEND_DIR = join(__dirname, '..');
const SESSION_FILE = join(BACKEND_DIR, '.sandbox-session.json');
const DATE_FILE = join(BACKEND_DIR, '.sandbox-date');

// ── Status helper ─────────────────────────────────────────────────────────────

interface ActiveStatus {
  active: true;
  startedAt: string;
  sandboxDate: string;
  memberCount: number;
}
interface InactiveStatus {
  active: false;
}
type SessionStatus = ActiveStatus | InactiveStatus;

function readStatus(): SessionStatus {
  if (!existsSync(SESSION_FILE)) return { active: false };
  try {
    const s = JSON.parse(readFileSync(SESSION_FILE, 'utf8')) as {
      startedAt: string;
      sandboxDate: string;
      seededProfileIds?: string[];
    };
    const dateOverride = existsSync(DATE_FILE)
      ? readFileSync(DATE_FILE, 'utf8').trim()
      : null;
    return {
      active: true,
      startedAt: s.startedAt,
      sandboxDate: dateOverride ?? s.sandboxDate,
      memberCount: s.seededProfileIds?.length ?? 0,
    };
  } catch {
    return { active: false };
  }
}

// ── Command runner ────────────────────────────────────────────────────────────
// Spawns `node -r ts-node/register scripts/sandbox.ts <args>` and pipes
// stdout/stderr back to the HTTP response as a chunked stream.
// The parent process already has SUPABASE_* vars in its env (loaded via
// --env-file at startup), so child processes inherit them automatically.

function streamCommand(args: string[], res: ServerResponse): void {
  res.writeHead(200, {
    'Content-Type': 'text/plain; charset=utf-8',
    'Transfer-Encoding': 'chunked',
    'Cache-Control': 'no-cache',
    'X-Accel-Buffering': 'no',
  });

  const child = spawn(
    process.execPath,
    [
      '-r',
      'ts-node/register',
      join(BACKEND_DIR, 'scripts', 'sandbox.ts'),
      ...args,
    ],
    {
      cwd: BACKEND_DIR,
      env: { ...process.env },
    },
  );

  child.stdout.on('data', (d: Buffer) => res.write(d.toString()));
  child.stderr.on('data', (d: Buffer) => res.write(d.toString()));
  child.on('close', (code) => {
    res.write(`\n__EXIT__:${code ?? 0}\n`);
    res.end();
  });
}

// ── HTML ──────────────────────────────────────────────────────────────────────

const HTML = /* html */ `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>🧪 Sandbox</title>
<style>
*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }

:root {
  --bg:       #0d0f17;
  --surf:     #161923;
  --surf2:    #1c2030;
  --border:   #252836;
  --hi:       #7c8dff;
  --text:     #dde1ef;
  --muted:    #5a6480;
  --dim:      #343d58;
  --blue:     #7c8dff;
  --blue-bg:  rgba(124,141,255,.12);
  --teal:     #2dd4bf;
  --red:      #f87171;
  --red-bg:   rgba(248,113,113,.10);
  --green:    #4ade80;
  --green-bg: rgba(74,222,128,.10);
  --mono: 'Fira Code', 'Cascadia Code', Consolas, monospace;
  --r: 10px;
}

html { height: 100%; font-size: 15px; }

/* ── ROOT LAYOUT ──────────────────────────────────────────────────────────── */
/* Two columns: sidebar scrolls independently, terminal fills remaining height.
   clamp() on sidebar width means it shrinks proportionally when you zoom in.  */
body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  background: var(--bg);
  color: var(--text);
  height: 100%;
  display: grid;
  grid-template-rows: auto 1fr;
  grid-template-columns: clamp(260px, 28vw, 400px) 1fr;
  grid-template-areas: "bar bar" "side main";
  overflow: hidden;
}

/* ── TOPBAR ── */
.bar {
  grid-area: bar;
  display: flex; align-items: center; gap: 14px;
  padding: 0 20px; height: 54px;
  background: var(--surf); border-bottom: 1px solid var(--border);
  flex-shrink: 0; min-width: 0;
}
.bar-logo { display: flex; align-items: center; gap: 8px; font-size: 1rem; font-weight: 700; white-space: nowrap; }
.bar-sep  { width: 1px; height: 18px; background: var(--border); flex-shrink: 0; }

/* status pill */
.s-pill {
  display: flex; align-items: center; gap: 7px;
  background: var(--surf2); border: 1px solid var(--border);
  border-radius: 100px; padding: 4px 12px 4px 8px;
  white-space: nowrap; flex-shrink: 0;
}
.s-dot {
  width: 7px; height: 7px; border-radius: 50%;
  background: var(--muted); flex-shrink: 0; transition: background .3s;
}
.s-dot.on  { background: var(--green); box-shadow: 0 0 5px var(--green); }
.s-label   { font-size: 0.75rem; font-weight: 600; color: var(--muted); }
.s-label.on { color: var(--green); }

/* meta items */
.bar-meta { display: flex; align-items: center; gap: 16px; overflow: hidden; }
.meta     { font-size: 0.73rem; color: var(--muted); white-space: nowrap; }
.meta strong { font-family: var(--mono); font-size: 0.78rem; color: var(--text); font-weight: 600; }

.bar-space { flex: 1; }

/* spinner */
.spinner {
  width: 13px; height: 13px; flex-shrink: 0;
  border: 2px solid var(--border); border-top-color: var(--blue);
  border-radius: 50%; animation: spin .7s linear infinite;
}
@keyframes spin { to { transform: rotate(360deg); } }
#running-pill { display: none; align-items: center; gap: 7px; font-size: 0.75rem; color: var(--muted); white-space: nowrap; }
#running-pill.on { display: flex; }

/* ── SIDEBAR ──────────────────────────────────────────────────────────────── */
/* overflow-y: auto means it scrolls its own content.
   flex-shrink:0 on every .card means cards are NEVER squashed — this was
   the root cause of the clipping bug in the previous version.             */
.side {
  grid-area: side;
  display: flex; flex-direction: column; gap: 7px;
  padding: 14px; overflow-y: auto; overflow-x: hidden;
  border-right: 1px solid var(--border); min-width: 0;
}

.sec-label {
  padding: 6px 2px 2px;
  font-size: 0.63rem; font-weight: 700;
  text-transform: uppercase; letter-spacing: 1px; color: var(--dim);
  flex-shrink: 0;
}

/* ── CARD ── */
.card {
  background: var(--surf); border: 1px solid var(--border);
  border-radius: var(--r);
  flex-shrink: 0; /* ← KEY: never let flexbox squash a card */
}
.card-head {
  display: flex; align-items: center; justify-content: space-between;
  padding: 10px 13px; border-bottom: 1px solid var(--border);
}
.card-title { font-size: 0.8rem; font-weight: 700; }
.card-cmd   {
  font-size: 0.65rem; font-family: var(--mono); color: var(--muted);
  background: var(--surf2); padding: 2px 7px; border-radius: 5px;
}
.card-body  {
  padding: 12px 13px; display: flex; flex-direction: column; gap: 9px;
}

.card.danger { border-color: rgba(248,113,113,.35); }
.card.danger .card-title { color: var(--red); }

/* ── FIELDS ── */
.field { display: flex; flex-direction: column; gap: 5px; }
.lbl   { font-size: 0.68rem; font-weight: 600; color: var(--muted); }
.lbl-opt { font-weight: 400; color: var(--dim); }
.hint  { font-size: 0.68rem; color: var(--muted); line-height: 1.55; }
.hint code {
  font-family: var(--mono); font-size: .85em;
  background: var(--surf2); padding: 1px 5px; border-radius: 4px;
}

/* ── INPUTS ── */
input[type=date], input[type=number] {
  width: 100%; background: var(--bg); border: 1px solid var(--border);
  border-radius: 7px; color: var(--text); font-family: var(--mono);
  font-size: 0.83rem; padding: 8px 11px; outline: none;
  transition: border-color .15s; -moz-appearance: textfield;
}
input[type=date] { appearance: none; -webkit-appearance: none; cursor: pointer; }
input[type=date]::-webkit-calendar-picker-indicator {
  opacity: 0; position: absolute; inset: 0; width: 100%; height: 100%; cursor: pointer;
}
input[type=date]:hover, input[type=date]:focus,
input[type=number]:hover, input[type=number]:focus { border-color: var(--hi); }
input[type=number]::-webkit-inner-spin-button,
input[type=number]::-webkit-outer-spin-button { -webkit-appearance: none; }
.date-wrap { position: relative; }
.date-icon {
  position: absolute; right: 9px; top: 50%; transform: translateY(-50%);
  pointer-events: none; font-size: 0.82rem;
}

/* ── TOGGLE ── */
.toggle-row { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; }
.tog {
  display: flex; align-items: center; gap: 7px;
  background: var(--bg); border: 1px solid var(--border);
  border-radius: 7px; padding: 7px 10px; cursor: pointer;
  font-size: 0.75rem; transition: border-color .15s, background .15s; user-select: none;
}
.tog input[type=radio] { accent-color: var(--blue); flex-shrink: 0; width: 13px; height: 13px; cursor: pointer; }
.tog.sel { border-color: var(--blue); background: var(--blue-bg); }

/* ── BUTTONS ── */
button {
  width: 100%; border: none; border-radius: 7px;
  font-size: 0.82rem; font-weight: 600; cursor: pointer;
  padding: 9px 14px; transition: filter .15s, transform .1s;
  white-space: nowrap; flex-shrink: 0;
}
button:hover:not(:disabled) { filter: brightness(1.12); }
button:active:not(:disabled) { transform: scale(.97); }
button:disabled { opacity: .35; cursor: not-allowed; transform: none; filter: none; }
.btn-blue  { background: var(--blue); color: #fff; }
.btn-teal  { background: var(--teal); color: #04201e; font-weight: 700; }
.btn-red   { background: var(--red);  color: #fff; }
.btn-ghost { background: var(--surf2); color: var(--text); border: 1px solid var(--border); }

/* ── MAIN / TERMINAL ── */
.main {
  grid-area: main;
  display: flex; flex-direction: column;
  padding: 14px 16px 16px; gap: 10px;
  overflow: hidden; min-width: 0;
}
.main-head { display: flex; align-items: center; justify-content: space-between; flex-shrink: 0; }
.out-label { font-size: 0.65rem; font-weight: 700; text-transform: uppercase; letter-spacing: .9px; color: var(--dim); }
#btn-clear { width: auto; font-size: 0.7rem; padding: 5px 12px; border-radius: 6px; }
#output {
  flex: 1; min-height: 0;
  background: #070910; border: 1px solid var(--border); border-radius: var(--r);
  padding: 14px 16px; font-family: var(--mono); font-size: 0.85rem;
  line-height: 1.7; overflow-y: auto; white-space: pre-wrap;
  word-break: break-word; color: #a8b8d0;
}

/* ── RESPONSIVE: stack vertically at narrow viewports (heavy browser zoom) ─ */
@media (max-width: 720px) {
  body {
    grid-template-columns: 1fr;
    grid-template-rows: auto auto 1fr;
    grid-template-areas: "bar" "side" "main";
    height: auto; min-height: 100vh; overflow-y: auto; overflow-x: hidden;
  }
  .side  { overflow-y: visible; border-right: none; border-bottom: 1px solid var(--border); }
  .main  { min-height: 480px; }
  #output { min-height: 360px; }
  .bar-meta { display: none; }
}
</style>
</head>
<body>

<!-- TOPBAR -->
<header class="bar">
  <div class="bar-logo">🧪 Sandbox</div>
  <div class="bar-sep"></div>
  <div class="s-pill">
    <div class="s-dot" id="s-dot"></div>
    <span class="s-label" id="s-label">Inactive</span>
  </div>
  <div class="bar-meta">
    <span class="meta" id="m-date"   style="display:none">📅 <strong id="s-date-val"></strong></span>
    <span class="meta" id="m-started" style="display:none">🕐 <strong id="s-started-val"></strong></span>
    <span class="meta" id="m-members" style="display:none">👥 <strong id="s-members-val"></strong></span>
  </div>
  <div class="bar-space"></div>
  <div id="running-pill"><div class="spinner"></div> Running…</div>
</header>

<!-- SIDEBAR -->
<nav class="side">

  <div class="sec-label">Session</div>

  <div class="card">
    <div class="card-head">
      <span class="card-title">Start Session</span>
      <span class="card-cmd">sandbox:start</span>
    </div>
    <div class="card-body">
      <div class="field">
        <div class="lbl">Date <span class="lbl-opt">(optional — defaults to today)</span></div>
        <div class="date-wrap"><input type="date" id="start-date"><span class="date-icon">📅</span></div>
      </div>
      <button class="btn-blue" id="btn-start">▶ Start Session</button>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <span class="card-title">End Session</span>
      <span class="card-cmd">sandbox:end</span>
    </div>
    <div class="card-body">
      <p class="hint">Deletes all data created during the session and restores pre-existing records to their original state.</p>
      <button class="btn-red" id="btn-end">■ End Session</button>
    </div>
  </div>

  <div class="sec-label">Data</div>

  <div class="card">
    <div class="card-head">
      <span class="card-title">Advance Date</span>
      <span class="card-cmd">sandbox:advance</span>
    </div>
    <div class="card-body">
      <div class="field">
        <div class="lbl">Mode</div>
        <div class="toggle-row">
          <label class="tog sel" id="adv-mode-days-label">
            <input type="radio" name="adv-mode" value="days" checked id="adv-mode-days">
            <span>Forward N days</span>
          </label>
          <label class="tog" id="adv-mode-date-label">
            <input type="radio" name="adv-mode" value="date" id="adv-mode-date">
            <span>Jump to date</span>
          </label>
        </div>
      </div>
      <div class="field" id="adv-days-field">
        <div class="lbl">Number of days</div>
        <input type="number" id="adv-days" value="1" min="1" max="365">
      </div>
      <div class="field" id="adv-date-field" style="display:none">
        <div class="lbl">Target date</div>
        <div class="date-wrap"><input type="date" id="adv-date"><span class="date-icon">📅</span></div>
      </div>
      <p class="hint">Moves the virtual clock only — does not seed orders.</p>
      <button class="btn-ghost" id="btn-advance">⏩ Advance Date</button>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <span class="card-title">Seed Orders</span>
      <span class="card-cmd">sandbox:seed</span>
    </div>
    <div class="card-body">
      <div class="field">
        <div class="lbl">Date <span class="lbl-opt">(optional — defaults to virtual date)</span></div>
        <div class="date-wrap"><input type="date" id="seed-date"><span class="date-icon">📅</span></div>
      </div>
      <p class="hint">~18 stops / rider: carry-over, same-day, next-day delivery.</p>
      <button class="btn-teal" id="btn-seed">🌱 Seed Orders</button>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <span class="card-title">Purge Members</span>
      <span class="card-cmd">sandbox:purge</span>
    </div>
    <div class="card-body">
      <p class="hint">Deletes all <code>sbx.*</code> member accounts, orders, and addresses. Runs automatically on Start — use this for manual cleanup without a session.</p>
      <button class="btn-ghost" id="btn-purge">🗑 Purge Stale Members</button>
    </div>
  </div>

  <div class="sec-label">Emergency</div>

  <div class="card danger">
    <div class="card-head">
      <span class="card-title">Force End</span>
      <span class="card-cmd">sandbox:force-end</span>
    </div>
    <div class="card-body">
      <p class="hint">Works without a session file. Deletes all <code>RE-SANDBOX-</code> records, purges <code>sbx.*</code> members, and restores the snapshot. Use when <code>sandbox:end</code> fails.</p>
      <button class="btn-red" id="btn-force-end">⚡ Force End (No Session Required)</button>
    </div>
  </div>

</nav>

<!-- TERMINAL -->
<main class="main">
  <div class="main-head">
    <span class="out-label">Output</span>
    <button class="btn-ghost" id="btn-clear">Clear</button>
  </div>
  <pre id="output">Ready. Use the controls on the left to run a command.</pre>
</main>

<script>
// ── State ────────────────────────────────────────────────────────────────────
let busy = false;

// ── Advance mode toggle ───────────────────────────────────────────────────────
document.querySelectorAll('input[name=adv-mode]').forEach(radio => {
  radio.addEventListener('change', () => {
    const mode = document.querySelector('input[name=adv-mode]:checked').value;
    document.getElementById('adv-days-field').style.display = mode === 'days' ? '' : 'none';
    document.getElementById('adv-date-field').style.display = mode === 'date' ? '' : 'none';
    document.getElementById('adv-mode-days-label').classList.toggle('sel', mode === 'days');
    document.getElementById('adv-mode-date-label').classList.toggle('sel', mode === 'date');
  });
});

// ── Status polling ────────────────────────────────────────────────────────────
async function refreshStatus() {
  try {
    const r = await fetch('/api/status');
    const s = await r.json();
    const active = s.active;

    document.getElementById('s-dot').className   = 's-dot'   + (active ? ' on' : '');
    document.getElementById('s-label').className = 's-label' + (active ? ' on' : '');
    document.getElementById('s-label').textContent = active ? 'Active' : 'Inactive';

    const show = (id, val) => {
      const el = document.getElementById(id);
      if (val) { el.style.display = ''; } else { el.style.display = 'none'; }
    };
    if (active) {
      document.getElementById('s-date-val').textContent    = s.sandboxDate ?? '—';
      document.getElementById('s-started-val').textContent = s.startedAt
        ? new Date(s.startedAt).toLocaleString(undefined, { dateStyle: 'short', timeStyle: 'short' })
        : '—';
      document.getElementById('s-members-val').textContent = s.memberCount + ' accounts';
    }
    show('m-date',    active);
    show('m-started', active);
    show('m-members', active);
  } catch {}
}
refreshStatus();
setInterval(refreshStatus, 3000);

// ── Terminal ──────────────────────────────────────────────────────────────────
const out = document.getElementById('output');
function clearOutput() { out.textContent = ''; }
function append(text) { out.textContent += text; out.scrollTop = out.scrollHeight; }
document.getElementById('btn-clear').addEventListener('click', clearOutput);

// ── Runner ────────────────────────────────────────────────────────────────────
function setBusy(val) {
  busy = val;
  document.getElementById('running-pill').className = val ? 'on' : '';
  document.querySelectorAll('button:not(#btn-clear)').forEach(b => b.disabled = val);
  document.querySelectorAll('input').forEach(i => i.disabled = val);
}

async function run(args) {
  if (busy) return;
  setBusy(true);
  clearOutput();
  append('$ sandbox ' + args.join(' ') + '\\n\\n');
  try {
    const resp = await fetch('/api/run', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ args }),
    });
    const reader = resp.body.getReader();
    const dec = new TextDecoder();
    let exitCode = 0;
    let buf = '';
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buf += dec.decode(value, { stream: true });
      const m = buf.match(/\\n?__EXIT__:(\\d+)\\n?/);
      if (m) {
        exitCode = parseInt(m[1]);
        append(buf.replace(/\\n?__EXIT__:\\d+\\n?/, ''));
        buf = '';
      } else {
        append(buf);
        buf = '';
      }
    }
    append('\\n' + (exitCode === 0 ? '✓ Done.' : '✗ Exited with code ' + exitCode + '.'));
  } catch (e) {
    append('\\nFetch error: ' + e.message);
  } finally {
    setBusy(false);
    refreshStatus();
  }
}

// ── Handlers ─────────────────────────────────────────────────────────────────
document.getElementById('btn-start').addEventListener('click', () => {
  const d = document.getElementById('start-date').value;
  run(d ? ['start', '--date', d] : ['start']);
});

document.getElementById('btn-advance').addEventListener('click', () => {
  const mode = document.querySelector('input[name=adv-mode]:checked').value;
  if (mode === 'days') {
    const n = parseInt(document.getElementById('adv-days').value);
    if (!n || n < 1) { alert('Enter a number of days ≥ 1'); return; }
    run(['advance', '--days', String(n)]);
  } else {
    const d = document.getElementById('adv-date').value;
    if (!d) { alert('Pick a target date'); return; }
    run(['advance', '--date', d]);
  }
});

document.getElementById('btn-seed').addEventListener('click', () => {
  const d = document.getElementById('seed-date').value;
  run(d ? ['seed', '--date', d] : ['seed']);
});

document.getElementById('btn-purge').addEventListener('click', () => {
  if (!confirm('Purge all sbx.* member accounts?\\n\\nThis deletes every sandbox member profile, their orders, and addresses. No session required.'))
    return;
  run(['purge']);
});

document.getElementById('btn-end').addEventListener('click', () => {
  if (!confirm('End the sandbox session?\\n\\nAll data created during this session will be deleted and pre-existing data will be restored to its original state.'))
    return;
  run(['end']);
});

document.getElementById('btn-force-end').addEventListener('click', () => {
  if (!confirm('Force-end the sandbox?\\n\\nThis bypasses the session file and deletes ALL records with a RE-SANDBOX- reference code, purges all sbx.* members, and restores the snapshot if available.\\n\\nOnly use this when sandbox:end fails or the session file is missing.'))
    return;
  run(['force-end']);
});
</script>
</body>
</html>`;

// ── HTTP server ───────────────────────────────────────────────────────────────

const VALID_COMMANDS = new Set(['start', 'advance', 'seed', 'end', 'purge', 'force-end']);

const server = createServer((req: IncomingMessage, res: ServerResponse) => {
  // Serve the page
  if (req.method === 'GET' && req.url === '/') {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(HTML);
    return;
  }

  // Session status
  if (req.method === 'GET' && req.url === '/api/status') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(readStatus()));
    return;
  }

  // Run a command (streaming response)
  if (req.method === 'POST' && req.url === '/api/run') {
    let body = '';
    req.on('data', (chunk: Buffer) => {
      body += chunk.toString();
    });
    req.on('end', () => {
      try {
        const payload = JSON.parse(body) as { args: unknown };
        const args = payload.args;
        if (
          !Array.isArray(args) ||
          args.some((a) => typeof a !== 'string') ||
          !VALID_COMMANDS.has(args[0] as string)
        ) {
          res.writeHead(400);
          res.end('Invalid command');
          return;
        }
        streamCommand(args as string[], res);
      } catch {
        res.writeHead(400);
        res.end('Bad request');
      }
    });
    return;
  }

  res.writeHead(404);
  res.end('Not found');
});

server.listen(PORT, () => {
  console.log(`\n🧪  Sandbox GUI  →  http://localhost:${PORT}\n`);
  console.log('    Press Ctrl+C to stop.\n');
});
