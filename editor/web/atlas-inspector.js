// Domesday Atlas, part 4: the details panel beside the map.
Object.assign(Atlas, {
  inspect() {
    const el = this.insp; if (!el || !D.world) return;
    const keep = el.scrollTop; el.innerHTML = '';
    const w = D.world, s = this.sel;
    if (this.tool === 'field' || this.field) this.inspectField(el);
    else if (!s) this.inspectHome(el);
    else if (s.kind === 'node' && w.nodes[s.i]) this.inspectNode(el, w.nodes[s.i]);
    else if (s.kind === 'region' && w.regions[s.i]) this.inspectRegion(el, w.regions[s.i]);
    else if (s.kind === 'building' && w.buildings[s.i]) this.inspectBuilding(el, w.buildings[s.i]);
    else if (s.kind === 'squad' && w.squads[s.i]) this.inspectSquad(el, w.squads[s.i]);
    else if (s.kind === 'camp') this.inspectCamp(el);
    else this.inspectHome(el);
    el.scrollTop = keep;
  },

  // ---------- building blocks ----------
  panelHead(el, badge, title, sub) {
    el.append(h('div', { class: 'insp-head' }, badge, h('div', { class: 'insp-title' }, h('h2', null, title), sub ? h('div', { class: 'sub' }, sub) : null),
      this.sel ? UI.iconBtn('close', 'Clear the selection', () => this.select(null), { key: 'Esc', tipSide: 'left' }) : null,
      UI.iconBtn('chevronRight', 'Hide this panel', () => this.showInspector(false), { key: 'I', tipSide: 'left' })));
  },
  sec(title, ...kids) { return h('section', { class: 'isec' }, title ? h('h3', null, title) : null, kids); },
  iconBadge(name, bg, fg) { return h('span', { class: 'badge', style: { background: bg || '#30353b', color: fg || '#fff', width: '28px', height: '28px' } }, icon(name, 17)); },
  soilRow(wx, wy) {
    const s = this.soilAt(wx, wy); if (!s) return h('span', { class: 'dim' }, 'off the map');
    return h('span', { class: 'crops' }, ...[2, 1, 0].map(c => h('span', { class: 'st-crop', 'data-tip': D.cropName(c), 'data-tip-side': 'top' }, h('i', { style: { background: `rgb(${CROP_COL[c]})` } }), pct(s[c]) + '%')));
  },
  // a clickable row for a resource in a list
  nodeRow(n, extra) {
    return h('button', { class: 'list-row', onclick: () => this.select({ kind: 'node', i: n.i }), ondblclick: () => this.focus(n.x, n.y, 500) }, resBadge(n.type, n.rich, 20), h('span', { class: 'grow' }, nodeName(n)), extra ? h('span', { class: 'dim' }, extra) : null);
  },
  // The game's own hunting and fishing reserve (server: Reserve.cs): one quiet sentence a number, and the repair by hand.
  // For a resource: only the reserve of its own product. For a region: every reserve it has.
  reserveSec(region, type) {
    const prod = { Fish: [30], Eel: [32], SmallGame: [330, 9] }[type] || [];
    const rows = ((D.world || {}).reserves || []).filter(q => q.region === region && (type ? prod.includes(q.product) : q.state !== 'unsettled') && (!q.twin || q.state === 'differs'));
    if (!rows.length) return null;
    return this.sec(type ? 'Reserve' : 'Hunting and fishing reserves',
      ...rows.map(q => h('div', { class: 'help' }, q.text, q.canFix ? h('div', { class: 'row tight' }, h('button', { class: 'small', 'data-tip': 'Writes ' + q.def + (q.limit != null ? ' in place of ' + q.limit : '') + '. Undo puts the old number back.', 'data-tip-side': 'top', onclick: () => D.op({ type: 'setReserveDefault', region: q.region, product: q.product, key: q.key }) }, 'Set the reserve to the game’s default')) : null)),
      rows.some(q => q.canFix) ? h('div', { class: 'help' }, 'Hunters and fishers stop at the reserve. The game writes it once, on the day the region is settled, and Domesday moves it along only while it is still the game’s default. A number that differs, or a missing one, may be your own choice on the workplace’s limits tab in the game, or may be left over from before the herd or pond changed. Domesday cannot tell which, so it changes it only when you ask.') : null);
  },
  placeNotes(x, y, kind) {
    const box = h('div');
    Place.check(x, y, kind, list => { box.innerHTML = ''; if (list.length) box.append(UI.note('This spot is ' + Place.summary(list) + '.', list.some(q => q.sev === 'bad') ? 'bad' : 'warn')); });
    return box;
  },

  // things that sit somewhere they should not: in water, or on a road
  audit() {
    const w = D.world, out = [], traced = D.mapNotes.roads;
    const tracedDist = (x, y) => {
      let best = 1e12;
      for (const p of traced) for (let k = 0; k + 3 < p.length; k += 2) {
        const ax = p[k], ay = p[k + 1], dx = p[k + 2] - ax, dy = p[k + 3] - ay, l2 = dx * dx + dy * dy;
        const t = clamp(l2 ? ((x - ax) * dx + (y - ay) * dy) / l2 : 0, 0, 1), d = dist(x, y, ax + t * dx, ay + t * dy); if (d < best) best = d;
      }
      return best;
    };
    for (const n of w.nodes) {
      const f = MapData.probe(n.x, n.y); let reach = 500;
      if (n.pond >= 0) { const p = w.buildings[n.pond].poly; let r = 0; for (let i = 0; i < p.length; i += 2) r += dist(p[i], p[i + 1], n.x, n.y); reach = r / Math.max(1, p.length / 2) + 200; }
      const rd = Math.min(f.roadDist == null ? 1e12 : f.roadDist, tracedDist(n.x, n.y) - 200);
      if (f.water && n.type !== 'Eel' && n.type !== 'Fish') out.push({ n, text: 'in water' });
      else if (rd < reach) out.push({ n, text: rd < 150 ? 'on a road' : m(rd) + ' m from a road' });
    }
    return out;
  },

  // ---------- nothing selected ----------
  inspectHome(el) {
    const w = D.world, home = w.regions[w.meta.home], cp = w.meta.camp;
    this.panelHead(el, this.iconBadge('map'), w.meta.saveName || w.meta.slot, D.levelName(w.meta.level) + ' · ' + D.dateText(w.meta.day, w.meta.year));
    const bandits = w.squads.filter(q => q.type === 'Bandits'), retainers = (w.retinue || []).reduce((a, t) => a + t.units.length, 0);
    el.append(this.sec(null, UI.kv([
      ['Season', D.season(w.meta.day)],
      ['Your region', home ? h('a', { href: '#', onclick: e => { e.preventDefault(); this.select({ kind: 'region', i: home.i }); } }, home.name.trim()) : 'none'],
      ['Resources', w.nodes.length + ' in ' + w.regions.length + ' regions'],
      ['Bandit camps', h('a', { href: '#', onclick: e => { e.preventDefault(); D.go('realm'); Views.scrollTo('bandit'); } }, String(bandits.length))],
      retainers ? ['Retinue', h('a', { href: '#', onclick: e => { e.preventDefault(); Views.retinueDialog(); } }, retainers + (retainers === 1 ? ' retainer' : ' retainers'))] : null
    ])));

    const issues = this.audit();
    if (issues.length) el.append(this.sec('Placement warnings',
      h('div', { class: 'list' }, ...issues.map(q => h('button', { class: 'list-row', onclick: () => this.select({ kind: 'node', i: q.n.i }, { focus: 400 }) }, icon('warning', 16, 'warn-ic'), h('span', { class: 'grow' }, nodeName(q.n)), h('span', { class: 'dim' }, q.text)))),
      h('div', { class: 'help' }, 'Drag these somewhere clear, or the game may place them oddly.')));
    else if (!MapData.survey) el.append(this.sec('Placement warnings', h('div', { class: 'help' }, 'Domesday cannot see this map’s roads and rivers yet. ', h('a', { href: '#', onclick: e => { e.preventDefault(); GameLink.open(); } }, 'Capture the map from the running game'), ' to get warnings and real imagery.')));

    if (home) {
      const near = w.nodes.filter(n => n.region === home.i).map(n => [dist(n.x, n.y, cp[0], cp[1]), n]).sort((a, b) => a[0] - b[0]);
      el.append(this.sec('In your region', near.length ? h('div', { class: 'list' }, ...near.map(([d, n]) => this.nodeRow(n, fmt(m(d)) + ' m'))) : h('div', { class: 'help' }, 'No resources here yet. Right-click the map to add one.')));
    }
    el.append(this.sec('Shape this save',
      h('div', { class: 'stack' },
        home ? h('button', { onclick: () => Views.composeDialog() }, icon('foundry'), 'Compose home region…') : null,
        h('button', { onclick: () => Views.reshuffleDialog() }, icon('dice'), 'Re-roll resource sites…'),
        h('button', { onclick: () => SoilRoll.open() }, icon('dice'), 'Re-roll soil…'),
        h('button', { onclick: () => Views.rosetta() }, icon('pencil'), 'Names for numbers…')),
      h('div', { class: 'help' }, 'Compose brings the resources you want into your region and lays them out near camp on the poorest soil.')));
    el.append(this.sec('Working on the map', h('ul', { class: 'tips' },
      h('li', null, h('b', null, 'Right-click'), ' the ground to add a resource or a bandit camp.'),
      h('li', null, h('b', null, 'Drag'), ' a marker to move it; its pond, rocks, bushes or herd come along.'),
      h('li', null, h('b', null, 'Select a pond'), ' and drag the white handle to resize it.'),
      h('li', null, h('b', null, 'Wheel'), ' zooms. Drag empty ground, or hold ', h('kbd', null, 'Space'), ', to pan.'),
      h('li', null, h('kbd', null, 'Del'), ' removes the selection, ', h('kbd', null, 'Ctrl Z'), ' undoes.'))));
  },

  // ---------- a resource ----------
  inspectNode(el, n) {
    const w = D.world, deposit = ['Clay', 'Iron', 'Salt'].includes(n.type), game = n.type === 'SmallGame', st = RES[n.type];
    this.panelHead(el, resBadge(n.type, n.rich, 28), nodeName(n), D.regionName(n.region));
    let sync = true;
    const stockLabel = game ? 'Herd size' : deposit || n.type === 'Stone' ? 'Deposit' : 'Yield per season';
    const stockVal = game ? n.herd : n.type === 'Stone' || deposit ? n.amount : n.capacity;
    el.append(this.sec(null, this.placeNotes(n.x, n.y, n.type), UI.kv([
      ['Position', fmt(n.x / 100) + ', ' + fmt(n.y / 100) + ' m'],
      ['From your camp', fmt(m(this.campDist(n.x, n.y))) + ' m'],
      ['Soil here', this.soilRow(n.x, n.y)],
      [stockLabel, h('span', { class: 'row tight' }, h('input', { type: 'number', min: 0, value: stockVal, onchange: e => D.op({ type: 'setAmount', i: n.i, amount: +e.target.value }) }), game ? h('span', { class: 'dim' }, 'animals') : null)]
    ])));

    el.append(this.sec('Richness',
      h('div', { class: 'row' }, UI.segmented([[false, 'Normal'], [true, 'Rich']], n.rich, v => D.op({ type: 'setRich', i: n.i, rich: v, syncTag: sync }))),
      UI.check('Also update the region’s strengths', true, v => { sync = v; }, { tip: 'Adds or removes the matching strength on the region, which is what the region panel shows in the game', tipSide: 'left' }),
      h('div', { class: 'help' }, deposit ? 'A rich deposit holds about ten times as much.' : game ? 'A rich herd is about 27 animals, a normal one about 17.' : 'Rich raises what each piece yields.')));

    if (n.pond >= 0 && w.buildings[n.pond] && w.buildings[n.pond].poly.length >= 6) {
      const b = w.buildings[n.pond], p = b.poly, k = p.length / 2; let cx = 0, cy = 0, r0 = 0;
      for (let i = 0; i < p.length; i += 2) { cx += p[i]; cy += p[i + 1]; } cx /= k; cy /= k;
      for (let i = 0; i < p.length; i += 2) r0 += dist(p[i], p[i + 1], cx, cy); r0 /= k;
      el.append(this.sec('Pond',
        UI.kv([['Radius', UI.stepper(Math.round(r0 / 100), { min: 8, max: 150, unit: 'm', label: 'Pond radius in metres', onChange: v => D.op({ type: 'resizePond', i: n.i, radius: v * 100 }) })]]),
        h('div', { class: 'help' }, 'Or drag the white handle on the pond’s edge. The fish stock follows the water surface.')));
    }
    const reserve = this.reserveSec(n.region, n.type); if (reserve) el.append(reserve);

    el.append(this.sec('Actions',
      h('div', { class: 'row tight wrap' },
        h('button', { class: 'small', onclick: () => this.focus(n.x, n.y, 500) }, icon('target', 14), 'Focus'),
        h('button', { class: 'small', onclick: () => this.startClone(n.i) }, icon('copy', 14), 'Duplicate…'),
        h('button', { class: 'small', onclick: () => this.startSwap(n.i) }, icon('swap', 14), 'Swap with…'),
        h('button', { class: 'small', onclick: () => Views.openLedger('savedResourceNodes/' + n.i) }, icon('ledger', 14), 'Ledger'),
        h('button', { class: 'small danger', 'data-tip': 'Delete', 'data-key': 'Del', onclick: () => this.deleteSelection() }, icon('trash', 14), 'Delete')),
      h('div', { class: 'help' }, 'Drag the marker to move it' + (n.pond >= 0 ? '; its pond and fishing spots come along.' : game ? '; the herd comes along.' : n.kids.length ? '; its pieces come along.' : '.'))));
    if (game) el.append(this.sec(null, UI.note('Keep a herd a few hundred metres clear of where the village will grow: hunters and building work can wipe it out, and the game then removes it for good.')));
  },

  // ---------- a region ----------
  inspectRegion(el, r) {
    const w = D.world, strengths = ['Clay', 'Stone', 'Iron', 'Salt', 'Berries', 'Mushrooms', 'Fish', 'Eel', 'SmallGame', 'Fertility'];
    const setTags = tags => D.op({ type: 'regionTags', i: r.i, tags });
    const path = 'savedRegions/' + r.i + '/';
    const num = (label, key, val) => [label, h('input', { type: 'number', value: val, onchange: e => D.set(path + key, +e.target.value, 'Set ' + label.toLowerCase() + ' of ' + r.name.trim(), { quiet: false }) })];
    this.panelHead(el, this.iconBadge('flag'), r.name.trim(), r.lord === w.meta.player ? 'Your region' : r.lord >= 0 ? 'Held by ' + D.lordName(r.lord) : 'Unclaimed');
    el.append(this.sec(null, UI.kv([
      ['Name', h('input', { type: 'text', value: r.name.trim(), onchange: e => D.op({ type: 'renameRegion', i: r.i, name: e.target.value }) })],
      num('Approval', 'Approval', r.approval), num('Public order', 'publicOrder', r.order), num('Regional wealth', 'regionalWealth', r.wealth),
      r.settled ? num('Development points', 'devPoints', r.devPoints) : null,
      r.settled ? ['Families', String(r.families)] : null
    ])));

    const retinues = (w.retinue || []).filter(t => t.region === r.i);
    if (retinues.length) el.append(this.sec('Retinue',
      h('div', { class: 'row' }, h('span', { class: 'grow' }, retinues.reduce((a, t) => a + t.units.length, 0) + ' retainers'), h('button', { class: 'small', onclick: () => Views.retinueDialog(r.i) }, icon('users', 14), 'Edit roster…'))));

    el.append(this.sec('Strengths',
      h('div', { class: 'tags' }, ...r.tags.map(t => {
        const rich = t.startsWith('strength_'), kind = t.slice(9);
        return h('span', { class: 'tag' + (rich ? ' gold' : '') }, rich && RES[kind] ? resBadge(kind, false, 16) : null, rich ? (RES[kind] ? RES[kind].label : kind) : t,
          h('button', { class: 'tag-x', 'aria-label': 'Remove', onclick: () => setTags(r.tags.filter(x => x !== t)) }, icon('close', 11)));
      }), r.tags.length ? null : h('span', { class: 'dim' }, 'none')),
      h('select', { onchange: e => { if (e.target.value) setTags([...r.tags, e.target.value]); } },
        h('option', { value: '' }, 'Add a strength…'),
        ...strengths.filter(s => !r.tags.includes('strength_' + s)).map(s => h('option', { value: 'strength_' + s }, RES[s] ? RES[s].label : s)),
        ...(r.tags.includes('ownedByBaron') ? [] : [h('option', { value: 'ownedByBaron' }, 'ownedByBaron (flag)')])),
      h('div', { class: 'help' }, 'These are the labels the game shows for the region. Making a resource rich adds its strength for you.')));

    el.append(this.sec('Soil of this region',
      h('div', { class: 'row tight wrap' },
        h('button', { class: 'small', onclick: () => D.op({ type: 'soil', mode: 'rich', region: r.i }, { grid: true }) }, 'Make fertile'),
        h('button', { class: 'small', onclick: () => D.op({ type: 'soil', mode: 'poor', region: r.i }, { grid: true }) }, 'Make poor'),
        h('button', { class: 'small', 'data-tip': 'Pushes each crop’s best patches to top quality and leaves poor land poor', 'data-tip-side': 'top', onclick: () => D.op({ type: 'soil', mode: 'amplify', region: r.i }, { grid: true }) }, 'Sharpen contrast'),
        h('button', { class: 'small', 'data-tip': 'Draws a new layout of fertile and poor land for this region, with a preview', 'data-tip-side': 'top', onclick: () => SoilRoll.open({ region: r.i }) }, icon('dice', 14), 'Re-roll…')),
      h('div', { class: 'help' }, '“Make fertile” applies the lift the game gives its own rich-fertility regions. The change follows region centres, so it may stop a little short of the true border.')));

    const nodes = w.nodes.filter(n => n.region === r.i), camps = w.squads.filter(q => q.type === 'Bandits' && this.regionAt(q.x, q.y) === r.i);
    el.append(this.sec('Resources here', nodes.length ? h('div', { class: 'list' }, ...nodes.map(n => this.nodeRow(n))) : h('div', { class: 'help' }, 'None.')));
    const reserve = this.reserveSec(r.i); if (reserve) el.append(reserve);
    if (camps.length) el.append(this.sec('Bandit camps here', h('div', { class: 'list' }, ...camps.map(q => h('button', { class: 'list-row', onclick: () => this.select({ kind: 'squad', i: q.i }) }, resBadge('Bandits', false, 20), h('span', { class: 'grow' }, 'Bandit camp'), h('span', { class: 'dim' }, q.units + ' fighters'))))));
    el.append(this.sec('Actions', h('div', { class: 'row tight wrap' },
      h('button', { class: 'small', onclick: () => this.focus(r.c[0], r.c[1], 1300) }, icon('target', 14), 'Focus'),
      h('button', { class: 'small', onclick: () => Views.openLedger('savedRegions/' + r.i) }, icon('ledger', 14), 'Ledger'))));
  },

  // ---------- a building ----------
  inspectBuilding(el, b) {
    const w = D.world;
    this.panelHead(el, this.iconBadge('house'), D.buildingName(b.bType), D.lordName(b.owner) + ' · ' + D.regionName(b.region));
    const nameInp = h('input', { type: 'text', value: D.labels.buildings[b.bType] || '', placeholder: 'Name this type', onchange: e => { D.labels.buildings[b.bType] = e.target.value; D.saveLabels(); this.inspect(); } });
    el.append(this.sec(null, UI.kv([
      ['Type number', String(b.bType)], ['Your name for it', nameInp], ['Owner', D.lordName(b.owner)],
      ['Built', b.built ? 'Yes' : 'Under construction'], ['Position', fmt(b.x / 100) + ', ' + fmt(b.y / 100) + ' m']
    ])));
    const retinues = b.owner === w.meta.player ? (w.retinue || []).filter(t => t.region === b.region) : [];
    if (retinues.length) el.append(this.sec('Retinue', h('div', { class: 'row' }, h('span', { class: 'grow' }, 'The lord’s retinue of ' + D.regionName(b.region)), h('button', { class: 'small', onclick: () => Views.retinueDialog(b.region) }, icon('users', 14), 'Edit roster…'))));

    const stock = h('div', { class: 'stock' });
    if (!b.inv.length) stock.append(h('div', { class: 'help' }, 'Nothing stored here.'));
    for (const [t, a] of b.inv) stock.append(
      h('input', { type: 'text', value: D.labels.goods[t] || '', placeholder: 'Good #' + t, 'data-tip': 'Your name for good number ' + t, 'data-tip-side': 'left', onchange: e => { D.labels.goods[t] = e.target.value; D.saveLabels(); } }),
      h('input', { type: 'number', min: 0, value: a, onchange: e => D.op({ type: 'setGood', building: b.i, good: t, amt: +e.target.value }) }),
      h('span', { class: 'dim' }, '#' + t));
    const gSel = h('input', { type: 'number', placeholder: 'Good no.' }), gAmt = h('input', { type: 'number', placeholder: 'Amount' });
    el.append(this.sec('Stock', stock,
      h('div', { class: 'stock add' }, gSel, gAmt, h('button', { class: 'small', onclick: () => { if (gSel.value && gAmt.value) D.op({ type: 'setGood', building: b.i, good: +gSel.value, amt: +gAmt.value }); } }, 'Add')),
      h('div', { class: 'help' }, 'Goods are stored by number. Known so far: ' + Object.entries(D.labels.goods).map(([k, v]) => k + ' ' + v).join(', ') + '.')));
    el.append(this.sec('Actions', h('div', { class: 'row tight wrap' },
      h('button', { class: 'small', onclick: () => this.focus(b.x, b.y, 250) }, icon('target', 14), 'Focus'),
      h('button', { class: 'small', onclick: () => Views.openLedger('savedBuildings/' + b.i) }, icon('ledger', 14), 'Ledger'),
      h('button', { class: 'small danger', onclick: () => this.deleteSelection() }, icon('trash', 14), 'Delete')),
      h('div', { class: 'help' }, 'Drag a building on the map to move it.')));
  },

  // ---------- a bandit camp or a loose herd ----------
  inspectSquad(el, q) {
    const w = D.world, bandits = q.type === 'Bandits', region = q.region != null && q.region >= 0 ? q.region : this.regionAt(q.x, q.y);
    this.panelHead(el, resBadge(bandits ? 'Bandits' : 'SmallGame', false, 28), bandits ? 'Bandit camp' : (q.name || q.type), D.regionName(region));
    const d = this.campDist(q.x, q.y);
    el.append(this.sec(null, this.placeNotes(q.x, q.y, 'Bandits'), UI.kv([
      [bandits ? 'Fighters' : 'Animals', UI.stepper(q.units, { min: 1, max: 200, label: bandits ? 'Number of fighters' : 'Number of animals', onChange: v => D.op({ type: 'setSquadSize', i: q.i, size: v }) })],
      ['From your camp', fmt(m(d)) + ' m' + (bandits && d < 30000 ? ' (close)' : '')],
      ['Position', fmt(q.x / 100) + ', ' + fmt(q.y / 100) + ' m'],
      ['Stance', q.control || '–'],
      bandits ? ['Camp building', q.camp != null && q.camp >= 0 && w.buildings[q.camp] ? h('a', { href: '#', onclick: e => { e.preventDefault(); this.select({ kind: 'building', i: q.camp }); } }, D.buildingName(w.buildings[q.camp].bType)) : h('span', { class: 'dim' }, 'none in the save')] : null
    ])));
    if (bandits) el.append(this.sec(null, h('div', { class: 'help' }, 'Bandits steal from the nearest settlements until the camp is cleared. Clearing one gives loot, so a camp near home is an early fight and an early reward.')));
    el.append(this.sec('Actions', h('div', { class: 'row tight wrap' },
      h('button', { class: 'small', onclick: () => this.focus(q.x, q.y, 500) }, icon('target', 14), 'Focus'),
      h('button', { class: 'small', onclick: () => Views.openLedger('squads/' + q.i) }, icon('ledger', 14), 'Ledger'),
      h('button', { class: 'small danger', 'data-tip': 'Delete', 'data-key': 'Del', onclick: () => this.deleteSelection() }, icon('trash', 14), bandits ? 'Delete camp' : 'Delete herd')),
      h('div', { class: 'help' }, 'Drag the marker to move the camp with its fighters.')));
  },

  // ---------- the player's camp ----------
  inspectCamp(el) {
    const w = D.world, home = w.regions[w.meta.home], cp = w.meta.camp;
    this.panelHead(el, h('span', { class: 'badge', style: { background: '#16181b', color: 'var(--accent)', width: '28px', height: '28px', boxShadow: 'inset 0 0 0 1.5px var(--accent)' } }, icon('camp', 17)), 'Your camp', home ? home.name.trim() : '');
    const bandits = w.squads.filter(q => q.type === 'Bandits').map(q => [this.campDist(q.x, q.y), q]).sort((a, b) => a[0] - b[0]);
    el.append(this.sec(null, UI.kv([
      ['Position', fmt(cp[0] / 100) + ', ' + fmt(cp[1] / 100) + ' m'], ['Soil here', this.soilRow(cp[0], cp[1])],
      ['Nearest bandits', bandits.length ? fmt(m(bandits[0][0])) + ' m' : 'none on the map']
    ]), h('div', { class: 'help' }, 'This is the middle of your starting tents, or of your buildings once the camp is gone. Distances are measured from here.')));
    if (home) {
      const near = w.nodes.map(n => [dist(n.x, n.y, cp[0], cp[1]), n]).sort((a, b) => a[0] - b[0]).slice(0, 8);
      el.append(this.sec('Closest resources', h('div', { class: 'list' }, ...near.map(([d, n]) => this.nodeRow(n, fmt(m(d)) + ' m')))));
      el.append(this.sec('Actions', h('div', { class: 'stack' },
        h('button', { onclick: () => Views.composeDialog() }, icon('foundry'), 'Compose home region…'),
        h('button', { onclick: () => this.select({ kind: 'region', i: home.i }) }, icon('flag'), 'Open ' + home.name.trim()),
        (w.retinue || []).length ? h('button', { onclick: () => Views.retinueDialog() }, icon('users'), 'Edit the retinue…') : null)));
    }
  },

  // ---------- field check ----------
  inspectField(el) {
    this.panelHead(el, this.iconBadge('field'), 'Field check', 'What would grow here');
    const f = this.field, g = D.grid;
    if (!f) { el.append(this.sec(null, UI.empty('field', 'Drag a rectangle on the map', 'Domesday reads the soil under it and suggests what to sow.'))); return; }
    if (!g) { el.append(this.sec(null, UI.note('This save has no fertility grid.', 'warn'))); return; }
    const xa = Math.min(f.x0, f.x1), xb = Math.max(f.x0, f.x1), ya = Math.min(f.y0, f.y1), yb = Math.max(f.y0, f.y1);
    const c0 = Math.max(0, Math.floor((xa + HALF) / CELL)), c1 = Math.min(GN - 1, Math.floor((xb + HALF) / CELL)), r0 = Math.max(0, Math.floor((ya + HALF) / CELL)), r1 = Math.min(GN - 1, Math.floor((yb + HALF) / CELL));
    const sum = [0, 0, 0], lo = [255, 255, 255]; let n = 0;
    for (let y = r0; y <= r1; y++) for (let x = c0; x <= c1; x++) { const i = (y * GN + x) * 4; for (let c = 0; c < 3; c++) { sum[c] += g[i + c]; if (g[i + c] < lo[c]) lo[c] = g[i + c]; } n++; }
    if (!n) { el.append(this.sec(null, h('div', { class: 'help' }, 'That rectangle is off the map.'))); return; }
    const avg = sum.map(s => s / n), ha = (xb - xa) * (yb - ya) / 1e8, order = [0, 1, 2].sort((a, b) => avg[b] - avg[a]);
    const good = order.filter(c => avg[c] >= 128), ok = order.filter(c => avg[c] >= 77 && avg[c] < 128); let advice;
    if (good.length >= 2) advice = 'Fine rotation land: ' + good.map(c => D.cropName(c)).join(', then ') + ', then a fallow year.';
    else if (good.length === 1) advice = 'A one-crop field: sow ' + D.cropName(good[0]) + (ok.length ? ', with ' + D.cropName(ok[0]) + ' as a weaker second' : '') + ', and rest it every third year.';
    else if (ok.length) advice = 'Middling: ' + D.cropName(ok[0]) + ' will grow but yields will be modest. Better land may be close by.';
    else advice = 'Poor soil for every crop. Good for houses, pasture or workshops, not ploughing.';
    el.append(this.sec(null, UI.note(advice),
      UI.kv([['Size', m(xb - xa) + ' × ' + m(yb - ya) + ' m (' + fmt(ha, 2) + ' ha)'],
      ...[2, 1, 0].map(c => [D.cropName(c), h('div', null, h('div', { class: 'bar' }, h('i', { style: { width: pct(avg[c]) + '%', background: `rgb(${CROP_COL[c]})` } })), h('div', { class: 'dim' }, pct(avg[c]) + '% average, ' + pct(lo[c]) + '% at worst'))])]),
      h('div', { class: 'help' }, 'Percentages are the save’s stored fertility as a share of the maximum. Which layer is which crop can be renamed under “Names for numbers”.'),
      h('div', { class: 'row tight' }, h('button', { class: 'small', onclick: () => { this.field = null; this.inspect(); this.draw(); } }, 'Clear'))));
  }
});
