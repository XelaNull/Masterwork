// Domesday Atlas, part 1: state, coordinates, the map's chrome (tool bar, layers, status bar, hints).
// Drawing lives in atlas-render.js, mouse and keyboard in atlas-input.js, the side panel in atlas-inspector.js.
const HALF = 128000, GN = 1024, CELL = 250;

// the nine kinds of resource node: display name, badge colour, pictogram
const RES = {
  Clay: { label: 'Clay', color: '#c2623c', icon: 'clay' },
  Stone: { label: 'Stone', color: '#868c96', icon: 'stone' },
  Iron: { label: 'Iron', color: '#46546b', icon: 'iron' },
  Salt: { label: 'Salt', color: '#ece8df', icon: 'salt', ink: '#2b3038' },
  Berries: { label: 'Berries', color: '#b83280', icon: 'berries' },
  Mushrooms: { label: 'Mushrooms', color: '#8b5e3c', icon: 'mushrooms' },
  Fish: { label: 'Fish pond', color: '#2f7fc8', icon: 'fish' },
  Eel: { label: 'Eel waters', color: '#0f766e', icon: 'eel' },
  SmallGame: { label: 'Hare herd', color: '#5f8336', icon: 'hare' }
};
const RES_ORDER = ['Clay', 'Stone', 'Iron', 'Salt', 'Berries', 'Mushrooms', 'Fish', 'Eel', 'SmallGame'];
const BANDIT = { label: 'Bandit camp', color: '#c93a32', icon: 'swords' };
const CROP_COL = [[79, 143, 224], [88, 179, 104], [224, 113, 74]];
const resLabel = t => RES[t] ? RES[t].label : t;
const nodeName = n => n.rich ? 'Rich ' + resLabel(n.type).toLowerCase() : resLabel(n.type);
// a small round badge for lists and menus, matching the markers on the map
const resBadge = (type, rich, size) => {
  const st = RES[type] || (type === 'Bandits' ? BANDIT : { color: '#666', icon: 'help' }), s = size || 20;
  return h('span', { class: 'badge' + (rich ? ' rich' : '') + (type === 'Bandits' ? ' square' : ''), style: { background: st.color, color: st.ink || '#fff', width: s + 'px', height: s + 'px' } }, icon(st.icon, Math.round(s * 0.66)));
};

const Atlas = {
  view: { s: 0.003, ox: -HALF, oy: -HALF },
  tool: 'select', sel: null, hover: null, drag: null, field: null, measure: null, placing: null, swapFrom: null, mouse: null, warn: [],
  brush: { mode: 'raise', radius: 40, strength: 0.5, hard: 0.4, ch: [true, true, true], level: 85, protect: true },
  bands: [25, 50, 75],
  soilCv: document.createElement('canvas'), plainCv: document.createElement('canvas'), hillCv: document.createElement('canvas'), tintCv: document.createElement('canvas'),
  lineMask: null, mounted: false,

  LAYERS: [
    ['Terrain and water', [['hill', 'Terrain relief'], ['water', 'Rivers and lakes'], ['veins', 'Underground water'], ['trees', 'Fallen trees (woodland hint)']]],
    ['Things', [['nodes', 'Resources'], ['kids', 'Rocks, bushes and fishing spots'], ['buildings', 'Buildings'], ['units', 'People and animals'], ['bandits', 'Bandit camps'], ['mapRoads', 'Roads of the map'], ['roads', 'Roads you built'], ['known', 'Roads you traced or people walk']]],
    ['Aids', [['borders', 'Region borders'], ['tint', 'Who holds each region'], ['labels', 'Region names'], ['names', 'Resource names when close'], ['gridl', '500 m grid'], ['underlay', 'Picture underlay']]]
  ],
  layers: Object.assign({ hill: true, water: true, veins: false, trees: false, nodes: true, kids: true, buildings: true, units: true, bandits: true, mapRoads: true, roads: true, known: true, borders: true, tint: true, labels: true, names: true, gridl: false, underlay: true }, store.get('layers', {})),
  prefs: Object.assign({ base: 'imagery', soilOn: false, soilOpacity: 0.5, soilMode: 'overall', crop: 2, brightness: 100, contrast: 100, inspOpen: null }, store.get('atlas', {})),
  savePrefs() { store.set('atlas', this.prefs); store.set('layers', this.layers); },

  // ---------- coordinates ----------
  sx(wx) { return (wx - this.view.ox) * this.view.s; }, sy(wy) { return (wy - this.view.oy) * this.view.s; },
  wx(sx) { return sx / this.view.s + this.view.ox; }, wy(sy) { return sy / this.view.s + this.view.oy; },
  cellAt(wx, wy) { const c = Math.floor((wx + HALF) / CELL), r = Math.floor((wy + HALF) / CELL); return c < 0 || r < 0 || c >= GN || r >= GN ? -1 : (r * GN + c) * 4; },
  soilAt(wx, wy) { const i = this.cellAt(wx, wy); return i < 0 || !D.grid ? null : [D.grid[i], D.grid[i + 1], D.grid[i + 2], D.grid[i + 3]]; },
  regionAt(wx, wy) {
    if (this.regionMap) { const r = this.regionMap.at(wx, wy); if (r >= 0) return r; }
    let b = -1, bd = 1e18;
    for (const r of D.world.regions) { const d = (r.c[0] - wx) ** 2 + (r.c[1] - wy) ** 2; if (d < bd) { bd = d; b = r.i; } }
    return b;
  },
  // height in cm: the real grid captured from the game when there is one, else the estimate from saved positions
  zAt(wx, wy) {
    const real = MapData.heightAt(wx, wy); if (real != null) return real;
    if (!D.terrain) return null;
    const x = Math.floor((wx + HALF) / 1000), y = Math.floor((wy + HALF) / 1000);
    if (x < 0 || y < 0 || x > 255 || y > 255 || !D.terrain.conf[y * 256 + x]) return null;
    return D.terrain.h[y * 256 + x];
  },
  campDist(wx, wy) { const c = D.world.meta.camp; return dist(wx, wy, c[0], c[1]); },
  // the base map actually shown: imagery falls back to the drawn terrain when the map was never captured
  base() { const b = this.prefs.base; return b === 'imagery' && !MapData.ortho ? 'plain' : b; },
  soilVisible() { return this.base() === 'soil' || this.prefs.soilOn; },

  // ---------- view ----------
  fit() {
    const w = this.cv.clientWidth, hh = this.cv.clientHeight; if (!w) return;
    const s = Math.min(w, hh) / (2 * HALF) * 0.97;
    this.view = { s, ox: -w / s / 2, oy: -hh / s / 2 };
  },
  focus(wx, wy, metersAcross) {
    const w = this.cv.clientWidth, hh = this.cv.clientHeight;
    const s = clamp(Math.min(w, hh) / (metersAcross * 100), 0.0012, 0.6);
    this.view = { s, ox: wx - w / s / 2, oy: wy - hh / s / 2 }; this.draw();
  },
  centre(wx, wy) { const w = this.cv.clientWidth, hh = this.cv.clientHeight, s = this.view.s; this.view.ox = wx - w / s / 2; this.view.oy = wy - hh / s / 2; this.draw(); },
  zoomAt(sx, sy, factor) {
    const wx = this.wx(sx), wy = this.wy(sy);
    this.view.s = clamp(this.view.s * factor, 0.0012, 0.6);
    this.view.ox = wx - sx / this.view.s; this.view.oy = wy - sy / this.view.s; this.draw();
  },
  zoomBy(factor) { this.zoomAt(this.cv.clientWidth / 2, this.cv.clientHeight / 2, factor); },
  goHome() { const c = D.world.meta.camp; this.focus(c[0], c[1], 900); },
  select(sel, opts = {}) {
    const regionChange = (sel && sel.kind === 'region') || this.tintSel >= 0;
    this.sel = sel;
    if (regionChange && this.regionMap) this.buildTint();
    if (sel && opts.focus) {
      const p = this.posOf(sel); if (p) this.focus(p[0], p[1], opts.focus);
    }
    if (sel && opts.reveal !== false) this.revealSelection();
    this.inspect(); this.draw();
  },
  // world position of a selectable thing
  posOf(sel) {
    const w = D.world; if (!sel || !w) return null;
    if (sel.kind === 'node') { const n = w.nodes[sel.i]; return n ? [n.x, n.y] : null; }
    if (sel.kind === 'building') { const b = w.buildings[sel.i]; return b ? [b.x, b.y] : null; }
    if (sel.kind === 'squad') { const q = w.squads[sel.i]; return q ? [q.x, q.y] : null; }
    if (sel.kind === 'region') { const r = w.regions[sel.i]; return r ? [r.c[0], r.c[1]] : null; }
    if (sel.kind === 'camp') return w.meta.camp;
    return null;
  },

  // ---------- mount ----------
  TOOLS: [
    ['select', 'cursor', 'Select and move', 'V'],
    ['hand', 'pan', 'Pan the map', 'H'],
    ['add', 'add', 'Add a resource or a bandit camp', 'A'],
    ['brush', 'brush', 'Soil brush', 'B'],
    ['field', 'field', 'Field check: drag a rectangle to read its soil', 'F'],
    ['measure', 'ruler', 'Measure a distance', 'M'],
    ['road', 'road', 'Trace roads, picture underlay', 'R']
  ],
  mount(host) {
    this.buildLuts();
    const cv = this.cv = h('canvas', { id: 'map', tabIndex: 0, 'aria-label': 'Map' });
    this.scratch = document.createElement('canvas');
    const toolBtn = ([t, ic, tip, key]) => h('button', { class: 'icon tool', 'data-tool': t, 'data-tip': tip, 'data-key': key, 'data-tip-side': 'right', 'aria-label': tip, onclick: e => this.setTool(t, e.currentTarget) }, icon(ic, 18));
    this.layersBtn = h('button', { class: 'icon tool', 'data-tip': 'Layers and base map', 'data-key': 'L', 'data-tip-side': 'right', 'aria-label': 'Layers', onclick: () => this.toggleLayers() }, icon('layers', 18));
    const tools = h('div', { id: 'tools', class: 'float tbar' }, this.TOOLS.map(toolBtn), h('div', { class: 'tbar-sep' }), this.layersBtn);
    const zoom = h('div', { id: 'zoom', class: 'float tbar' },
      h('button', { class: 'icon tool', 'data-tip': 'Zoom in', 'data-key': '+', 'data-tip-side': 'left', 'aria-label': 'Zoom in', onclick: () => this.zoomBy(1.5) }, icon('plus', 18)),
      h('button', { class: 'icon tool', 'data-tip': 'Zoom out', 'data-key': '−', 'data-tip-side': 'left', 'aria-label': 'Zoom out', onclick: () => this.zoomBy(1 / 1.5) }, icon('minus', 18)),
      h('div', { class: 'tbar-sep' }),
      h('button', { class: 'icon tool', 'data-tip': 'Show the whole map', 'data-key': '0', 'data-tip-side': 'left', 'aria-label': 'Whole map', onclick: () => { this.fit(); this.draw(); } }, icon('fit', 18)),
      h('button', { class: 'icon tool', 'data-tip': 'Go to your camp', 'data-key': 'C', 'data-tip-side': 'left', 'aria-label': 'Go to your camp', onclick: () => this.goHome() }, icon('camp', 18)));
    this.inspBtn = h('button', { id: 'inspToggle', class: 'icon tool float', 'data-tip': 'Show or hide the details panel', 'data-key': 'I', 'data-tip-side': 'left', 'aria-label': 'Details panel', onclick: () => this.showInspector(!this.inspOpen()) }, icon('panel', 18));
    this.optEl = h('div', { id: 'toolopts', class: 'float panel hidden' });
    this.legendEl = h('div', { id: 'legend', class: 'float panel hidden' });
    this.scaleEl = h('div', { id: 'scale' }, h('span'), h('i'));
    this.hintEl = h('div', { id: 'maphint', class: 'float hidden' });
    this.tipEl = h('div', { id: 'maptip', class: 'tooltip hidden' });
    this.insp = h('aside', { id: 'insp' });
    this.statusEl = h('div', { id: 'status' });
    this.buildStatus();
    this.root = h('div', { id: 'atlas' }, h('div', { id: 'mapwrap' }, cv, tools, this.optEl, zoom, this.inspBtn, this.legendEl, this.scaleEl, this.hintEl, this.tipEl), this.insp, this.statusEl);
    host.append(this.root);
    this.ctx = cv.getContext('2d');
    new ResizeObserver(() => this.resize()).observe(cv);
    this.bindInput();
    this.mounted = true;
    if (this.prefs.inspOpen == null) this.root.classList.toggle('insp-closed', window.innerWidth < 1000);
    else this.root.classList.toggle('insp-closed', !this.prefs.inspOpen);
    this.setTool('select'); this.resize(); this.fit(); if (D.world) this.status(null);
  },
  resize() {
    const cv = this.cv, dpr = window.devicePixelRatio || 1; if (!cv.clientWidth) return;
    cv.width = Math.round(cv.clientWidth * dpr); cv.height = Math.round(cv.clientHeight * dpr);
    this.renderNow();
  },
  inspOpen() { return !this.root.classList.contains('insp-closed'); },
  showInspector(on, remember) {
    if (!this.root || this.inspOpen() === on) return;
    this.root.classList.toggle('insp-closed', !on);
    if (remember !== false) { this.prefs.inspOpen = on; this.savePrefs(); }
  },

  setTool(t, anchor) {
    if (t === 'add') { this.addMenu(anchor || document.querySelector('#tools [data-tool=add]')); return; }
    this.tool = t; this.cancelModes();
    document.querySelectorAll('#tools button[data-tool]').forEach(b => b.classList.toggle('on', b.dataset.tool === t));
    this.setCursor();
    this.optEl.classList.toggle('hidden', t !== 'brush' && t !== 'road');
    if (t === 'brush') this.brushPanel();
    if (t === 'road') this.roadPanel(); else this.align = null;
    if (t !== 'field') this.field = null;
    if (t !== 'measure') this.measure = null;
    this.hint(); this.draw(); this.inspect();
  },
  setCursor(c) {
    if (!this.cv) return;
    const t = this.tool;
    this.cv.style.cursor = c || (this.placing || this.swapFrom != null ? 'crosshair' : t === 'hand' || this.space ? 'grab' : t === 'select' ? 'default' : 'crosshair');
  },
  // leave any "click somewhere next" mode; returns true if there was one
  cancelModes() {
    const was = !!(this.placing || this.swapFrom != null || this.align || (this.drag && this.drag.kind !== 'pan'));
    this.placing = null; this.swapFrom = null; this.warn = []; Place.cancel();
    if (this.drag && this.drag.kind !== 'pan' && this.drag.kind !== 'brush') this.drag = null;
    if (this.mounted) { this.setCursor(); this.hint(); this.showWarn(); this.draw(); }
    return was;
  },
  // a short instruction at the top of the map while a mode is waiting for a click
  hint(text) {
    const el = this.hintEl; if (!el) return;
    if (!text) {
      if (this.placing) text = 'Click where ' + this.placing.label + ' should go';
      else if (this.swapFrom != null) text = 'Click the resource to swap places with';
      else if (this.align) text = ['Click a landmark on the picture', 'Now click where that landmark is on the map', 'Click a second landmark on the picture, far from the first', 'Now click where that one is on the map'][this.align.pts.length] || '';
    }
    el.innerHTML = '';
    if (!text) { el.classList.add('hidden'); return; }
    el.append(h('span', null, text), h('kbd', null, 'Esc'), h('span', { class: 'dim' }, 'cancels'));
    el.classList.remove('hidden');
  },

  // ---------- data hooks ----------
  onWorld() {
    if (!this.mounted || !D.world) return;
    if (this.sel) {
      const s = this.sel, w = D.world;
      const list = s.kind === 'node' ? w.nodes : s.kind === 'building' ? w.buildings : s.kind === 'region' ? w.regions : s.kind === 'squad' ? w.squads : null;
      if (list && !list[s.i]) this.sel = null;
    }
    this.buildRegions(); this.draw(); this.inspect(); this.legend();
  },
  onGrid() { if (!this.mounted) return; this.buildSoil(); this.buildPlain(); this.buildLineMask(); this.draw(); },
  onTerrain() { if (!this.mounted) return; this.buildHill(); this.draw(); },
  onMapData() { if (!this.mounted) return; this.buildHill(); if (D.world) this.buildRegions(); this.draw(); this.inspect(); },

  // ---------- layers popover ----------
  toggleLayers() {
    const body = h('div', { class: 'layers' });
    const fill = () => {
      body.innerHTML = '';
      const P = this.prefs, hasOrtho = !!MapData.ortho;
      const redraw = () => { this.savePrefs(); this.draw(); this.legend(); };
      body.append(h('h4', null, 'Base map'),
        UI.segmented([['imagery', 'Game imagery', hasOrtho ? 'A picture of the map taken from above in the game' : 'Not captured for this map yet', !hasOrtho], ['plain', 'Terrain'], ['soil', 'Soil']], this.base(), v => { P.base = v; redraw(); fill(); }, { cls: 'wide' }));
      if (!hasOrtho) body.append(h('div', { class: 'help' }, 'No picture of this map yet. ', h('a', { href: '#', onclick: e => { e.preventDefault(); UI.closePopover(); GameLink.open(); } }, 'Capture it from the running game'), '.'));
      else if (this.base() === 'imagery') body.append(h('div', { class: 'sliders' },
        h('label', null, 'Brightness'), h('input', { type: 'range', min: 60, max: 160, step: 5, value: P.brightness, oninput: e => { P.brightness = +e.target.value; redraw(); } }),
        h('label', null, 'Contrast'), h('input', { type: 'range', min: 60, max: 160, step: 5, value: P.contrast, oninput: e => { P.contrast = +e.target.value; redraw(); } })));
      // soil: the base itself, or an overlay on the other two
      const soilRow = this.base() === 'soil' ? null : UI.check('Soil overlay', P.soilOn, v => { P.soilOn = v; redraw(); fill(); });
      const soilBits = [];
      if (this.soilVisible()) {
        soilBits.push(this.soilSelect());
        if (this.base() !== 'soil') soilBits.push(h('div', { class: 'sliders' }, h('label', null, 'Opacity'), h('input', { type: 'range', min: 0.1, max: 1, step: 0.05, value: P.soilOpacity, oninput: e => { P.soilOpacity = +e.target.value; redraw(); } })));
      }
      for (const [group, items] of this.LAYERS) {
        body.append(h('h4', null, group));
        if (group === 'Terrain and water') put(body, soilRow, soilBits.length ? h('div', { class: 'indent' }, soilBits) : null);
        for (const [k, label] of items) {
          if (k === 'underlay' && !D.mapNotes.underlay) continue;
          if (k === 'mapRoads' && !MapData.has('roads')) continue;
          body.append(UI.check(label, this.layers[k], v => { this.layers[k] = v; redraw(); }));
        }
      }
    };
    fill();
    UI.popover(this.layersBtn, body, { side: 'right', cls: 'layers-pop' });
  },
  soilSelect() {
    const P = this.prefs;
    const sel = h('select', {
      'aria-label': 'What the soil colours show',
      onchange: e => {
        const v = e.target.value;
        if (v.startsWith('crop')) { P.soilMode = 'crop'; P.crop = +v[4]; }
        else if (v.startsWith('rate')) { P.soilMode = 'rating'; P.crop = +v[4]; }
        else P.soilMode = v;
        this.savePrefs(); this.buildSoil(); this.draw(); this.legend();
      }
    });
    const opt = (v, t) => sel.append(h('option', { value: v }, t));
    opt('overall', 'Best of the three crops'); opt('best', 'Which crop does best where');
    for (let c = 2; c >= 0; c--) opt('crop' + c, D.cropName(c));
    for (let c = 2; c >= 0; c--) opt('rate' + c, D.cropName(c) + ', in rating bands');
    opt('rich', 'Rich-fertility regions'); opt('composite', 'All three as a colour mix');
    sel.value = P.soilMode === 'crop' ? 'crop' + P.crop : P.soilMode === 'rating' ? 'rate' + P.crop : P.soilMode;
    return sel;
  },
  showSoil(mode, crop) {
    const P = this.prefs; P.soilMode = mode; if (crop != null) P.crop = crop;
    if (this.base() !== 'soil') P.soilOn = true;
    this.savePrefs(); this.buildSoil(); this.legend(); this.draw();
  },
  legend() {
    const el = this.legendEl; if (!el) return; el.innerHTML = '';
    if (!this.soilVisible() || !D.grid) { el.classList.add('hidden'); return; }
    el.classList.remove('hidden');
    const P = this.prefs, sw = (col, t) => h('div', { class: 'li' }, h('span', { class: 'swatch', style: { background: col } }), t), rgb = c => `rgb(${CROP_COL[c]})`;
    if (P.soilMode === 'composite') el.append(h('b', null, 'Soil: colour mix'), sw('rgb(214,82,60)', D.cropName(2)), sw('rgb(70,160,90)', D.cropName(1)), sw('rgb(70,110,214)', D.cropName(0)), h('div', { class: 'help' }, 'Pale: all three do well.'));
    else if (P.soilMode === 'best') el.append(h('b', null, 'Strongest crop'), sw(rgb(2), D.cropName(2)), sw(rgb(1), D.cropName(1)), sw(rgb(0), D.cropName(0)), h('div', { class: 'help' }, 'Deeper colour: better soil.'));
    else if (P.soilMode === 'rating') el.append(h('b', null, D.cropName(P.crop)), sw('rgb(38,112,52)', this.bands[2] + '% and up'), sw('rgb(138,178,98)', this.bands[1] + ' to ' + this.bands[2] + '%'), sw('rgb(214,208,150)', this.bands[0] + ' to ' + this.bands[1] + '%'), sw('rgb(232,225,205)', 'below ' + this.bands[0] + '%'));
    else if (P.soilMode === 'rich') el.append(h('b', null, 'Soil'), sw('rgb(226,190,86)', 'Rich-fertility region'));
    else el.append(h('b', null, P.soilMode === 'overall' ? 'Best of the three crops' : D.cropName(P.crop)), h('div', { class: 'ramp' }), h('div', { class: 'ramp-ends' }, h('span', null, '0%'), h('span', null, '100%')));
  },

  // ---------- status bar ----------
  buildStatus() {
    const seg = (cls, ...kids) => h('span', { class: 'seg-s ' + cls }, kids);
    const S = this.st = {
      xy: h('b'), region: h('b'), soil: h('span'), z: h('b'), camp: h('b'),
      warn: h('span', { class: 'st-warn hidden' }), zoom: h('b')
    };
    this.statusEl.append(
      seg('st-xy', icon('target', 13), S.xy), seg('st-region', icon('flag', 13), S.region), seg('st-soil', S.soil),
      seg('st-z', 'Height ', S.z), seg('st-camp', icon('camp', 13), S.camp), S.warn, h('span', { class: 'grow' }),
      seg('st-zoom', S.zoom));
  },
  status(p) {
    const S = this.st; if (!S || !D.world) return;
    if (!p) { S.xy.textContent = '–'; S.region.textContent = D.levelName(D.world.meta.level); S.soil.innerHTML = ''; S.z.textContent = '–'; S.camp.textContent = '–'; return; }
    const inside = Math.abs(p.wx) <= HALF && Math.abs(p.wy) <= HALF;
    S.xy.textContent = fmt(p.wx / 100) + ', ' + fmt(p.wy / 100) + ' m';
    S.region.textContent = inside ? D.regionName(this.regionAt(p.wx, p.wy)) : 'off the map';
    const s = this.soilAt(p.wx, p.wy);
    S.soil.innerHTML = '';
    if (s) put(S.soil, [2, 1, 0].map(c => h('span', { class: 'st-crop', 'data-tip': D.cropName(c) + ' fertility here', 'data-tip-side': 'top' }, h('i', { style: { background: `rgb(${CROP_COL[c]})` } }), pct(s[c]) + '%')), s[3] ? h('span', { class: 'dim' }, 'rich region') : null);
    const z = this.zAt(p.wx, p.wy);
    S.z.textContent = z == null ? '–' : fmt(z / 100, 1) + ' m' + (MapData.height ? '' : ' (est.)');
    S.camp.textContent = fmt(m(this.campDist(p.wx, p.wy))) + ' m';
  },
  // placement warnings, shown in the status bar and beside the ghost
  showWarn(list) {
    if (list) this.warn = list;
    const el = this.st && this.st.warn; if (!el) return;
    el.innerHTML = '';
    if (!this.warn.length) { el.classList.add('hidden'); return; }
    el.classList.remove('hidden'); el.classList.toggle('bad', this.warn.some(w => w.sev === 'bad'));
    el.append(icon('warning', 13), Place.summary(this.warn));
  },

  // ---------- "add" menu ----------
  // the rows for adding things; pick(kind, rich) is called with a resource type or 'Bandits'
  addItems(pick) {
    const rows = RES_ORDER.map(t => ({
      label: resLabel(t), badge: resBadge(t, false, 18), onClick: () => pick(t, false),
      alt: { icon: 'crown', label: 'Rich', tip: 'Add a rich ' + resLabel(t).toLowerCase(), onClick: () => pick(t, true) }
    }));
    rows.push({ label: 'Bandit camp', badge: resBadge('Bandits', false, 18), onClick: () => pick('Bandits', false) });
    return rows;
  },
  addMenu(anchor) {
    UI.menu([{ header: 'Add to the map' }, ...this.addItems((t, rich) => this.startPlacing(t, rich))], { anchor, side: 'right', width: 230 });
  },
  startPlacing(type, rich) {
    if (this.tool !== 'select') this.setTool('select');
    this.cancelModes();
    this.placing = type === 'Bandits' ? { kind: 'bandits', type, label: 'the bandit camp' } : { kind: 'new', type, rich, label: 'the new ' + (rich ? 'rich ' : '') + resLabel(type).toLowerCase() };
    this.setCursor(); this.hint(); this.draw();
  },
  // adds a thing at a world position; the program nudges it off roads and out of water and says so
  async addAt(type, rich, x, y) {
    const before = { nodes: D.world.nodes.length, squads: D.world.squads.length };
    const body = type === 'Bandits' ? { type: 'addBandits', x, y } : { type: 'addNode', kind: type, x, y, rich: !!rich };
    const r = await D.op(body);
    if (!r || !D.world) return;
    if (type === 'Bandits' && D.world.squads.length > before.squads) this.select({ kind: 'squad', i: D.world.squads.length - 1 });
    else if (type !== 'Bandits' && D.world.nodes.length > before.nodes) this.select({ kind: 'node', i: D.world.nodes.length - 1 });
  }
};

D.on('world', () => Atlas.onWorld()); D.on('grid', () => Atlas.onGrid()); D.on('terrain', () => Atlas.onTerrain());
D.on('notes', () => Atlas.draw()); D.on('mapdata', () => Atlas.onMapData()); D.on('tile', () => Atlas.draw());
