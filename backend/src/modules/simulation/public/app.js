(() => {
  'use strict';
  let token = null;
  let pollTimer = null;
  let activeRunId = null;
  let openRestorePoint = null;
  // Keeps the 5s state poll from re-enabling the restore-point buttons
  // underneath a rollback that is still running. The endpoint refuses a second
  // one anyway, but an error toast is a worse answer than a disabled button.
  let restoreInFlight = false;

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

  // Each of these reports its own failure. An unhandled rejection here looks
  // exactly like a button that does nothing, which is the hardest kind of
  // breakage to diagnose from the outside.
  $('setBtn').addEventListener('click', async () => {
    if (!$('absTarget').value) {
      $('catchUp').textContent = 'Pick a date and time first.';
      return;
    }
    try {
      // The input is naive local time; treat it as Philippine wall clock.
      const result = await api('/clock/set', {
        method: 'POST',
        body: JSON.stringify({ target: $('absTarget').value + ':00+08:00' }),
      });
      renderClock(result);
      renderCatchUp(result.caughtUp);
      refreshState();
    } catch (error) {
      $('catchUp').textContent = 'Error: ' + error.message;
    }
  });

  $('resetBtn').addEventListener('click', async () => {
    try {
      const result = await api('/clock/reset', { method: 'POST' });
      renderClock(result);
      renderCatchUp(result.caughtUp);
      refreshState();
    } catch (error) {
      $('catchUp').textContent = 'Error: ' + error.message;
    }
  });

  $('tickBtn').addEventListener('click', async () => {
    try {
      const result = await api('/tick', { method: 'POST' });
      renderCatchUp(result.caughtUp);
      refreshState();
    } catch (error) {
      $('catchUp').textContent = 'Error: ' + error.message;
    }
  });

  // -------------------------------------------------------- restore points --
  function renderRestorePoint(point) {
    openRestorePoint = point || null;
    const chip = $('railRp');
    const hasOpen = !!openRestorePoint;
    $('rpRollbackBtn').disabled = !hasOpen || restoreInFlight;
    $('rpReleaseBtn').disabled = !hasOpen || restoreInFlight;
    $('rpStartBtn').disabled = hasOpen || restoreInFlight;

    if (!hasOpen) {
      chip.className = 'chip';
      chip.textContent = 'restore point: none';
      $('rpStatus').textContent =
        'No restore point open. Nothing is being recorded, so nothing can be ' +
        'rolled back.';
      return;
    }
    chip.className = 'chip hot';
    chip.textContent =
      'RECORDING · ' + openRestorePoint.journaledRows + ' change(s)';
    $('rpStatus').textContent =
      'Recording since ' + new Date(openRestorePoint.openedAt).toLocaleString() +
      ' — "' + openRestorePoint.label + '" opened by ' +
      (openRestorePoint.openedBy || 'unknown') + '. ' +
      openRestorePoint.journaledRows + ' row change(s) can be undone.';
  }

  async function refreshRestorePoints() {
    try {
      const points = await api('/restore-points');
      $('rpList').innerHTML = points.map((point) =>
        '<tr><td>' + esc(point.label) + '</td><td>' +
        (point.status === 'open' ? '<b>open</b>' : esc(point.status)) +
        '</td><td>' + new Date(point.openedAt).toLocaleString() + '</td><td>' +
        esc(point.openedBy || '—') + '</td><td class="num">' +
        (point.status === 'open'
          ? point.journaledRows
          : point.revertedRows ?? '—') +
        '</td></tr>').join('')
        || '<tr><td colspan="5">No restore point has been opened yet.</td></tr>';
    } catch (error) {
      $('rpList').innerHTML =
        '<tr><td colspan="5">Unavailable: ' + esc(error.message) + '</td></tr>';
    }
  }

  async function startRestorePoint(label) {
    const point = await api('/restore-points', {
      method: 'POST',
      body: JSON.stringify({ label }),
    });
    renderRestorePoint(point);
    refreshRestorePoints();
    return point;
  }

  $('rpStartBtn').addEventListener('click', async () => {
    const label = $('rpLabel').value.trim();
    if (label.length < 3) {
      $('rpStatus').textContent = 'Give the restore point a label first.';
      return;
    }
    $('rpStartBtn').disabled = true;
    try {
      await startRestorePoint(label);
    } catch (error) {
      $('rpStatus').textContent =
        'Could not open a restore point: ' + error.message;
      $('rpStartBtn').disabled = false;
    }
  });

  $('rpRollbackBtn').addEventListener('click', async () => {
    if (!openRestorePoint) return;
    const label = openRestorePoint.label;
    const typed = window.prompt(
      'Roll the database back to "' + label + '".\n\n' +
      openRestorePoint.journaledRows + ' row change(s) made since it opened ' +
      'will be undone — including anything done by hand in the app.\n\n' +
      'Type the label to confirm:');
    if (typed !== label) { return; }
    restoreInFlight = true;
    $('rpRollbackBtn').disabled = true;
    $('rpStatus').textContent = 'Rolling back…';
    try {
      const result = await api(
        '/restore-points/' + openRestorePoint.id + '/rollback',
        { method: 'POST', body: JSON.stringify({ confirmLabel: typed }) });
      const counts = Object.entries(result.counts || {})
        .sort((a, b) => b[1] - a[1])
        .map(([table, n]) => '  ' + table + ': ' + n).join('\n');
      $('runLog').textContent =
        'Rolled back to "' + label + '" — ' + result.reverted +
        ' row change(s) reverted\n\n' + counts +
        (result.foreignKeysSuspended === false
          ? '\n\nNote: foreign-key triggers could not be suspended (the ' +
            'database role is not a superuser). Verify the restored state.'
          : '');
      restoreInFlight = false;
      renderRestorePoint(null);
      refreshRestorePoints();
      refreshState();
      refreshActors();
    } catch (error) {
      restoreInFlight = false;
      $('rpStatus').textContent = 'Rollback failed: ' + error.message;
      $('rpRollbackBtn').disabled = false;
    }
  });

  $('rpReleaseBtn').addEventListener('click', async () => {
    if (!openRestorePoint) return;
    const label = openRestorePoint.label;
    if (!window.confirm(
      'Close "' + label + '" and KEEP every change made since it opened?\n\n' +
      'The recording is discarded, so this cannot be rolled back afterwards.')) {
      return;
    }
    restoreInFlight = true;
    $('rpReleaseBtn').disabled = true;
    try {
      const result = await api(
        '/restore-points/' + openRestorePoint.id + '/release',
        { method: 'POST' });
      restoreInFlight = false;
      $('runLog').textContent =
        'Released "' + label + '" — ' + result.discarded +
        ' recorded change(s) discarded. The data stands as it is.';
      renderRestorePoint(null);
      refreshRestorePoints();
    } catch (error) {
      restoreInFlight = false;
      $('rpStatus').textContent = 'Could not release: ' + error.message;
      $('rpReleaseBtn').disabled = false;
    }
  });

  // ----------------------------------------------------------------- runs --
  $('runBtn').addEventListener('click', async () => {
    const tag = $('tag').value.trim();
    if (!tag) { $('runLog').textContent = 'Enter a run tag first.'; return; }
    const visibility = $('visibility').value;
    const dryRun = $('dryRun').checked;
    $('runBtn').disabled = true;
    try {
      // Live rows are untagged, so teardown cannot find them afterwards. The
      // restore point is the only undo they have, so open one here rather than
      // letting the run start with no way back.
      if (visibility === 'live' && !dryRun && !openRestorePoint) {
        const label = 'seed ' + tag;
        if (!window.confirm(
          'Live rows are written untagged so the admin app can see them, ' +
          'which means teardown by tag will not remove them.\n\n' +
          'Open a restore point "' + label + '" first so this run can be ' +
          'rolled back?')) {
          $('runLog').textContent =
            'Cancelled. Either open a restore point, or switch Visibility to ' +
            'Tagged so teardown can remove the run.';
          return;
        }
        $('rpLabel').value = label;
        await startRestorePoint(label);
      }

      const run = await api('/runs', {
        method: 'POST',
        body: JSON.stringify({
          tag,
          visibility,
          dryRun,
          seed: Number($('seed').value),
          daysBack: Number($('daysBack').value),
          daysForward: Number($('daysForward').value),
          memberCount: Number($('members').value),
          ordersPerDay: Number($('perDay').value),
          // Left out when blank so the server default applies, rather than
          // Number('') quietly asking for 0% Metro Manila.
          ...($('metroShare').value.trim() === ''
            ? {}
            : { metroSharePercent: Number($('metroShare').value) }),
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

  function renderSeedNote() {
    $('seedNote').textContent = $('visibility').value === 'live'
      ? 'Live: rows are written untagged, so they show up in the admin app, ' +
        'Swagger and the reports exactly like real ones. Teardown by tag will ' +
        'not match them — undo the run by rolling back a restore point.'
      : 'Tagged: every row carries the run tag, which is what teardown ' +
        'deletes — but it also hides the rows from the admin app, Swagger and ' +
        'the reports, which only ever read untagged rows. A tagged run that ' +
        'reports 168 orders shows as 0 in the app. Use Live to see them.';
  }
  $('visibility').addEventListener('change', renderSeedNote);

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
      renderRestorePoint(state.restorePoint);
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
      const hidden = state.orders.hiddenByTag || 0;
      $('stateSummary').textContent =
        state.orders.total + ' orders total · ' + state.batchesToday +
        ' batch(es) on ' + state.simulatedToday + ' · ' +
        state.pendingApprovals + ' pending approval(s) · by tag: ' + tags +
        (hidden > 0
          ? ' — ' + hidden + ' of these carry a run tag and are therefore ' +
            'INVISIBLE to the admin app, Swagger and the reports. Seed with ' +
            'Visibility: Live if you want to see seeded data in the app.'
          : '');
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
    renderSeedNote();
    refreshState();
    refreshActors();
    refreshRestorePoints();
    pollTimer = setInterval(refreshState, 5000);
  }
})();
