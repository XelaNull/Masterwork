// Domesday Mod page: what the game mod is doing in the running game, and the dials to tune it.
// Everything goes through the game link, with three of the mod's commands:
//   overview         one answer with the settings and every status report; this is the page's whole refresh
//   settings_set     change one setting (or put one back to its default)
//   settings_reset   put every setting of one feature back to its default
// Nothing on this page touches the open save. The plain-language names of the features and their settings
// live in modcatalog.js; values and defaults always come from the game.
const ModPage = (() => {
  const REFRESH_MS = 10000;     // how often the page reads the game again while it is on screen
  const SEND_DELAY_MS = 600;    // a dial waits this long after the last click, so a run of clicks is sent once
  const FIRST_WORKPLACES = 12;  // rows of the workplace table shown before "Show all"
  const RANKS = ['novice', 'apprentice', 'journeyman', 'expert', 'master'];
  const OLD_MOD = 'The mod that is running is older than this page. Run the mod’s Install.cmd again, then restart the game.';

  const S = {
    host: null,                 // the parts of the page while it is on screen
    modules: null,              // the game's settings: [ { module, settings: [ { id, key, kind, value, def, changed } ] } ]
    modulesKey: '',             // the answer they came from, to tell whether a new one differs
    settingsError: '',          // what went wrong with the settings part of the last answer
    tuningDue: false,           // a refresh found other settings: the tuning cards are redrawn once the player is not typing in them
    errors: {},                 // "feature.SETTING" (or "feature") -> what the game said when it refused a change
    waiting: new Map(),         // "feature.SETTING" -> timer of a dial that has not been sent yet
    sending: 0,                 // changes on their way to the game
    reports: {},                // report name -> { ok: true, data } or { ok: false, error }
    readAt: 0,                  // when the game last answered a refresh
    failed: null,               // { at, why } while the latest refresh got no usable answer; what was read before stays on screen
    loading: false, again: false,
    open: new Set(),            // disclosures the player has opened or closed; kept while the page is redrawn
    auto: store.get('mod.auto', true), timer: 0
  };

  // ---------- small helpers ----------
  const isObj = v => !!v && typeof v === 'object' && !Array.isArray(v);
  const obj = v => isObj(v) ? v : {};
  const list = v => Array.isArray(v) ? v : [];
  const num = v => { const x = typeof v === 'string' && v.trim() !== '' ? Number(v) : v; return typeof x === 'number' && isFinite(x) ? x : null; };
  const cap = s => { s = String(s == null ? '' : s); return s.charAt(0).toUpperCase() + s.slice(1); };
  const sentence = s => { s = cap(String(s || '').trim()); return /[.!?]$/.test(s) ? s : s + '.'; };
  const count = (n, one, many) => fmt(n) + ' ' + (n === 1 ? one : many || one + 's');
  const clock = t => new Date(t).toLocaleTimeString('en-GB');
  // "storehouse_lv2" -> "Storehouse, level 2", "CommunalOven" -> "Communal oven", "in_love" -> "In love"
  const pretty = s => cap(String(s == null ? '' : s).replace(/_lv(\d+)$/i, ', level $1').replace(/_/g, ' ').replace(/([a-z])([A-Z])/g, '$1 $2').trim().toLowerCase());
  // the mod's reports are worded for its developer; swap those words for the page's
  const plain = s => String(s == null ? '' : s).replace(/\bthis module\b/gi, 'the mod').replace(/\bmodules?\b/gi, 'feature').replace(/\bstewardship\b/gi, 'the mod')
    .replace(/\bthe ledger\b/gi, 'the records').replace(/\bthe player\b/g, 'you').replace(/\s*->\s*/g, ' to ').replace(/\b1 battles\b/g, '1 battle');
  // a number with at least `d` decimals, and up to two more when it needs them: 0.37 stays 0.37, 30 stays 30
  const tidy = (v, d) => { for (let k = d; k < d + 2; k++) if (Math.abs(Number(v.toFixed(k)) - v) < 1e-9) return v.toFixed(k); return String(Number(v.toFixed(d + 2))); };
  const decimalsOf = step => (String(step).split('.')[1] || '').length;
  const withUnit = (text, unit) => !unit ? text : unit === '%' ? text + '%' : text + ' ' + unit;

  const alive = () => !!(GameLink.st && GameLink.st.alive);
  const onScreen = () => !!S.host && D.view === 'mod' && document.body.contains(S.host.page);
  const featureOf = name => MOD_CATALOG.find(f => f.module === name);
  // what a setting is set to, as last read from the game; undefined when the game did not list it
  const setting = (module, key) => { const mo = list(S.modules).find(m => m.module === module), s = mo && mo.settings.find(x => x.key === key); return s ? s.value : undefined; };

  // a <details> that remembers what the player did with it across redraws and builds its content only when first opened
  function disclosure(key, summary, fill, cls, startOpen) {
    const el = h('details', { class: cls || null }, h('summary', null, summary));
    const build = () => { if (!el.built) { el.built = true; put(el, fill()); } };
    const flipped = 'flip:' + key;                     // S.open holds the disclosures that are not in their starting state
    if (S.open.has(flipped) !== !!startOpen) { el.open = true; build(); }
    el.addEventListener('toggle', () => { if (el.open) build(); if (el.open !== !!startOpen) S.open.add(flipped); else S.open.delete(flipped); });
    return el;
  }

  // ---------- talking to the game: one request at a time, a change before a waiting refresh ----------
  const queue = []; let pumping = false;
  const ask = (cmd, args, opts = {}) => new Promise(done => { const job = { cmd, args: args || {}, timeoutMs: opts.timeoutMs || 8000, done }; if (opts.urgent) queue.unshift(job); else queue.push(job); pump(); });
  async function pump() {
    if (pumping) return; pumping = true;
    while (queue.length) { const job = queue.shift(); job.done(await run(job)); }
    pumping = false;
  }
  // -> { ok: true, data }  or  { ok: false, error, missing: the mod has no such command }
  async function run(job) {
    try {
      const r = await D.api.post('/api/game/run', { cmd: job.cmd, args: job.args, timeoutMs: job.timeoutMs });
      if (r.ok) return { ok: true, data: r.result };
      const text = String((typeof r.result === 'string' && r.result) || r.output || '').trim();
      return { ok: false, missing: /attempt to call a nil value/.test(text), error: text.split('\n')[0] || 'the game refused the request' };
    } catch (e) { return { ok: false, error: D.friendly(e) }; }
  }
  // why a change did not happen, or '' when it did
  const refusal = r => !r.ok ? (r.missing ? OLD_MOD : r.error) : isObj(r.data) && r.data.ok === false ? r.data.error || 'the game refused the change' : !isObj(r.data) ? 'the game did not confirm the change' : '';

  // ---------- reading the game: one request for everything ----------
  const failedPart = v => isObj(v) && typeof v.error === 'string' && Object.keys(v).length === 1;
  function readModules(raw) {
    return list(raw).filter(mo => isObj(mo) && typeof mo.module === 'string').map(mo => ({
      module: mo.module,
      settings: list(mo.settings).filter(s => isObj(s) && typeof s.key === 'string').map(s => ({
        id: mo.module + '.' + s.key, module: mo.module, key: s.key, kind: s.kind || typeof s.value, value: s.value, def: s.default,
        changed: s.changed != null ? !!s.changed : s.value !== s.default,
        text: typeof s.text === 'string' ? s.text : ''      // what it means, from the feature's own file (the platform core)
      }))
    }));
  }
  // takes one overview answer: an object keyed by command name, a command that failed as { error }
  function take(o) {
    S.failed = null; S.readAt = Date.now();
    const reports = {};
    for (const name in o) if (name !== 'level' && name !== 'settings_list') reports[name] = failedPart(o[name]) ? { ok: false, error: o[name].error } : { ok: true, data: o[name] };
    S.reports = reports;
    if (S.sending || S.waiting.size) return;           // a change is on its way: the refresh after it brings the settings
    const part = o.settings_list;
    if (!isObj(part) || !Array.isArray(part.modules)) {
      const was = S.settingsError;
      S.settingsError = failedPart(part) ? 'The game could not list the mod’s settings. It said: “' + part.error + '”' : 'The mod that is running did not list its settings.';
      if (was !== S.settingsError) S.tuningDue = true;
      return;
    }
    const key = JSON.stringify(part.modules);
    if (key === S.modulesKey && !S.settingsError) return;
    S.modulesKey = key; S.settingsError = ''; S.modules = readModules(part.modules); S.tuningDue = true;
  }
  // The page's refresh: one request. When it fails, what was read before stays on screen with a short note.
  async function refresh() {
    if (!alive() || !onScreen()) return;
    if (S.loading) { S.again = true; return; }         // one is on its way: read once more when it is back
    S.loading = true; drawStamp();
    const r = await ask('overview', {}, { timeoutMs: 15000 });
    S.loading = false;
    if (r.ok && isObj(r.data)) take(r.data);
    else { S.failed = { at: Date.now(), why: r.missing ? OLD_MOD : sentence(r.ok ? 'the game sent nothing' : r.error) }; if (!S.modules) S.tuningDue = true; }
    if (onScreen()) { drawTuningIfDue(); drawLive(); drawStamp(); }
    if (S.again) { S.again = false; return refresh(); }
  }
  function schedule(ms) { clearTimeout(S.timer); S.timer = setTimeout(tick, ms); }
  async function tick() {
    if (!onScreen()) return;                           // the page was left: stop
    const t0 = Date.now();
    if (S.auto && !document.hidden && !D.modalOpen()) await refresh();
    if (onScreen()) schedule(Math.max(1000, REFRESH_MS - (Date.now() - t0)));
  }
  function refreshNow() { GameLink.poll(); refresh(); }

  // ---------- settings: changing ----------
  // sends one value to the game (no value = back to the default), says what happened, then reads the game again
  async function change(f, s, label, value, shown) {
    S.sending++; markBusy();
    const r = await ask('settings_set', value === undefined ? { module: s.module, key: s.key, reset: true } : { module: s.module, key: s.key, value }, { urgent: true });
    const refused = refusal(r), what = label === f.title ? f.title : f.title + ': “' + label + '”';
    if (refused) { S.errors[s.id] = sentence(refused); D.toast(what + ' was not changed. ' + S.errors[s.id], 'err'); }
    else {
      delete S.errors[s.id];
      s.value = value === undefined ? s.def : value; s.changed = s.value !== s.def;      // what the game now has, until it is read again
      D.toast(what + (value === undefined ? ' is back to its default' : typeof value === 'boolean' ? ' switched ' + (value ? 'on' : 'off') : ' set to ' + shown), 'ok');
    }
    S.sending--; settle();
  }
  // puts every setting of one feature back to its default in one step
  async function resetAll(f, settings) {
    const n = settings.filter(s => s.changed).length;
    if (!(await D.ask('Reset ' + f.title, 'Put ' + (n === 1 ? 'the changed value' : 'all ' + n + ' changed values') + ' of “' + f.title + '” back to the default? The running game changes at once.', 'Reset'))) return;
    S.sending++; markBusy();
    const refused = refusal(await ask('settings_reset', { module: f.module }, { urgent: true }));
    if (refused) { S.errors[f.module] = sentence(refused); D.toast(f.title + ' was not reset. ' + S.errors[f.module], 'err'); }
    else {
      delete S.errors[f.module];
      for (const s of settings) { s.value = s.def; s.changed = false; delete S.errors[s.id]; }
      D.toast(f.title + ' is back to its defaults', 'ok');
    }
    S.sending--; settle();
  }
  // after the last change of a run: show it, then read what the game now has (the live part follows the change)
  function settle() {
    if (S.sending) return;
    S.modulesKey = '';
    if (onScreen()) { drawTuning(); refresh(); }
  }
  function markBusy() { if (S.host) S.host.tuning.classList.toggle('mod-busy', S.sending > 0); }

  // ---------- settings: controls ----------
  // an On / Off pair; `send` is only called for a real change
  function onOff(id, value, send, tip) {
    const el = UI.segmented([[true, 'On'], [false, 'Off']], !!value, v => { if (v !== !!value) send(v); });
    el.querySelectorAll('button').forEach((b, i) => b.setAttribute('data-fk', id + (i ? ':off' : ':on')));
    if (tip) { el.setAttribute('data-tip', tip); el.setAttribute('data-tip-side', 'top'); }
    return el;
  }
  // a number with − and + buttons, in the look of UI.stepper. Unlike it, this keeps decimals exact, lets a
  // typed value fall between steps, and waits a moment after a click so a run of clicks is sent once.
  function dial(id, shown, e, name, d, send) {
    const step = e.step || 1, lo = e.min == null ? -Infinity : e.min, hi = e.max == null ? Infinity : e.max;
    let cur = shown;
    const inp = h('input', { type: 'number', value: tidy(cur, d), step: 'any', min: e.min, max: e.max, 'data-fk': id, 'aria-label': name });
    const commit = (v, wait) => {
      v = clamp(Number(v.toFixed(d + 2)), lo, hi); inp.value = tidy(v, d);
      if (v === cur) return;
      cur = v; clearTimeout(S.waiting.get(id));
      if (wait) S.waiting.set(id, setTimeout(() => { S.waiting.delete(id); send(v); }, SEND_DELAY_MS));
      else { S.waiting.delete(id); send(v); }
    };
    // − and + go to the next step line, so 0.37 with a step of 0.05 becomes 0.35 or 0.40
    const nudge = dir => { const k = cur / step; commit((dir > 0 ? Math.floor(k + 1e-6) + 1 : Math.ceil(k - 1e-6) - 1) * step, true); };
    inp.onchange = () => { if (inp.value === '' || isNaN(Number(inp.value))) inp.value = tidy(cur, d); else commit(Number(inp.value), false); };
    return h('span', { class: 'stepper' },
      h('button', { class: 'icon', 'aria-label': 'Decrease', 'data-fk': id + ':-', onclick: () => nudge(-1) }, icon('minus', 14)),
      inp,
      h('button', { class: 'icon', 'aria-label': 'Increase', 'data-fk': id + ':+', onclick: () => nudge(1) }, icon('plus', 14)),
      h('span', { class: 'unit' }, e.unit || ''));
  }
  const resetButton = (f, s, label, defText) => h('button', {
    class: 'icon ghost small' + (s.changed ? '' : ' mod-gone'), 'data-tip': 'Back to the default (' + defText + ')', 'data-tip-side': 'top', 'aria-label': 'Reset ' + label, 'data-fk': s.id + ':r',
    onclick: () => change(f, s, label, undefined)
  }, icon('undo', 14));

  // one curated setting: its plain name, what it does, the control, and how it differs from the default
  function settingRow(f, s, e) {
    const isNum = s.kind === 'number', isText = s.kind === 'string', scale = e.scale || 1, d = decimalsOf(e.step || 1), name = e.say || e.label;
    const choices = isText && Array.isArray(e.choices) ? e.choices : null;
    const labelOf = v => { const c = choices && choices.find(c => c.value === v); return c ? c.label : v; };
    const show = raw => choices ? labelOf(raw) : isText ? '“' + raw + '”' : isNum ? withUnit(tidy(raw * scale, d), e.unit) : raw ? 'on' : 'off';
    const pick = () => {   // a drop-down; a value the catalogue does not know is still listed, under its raw text
      const sel = h('select', { class: 'mod-choice', 'data-fk': s.id, 'aria-label': name, onchange: ev => { const v = ev.target.value; if (v !== s.value) change(f, s, name, v, labelOf(v)); } });
      for (const c of choices) sel.append(h('option', { value: c.value }, c.label));
      if (s.value != null && !choices.some(c => c.value === s.value)) sel.append(h('option', { value: s.value }, String(s.value)));
      sel.value = s.value == null ? '' : s.value;
      return sel;
    };
    const control = choices ? pick() : isText
      ? h('input', { type: 'text', class: 'mod-text', value: s.value == null ? '' : s.value, maxlength: 24, spellcheck: 'false', 'data-fk': s.id, 'aria-label': name,
        onchange: ev => { const v = ev.target.value.trim(); if (v === '') ev.target.value = s.value; else if (v !== s.value) change(f, s, name, v, '“' + v + '”'); } })
      : isNum
        ? dial(s.id, s.value * scale, e, name, d, v => change(f, s, name, Number((v / scale).toPrecision(8)), withUnit(tidy(v, d), e.unit)))
        : onOff(s.id, s.value, v => change(f, s, name, v));
    return h('div', { class: 'mod-set' },
      h('div', null,
        h('div', { class: 'mod-set-name' }, h('span', { 'data-tip': 'In the mod’s own files this is ' + s.key, 'data-tip-side': 'top' }, e.label)),
        e.help ? h('div', { class: 'help' }, e.help) : null,
        s.changed ? h('div', { class: 'mod-changed' }, 'Changed. The default is ' + show(s.def) + '.') : null,
        S.errors[s.id] ? h('div', { class: 'mod-err' }, S.errors[s.id]) : null),
      h('div', { class: 'mod-set-ctl' }, control, resetButton(f, s, name, show(s.def))));
  }
  // one setting the catalogue does not describe: its raw name and a plain control
  function rawRow(f, s) {
    const text = v => typeof v === 'boolean' ? (v ? 'on' : 'off') : String(v);
    const control = s.kind === 'boolean' ? onOff(s.id, s.value, v => change(f, s, s.key, v))
      : s.kind === 'number' ? h('input', { type: 'number', step: 'any', value: s.value, 'data-fk': s.id, 'aria-label': s.key, onchange: ev => { const v = Number(ev.target.value); if (ev.target.value === '' || isNaN(v)) ev.target.value = s.value; else if (v !== s.value) change(f, s, s.key, v, String(v)); } })
        : h('input', { type: 'text', value: s.value == null ? '' : s.value, 'data-fk': s.id, 'aria-label': s.key, onchange: ev => { if (ev.target.value !== s.value) change(f, s, s.key, ev.target.value, '“' + ev.target.value + '”'); } });
    return h('div', { class: 'mod-raw-row' },
      h('div', null, h('code', null, s.key),
        s.text ? h('div', { class: 'help' }, s.text) : null,
        s.changed ? h('div', { class: 'mod-changed' }, 'Changed. The default is ' + text(s.def) + '.') : null,
        S.errors[s.id] ? h('div', { class: 'mod-err' }, S.errors[s.id]) : null),
      h('div', { class: 'mod-set-ctl' }, control, resetButton(f, s, s.key, text(s.def))));
  }

  // one feature: its switch and main dials, then every remaining setting under "All settings"
  function featureCard(f, settings) {
    const by = {}; for (const s of settings) by[s.key] = s;
    const used = new Set(), rows = [];
    const master = f.master && by[f.master.key] && by[f.master.key].kind === 'boolean' ? by[f.master.key] : null;
    if (master) used.add(master.key);
    let heading = null;
    for (const e of f.settings) {
      if (e.group) { heading = e.group; continue; }
      const s = by[e.key];
      if (!s || used.has(e.key) || s.kind !== (e.text || e.choices ? 'string' : e.step != null ? 'number' : 'boolean')) continue;   // gone, or no longer what the catalogue thinks it is
      if (heading) { rows.push(h('h3', null, heading)); heading = null; }
      rows.push(settingRow(f, s, e)); used.add(e.key);
    }
    const rest = settings.filter(s => !used.has(s.key)), changed = settings.filter(s => s.changed).length, restChanged = rest.filter(s => s.changed).length;
    // collapsed, unless the card would otherwise show no setting at all
    const all = rest.length ? disclosure('all:' + f.module,
      ['All settings (' + rest.length + (rows.length || master ? ' more' : '') + (rest.some(s => s.text) ? ', with the notes from the mod’s own files)' : ', by their raw names)'), restChanged ? h('span', { class: 'mod-changed' }, ' ' + restChanged + ' changed') : null],
      () => h('div', { class: 'mod-raw' }, rest.map(s => rawRow(f, s))), 'mod-all', !rows.length && !master) : null;
    return h('div', { class: 'card pad mod-card' + (master && !master.value ? ' off' : ''), 'data-module': f.module },
      h('div', { class: 'mod-card-head' },
        h('div', { class: 'grow' },
          h('div', { class: 'row tight' }, icon(f.icon || 'sliders', 18), h('span', { class: 'card-title' }, f.title), master && !master.value ? h('span', { class: 'chip' }, 'Off') : null),
          h('div', { class: 'card-sub' }, f.about)),
        master ? h('div', { class: 'mod-set-ctl' }, onOff(master.id, master.value, v => change(f, master, f.title, v), f.master.help), resetButton(f, master, f.title, master.def ? 'on' : 'off')) : null),
      master && S.errors[master.id] ? h('div', { class: 'mod-err' }, S.errors[master.id]) : null,
      rows.length ? h('div', { class: 'mod-sets' }, rows) : null,
      all,
      S.errors[f.module] ? h('div', { class: 'mod-err' }, S.errors[f.module]) : null,
      h('div', { class: 'card-foot' },
        h('span', { class: changed ? 'mod-changed' : 'dim small' }, changed ? count(changed, 'value') + ' changed' : 'Everything at its default'),
        h('button', { class: 'small', disabled: !changed, 'data-fk': f.module + ':reset', onclick: () => resetAll(f, settings) }, icon('undo', 14), 'Reset all')));
  }

  const typingInTuning = () => { const a = document.activeElement; return !!(S.host && a && (a.tagName === 'INPUT' || a.tagName === 'SELECT') && S.host.tuning.contains(a)); };
  // a refresh that found other settings redraws the cards, but not under the player's fingers: then it waits for the next one
  function drawTuningIfDue() { if (S.tuningDue && !typingInTuning()) drawTuning(); }
  function drawTuning() {
    if (!S.host) return;
    const box = S.host.tuning, at = document.activeElement, fk = at && box.contains(at) ? at.getAttribute('data-fk') : null;
    S.tuningDue = false; box.innerHTML = ''; markBusy();
    if (S.settingsError) box.append(UI.note(S.settingsError, 'warn'));
    if (!S.modules) { if (!S.settingsError) box.append(S.failed ? UI.note('The mod’s settings could not be read. ' + S.failed.why, 'warn') : UI.spinner('Reading the mod’s settings from the game…')); return; }
    const known = MOD_CATALOG.filter(f => S.modules.some(mo => mo.module === f.module));
    // a plugin's settings (module plugin_<name>) take the plugin's own title and about, from plugins_status
    const plug = n => { const m = /^plugin_(.+)$/.exec(n); return m ? list(obj(data('plugins_status')).plugins).find(p => isObj(p) && p.name === m[1]) : null; };
    const unknown = S.modules.filter(mo => !featureOf(mo.module)).map(mo => { const p = plug(mo.module);
      return p ? { module: mo.module, title: (p.title || p.name) + ' (plugin)', icon: 'sliders', settings: [], about: p.about || 'A plugin. Its settings are listed with what each means.' }
        : { module: mo.module, title: pretty(mo.module), icon: 'sliders', settings: [], about: 'A feature this page does not know yet. Its settings are listed under their raw names.' }; });
    const cards = known.concat(unknown).map(f => featureCard(f, S.modules.find(mo => mo.module === f.module).settings));
    if (!cards.length) { box.append(UI.empty('sliders', 'Nothing to tune', 'The mod that is running reports no settings.')); return; }
    const changed = S.modules.reduce((n, mo) => n + mo.settings.filter(s => s.changed).length, 0);
    box.append(h('p', { class: 'mod-lead' }, 'A change is sent to the running game and takes effect at once. The mod keeps your values for the next time you play. ',
      h('span', { class: changed ? 'mod-changed' : 'dim' }, changed ? count(changed, 'value differs', 'values differ') + ' from the defaults.' : 'Everything is at its default.')));
    // two columns of about the same height that keep the catalogue's order: down the left one, then the right one
    const left = h('div', { class: 'mod-col' }, cards), right = h('div', { class: 'mod-col' });
    box.append(h('div', { class: 'mod-cols' }, left, right));
    const heights = cards.map(c => c.offsetHeight), total = heights.reduce((a, b) => a + b, 0);
    let above = 0, split = cards.length;
    for (let i = 0; i < cards.length; i++) { if (above + heights[i] / 2 > total / 2) { split = i; break; } above += heights[i]; }
    right.append(...cards.slice(Math.max(1, split)));
    if (fk) { const el = box.querySelector('[data-fk="' + fk + '"]'); if (el) el.focus(); }
  }

  // ---------- in the game right now: shared pieces ----------
  const data = cmd => { const r = S.reports[cmd]; return r && r.ok && isObj(r.data) ? r.data : null; };
  const titleOf = cmd => (featureOf(cmd.replace(/_status$/, '')) || { title: pretty(cmd.replace(/_status$/, '')) }).title;
  const cell = (main, sub, tip) => h('td', tip ? { 'data-tip': tip, 'data-tip-side': 'top' } : null,
    main == null || main === '' ? h('span', { class: 'dim' }, '–') : main, sub ? h('div', { class: 'mod-sub' }, sub) : null);
  const offChip = d => d.enabled === false ? h('span', { class: 'chip' }, 'Switched off') : null;
  // rows of another report matched to a retainer by name; namesakes are handed out in order
  function byName(rows) {
    const map = new Map();
    for (const r of list(rows)) if (isObj(r) && r.name != null) { if (!map.has(r.name)) map.set(r.name, []); map.get(r.name).push(r); }
    return name => { const a = map.get(name); return a && a.length ? a.shift() : null; };
  }
  // what to show in place of a block whose main report is not there; null when it is
  function gap(cmd) {
    const r = S.reports[cmd];
    if (!r) return h('p', { class: 'help' }, 'The mod that is running does not report on this yet.');
    if (r.ok && isObj(r.data)) return null;
    return UI.note(r.ok ? 'The game answered, but sent nothing to show here.' : 'The game could not report on this. It said: “' + r.error + '”', 'warn');
  }
  // anything a report itself calls an error or a problem
  function troubles(sources) {
    const found = [], bad = v => typeof v === 'string' && v !== '' && v !== 'none';
    const add = text => { if (!found.includes(text)) found.push(text); };      // (two reports can carry the same complaint)
    for (const cmd of sources) {
      const d = data(cmd); if (!d) continue;
      for (const part of [d, obj(d.panel)]) for (const k in part) if (/error|problem/i.test(k) && bad(part[k])) add(plain(part[k]));
      if (isObj(d.errors)) for (const k in d.errors) if (bad(d.errors[k])) add(k + ': ' + plain(d.errors[k]));
    }
    return found.length ? UI.note('The mod reports a problem here: ' + found.join('; '), 'warn') : null;
  }
  // the reports exactly as the game sent them, for troubleshooting
  function dumps(key, sources) {
    if (!sources.length) return null;
    return disclosure('dump:' + key, 'Details', () => sources.map(cmd => disclosure('dump:' + cmd, titleOf(cmd) + ', as the game reports it', () => {
      const r = S.reports[cmd];
      return h('pre', { 'data-dump': cmd }, r.ok ? JSON.stringify(r.data, null, 2) : r.error || 'No answer.');
    })), 'gl-raw mod-dump');
  }
  // a titled block: b.build(main report) returns { summary, chips, body }; b.owns says which reports are its own
  function block(b) {
    const sources = Object.keys(S.reports).filter(name => b.owns.test(name)).sort((x, y) => (y === b.main) - (x === b.main) || x.localeCompare(y));
    let summary = null, chips = null, body = gap(b.main);
    if (!body) {
      try { ({ summary, chips, body } = b.build(data(b.main))); }
      catch (e) { console.error(e); body = UI.note('The game’s report has a shape this page does not understand. “Details” shows it as it was sent.', 'warn'); }
    }
    return h('div', { class: 'mod-block' },
      h('div', { class: 'row' }, icon(b.icon, 18), h('b', null, b.title), summary ? h('span', { class: 'dim' }, summary) : null, chips),
      troubles(sources), body, dumps(b.title, sources));
  }

  // ---------- in the game right now: the blocks ----------
  function retinueBody(d) {
    const units = list(d.units).filter(isObj);
    const q = obj(data('quirks_status')), t = obj(data('training_status')), sr = obj(data('service_record_status')), sk = obj(data('retinue_skills_status')), ui = obj(data('retinue_ui_status'));
    if (!units.length) return { summary: 'nobody yet', body: UI.empty('users', 'No retinue yet', 'Build a manor in the game and its retinue appears here.') };
    const quirkOf = byName(q.retainers), trainingOf = byName(t.retainers), recordOf = byName(sr.retainers), caps = obj(t.caps);
    const quirkText = {}; for (const row of list(q.table)) if (isObj(row)) quirkText[row.quirk] = row;
    const ranks = list(ui.ranks).filter(r => isObj(r) && num(r.xp) != null).sort((a, b) => a.xp - b.xp);
    const rankOf = xp => { let name = ''; for (const r of ranks) if (xp >= r.xp) name = r.name; return name; };
    const signed = (v, what) => (v > 0 ? '+' : '') + fmt(v, v % 1 ? 1 : 0) + '% ' + what;

    const rows = units.slice().sort((a, b) => (num(b.xp) || 0) - (num(a.xp) || 0)).map(u => {
      const xp = num(u.xp), bonus = num(u.bonusPct), qr = quirkOf(u.name), tr = trainingOf(u.name), rec = recordOf(u.name);
      // quirk
      const quirk = qr ? list(qr.quirks)[0] : null, known = quirk ? quirkText[quirk] : null;
      const quirkSub = qr ? [qr.effect && qr.effect !== 'no effect' ? plain(qr.effect) : 'no effect in combat', qr.earned ? 'earned' : null].filter(Boolean).join(' · ') : null;
      const quirkTip = [known && known.gameText, known && known.description, qr && qr.earned ? cap(plain(qr.earned)) : null].filter(Boolean).map(sentence).join(' ');
      // training
      const melee = tr ? num(tr.melee) : null, archery = tr ? num(tr.archery) : null;
      const trained = melee == null ? null : 'Melee ' + fmt(melee, 1) + (num(caps.melee) ? ' of ' + fmt(caps.melee) : '') + (archery ? ', archery ' + fmt(archery, 1) + (num(caps.archery) ? ' of ' + fmt(caps.archery) : '') : '');
      const trainedSub = tr ? [[tr.attPct, 'attack'], [tr.blockPct, 'block'], [tr.rangedPct, 'ranged attack']].filter(p => num(p[0])).map(p => signed(num(p[0]), p[1])).join(', ') : null;
      // service record
      const days = rec ? num(rec.daysServed) : null, survived = rec ? num(rec.battlesSurvived) : null, earned = rec ? num(rec.battleExperienceEarned) : null, lost = rec ? num(rec.comradesLost) : null;
      const served = days == null ? null : count(days, 'day') + (survived != null ? ', ' + count(survived, 'battle') : '');
      const servedSub = rec ? [earned ? '+' + fmt(earned, 1) + ' experience' : null, lost ? count(lost, 'comrade') + ' lost' : null].filter(Boolean).join(', ') : null;
      const next = rec && rec.canStillEarn && rec.canStillEarn !== 'nothing' && num(rec.battlesToGo) ? 'He can still become a ' + pretty(rec.canStillEarn).toLowerCase() + ', after ' + count(num(rec.battlesToGo), 'more battle') + '.' : '';
      return h('tr', null,
        cell([h('b', null, u.name || 'Unnamed'), u.dead ? h('span', { class: 'chip bad mod-inline' }, 'Fallen') : null]),
        cell(xp == null ? null : fmt(xp, 1) + (rankOf(xp) ? ' · ' + rankOf(xp) : ''), bonus == null ? null : bonus > 0 ? '+' + fmt(bonus, 1) + '% bonus' : 'no bonus yet',
          (bonus > 0 ? 'His experience adds ' + fmt(bonus, 1) + '% to attack and defence. ' : bonus != null ? 'His experience adds nothing to attack and defence yet. ' : '') + (num(u.att) != null && num(u.def) != null ? 'With everything counted he now has attack ' + fmt(u.att, 1) + ' and defence ' + fmt(u.def, 1) + '.' : '') || null),
        cell(quirk ? pretty(quirk) : null, quirkSub, quirkTip || null),
        cell(trained, trainedSub),
        cell(served, servedSub, rec && list(rec.lines).length ? list(rec.lines).map(plain).join(' · ') + (next ? ' · ' + next : '') : next || null));
    });

    const facts = [], squads = list(sk.retinues).filter(isObj);
    // the two Ctrl+letter keys of the skill tree, as the game registered them ("Ctrl+M")
    const keyNames = obj(sk.keys), keyed = [keyNames.tier, keyNames.skill].every(k => /^Ctrl\+/.test(String(k)));
    const keysOn = keyed && setting('retinue_skills', 'keyToChoose') !== false;
    for (const r of squads) {
      const where = squads.length > 1 ? ' (' + String(r.retinue || '').split('|').pop().replace(/_/g, ' ') + ')' : '', pool = num(r.pool), open = list(r.tiersOpen);
      if (pool != null) facts.push(['Combined experience' + where, fmt(pool) + ' of ' + fmt(num(sk.scale) || 1000) + (num(r.nextTierAt) ? '; the next tier opens at ' + fmt(num(r.nextTierAt)) : '; every tier is open')]);
      if (list(sk.thresholds).length) facts.push(['Skill tiers' + where, h('div', { class: 'tags' }, list(sk.thresholds).map((text, i) => h('span', { class: 'chip' + (open[i] ? ' accent' : '') }, open[i] ? icon('check', 12) : null, plain(text))))]);
      const chosen = list(r.chosen).filter(c => c && c !== 'none');
      facts.push(['Skills chosen' + where, chosen.length ? chosen.map(plain).join(', ') + (r.effectNow && r.effectNow !== 'none' ? ' (' + plain(r.effectNow) + ')' : '') : 'None yet. Choose one for each open tier on the retinue screen in the game.']);
    }
    if (squads.length) {
      const ways = [setting('retinue_ui', 'clickToChoose') !== false ? 'click a slot' : null, keysOn ? 'press ' + keyNames.tier + ' to mark the next open tier and ' + keyNames.skill + ' to switch its skill' : null].filter(Boolean);
      facts.push(['How to choose a skill', (ways.length ? 'On the retinue screen in the game, ' + ways.join(', or ') + '.' : 'Clicking and the keyboard shortcuts are both switched off.')
        + (!keyed && keyNames.note && keyNames.note !== 'none' ? ' The keyboard shortcuts could not be set up: ' + plain(keyNames.note) + '.' : '')]);
    }
    const battles = num(sr.battlesCounted), last = obj(sr.lastBattle), rules = obj(sr.rules);
    if (battles != null) facts.push(['Battles', !battles ? 'None yet' : count(battles, 'battle') + ' counted' + (num(last.year) != null ? '. The last was on day ' + (last.dayOfYear != null ? last.dayOfYear : last.day) + ' of year ' + last.year + ': ' + fmt(num(last.fell) || 0) + ' of ' + fmt(num(last.retainers) || 0) + ' retainers fell' + (last.heavyDefeat ? ', a heavy defeat' : '') : '') + '.']);
    if (list(sr.fallen).length) facts.push(['Fallen', list(sr.fallen).map(plain).join('; ')]);
    if (typeof sr.lastQuirkChange === 'string' && sr.lastQuirkChange !== 'none') facts.push(['Last quirk change', sentence(plain(sr.lastQuirkChange).replace(/_/g, ' '))]);
    const earning = ['veteran', 'scarred', 'coward', 'chess'].filter(k => typeof rules[k] === 'string').map(k => cap(k === 'chess' ? 'chess master' : k) + ': ' + plain(rules[k]));
    if (earning.length) facts.push(['How quirks are earned', sentence(earning.join('. '))]);

    return {
      summary: count(units.length, 'retainer') + (sr.today ? ' · ' + sr.today : ''),
      chips: [t.enabled === false ? h('span', { class: 'chip' }, 'Training off') : null, q.enabled === false ? h('span', { class: 'chip' }, 'Quirks off') : null, sr.enabled === false ? h('span', { class: 'chip' }, 'Service records off') : null, sk.enabled === false ? h('span', { class: 'chip' }, 'Skill tree off') : null],
      body: [UI.table(['Retainer', 'Experience', 'Quirk', 'Training', 'Service'], rows, 'compact mod-tbl'),
        h('p', { class: 'help' }, 'Hover a cell for more: what a quirk means, how it was earned, and the lines of the service record. Service counts days, battles survived, experience earned in battle and comrades lost.'),
        facts.length ? h('div', { class: 'mod-facts' }, UI.kv(facts)) : null]
    };
  }

  function workersBody(d) {
    const people = obj(d.peopleByBestRank), places = obj(d.ranksOfWorkplaces), scale = obj(d.scale), pace = obj(scale.paceMeasured), gifts = obj(d.householdGifts);
    const names = RANKS.concat(Object.keys(people).filter(k => !RANKS.includes(k)));
    const tiles = h('div', { class: 'mod-stats' }, names.map(r => h('div', { class: 'mod-stat' },
      h('span', { class: 'dim' }, cap(r)), h('b', null, fmt(num(people[r]) || 0)), h('span', { class: 'mod-sub' }, num(places[r]) != null ? count(num(places[r]), 'workplace') : ''))));

    const all = list(d.workplaces).filter(isObj).slice().sort((a, b) => (num(b.average) || 0) - (num(a.average) || 0));
    const showAll = S.open.has('workplaces') || all.length <= FIRST_WORKPLACES + 2;
    const rows = (showAll ? all : all.slice(0, FIRST_WORKPLACES)).map(w => {
      const crew = list(w.people), gives = list(w.gives).map(plain);
      const extras = [[w.inputsSaved, 'input', 'given back'], [w.extraItems, 'extra item', ''], [w.extraProduce, 'extra unit', 'of produce']].filter(x => num(x[0])).map(x => (count(num(x[0]), x[1]) + ' ' + x[2]).trim());
      return h('tr', null,
        cell(pretty(w.workplace), num(w.yearsInBusiness) != null ? fmt(w.yearsInBusiness, 1) + ' years in business' : null),
        cell(w.rank ? cap(w.rank) : null, num(w.average) != null ? fmt(w.average) + ' points on average' : null),
        cell(crew.length ? count(crew.length, 'person', 'people') : null, null, crew.length ? crew.map(plain).join(' · ') : null),
        cell(gives.length ? gives.join(', ') : h('span', { class: 'dim' }, 'Nothing yet'), extras.length ? 'so far: ' + extras.join(', ') : null));
    });
    const table = !all.length ? UI.empty('users', 'No staffed workplaces yet', 'Assign families to workplaces in the game and they appear here.')
      : [UI.table(['Workplace', 'Rank', 'People', 'What the rank gives'], rows, 'compact mod-tbl'),
        all.length > FIRST_WORKPLACES + 2 ? h('div', { class: 'row mod-more' }, h('button', { class: 'small', onclick: () => { if (showAll) S.open.delete('workplaces'); else S.open.add('workplaces'); drawLive(true); } }, showAll ? 'Show the first ' + FIRST_WORKPLACES : 'Show all ' + all.length + ' workplaces')) : null,
        h('p', { class: 'help' }, 'Sorted by experience. Hover the People column to see who works there.')];

    const paceRows = [['Everybody', pace.everybody], ['Crafters', pace.crafter], ['Gatherers', pace.gatherer], ['Storehouse and granary hands', pace.storehouseHand]].filter(r => typeof r[1] === 'string' && r[1]).map(r => [r[0], sentence(plain(r[1]))]);
    const given = [[gifts.saved, 'input', 'given back'], [gifts.extra, 'extra item', ''], [gifts.produce, 'extra unit', 'of yard produce']].filter(x => num(x[0])).map(x => (count(num(x[0]), x[1]) + ' ' + x[2]).trim());
    if (num(d.craftsShortened)) given.push(fmt(num(d.craftsShortened)) + ' of ' + fmt(num(d.craftsSeen) || 0) + ' crafts finished sooner');
    return {
      summary: [num(d.peopleLiving) != null ? count(num(d.peopleLiving), 'person', 'people') + (num(d.familiesLiving) != null ? ' in ' + count(num(d.familiesLiving), 'family', 'families') : '') : null,
        num(d.staffedWorkplaces) != null ? count(num(d.staffedWorkplaces), 'staffed workplace') : null].filter(Boolean).join(' · '),
      body: [tiles, table,
        paceRows.length ? [h('h3', null, 'Pace of learning measured in your town'), UI.kv(paceRows), h('p', { class: 'help' }, 'A rank is ' + fmt(num(scale.pointsPerRank) || 100) + ' points. “Pace of learning” under Worker experience speeds this up or slows it down.')] : null,
        given.length ? h('p', { class: 'help' }, 'What the ranks have given so far: ' + given.join(', ') + '.') : null]
    };
  }

  function stewardBody(d) {
    // (2026-12-13) version 3 of the plugin pauses nobody: it keeps the game's own reserve, which the status gives in d.reserves
    const places = list(d.workplaces).filter(isObj), reserves = list(d.reserves).filter(isObj), writes = num(d.writesMade) || 0;
    const chips = [offChip(d), d.enabled !== false && d.enforcing === false ? h('span', { class: 'chip warn' }, 'Advice only: the game’s reserve is not changed') : null];
    if (!places.length) return { summary: 'nothing to watch yet', chips, body: UI.empty('fish', 'No hunting camp or fishing hut yet', 'Build one in the game and its herd or pond is watched here.') };
    const dayOf = text => num((/day (\d+)/.exec(text) || [])[1]) || 0;
    const rows = places.map(w => {
      const now = num(w.stockNow), full = num(w.stockFull), share = num(w.stockPct) != null ? num(w.stockPct) : full ? Math.round(now / full * 100) : null;
      const floor = num(w.enforcedFloor), proper = num(w.properFloor), hard = num(w.hardMinimum), state = String(w.state || '');
      const idle = /^(no workers|not built|no wild herd|no fish pond|nothing done)/.test(state);
      const chip = idle ? h('span', { class: 'chip' }, 'Idle') : w.pausedNow ? h('span', { class: 'chip' }, 'Paused by you') : h('span', { class: 'chip mod-ok' }, 'Working');
      const colour = now == null ? 'var(--bg-5)' : hard != null && now <= hard ? 'var(--bad)' : floor != null && now <= floor ? 'var(--warn)' : 'var(--ok)';
      const regrowth = list(w.regrowthSeen).map(String).sort((a, b) => dayOf(b) - dayOf(a))[0];
      const exp = obj(w.experience), rank = RANKS[num(exp.rank)];      // the rank by the names used everywhere else on the page
      return h('tr', null,
        cell(cap(w.workplace || 'Workplace'), [w.region, rank ? cap(rank) : exp.rankName].filter(Boolean).join(' · ')),
        cell(now == null || full == null ? null : [h('div', { class: 'bar' }, h('i', { style: { width: clamp(share || 0, 0, 100) + '%', background: colour } })), h('div', null, fmt(now) + ' of ' + fmt(full) + (share != null ? ' (' + fmt(share) + '%)' : ''))],
          regrowth ? 'last regrowth seen on ' + plain(regrowth) : null),
        cell(chip, state ? sentence(plain(state).replace(/^working:\s*/i, '')) : null),
        cell(floor == null ? null : fmt(floor) + (proper != null && proper !== floor ? ', rising to ' + fmt(proper) : ''),
          [hard != null ? 'never below ' + fmt(hard) : null, (res => res && num(res.gameReserve) != null ? 'the game’s reserve is ' + fmt(num(res.gameReserve)) : null)(reserves.find(r => r.region === w.region && r.kind === (/hunt/i.test(String(w.workplace || '')) ? 'game' : 'fish')))].filter(Boolean).join(', ')));
    });
    return {
      summary: count(places.length, 'workplace') + ' · ' + (writes ? 'reserve set ' + count(writes, 'time') : 'no reserve changed'), chips,
      body: [UI.table(['Workplace', 'Stock now', 'State', 'Floor'], rows, 'compact mod-tbl'),
        h('p', { class: 'help' }, ['The floor is the reserve the mod wants at least. It is kept as the game’s own reserve, so hunters and fishers stop there by themselves; nobody is paused. ',
          d.rule ? 'The rule now: ' + plain(d.rule).replace(/\.?$/, '. ') : null, writes ? 'The mod has set the game’s reserve ' + count(writes, 'time') + ' so far. ' : null, d.gameLimits ? sentence(plain(d.gameLimits)) : null])]
    };
  }

  function oxBody(d) {
    const drivers = list(d.drivers).filter(isObj), levels = list(d.levels).filter(isObj), tot = obj(d.totals), teams = num(d.teamsNow) || 0;
    const rows = drivers.map(p => h('tr', null,
      cell([h('b', null, p.name || 'Unnamed'), p.gone ? h('span', { class: 'chip mod-inline' }, 'Gone') : null]),
      cell(p.level, p.gives ? plain(p.gives) : null),
      cell(num(p.ploughDays) != null ? fmt(num(p.ploughDays)) : null, num(p.thisYear) != null ? fmt(num(p.thisYear)) + ' this year' : null),
      cell(num(p.nextLevelAt) != null ? 'at ' + count(num(p.nextLevelAt), 'plough-day') : 'Top level'),
      cell(num(p.balks) != null ? count(num(p.balks), 'balk') : null)));
    const sofar = num(tot.ploughDaysEarned) || num(tot.balks) ? 'So far: ' + count(num(tot.ploughDaysEarned) || 0, 'plough-day') + ' earned, ' + count(num(tot.balks) || 0, 'balk') + (tot.shareLost ? ', ' + tot.shareLost + ' of the ploughing time lost' : '') + '.' : null;
    return {
      summary: count(num(d.farmhouses) || 0, 'farmhouse') + ' · ' + (teams ? count(teams, 'team') + ' at the plough now' : 'no team at the plough right now'),
      chips: [offChip(d)],
      body: [
        drivers.length ? UI.table(['Driver', 'Level', 'Plough-days', 'Next level', 'Balks'], rows, 'compact mod-tbl') : h('p', { class: 'help' }, 'Nobody has driven an ox at the plough yet. Drivers appear here once the ploughing starts.'),
        sofar ? h('p', { class: 'help' }, sofar) : null,
        levels.length ? [h('h3', null, 'The levels as they are set now'), UI.table(['Level', 'From', 'What it gives'], levels.map(l => h('tr', null, cell(l.name), cell(num(l.fromPloughDays) != null ? count(num(l.fromPloughDays), 'plough-day') : null), cell(l.gives ? cap(plain(l.gives)) : null))), 'compact mod-tbl')] : null,
        list(d.events).length ? [h('h3', null, 'Lately'), h('div', { class: 'list plain' }, list(d.events).slice(-6).reverse().map(ev => h('div', { class: 'list-row static' }, cap(plain(ev)))))] : null]
    };
  }

  function unfinishedBody(d) {
    const buildings = list(d.buildings).filter(isObj), shown = buildings.filter(b => b.shownByMod || b.visibleInMenu).length, fr = obj(data('frontier_status'));
    const rows = buildings.map(b => h('tr', null,
      cell(h('b', null, b.name || b.id)),
      cell(b.shownByMod || b.visibleInMenu ? h('span', { class: 'chip mod-ok' }, 'In the build menu') : h('span', { class: 'chip' }, 'Hidden')),
      cell(b.complete ? 'Nothing is missing' : list(b.missing).length ? sentence(list(b.missing).map(plain).join('; ')) : null)));
    const facts = [], ret = obj(fr.retinue), skills = list(obj(fr.skills).hiddenFromPlayer);
    if (num(ret.retainers) != null) facts.push(['Retinue', count(num(ret.retainers), 'retainer') + (num(ret.tier3) != null ? ', ' + fmt(num(ret.tier3)) + ' in the best armour' : '') + (num(obj(list(ret.squads)[0]).maxSize) ? '; room for ' + fmt(num(list(ret.squads)[0].maxSize)) : '')]);
    if (skills.length) facts.push(['Squad skills the game hides', skills.map(s => String(s).replace(/^\d+\s*/, '').replace(/([a-z])([A-Z])/g, '$1 $2')).join(', ')]);
    if (fr.note) facts.push(['Other systems', sentence(plain(fr.note))]);
    return {
      summary: buildings.length ? shown + ' of ' + buildings.length + ' unfinished buildings shown' : 'nothing to report',
      chips: [offChip(d)],
      body: [buildings.length ? UI.table(['Building', 'State', 'What is missing'], rows, 'compact mod-tbl') : null, facts.length ? h('div', { class: 'mod-facts' }, UI.kv(facts)) : null]
    };
  }

  function keysBody(d) {
    const key = d.standInForAlt && d.standInForAlt !== 'none' ? String(d.standInForAlt) : '', seen = num(d.seenHeldAndCountedAsAlt) || 0, roads = num(d.seenHeldWithRoadRemovalOn) || 0, missed = num(d.seenHeldButNotCounted) || 0;
    const has = list(d.altKeysThePlayerHas).map(k => pretty(String(k)).replace(/\balt\b/i, 'ALT'));
    const facts = [];
    if (key) facts.push(['To remove a road', 'Open the road tool, hold ' + key + ' and click the road.']);
    if (has.length) facts.push(['Keys the game counts as ALT', has.join(', ')]);
    if (key) facts.push(['Seen working', seen ? 'The game counted ' + key + ' as ALT ' + count(seen, 'time') + ' the mod looked' + (roads ? ', ' + roads + ' of them with road removal on' : '') + '.' : 'Not seen held yet. The mod looks every few seconds, so a short press can go by unseen.']);
    if (missed) facts.push(['Missed', 'Held ' + count(missed, 'time') + ' without the game counting it; the mod put the binding back' + (num(d.repairs) ? ' ' + count(num(d.repairs), 'time') : '') + '.']);
    return {
      summary: key ? 'hold ' + key + ' for ALT' : 'no stand-in key',
      chips: [offChip(d), key && d.boundInGame === false ? h('span', { class: 'chip' }, 'Not bound yet') : null],
      body: [key ? null : h('p', { class: 'help' }, 'No key stands in for ALT right now.'), facts.length ? h('div', { class: 'mod-facts' }, UI.kv(facts)) : null]
    };
  }

  function recordsBody(d) {
    const saves = list(d.savesWithRecords).filter(isObj), load = obj(d.lastLoad), last = obj(d.lastSave), slot = String(d.loadedSave || '');
    const saveName = s => (s.name && s.name !== s.save ? s.name + ' (' + s.save + ')' : String(s.save || ''));
    const facts = [];
    // (a game with no save behind it is reported in words: "a new game")
    facts.push(['Game loaded now', slot ? (/^a /.test(slot) ? cap(slot) : slot) + (num(load.gameDay) != null ? ', read on game day ' + fmt(num(load.gameDay)) : '') : 'None yet']);
    // a record taken from another save is named by that save; one from the copies kept aside ("parked_3") is not
    const fromSave = load.usedRecordOf ? (/^parked_/.test(String(load.usedRecordOf)) ? 'a copy that was kept aside' : String(load.usedRecordOf)) : '';
    if (d.recordsCameFrom) facts.push(['Its records', sentence(cap(plain(d.recordsCameFrom))) + (fromSave ? ' It came from ' + fromSave + (num(load.usedRecordGameDay) != null ? ', game day ' + fmt(num(load.usedRecordGameDay)) : '') + '.' : '') + (load.parkedAs ? ' What was in use before is kept aside.' : '')]);
    if (last.save) facts.push(['Last save recorded', last.ok === false ? saveName(last) + ': its records were not stored' + (typeof last.why === 'string' && last.why ? ', because ' + plain(last.why) : '') + '.'
      : saveName(last) + (num(last.gameDay) != null ? ', game day ' + fmt(num(last.gameDay)) : '') + (last.at ? ', at ' + last.at : '') + (num(last.files) != null ? ' (' + count(num(last.files), 'record file') + ')' : '')]);
    if (d.state && d.state !== 'settled') facts.push(['Right now', sentence(cap(plain(d.state)))]);
    const rows = saves.map(s => h('tr', null, cell(h('b', null, s.name || s.save), s.name && s.name !== s.save ? s.save : null), cell(s.level ? D.levelName(s.level) : null), cell(num(s.gameDay) != null ? fmt(num(s.gameDay)) : null), cell(num(s.people) != null ? fmt(num(s.people)) : null), cell(s.stored)));
    return {
      summary: count(saves.length, 'save') + ' with records',
      chips: [d.watchingSaves === false ? h('span', { class: 'chip' }, 'Not watching saves') : null],
      body: [
        h('p', { class: 'help' }, 'Each time the game saves, the mod stores its records beside that save, and puts them back when that save is loaded. An older save gets its older records; a new town starts with none.'),
        h('div', { class: 'mod-facts' }, UI.kv(facts)),
        saves.length ? UI.table(['Save', 'Map', 'Game day', 'People', 'Records stored'], rows, 'compact mod-tbl') : h('p', { class: 'help' }, 'No save has been recorded yet. The first one appears here after the game’s next save or autosave.')]
    };
  }

  function diplomacyBody(d) {
    const lords = list(d.lords).filter(isObj), lately = list(d.lately).map(String);
    const coming = lords.reduce((n, l) => n + list(l.answersOnTheWayInDays).length, 0);
    const between = l => {
      const bits = [];
      if (l.waitingOnYou && l.waitingOnYou !== 'nothing') bits.push('Waiting on you: ' + plain(l.waitingOnYou));
      if (l.kin) bits.push('Your kin by marriage: lasting peace');
      else if (num(l.oathOfPeaceDaysLeft)) bits.push('Sworn to peace for ' + count(num(l.oathOfPeaceDaysLeft), 'more day'));
      if (num(l.youOwe)) bits.push('You owe ' + fmt(num(l.youOwe)) + ' silver' + (l.defaulted ? ', long overdue' : num(l.yourDebtDueInDays) >= 0 ? ', due in ' + count(num(l.yourDebtDueInDays), 'day') : ', overdue'));
      if (num(l.owesYou)) bits.push('Owes you ' + fmt(num(l.owesYou)) + ' silver');
      if (l.insulted) bits.push('Still smarting from an insult');
      for (const m of list(l.mood)) bits.push(cap(plain(String(m))));
      if (list(l.tags).includes('at_war')) bits.push('At war');
      if (!list(l.tags).includes('acquainted') && !list(l.tags).includes('at_war')) bits.push('Not yet greeted');
      return bits.length ? bits.join('. ') + '.' : null;
    };
    const due = l => { const a = list(l.answersOnTheWayInDays).map(num).filter(x => x != null); return a.length ? (a[0] <= 0 ? 'Any moment' : 'In ' + count(a[0], 'day')) + (a.length > 1 ? ' (and ' + (a.length - 1) + ' more)' : '') : null; };
    const rows = lords.map(l => h('tr', null,
      cell(h('b', null, l.name), list(l.traits).length ? list(l.traits).map(t => pretty(String(t))).join(', ') : null),
      cell(num(l.friendship) != null ? (num(l.friendship) > 0 ? '+' : '') + fmt(num(l.friendship)) : null),
      cell(l.character ? cap(plain(l.character)) : null),
      cell(between(l)),
      cell(due(l))));
    // the two switches both have to be on before a lord answers; they ship switched off
    const off = [setting('diplomacy', 'BUILD_ROWS') === false ? '“Add the new paragraphs”' : null, d.lordsAnswer === false ? '“Lords answer letters”' : null].filter(Boolean);
    return {
      summary: count(lords.length, 'lord') + ' · ' + (coming ? count(coming, 'answer') + ' on the way' : 'no answer on the way'),
      chips: [offChip(d), d.paragraphsAdded === false ? h('span', { class: 'chip' }, 'New paragraphs not added') : null, d.lordsAnswer === false ? h('span', { class: 'chip' }, 'Lords do not answer') : null],
      body: [
        d.enabled !== false && off.length ? UI.note('No lord answers yet. Switch on ' + off.join(' and ') + ' under Diplomacy, in Tuning above.') : null,
        h('p', { class: 'help' }, 'Lords read your letters and answer ' + (d.courierDays ? d.courierDays + ' game days' : 'a few days') + ' later. What they say depends on their friendship with you, their character, your good name and what has passed between you.' + (d.lordsWriteFirst === false ? '' : ' Now and then they write first.')),
        num(d.yourGoodName) != null ? h('div', { class: 'mod-facts' }, UI.kv([['Your good name', fmt(num(d.yourGoodName)) + ' of 100. ' + (num(d.yourGoodName) >= 70 ? 'Your word is trusted.' : num(d.yourGoodName) <= 30 ? 'Your word is doubted.' : 'Neither trusted nor doubted.') + ' Kept oaths and repaid loans raise it; broken ones lower it with every lord.']])) : null,
        lords.length ? UI.table(['Lord', 'Friendship', 'Character', 'Between you', 'Answer due'], rows, 'compact mod-tbl') : h('p', { class: 'help' }, 'No other lords in this game.'),
        lately.length ? [h('h3', null, 'Lately'), h('div', { class: 'list plain' }, lately.map(ev => h('div', { class: 'list-row static' }, cap(plain(ev)))))] : null]
    };
  }

  function eventsBody(d) {
    const lately = list(d.lately).map(String), facts = [];
    facts.push(['Waiting for your answer', d.waitingForYourAnswer && d.waitingForYourAnswer !== 'nothing' ? String(d.waitingForYourAnswer) : 'Nothing']);
    if (num(d.nextInDays) != null) facts.push(['Next event', num(d.nextInDays) <= 0 ? 'Any day now' : 'In about ' + count(num(d.nextInDays), 'day')]);
    const need = num(setting('events', 'MIN_PEOPLE'));
    if (d.settlementTooSmall) facts.push(['Settlement', 'Too small for events yet: ' + count(num(d.people) || 0, 'person', 'people') + (need ? ', and it takes ' + fmt(need) : '') + '.']);
    // the two switches both have to be on before anything happens; they ship switched off
    const off = [setting('events', 'BUILD_ROWS') === false ? '“Add the events to the game”' : null, d.eventsHappen === false ? '“Events happen”' : null].filter(Boolean);
    return {
      summary: fmt(num(d.eventsInTheDeck) || 0) + ' events in the deck',
      chips: [offChip(d), d.eventsAdded === false ? h('span', { class: 'chip' }, 'Not added to the game yet') : null, d.eventsHappen === false ? h('span', { class: 'chip' }, 'Events do not happen yet') : null],
      body: [
        d.enabled !== false && off.length ? UI.note('No event comes up yet. Switch on ' + off.join(' and ') + ' under Village events, in Tuning above.') : null,
        h('p', { class: 'help' }, 'Every ' + (d.daysBetween || 'few') + ' game days something happens in the settlement and asks for your decision. Each answer says what it costs and what it brings; a few are a gamble.'),
        h('div', { class: 'mod-facts' }, UI.kv(facts)),
        lately.length ? [h('h3', null, 'Lately'), h('div', { class: 'list plain' }, lately.map(ev => h('div', { class: 'list-row static' }, cap(plain(ev)))))] : null]
    };
  }

  function fieldsBody(d) {
    // the game has no names for farmhouses or fields: a farmhouse is numbered in the mod's own (fixed) order, a field goes by crop and size
    const farms = list(d.farmhouses).filter(isObj), fields = list(d.fields).filter(isObj);
    const withOwn = farms.filter(f => f.managed).length, taken = fields.filter(f => f.ownFieldOf).length;
    const words = s => plain(s).replace(/^SAFETY:\s*/, '').replace(/\bcircle\b/g, 'work area');      // the mod's reports call the work area it keeps a circle
    const fieldName = f => String(f.crop || 'field') + (num(f.sizeMorgen) != null ? ' ' + fmt(num(f.sizeMorgen), 1) : '');
    const chips = [offChip(d), d.enabled !== false && d.pickByPlacing === false ? h('span', { class: 'chip' }, 'Picking switched off') : null];
    if (!farms.length) return { summary: 'no farmhouse yet', chips, body: UI.empty('grid', 'No farmhouse yet', 'Build a farmhouse in the game and it appears here.') };
    const rows = farms.map((f, i) => {
      const own = list(f.ownFields).filter(isObj), area = f.circleNow, waiting = isObj(area) ? list(area.waiting).length : 0;
      const stage = obj(f.safety).stage, seen = obj(f.itsPeopleAndOxenSeenOnFields), inside = num(seen.onFieldsInsideItsCircle), outside = num(seen.onOtherFields);
      return h('tr', null,
        cell([h('b', null, farms.length > 1 ? 'Farmhouse ' + (i + 1) : 'Farmhouse'), f.built === false ? h('span', { class: 'chip mod-inline' }, 'Being built') : f.paused ? h('span', { class: 'chip mod-inline' }, 'Paused') : null],
          [f.region && f.region !== '?' ? f.region : null, num(f.workerFamilies) != null ? count(num(f.workerFamilies), 'family', 'families') : null].filter(Boolean).join(' · ')),
        cell(own.length ? count(own.length, 'field') : h('span', { class: 'dim' }, 'None: the game decides'),
          own.map(o => fieldName(o) + (o.state ? ', ' + o.state : '') + (num(o.atWork) ? ' (' + fmt(num(o.atWork)) + ' at work)' : '')).join(' · ')),
        cell(isObj(area) ? (num(area.radiusMetres) != null ? fmt(num(area.radiusMetres)) + ' m radius' : 'Limited') : /lifted/.test(String(area)) ? 'No limit for now' : 'No limit',
          isObj(area) ? [area.placedBy === 'you' ? 'set by you' : 'kept by the mod', waiting ? count(waiting, 'own field') + ' waiting ' + (waiting === 1 ? 'its' : 'their') + ' turn' : null].filter(Boolean).join(', ') : null),
        cell([f.why ? sentence(words(f.why)) : null, stage && stage !== 'none' ? h('span', { class: 'chip warn mod-inline' }, 'Limit eased') : null],
          f.lastEvent && f.lastEvent !== 'none' ? 'Last: ' + words(f.lastEvent) : null,
          inside == null ? null : 'Its people and oxen were seen ' + count(inside, 'time') + ' on fields inside its work area and ' + (outside ? count(outside, 'time') : 'never') + ' on another.'));
    });
    const picks = num(d.placementsTaken) || 0, moves = num(d.circlesWritten) || 0, trips = num(d.safetyValveTrips) || 0;
    const facts = [['Fields', count(fields.length, 'field') + ', ' + (taken ? fmt(taken) + ' of them a farmhouse’s own' : 'none of them a farmhouse’s own yet')]];
    if (picks || moves) facts.push(['Since the game was started', 'You changed a farmhouse’s own fields ' + count(picks, 'time') + '; the mod set a work area ' + count(moves, 'time') + '.']);
    if (trips) facts.push(['Limit eased', count(trips, 'time') + ', because own fields needed work and nobody came to them.']);
    const how = d.pickByPlacing === false
      ? 'Picking fields is switched off (“Pick fields with a small work area” under Farmhouse fields). Lists already made are kept.'
      : 'To give a farmhouse a field of its own, make its work area small and place it on that field; place it there again to take the field off. A field is inside a work area when its middle is. Resetting the work area hands the farmhouse back to the game.';
    return {
      summary: count(farms.length, 'farmhouse') + ' · ' + (withOwn ? fmt(withOwn) + ' with own fields' : 'none with own fields'),
      chips,
      body: [UI.table(['Farmhouse', 'Own fields', 'Work area', 'What it is doing'], rows, 'compact mod-tbl'),
        h('p', { class: 'help' }, how + (farms.some(f => isObj(f.itsPeopleAndOxenSeenOnFields)) ? ' Hover the last column to see where a farmhouse’s people were seen at work.' : '')),
        h('div', { class: 'mod-facts' }, UI.kv(facts))]
    };
  }

  function popupsBody(d) {
    const every = num(d.showAtMostEveryDays) || 0, last = num(d.lastRoyalTaxDayOnThisMap), shown = num(d.royalTaxShownWithMessage) || 0, accepted = num(d.royalTaxAcceptedForYou) || 0;
    // "royal_tax x2": a kind of message and how often the game has shown it
    const seen = list(d.popupsSeenThisRun).map(s => { const m = /^(.*) x(\d+)$/.exec(String(s)); return m ? pretty(m[1]) + (Number(m[2]) > 1 ? ' (' + m[2] + ' times)' : '') : pretty(String(s)); });
    const facts = [];
    facts.push(['Last shown on this map', last == null ? 'Not yet' : 'Game day ' + fmt(last) + (every && d.neverShow !== true ? '; not again before game day ' + fmt(last + every) : '')]);
    facts.push(['Since the game was started', shown || accepted ? sentence([shown ? 'shown with its words ' + count(shown, 'time') : null, accepted ? 'accepted for you ' + count(accepted, 'time') : null].filter(Boolean).join(', ')) : 'No royal tax message yet.']);
    if (seen.length) facts.push(['Messages the game has shown', seen.join(', ')]);
    if (typeof d.lastMessage === 'string' && d.lastMessage !== 'none') facts.push(['The words', d.lastMessage]);
    return {
      summary: d.neverShow === true ? 'never shown' : every ? 'shown at most once in ' + count(every, 'game day') : 'shown every time the tax rises',
      chips: [offChip(d), d.enabled !== false && d.watching === false ? h('span', { class: 'chip' }, 'Not watching yet') : null],
      body: [
        h('p', { class: 'help' }, 'The game’s “Royal Tax increased” message has no words and no picture. The mod writes the words, with the amount now expected, and accepts the message for you when it comes again too soon.'
          + (d.enabled !== false && d.watching === false ? ' It can only step in once the game has shown its first message since it was started.' : '')),
        h('div', { class: 'mod-facts' }, UI.kv(facts))]
    };
  }

  // compat_status: features the mod switched off because the game no longer has what they need, or paused after repeated errors
  function compatBody(d) {
    const mods = obj(d.modules), names = Object.keys(mods).filter(n => isObj(mods[n])).sort();
    const nameOf = n => (featureOf(n) || { title: pretty(n) }).title;
    const having = state => names.filter(n => mods[n].state === state);
    const off = having('switched off').concat(having('paused')), forced = having('forced on'), stale = having('out of date');
    const extras = names.filter(n => list(mods[n].warnings).length);
    const facts = [['Game version', String(d.gameVersion || 'not read yet') + (d.previousVersion && d.previousVersion !== 'none' ? ' (updated from ' + d.previousVersion + (d.versionChangedAt && d.versionChangedAt !== 'none' ? ' on ' + d.versionChangedAt : '') + ')' : '')]];
    for (const n of off) facts.push([nameOf(n), sentence(cap(plain(mods[n].state + ': ' + (mods[n].reason || 'no reason given'))))]);
    for (const n of forced) facts.push([nameOf(n), sentence(cap(plain(mods[n].reason || 'forced on')))]);
    for (const n of stale) facts.push([nameOf(n), sentence('Its report may be out of date: ' + plain(mods[n].reason || ''))]);
    return {
      summary: d.checksOn === false ? 'checks are off' : off.length ? count(off.length, 'feature') + ' switched off' : 'every feature fits this game',
      chips: [off.length ? h('span', { class: 'chip' }, 'Switched off: ' + off.map(nameOf).join(', ')) : null],
      body: [
        h('p', { class: 'help' }, 'The mod checks that each feature still finds what it needs in the game, and switches off any that would not, instead of letting it misbehave after a game update. One can be forced on anyway under Tuning (Compat, FORCE_ON_ and its name).'),
        h('div', { class: 'mod-facts' }, UI.kv(facts)),
        extras.length ? disclosure('compat:extras', 'Extras the game no longer has (' + count(extras.length, 'feature') + ' still working without them)',
          () => h('div', { class: 'mod-facts' }, UI.kv(extras.map(n => [nameOf(n), list(mods[n].warnings).join('; ')])))) : null]
    };
  }

  // plugins_status: other people's plugins (game\PLUGINS.md), each with what it listens to, its commands and its log
  function pluginsBody(d) {
    const ps = list(d.plugins).filter(isObj), running = ps.filter(p => p.state === 'running'), bad = ps.filter(p => p.state === 'failed' || p.state === 'refused' || p.state === 'missing');
    const STATE = { running: 'Running', failed: 'Failed', refused: 'Refused', missing: 'Missing', off: 'Off', reloading: 'Reloading' };
    const card = p => h('div', { class: 'mod-plugin' },
      h('div', { class: 'row tight' }, h('b', null, p.title || p.name), p.version ? h('span', { class: 'dim small' }, 'v' + p.version) : null,
        h('span', { class: 'chip' + (p.state === 'running' ? ' mod-ok' : p.state === 'off' ? '' : ' bad') }, STATE[p.state] || String(p.state)),
        p.builtin ? h('span', { class: 'chip', 'data-tip': 'One of the mod’s own features, run as a plugin. A line -' + p.name + ' in plugins.txt switches it off.' }, 'Built-in') : null,
        p.author && !p.builtin ? h('span', { class: 'dim small' }, 'by ' + p.author) : null),
      p.about ? h('p', { class: 'help', style: 'margin:4px 0' }, p.about) : null,
      p.error ? h('p', { class: 'mod-warn', style: 'margin:4px 0' }, sentence(String(p.error))) : null,
      h('div', { class: 'mod-facts' }, UI.kv([
        list(p.listens).length ? ['Listens to', list(p.listens).join(', ') + (p.calls ? ' (' + count(p.calls, 'call') + ', ' + p.ms + ' ms in all)' : '')] : null,
        list(p.failing).length ? ['Failing', list(p.failing).join('; ')] : null,
        list(p.commands).length ? ['Commands', list(p.commands).join(', ')] : null,
        list(p.services).length ? ['Answers', list(p.services).join(', ')] : null,
        list(p.levers).length ? ['Writes to the game', list(p.levers).slice(-3).join('; ')] : null,
        list(p.log).length ? ['Said lately', list(p.log).slice(-3).join(' · ')] : null])));
    // the mod's own features (built-in plugins) in one table, the costliest first; the added plugins as cards
    const builtin = ps.filter(p => p.builtin), added = ps.filter(p => !p.builtin);
    const perPass = p => p.calls ? p.ms / p.calls : 0;
    const featureTable = () => UI.table(['Feature', 'State', 'Cost a pass', 'Runs', 'Failing'], builtin.slice().sort((a, b) => perPass(b) - perPass(a)).map(p => h('tr', null,
      h('td', null, h('b', null, p.title || p.name), h('div', { class: 'dim small' }, p.about || '')),
      h('td', null, h('span', { class: 'chip' + (p.state === 'running' ? ' mod-ok' : p.state === 'off' ? '' : ' bad') }, STATE[p.state] || String(p.state))),
      h('td', { class: 'right' + (perPass(p) > 5 ? ' bad' : '') }, p.calls ? perPass(p).toFixed(1) + ' ms' : '–'),
      h('td', { class: 'right dim' }, p.calls || '–'),
      h('td', { class: list(p.failing).length ? 'bad' : 'dim' }, list(p.failing).length ? list(p.failing).join('; ') : (p.error ? sentence(String(p.error)) : 'none')))), 'compact');
    return {
      summary: ps.length ? count(builtin.filter(p => p.state === 'running').length, 'feature') + ' and ' + count(added.filter(p => p.state === 'running').length, 'added plugin') + ' running' + (bad.length ? ', ' + bad.length + ' not' : '') : 'none switched on',
      chips: [bad.length ? h('span', { class: 'chip bad' }, 'Not running: ' + bad.map(p => p.title || p.name).join(', ')) : null],
      body: [
        h('p', { class: 'help' }, 'Every feature of the mod is a built-in plugin; other people’s plugins sit beside them, each in its own folder under ', h('span', { class: 'mono' }, String(d.folder || 'plugins/')),
          '. Added plugins named in ', h('span', { class: 'mono' }, 'plugins.txt'), ' run; a line -name there switches a feature off. Settings are under Tuning. Writing one: PLUGINS.md beside the mod. Domesday API ' + (d.api || '?') + '.'),
        added.length ? h('div', { class: 'mod-plugins' }, added.map(card)) : h('p', { class: 'dim small' }, 'No added plugins switched on.'),
        builtin.length ? disclosure('plugins:features', 'The mod’s ' + builtin.length + ' features, by cost', featureTable) : null]
    };
  }

  // main: the report a block is built from; owns: every report whose raw answer belongs under its "Details"
  const BLOCKS = [
    { title: 'Plugins', icon: 'sliders', main: 'plugins_status', owns: /^plugins/, build: pluginsBody },
    { title: 'Game updates', icon: 'info', main: 'compat_status', owns: /^compat/, build: compatBody },
    { title: 'Retinue', icon: 'shield', main: 'retinue', owns: /^(retinue|quirks|training|service_record)/, build: retinueBody },
    { title: 'Workers', icon: 'users', main: 'workshop_expertise_status', owns: /^workshop_/, build: workersBody },
    { title: 'Hunting and fishing', icon: 'fish', main: 'stewardship_status', owns: /^stewardship/, build: stewardBody },
    { title: 'Ox driving', icon: 'field', main: 'animal_handling_status', owns: /^animal_handling/, build: oxBody },
    { title: 'Farmhouse fields', icon: 'grid', main: 'farm_fields_status', owns: /^farm_fields/, build: fieldsBody },
    { title: 'Unfinished parts of the game', icon: 'house', main: 'buildings_wip_status', owns: /^(buildings_wip|frontier)/, build: unfinishedBody },
    { title: 'Diplomacy', icon: 'chronicle', main: 'diplomacy_status', owns: /^diplomacy/, build: diplomacyBody },
    { title: 'Village events', icon: 'flag', main: 'events_status', owns: /^events/, build: eventsBody },
    { title: 'Royal tax message', icon: 'crown', main: 'popups_status', owns: /^popups/, build: popupsBody },
    { title: 'Keyboard', icon: 'cursor', main: 'keys_status', owns: /^keys/, build: keysBody },
    { title: 'Records and saves', icon: 'save', main: 'records_status', owns: /^records/, build: recordsBody }
  ];

  // ---------- in the game right now: drawing ----------
  // the line that says how fresh the page is; a refresh that failed is said here and above the tuning cards
  function drawStamp() {
    if (!S.host) return;
    const trouble = S.failed ? 'Could not refresh at ' + clock(S.failed.at) + '. ' + S.failed.why + (S.readAt ? ' Showing what was read at ' + clock(S.readAt) + '.' : '') : '';
    const el = S.host.stamp; el.innerHTML = '';
    put(el, S.loading ? h('span', { class: 'spin' }) : null,
      trouble ? h('span', { class: 'mod-warn' }, trouble) : S.readAt ? 'Read from the game at ' + clock(S.readAt) + '.' : 'Reading from the game…');
    S.host.tuneNote.textContent = trouble && S.modules ? trouble : '';
  }
  // redraws the blocks; left alone when nothing the player can see has changed, so a tooltip or a selection survives
  function drawLive(force) {
    if (!S.host) return;
    const box = S.host.live, next = h('div', null);
    if (!S.readAt) next.append(S.failed ? UI.note('Nothing could be read from the game yet. ' + S.failed.why, 'warn') : h('div', { class: 'mod-wait' }, h('span', { class: 'spin' }), 'Asking the game…'));
    else {
      const others = Object.keys(S.reports).filter(name => !BLOCKS.some(b => b.owns.test(name))).sort();
      put(next, BLOCKS.map(block), others.length ? h('div', { class: 'mod-block' }, h('div', { class: 'row' }, icon('info', 18), h('b', null, 'Other reports from the mod')), dumps('others', others)) : null);
    }
    if (!force && box.firstChild && box.firstChild.innerHTML === next.innerHTML) return;
    const scrolls = {}; box.querySelectorAll('pre[data-dump]').forEach(p => { scrolls[p.getAttribute('data-dump')] = p.scrollTop; });
    box.innerHTML = ''; box.append(next);
    box.querySelectorAll('pre[data-dump]').forEach(p => { p.scrollTop = scrolls[p.getAttribute('data-dump')] || 0; });
  }

  // ---------- connection ----------
  function drawConnection() {
    if (!S.host) return;
    const el = S.host.conn, s = GameLink.st, l = GameLink.label(), up = alive();
    el.innerHTML = '';
    S.host.jump.classList.toggle('hidden', !up); S.host.tuningSec.classList.toggle('hidden', !up); S.host.liveSec.classList.toggle('hidden', !up);
    if (GameLink.supported === false) { el.append(UI.note('The Domesday program that is running is older than this page and has no game link. Close its window and start Domesday again.', 'warn')); return; }
    if (!s) { el.append(UI.spinner('Looking for the game…')); return; }
    const fact = (ok, text) => h('span', { class: 'mod-fact' }, h('span', { class: 'gl-state ' + (ok ? 'ok' : 'no') }, icon(ok ? 'check' : 'minus', 12)), text);
    const linkBtn = (label, cls) => h('button', { class: cls, onclick: () => GameLink.open() }, icon('plug', cls === 'small' ? 14 : 16), label);
    el.append(h('div', { class: 'gl-status mod-conn ' + l.tone }, h('i', { class: 'dot' }), h('b', null, l.text),
      h('span', { class: 'mod-facts-row grow' },
        fact(s.found, s.found ? 'Manor Lords found' : 'Manor Lords not found'),
        fact(s.modInstalled, s.modInstalled ? 'Mod installed' : 'Mod not installed'),
        fact(s.alive, s.alive ? 'Game running' + (s.level ? ' on ' + D.levelName(s.level) : '') : 'Game not running')),
      linkBtn('Game link…', 'small')));
    if (up) return;
    if (!s.found) el.append(UI.empty('plug', 'Manor Lords was not found', 'Domesday could not find the game on this computer. The game link shows where it looked.', linkBtn('Open the game link', '')));
    else if (!s.modInstalled) el.append(UI.empty('plug', 'The mod is not installed', 'This page shows and tunes the mod in the running game. To install the mod, double-click Install.cmd in the Masterwork folder you downloaded, then start Manor Lords.', linkBtn('Open the game link', '')));
    else el.append(UI.empty('plug', 'The game is not running', 'Start Manor Lords with the mod to see and tune it here.' + (s.ageSec != null ? ' The game was last heard ' + GameLink.ago(s.ageSec) + '.' : '')));
  }
  // the game came, went, or loaded another map: what the page holds belongs to the game as it was
  function onLink() {
    if (!onScreen()) return;
    S.reports = {}; S.readAt = 0; S.failed = null;
    if (!alive()) { S.modules = null; S.modulesKey = ''; S.settingsError = ''; }
    drawConnection(); drawTuning(); drawLive(true); drawStamp();
    refresh();
  }

  // ---------- the page ----------
  function mount(host) {
    const page = UI.page('Mod', 'What the Domesday mod is doing in the running game, and the dials to tune it. Nothing here touches the save you have open.',
      [h('button', { onclick: refreshNow }, icon('refresh'), 'Refresh')]);
    host.append(page);
    const jumpTo = (label, anchor) => h('button', { class: 'small ghost', onclick: () => Views.scrollTo(anchor) }, label);
    const conn = h('div'), tuning = h('div', { class: 'mod-tuning' }), tuneNote = h('p', { class: 'mod-warn mod-tune-note' }), live = h('div'), stamp = h('span', { class: 'dim mod-stamp' });
    const jump = h('div', { class: 'toolbar' }, jumpTo('Tuning', 'tuning'), jumpTo('In the game right now', 'in'));
    const tuningSec = UI.section('Tuning', tuneNote, tuning);
    const liveSec = UI.section('In the game right now',
      h('div', { class: 'toolbar' }, stamp, h('span', { class: 'grow' }),
        UI.check('Refresh every 10 seconds', S.auto, v => { S.auto = v; store.set('mod.auto', v); }),
        h('button', { class: 'small', onclick: refreshNow }, icon('refresh', 14), 'Refresh now')),
      live);
    page.body.append(jump, UI.section('Connection', conn), tuningSec, liveSec);
    S.host = { page, conn, tuning, tuneNote, live, stamp, jump, tuningSec, liveSec };
    drawConnection(); drawTuning(); drawLive(true); drawStamp();
    refresh(); schedule(REFRESH_MS);
  }

  return { mount, onLink, state: S };
})();

Object.assign(Views, { mod(host) { ModPage.mount(host); } });
D.on('gamelink', () => ModPage.onLink());
