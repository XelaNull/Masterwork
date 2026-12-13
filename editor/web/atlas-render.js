// Domesday Atlas, part 2: everything that paints the map.
(() => {
  const TAU = Math.PI * 2;
  const FONT = '"Segoe UI Variable Text","Segoe UI",system-ui,sans-serif';
  const COL = {
    void: '#0c0d0f', water: '#3f88c9', bank: '#1c4b75', road: '#ead9b0', roadCase: '#33271b', built: '#f1c27d',
    gold: '#f2c14e', goldInk: '#5a3d06', accent: '#e0a84a', halo: 'rgba(12,13,15,.86)', bad: '#ff6b5e', warn: '#ffc857'
  };
  const lut = stops => {
    const out = new Uint8Array(768);
    for (let v = 0; v < 256; v++) {
      const t = v / 255; let k = 0; while (k < stops.length - 2 && t > stops[k + 1][0]) k++;
      const a = stops[k], b = stops[k + 1], f = clamp((t - a[0]) / (b[0] - a[0]), 0, 1);
      for (let c = 0; c < 3; c++) out[v * 3 + c] = a[c + 1] + (b[c + 1] - a[c + 1]) * f;
    }
    return out;
  };
  const polyPath = (c, pts, S, T, dx, dy) => {
    c.beginPath(); c.moveTo(S(pts[0] + (dx || 0)), T(pts[1] + (dy || 0)));
    for (let k = 2; k < pts.length; k += 2) c.lineTo(S(pts[k] + (dx || 0)), T(pts[k + 1] + (dy || 0)));
    c.closePath();
  };
  const roundRect = (c, x, y, w, hh, r) => {
    c.beginPath(); c.moveTo(x + r, y); c.lineTo(x + w - r, y); c.quadraticCurveTo(x + w, y, x + w, y + r); c.lineTo(x + w, y + hh - r);
    c.quadraticCurveTo(x + w, y + hh, x + w - r, y + hh); c.lineTo(x + r, y + hh); c.quadraticCurveTo(x, y + hh, x, y + hh - r); c.lineTo(x, y + r); c.quadraticCurveTo(x, y, x + r, y); c.closePath();
  };

  Object.assign(Atlas, {
    // ---------- rasters built from the save ----------
    buildLuts() {
      this.heat = lut([[0, 236, 230, 214], [0.3, 214, 212, 160], [0.55, 150, 188, 112], [0.78, 74, 145, 80], [1, 22, 92, 52]]);
      this.land = lut([[0, 178, 166, 130], [0.3, 166, 168, 118], [0.6, 128, 156, 98], [1, 82, 126, 72]]);
      this.gam = new Uint8Array(256); for (let v = 0; v < 256; v++) this.gam[v] = Math.round(255 * Math.pow(v / 255, 0.8) * 0.9 + 22);
    },
    // colours a rectangle of the soil picture from the fertility grid
    colorRect(x0, y0, x1, y1) {
      const g = D.grid, w = x1 - x0 + 1, hh = y1 - y0 + 1, img = this.sctx.createImageData(w, hh), o = img.data, P = this.prefs, mode = P.soilMode, crop = P.crop, heat = this.heat, gam = this.gam;
      const b0 = this.bands[0] * 2.55, b1 = this.bands[1] * 2.55, b2 = this.bands[2] * 2.55; let p = 0;
      for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++, p += 4) {
        const i = (y * GN + x) * 4, B = g[i], G = g[i + 1], R = g[i + 2], A = g[i + 3]; let r, gg, b;
        if (mode === 'composite') { r = gam[R]; gg = gam[G]; b = gam[B]; }
        else if (mode === 'best') { let c = 2, v = R; if (G > v) { c = 1; v = G; } if (B > v) { c = 0; v = B; } const k = Math.pow(v / 255, 1.3), cc = CROP_COL[c]; r = 236 + (cc[0] - 236) * k; gg = 230 + (cc[1] - 230) * k; b = 214 + (cc[2] - 214) * k; }
        else if (mode === 'rating') { const v = g[i + crop]; if (v >= b2) { r = 38; gg = 112; b = 52; } else if (v >= b1) { r = 138; gg = 178; b = 98; } else if (v >= b0) { r = 214; gg = 208; b = 150; } else { r = 232; gg = 225; b = 205; } }
        else if (mode === 'rich') { const v = (R + G + B) / 3; if (A > 0) { r = 226; gg = 190; b = 86; } else { r = 232 - v * 0.15; gg = 226 - v * 0.15; b = 208 - v * 0.15; } }
        else { const v = (mode === 'overall' ? Math.max(R, G, B) : g[i + crop]) * 3; r = heat[v]; gg = heat[v + 1]; b = heat[v + 2]; }
        o[p] = r; o[p + 1] = gg; o[p + 2] = b; o[p + 3] = 255;
      }
      this.sctx.putImageData(img, x0, y0);
    },
    buildSoil() {
      if (!D.grid) return;
      this.soilCv.width = this.soilCv.height = GN; this.sctx = this.soilCv.getContext('2d');
      this.colorRect(0, 0, GN - 1, GN - 1);
    },
    // the drawn terrain used when there is no game imagery: dry tan to green by how fertile the ground is
    buildPlain() {
      const cv = this.plainCv; if (!D.grid) { cv.width = cv.height = 0; return; }
      cv.width = cv.height = GN; const c = cv.getContext('2d'), img = c.createImageData(GN, GN), o = img.data, g = D.grid, land = this.land;
      for (let i = 0, n = GN * GN * 4; i < n; i += 4) { const v = Math.round((g[i] + g[i + 1] + g[i + 2]) / 3) * 3; o[i] = land[v]; o[i + 1] = land[v + 1]; o[i + 2] = land[v + 2]; o[i + 3] = 255; }
      c.putImageData(img, 0, 0);
    },
    // cells that are thin dark lines in the grid (roads, streams, cliffs); the brush can leave them alone
    buildLineMask() {
      const g = D.grid; if (!g) return; const mk = this.lineMask = new Uint8Array(GN * GN);
      for (let y = 4; y < GN - 4; y++) for (let x = 4; x < GN - 4; x++) {
        const v = g[(y * GN + x) * 4 + 2]; let mx = 0;
        for (let dy = -4; dy <= 4; dy += 4) for (let dx = -4; dx <= 4; dx += 4) { const q = g[((y + dy) * GN + x + dx) * 4 + 2]; if (q > mx) mx = q; }
        if (v < 0.45 * mx) mk[y * GN + x] = 1;
      }
    },
    // hill shading lit from the north-west: white where the ground faces the light, black where it faces away
    buildHill() {
      const hm = MapData.height, t = D.terrain, cv = this.hillCv;
      let n, step, z, conf = null, gain;
      if (hm) { n = hm.n; step = hm.step; z = hm.z; gain = 2.6; this.hillRect = [hm.minX - step / 2, hm.minY - step / 2, n * step, n * step]; }
      else if (t) { n = 256; step = 1000; z = t.h; conf = t.conf; gain = 2.0; this.hillRect = [-HALF, -HALF, 2 * HALF, 2 * HALF]; }
      else { this.hillRect = null; return; }
      cv.width = cv.height = n; const c = cv.getContext('2d'), img = c.createImageData(n, n), o = img.data;
      for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
        const i = y * n + x, xa = Math.max(0, x - 1), xb = Math.min(n - 1, x + 1), ya = Math.max(0, y - 1), yb = Math.min(n - 1, y + 1);
        if (conf && !(conf[i] && conf[y * n + xa] && conf[y * n + xb] && conf[ya * n + x] && conf[yb * n + x])) continue;
        const dzx = (z[y * n + xb] - z[y * n + xa]) / ((xb - xa) * step), dzy = (z[yb * n + x] - z[ya * n + x]) / ((yb - ya) * step);
        const v = clamp((dzx + dzy) * gain, -1, 1), k = conf ? Math.min(1, conf[i] / 160) : 1;
        if (v > 0) { o[i * 4] = o[i * 4 + 1] = 255; o[i * 4 + 2] = 240; o[i * 4 + 3] = v * 120 * k; }
        else { o[i * 4] = 10; o[i * 4 + 1] = 14; o[i * 4 + 2] = 30; o[i * 4 + 3] = -v * 165 * k; }
      }
      c.putImageData(img, 0, 0);
    },
    mapBox() { const o = MapData.ortho; return o ? o.bounds : [-HALF, -HALF, HALF, HALF]; },

    // regions: a raster that says which region each spot belongs to (from the captured borders when they close,
    // otherwise by nearest region centre), the tint drawn from it, and outline polygons for the fallback
    buildRegions() {
      const w = D.world, rs = w.regions, N = 384, box = this.mapBox(), span = box[2] - box[0], k = N / span;
      const id = new Int8Array(N * N).fill(-1);
      // without captured borders: the region of the nearest point whose region the save records (resource pieces,
      // villagers' homes, the centres; see Session.RegionAt). An older server sends no points: centres only.
      const pts = (w.regionPoints && w.regionPoints.length) ? w.regionPoints : rs.map(r => [r.c[0], r.c[1], r.i]);
      const px_ = Float64Array.from(pts, p => p[0]), py_ = Float64Array.from(pts, p => p[1]), pr_ = Int8Array.from(pts, p => p[2]);
      const nearest = (wx, wy) => { let b = -1, bd = 1e18; for (let j = 0; j < px_.length; j++) { const dx = px_[j] - wx, dy = py_[j] - wy, d = dx * dx + dy * dy; if (d < bd) { bd = d; b = pr_[j]; } } return b; };
      let real = false;
      if (MapData.paths && MapData.paths.borders && rs.length < 120) {
        // draw the border lines as walls, then flood each region from its centre
        const cv = document.createElement('canvas'); cv.width = cv.height = N; const c = cv.getContext('2d', { willReadFrequently: true });
        c.fillStyle = '#000'; c.fillRect(0, 0, N, N); c.setTransform(k, 0, 0, k, -box[0] * k, -box[1] * k);
        c.strokeStyle = '#fff'; c.lineWidth = 2.6 / k; c.lineCap = 'round'; c.lineJoin = 'round'; c.stroke(MapData.paths.borders);
        const px = c.getImageData(0, 0, N, N).data, wall = i => px[i * 4] > 70;
        real = true;
        const stack = new Int32Array(N * N);
        for (const r of rs) {
          let cx = clamp(Math.floor((r.c[0] - box[0]) * k), 0, N - 1), cy = clamp(Math.floor((r.c[1] - box[1]) * k), 0, N - 1);
          if (wall(cy * N + cx)) { let found = false; for (let d = 1; d < 6 && !found; d++) for (const [ax, ay] of [[d, 0], [-d, 0], [0, d], [0, -d]]) { const x = cx + ax, y = cy + ay; if (x >= 0 && y >= 0 && x < N && y < N && !wall(y * N + x)) { cx = x; cy = y; found = true; break; } } }
          const seed = cy * N + cx;
          if (id[seed] >= 0) { real = false; break; }      // two centres in one enclosure: the borders do not close
          let top = 0; stack[top++] = seed; id[seed] = r.i;
          while (top) {
            const i = stack[--top], x = i % N, y = (i - x) / N;
            if (x > 0 && id[i - 1] < 0 && !wall(i - 1)) { id[i - 1] = r.i; stack[top++] = i - 1; }
            if (x < N - 1 && id[i + 1] < 0 && !wall(i + 1)) { id[i + 1] = r.i; stack[top++] = i + 1; }
            if (y > 0 && id[i - N] < 0 && !wall(i - N)) { id[i - N] = r.i; stack[top++] = i - N; }
            if (y < N - 1 && id[i + N] < 0 && !wall(i + N)) { id[i + N] = r.i; stack[top++] = i + N; }
          }
        }
        if (real) {
          // walls and pockets take the region of a neighbour; a few passes close the lines
          for (let pass = 0; pass < 4; pass++) {
            const src = id.slice();
            for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
              const i = y * N + x; if (src[i] >= 0) continue;
              if (x > 0 && src[i - 1] >= 0) id[i] = src[i - 1]; else if (x < N - 1 && src[i + 1] >= 0) id[i] = src[i + 1];
              else if (y > 0 && src[i - N] >= 0) id[i] = src[i - N]; else if (y < N - 1 && src[i + N] >= 0) id[i] = src[i + N];
            }
          }
        } else id.fill(-1);
      }
      for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) { const i = y * N + x; if (id[i] < 0) id[i] = nearest(box[0] + (x + 0.5) / k, box[1] + (y + 0.5) / k); }
      this.regionMap = {
        N, box, id, real,
        at(wx, wy) { const x = Math.floor((wx - box[0]) * k), y = Math.floor((wy - box[1]) * k); return x < 0 || y < 0 || x >= N || y >= N ? -1 : id[y * N + x]; }
      };
      // outlines traced from the raster (where two neighbouring cells differ), used when no borders were captured;
      // runs of the same edge are joined so the path stays short
      const edges = new Path2D(), cw = span / N;
      for (let x = 0; x < N - 1; x++) {            // vertical edges between column x and x+1, joined down the column
        let run = -1;
        for (let y = 0; y <= N; y++) {
          const on = y < N && id[y * N + x] !== id[y * N + x + 1];
          if (on && run < 0) run = y;
          if (!on && run >= 0) { const wx = box[0] + (x + 1) * cw; edges.moveTo(wx, box[1] + run * cw); edges.lineTo(wx, box[1] + y * cw); run = -1; }
        }
      }
      for (let y = 0; y < N - 1; y++) {            // horizontal edges between row y and y+1, joined along the row
        let run = -1;
        for (let x = 0; x <= N; x++) {
          const on = x < N && id[y * N + x] !== id[(y + 1) * N + x];
          if (on && run < 0) run = x;
          if (!on && run >= 0) { const wy = box[1] + (y + 1) * cw; edges.moveTo(box[0] + run * cw, wy); edges.lineTo(box[0] + x * cw, wy); run = -1; }
        }
      }
      this.regionEdges = edges;
      this.buildTint();
    },
    // a soft colour wash per region: the holder's banner colour, stronger for the selected region
    buildTint() {
      const rm = this.regionMap, w = D.world; if (!rm || !w) return;
      const N = rm.N, cv = this.tintCv; cv.width = cv.height = N;
      const c = cv.getContext('2d'), img = c.createImageData(N, N), o = img.data;
      const selR = this.sel && this.sel.kind === 'region' ? this.sel.i : -1;
      const cols = w.regions.map(r => {
        const lord = w.lords[r.lord], col = lord && lord.color && lord.color.length === 3 ? lord.color : null;
        if (r.i === selR) return [224, 168, 74, 80];
        return col ? [col[0], col[1], col[2], 46] : null;
      });
      this.tintSel = selR;
      for (let i = 0; i < N * N; i++) { const cc = cols[rm.id[i]]; if (!cc) continue; o[i * 4] = cc[0]; o[i * 4 + 1] = cc[1]; o[i * 4 + 2] = cc[2]; o[i * 4 + 3] = cc[3]; }
      c.putImageData(img, 0, 0);
    },

    // ---------- frame scheduling ----------
    draw() {
      if (this._queued || !this.mounted) return;
      this._queued = true;
      const run = () => { if (!this._queued) return; this._queued = false; cancelAnimationFrame(this._raf); clearTimeout(this._tmo); this.renderNow(); };
      this._raf = requestAnimationFrame(run); this._tmo = setTimeout(run, 60);   // the timer covers a hidden or throttled page
    },
    renderNow() {
      if (!this.mounted || !D.world || !this.cv.width) return;
      const dpr = window.devicePixelRatio || 1;
      this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      this.render(this.ctx, this.cv.clientWidth, this.cv.clientHeight, { interactive: true, dpr });
      this.updateScale();
    },
    updateScale() {
      const s = this.view.s, target = 110 / s / 100; let len = 1;
      for (const k of [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000]) if (k <= target) len = k;
      this.scaleEl.lastChild.style.width = Math.round(len * 100 * s) + 'px';
      this.scaleEl.firstChild.textContent = len >= 1000 ? (len / 1000) + ' km' : len + ' m';
      if (this.st) this.st.zoom.textContent = (s * 100 >= 1 ? fmt(s * 100, 1) : fmt(s * 100, 2)) + ' px/m';
    },

    // ---------- the frame ----------
    render(c, W, H, opt = {}) {
      const w = D.world, v = this.view, L = this.layers, P = this.prefs, s = v.s, dpr = opt.dpr || 1, live = !!opt.interactive;
      const S = x => (x - v.ox) * s, T = y => (y - v.oy) * s;
      const base = this.base(), box = this.mapBox();
      const gx = S(-HALF), gy = T(-HALF), gs = 2 * HALF * s, bx = S(box[0]), by = T(box[1]), bw = (box[2] - box[0]) * s, bh = (box[3] - box[1]) * s;
      const world = fn => { c.save(); c.transform(s, 0, 0, s, -v.ox * s, -v.oy * s); fn(1 / s); c.restore(); };
      const onPhoto = base === 'imagery';
      c.fillStyle = COL.void; c.fillRect(0, 0, W, H);
      c.imageSmoothingEnabled = true; c.imageSmoothingQuality = 'high';

      // --- base map, clipped to the map's square ---
      c.save(); c.beginPath(); c.rect(bx, by, bw, bh); c.clip();
      if (onPhoto) { c.fillStyle = '#262b22'; c.fillRect(bx, by, bw, bh); this.drawTiles(c, dpr); }
      else if (base === 'soil' && this.soilCv.width && D.grid) c.drawImage(this.soilCv, gx, gy, gs, gs);
      else if (this.plainCv.width) c.drawImage(this.plainCv, gx, gy, gs, gs);
      else { c.fillStyle = '#93a66b'; c.fillRect(bx, by, bw, bh); }
      if (base !== 'soil' && P.soilOn && D.grid && this.soilCv.width) { c.globalAlpha = P.soilOpacity; c.drawImage(this.soilCv, gx, gy, gs, gs); c.globalAlpha = 1; }
      if (L.hill && this.hillRect && this.hillCv.width) { const r = this.hillRect; c.globalAlpha = onPhoto ? 0.6 : 0.95; c.drawImage(this.hillCv, S(r[0]), T(r[1]), r[2] * s, r[3] * s); c.globalAlpha = 1; }
      if (L.underlay && D.underlayImg && D.mapNotes.underlay) {
        const u = D.mapNotes.underlay, mm = u.m;
        c.save(); c.globalAlpha = u.opacity; c.transform(mm[0] * s, mm[1] * s, mm[2] * s, mm[3] * s, (mm[4] - v.ox) * s, (mm[5] - v.oy) * s); c.drawImage(D.underlayImg, 0, 0); c.restore();
      }
      if (L.tint && this.regionMap && this.tintCv.width) c.drawImage(this.tintCv, bx, by, bw, bh);

      // --- water ---
      const MP = MapData.paths;
      if (L.water && MP && (MP.rivers.length || MP.lakes)) this.layerAlpha(c, onPhoto ? 0.82 : 1, g => {
        g.save(); g.transform(s, 0, 0, s, -v.ox * s, -v.oy * s); const px = 1 / s; g.lineJoin = g.lineCap = 'round';
        for (const b of MP.rivers) { g.strokeStyle = COL.bank; g.lineWidth = Math.max(b.w, 2 * px) + 2.4 * px; g.stroke(b.path); }
        if (MP.lakes) { g.strokeStyle = COL.bank; g.lineWidth = 2.4 * px; g.stroke(MP.lakes); g.fillStyle = COL.water; g.fill(MP.lakes); }
        for (const b of MP.rivers) { g.strokeStyle = COL.water; g.lineWidth = Math.max(b.w, 2 * px); g.stroke(b.path); }
        g.restore();
      });
      if (L.gridl) {
        c.strokeStyle = 'rgba(255,255,255,.16)'; c.lineWidth = 1; c.beginPath();
        for (let g = -HALF; g <= HALF; g += 50000) { c.moveTo(S(g), by); c.lineTo(S(g), by + bh); c.moveTo(bx, T(g)); c.lineTo(bx + bw, T(g)); }
        c.stroke();
      }
      if (L.veins) {
        c.strokeStyle = 'rgba(124,196,255,.85)'; c.lineWidth = 1.3; c.setLineDash([5, 4]);
        for (const vn of w.veins) { const p = vn.path; if (p.length < 4) continue; c.beginPath(); c.moveTo(S(p[0]), T(p[1])); for (let k = 2; k < p.length; k += 2) c.lineTo(S(p[k]), T(p[k + 1])); c.stroke(); }
        c.setLineDash([]); c.fillStyle = '#7cc4ff';
        for (const vn of w.veins) { c.beginPath(); c.arc(S(vn.x), T(vn.y), 2.5, 0, TAU); c.fill(); }
      }
      if (L.trees) { c.fillStyle = 'rgba(28,74,40,.85)'; const t = w.trees; c.beginPath(); for (let k = 0; k < t.length; k += 2) c.rect(S(t[k]) - 1.2, T(t[k + 1]) - 1.2, 2.4, 2.4); c.fill(); }

      // --- roads ---
      if (L.mapRoads && MP && MP.roads.length) world(px => {
        c.lineJoin = c.lineCap = 'round'; c.globalAlpha = onPhoto ? 0.92 : 1;
        for (const b of MP.roads) { c.strokeStyle = COL.roadCase; c.lineWidth = Math.max(b.w, 1.7 * px) + 2.2 * px; c.stroke(b.path); }
        for (const b of MP.roads) { c.strokeStyle = COL.road; c.lineWidth = Math.max(b.w, 1.7 * px); c.stroke(b.path); }
      });
      if (L.roads && w.roads.length) {
        c.lineCap = c.lineJoin = 'round';
        for (const pass of [0, 1]) {
          c.strokeStyle = pass ? COL.built : COL.roadCase; c.lineWidth = Math.max(1.6, 400 * s) + (pass ? 0 : 2.2);
          for (const p of w.roads) { if (p.length < 4) continue; c.beginPath(); c.moveTo(S(p[0]), T(p[1])); for (let k = 2; k < p.length; k += 2) c.lineTo(S(p[k]), T(p[k + 1])); c.stroke(); }
        }
      }
      if (L.known) {
        const R = D.mapNotes.roads; c.lineCap = c.lineJoin = 'round';
        for (const pass of [0, 1]) {
          c.strokeStyle = pass ? '#fff3d6' : 'rgba(40,28,16,.8)'; c.lineWidth = pass ? Math.max(1.2, 250 * s) : Math.max(3.4, 900 * s);
          if (pass) c.setLineDash([6, 6]);
          for (const p of R) { c.beginPath(); c.moveTo(S(p[0]), T(p[1])); for (let k = 2; k < p.length; k += 2) c.lineTo(S(p[k]), T(p[k + 1])); c.stroke(); }
          c.setLineDash([]);
        }
        if (MP && MP.built.length && !w.roads.length) world(px => { c.strokeStyle = 'rgba(255,243,214,.8)'; c.setLineDash([6 * px, 6 * px]); c.lineWidth = 1.3 * px; for (const b of MP.built) c.stroke(b.path); });
        // paths people walk: only a stand-in for roads, so they are left out once the map's real roads are known
        const lr = MP && MP.roads.length ? [] : w.learnedRoads || [], rr = clamp(260 * s, 1.1, 5);
        c.fillStyle = onPhoto ? 'rgba(255,243,214,.75)' : 'rgba(60,40,22,.75)'; c.beginPath();
        for (let k = 0; k < lr.length; k += 2) { const x = S(lr[k]), y = T(lr[k + 1]); if (x < -4 || y < -4 || x > W + 4 || y > H + 4) continue; c.rect(x - rr, y - rr, 2 * rr, 2 * rr); }
        c.fill();
      }

      // --- region borders ---
      if (L.borders) {
        const strokeBoth = (px, drawer) => {
          c.lineJoin = c.lineCap = 'round';
          c.strokeStyle = 'rgba(12,13,15,.55)'; c.lineWidth = 3.6 * px; c.setLineDash([]); drawer();
          c.strokeStyle = 'rgba(255,255,255,.82)'; c.lineWidth = 1.3 * px; c.setLineDash([9 * px, 6 * px]); drawer();
          c.setLineDash([]);
        };
        if (MP && MP.borders) world(px => strokeBoth(px, () => c.stroke(MP.borders)));
        else if (this.regionEdges) world(px => strokeBoth(px, () => c.stroke(this.regionEdges)));
      }
      c.restore();   // end of clip
      c.strokeStyle = 'rgba(255,255,255,.28)'; c.lineWidth = 1; c.strokeRect(bx + 0.5, by + 0.5, bw - 1, bh - 1);

      // --- buildings ---
      const sel = this.sel, hov = this.hover, is = (o, kind, i) => o && o.kind === kind && o.i === i;
      const pondOf = {}; for (const n of w.nodes) if (n.pond >= 0) pondOf[n.pond] = n.i;
      const footprints = s >= 0.009;
      if (L.buildings) for (const b of w.buildings) {
        if (pondOf[b.i] != null && L.nodes) continue;      // drawn with its fish node
        if (b.x < box[0] || b.y < box[1] || b.x > box[2] || b.y > box[3]) continue;   // markers the game keeps beyond the map's edge
        const px = S(b.x), py = T(b.y); if (px < -200 || py < -200 || px > W + 200 || py > H + 200) continue;
        const lord = b.owner >= 0 ? w.lords[b.owner] : null;
        const fill = b.bType === 39 ? COL.water : b.owner === w.meta.player ? '#f3e6c4' : lord && lord.bandit ? '#e2695c' : lord ? '#a9c0e8' : '#c4c0b4';
        const isSel = is(sel, 'building', b.i), isHov = is(hov, 'building', b.i), dragging = this.drag && this.drag.kind === 'building' && this.drag.i === b.i && this.drag.moved;
        c.globalAlpha = dragging ? 0.35 : 1;
        if (b.poly.length >= 6 && (footprints || b.bType === 39)) {
          polyPath(c, b.poly, S, T); c.fillStyle = fill; c.globalAlpha *= b.bType === 39 ? 0.92 : onPhoto ? 0.42 : b.owner < 0 ? 0.7 : 0.92; c.fill();
          c.globalAlpha = dragging ? 0.35 : 1; c.lineWidth = isSel ? 2.5 : isHov ? 2 : 1; c.strokeStyle = isSel ? '#fff' : isHov ? '#fff' : 'rgba(20,16,10,.85)'; c.stroke();
          if (isSel) { c.lineWidth = 1; c.strokeStyle = COL.accent; c.stroke(); }
        } else {
          const r = isSel || isHov ? 4 : clamp(500 * s, 2.2, 3.4);
          c.beginPath(); c.arc(px, py, r, 0, TAU); c.fillStyle = fill; c.fill(); c.lineWidth = isSel ? 2 : 1; c.strokeStyle = isSel || isHov ? '#fff' : 'rgba(20,16,10,.85)'; c.stroke();
        }
        c.globalAlpha = 1;
      }

      // --- rocks, bushes and fishing spots; people and animals ---
      if (L.kids && L.nodes && s > 0.006) {
        const r = clamp(260 * s, 2, 7);
        for (const n of w.nodes) {
          c.fillStyle = RES[n.type] ? RES[n.type].color : '#555'; c.strokeStyle = 'rgba(255,255,255,.9)'; c.lineWidth = 1;
          for (const k of n.kids) { c.beginPath(); c.arc(S(k[0]), T(k[1]), r, 0, TAU); c.fill(); c.stroke(); }
        }
      }
      if (L.units) {
        const cols = w.roles.map(r => r === 'Hare' ? '#d9c08a' : r === 'Soldier' ? '#ff7b6e' : /Husband|Wife|Son|Daughter/.test(r) ? '#ffffff' : r === 'FreeMerchant' ? '#d7a8ff' : '#c9b79a');
        const r = s > 0.02 ? 2.2 : 1.4;
        for (const u of w.units) {
          if (u[0] < box[0] || u[1] < box[1] || u[0] > box[2] || u[1] > box[3]) continue;
          const x = S(u[0]), y = T(u[1]); if (x < 0 || y < 0 || x > W || y > H) continue;
          c.beginPath(); c.arc(x, y, r, 0, TAU); c.fillStyle = cols[u[2]]; c.fill(); c.lineWidth = 0.8; c.strokeStyle = 'rgba(0,0,0,.65)'; c.stroke();
        }
      }

      // --- region names ---
      if (L.labels) {
        // a name steps aside when markers sit on top of the region's centre
        const occ = [S(w.meta.camp[0]), T(w.meta.camp[1])], fs = this.regionLabelSize();
        if (L.nodes) for (const n of w.nodes) occ.push(S(n.x), T(n.y));
        if (L.bandits) for (const q of w.squads) if (this.squadShown(q)) occ.push(S(q.x), T(q.y));
        this.labelPos = {};
        for (const r of w.regions) {
          const x = S(r.c[0]), y0 = T(r.c[1]), half = r.name.trim().length * fs * 0.38 + 20; let y = y0;
          for (const dy of [0, -32, 36, -60, 64]) {
            const top = y0 + dy - fs - 10, bottom = y0 + dy + fs * 2.4 + 10; let clash = false;
            for (let k = 0; k < occ.length; k += 2) if (Math.abs(occ[k] - x) < half && occ[k + 1] > top && occ[k + 1] < bottom) { clash = true; break; }
            if (!clash) { y = y0 + dy; break; }
          }
          this.labelPos[r.i] = [x, y];
          this.drawRegionLabel(c, x, y, r, is(sel, 'region', r.i), is(hov, 'region', r.i));
        }
      }

      // --- ponds, then markers ---
      const d = this.drag, moving = (kind, i) => d && d.moved && d.kind === kind && d.i === i;
      if (L.nodes) for (const n of w.nodes) {
        const b = n.pond >= 0 ? w.buildings[n.pond] : null; if (!b || b.poly.length < 6) continue;
        const hot = is(sel, 'node', n.i), resizing = d && d.kind === 'pond' && d.i === n.i;
        polyPath(c, b.poly, S, T); c.globalAlpha = moving('node', n.i) || resizing ? 0.35 : 0.92; c.fillStyle = COL.water; c.fill();
        c.globalAlpha = 1; c.lineWidth = hot ? 2.5 : 1.6; c.strokeStyle = hot ? '#fff' : COL.bank; c.stroke();
      }
      const nodeR = s < 0.0022 ? 8.5 : 10.5;
      if (L.bandits) {
        const linked = new Set(w.nodes.map(n => n.squad));
        for (const q of w.squads) {
          const herd = q.type === 'Wildlife' && !linked.has(q.id);
          if ((q.type !== 'Bandits' && !herd) || Math.abs(q.x) > HALF || Math.abs(q.y) > HALF) continue;
          const st = herd ? RES.SmallGame : BANDIT;
          this.badge(c, S(q.x), T(q.y), { r: nodeR, color: st.color, icon: st.icon, square: !herd, count: q.units, sel: is(sel, 'squad', q.i), hover: is(hov, 'squad', q.i), dim: moving('squad', q.i) });
          if (L.names && s >= 0.0055 && !herd) this.label(c, 'Bandit camp', S(q.x), T(q.y) + nodeR + 11, 11, 600);
        }
      }
      if (L.nodes) for (const n of w.nodes) {
        const st = RES[n.type] || { color: '#555', icon: 'help' }, x = S(n.x), y = T(n.y);
        if (x < -40 || y < -40 || x > W + 40 || y > H + 40) continue;
        this.badge(c, x, y, { r: nodeR, color: st.color, ink: st.ink, icon: st.icon, rich: n.rich, sel: is(sel, 'node', n.i), hover: is(hov, 'node', n.i), dim: moving('node', n.i), mark: this.swapFrom === n.i });
        if (L.names && s >= 0.0055) this.label(c, nodeName(n), x, y + nodeR + 11, 11, 600);
      }
      { // the player's camp
        const cp = w.meta.camp, x = S(cp[0]), y = T(cp[1]);
        this.badge(c, x, y, { r: nodeR + 1, color: '#16181b', ink: COL.accent, icon: 'camp', ring: COL.accent, sel: sel && sel.kind === 'camp', hover: hov && hov.kind === 'camp' });
        if (L.names && s >= 0.0035) this.label(c, 'Your camp', x, y + nodeR + 12, 11, 600);
      }
      if (live) this.drawOverlays(c, W, H, S, T, nodeR);
    },

    // draws `paint` at a given opacity as one layer, so overlapping strokes do not darken each other
    layerAlpha(c, alpha, paint) {
      if (alpha >= 0.995) { paint(c); return; }
      const sc = this.scratch, cv = c.canvas;
      if (sc.width !== cv.width || sc.height !== cv.height) { sc.width = cv.width; sc.height = cv.height; }
      const g = sc.getContext('2d'); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, sc.width, sc.height); g.setTransform(c.getTransform());
      paint(g);
      c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = alpha; c.drawImage(sc, 0, 0); c.restore();
    },

    // game imagery: picks the tile level for the zoom, draws what is loaded and coarser tiles as stand-ins
    drawTiles(c, dpr) {
      const o = MapData.ortho; if (!o) return;
      const v = this.view, P = this.prefs, [x0, y0, x1, y1] = o.bounds, tp = o.tile || 512, maxZ = Math.max(0, (o.levels || 1) - 1);
      const W = c.canvas.width / dpr, H = c.canvas.height / dpr;
      const z = clamp(Math.ceil(Math.log2((x1 - x0) * v.s * dpr / tp) - 0.25), 0, maxZ), n = 1 << z, tw = (x1 - x0) / n, th = (y1 - y0) / n;
      const ca = clamp(Math.floor((v.ox - x0) / tw), 0, n - 1), cb = clamp(Math.floor((v.ox + W / v.s - x0) / tw), 0, n - 1);
      const ra = clamp(Math.floor((v.oy - y0) / th), 0, n - 1), rb = clamp(Math.floor((v.oy + H / v.s - y0) / th), 0, n - 1);
      const snap = q => Math.round(q * dpr) / dpr;
      const filter = P.brightness !== 100 || P.contrast !== 100 ? `brightness(${P.brightness}%) contrast(${P.contrast}%)` : 'none';
      c.save(); if (filter !== 'none') c.filter = filter;
      MapData.tile(0, 0, 0, true);
      for (let ty = ra; ty <= rb; ty++) for (let tx = ca; tx <= cb; tx++) {
        const X0 = snap((x0 + tx * tw - v.ox) * v.s), X1 = snap((x0 + (tx + 1) * tw - v.ox) * v.s), Y0 = snap((y0 + ty * th - v.oy) * v.s), Y1 = snap((y0 + (ty + 1) * th - v.oy) * v.s);
        const rec = MapData.tile(z, tx, ty, true);
        if (rec && rec.ok) { c.drawImage(rec.img, X0, Y0, X1 - X0, Y1 - Y0); continue; }
        for (let up = 1; up <= z; up++) {       // nearest loaded ancestor, cropped to this tile
          const a = MapData.tile(z - up, tx >> up, ty >> up, false); if (!a || !a.ok) continue;
          const k = 1 << up, sw = a.img.naturalWidth / k, sh = a.img.naturalHeight / k;
          c.drawImage(a.img, (tx - ((tx >> up) << up)) * sw, (ty - ((ty >> up) << up)) * sh, sw, sh, X0, Y0, X1 - X0, Y1 - Y0);
          break;
        }
      }
      c.restore();
    },

    // ---------- markers and text ----------
    // o: { r, color, ink, icon, rich, ring, square, count, sel, hover, dim, mark }
    badge(c, x, y, o) {
      const r = o.r + (o.hover ? 1.5 : 0);
      const shape = rr => { if (o.square) roundRect(c, x - rr, y - rr, 2 * rr, 2 * rr, Math.min(5, rr * 0.45)); else { c.beginPath(); c.arc(x, y, rr, 0, TAU); } };
      c.save();
      if (o.dim) c.globalAlpha = 0.35;
      if (o.sel || o.mark) {
        shape(r + 5); c.lineWidth = 5; c.strokeStyle = 'rgba(12,13,15,.6)'; c.stroke();
        c.lineWidth = 2.6; c.strokeStyle = o.mark ? COL.accent : '#fff'; if (o.mark) c.setLineDash([4, 3]); c.stroke(); c.setLineDash([]);
      } else if (o.hover) { shape(r + 3.5); c.lineWidth = 1.6; c.strokeStyle = 'rgba(255,255,255,.85)'; c.stroke(); }
      c.shadowColor = 'rgba(0,0,0,.6)'; c.shadowBlur = 5; c.shadowOffsetY = 1.5;
      shape(r); c.fillStyle = o.color; c.fill();
      c.shadowColor = 'transparent'; c.shadowBlur = 0; c.shadowOffsetY = 0;
      if (o.rich) { shape(r + 0.6); c.lineWidth = 3; c.strokeStyle = COL.gold; c.stroke(); shape(r + 2.3); c.lineWidth = 1; c.strokeStyle = 'rgba(60,40,0,.85)'; c.stroke(); }
      else { c.lineWidth = 1.7; c.strokeStyle = o.ring || 'rgba(255,255,255,.95)'; c.stroke(); }
      Icons.draw(c, o.icon, x, y, r * 1.34, o.ink || '#fff', 2.1);
      if (o.rich) {       // a small crown sitting on the badge
        const cs = 12, k = cs / 24; c.save(); c.translate(x - cs / 2, y - r - cs + 1.5); c.scale(k, k);
        c.fillStyle = COL.gold; c.strokeStyle = COL.goldInk; c.lineWidth = 2.2; c.lineJoin = 'round'; c.fill(Icons.path('crown')); c.stroke(Icons.path('crown')); c.restore();
      }
      if (o.count != null) {
        const t = String(o.count); c.font = '700 10px ' + FONT; const tw = Math.max(15, c.measureText(t).width + 8);
        roundRect(c, x + r - tw / 2 - 1, y + r - 9, tw, 13, 6.5); c.fillStyle = '#16181b'; c.fill(); c.lineWidth = 1; c.strokeStyle = 'rgba(255,255,255,.85)'; c.stroke();
        c.fillStyle = '#fff'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText(t, x + r - 1, y + r - 2);
      }
      c.restore();
    },
    label(c, text, x, y, size, weight, color) {
      c.save(); c.font = (weight || 500) + ' ' + size + 'px ' + FONT; c.textAlign = 'center'; c.textBaseline = 'middle';
      c.lineJoin = 'round'; c.lineWidth = 3; c.strokeStyle = COL.halo; c.strokeText(text, x, y); c.fillStyle = color || '#fff'; c.fillText(text, x, y); c.restore();
    },
    // a dark pill with text, for measurements and warnings
    tag(c, x, y, text, kind) {
      c.save(); c.font = '600 12px ' + FONT; const tw = c.measureText(text).width + 14;
      roundRect(c, x - tw / 2, y - 11, tw, 22, 6); c.fillStyle = kind === 'bad' ? '#7a1d17' : kind === 'warn' ? '#6b4a08' : 'rgba(22,24,27,.94)'; c.fill();
      c.lineWidth = 1; c.strokeStyle = kind === 'bad' ? COL.bad : kind === 'warn' ? COL.warn : 'rgba(255,255,255,.25)'; c.stroke();
      c.fillStyle = '#fff'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText(text, x, y + 0.5); c.restore();
    },
    regionLabelSize() { return clamp(1900 * this.view.s + 9.5, 11.5, 17); },
    drawRegionLabel(c, x, y, r, selected, hover) {
      const w = D.world, fs = this.regionLabelSize(), name = r.name.trim().toUpperCase();
      c.save(); c.font = '650 ' + fs + 'px ' + FONT; c.textAlign = 'center'; c.textBaseline = 'middle'; c.lineJoin = 'round';
      if ('letterSpacing' in c) c.letterSpacing = (fs * 0.09).toFixed(1) + 'px';
      c.lineWidth = 3.5; c.strokeStyle = COL.halo; c.strokeText(name, x, y);
      c.fillStyle = selected ? COL.accent : hover ? '#fff' : 'rgba(255,255,255,.94)'; c.fillText(name, x, y);
      if (hover && !selected) { const tw = c.measureText(name).width; c.fillRect(x - tw / 2, y + fs * 0.62, tw, 1.5); }
      if ('letterSpacing' in c) c.letterSpacing = '0px';
      const own = r.lord === w.meta.player ? 'Yours' : r.lord >= 0 ? D.lordName(r.lord).split(' ')[0] : 'Unclaimed';
      c.font = '500 ' + Math.max(10.5, fs * 0.72) + 'px ' + FONT; c.lineWidth = 3; c.strokeText(own, x, y + fs * 1.05); c.fillStyle = 'rgba(255,255,255,.8)'; c.fillText(own, x, y + fs * 1.05);
      c.restore();
      // what the region is rich in, as a row of small badges
      const rich = r.tags.filter(t => t.startsWith('strength_')).map(t => t.slice(9));
      if (!rich.length) return;
      const mr = 6.5, gap = 3, total = rich.length * (2 * mr + gap) - gap; let bx = x - total / 2 + mr; const by = y + fs * 1.05 + mr + 9;
      for (const t of rich) {
        const st = RES[t] || { color: '#3f8f4f', icon: 'field' };
        c.beginPath(); c.arc(bx, by, mr, 0, TAU); c.fillStyle = st.color; c.fill(); c.lineWidth = 1.3; c.strokeStyle = COL.gold; c.stroke();
        Icons.draw(c, st.icon, bx, by, mr * 1.35, st.ink || '#fff', 2.4);
        bx += 2 * mr + gap;
      }
    },

    // ---------- tool overlays (interactive view only) ----------
    drawOverlays(c, W, H, S, T, nodeR) {
      const w = D.world, d = this.drag, s = this.view.s, sel = this.sel;
      const warnTag = (x, y) => { if (this.warn.length) this.tag(c, x, y, Place.summary(this.warn), this.warn.some(q => q.sev === 'bad') ? 'bad' : 'warn'); };
      const lead = (ax, ay, bx, by) => { c.save(); c.strokeStyle = 'rgba(255,255,255,.8)'; c.lineWidth = 1.3; c.setLineDash([4, 4]); c.beginPath(); c.moveTo(ax, ay); c.lineTo(bx, by); c.stroke(); c.restore(); };

      // a faint line from the selected thing to your camp
      if (sel && (sel.kind === 'node' || sel.kind === 'squad') && !(d && d.moved)) {
        const p = this.posOf(sel), cp = w.meta.camp;
        if (p) { c.save(); c.strokeStyle = 'rgba(255,255,255,.45)'; c.setLineDash([2, 5]); c.lineWidth = 1.2; c.beginPath(); c.moveTo(S(p[0]), T(p[1])); c.lineTo(S(cp[0]), T(cp[1])); c.stroke(); c.restore(); }
      }
      // the resize handle of a selected pond
      const ph = this.pondHandle();
      if (ph && !(d && d.kind === 'pond')) {
        const hx = S(ph.hx), hy = T(ph.hy), hot = this.hover && this.hover.kind === 'handle';
        c.beginPath(); c.arc(hx, hy, hot ? 7.5 : 6, 0, TAU); c.fillStyle = '#fff'; c.fill(); c.lineWidth = 2; c.strokeStyle = COL.bank; c.stroke();
        Icons.draw(c, 'resize', hx, hy, 9, COL.bank, 3);
      }
      // dragging things
      if (d && d.moved && d.kind === 'node') {
        const n = w.nodes[d.i], st = RES[n.type], x = S(d.wx), y = T(d.wy), b = n.pond >= 0 ? w.buildings[n.pond] : null;
        lead(S(n.x), T(n.y), x, y);
        if (b && b.poly.length >= 6) { polyPath(c, b.poly, S, T, d.wx - n.x, d.wy - n.y); c.fillStyle = 'rgba(63,136,201,.55)'; c.fill(); c.strokeStyle = '#fff'; c.lineWidth = 1.5; c.setLineDash([5, 4]); c.stroke(); c.setLineDash([]); }
        this.badge(c, x, y, { r: nodeR, color: st.color, ink: st.ink, icon: st.icon, rich: n.rich, sel: true });
        warnTag(x, y - nodeR - 26);
      }
      if (d && d.moved && d.kind === 'squad') {
        const q = w.squads[d.i], x = S(d.wx), y = T(d.wy), herd = q.type === 'Wildlife', st = herd ? RES.SmallGame : BANDIT;
        lead(S(q.x), T(q.y), x, y);
        this.badge(c, x, y, { r: nodeR, color: st.color, icon: st.icon, square: !herd, count: q.units, sel: true });
        warnTag(x, y - nodeR - 26);
      }
      if (d && d.moved && d.kind === 'building') {
        const b = w.buildings[d.i], x = S(d.wx), y = T(d.wy);
        lead(S(b.x), T(b.y), x, y);
        if (b.poly.length >= 6 && s >= 0.009) { polyPath(c, b.poly, S, T, d.wx - b.x, d.wy - b.y); c.fillStyle = 'rgba(255,255,255,.35)'; c.fill(); c.strokeStyle = '#fff'; c.lineWidth = 2; c.stroke(); }
        else { c.beginPath(); c.arc(x, y, 5, 0, TAU); c.fillStyle = '#fff'; c.fill(); c.strokeStyle = COL.accent; c.lineWidth = 2; c.stroke(); }
        warnTag(x, y - 24);
      }
      if (d && d.kind === 'pond') {
        const n = w.nodes[d.i], b = w.buildings[n.pond], k = d.scale, pts = [];
        for (let i = 0; i < b.poly.length; i += 2) pts.push(d.cx + (b.poly[i] - d.cx) * k, d.cy + (b.poly[i + 1] - d.cy) * k);
        polyPath(c, pts, S, T); c.fillStyle = 'rgba(63,136,201,.6)'; c.fill(); c.strokeStyle = '#fff'; c.lineWidth = 2; c.setLineDash([6, 4]); c.stroke(); c.setLineDash([]);
        const hx = S(d.cx + (d.hx0 - d.cx) * k), hy = T(d.cy + (d.hy0 - d.cy) * k);
        lead(S(d.cx), T(d.cy), hx, hy);
        c.beginPath(); c.arc(hx, hy, 7, 0, TAU); c.fillStyle = '#fff'; c.fill(); c.lineWidth = 2; c.strokeStyle = COL.accent; c.stroke();
        this.tag(c, hx, hy - 22, 'radius ' + fmt(d.r0 * k / 100, 1) + ' m');
      }
      // a ghost under the cursor while adding or copying
      if (this.placing && this.mouse) {
        const pl = this.placing, x = this.mouse.sx, y = this.mouse.sy;
        if (pl.kind === 'bandits') this.badge(c, x, y, { r: nodeR, color: BANDIT.color, icon: BANDIT.icon, square: true, sel: true });
        else { const src = pl.kind === 'clone' ? w.nodes[pl.i] : pl, st = RES[src.type]; if (st) this.badge(c, x, y, { r: nodeR, color: st.color, ink: st.ink, icon: st.icon, rich: src.rich, sel: true }); }
        warnTag(x, y - nodeR - 26);
      }
      if (this.pen && this.pen.length >= 4) { c.strokeStyle = COL.accent; c.lineWidth = 3; c.lineJoin = c.lineCap = 'round'; c.beginPath(); c.moveTo(S(this.pen[0]), T(this.pen[1])); for (let k = 2; k < this.pen.length; k += 2) c.lineTo(S(this.pen[k]), T(this.pen[k + 1])); c.stroke(); }
      if (this.align) this.align.pts.forEach((q, i) => { c.fillStyle = i % 2 ? COL.water : COL.accent; c.beginPath(); c.arc(S(q[0]), T(q[1]), 6, 0, TAU); c.fill(); c.strokeStyle = '#fff'; c.lineWidth = 1.5; c.stroke(); this.tag(c, S(q[0]), T(q[1]) - 20, (i % 2 ? 'map ' : 'picture ') + (Math.floor(i / 2) + 1)); });
      if (this.field) {
        const f = this.field, ax = S(Math.min(f.x0, f.x1)), ay = T(Math.min(f.y0, f.y1)), bw = Math.abs(f.x1 - f.x0) * s, bh = Math.abs(f.y1 - f.y0) * s;
        c.fillStyle = 'rgba(224,168,74,.22)'; c.fillRect(ax, ay, bw, bh); c.strokeStyle = '#fff'; c.lineWidth = 1.5; c.strokeRect(ax, ay, bw, bh);
        if (bw > 40) this.tag(c, ax + bw / 2, ay - 14, m(Math.abs(f.x1 - f.x0)) + ' × ' + m(Math.abs(f.y1 - f.y0)) + ' m');
      }
      if (this.measure) {
        const q = this.measure, ax = S(q.x0), ay = T(q.y0), bx = S(q.x1), by = T(q.y1);
        c.strokeStyle = 'rgba(12,13,15,.7)'; c.lineWidth = 4; c.beginPath(); c.moveTo(ax, ay); c.lineTo(bx, by); c.stroke();
        c.strokeStyle = '#fff'; c.lineWidth = 2; c.stroke();
        for (const [x, y] of [[ax, ay], [bx, by]]) { c.beginPath(); c.arc(x, y, 4, 0, TAU); c.fillStyle = '#fff'; c.fill(); c.strokeStyle = 'rgba(12,13,15,.8)'; c.lineWidth = 1.5; c.stroke(); }
        this.tag(c, (ax + bx) / 2, (ay + by) / 2 - 16, fmt(m(dist(q.x0, q.y0, q.x1, q.y1))) + ' m');
      }
      if (this.tool === 'brush' && this.mouse) {
        const r = this.brush.radius * 100 * s, x = this.mouse.sx, y = this.mouse.sy;
        c.strokeStyle = 'rgba(12,13,15,.8)'; c.lineWidth = 3; c.beginPath(); c.arc(x, y, r, 0, TAU); c.stroke();
        c.strokeStyle = '#fff'; c.lineWidth = 1.3; c.stroke();
        c.setLineDash([3, 3]); c.beginPath(); c.arc(x, y, r * this.brush.hard, 0, TAU); c.stroke(); c.setLineDash([]);
      }
    },

    // a 4:1 picture of the area around the camp, used as the save's thumbnail
    poster() {
      const cv = document.createElement('canvas'); cv.width = 1024; cv.height = 256;
      const c = cv.getContext('2d'), keep = this.view, w = D.world, cp = w.meta.camp, s = 1024 / 220000;
      this.view = { s, ox: cp[0] - 512 / s, oy: cp[1] - 128 / s };
      const keepSel = this.sel, keepHover = this.hover; this.sel = null; this.hover = null;
      try { this.render(c, 1024, 256, { interactive: false, dpr: 1 }); } finally { this.view = keep; this.sel = keepSel; this.hover = keepHover; }
      c.fillStyle = 'rgba(12,13,15,.82)'; c.fillRect(0, 0, 1024, 36);
      c.fillStyle = '#fff'; c.font = '600 19px ' + FONT; c.textAlign = 'left'; c.textBaseline = 'middle';
      c.fillText(w.meta.saveName + '  ·  ' + D.levelName(w.meta.level) + '  ·  ' + D.dateText(w.meta.day, w.meta.year), 14, 18);
      c.textAlign = 'right'; c.font = '500 13px ' + FONT; c.fillStyle = 'rgba(255,255,255,.7)'; c.fillText('edited with Domesday', 1010, 18);
      return cv.toDataURL('image/png');
    }
  });
})();
