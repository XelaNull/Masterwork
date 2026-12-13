// Domesday game link: the status pill in the top bar and the panel behind it. The link is a small script mod
// (DomesdayBridge) inside the game; through it Domesday can capture a map's imagery, roads and rivers, and
// apply values the save cannot hold, such as retinue experience.
const GameLink = {
  st: null,             // last /api/game/status answer
  supported: null,      // false when the running program has no game link at all
  timer: 0, busy: false, panel: null,

  // { text, tone: 'off' | 'idle' | 'on', tip }
  label() {
    const s = this.st;
    if (this.supported === false) return { text: 'Game link', tone: 'off', tip: 'Not available in the Domesday program that is running. Start Domesday again to update it.' };
    if (!s) return { text: 'Game link', tone: 'off', tip: 'Checking…' };
    if (!s.found) return { text: 'Game not found', tone: 'off', tip: 'Manor Lords was not found on this computer' };
    if (!s.modInstalled) return { text: 'Not installed', tone: 'off', tip: 'The game link mod is not installed yet' };
    if (!s.alive) return { text: 'Game not running', tone: 'idle', tip: 'The mod is installed. Start Manor Lords and load a save to connect.' };
    return { text: s.level ? 'Connected · ' + D.levelName(s.level) : 'Connected', tone: 'on', tip: 'The running game is connected' };
  },
  renderPill() {
    const b = $('#btnLink'); if (!b) return;
    const l = this.label();
    b.className = 'pill ' + l.tone; b.innerHTML = '';
    b.append(h('i', { class: 'dot' }), icon('plug', 15), h('span', { class: 'pill-text' }, l.text));
    b.setAttribute('data-tip', 'Game link: ' + l.tip); b.setAttribute('aria-label', 'Game link: ' + l.text);
  },
  async poll() {
    clearTimeout(this.timer);
    const before = this.st ? [this.st.found, this.st.modInstalled, this.st.alive, this.st.level].join('|') : '', was = this.supported;
    try { this.st = await D.api.get('/api/game/status'); this.supported = true; }
    catch (e) { if (e.status === 404) { this.supported = false; this.st = null; } }
    const after = this.st ? [this.st.found, this.st.modInstalled, this.st.alive, this.st.level].join('|') : '';
    if (before !== after || was !== this.supported) {
      this.renderPill(); D.emit('gamelink');
      if (this.panel && !this.busy) this.fill();
      // a newer program appeared under an open page: ask again for the map data it can now serve
      if (was === false && this.supported && D.world) MapData.load(D.world.meta.level, true);
    }
    this.timer = setTimeout(() => this.poll(), this.supported === false ? 30000 : this.st && this.st.alive ? 4000 : 7000);
  },

  open() {
    this.panel = h('div', { class: 'gamelink' });
    D.dialog({ title: 'Game link', cls: 'medium', lead: 'Connects Domesday to the running game through a small script mod, so it can take a picture of a map from above, learn its roads and rivers, and apply values a save cannot hold.', body: this.panel, onClose: () => { this.panel = null; }, foot: [h('button', { onclick: () => D.closeModal() }, 'Close')] });
    this.fill(); this.poll();
  },
  fill() {
    const el = this.panel; if (!el) return;
    el.innerHTML = '';
    const s = this.st, l = this.label();
    if (this.supported === false) { el.append(UI.note('The Domesday program that is running is older than this page and has no game link. Close its window and start Domesday again.', 'warn')); return; }
    if (!s) { el.append(UI.spinner('Looking for the game…')); return; }
    const row = (ok, title, text, action) => h('div', { class: 'gl-row' }, h('span', { class: 'gl-state ' + (ok ? 'ok' : 'no') }, icon(ok ? 'check' : 'minus', 14)), h('div', { class: 'grow' }, h('div', { class: 'gl-title' }, title), text ? h('div', { class: 'dim' }, text) : null), action || null);
    const installBtn = h('button', { class: s.modInstalled ? 'small' : 'primary', disabled: !s.found, onclick: () => this.install(installBtn) }, s.modInstalled ? 'Reinstall' : 'Install the mod');
    el.append(h('div', { class: 'gl-status ' + l.tone }, h('i', { class: 'dot' }), h('b', null, l.text), h('span', { class: 'dim' }, l.tip)),
      h('div', { class: 'gl-rows' },
        row(s.found, 'Manor Lords', s.found ? s.dir : 'Not found. Set "gameDir" in data\\settings.json beside the Domesday program.'),
        row(s.ue4ss, 'UE4SS script loader', s.ue4ss ? 'Found in the game folder.' : 'Not found in the game folder. The mod needs UE4SS (the usual loader for Manor Lords script mods) installed first.'),
        row(s.modInstalled, 'Domesday mod', s.modInstalled ? 'Installed. It reloads its scripts by itself.' : 'Copies a few script files into the game’s Mods folder and switches them on. The game must be restarted to load it.', installBtn),
        row(s.alive, 'Running game', s.alive ? 'Answering' + (s.level ? ', with ' + D.levelName(s.level) + ' loaded.' : '.') : s.modInstalled ? 'No answer. Start Manor Lords and load a save' + (s.ageSec != null ? ' (last heard ' + this.ago(s.ageSec) + ').' : '.') : 'Install the mod first.')));

    // capture
    const openLevel = D.world ? D.world.meta.level : null, same = s.level && openLevel && s.level.toLowerCase() === openLevel.toLowerCase();
    const have = MapData.ortho && MapData.level === openLevel;
    const progress = h('div', { class: 'gl-progress hidden' });
    const btn = h('button', { class: 'primary', disabled: !s.alive || this.busy, onclick: () => this.capture(btn, progress) }, icon('camera'), 'Capture this map from the running game');
    put(el, h('h3', null, 'Map capture'),
      h('p', null, 'Photographs the map from above and records its roads, river, region borders and heights. ', h('b', null, 'The map that is loaded in the game right now is the one captured'), '. It takes about half a minute, and the game’s camera moves while it works.'),
      s.alive && openLevel && !same ? UI.note('The game has ' + D.levelName(s.level || 'another map') + ' loaded, but the save open here is on ' + D.levelName(openLevel) + '. The capture will be stored for ' + D.levelName(s.level || 'that map') + '.', 'warn') : null,
      h('div', { class: 'row' }, btn, h('span', { class: 'dim' }, have ? 'Imagery for ' + D.levelName(openLevel) + ' is already stored; capturing again replaces it.' : openLevel ? 'No imagery stored for ' + D.levelName(openLevel) + ' yet.' : '')),
      progress);
    if (this.installOutput) el.append(h('details', { class: 'gl-raw' }, h('summary', null, 'What the installer did'), h('pre', null, this.installOutput)));
    if (s.raw) el.append(h('details', { class: 'gl-raw' }, h('summary', null, 'Technical details'), h('pre', null, s.raw)));
  },
  ago(sec) { return sec < 90 ? Math.round(sec) + ' s ago' : sec < 5400 ? Math.round(sec / 60) + ' min ago' : sec < 172800 ? Math.round(sec / 3600) + ' h ago' : Math.round(sec / 86400) + ' days ago'; },

  async install(btn) {
    btn.disabled = true;
    try {
      const r = await D.api.post('/api/game/install');
      D.toast(r.msg || 'Installed', r.ok === false ? 'err' : 'ok'); if (r.status) this.st = r.status;
      this.installOutput = r.output || null;
    }
    catch (e) { D.toast(D.friendly(e), 'err'); }
    this.renderPill(); this.fill(); this.poll();
  },

  // start the capture in the game, follow its progress, import the result, reload the map data
  async capture(btn, box) {
    if (this.busy) return;
    this.busy = true; btn.disabled = true; box.classList.remove('hidden');
    const say = (text, kind) => { box.innerHTML = ''; box.className = 'gl-progress ' + (kind || ''); box.append(kind === 'ok' ? icon('check', 16) : kind === 'bad' ? icon('warning', 16) : h('span', { class: 'spin' }), h('span', null, text)); };
    try {
      say('Asking the game to start…');
      const t0 = Date.now();
      const r = await D.api.post('/api/game/run', { cmd: 'survey', args: { tiles: 4, px: 2048 }, timeoutMs: 20000 });
      const res = r.result && typeof r.result === 'object' ? r.result : {};
      if (!r.ok) throw new Error((r.output || '').trim() || (typeof r.result === 'string' ? r.result : '') || 'the game refused the request');
      const summary = await this.follow(res.job || 'survey', t0, say);
      const msg = await this.importLevel(res.level || (this.st && this.st.level), say);
      say([summary, msg, D.world && MapData.ortho ? 'The map now shows the game’s own imagery.' : ''].filter(Boolean).join(' '), 'ok');
      D.toast('Map captured from the game', 'ok');
    } catch (e) { say(D.friendly(e), 'bad'); }
    this.busy = false; btn.disabled = !(this.st && this.st.alive);
  },
  // waits for a job in the game to finish, reporting its last line as progress; returns its closing summary
  async follow(job, t0, say, anyAge) {
    const sleep = ms => new Promise(r => setTimeout(r, ms));
    for (; ;) {
      await sleep(1000);
      const secs = (Date.now() - t0) / 1000, j = await D.api.get('/api/game/job?name=' + encodeURIComponent(job));
      const lines = String(j.text || '').trim().split('\n'), last = lines[lines.length - 1] || '';
      const fresh = anyAge || j.ageSec == null || j.ageSec < secs + 5;      // ignore what an earlier run left behind
      const err = lines.find(l => /^ERR/.test(l));
      if (fresh && (j.state === 'error' || err)) throw new Error((err || lines[0]).replace(/^ERR\s*/, '') || 'the capture failed in the game');
      if (fresh && (j.state === 'done' || /^DONE/.test(last))) return last.replace(/^DONE\s*/, '').replace(/^(\w+): /, (q, lv) => D.levelName(lv) + ': ').replace(/(.)$/, '$1.');
      say((fresh && last ? last : 'Working…') + '  (' + Math.round(secs) + ' s)');
      if (secs > 420) throw new Error('the capture did not finish within seven minutes');
    }
  },
  // brings what the game captured into Domesday and reloads the map layers from it
  async importLevel(level, say) {
    say('Bringing the pictures and the survey into Domesday…');
    const imp = await D.api.post('/api/game/import', { level });
    if (D.world) { await MapData.load(D.world.meta.level, true); if (MapData.ortho) { Atlas.prefs.base = 'imagery'; Atlas.savePrefs(); if (Atlas.mounted) Atlas.draw(); } }
    return imp.msg || '';
  }
};
