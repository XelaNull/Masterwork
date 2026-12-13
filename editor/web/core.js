// Domesday core: shared state, the API helpers, toasts, dialogs and the property-tree component.
const D = {
  world: null, grid: null, terrain: null, analysis: null, status: null,
  labels: JSON.parse(JSON.stringify(DEFAULT_LABELS)),
  listeners: {}, view: 'library'
};

// ---------- tiny DOM helpers ----------
function h(tag, attrs, ...kids) {
  const e = document.createElement(tag);
  if (attrs) for (const k in attrs) {
    const v = attrs[k];
    if (v == null || v === false) continue;
    if (k === 'class') e.className = v;
    else if (k === 'html') e.innerHTML = v;
    else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k === 'style' && typeof v === 'object') Object.assign(e.style, v);
    else if (k in e && k !== 'list') e[k] = v;
    else e.setAttribute(k, v);
  }
  for (const c of kids.flat(9)) if (c != null && c !== false) e.append(c.nodeType ? c : document.createTextNode(c));
  return e;
}
const $ = s => document.querySelector(s);
// append that skips null and false (the native one would print them)
const put = (el, ...kids) => { for (const c of kids.flat(9)) if (c != null && c !== false) el.append(c.nodeType ? c : document.createTextNode(c)); return el; };
const fmt = (n, d = 0) => n == null ? '' : Number(n).toLocaleString('en-US', { maximumFractionDigits: d, minimumFractionDigits: d });
const m = cm => Math.round(cm / 100);
const dist = (ax, ay, bx, by) => Math.hypot(ax - bx, ay - by);
const pct = v => Math.round(v / 2.55);
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const store = {
  get(key, def) { try { const v = localStorage.getItem('domesday.' + key); return v == null ? def : JSON.parse(v); } catch (e) { return def; } },
  set(key, v) { try { localStorage.setItem('domesday.' + key, JSON.stringify(v)); } catch (e) { } }
};

// ---------- events ----------
D.on = (ev, fn) => { (D.listeners[ev] = D.listeners[ev] || []).push(fn); };
D.emit = (ev, a) => { for (const fn of D.listeners[ev] || []) try { fn(a); } catch (e) { console.error(e); } };

// ---------- toasts ----------
D.toast = (msg, kind) => {
  if (!msg) return;
  const box = $('#toasts');
  const t = h('div', { class: 'toast ' + (kind || ''), role: 'status' },
    icon(kind === 'err' ? 'warning' : kind === 'ok' ? 'check' : 'info', 16), h('span', null, msg));
  t.onclick = () => t.remove();
  box.append(t);
  while (box.children.length > 4) box.firstChild.remove();
  setTimeout(() => t.remove(), kind === 'err' ? 9000 : 4200);
};

// ---------- API ----------
D.api = {
  async get(p) {
    const r = await fetch(p);
    if (!r.ok) { const e = new Error((await r.json().catch(() => ({}))).error || r.statusText); e.status = r.status; throw e; }
    return r.json();
  },
  async text(p) { const r = await fetch(p); return r.text(); },
  async bin(p) { const r = await fetch(p); if (!r.ok) throw new Error('no data'); return new Uint8Array(await r.arrayBuffer()); },
  async post(p, body, raw) {
    const r = await fetch(p, { method: 'POST', headers: { 'Content-Type': raw ? 'application/octet-stream' : 'application/json' }, body: raw ? body : JSON.stringify(body || {}) });
    const j = await r.json().catch(() => ({}));
    if (!r.ok) { const e = new Error(j.error || r.statusText); e.status = r.status; throw e; }
    return j;
  }
};
// turns "the program is older than this page" errors into something a person can act on
D.friendly = e => {
  const msg = String((e && e.message) || e);
  const op = /unknown operation '([^']+)'/.exec(msg);
  if (op) return 'The Domesday program that is running is older than this page and cannot do this yet (“' + op[1] + '”). Close its window and start Domesday again.';
  if (/unknown endpoint/.test(msg) || (e && e.status === 404 && /not found/i.test(msg))) return 'The Domesday program that is running is older than this page and cannot do this yet. Close its window and start Domesday again.';
  return msg.charAt(0).toUpperCase() + msg.slice(1);
};

// run a mutating call, show its message, refresh the world
D.run = async (fn, opts = {}) => {
  try {
    const r = await fn();
    if (r && r.msg && !opts.quiet) D.toast(r.msg, 'ok');
    if (!opts.noRefresh) await D.refresh(opts);
    return r;
  } catch (e) {
    D.toast(D.friendly(e), 'err');
    if (opts.refreshOnError !== false) await D.refresh(opts).catch(() => { });
    return null;
  }
};
D.op = (body, opts) => D.run(() => D.api.post('/api/op', body), opts);
D.set = (path, value, desc, opts) => D.run(() => D.api.post('/api/set', { path, value, desc }), Object.assign({ quiet: true }, opts));
D.arr = (path, op, index, value, opts) => D.run(() => D.api.post('/api/array', { path, op, index, value }), opts);
D.undo = () => D.run(() => D.api.post('/api/undo'), { grid: true });
D.redo = () => D.run(() => D.api.post('/api/redo'), { grid: true });

D.refresh = async (opts = {}) => {
  D.status = await D.api.get('/api/status');
  if (!D.status.open) { D.world = null; D.grid = null; D.emit('world'); return; }
  D.world = await D.api.get('/api/world');
  if (opts.grid || !D.grid) {
    try { D.grid = await D.api.bin('/api/grid'); } catch (e) { D.grid = null; }
    D.analysis = null; D.emit('grid');
  }
  if (opts.terrain || !D.terrain) {
    try { const b = await D.api.bin('/api/terrain'); D.terrain = { h: new Float32Array(b.buffer, 0, 65536), conf: new Uint8Array(b.buffer, 262144, 65536) }; } catch (e) { D.terrain = null; }
    D.emit('terrain');
  }
  const level = D.world.meta.level;
  if (D.notesLevel !== level) await D.loadNotes(level);
  if (MapData.level !== level) MapData.load(level);   // not awaited: imagery and survey arrive when they arrive
  D.emit('world');
};

// per-map notes: roads you traced and the picture underlay with its alignment
D.mapNotes = { roads: [], underlay: null }; D.underlayImg = null; D.notesLevel = null;
D.loadNotes = async level => {
  D.notesLevel = level;
  try { const n = await D.api.get('/api/mapnotes?level=' + encodeURIComponent(level)); D.mapNotes = { roads: n.roads || [], underlay: n.underlay || null }; }
  catch (e) { D.mapNotes = { roads: [], underlay: null }; }
  D.underlayImg = null;
  if (D.mapNotes.underlay) {
    const img = new Image();
    img.onload = () => { D.underlayImg = img; D.emit('notes'); };
    img.src = '/api/underlay?level=' + encodeURIComponent(level) + '&t=' + Date.now();
  }
};
D.saveNotes = () => D.api.post('/api/mapnotes?level=' + encodeURIComponent(D.notesLevel), D.mapNotes).catch(e => D.toast(e.message, 'err'));
// discard: the person agreed to drop unsaved changes. Without it the program refuses (409) while the open save has
// unsaved changes, which also catches changes this page did not know about (another tab); then it asks here.
D.openSlot = async (slot, discard) => {
  try {
    const r = await D.api.post('/api/open', { slot, discard: !!discard });
    D.grid = null; D.terrain = null; D.analysis = null;
    D.toast(r.msg, 'ok');
    await D.refresh({ grid: true, terrain: true });
    D.go('atlas'); Atlas.sel = null; Atlas.fit(); Atlas.draw(); Atlas.inspect();
  } catch (e) {
    if (e.status === 409 && !discard) { if (await D.ask('Unsaved changes', 'The save you have open has changes that were not saved to the game. Open another anyway?', 'Open')) return D.openSlot(slot, true); return; }
    D.toast(D.friendly(e), 'err');
  }
};
D.loadLabels = async () => {
  try {
    const l = await D.api.get('/api/labels');
    for (const k of ['goods', 'buildings']) Object.assign(D.labels[k], l[k] || {});
    if (l.crops && l.crops.length === 3) D.labels.crops = l.crops;
  } catch (e) { }
};
D.saveLabels = () => D.api.post('/api/labels', D.labels).catch(e => D.toast(e.message, 'err'));
D.buildingName = t => D.labels.buildings[t] || ('Building type ' + t);
D.cropName = c => D.labels.crops[c];
D.regionName = i => (D.world && D.world.regions[i]) ? D.world.regions[i].name.trim() : 'no region';
D.lordName = i => i < 0 || !D.world || !D.world.lords[i] ? 'nobody' : D.world.lords[i].name;
D.levelName = l => String(l || '').replace(/_/g, ' ');

// ---------- dialogs ----------
D.modal = (node, opts = {}) => {
  const box = $('#modal');
  if (!box.classList.contains('hidden')) D.closeModal();
  box.innerHTML = ''; box.append(node); box.classList.remove('hidden');
  box.onmousedown = e => { if (e.target === box) D.closeModal(); };
  D._onModalClose = opts.onClose || null;
  const first = node.querySelector('[data-autofocus]') || node.querySelector('.dlg-body input:not([type=checkbox]):not([type=radio]), .dlg-body select, .dlg-body textarea') || node.querySelector('button.primary');
  if (first) setTimeout(() => first.focus(), 0);
};
D.closeModal = () => {
  const box = $('#modal'); if (box.classList.contains('hidden')) return false;
  box.classList.add('hidden'); box.innerHTML = '';
  const fn = D._onModalClose; D._onModalClose = null; if (fn) fn();
  return true;
};
D.modalOpen = () => !$('#modal').classList.contains('hidden');
// a standard dialog: title bar with a close button, scrolling body, optional footer
D.dialog = ({ title, lead, body, foot, cls, onClose }) => {
  const dlg = h('div', { class: 'dlg ' + (cls || ''), role: 'dialog', 'aria-label': title },
    h('div', { class: 'dlg-head' }, h('h2', null, title), h('button', { class: 'icon ghost', 'data-tip': 'Close', 'data-key': 'Esc', onclick: () => D.closeModal() }, icon('close'))),
    h('div', { class: 'dlg-body' }, lead ? h('p', { class: 'lead' }, lead) : null, body),
    foot ? h('div', { class: 'dlg-foot' }, foot) : null);
  D.modal(dlg, { onClose });
  return dlg;
};
D.ask = (title, text, okLabel = 'Yes', opts = {}) => new Promise(res => {
  let answer = false;
  D.dialog({
    title, cls: 'narrow', body: h('p', null, text), onClose: () => res(answer),
    foot: [h('button', { onclick: () => D.closeModal() }, 'Cancel'), h('button', { class: opts.danger ? 'primary danger' : 'primary', onclick: () => { answer = true; D.closeModal(); } }, okLabel)]
  });
});
D.prompt = (title, label, value = '', opts = {}) => new Promise(res => {
  let answer = null;
  const inp = h('input', { type: opts.type || 'text', value, 'data-autofocus': '', style: { width: '100%' }, onkeydown: e => { if (e.key === 'Enter') { answer = inp.value; D.closeModal(); } } });
  D.dialog({
    title, cls: 'narrow', body: [h('label', { class: 'field' }, h('span', null, label), inp), opts.help ? h('p', { class: 'help' }, opts.help) : null], onClose: () => res(answer),
    foot: [h('button', { onclick: () => D.closeModal() }, 'Cancel'), h('button', { class: 'primary', onclick: () => { answer = inp.value; D.closeModal(); } }, opts.ok || 'OK')]
  });
  setTimeout(() => inp.select(), 10);
});

// ---------- calendar helpers (day 1 = 1 January) ----------
D.dayToDate = day => {
  let d = clamp(day, 1, 365);
  for (let i = 0; i < 12; i++) { if (d <= MONTHS[i][1]) return { month: i, dom: d }; d -= MONTHS[i][1]; }
  return { month: 11, dom: 31 };
};
D.dateToDay = (month, dom) => { let d = 0; for (let i = 0; i < month; i++) d += MONTHS[i][1]; return d + Math.min(dom, MONTHS[month][1]); };
D.season = day => { const mth = D.dayToDate(day).month; return mth <= 1 || mth === 11 ? 'Winter' : mth <= 4 ? 'Spring' : mth <= 7 ? 'Summer' : 'Autumn'; };
D.dateText = (day, year) => { const d = D.dayToDate(day); return d.dom + ' ' + MONTHS[d.month][0] + ', year ' + year; };

// ---------- property tree (used by the Ledger, Rules and Chronicle) ----------
// opts: { friendly: bool, open: levels to pre-expand, filter: fn(item) -> bool, onChange, limit }
D.tree = (path, opts = {}) => {
  const root = h('div', { class: 'tree' });
  const noteOf = name => NOTES[name] || [];

  const editor = (it, full) => {
    const commit = v => D.set(full, v, 'Set ' + (noteOf(it.name)[0] || it.name), { quiet: false }).then(() => opts.onChange && opts.onChange());
    const vt = it.vt, v = it.v;
    if (vt === 'bool') return h('input', { type: 'checkbox', checked: !!v, onchange: e => commit(e.target.checked) });
    if (vt === 'int' || vt === 'float') return h('input', { type: 'number', step: vt === 'int' ? 1 : 'any', value: v == null ? '' : v, onchange: e => { if (e.target.value !== '') commit(Number(e.target.value)); } });
    if (vt === 'str' || vt === 'enum') return h('input', { type: 'text', class: String(v || '').length > 22 ? 'wide' : '', value: v == null ? '' : v, onchange: e => commit(e.target.value) });
    if (vt === 'datetime') return h('input', { type: 'datetime-local', step: 1, class: 'wide', value: v, onchange: e => commit(e.target.value) });
    if (['vec3', 'vec2', 'quat', 'lcolor', 'color'].includes(vt)) {
      const txt = (v || []).map(x => x == null ? 'NaN' : (Math.abs(x) >= 100 ? Math.round(x * 10) / 10 : Math.round(x * 10000) / 10000)).join(', ');
      const inp = h('input', {
        type: 'text', class: 'wide', value: txt, onchange: e => {
          const a = e.target.value.split(',').map(s => Number(s.trim()));
          if (a.length !== (v || []).length || a.some(isNaN)) { D.toast('Expected ' + (v || []).length + ' numbers separated by commas', 'err'); e.target.value = txt; return; }
          commit(a);
        }
      });
      if (vt === 'color') return [h('span', { class: 'swatch', style: { background: `rgb(${v[2]},${v[1]},${v[0]})` } }), inp];
      return inp;
    }
    return h('span', { class: 'ct' }, String(v));
  };

  const load = async (box, p, depth) => {
    box.innerHTML = '';
    let data;
    try { data = await D.api.get('/api/tree?path=' + encodeURIComponent(p) + '&limit=' + (opts.limit || 150)); }
    catch (e) { box.append(h('div', { class: 'ct' }, e.message)); return; }
    let shown = 0;
    const render = (items, parentIsArray) => {
      for (const it of items) {
        if (opts.filter && depth === 0 && !opts.filter(it)) continue;
        shown++;
        const full = p ? p + '/' + it.seg : it.seg, n = noteOf(it.name), isBox = it.kind !== 'value' && it.kind !== 'opaque';
        const kids = h('div', { class: 'n' }); let open = false;
        const tw = h('span', { class: 'tw' + (isBox ? '' : ' leaf') }, isBox ? icon('chevronRight', 12) : null);
        const toggle = () => {
          if (!isBox) return;
          open = !open; tw.classList.toggle('open', open);
          if (open) load(kids, full, depth + 1); else kids.innerHTML = '';
        };
        tw.onclick = toggle;
        const label = opts.friendly && n[0] ? n[0] : it.name;
        const canAdd = it.kind === 'array' && /Name|Str|Int|Float|Enum/.test(it.type) && !/Struct/.test(it.type);
        const row = h('div', { class: 'r', 'data-path': full },
          tw,
          h('span', { class: 'nm' + (opts.friendly && n[0] ? ' friendly' : ''), title: (n[1] ? n[1] + '\n' : '') + full, ondblclick: toggle }, label),
          it.kind === 'entry' ? h('span', { class: 'lb' }, 'key ' + JSON.stringify(it.key)) : null,
          it.kind === 'value' ? editor(it, full) : h('span', { class: 'ct' }, it.n != null ? (it.kind === 'struct' ? '' : it.n + (it.n === 1 ? ' item' : ' items')) : ''),
          it.label ? h('span', { class: 'lb' }, it.label) : null,
          h('span', { class: 'ty' }, it.type),
          opts.friendly && n[1] ? h('span', { class: 'hp' }, n[1]) : null,
          h('span', { class: 'ops' },
            parentIsArray ? h('button', { class: 'icon ghost small', 'data-tip': 'Duplicate this entry', onclick: () => D.arr(p, 'dup', Number(it.seg)).then(() => load(box, p, depth)) }, icon('copy', 14)) : null,
            parentIsArray ? h('button', { class: 'icon ghost small danger', 'data-tip': 'Remove this entry', onclick: () => D.arr(p, 'remove', Number(it.seg)).then(() => load(box, p, depth)) }, icon('trash', 14)) : null,
            canAdd ? h('button', {
              class: 'icon ghost small', 'data-tip': 'Add an entry', onclick: async () => {
                const val = await D.prompt('Add an entry', 'Value to add to ' + it.name); if (val == null) return;
                await D.arr(full, 'add', 0, /Int|Float/.test(it.type) ? Number(val) : val);
                if (open) load(kids, full, depth + 1); else toggle();
              }
            }, icon('plus', 14)) : null,
            h('button', { class: 'icon ghost small', 'data-tip': 'Copy the path', onclick: () => { navigator.clipboard && navigator.clipboard.writeText(full); D.toast('Path copied: ' + full); } }, icon('open', 14))));
        box.append(row, kids);
        if (isBox && depth < (opts.open || 0)) toggle();
      }
    };
    render(data.items, data.total != null);
    if (depth === 0 && !shown) box.append(h('div', { class: 'ct', style: { padding: '4px' } }, 'Nothing here in this save.'));
    if (data.total != null && data.total > data.items.length) {
      let off = data.items.length;
      const more = h('button', {
        class: 'small', onclick: async () => {
          const d2 = await D.api.get('/api/tree?path=' + encodeURIComponent(p) + '&offset=' + off + '&limit=300');
          more.remove(); render(d2.items, true); off += d2.items.length;
          if (off < data.total) { more.textContent = 'Show more (' + off + ' of ' + data.total + ')'; box.append(more); }
        }
      }, 'Show more (' + off + ' of ' + data.total + ')');
      box.append(more);
    }
  };
  load(root, path || '', 0);
  root.reload = () => load(root, path || '', 0);
  return root;
};
