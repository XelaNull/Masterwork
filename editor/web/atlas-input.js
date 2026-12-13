// Domesday Atlas, part 3: mouse, picking, the context menu, dragging, and the brush / road tools.
Object.assign(Atlas, {
  bindInput() {
    const cv = this.cv;
    cv.addEventListener('wheel', e => {
      e.preventDefault(); if (!D.world) return;
      const p = this.pos(e), dy = e.deltaMode === 1 ? e.deltaY * 33 : e.deltaY;
      this.tipEl.classList.add('hidden'); this.zoomAt(p.sx, p.sy, Math.pow(1.0016, -dy));
    }, { passive: false });
    cv.addEventListener('mousedown', e => this.down(e));
    window.addEventListener('mousemove', e => this.move(e));
    window.addEventListener('mouseup', e => this.up(e));
    cv.addEventListener('contextmenu', e => { e.preventDefault(); this.contextMenu(e); });
    cv.addEventListener('dblclick', e => { if (this.tool !== 'select' || !D.world) return; const p = this.pos(e); if (!this.pick(p.sx, p.sy)) this.zoomAt(p.sx, p.sy, 2); });
    cv.addEventListener('mouseleave', () => { this.tipEl.classList.add('hidden'); if (this.drag) return; this.mouse = null; this.hover = null; this.status(null); this.draw(); });
  },
  pos(e) {
    const r = this.cv.getBoundingClientRect(), sx = e.clientX - r.left, sy = e.clientY - r.top;
    return { sx, sy, wx: this.wx(sx), wy: this.wy(sy), inside: sx >= 0 && sy >= 0 && sx <= r.width && sy <= r.height };
  },

  // ---------- picking ----------
  // geometry of the selected node's pond: centre, mean radius, and where its resize handle sits (the east edge)
  pondHandle() {
    const s = this.sel, w = D.world; if (!s || s.kind !== 'node' || !this.layers.nodes || this.tool !== 'select') return null;
    const n = w.nodes[s.i]; if (!n || n.pond < 0) return null;
    const b = w.buildings[n.pond]; if (!b || b.poly.length < 6) return null;
    const p = b.poly, k = p.length / 2; let cx = 0, cy = 0, r0 = 0;
    for (let i = 0; i < p.length; i += 2) { cx += p[i]; cy += p[i + 1]; } cx /= k; cy /= k;
    for (let i = 0; i < p.length; i += 2) r0 += dist(p[i], p[i + 1], cx, cy); r0 /= k;
    let hx = -1e12;
    for (let i = 0; i < p.length; i += 2) {
      const ax = p[i], ay = p[i + 1], bx = p[(i + 2) % p.length], by = p[(i + 3) % p.length];
      if ((ay > cy) === (by > cy)) continue;
      const x = ax + (cy - ay) / (by - ay) * (bx - ax); if (x > cx && x > hx) hx = x;
    }
    if (hx < -1e11) hx = cx + r0;
    return { i: n.i, cx, cy, r0, hx, hy: cy };
  },
  inPoly(p, x, y) {
    let c = false;
    for (let i = 0, j = p.length - 2; i < p.length; j = i, i += 2) {
      const xi = p[i], yi = p[i + 1], xj = p[j], yj = p[j + 1];
      if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c;
    }
    return c;
  },
  // which squads appear on the map as markers of their own: bandit camps, and herds that no resource node owns
  squadShown(q) {
    if (Math.abs(q.x) > HALF || Math.abs(q.y) > HALF) return false;
    if (q.type === 'Bandits') return true;
    return q.type === 'Wildlife' && !D.world.nodes.some(n => n.squad === q.id);
  },
  pick(sx, sy) {
    const w = D.world, L = this.layers, wx = this.wx(sx), wy = this.wy(sy);
    const ph = this.pondHandle(); if (ph && dist(sx, sy, this.sx(ph.hx), this.sy(ph.hy)) < 11) return { kind: 'handle', i: ph.i };
    let best = null, bd = 15;
    if (L.nodes) for (const n of w.nodes) { const d = dist(sx, sy, this.sx(n.x), this.sy(n.y)); if (d < bd) { bd = d; best = { kind: 'node', i: n.i }; } }
    if (L.bandits) for (const q of w.squads) { if (!this.squadShown(q)) continue; const d = dist(sx, sy, this.sx(q.x), this.sy(q.y)); if (d < bd) { bd = d; best = { kind: 'squad', i: q.i }; } }
    if (best) return best;
    const cp = w.meta.camp; if (dist(sx, sy, this.sx(cp[0]), this.sy(cp[1])) < 14) return { kind: 'camp' };
    if (L.nodes) for (const n of w.nodes) { const b = n.pond >= 0 ? w.buildings[n.pond] : null; if (b && b.poly.length >= 6 && this.inPoly(b.poly, wx, wy)) return { kind: 'node', i: n.i }; }
    if (L.buildings) {
      const footprints = this.view.s >= 0.009; bd = 8;
      const box = this.mapBox();
      for (const b of w.buildings) {
        if (b.x < box[0] || b.y < box[1] || b.x > box[2] || b.y > box[3]) continue;
        if (footprints && b.poly.length >= 6 && this.inPoly(b.poly, wx, wy)) return { kind: 'building', i: b.i };
        const d = dist(sx, sy, this.sx(b.x), this.sy(b.y)); if (d < bd) { bd = d; best = { kind: 'building', i: b.i }; }
      }
      if (best) return best;
    }
    if (L.labels) {
      const fs = this.regionLabelSize();
      for (const r of w.regions) { const lp = (this.labelPos && this.labelPos[r.i]) || [this.sx(r.c[0]), this.sy(r.c[1])], half = r.name.trim().length * fs * 0.38 + 8; if (Math.abs(sx - lp[0]) < half && sy > lp[1] - fs && sy < lp[1] + fs * 1.6) return { kind: 'region', i: r.i }; }
    }
    return null;
  },
  describe(hit) {
    const w = D.world;
    if (hit.kind === 'node') { const n = w.nodes[hit.i]; return nodeName(n) + ' · ' + D.regionName(n.region) + ' · ' + fmt(m(this.campDist(n.x, n.y))) + ' m from camp'; }
    if (hit.kind === 'building') { const b = w.buildings[hit.i]; return D.buildingName(b.bType) + (b.owner >= 0 ? ' · ' + D.lordName(b.owner) : ''); }
    if (hit.kind === 'region') return 'Region: ' + w.regions[hit.i].name.trim();
    if (hit.kind === 'squad') { const q = w.squads[hit.i]; return (q.type === 'Bandits' ? 'Bandit camp' : 'Herd') + ' · ' + q.units + (q.type === 'Bandits' ? ' fighters · ' : ' animals · ') + fmt(m(this.campDist(q.x, q.y))) + ' m from camp'; }
    if (hit.kind === 'camp') return 'Your camp';
    if (hit.kind === 'handle') return 'Drag to resize the pond';
    return '';
  },

  // ---------- mouse ----------
  startPan(p, opts) { this.drag = Object.assign({ kind: 'pan', sx: p.sx, sy: p.sy, ox: this.view.ox, oy: this.view.oy, moved: false }, opts); this.cv.style.cursor = 'grabbing'; },
  down(e) {
    if (!D.world) return;
    const p = this.pos(e); this.tipEl.classList.add('hidden');
    if (e.button === 2) { this.rdown = { sx: p.sx, sy: p.sy, moved: false }; return; }
    if (e.button === 1 || ((this.tool === 'hand' || this.space) && e.button === 0)) { e.preventDefault(); this.startPan(p); return; }
    if (e.button !== 0) return;
    if (this.align) { this.align.pts.push([p.wx, p.wy]); if (this.align.pts.length === 4) this.finishAlign(); this.hint(); this.draw(); return; }
    if (this.placing) { this.commitPlacing(p, e.shiftKey); return; }
    if (this.tool === 'road') { this.pen = [p.wx, p.wy]; this.drag = { kind: 'pen' }; return; }
    if (this.tool === 'select') {
      const hit = this.pick(p.sx, p.sy), w = D.world;
      if (hit && hit.kind === 'handle') {
        const ph = this.pondHandle();
        this.drag = { kind: 'pond', i: ph.i, cx: ph.cx, cy: ph.cy, r0: ph.r0, hx0: ph.hx, hy0: ph.hy, scale: 1, moved: false };
        this.cv.style.cursor = 'ew-resize'; return;
      }
      if (this.swapFrom != null) {
        if (hit && hit.kind === 'node' && hit.i !== this.swapFrom) { const a = this.swapFrom; this.swapFrom = null; this.hint(); this.setCursor(); D.op({ type: 'swapNodes', a, b: hit.i }); }
        return;
      }
      const changed = JSON.stringify(hit) !== JSON.stringify(this.sel);
      this.sel = hit; if (changed) { if ((hit && hit.kind === 'region') || this.tintSel >= 0) this.buildTint(); this.inspect(); }
      if (hit && (hit.kind === 'node' || hit.kind === 'building' || hit.kind === 'squad')) {
        const o = this.posOf(hit), src = hit.kind === 'node' ? w.nodes[hit.i] : hit.kind === 'squad' ? w.squads[hit.i] : null;
        this.drag = { kind: hit.kind, i: hit.i, sx: p.sx, sy: p.sy, offx: p.wx - o[0], offy: p.wy - o[1], wx: o[0], wy: o[1], moved: false, placeKind: hit.kind === 'node' ? src.type : hit.kind === 'squad' ? 'Bandits' : 'Building' };
      } else this.startPan(p, { hit: !!hit });
      this.draw(); return;
    }
    if (this.tool === 'brush') {
      if (!D.grid) return;
      // a soil re-roll being previewed lives in the same grid: painting now would write the un-kept preview into the save
      if (typeof SoilRoll !== 'undefined' && SoilRoll.el) { D.toast('Keep or cancel the soil preview first.'); return; }
      this.stroke = { x0: GN, y0: GN, x1: -1, y1: -1, last: null }; this.drag = { kind: 'brush' }; this.dab(p.wx, p.wy); return;
    }
    if (this.tool === 'field') { this.field = { x0: p.wx, y0: p.wy, x1: p.wx, y1: p.wy }; this.drag = { kind: 'field' }; return; }
    if (this.tool === 'measure') {
      if (this.measureLive) { this.measureLive = false; this.measure.x1 = p.wx; this.measure.y1 = p.wy; this.draw(); return; }
      this.measure = { x0: p.wx, y0: p.wy, x1: p.wx, y1: p.wy }; this.drag = { kind: 'measure' }; return;
    }
  },
  move(e) {
    if (!D.world || !this.mounted || D.view !== 'atlas') return;
    const p = this.pos(e), d = this.drag;
    if (this.rdown && dist(p.sx, p.sy, this.rdown.sx, this.rdown.sy) > 5) this.rdown.moved = true;
    if (d) {
      if (d.kind === 'pan') { if (dist(p.sx, p.sy, d.sx, d.sy) > 3) d.moved = true; this.view.ox = d.ox - (p.sx - d.sx) / this.view.s; this.view.oy = d.oy - (p.sy - d.sy) / this.view.s; }
      else if (d.kind === 'node' || d.kind === 'building' || d.kind === 'squad') {
        if (!d.moved && dist(p.sx, p.sy, d.sx, d.sy) > 4) { d.moved = true; this.cv.style.cursor = 'grabbing'; }
        if (d.moved) {
          d.wx = p.wx - d.offx; d.wy = p.wy - d.offy;
          if (d.kind !== 'building') Place.check(d.wx, d.wy, d.placeKind, list => { if (this.drag === d) { this.showWarn(list); this.draw(); } });
        }
      }
      else if (d.kind === 'pond') { d.moved = true; d.scale = clamp(dist(p.wx, p.wy, d.cx, d.cy) / Math.max(1, dist(d.hx0, d.hy0, d.cx, d.cy)), 800 / d.r0, 15000 / d.r0); }
      else if (d.kind === 'brush') this.dab(p.wx, p.wy);
      else if (d.kind === 'field') { this.field.x1 = p.wx; this.field.y1 = p.wy; this.inspect(); }
      else if (d.kind === 'measure') { this.measure.x1 = p.wx; this.measure.y1 = p.wy; }
      else if (d.kind === 'pen') { const n = this.pen.length; if (dist(p.wx, p.wy, this.pen[n - 2], this.pen[n - 1]) > 800) this.pen.push(p.wx, p.wy); }
    }
    const over = e.target === this.cv;
    if (!d && !over) { if (this.mouse || this.hover) { this.mouse = null; this.hover = null; this.tipEl.classList.add('hidden'); this.draw(); } return; }
    this.mouse = p.inside ? p : null;
    if (!d) {
      if (this.measureLive && this.measure) { this.measure.x1 = p.wx; this.measure.y1 = p.wy; }
      if (this.placing) Place.check(p.wx, p.wy, this.placing.type, list => { if (this.placing) { this.showWarn(list); this.draw(); } });
      else if (this.tool === 'select') {
        const hit = this.pick(p.sx, p.sy), changed = JSON.stringify(hit) !== JSON.stringify(this.hover);
        this.hover = hit;
        this.setCursor(hit ? (hit.kind === 'handle' ? 'ew-resize' : 'pointer') : null);
        if (changed) this.tooltip(hit, p); else if (hit) this.moveTip(p);
      }
    }
    this.status(p); this.draw();
  },
  up(e) {
    if (e.button === 2) return;
    const d = this.drag; if (!d) return;
    this.drag = null; this.setCursor();
    const warned = Place.summary(this.warn); this.showWarn([]); Place.cancel();
    const note = () => { if (warned) D.toast('Heads up: that spot is ' + warned + '.'); };
    // a marker dropped beyond the edge of the map goes back where it was
    if ((d.kind === 'node' || d.kind === 'building' || d.kind === 'squad') && d.moved && (Math.abs(d.wx) > HALF || Math.abs(d.wy) > HALF)) {
      D.toast('That is off the map. It was left where it was.'); this.draw(); return;
    }
    if (d.kind === 'pan') { if (!d.moved && this.sel && d.hit) this.revealSelection(); }
    else if (d.kind === 'node') { if (d.moved) { note(); D.op({ type: 'moveNode', i: d.i, x: d.wx, y: d.wy }); } else this.revealSelection(); }
    else if (d.kind === 'building') { if (d.moved) D.op({ type: 'moveBuilding', i: d.i, x: d.wx, y: d.wy }); else this.revealSelection(); }
    else if (d.kind === 'squad') { if (d.moved) { note(); D.op({ type: 'moveSquad', i: d.i, x: d.wx, y: d.wy }); } else this.revealSelection(); }
    else if (d.kind === 'pond') { if (d.moved && Math.abs(d.scale - 1) > 0.01) D.op({ type: 'resizePond', i: d.i, radius: Math.round(d.r0 * d.scale) }); }
    else if (d.kind === 'pen') { const pen = this.pen; this.pen = null; if (pen && pen.length >= 4) { D.mapNotes.roads.push(pen.map(Math.round)); D.saveNotes(); this.roadPanel(); } }
    else if (d.kind === 'brush') this.endStroke();
    else if (d.kind === 'field') { const f = this.field; if (f && (Math.abs(f.x1 - f.x0) < 800 || Math.abs(f.y1 - f.y0) < 800)) this.field = null; this.inspect(); this.showInspector(true, false); }
    this.draw();
  },
  // open the details panel for what was just clicked, keeping it in view if the map gets narrower
  revealSelection() {
    const wasOpen = this.inspOpen(); this.showInspector(true, false);
    if (!wasOpen) { const p = this.posOf(this.sel); if (p && this.sx(p[0]) > this.cv.clientWidth - 50) this.centre(p[0], p[1]); }
  },
  commitPlacing(p, keep) {
    const pl = this.placing;
    if (!keep) { this.placing = null; this.hint(); this.setCursor(); }
    this.showWarn([]); Place.cancel();
    if (pl.kind === 'clone') {
      const before = D.world.nodes.length;
      D.op({ type: 'cloneNode', i: pl.i, x: p.wx, y: p.wy }).then(r => { if (r && D.world.nodes.length > before) this.select({ kind: 'node', i: D.world.nodes.length - 1 }, { reveal: false }); });
    } else this.addAt(pl.type, pl.rich, p.wx, p.wy);
  },
  tooltip(hit, p) {
    const t = this.tipEl; if (!hit) { t.classList.add('hidden'); return; }
    t.textContent = this.describe(hit); t.classList.remove('hidden'); this.moveTip(p);
  },
  moveTip(p) { const t = this.tipEl; t.style.left = Math.min(p.sx + 16, this.cv.clientWidth - t.offsetWidth - 8) + 'px'; t.style.top = (p.sy + 18) + 'px'; },

  // ---------- context menu ----------
  contextMenu(e) {
    if (!D.world) return;
    const rd = this.rdown; this.rdown = null;
    if (rd && rd.moved) return;
    if (this.placing || this.swapFrom != null || this.measureLive) { this.measureLive = false; this.cancelModes(); return; }
    const p = this.pos(e), hit = this.pick(p.sx, p.sy);
    this.tipEl.classList.add('hidden');
    if (hit && hit.kind !== 'handle') {
      if (JSON.stringify(hit) !== JSON.stringify(this.sel)) { this.sel = hit; this.buildTint(); this.inspect(); this.draw(); }
      const mnu = this.objectMenu(hit, p);
      UI.menu(mnu.items, { x: e.clientX, y: e.clientY, title: mnu.title, width: 220 });
    } else {
      const mnu = this.groundMenu(p);
      UI.menu(mnu.items, { x: e.clientX, y: e.clientY, title: mnu.title, width: 236 });
    }
  },
  copyCoords(x, y) {
    const text = Math.round(x) + ', ' + Math.round(y);
    if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => { });
    D.toast('Copied ' + text + ' (centimetres, as the save stores them)');
  },
  groundMenu(p) {
    const inside = Math.abs(p.wx) <= HALF && Math.abs(p.wy) <= HALF;
    const warnEl = h('div', { class: 'menu-title-warn hidden' });
    const title = h('div', { class: 'menu-title' },
      h('div', { class: 'menu-title-main' }, inside ? D.regionName(this.regionAt(p.wx, p.wy)) : 'Off the map'),
      h('div', { class: 'menu-title-sub' }, fmt(p.wx / 100) + ', ' + fmt(p.wy / 100) + ' m · ' + fmt(m(this.campDist(p.wx, p.wy))) + ' m from camp'), warnEl);
    Place.check(p.wx, p.wy, 'Clay', list => {
      warnEl.innerHTML = ''; warnEl.classList.toggle('hidden', !list.length);
      if (list.length) warnEl.append(icon('warning', 13), 'This spot is ' + Place.summary(list) + '. New things are nudged to clear ground.');
    });
    const items = [
      { header: 'Add here' },
      ...this.addItems((t, rich) => this.addAt(t, rich, p.wx, p.wy)).map(it => Object.assign(it, { disabled: !inside })),
      { sep: true },
      { label: 'Measure from here', icon: 'ruler', onClick: () => { this.setTool('measure'); this.measure = { x0: p.wx, y0: p.wy, x1: p.wx, y1: p.wy }; this.measureLive = true; this.draw(); } },
      { label: 'Centre view here', icon: 'target', onClick: () => this.centre(p.wx, p.wy) },
      { label: 'Copy coordinates', icon: 'copy', onClick: () => this.copyCoords(p.wx, p.wy) }
    ];
    return { title, items };
  },
  objectMenu(hit, p) {
    const w = D.world, items = [];
    const head = (badge, main, sub) => h('div', { class: 'menu-title with-badge' }, badge, h('div', null, h('div', { class: 'menu-title-main' }, main), h('div', { class: 'menu-title-sub' }, sub)));
    let title;
    const pos = this.posOf(hit);
    const focus = across => ({ label: 'Focus', icon: 'target', onClick: () => { this.focus(pos[0], pos[1], across); this.showInspector(true, false); } });
    if (hit.kind === 'node') {
      const n = w.nodes[hit.i];
      title = head(resBadge(n.type, n.rich, 22), nodeName(n), D.regionName(n.region) + ' · ' + fmt(m(this.campDist(n.x, n.y))) + ' m from camp');
      items.push(focus(500),
        { label: 'Duplicate…', icon: 'copy', onClick: () => this.startClone(n.i) },
        { label: n.rich ? 'Make normal' : 'Make rich', icon: 'crown', onClick: () => D.op({ type: 'setRich', i: n.i, rich: !n.rich, syncTag: true }) },
        { label: 'Swap with…', icon: 'swap', onClick: () => this.startSwap(n.i) });
      if (n.pond >= 0) items.push({ label: 'Pond size…', icon: 'resize', onClick: () => this.askPondSize(n) });
      if (n.type === 'SmallGame') items.push({ label: 'Herd size…', icon: 'hare', onClick: async () => { const v = await D.prompt('Herd size', 'Animals in this herd', n.herd, { type: 'number' }); if (v != null && v !== '') D.op({ type: 'setAmount', i: n.i, amount: +v }); } });
      items.push({ label: 'Open in Ledger', icon: 'ledger', onClick: () => Views.openLedger('savedResourceNodes/' + n.i) }, { sep: true },
        { label: 'Delete', icon: 'trash', danger: true, key: 'Del', onClick: () => this.deleteSelection() });
    } else if (hit.kind === 'squad') {
      const q = w.squads[hit.i], bandits = q.type === 'Bandits';
      title = head(resBadge(bandits ? 'Bandits' : 'SmallGame', false, 22), bandits ? 'Bandit camp' : 'Herd', q.units + (bandits ? ' fighters · ' : ' animals · ') + fmt(m(this.campDist(q.x, q.y))) + ' m from camp');
      items.push(focus(500),
        { label: bandits ? 'Number of fighters…' : 'Herd size…', icon: 'users', onClick: async () => { const v = await D.prompt(bandits ? 'Bandit camp' : 'Herd', bandits ? 'Number of fighters' : 'Animals in this herd', q.units, { type: 'number' }); if (v != null && v !== '') D.op({ type: 'setSquadSize', i: q.i, size: +v }); } },
        { label: 'Open in Ledger', icon: 'ledger', onClick: () => Views.openLedger('squads/' + q.i) }, { sep: true },
        { label: bandits ? 'Delete camp…' : 'Delete herd…', icon: 'trash', danger: true, key: 'Del', onClick: () => this.deleteSelection() });
    } else if (hit.kind === 'building') {
      const b = w.buildings[hit.i];
      title = head(h('span', { class: 'badge', style: { background: '#3a3f47', color: '#fff', width: '22px', height: '22px' } }, icon('house', 14)), D.buildingName(b.bType), D.lordName(b.owner) + ' · ' + D.regionName(b.region));
      items.push(focus(250), { label: 'Open in Ledger', icon: 'ledger', onClick: () => Views.openLedger('savedBuildings/' + b.i) }, { sep: true },
        { label: 'Delete…', icon: 'trash', danger: true, key: 'Del', onClick: () => this.deleteSelection() });
    } else if (hit.kind === 'region') {
      const r = w.regions[hit.i];
      title = head(h('span', { class: 'badge', style: { background: '#3a3f47', color: '#fff', width: '22px', height: '22px' } }, icon('flag', 14)), r.name.trim(), r.lord >= 0 ? 'Held by ' + D.lordName(r.lord) : 'Unclaimed');
      items.push(focus(1300),
        { label: 'Rename…', icon: 'pencil', onClick: async () => { const v = await D.prompt('Rename region', 'Name', r.name.trim()); if (v) D.op({ type: 'renameRegion', i: r.i, name: v }); } },
        { label: 'Open in Ledger', icon: 'ledger', onClick: () => Views.openLedger('savedRegions/' + r.i) });
    } else {
      title = head(h('span', { class: 'badge', style: { background: '#16181b', color: 'var(--accent)', width: '22px', height: '22px' } }, icon('camp', 14)), 'Your camp', D.regionName(w.meta.home));
      items.push(focus(900), { label: 'Compose home region…', icon: 'foundry', onClick: () => Views.composeDialog() });
    }
    items.push({ sep: true }, { label: 'Copy coordinates', icon: 'copy', onClick: () => this.copyCoords(pos[0], pos[1]) });
    return { title, items };
  },
  startClone(i) { this.cancelModes(); const n = D.world.nodes[i]; this.placing = { kind: 'clone', i, type: n.type, rich: n.rich, label: 'the copy' }; this.setCursor(); this.hint(); this.draw(); },
  startSwap(i) { this.cancelModes(); this.swapFrom = i; this.setCursor(); this.hint(); this.draw(); },
  async askPondSize(n) {
    const b = D.world.buildings[n.pond], p = b.poly, k = p.length / 2; let cx = 0, cy = 0, r0 = 0;
    for (let i = 0; i < p.length; i += 2) { cx += p[i]; cy += p[i + 1]; } cx /= k; cy /= k;
    for (let i = 0; i < p.length; i += 2) r0 += dist(p[i], p[i + 1], cx, cy); r0 /= k;
    const v = await D.prompt('Pond size', 'Radius in metres (8 to 150)', Math.round(r0 / 100), { type: 'number', help: 'You can also drag the white handle on the pond’s edge. Its fish stock follows the water surface.' });
    if (v != null && v !== '' && +v > 0) D.op({ type: 'resizePond', i: n.i, radius: Math.round(+v * 100) });
  },
  async deleteSelection() {
    const s = this.sel, w = D.world; if (!s || !w) return;
    if (s.kind === 'node') { this.sel = null; D.op({ type: 'deleteNode', i: s.i }); }
    else if (s.kind === 'squad') {
      const q = w.squads[s.i], bandits = q.type === 'Bandits';
      if (!(await D.ask(bandits ? 'Delete bandit camp' : 'Delete herd', bandits ? 'Remove this camp and its ' + q.units + ' fighters from the save? You can undo it.' : 'Remove this herd from the save? You can undo it.', 'Delete', { danger: true }))) return;
      this.sel = null; D.op({ type: 'deleteSquad', i: s.i });
    } else if (s.kind === 'building') {
      if (!(await D.ask('Delete building', 'Remove this building from the save? You can undo it.', 'Delete', { danger: true }))) return;
      this.sel = null; D.op({ type: 'deleteBuilding', i: s.i });
    }
  },

  // ---------- soil brush ----------
  brushPanel() {
    const b = this.brush, el = this.optEl; el.innerHTML = '';
    const slider = (label, key, min, max, step, show) => {
      const out = h('span', { class: 'val' }, show(b[key]));
      return [h('label', null, label), h('input', { type: 'range', min, max, step, value: b[key], oninput: e => { b[key] = +e.target.value; out.textContent = show(b[key]); this.draw(); } }), out];
    };
    el.append(h('h3', null, 'Soil brush'),
      UI.segmented([['raise', 'Enrich'], ['lower', 'Exhaust'], ['level', 'Set to'], ['smooth', 'Blend']], b.mode, v => { b.mode = v; this.brushPanel(); }, { cls: 'wide' }),
      h('div', { class: 'row tight' }, ...[2, 1, 0].map(c => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: b.ch[c], onchange: e => { b.ch[c] = e.target.checked; } }), h('span', { class: 'swatch', style: { background: `rgb(${CROP_COL[c]})` } }), h('span', null, D.cropName(c))))),
      h('div', { class: 'sliders three' }, ...slider('Size', 'radius', 8, 200, 2, v => v + ' m'), ...slider('Strength', 'strength', 0.05, 1, 0.05, v => Math.round(v * 100) + '%'), ...slider('Soft edge', 'hard', 0, 0.95, 0.05, v => Math.round((1 - v) * 100) + '%'), ...(b.mode === 'level' ? slider('Level', 'level', 0, 100, 1, v => v + '%') : [])),
      UI.check('Keep roads and streams as they are', b.protect, v => { b.protect = v; }, { tip: 'Leaves the thin dark lines in the soil (roads, streams, cliffs) untouched' }),
      h('div', { class: 'help' }, 'Paints the fertility and its ceiling. Each stroke can be undone.'));
    if (!this.soilVisible()) el.append(h('div', { class: 'row tight' }, h('button', { class: 'small', onclick: () => { this.showSoil(this.prefs.soilMode); this.brushPanel(); } }, icon('eye', 14), 'Show the soil while painting')));
  },
  dab(wx, wy) {
    const st = this.stroke, b = this.brush, g = D.grid, R = Math.max(1, b.radius * 100 / CELL);
    if (st.last && dist(wx, wy, st.last[0], st.last[1]) < R * CELL * 0.3) return;
    st.last = [wx, wy];
    const c0 = Math.floor((wx + HALF) / CELL), r0 = Math.floor((wy + HALF) / CELL), k = b.strength * 16, tgt = b.level * 2.55;
    const xa = Math.max(1, Math.floor(c0 - R)), xb = Math.min(GN - 2, Math.ceil(c0 + R)), ya = Math.max(1, Math.floor(r0 - R)), yb = Math.min(GN - 2, Math.ceil(r0 + R));
    if (xa > xb || ya > yb) return;
    const src = b.mode === 'smooth' ? g.slice() : null;
    for (let y = ya; y <= yb; y++) for (let x = xa; x <= xb; x++) {
      const t = Math.hypot(x - c0, y - r0) / R; if (t > 1) continue;
      if (b.protect && this.lineMask && this.lineMask[y * GN + x]) continue;
      let f = 1; if (t > b.hard) { const u = (t - b.hard) / (1 - b.hard); f = 1 - u * u * (3 - 2 * u); }
      const i = (y * GN + x) * 4;
      for (let c = 0; c < 3; c++) {
        if (!b.ch[c]) continue; let v = g[i + c];
        if (b.mode === 'raise') v += k * f;
        else if (b.mode === 'lower') v -= k * f;
        else if (b.mode === 'level') v += (tgt - v) * b.strength * f * 0.4;
        else { const a = (src[i + c - 4] + src[i + c + 4] + src[i + c - GN * 4] + src[i + c + GN * 4] + src[i + c - 8] + src[i + c + 8] + src[i + c - GN * 8] + src[i + c + GN * 8]) / 8; v += (a - v) * b.strength * f * 0.7; }
        g[i + c] = v < 0 ? 0 : v > 255 ? 255 : Math.round(v);
      }
    }
    st.x0 = Math.min(st.x0, xa); st.y0 = Math.min(st.y0, ya); st.x1 = Math.max(st.x1, xb); st.y1 = Math.max(st.y1, yb);
    this.colorRect(xa, ya, xb, yb); this.draw();
  },
  async endStroke() {
    const st = this.stroke; this.stroke = null; if (!st || st.x1 < 0) return;
    const w = st.x1 - st.x0 + 1, hh = st.y1 - st.y0 + 1, out = new Uint8Array(w * hh * 4), g = D.grid;
    for (let r = 0; r < hh; r++) out.set(g.subarray(((st.y0 + r) * GN + st.x0) * 4, ((st.y0 + r) * GN + st.x0 + w) * 4), r * w * 4);
    const names = [2, 1, 0].filter(c => this.brush.ch[c]).map(c => D.cropName(c)).join(', '), verb = { raise: 'Enrich', lower: 'Exhaust', level: 'Level', smooth: 'Blend' }[this.brush.mode];
    try { await D.api.post(`/api/paint?x=${st.x0}&y=${st.y0}&w=${w}&h=${hh}&desc=` + encodeURIComponent(`${verb} soil (${names})`), out, true); D.analysis = null; this.buildPlain(); await D.refresh(); }
    catch (e) { D.toast(D.friendly(e), 'err'); await D.refresh({ grid: true }); }
  },

  // ---------- roads you trace and the picture underlay ----------
  // distance to the nearest road the page knows about without a survey: traced lines and points people walk
  roadDist(wx, wy) {
    let best = 1e12; const lr = (D.world && D.world.learnedRoads) || [];
    for (let k = 0; k < lr.length; k += 2) { const d = dist(wx, wy, lr[k], lr[k + 1]); if (d < best) best = d; }
    for (const p of D.mapNotes.roads) for (let k = 0; k + 3 < p.length; k += 2) {
      const ax = p[k], ay = p[k + 1], dx = p[k + 2] - ax, dy = p[k + 3] - ay, l2 = dx * dx + dy * dy;
      let t = l2 ? ((wx - ax) * dx + (wy - ay) * dy) / l2 : 0; t = clamp(t, 0, 1);
      const d = dist(wx, wy, ax + t * dx, ay + t * dy); if (d < best) best = d;
    }
    return best;
  },
  roadPanel() {
    const el = this.optEl, n = D.mapNotes; el.innerHTML = '';
    const file = h('input', { type: 'file', accept: 'image/*', style: { display: 'none' }, onchange: e => { const f = e.target.files[0]; if (f) this.loadUnderlay(f); } });
    const surveyed = MapData.has('roads');
    put(el, h('h3', null, 'Trace roads'),
      h('div', { class: 'help' }, surveyed ? 'This map’s roads were captured from the game, so tracing is rarely needed. Drag along anything that was missed.' : 'A save does not record the map’s own roads. Drag along a road to trace it; ponds, rocks and bushes then keep clear of it on this map, in every save.'),
      h('div', { class: 'row tight' }, h('span', { class: 'dim' }, n.roads.length + ' traced · ' + fmt((D.world.learnedRoads || []).length / 2) + ' points walked'),
        h('button', { class: 'small', disabled: !n.roads.length, onclick: () => { n.roads.pop(); D.saveNotes(); this.roadPanel(); this.draw(); } }, 'Undo last'),
        h('button', { class: 'small danger', disabled: !n.roads.length, onclick: () => { n.roads = []; D.saveNotes(); this.roadPanel(); this.draw(); } }, 'Clear')),
      h('h3', null, 'Picture underlay'),
      h('div', { class: 'help' }, 'Lay a screenshot of the game’s map under the markers and line it up by matching two landmarks.'),
      h('div', { class: 'row tight' }, file,
        h('button', { class: 'small', onclick: () => file.click() }, icon('image', 14), n.underlay ? 'Replace…' : 'Load a picture…'),
        n.underlay ? h('button', { class: 'small', onclick: () => { this.align = { pts: [] }; this.hint(); this.draw(); } }, 'Line up…') : null,
        n.underlay ? h('button', {
          class: 'small danger', onclick: async () => {
            n.underlay = null; D.underlayImg = null;
            await fetch('/api/underlay?level=' + encodeURIComponent(D.notesLevel), { method: 'POST', body: new Uint8Array(0) });
            D.saveNotes(); this.roadPanel(); this.draw();
          }
        }, 'Remove') : null),
      n.underlay ? h('div', { class: 'sliders' }, h('label', null, 'Opacity'), h('input', { type: 'range', min: 0.1, max: 1, step: 0.05, value: n.underlay.opacity, oninput: e => { n.underlay.opacity = +e.target.value; this.draw(); }, onchange: () => D.saveNotes() })) : null);
  },
  async loadUnderlay(file) {
    try {
      const r = await fetch('/api/underlay?level=' + encodeURIComponent(D.notesLevel), { method: 'POST', headers: { 'Content-Type': file.type || 'image/png' }, body: file });
      if (!r.ok) throw new Error('Could not store the picture');
    } catch (e) { D.toast(e.message, 'err'); return; }
    const img = new Image();
    img.onload = () => {
      const k = 2 * HALF / Math.max(img.width, img.height);
      D.mapNotes.underlay = { m: [k, 0, 0, k, -img.width * k / 2, -img.height * k / 2], opacity: 0.6 };
      D.underlayImg = img; D.saveNotes(); this.layers.underlay = true; this.roadPanel(); this.draw();
      D.toast('Picture loaded. Choose “Line up” and match two landmarks.', 'ok');
    };
    img.src = URL.createObjectURL(file);
  },
  finishAlign() {
    const [p1, q1, p2, q2] = this.align.pts; this.align = null;
    const u = D.mapNotes.underlay; if (!u) return;
    const dp = [p2[0] - p1[0], p2[1] - p1[1]], dq = [q2[0] - q1[0], q2[1] - q1[1]], lp = Math.hypot(dp[0], dp[1]);
    if (lp < 500) { D.toast('Those two landmarks are too close together. Try again with points far apart.', 'err'); return; }
    const k = Math.hypot(dq[0], dq[1]) / lp, th = Math.atan2(dq[1], dq[0]) - Math.atan2(dp[1], dp[0]), cs = k * Math.cos(th), sn = k * Math.sin(th), mm = u.m;
    const L = (x, y) => [cs * x - sn * y, sn * x + cs * y], A = L(mm[0], mm[1]), C = L(mm[2], mm[3]), E = L(mm[4] - p1[0], mm[5] - p1[1]);
    u.m = [A[0], A[1], C[0], C[1], E[0] + q1[0], E[1] + q1[1]];
    D.saveNotes(); this.draw(); D.toast('Picture lined up. Repeat with other landmarks to refine it.', 'ok');
  }
});
