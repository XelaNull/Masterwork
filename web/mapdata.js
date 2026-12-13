// Domesday map data: what was captured from the running game for a map (imagery tiles, roads, rivers,
// region borders, heights) and the placement checks built on it. Everything here is optional: an older
// Domesday program, or a map that was never captured, simply leaves these empty.
const MapData = {
  level: null, survey: null, ortho: null, height: null, paths: null,
  supported: null,          // null = not asked yet, false = the running program has no /api/mapdata
  tiles: new Map(), tileClock: 0,

  async load(level, force) {
    if (!level) return;
    if (this.level === level && !force && this.supported !== null) return;
    this.level = level; this.survey = null; this.ortho = null; this.height = null; this.paths = null; this.tiles.clear();
    let data = null;
    try { data = await D.api.get('/api/mapdata?level=' + encodeURIComponent(level)); this.supported = true; }
    catch (e) { this.supported = e.status === 404 ? false : this.supported; }
    if (this.level !== level) return;   // another map was requested meanwhile
    if (data) {
      this.survey = data.survey || null; this.ortho = data.ortho && data.ortho.bounds ? data.ortho : null;
      const hd = this.survey && this.survey.height;
      if (hd && hd.n > 1) {
        if (Array.isArray(hd.z) && hd.z.length >= hd.n * hd.n) this.height = { n: hd.n, minX: hd.minX || 0, minY: hd.minY || 0, step: hd.step || 1, z: Int16Array.from(hd.z) };
        else try {
          const b = await D.api.bin('/api/mapheight?level=' + encodeURIComponent(level));
          if (b.length >= hd.n * hd.n * 2) this.height = { n: hd.n, minX: hd.minX || 0, minY: hd.minY || 0, step: hd.step || 1, z: new Int16Array(b.buffer, b.byteOffset, hd.n * hd.n) };
        } catch (e) { }
      }
      if (this.level !== level) return;
      this.build();
    }
    D.emit('mapdata');                  // (renderers rebuild their caches on this event)
  },

  // ---------- survey geometry ----------
  // normalises {w, pts} lines: flat coordinate array, per-point widths, bounding box
  lines(key) {
    const out = [], src = this.survey && this.survey[key];
    if (!Array.isArray(src)) return out;
    for (const it of src) {
      const pts = it && it.pts; if (!Array.isArray(pts) || pts.length < 2) continue;
      const flat = Array.isArray(pts[0]) ? pts.flatMap(p => [+p[0], +p[1]]) : pts.map(Number);
      const n = flat.length >> 1; if (n < 2) continue;
      const w = new Float32Array(n), wa = Array.isArray(it.w) ? it.w : null;
      for (let i = 0; i < n; i++) w[i] = wa ? +wa[Math.min(i, wa.length - 1)] || 0 : +it.w || 0;
      let minX = 1e12, minY = 1e12, maxX = -1e12, maxY = -1e12, maxW = 0;
      for (let i = 0; i < n; i++) { const x = flat[2 * i], y = flat[2 * i + 1]; if (x < minX) minX = x; if (x > maxX) maxX = x; if (y < minY) minY = y; if (y > maxY) maxY = y; if (w[i] > maxW) maxW = w[i]; }
      out.push({ p: flat, w, n, minX, minY, maxX, maxY, maxW, varying: !!wa });
    }
    return out;
  },
  // groups line segments into Path2D objects by (quantised) width, in world coordinates
  buckets(lines, quantum) {
    const map = new Map();
    const pathFor = w => { let b = map.get(w); if (!b) { b = { w, path: new Path2D() }; map.set(w, b); } return b.path; };
    for (const l of lines) {
      if (!l.varying) {
        const path = pathFor(Math.round(l.w[0]));
        path.moveTo(l.p[0], l.p[1]); for (let i = 1; i < l.n; i++) path.lineTo(l.p[2 * i], l.p[2 * i + 1]);
        continue;
      }
      let last = -1, path = null;
      for (let i = 0; i + 1 < l.n; i++) {
        const w = Math.max(quantum, Math.round((l.w[i] + l.w[i + 1]) / 2 / quantum) * quantum);
        if (w !== last) { path = pathFor(w); path.moveTo(l.p[2 * i], l.p[2 * i + 1]); last = w; }
        path.lineTo(l.p[2 * i + 2], l.p[2 * i + 3]);
      }
    }
    return [...map.values()].sort((a, b) => a.w - b.w);
  },
  build() {
    const s = this.survey; if (!s) { this.paths = null; return; }
    const roads = this.lines('roads'), built = this.lines('built'), rivers = this.lines('rivers'), borders = this.lines('borders'), lakes = this.lines('lakes');
    const lakePath = new Path2D();
    for (const l of lakes) { lakePath.moveTo(l.p[0], l.p[1]); for (let i = 1; i < l.n; i++) lakePath.lineTo(l.p[2 * i], l.p[2 * i + 1]); lakePath.closePath(); }
    const borderPath = new Path2D();
    for (const l of borders) { borderPath.moveTo(l.p[0], l.p[1]); for (let i = 1; i < l.n; i++) borderPath.lineTo(l.p[2 * i], l.p[2 * i + 1]); }
    this.geo = { roads, built, rivers, borders, lakes };
    this.paths = {
      roads: this.buckets(roads, 100), built: this.buckets(built, 100), rivers: this.buckets(rivers, 300),
      lakes: lakes.length ? lakePath : null, borders: borders.length ? borderPath : null
    };
  },
  has(key) { return !!(this.geo && this.geo[key] && this.geo[key].length); },

  // distance from a point to the nearest line of a set, less half the line's width there; also says whether the point is on it
  nearest(lines, x, y, reach) {
    let best = 1e12, inside = false;
    for (const l of lines) {
      const pad = reach + l.maxW / 2;
      if (x < l.minX - pad || x > l.maxX + pad || y < l.minY - pad || y > l.maxY + pad) continue;
      const p = l.p;
      for (let i = 0; i + 1 < l.n; i++) {
        const ax = p[2 * i], ay = p[2 * i + 1], dx = p[2 * i + 2] - ax, dy = p[2 * i + 3] - ay, l2 = dx * dx + dy * dy;
        let t = l2 ? ((x - ax) * dx + (y - ay) * dy) / l2 : 0; t = t < 0 ? 0 : t > 1 ? 1 : t;
        const d = Math.hypot(x - ax - t * dx, y - ay - t * dy) - (l.w[i] + (l.w[i + 1] - l.w[i]) * t) / 2;
        if (d < best) { best = d; if (d <= 0) inside = true; }
      }
    }
    return { dist: Math.max(0, best), inside };
  },
  inPolygon(l, x, y) {
    let c = false; const p = l.p;
    for (let i = 0, j = l.n - 1; i < l.n; j = i++) {
      const xi = p[2 * i], yi = p[2 * i + 1], xj = p[2 * j], yj = p[2 * j + 1];
      if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c;
    }
    return c;
  },
  // { water: bool, riverDist: cm or null, roadDist: cm or null } from the survey alone
  probe(x, y) {
    const g = this.geo; if (!g) return { water: false, riverDist: null, roadDist: null, survey: false };
    const rv = this.nearest(g.rivers, x, y, 30000);
    let water = rv.inside; for (const l of g.lakes) if (!water && this.inPolygon(l, x, y)) water = true;
    const rd = Math.min(this.nearest(g.roads, x, y, 30000).dist, this.nearest(g.built, x, y, 30000).dist);
    return { water, riverDist: rv.dist < 1e11 ? rv.dist : null, roadDist: rd < 1e11 ? rd : null, survey: true };
  },

  // ---------- heights ----------
  heightAt(x, y) {
    const hm = this.height; if (!hm) return null;
    const gx = (x - hm.minX) / hm.step, gy = (y - hm.minY) / hm.step, n = hm.n;
    if (gx < 0 || gy < 0 || gx > n - 1 || gy > n - 1) return null;
    const x0 = Math.min(n - 2, Math.floor(gx)), y0 = Math.min(n - 2, Math.floor(gy)), fx = gx - x0, fy = gy - y0, z = hm.z, i = y0 * n + x0;
    return (z[i] * (1 - fx) + z[i + 1] * fx) * (1 - fy) + (z[i + n] * (1 - fx) + z[i + n + 1] * fx) * fy;
  },
  slopeAt(x, y) {
    const d = 600, a = this.heightAt(x - d, y), b = this.heightAt(x + d, y), c = this.heightAt(x, y - d), e = this.heightAt(x, y + d);
    if (a == null || b == null || c == null || e == null) return null;
    return Math.hypot(b - a, e - c) / (2 * d);
  },

  // ---------- imagery tiles ----------
  tileUrl(z, x, y) { return '/api/maptile?level=' + encodeURIComponent(this.level) + '&z=' + z + '&x=' + x + '&y=' + y + (this.ortho && this.ortho.stamp ? '&v=' + this.ortho.stamp : ''); },
  // returns the tile record, starting the download when `load` is set; rec.ok says the image can be drawn
  tile(z, x, y, load) {
    const key = z + '/' + x + '/' + y; let rec = this.tiles.get(key);
    if (!rec && load) {
      rec = { ok: false, img: new Image(), used: 0 };
      rec.img.onload = () => { rec.ok = true; D.emit('tile'); };
      rec.img.src = this.tileUrl(z, x, y);
      this.tiles.set(key, rec);
      if (this.tiles.size > 420) this.prune();
    }
    if (rec) rec.used = ++this.tileClock;
    return rec;
  },
  prune() {
    const all = [...this.tiles.entries()].sort((a, b) => a[1].used - b[1].used);
    for (let i = 0; i < all.length - 300; i++) { if (all[i][0] === '0/0/0') continue; all[i][1].img.src = ''; this.tiles.delete(all[i][0]); }
  }
};

// ---------- placement checks ----------
// How far a new thing should stay from a road, as the program itself applies it when adding.
const Place = {
  remoteOk: null, timer: 0, seq: 0,
  clearance(kind) { return kind === 'Fish' ? 6500 : kind === 'SmallGame' ? 0 : 3500; },

  // turns raw facts into warnings: [{ sev: 'bad' | 'warn', text }]
  judge(f, kind) {
    const out = [], clear = this.clearance(kind);
    if (f.outside) out.push({ sev: 'bad', text: 'outside the map' });
    if (f.water) out.push({ sev: 'bad', text: 'in water' });
    if (f.roadDist != null && f.roadDist < clear) out.push({ sev: 'warn', text: f.roadDist < 150 ? 'on a road' : m(f.roadDist) + ' m from a road' });
    if (f.slope != null && f.slope > 0.35) out.push({ sev: 'warn', text: 'steep ground' });
    return out;
  },
  // instant answer from what the page already knows
  local(x, y, kind) {
    const f = MapData.probe(x, y);
    f.outside = Math.abs(x) > HALF || Math.abs(y) > HALF;
    const rd = Atlas.roadDist(x, y);    // roads you traced and paths your people walk
    if (rd < 1e11) f.roadDist = f.roadDist == null ? rd : Math.min(f.roadDist, rd);
    f.slope = MapData.slopeAt(x, y);
    return this.judge(f, kind);
  },
  // asks the program as well (it knows more), a short moment after the cursor settles; `cb` gets the warnings
  check(x, y, kind, cb) {
    cb(this.local(x, y, kind));
    clearTimeout(this.timer);
    if (this.remoteOk === false || !D.world) return;
    const seq = ++this.seq;
    this.timer = setTimeout(async () => {
      try {
        const f = await D.api.get('/api/placecheck?x=' + Math.round(x) + '&y=' + Math.round(y));
        this.remoteOk = true; if (seq !== this.seq) return;
        f.outside = Math.abs(x) > HALF || Math.abs(y) > HALF;
        cb(this.judge(f, kind));
      } catch (e) { if (e.status === 404) this.remoteOk = false; }
    }, 140);
  },
  cancel() { clearTimeout(this.timer); this.seq++; },
  summary(warnings) { return warnings && warnings.length ? warnings.map(w => w.text).join(', ') : ''; }
};
