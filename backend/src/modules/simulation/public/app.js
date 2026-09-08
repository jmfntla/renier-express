(() => {
  'use strict';
  let token = null;
  let pollTimer = null;
  let activeRunId = null;

  const $ = (id) => document.getElementById(id);

  async function api(path, options = {}) {
    const response = await fetch('/simulation' + path, {
      ...options,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: 'Bearer ' + token } : {}),
        ...(options.headers || {}),
      },
    });
    const text = await response.text();
    let body;
    try { body = text ? JSON.parse(text) : {}; } catch { body = { raw: text }; }
    if (!response.ok) {
      throw new Error(body?.message || body?.error || ('HTTP ' + response.status));
    }
    // The global TransformInterceptor wraps successful payloads in `data`.
    return body && typeof body === 'object' && 'data' in body ? body.data : body;
  }

  // ---------------------------------------------------------------- login --
  $('loginBtn').addEventListener('click', async () => {
    $('loginErr').textContent = '';
    try {
      const response = await fetch('/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email: $('email').value.trim(),
          password: $('password').value,
        }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body?.message || 'Sign in failed');
      const payload = body.data ?? body;
      token = payload.token || payload.accessToken || payload.access_token;
      if (!token) throw new Error('No token in the login response');
      $('login').style.display = 'none';
      $('app').style.display = 'block';
      start();
    } catch (error) {
      $('loginErr').textContent = error.message;
    }
  });

  $('signOut').addEventListener('click', () => {
    token = null;
    clearInterval(pollTimer);
    $('app').style.display = 'none';
    $('login').style.display = 'block';
  });

  // ---------------------------------------------------------------- clock --
  function renderClock(state) {
    $('realNow').textContent = new Date(state.realNow).toLocaleString();
    $('simNow').textContent = new Date(state.simulatedNow).toLocaleString();
    $('drift').textContent = state.offsetLabel;
    const chip = $('railClock');
    if (state.offsetMs === 0) {
      chip.className = 'chip ok';
      chip.textContent = 'clock: real time';
      $('clockWho').textContent = '';
    } else {
      chip.className = 'chip hot';
      chip.textContent = 'SIMULATED CLOCK ' + state.offsetLabel;
      $('clockWho').textContent = state.changedBy
        ? 'Clock moved by ' + state.changedBy + (state.changedAt
            ? ' at ' + new Date(state.changedAt).toLocaleString() : '')
        : '';
    }
  }

  function renderCatchUp(results) {
    if (!results || results.length === 0) {
      $('catchUp').textContent = 'Clock moved. No catch-up handlers registered.';
      return;
    }
    $('catchUp').textContent = results
      .map((r) => (r.ok ? '✓ ' : '✗ ') + r.name + (r.detail ? ' — ' + r.detail : ''))
      .join('\n');
  }

  document.querySelectorAll('[data-adv]').forEach((button) => {
    button.addEventListener('click', async () => {
      button.disabled = true;
      try {
        const result = await api('/clock/advance', {
          method: 'POST',
          body: button.dataset.adv,
        });
        renderClock(result);
        renderCatchUp(result.caughtUp);
        refreshState();
      } catch (error) {
        $('catchUp').textContent = 'Error: ' + error.message;
      } finally {
        button.disabled = false;
      }
    });
  });

  $('setBtn').addEventListener('click', async () => {
    if (!$('absTarget').value) return;
    // The input is naive local time; treat it as Philippine wall clock.
    const result = await api('/clock/set', {
      method: 'POST',
      body: JSON.stringify({ target: $('absTarget').value + ':00+08:00' }),
    });
    renderClock(result);
    renderCatchUp(result.caughtUp);
    refreshState();
  });

  $('resetBtn').addEventListener('click', async () => {
    const result = await api('/clock/reset', { method: 'POST' });
    renderClock(result);
    renderCatchUp(result.caughtUp);
    refreshState();
  });

  $('tickBtn').addEventListener('click', async () => {
    const result = await api('/tick', { method: 'POST' });
    renderCatchUp(result.caughtUp);
    refreshState();
  });

  // ----------------------------------------------------------------- runs --
  $('runBtn').addEventListener('click', async () => {
    const tag = $('tag').value.trim();
    if (!tag) { $('runLog').textContent = 'Enter a run tag first.'; return; }
    $('runBtn').disabled = true;
    try {
      const run = await api('/runs', {
        method: 'POST',
        body: JSON.stringify({
          tag,
          dryRun: $('dryRun').checked,
          seed: Number($('seed').value),
          daysBack: Number($('daysBack').value),
          daysForward: Number($('daysForward').value),
          memberCount: Number($('members').value),
          ordersPerDay: Number($('perDay').value),
        }),
      });
      activeRunId = run.id;
      $('railTag').textContent = 'tag: ' + tag;
      pollRun();
    } catch (error) {
      $('runLog').textContent = 'Error: ' + error.message;
    } finally {
      $('runBtn').disabled = false;
    }
  });

  async function pollRun() {
    if (!activeRunId) return;
    try {
      const run = await api('/runs/' + activeRunId);
      const counts = Object.entries(run.counts || {})
        .map(([key, value]) => key + '=' + value).join('  ');
      $('runLog').textContent =
        '[' + run.status + '] tag=' + run.tag + ' seed=' + run.seed +
        (run.dryRun ? ' (dry run)' : '') + '\n' +
        (counts ? counts + '\n' : '') + '\n' +
        run.events.map((e) =>
          new Date(e.at).toLocaleTimeString() + '  ' +
          (e.level === 'info' ? ' ' : e.level === 'warn' ? '!' : 'x') + '  ' +
          e.message).join('\n');
      $('runLog').scrollTop = $('runLog').scrollHeight;
      if (run.status === 'running') {
        setTimeout(pollRun, 1200);
      } else {
        refreshState();
        refreshActors();
      }
    } catch (error) {
      $('runLog').textContent += '\nPolling stopped: ' + error.message;
    }
  }

  $('teardownBtn').addEventListener('click', async () => {
    const tag = $('tag').value.trim();
    const typed = window.prompt(
      'Delete every row tagged "' + tag + '".\n' +
      'This cannot be undone. Type the tag to confirm:');
    if (typed !== tag) { return; }
    try {
      const result = await api('/teardown', {
        method: 'POST',
        body: JSON.stringify({ tag, confirmTag: typed }),
      });
      $('runLog').textContent =
        'Torn down "' + result.tag + '" — ' + result.total + ' row(s) deleted\n\n' +
        Object.entries(result.counts)
          .filter(([, n]) => n > 0)
          .map(([table, n]) => '  ' + table + ': ' + n).join('\n');
      refreshState();
      refreshActors();
    } catch (error) {
      $('runLog').textContent = 'Teardown failed: ' + error.message;
    }
  });

  // ---------------------------------------------------------------- state --
  async function refreshState() {
    try {
      const state = await api('/state');
      renderClock(state.clock);
      $('simDate').textContent = state.simulatedToday;
      $('railMode').textContent = 'store: ' + state.persistence;
      $('railDb').textContent = 'db: ' + state.databaseHost;

      $('statuses').innerHTML = Object.entries(state.orders.byStatus)
        .sort((a, b) => b[1] - a[1])
        .map(([status, n]) =>
          '<span>' + status + ' <b>' + n + '</b></span>').join('')
        || '<span>no orders yet</span>';

      $('riders').innerHTML = state.riders.map((rider) =>
        '<tr><td>' + esc(rider.name) + '</td><td>' +
        esc(rider.coverageZone.join(', ')) + '</td><td>' +
        (rider.isAvailable ? 'yes' : 'no') + '</td><td class="num">' +
        rider.batchesToday + '</td></tr>').join('')
        || '<tr><td colspan="4">No riders yet — run a scenario.</td></tr>';

      const tags = Object.entries(state.orders.byTag)
        .map(([tag, n]) => tag + ' (' + n + ')').join(', ');
      $('stateSummary').textContent =
        state.orders.total + ' orders total · ' + state.batchesToday +
        ' batch(es) on ' + state.simulatedToday + ' · ' +
        state.pendingApprovals + ' pending approval(s) · by tag: ' + tags;
    } catch (error) {
      $('stateSummary').textContent = 'State unavailable: ' + error.message;
    }
  }

  async function refreshActors() {
    try {
      const actors = await api('/actors');
      $('actors').innerHTML = actors.map((actor) =>
        '<tr><td>' + actor.role + '</td><td>' + esc(actor.name) + '</td><td><code>' +
        esc(actor.email) + '</code></td><td><code>' + esc(actor.password) +
        '</code></td><td>' + actor.registrationStatus + '</td><td>' +
        esc(actor.testRunId || '—') + '</td></tr>').join('')
        || '<tr><td colspan="6">No seeded accounts yet.</td></tr>';
    } catch { /* the table simply stays empty */ }
  }

  function esc(value) {
    return String(value).replace(/[&<>"']/g, (character) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[character]);
  }

  function start() {
    refreshState();
    refreshActors();
    pollTimer = setInterval(refreshState, 5000);
  }
})();
