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
<title>Sandbox</title>
<style>
*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }

:root {
  --bg:           #0d0f17;
  --surface:      #161923;
  --surface2:     #1c2030;
  --border:       #252836;
  --border-focus: #7c8dff;
  --text:         #dde1ef;
  --muted:        #56607a;
  --primary:      #7c8dff;
  --primary-dim:  #7c8dff18;
  --teal:         #2dd4bf;
  --teal-dim:     #2dd4bf18;
  --danger:       #f87171;
  --danger-dim:   #f8717118;
  --success:      #4ade80;
  --success-dim:  #4ade8018;
  --mono: 'Fira Code', 'Cascadia Code', Consolas, monospace;
}

html, body {
  height: 100%;
}
body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  background: var(--bg);
  color: var(--text);
  display: grid;
  grid-template-rows: auto 1fr;
  grid-template-columns: 320px 1fr;
  grid-template-areas:
    "topbar topbar"
    "panel  terminal";
  gap: 0;
  height: 100vh;
  overflow: hidden;
}

/* ── topbar ── */
.topbar {
  grid-area: topbar;
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 14px 20px 13px;
  border-bottom: 1px solid var(--border);
  background: var(--surface);
}
.topbar h1 { font-size: 14px; font-weight: 700; letter-spacing: -0.2px; }

.badge {
  font-size: 10px; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.6px;
  padding: 2px 8px; border-radius: 100px;
}
.badge.active   { background: var(--success-dim); color: var(--success); }
.badge.inactive { background: var(--surface2);    color: var(--muted); }

.spinner {
  width: 11px; height: 11px;
  border: 1.5px solid var(--border);
  border-top-color: var(--primary);
  border-radius: 50%;
  animation: spin 0.7s linear infinite;
  flex-shrink: 0;
}
@keyframes spin { to { transform: rotate(360deg); } }

#running-pill {
  display: none; align-items: center;
  gap: 6px; font-size: 11px; color: var(--muted);
}
#running-pill.on { display: flex; }

/* ── left panel ── */
.panel {
  grid-area: panel;
  overflow-y: auto;
  border-right: 1px solid var(--border);
  padding: 16px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}

/* ── command cards ── */
.cmd-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 10px;
  overflow: hidden;
}
.cmd-card-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 10px 13px 9px;
  border-bottom: 1px solid var(--border);
}
.cmd-card-title {
  font-size: 11px; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.8px;
  color: var(--text);
}
.cmd-card-subtitle {
  font-size: 10px; color: var(--muted);
  font-family: var(--mono);
}
.cmd-card-body {
  padding: 12px 13px;
  display: flex;
  flex-direction: column;
  gap: 9px;
}

/* ── field ── */
.field { display: flex; flex-direction: column; gap: 5px; }
.field-label {
  font-size: 10px; font-weight: 600;
  color: var(--muted); letter-spacing: 0.3px;
}
.field-hint {
  font-size: 10px; color: var(--muted); margin-top: 1px;
}

/* ── date picker ── */
.datepicker {
  position: relative;
  display: flex;
  align-items: center;
}
.datepicker input[type=date] {
  width: 100%;
  background: var(--bg);
  border: 1px solid var(--border);
  border-radius: 7px;
  color: var(--text);
  font-family: var(--mono);
  font-size: 12px;
  padding: 8px 36px 8px 11px;
  outline: none;
  cursor: pointer;
  transition: border-color 0.15s;
  appearance: none;
  -webkit-appearance: none;
}
.datepicker input[type=date]:focus,
.datepicker input[type=date]:hover {
  border-color: var(--border-focus);
}
.datepicker input[type=date]::-webkit-calendar-picker-indicator {
  opacity: 0;
  position: absolute;
  right: 0;
  width: 100%;
  height: 100%;
  cursor: pointer;
}
.datepicker-icon {
  position: absolute;
  right: 10px;
  pointer-events: none;
  color: var(--muted);
  font-size: 13px;
  line-height: 1;
}

/* ── number input ── */
input[type=number] {
  width: 100%;
  background: var(--bg);
  border: 1px solid var(--border);
  border-radius: 7px;
  color: var(--text);
  font-family: var(--mono);
  font-size: 13px;
  padding: 8px 11px;
  outline: none;
  transition: border-color 0.15s;
  -moz-appearance: textfield;
}
input[type=number]::-webkit-inner-spin-button,
input[type=number]::-webkit-outer-spin-button { -webkit-appearance: none; }
input[type=number]:focus,
input[type=number]:hover { border-color: var(--border-focus); }

/* ── radio toggle for advance mode ── */
.toggle-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 6px;
}
.toggle-opt {
  display: flex;
  align-items: center;
  gap: 7px;
  background: var(--bg);
  border: 1px solid var(--border);
  border-radius: 7px;
  padding: 7px 10px;
  cursor: pointer;
  transition: border-color 0.15s, background 0.15s;
  font-size: 12px;
}
.toggle-opt input[type=radio] { accent-color: var(--primary); cursor: pointer; }
.toggle-opt.selected {
  border-color: var(--primary);
  background: var(--primary-dim);
}
.toggle-opt span { user-select: none; }

/* ── buttons ── */
button {
  border: none; border-radius: 7px;
  cursor: pointer; font-size: 13px; font-weight: 600;
  padding: 9px 16px; width: 100%;
  transition: filter 0.15s, transform 0.1s;
  white-space: nowrap;
}
button:hover:not(:disabled) { filter: brightness(1.1); }
button:active:not(:disabled) { transform: scale(0.97); }
button:disabled { opacity: 0.35; cursor: not-allowed; transform: none; filter: none; }

.btn-primary { background: var(--primary); color: #fff; }
.btn-teal    { background: var(--teal);    color: #04211e; font-weight: 700; }
.btn-danger  { background: var(--danger);  color: #fff; }
.btn-ghost   {
  background: var(--surface2); color: var(--text);
  border: 1px solid var(--border);
}

/* ── status card ── */
.status-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 10px;
  overflow: hidden;
}
.status-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
}
.status-cell {
  padding: 10px 13px;
  border-right: 1px solid var(--border);
  border-bottom: 1px solid var(--border);
}
.status-cell:nth-child(2n) { border-right: none; }
.status-cell:nth-last-child(-n+2) { border-bottom: none; }
.status-cell-label {
  font-size: 9.5px; font-weight: 600;
  text-transform: uppercase; letter-spacing: 0.6px;
  color: var(--muted); margin-bottom: 3px;
}
.status-cell-val {
  font-size: 12px; font-family: var(--mono); font-weight: 500;
}
.status-cell-val.active { color: var(--success); }

/* ── terminal ── */
.terminal {
  grid-area: terminal;
  display: flex;
  flex-direction: column;
  padding: 14px 16px 16px;
  gap: 10px;
  overflow: hidden;
}
.term-header {
  display: flex; align-items: center; justify-content: space-between;
}
.term-label {
  font-size: 10px; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.8px; color: var(--muted);
}
#output {
  flex: 1;
  background: #070910;
  border: 1px solid var(--border);
  border-radius: 10px;
  padding: 14px 16px;
  font-family: var(--mono);
  font-size: 12px;
  line-height: 1.65;
  overflow-y: auto;
  white-space: pre-wrap;
  word-break: break-word;
  color: #b8c4d8;
}
#btn-clear {
  width: auto;
  font-size: 11px;
  padding: 4px 11px;
  border-radius: 6px;
}
</style>
</head>
<body>

<!-- ── Topbar ─────────────────────────────────────────────────────── -->
<header class="topbar">
  <h1>🧪 Sandbox</h1>
  <span class="badge inactive" id="badge">Inactive</span>
  <div id="running-pill"><div class="spinner"></div> Running…</div>
</header>

<!-- ── Left panel ────────────────────────────────────────────────── -->
<div class="panel">

  <!-- Status -->
  <div class="status-card">
    <div class="status-grid">
      <div class="status-cell">
        <div class="status-cell-label">Status</div>
        <div class="status-cell-val" id="s-status">Inactive</div>
      </div>
      <div class="status-cell">
        <div class="status-cell-label">Virtual date</div>
        <div class="status-cell-val" id="s-date">—</div>
      </div>
      <div class="status-cell">
        <div class="status-cell-label">Started</div>
        <div class="status-cell-val" id="s-started">—</div>
      </div>
      <div class="status-cell">
        <div class="status-cell-label">Members</div>
        <div class="status-cell-val" id="s-members">—</div>
      </div>
    </div>
  </div>

  <!-- Start Session -->
  <div class="cmd-card">
    <div class="cmd-card-header">
      <span class="cmd-card-title">Start Session</span>
      <span class="cmd-card-subtitle">sandbox:start</span>
    </div>
    <div class="cmd-card-body">
      <div class="field">
        <div class="field-label">Date <span style="font-weight:400;color:var(--muted)">(optional — defaults to today)</span></div>
        <div class="datepicker">
          <input type="date" id="start-date">
          <span class="datepicker-icon">📅</span>
        </div>
      </div>
      <button class="btn-primary" id="btn-start">Start Session</button>
    </div>
  </div>

  <!-- Advance Date -->
  <div class="cmd-card">
    <div class="cmd-card-header">
      <span class="cmd-card-title">Advance Date</span>
      <span class="cmd-card-subtitle">sandbox:advance</span>
    </div>
    <div class="cmd-card-body">
      <div class="field">
        <div class="field-label">Mode</div>
        <div class="toggle-row">
          <label class="toggle-opt selected" id="adv-mode-days-label">
            <input type="radio" name="adv-mode" value="days" checked id="adv-mode-days">
            <span>Forward N days</span>
          </label>
          <label class="toggle-opt" id="adv-mode-date-label">
            <input type="radio" name="adv-mode" value="date" id="adv-mode-date">
            <span>Jump to date</span>
          </label>
        </div>
      </div>
      <div class="field" id="adv-days-field">
        <div class="field-label">Number of days</div>
        <input type="number" id="adv-days" value="1" min="1" max="365">
      </div>
      <div class="field" id="adv-date-field" style="display:none">
        <div class="field-label">Target date</div>
        <div class="datepicker">
          <input type="date" id="adv-date">
          <span class="datepicker-icon">📅</span>
        </div>
      </div>
      <div class="field-hint">Only moves the virtual date — does not seed orders.</div>
      <button class="btn-ghost" id="btn-advance">Advance Date</button>
    </div>
  </div>

  <!-- Seed Orders -->
  <div class="cmd-card">
    <div class="cmd-card-header">
      <span class="cmd-card-title">Seed Orders</span>
      <span class="cmd-card-subtitle">sandbox:seed</span>
    </div>
    <div class="cmd-card-body">
      <div class="field">
        <div class="field-label">Date <span style="font-weight:400;color:var(--muted)">(optional — defaults to virtual date)</span></div>
        <div class="datepicker">
          <input type="date" id="seed-date">
          <span class="datepicker-icon">📅</span>
        </div>
      </div>
      <div class="field-hint">~18 stops / rider: carry-over, same-day, next-day-delivery.</div>
      <button class="btn-teal" id="btn-seed">Seed Orders</button>
    </div>
  </div>

  <!-- Purge Members -->
  <div class="cmd-card">
    <div class="cmd-card-header">
      <span class="cmd-card-title">Purge Members</span>
      <span class="cmd-card-subtitle">sandbox:purge</span>
    </div>
    <div class="cmd-card-body">
      <div class="field-hint">Deletes all <code style="font-family:var(--mono);font-size:10.5px;background:var(--surface2);padding:1px 5px;border-radius:4px">sbx.*</code> member accounts, their orders, and addresses from the database. Runs automatically on every Start — use this for manual cleanup without a session.</div>
      <button class="btn-ghost" id="btn-purge">Purge Stale Members</button>
    </div>
  </div>

  <!-- End Session -->
  <div class="cmd-card">
    <div class="cmd-card-header">
      <span class="cmd-card-title">End Session</span>
      <span class="cmd-card-subtitle">sandbox:end</span>
    </div>
    <div class="cmd-card-body">
      <div class="field-hint">Deletes all data created during the session and restores all pre-existing records to their original state.</div>
      <button class="btn-danger" id="btn-end">End Session</button>
    </div>
  </div>

</div>

<!-- ── Terminal ───────────────────────────────────────────────────── -->
<div class="terminal">
  <div class="term-header">
    <span class="term-label">Output</span>
    <button class="btn-ghost" id="btn-clear">Clear</button>
  </div>
  <pre id="output">Ready. Use the controls on the left to run a command.</pre>
</div>

<script>
// ── State ────────────────────────────────────────────────────────────────────
let busy = false;

// ── Advance mode toggle ───────────────────────────────────────────────────────
document.querySelectorAll('input[name=adv-mode]').forEach(radio => {
  radio.addEventListener('change', () => {
    const mode = document.querySelector('input[name=adv-mode]:checked').value;
    document.getElementById('adv-days-field').style.display = mode === 'days' ? '' : 'none';
    document.getElementById('adv-date-field').style.display = mode === 'date' ? '' : 'none';
    document.getElementById('adv-mode-days-label').classList.toggle('selected', mode === 'days');
    document.getElementById('adv-mode-date-label').classList.toggle('selected', mode === 'date');
  });
});

// ── Status polling ────────────────────────────────────────────────────────────
async function refreshStatus() {
  try {
    const r = await fetch('/api/status');
    const s = await r.json();
    const active = s.active;
    document.getElementById('badge').textContent = active ? 'Active' : 'Inactive';
    document.getElementById('badge').className = 'badge ' + (active ? 'active' : 'inactive');
    document.getElementById('s-status').textContent = active ? 'Active' : 'Inactive';
    document.getElementById('s-status').className = 'status-cell-val' + (active ? ' active' : '');
    document.getElementById('s-date').textContent = s.sandboxDate ?? '—';
    document.getElementById('s-started').textContent = s.startedAt
      ? new Date(s.startedAt).toLocaleString(undefined, { dateStyle: 'short', timeStyle: 'short' })
      : '—';
    document.getElementById('s-members').textContent = active ? s.memberCount + ' accounts' : '—';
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
</script>
</body>
</html>`;

// ── HTTP server ───────────────────────────────────────────────────────────────

const VALID_COMMANDS = new Set(['start', 'advance', 'seed', 'end']);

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
