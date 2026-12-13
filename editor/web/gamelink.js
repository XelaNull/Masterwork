// Domesday game link: the status pill in the top bar and the panel behind it. The link is the Masterwork mod
// inside the game (its folder there is DomesdayBridge); through it Domesday can capture a map's imagery, roads and
// rivers, and apply values the save cannot hold, such as retinue experience.
// Domesday works without the mod and never installs it: the mod has its own Install.cmd. The one thing this panel
// writes for the mod is the switch "Start with the game" (the mod's editor_location.txt; game\BRIDGE_PROTOCOL.md).
const GameLink = {
  MOD_PAGE: 'https://github.com/XelaNull/Masterwork',     // where the mod is to be had
  st: null,             // last /api/game/status answer
  supported: null,      // false when the running program has no game link at all
  timer: 0, busy: false, panel: null,

  // { text, tone: 'off' | 'idle' | 'on', tip }
  label() {
    const s = this.st;
    if (this.supported === false) return { text: 'Game link', tone: 'off', tip: 'Not available in the Domesday program that is running. Start Domesday again to update it.' };
    if (!s) return { text: 'Game link', tone: 'off', tip: 'Checking…' };
    if (!s.found) return { text: 'Game not found', tone: 'off', tip: 'Manor Lords was not found on this computer' };
    if (!s.modInstalled) return { text: 'Mod not installed', tone: 'off', tip: 'The mod is not installed. Saves can still be opened and edited.' };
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
    // link: what the pill and the other pages go by; rest: what only the open panel shows besides
    const link = s => s ? [s.found, s.modInstalled, s.alive, s.level].join('|') : '';
    const rest = s => s ? s.ue4ss + '|' + JSON.stringify(s.withGame || null) : '';
    const before = link(this.st), beforeRest = rest(this.st), was = this.supported;
    try { this.st = await D.api.get('/api/game/status'); this.supported = true; }
    catch (e) { if (e.status === 404) { this.supported = false; this.st = null; } }
    const changed = before !== link(this.st) || was !== this.supported;
    if (changed) {
      this.renderPill(); D.emit('gamelink');
      // a newer program appeared under an open page: ask again for the map data it can now serve
      if (was === false && this.supported && D.world) MapData.load(D.world.meta.level, true);
    }
    if ((changed || beforeRest !== rest(this.st)) && this.panel && !this.busy) this.fill();
    this.timer = setTimeout(() => this.poll(), this.supported === false ? 30000 : this.st && this.st.alive ? 4000 : 7000);
  },

  open() {
    this.panel = h('div', { class: 'gamelink' });
    D.dialog({ title: 'Game link', cls: 'medium', lead: 'Connects Domesday to the running game through the Masterwork mod, so it can take a picture of a map from above, learn its roads and rivers, and apply values a save cannot hold. Saves open and are edited without it.', body: this.panel, onClose: () => { this.panel = null; }, foot: [h('button', { onclick: () => D.closeModal() }, 'Close')] });
    this.fill(); this.poll();
  },
  fill() {
    const el = this.panel; if (!el) return;
    el.innerHTML = '';
    const s = this.st, l = this.label();
    if (this.supported === false) { el.append(UI.note('The Domesday program that is running is older than this page and has no game link. Close its window and start Domesday again.', 'warn')); return; }
    if (!s) { el.append(UI.spinner('Looking for the game…')); return; }
    const row = (ok, title, text, action) => h('div', { class: 'gl-row' }, h('span', { class: 'gl-state ' + (ok ? 'ok' : 'no') }, icon(ok ? 'check' : 'minus', 14)), h('div', { class: 'grow' }, h('div', { class: 'gl-title' }, title), text ? h('div', { class: 'dim' }, text) : null), action || null);
    el.append(h('div', { class: 'gl-status ' + l.tone }, h('i', { class: 'dot' }), h('b', null, l.text), h('span', { class: 'dim' }, l.tip)),
      h('div', { class: 'gl-rows' },
        row(s.found, 'Manor Lords', s.found ? s.dir : 'Not found. Set "gameDir" in data\\settings.json beside the Domesday program.'),
        row(s.ue4ss, 'UE4SS script loader', s.ue4ss ? 'Found in the game folder.' : 'Not in the game folder yet. The mod’s Install.cmd puts it in.'),
        row(s.modInstalled, 'Masterwork mod', s.modInstalled ? 'Installed. It reloads its scripts by itself.' : 'Not installed.'),
        row(s.alive, 'Running game', s.alive ? 'Answering' + (s.level ? ', with ' + D.levelName(s.level) + ' loaded.' : '.') : s.modInstalled ? 'No answer. Start Manor Lords and load a save' + (s.ageSec != null ? ' (last heard ' + this.ago(s.ageSec) + ').' : '.') : 'Needs the mod.'),
        s.modInstalled ? this.withGameRow(row, s.withGame) : null));
    // no mod: say so, and how to get it. Domesday never installs it.
    if (s.found && !s.modInstalled) el.append(UI.note(['The mod is not installed. Domesday opens and edits saves without it. Map capture, the Mod page and the live records need the mod. To install it, double-click ',
      h('b', null, 'Install.cmd'), ' in the Masterwork folder you downloaded (from ', h('a', { href: this.MOD_PAGE, target: '_blank', rel: 'noopener' }, this.MOD_PAGE.replace('https://', '')), '), then start Manor Lords.']));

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
    if (s.raw) el.append(h('details', { class: 'gl-raw' }, h('summary', null, 'Technical details'), h('pre', null, s.raw)));
  },
  ago(sec) { return sec < 90 ? Math.round(sec) + ' s ago' : sec < 5400 ? Math.round(sec / 60) + ' min ago' : sec < 172800 ? Math.round(sec / 3600) + ' h ago' : Math.round(sec / 86400) + ' days ago'; },

  // The switch "Start with the game", shown when the mod is installed. On: the mod's folder holds a small file that
  // says where this editor is, and the mod's part "Editor at start-up" offers the editor as the game starts.
  // wg: { on, here, exe, exeFound, can, why } from /api/game/status; missing when the running program is older.
  withGameRow(row, wg) {
    const title = 'Start with the game';
    if (!wg) return row(false, title, 'The Domesday program that is running is older than this page and cannot do this yet. Close its window and start Domesday again.');
    const text = wg.on
      ? (wg.here ? 'On. When Manor Lords starts, a small window offers to open Domesday. Nothing happens while the part “Editor at start-up” is switched off on the game’s Mods page.'
        : wg.exeFound ? 'On, for another copy of Domesday: ' + wg.exe + '. Switch it off and on again to use this copy.'
          : 'On, but Domesday is no longer at ' + wg.exe + '. Switch it off and on again to use this copy.')
      : wg.can ? 'Off. Switch it on, and a small window offers to open Domesday each time Manor Lords starts.'
        : 'Off. ' + wg.why;
    const box = UI.check('On', wg.on, v => this.setWithGame(v, box), { disabled: !wg.on && !wg.can });
    return row(wg.on, title, text, box);
  },
  async setWithGame(on, box) {
    const input = box.querySelector('input'); input.disabled = true;
    try {
      const r = await D.api.post('/api/game/startwithgame', { on });
      if (r.status) this.st = r.status;
      D.toast((r.msg || 'Done') + (on && this.st && this.st.alive ? '. The game is running, so its window may open within a minute.' : '.'), 'ok');
    }
    catch (e) { D.toast(D.friendly(e), 'err'); }
    this.renderPill();
    // a capture is drawing its progress in the panel: leave the panel, put only the switch right
    if (this.busy) { const wg = this.st && this.st.withGame; input.checked = !!(wg && wg.on); input.disabled = false; }
    else this.fill();
    this.poll();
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
