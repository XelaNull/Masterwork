// Domesday: re-roll the soil.
// A new fertility layout is generated here in the browser, shown on the map straight away, and written
// into the open save only when you press Keep (one undo step). Cancel puts the map back as it was.
//
// How a roll is made: for each of the three crops a smooth random field is drawn from the seed, then its
// values are re-ranked so the amount of good, middling and poor land stays what this map had (the roll
// moves the land around, it does not hand out more of it, unless Richness is changed). The thin dark
// lines in the soil (roads, streams, cliffs) and bare ground are left exactly where they are.
const SoilRoll = {
  st: null, orig: null, el: null, gridRef: null, lines: null, regionOf: null, use: null, busy: false,

  open(opts = {}) {
    if (!D.world || !D.grid) { D.toast('Open a save first.', 'err'); return; }
    if (D.view !== 'atlas') D.go('atlas');
    if (this.el) this.close(true);
    Atlas.setTool('select');
    const home = D.world.meta.home;
    this.orig = D.grid.slice(); this.gridRef = D.grid; this.regionOf = null;
    this.st = {
      seed: Math.floor(Math.random() * 9000) + 1,
      scope: opts.region != null ? (opts.region === home ? 'home' : 'region') : 'map',
      region: opts.region != null ? opts.region : home,
      patch: 400, variety: 60, richness: 0, keep: true
    };
    this.prepLines();
    this.el = h('div', { id: 'soilroll', class: 'float panel' });
    document.getElementById('mapwrap').append(this.el);
    if (!Atlas.soilVisible()) Atlas.showSoil(Atlas.prefs.soilMode);
    this.roll();
  },

  // ---------- one-off preparation from the soil as it was ----------
  prepLines() {
    const o = this.orig, N = GN * GN, lines = this.lines = new Uint8Array(N), s = new Uint16Array(N);
    for (let i = 0; i < N; i++) { const k = i * 4, l = o[k + 3]; s[i] = Math.max(0, o[k] - l) + Math.max(0, o[k + 1] - l) + Math.max(0, o[k + 2] - l); }
    this.sum = s;
    for (let y = 4; y < GN - 4; y++) for (let x = 4; x < GN - 4; x++) {
      const i = y * GN + x, v = s[i]; let mx = 0;
      for (let dy = -4; dy <= 4; dy += 4) for (let dx = -4; dx <= 4; dx += 4) { const q = s[i + dy * GN + dx]; if (q > mx) mx = q; }
      if (v < 0.45 * mx) lines[i] = 1;
    }
  },
  prepRegions() {
    if (this.regionOf) return;
    const R = D.world.regions, reg = this.regionOf = new Int8Array(GN * GN);
    for (let y = 0; y < GN; y++) {
      const wy = (y + 0.5) * CELL - HALF;
      for (let x = 0; x < GN; x++) {
        const wx = (x + 0.5) * CELL - HALF; let b = -1, bd = Infinity;
        for (let j = 0; j < R.length; j++) { const dx = R[j].c[0] - wx, dy = R[j].c[1] - wy, d = dx * dx + dy * dy; if (d < bd) { bd = d; b = R[j].i; } }
        reg[y * GN + x] = b;
      }
    }
  },
  scopeRegion() { return this.st.scope === 'home' ? D.world.meta.home : this.st.region; },

  // ---------- generation ----------
  rng(seed) { let a = (seed | 0) + 0x6D2B79F5; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; },
  // smooth random field over the whole grid: three layers of detail on top of patches about `patch` metres across
  noise(seed, patch) {
    const N = GN, out = new Float32Array(N * N), rnd = this.rng(seed); let amp = 1, size = Math.max(8, patch * 100 / CELL);
    const xi = new Int32Array(N), xf = new Float32Array(N);
    for (let oct = 0; oct < 3; oct++) {
      const L = Math.ceil(N / size) + 3, lat = new Float32Array(L * L);
      for (let i = 0; i < lat.length; i++) lat[i] = rnd();
      const ox = rnd() * size, oy = rnd() * size;
      for (let x = 0; x < N; x++) { const u = (x + ox) / size, i0 = Math.floor(u), t = u - i0; xi[x] = i0; xf[x] = t * t * t * (t * (t * 6 - 15) + 10); }
      for (let y = 0; y < N; y++) {
        const u = (y + oy) / size, j0 = Math.floor(u), t = u - j0, fy = t * t * t * (t * (t * 6 - 15) + 10), r0 = j0 * L, r1 = r0 + L, row = y * N;
        for (let x = 0; x < N; x++) {
          const i0 = xi[x], fx = xf[x], a0 = lat[r0 + i0], b0 = lat[r1 + i0];
          const top = a0 + (lat[r0 + i0 + 1] - a0) * fx, bot = b0 + (lat[r1 + i0 + 1] - b0) * fx;
          out[row + x] += (top + (bot - top) * fy) * amp;
        }
      }
      amp *= 0.5; size = Math.max(4, size / 2.3);
    }
    return out;
  },
  blur(w, r) {
    const N = GN, tmp = new Float32Array(N * N), d = 2 * r + 1;
    for (let pass = 0; pass < 2; pass++) {
      const src = pass ? tmp : w, dst = pass ? w : tmp, step = pass ? N : 1;
      for (let a = 0; a < N; a++) {
        const base = pass ? a : a * N; let acc = 0;
        for (let k = -r; k <= r; k++) acc += src[base + Math.min(N - 1, Math.max(0, k)) * step];
        for (let b = 0; b < N; b++) {
          dst[base + b * step] = acc / d;
          acc += src[base + Math.min(N - 1, b + r + 1) * step] - src[base + Math.max(0, b - r) * step];
        }
      }
    }
  },
  // where the roll applies (0..1, soft at a region's edge) and which cells are in play at all
  weights() {
    const N = GN * GN, w = new Float32Array(N), st = this.st, o = this.orig;
    if (st.scope === 'map') w.fill(1);
    else { this.prepRegions(); const reg = this.regionOf, r = this.scopeRegion(); for (let i = 0; i < N; i++) if (reg[i] === r) w[i] = 1; this.blur(w, 6); }
    const use = this.use = new Uint8Array(N), s = this.sum, lines = this.lines, keep = st.keep;
    for (let i = 0; i < N; i++) { if (w[i] <= 0.004 || s[i] <= 6) continue; if (keep && lines[i]) continue; use[i] = 1; }
    return w;
  },
  // give the field F the same spread of values this crop had, and write it into `out`
  remap(F, c, w, out) {
    const o = this.orig, use = this.use, N = GN * GN, hist = new Float64Array(256); let cnt = 0, lo = Infinity, hi = -Infinity;
    for (let i = 0; i < N; i++) if (use[i]) { const b = o[i * 4 + c] - o[i * 4 + 3]; hist[b < 0 ? 0 : b]++; cnt++; const f = F[i]; if (f < lo) lo = f; if (f > hi) hi = f; }
    if (!cnt || !(hi > lo)) return;
    const B = 2048, fh = new Float64Array(B), sc = (B - 1) / (hi - lo);
    for (let i = 0; i < N; i++) if (use[i]) fh[((F[i] - lo) * sc) | 0]++;
    const lut = new Uint8Array(B); let before = 0, t = 0, accT = hist[0];
    for (let b = 0; b < B; b++) { const mid = before + fh[b] * 0.5; while (accT < mid && t < 255) { t++; accT += hist[t]; } lut[b] = t; before += fh[b]; }
    const gain = 1 + this.st.richness / 100;
    for (let i = 0; i < N; i++) {
      if (!use[i]) continue;
      const k = i * 4, ov = o[k + c]; let nv = lut[((F[i] - lo) * sc) | 0] * gain + o[k + 3];
      nv = ov + (nv - ov) * w[i]; out[k + c] = nv < 0 ? 0 : nv > 255 ? 255 : Math.round(nv);
    }
  },
  generate() {
    const st = this.st, N = GN * GN, out = this.orig.slice(), w = this.weights();
    const shared = this.noise(st.seed * 31 + 7, st.patch), f = [0, 1, 2].map(c => this.noise(st.seed * 131 + c * 7919 + 1, st.patch));
    // variety 0: all three crops share one pattern. 50: each has its own. 100: each avoids the others' best land.
    const v = st.variety / 100, a = Math.min(1, v * 2), k = Math.max(0, v - 0.5) * 1.2, F = new Float32Array(N);
    for (let c = 0; c < 3; c++) {
      const n0 = f[c], n1 = f[(c + 1) % 3], n2 = f[(c + 2) % 3];
      for (let i = 0; i < N; i++) F[i] = n0[i] * a + shared[i] * (1 - a) - k * (n1[i] + n2[i]) * 0.5;
      this.remap(F, c, w, out);
    }
    return out;
  },

  // ---------- what the player cares about: the land around the camp ----------
  campStats(g) {
    const cp = D.world.meta.camp, cx = Math.floor((cp[0] + HALF) / CELL), cy = Math.floor((cp[1] + HALF) / CELL), R = 160, sum = [0, 0, 0], good = [0, 0, 0]; let n = 0;
    for (let y = Math.max(0, cy - R); y <= Math.min(GN - 1, cy + R); y++) for (let x = Math.max(0, cx - R); x <= Math.min(GN - 1, cx + R); x++) {
      if ((x - cx) * (x - cx) + (y - cy) * (y - cy) > R * R) continue; const k = (y * GN + x) * 4; n++;
      for (let c = 0; c < 3; c++) { const b = g[k + c]; sum[c] += b; if (b >= 128) good[c]++; }
    }
    return [0, 1, 2].map(c => n ? { mean: Math.round(sum[c] / n / 2.55), good: Math.round(100 * good[c] / n) } : { mean: 0, good: 0 });
  },

  // ---------- rolling, keeping, closing ----------
  roll(newSeed) {
    if (!this.el || this.busy) return;
    if (D.grid !== this.gridRef) { this.close(false); return; }           // the soil was reloaded underneath us
    if (newSeed) this.st.seed = Math.floor(Math.random() * 90000) + 1;
    this.busy = true; this.draw('Rolling…');
    setTimeout(() => {
      try { D.grid.set(this.generate()); Atlas.onGrid(); }
      catch (e) { console.error(e); D.toast('Could not roll the soil: ' + e.message, 'err'); }
      this.busy = false; this.draw();
    }, 20);
  },
  async commit() {
    if (this.busy) return; const g = D.grid, o = this.orig, st = this.st; let x0 = GN, y0 = GN, x1 = -1, y1 = -1;
    for (let y = 0; y < GN; y++) for (let x = 0; x < GN; x++) { const k = (y * GN + x) * 4; if (g[k] !== o[k] || g[k + 1] !== o[k + 1] || g[k + 2] !== o[k + 2]) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } }
    if (x1 < 0) { this.close(false); D.toast('Nothing was changed.'); return; }
    const w = x1 - x0 + 1, hh = y1 - y0 + 1, out = new Uint8Array(w * hh * 4);
    for (let r = 0; r < hh; r++) out.set(g.subarray(((y0 + r) * GN + x0) * 4, ((y0 + r) * GN + x0 + w) * 4), r * w * 4);
    const where = st.scope === 'map' ? 'whole map' : D.regionName(this.scopeRegion());
    this.busy = true; this.draw('Writing…');
    try {
      await D.api.post(`/api/paint?x=${x0}&y=${y0}&w=${w}&h=${hh}&desc=` + encodeURIComponent(`Re-roll soil (${where}, seed ${st.seed})`), out, true);
      this.busy = false; this.close(false); D.analysis = null; await D.refresh({ grid: true });
      D.toast('Soil re-rolled for ' + where + '. Undo takes it back in one step.', 'ok');
    } catch (e) { this.busy = false; this.draw(); D.toast(e.message, 'err'); }
  },
  close(restore) {
    if (this.el) { this.el.remove(); this.el = null; }
    if (restore && this.orig && D.grid === this.gridRef) { D.grid.set(this.orig); Atlas.onGrid(); }
    this.orig = this.gridRef = this.lines = this.regionOf = this.use = this.sum = null; this.busy = false;
  },

  // ---------- the panel ----------
  draw(status) {
    const st = this.st, el = this.el; if (!el) return; el.innerHTML = '';
    const home = D.world.meta.home, scopes = [['map', 'Whole map'], ['home', 'Your region']];
    if (st.region !== home && D.world.regions[st.region]) scopes.push(['region', D.regionName(st.region)]);
    const slider = (label, key, min, max, step, show, tip) => {
      const out = h('span', { class: 'val' }, show(st[key]));
      return [h('label', { 'data-tip': tip || null }, label), h('input', { type: 'range', min, max, step, value: st[key], oninput: e => { st[key] = +e.target.value; out.textContent = show(st[key]); }, onchange: () => this.roll() }), out];
    };
    const seed = h('input', { type: 'number', min: 1, value: st.seed, style: { width: '92px' }, onchange: e => { const v = Math.max(1, Math.floor(+e.target.value || 1)); st.seed = v; this.roll(); } });
    const before = this.campStats(this.orig), after = this.campStats(D.grid);
    const stat = c => h('div', { class: 'sr-stat' }, h('span', { class: 'swatch', style: { background: `rgb(${CROP_COL[c]})` } }), h('span', { class: 'sr-name' }, D.cropName(c)),
      h('span', { class: 'sr-num' }, before[c].mean + '%'), h('span', { class: 'sr-arrow' }, '→'), h('b', { class: 'sr-num ' + (after[c].mean > before[c].mean + 2 ? 'up' : after[c].mean < before[c].mean - 2 ? 'down' : '') }, after[c].mean + '%'),
      h('span', { class: 'sr-good' }, after[c].good + '% good land'));
    el.append(
      h('h3', null, 'Re-roll soil'),
      UI.segmented(scopes, st.scope, v => { st.scope = v; this.roll(); }, { cls: 'wide' }),
      h('div', { class: 'row tight' }, h('label', null, 'Seed'), seed, h('button', { class: 'small', disabled: this.busy, onclick: () => this.roll(true) }, icon('dice', 14), 'Roll again')),
      h('div', { class: 'sliders three' },
        ...slider('Patch size', 'patch', 150, 900, 25, v => v + ' m', 'How large the fertile and poor patches are'),
        ...slider('Crop variety', 'variety', 0, 100, 5, v => v + '%', 'Low: the same land is good for every crop. High: each crop has its own best land, which suits rotation'),
        ...slider('Richness', 'richness', -30, 30, 5, v => (v > 0 ? '+' : '') + v + '%', 'Leave at 0 to keep the amount of good land this map had')),
      UI.check('Keep roads, streams and bare ground', st.keep, v => { st.keep = v; this.roll(); }, { tip: 'Leaves the thin dark lines in the soil and barren ground exactly where they are' }),
      h('h3', null, 'Within 400 m of your camp'),
      h('div', { class: 'sr-stats' }, ...[2, 1, 0].map(stat)),
      h('div', { class: 'help' }, status || 'This is a preview. Nothing is written until you press Keep.'),
      h('div', { class: 'row tight end' }, h('button', { disabled: this.busy, onclick: () => this.close(true) }, 'Cancel'), h('button', { class: 'primary', disabled: this.busy, onclick: () => this.commit() }, 'Keep this soil')));
  }
};

// If the save or its soil is reloaded while the panel is open (an undo, "Make fertile", another save), the
// preview is gone: close, and say so, since the player may have been about to keep it.
D.on('grid', () => { if (SoilRoll.el && D.grid !== SoilRoll.gridRef) { SoilRoll.close(false); D.toast('The soil changed, so the re-roll preview was dropped.'); } });
D.on('world', () => { if (SoilRoll.el && (!D.world || D.view !== 'atlas')) SoilRoll.close(true); });
// Esc cancels the preview, like the Cancel button (also while typing in its seed box; not under a dialog)
document.addEventListener('keydown', e => {
  if (e.key !== 'Escape' || !SoilRoll.el || SoilRoll.busy) return;
  if (D.modalOpen && D.modalOpen()) return;
  SoilRoll.close(true); D.toast('Soil preview cancelled.');
});
