// Domesday - the Annals page: the town over time, read from the warehouse the game mod writes
// (PLATFORM.md phase 2), and the year of history every save keeps (/api/history). One small chart per measure,
// a group of charts sharing one hover; the events the mod heard; the timelines; the trading post; workshops' output.
// Read only.
const Annals = (() => {
  const A = { tab: 'live', tl: null, slot: null, region: null, allGoods: false, showCalendar: false, join: true, who: '', whoFilter: 'all', open: {}, bKind: 'work', bOpen: {} };
  const CAL_EVENTS = { 'day.begin': 1, 'month.begin': 1, 'season.begin': 1 };
  const pct = v => v == null ? '–' : Math.round(v * 100) + '%';
  const int = v => v == null ? '–' : Math.round(v).toLocaleString('en');
  const sum = (r, k) => (r.regions || []).reduce((s, g) => s + (+g[k] || 0), 0);
  const w = (r, k) => r.weather ? +r.weather[k] || 0 : null;

  // what is charted: [title, value of a day, format, what it means]
  const TOWN = [
    ['People', r => r.people, int, 'villagers in your regions'],
    ['Families', r => sum(r, 'families'), int, 'households in your regions'],
    ['Silver', r => r.silver, int, 'the treasury'],
    ['Influence', r => r.influence, int, ''],
    ['Regional wealth', r => sum(r, 'wealth'), int, 'summed over your regions'],
    ['Firewood', r => sum(r, 'firewood'), int, 'in your regions’ stores'],
    ['Buildings finished', r => r.built, int, ''],
    ['Building sites', r => r.sites, int, 'not yet built']
  ];
  const WEATHER = [
    ['Rain', r => w(r, 'rain'), pct, ''],
    ['Snow falling', r => w(r, 'snow'), pct, ''],
    ['Snow lying', r => w(r, 'lyingSnow'), pct, ''],
    ['Cloud', r => w(r, 'cloud'), pct, ''],
    ['Wind', r => w(r, 'wind'), pct, '']
  ];

  // the names the mod's weather module learned for the game's building numbers (your own labels win)
  const KNOWN = { 3: 'House', 8: 'House', 60: 'House', 484: 'House', 4: 'Logging camp', 5: 'Field', 6: 'Trading post', 14: 'Hunting camp', 18: 'Sawpit', 21: 'Well', 114: 'Well',
    25: 'Smithy', 26: 'Communal oven', 28: 'Tannery', 31: 'Sheep farm', 32: 'Charcoal kilns', 33: 'Weaver’s', 35: 'Quarry', 36: 'Forager’s hut', 37: 'Tavern',
    42: 'Stone gatherers’ camp', 43: 'Bloomery', 51: 'Apiary', 59: 'Fisherman’s hut', 61: 'Malt house', 68: 'Granary', 69: 'Farmhouse', 72: 'Storehouse',
    74: 'Livestock market', 76: 'Willow plantation', 79: 'Livestock trader', 80: 'Granary', 86: 'Forester’s lodge', 89: 'Woodcutter’s lodge', 91: 'Food stall',
    92: 'Firewood stall', 93: 'Goods stall', 97: 'Stable', 98: 'Manor', 99: 'Large storehouse', 108: 'Clay furnace', 116: 'Tavern', 117: 'Stonemason’s camp',
    118: 'Lime kiln', 119: 'Construction yard', 121: 'Dunghill', 122: 'Stone-lined pit', 473: 'Dyer’s', 485: 'Honey hunter’s hut' };
  // a label still marked "(?)" is a guess: the game's own name (from its header dump) beats it
  const sure = s => s && !/\(\?\)\s*$/.test(s) ? s : null, GN = (kind, k) => window.GAME_NAMES && GAME_NAMES[kind][k];
  const bName = k => sure(D.labels.buildings[k]) || GN('buildings', k) || KNOWN[k] || D.buildingName(k);
  const dateOf = r => r && r.dayOfYear != null ? D.dateText(r.dayOfYear, r.year) : r ? 'game day ' + r.day : '';
  const shortDate = r => { if (!r || r.dayOfYear == null) return r ? 'day ' + r.day : ''; const d = D.dayToDate(r.dayOfYear); return d.dom + ' ' + MONTHS[d.month][0].slice(0, 3) + ' y' + r.year; };

  // The days as the player kept them: a load of an older save rewinds the calendar, and the days
  // played after that point and then abandoned are dropped. Each rewind is remembered as a mark.
  function canon(rows) {
    const out = [], marks = [];
    for (const r of rows) {
      let back = false;
      while (out.length && out[out.length - 1].day >= r.day) { out.pop(); back = true; }
      if (back || (out.length && out[out.length - 1].timeline !== r.timeline)) marks.push({ i: out.length, why: back ? 'a save was loaded' : 'branch ' + r.timeline + ' begins', tl: r.timeline });
      out.push(r);
    }
    return { days: out, marks: marks.filter(m => m.i > 0) };
  }

  // ---------- one small chart ----------
  const W = 360, H = 112, L = 40, R = 8, T = 8, B = 20;
  // a scale a little wider than the data; counts get whole-number ends, and a flat line sits mid-chart
  function nice(lo, hi, whole) {
    if (lo === hi) { const p = whole ? Math.max(1, Math.ceil(Math.abs(lo) * 0.05)) : Math.abs(lo) * 0.05 || 1; return [lo - p, hi + p]; }
    const span = hi - lo; let step = Math.pow(10, Math.floor(Math.log10(span))) / 2; if (whole) step = Math.max(1, step);
    return [Math.floor(lo / step) * step, Math.ceil(hi / step) * step];
  }
  function chart(spec, days, marks, pctScale, grp) {
    const [title, get, fmt, about] = spec;
    const vals = days.map(get), have = vals.filter(v => v != null && isFinite(v));
    const svgNS = 'http://www.w3.org/2000/svg', S = (tag, a) => { const e = document.createElementNS(svgNS, tag); for (const k in a) e.setAttribute(k, a[k]); return e; };
    const valueEl = h('span', { class: 'an-val' }), whenEl = h('span', { class: 'an-when' });
    const card = h('div', { class: 'card an-chart' },
      h('div', { class: 'an-head' }, h('span', { class: 'an-title', title: about || null }, title), h('span', { class: 'an-read' }, valueEl, whenEl)));
    const svg = S('svg', { viewBox: `0 0 ${W} ${H}`, class: 'an-svg', role: 'img', 'aria-label': title + ' over ' + days.length + ' days' });
    card.append(svg);
    if (!have.length) { valueEl.textContent = '–'; return { card, show() {} }; }
    const whole = have.every(v => Number.isInteger(v));
    let [lo, hi] = pctScale ? [0, 1] : nice(Math.min(...have), Math.max(...have), whole);
    if (!pctScale && Math.min(...have) >= 0 && lo < 0) lo = 0;
    const n = days.length, x = i => n === 1 ? L + (W - L - R) / 2 : L + (W - L - R) * i / (n - 1), y = v => T + (H - T - B) * (1 - (v - lo) / (hi - lo));
    // grid: three quiet lines with their values
    const mid = (lo + hi) / 2, ticks = whole && !Number.isInteger(mid) ? [lo, hi] : [lo, mid, hi];
    for (const g of ticks) {
      svg.append(S('line', { x1: L, x2: W - R, y1: y(g), y2: y(g), class: 'an-grid' }));
      const t = S('text', { x: L - 6, y: y(g) + 3.5, class: 'an-tick', 'text-anchor': 'end' }); t.textContent = pctScale ? Math.round(g * 100) + '%' : Math.abs(hi - lo) < 10 ? +g.toFixed(1) : int(g); svg.append(t);
    }
    for (const [i, anchor] of [[0, 'start'], [n - 1, 'end']]) { if (n === 1 && i) break; const t = S('text', { x: n === 1 ? x(0) : x(i), y: H - 5, class: 'an-tick', 'text-anchor': n === 1 ? 'middle' : anchor }); t.textContent = shortDate(days[i]); svg.append(t); }
    for (const m of marks) { const l = S('line', { x1: x(m.i - 0.5), x2: x(m.i - 0.5), y1: T, y2: H - B, class: 'an-mark' }); const tt = S('title', {}); tt.textContent = m.why + ' (' + shortDate(days[m.i]) + ')'; l.append(tt); svg.append(l); }
    // the line, broken where a day has no value
    let d = '', pen = false;
    vals.forEach((v, i) => { if (v == null || !isFinite(v)) { pen = false; return; } d += (pen ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(v).toFixed(1); pen = true; });
    svg.append(S('path', { d, class: 'an-line' }));
    if (n === 1) svg.append(S('circle', { cx: x(0), cy: y(vals[0]), r: 4, class: 'an-dot' }));
    const cross = S('line', { y1: T, y2: H - B, class: 'an-cross', visibility: 'hidden' }), dot = S('circle', { r: 4, class: 'an-dot', visibility: 'hidden' });
    svg.append(cross, dot);
    const hit = S('rect', { x: L, y: 0, width: W - L - R, height: H, fill: 'transparent' });
    hit.addEventListener('mousemove', e => { const b = svg.getBoundingClientRect(), px = (e.clientX - b.left) * W / b.width; setHover(grp, n === 1 ? 0 : Math.max(0, Math.min(n - 1, Math.round((px - L) / (W - L - R) * (n - 1))))); });
    hit.addEventListener('mouseleave', () => setHover(grp, null));
    svg.append(hit);
    function show(i) {
      const k = i == null ? n - 1 : i, v = vals[k];
      valueEl.textContent = fmt(v);
      whenEl.textContent = i == null ? 'latest' : shortDate(days[k]);
      if (i == null || v == null) { cross.setAttribute('visibility', 'hidden'); dot.setAttribute('visibility', 'hidden'); return; }
      cross.setAttribute('x1', x(k)); cross.setAttribute('x2', x(k)); cross.setAttribute('visibility', 'visible');
      dot.setAttribute('cx', x(k)); dot.setAttribute('cy', y(v)); dot.setAttribute('visibility', 'visible');
    }
    show(null);
    return { card, show };
  }
  // charts in one group share their days and one hover; line shows the hovered day's date
  const group = days => ({ days, charts: [], hover: null, line: null });
  function setHover(grp, i) {
    if (grp.hover === i) return; grp.hover = i;
    for (const c of grp.charts) c.show(i);
    if (grp.line) grp.line.textContent = i == null ? '' : dateOf(grp.days[i]);
  }
  const grid = (specs, grp, marks, pctScale) => h('div', { class: 'an-grid-wrap' }, specs.map(s => { const c = chart(s, grp.days, marks || [], pctScale, grp); grp.charts.push(c); return c.card; }));

  // ---------- events ----------
  function eventText(e) {
    const d = e.data || {};
    switch (e.event) {
      case 'game.saved': return ['Saved', (d.name || d.slot || '') + (d.people != null ? ' · ' + d.people + ' people' : '')];
      case 'game.loaded': return ['Loaded', (d.slot || '') + (d.how === 'exact' ? ' (carried on from where it was saved)' : d.how ? ' (' + d.how + ')' : '')];
      case 'weather.calamity': return [d.title || 'Calamity', [d.what, d.dead ? d.dead + ' dead' : null, d.burned ? d.burned + ' burned' : null, d.lost ? d.lost + ' lost' : null].filter(Boolean).join(' · ')];
      case 'weather.over': return ['Weather passed', [d.kind, d.dead ? d.dead + ' dead' : null, d.lost ? d.lost + ' lost' : null].filter(Boolean).join(' · ')];
      case 'day.jump': return ['Calendar jumped', 'from game day ' + d.from + ' to ' + d.to];
      case 'month.begin': return ['A new month', MONTHS[(d.month || 1) - 1] ? MONTHS[(d.month || 1) - 1][0] : ''];
      case 'season.begin': return ['A new season', ['Winter', 'Spring', 'Summer', 'Autumn'][d.season] || ''];
      // the villager journal's changes (mod_villager), one event per change
      case 'person.arrived': return ['Arrived', d.name + (roleName(d.role) ? ' (' + roleName(d.role) + ')' : '') + ', ' + (d.how || 'came') + ' · family ' + d.fam];
      case 'person.died': return ['Died', d.name + (roleName(d.role) ? ' (' + roleName(d.role) + ')' : '') + ' · family ' + d.fam];
      case 'person.left': return ['Left the household', d.name + (roleName(d.role) ? ' (' + roleName(d.role) + ')' : '') + ' · family ' + d.fam + ' (moved, married out or left: the game does not say)'];
      case 'person.rank': return ['New rank', d.name + ' became ' + (/^[aeiou]/.test(d.rank || '') ? 'an ' : 'a ') + d.rank + ' ' + String(d.trade || '').toLowerCase() + ' · family ' + d.fam];
      case 'family.work': return ['Work', 'Family ' + d.fam + ': ' + String(d.text || '').replace(/^The family /, '').replace(/^was /, '')];
      case 'family.home': return ['Home', 'Family ' + d.fam + ': ' + String(d.text || '').replace(/^Moved/, 'moved').replace(/^Lost/, 'lost')];
      case 'family.wants': return ['Household', 'Family ' + d.fam + ': ' + String(d.text || '').replace(/^Went/, 'went').replace(/^Food/, 'food').replace(/^Sickness/, 'sickness').replace(/^The sickness/, 'the sickness').replace(/^Someone/, 'someone')];
      // the warehouse's daily look at your buildings
      case 'building.begun': return ['Building begun', bName(d.type)];
      case 'building.finished': return ['Building finished', bName(d.type)];
      case 'building.upgraded': return ['Building upgraded', bName(d.from) + ' → ' + bName(d.type)];
      case 'building.gone': return ['Building gone', bName(d.type) + ' (pulled down, burned or replaced)'];
      case 'building.abandoned': return ['Building site cleared', bName(d.type) + ', before it was finished'];
      // the watchers (domesday_watch.lua)
      case 'battle.begun': return ['Battle', (d.squads || 1) + ' of your squads engaged'];
      case 'battle.death': return [d.side === 'mine' ? 'Fell in battle' : 'Enemy killed', (d.name || 'someone') + (d.side === 'mine' ? ', one of yours' : '')];
      case 'battle.losses': return [d.side === 'mine' ? 'Losses' : 'Enemy losses', d.count + ' more fell (no name caught)'];
      case 'battle.ended': return ['Battle over', (d.mine || 0) + ' of yours and ' + (d.enemy || 0) + ' of theirs fell · ' + (d.named || 0) + ' by name · ' + Math.round((d.seconds || 0) / 60) + ' min'];
      case 'market.day': { const r = d.reach || {}; return ['Market', Object.entries(r).map(([k, v]) => k + ': ' + v.families + ' families, ' + v.averageM + ' m on average').join(' · ') || ((d.stalls || []).length + ' stalls')]; }
      case 'census.day': return ['Who did what', (d.tasks || []).slice(0, 4).map(t => t.name + ' ' + t.share + '%').join(', ') + ' · going to the market: ' + (d.market || 0)];
      default: return [e.event, Object.entries(d).map(([k, v]) => k + ' ' + (typeof v === 'object' ? JSON.stringify(v) : v)).join(' · ')];
    }
  }
  const roleName = r => r == null ? '' : ((window.GAME_NAMES && GAME_NAMES.roles[r]) || '').toLowerCase();
  // the kinds of event, for the filter above the list
  const EV_KINDS = [['all', 'All'], ['person', 'People'], ['family', 'Families'], ['building', 'Buildings'], ['battle', 'Battles'], ['market', 'Market'], ['weather', 'Weather'], ['game', 'Saves and loads']];
  const evKind = e => String(e.event).split('.')[0];
  function eventsTable(events, days) {
    const byDay = {}; for (const r of days) byDay[r.day] = r;
    const list = events.filter(e => (A.showCalendar || !CAL_EVENTS[e.event]) && (!A.evKind || A.evKind === 'all' || evKind(e) === A.evKind)).slice().reverse();
    if (!list.length) return UI.empty('chronicle', 'Nothing yet', 'Nothing of this kind on this timeline so far.');
    return UI.table(['When', 'What', 'Details', 'Timeline'], list.map(e => { const [what, more] = eventText(e); return h('tr', null, h('td', { class: 'nowrap' }, byDay[e.day] ? dateOf(byDay[e.day]) : 'game day ' + e.day), h('td', null, what), h('td', { class: 'dim' }, more), h('td', { class: 'mono dim' }, e.timeline)); }), 'compact');
  }

  // ---------- buildings ----------
  function buildingsTable(days) {
    const first = days[0].buildings || {}, last = days[days.length - 1].buildings || {};
    const kinds = [...new Set([...Object.keys(first), ...Object.keys(last)])].map(k => ({ k, a: first[k] || 0, b: last[k] || 0 })).sort((p, q) => q.b - p.b || q.a - p.a);
    return UI.table(['Kind of building', shortDate(days[0]), shortDate(days[days.length - 1]), 'Change'], kinds.map(r => h('tr', null,
      h('td', null, bName(r.k)), h('td', { class: 'right' }, r.a), h('td', { class: 'right' }, r.b),
      h('td', { class: 'right ' + (r.b < r.a ? 'bad' : '') }, r.b === r.a ? h('span', { class: 'dim' }, '–') : (r.b > r.a ? '+' : '') + (r.b - r.a)))), 'compact an-narrow');
  }

  // ---------- timelines ----------
  function timelines(ix, onPick) {
    const tls = ix.timelines || {}, saves = ix.saves || {}, kids = {};
    for (const [id, t] of Object.entries(tls)) (kids[t.parent || ''] = kids[t.parent || ''] || []).push(id);
    const savesOf = id => Object.entries(saves).filter(([, s]) => s.timeline === id).map(([slot]) => slot);
    const rows = [], walk = (id, depth) => {
      const t = tls[id], sv = savesOf(id);
      rows.push(h('tr', { class: 'clickable' + (id === A.tl ? ' an-on' : ''), onclick: () => onPick(id) },
        h('td', { class: 'mono' }, h('span', { style: 'padding-left:' + depth * 18 + 'px' }, depth ? '└ ' : '', id)),
        h('td', null, t.why || ''), h('td', { class: 'dim' }, t.level || ''), h('td', { class: 'dim nowrap' }, t.created || ''),
        h('td', { class: 'right' }, t.lastSeq != null ? t.lastSeq : ''),
        h('td', null, sv.length ? sv.join(', ') : h('span', { class: 'dim' }, '–'), id === ix.current ? h('span', { class: 'chip accent', style: 'margin-left:8px' }, 'the game is here') : null)));
      for (const k of (kids[id] || []).sort()) walk(k, depth + 1);
    };
    for (const root of (kids[''] || []).sort()) walk(root, 0);
    return UI.table(['Timeline', 'How it began', 'Map', 'Begun', 'Records', 'Saves on it'], rows, 'compact');
  }

  // ---------- the page: two tabs ----------
  async function mount(host) {
    const page = UI.page('Annals', 'The town over time: what the mod recorded while you played, and the year of history every save keeps. Read only.');
    host.append(page);
    const tabs = h('div', { class: 'seg tabs an-tabs' },
      [['live', 'Recorded live'], ['save', 'From a save'], ['people', 'People'], ['buildings', 'Buildings']].map(([k, t]) => h('button', { class: A.tab === k ? 'on' : '', onclick: () => { if (A.tab !== k) { A.tab = k; D.go('annals'); } } }, t)));
    page.body.append(tabs);
    if (A.tab === 'save') return fromSave(page); if (A.tab === 'people') return people(page); if (A.tab === 'buildings') return buildings(page); return live(page);
  }
  const fail = (page, e) => { const s = page.body.querySelector('.loading'); if (s) s.remove(); page.body.append(UI.note(D.friendly(e), 'bad')); };

  // ---------- tab 1: the mod's live records ----------
  async function live(page) {
    page.body.append(UI.spinner('Reading the mod’s records…'));
    let ix;
    try { const r = await D.api.get('/api/warehouse/timelines'); if (!r.ok) { page.body.lastChild.remove(); page.body.append(UI.empty('annals', 'No records yet', r.why || 'The mod has not written its records yet.')); return; } ix = r.index; }
    catch (e) { fail(page, e); return; }
    if (!A.tl || !(ix.timelines || {})[A.tl]) A.tl = ix.current;
    let days, events;
    try { [days, events] = await Promise.all([D.api.get('/api/warehouse/days?timeline=' + A.tl), D.api.get('/api/warehouse/events?timeline=' + A.tl)]); }
    catch (e) { fail(page, e); return; }
    if (D.view !== 'annals' || A.tab !== 'live') return;
    page.body.lastChild.remove();
    const pick = id => { A.tl = id; D.go('annals'); };
    page.body.querySelector('.page-head').append(h('div', { class: 'row' },
      h('label', { class: 'dim small' }, 'Timeline'),
      h('select', { 'aria-label': 'Timeline', onchange: e => pick(e.target.value) }, Object.keys(ix.timelines || {}).sort((a, b) => +a.slice(1) - +b.slice(1)).map(id => h('option', { value: id, selected: id === A.tl }, id + (id === ix.current ? ' (the game is here)' : '')))),
      h('button', { 'data-tip': 'Every recorded day of ' + A.tl + ' as a spreadsheet (CSV)', onclick: () => { location.href = '/api/warehouse/days.csv?timeline=' + A.tl; } }, icon('save', 16), 'CSV')));
    const { days: canonDays, marks } = canon(days.rows || []);
    if (!canonDays.length) { page.body.append(UI.empty('annals', 'No days recorded on ' + A.tl, 'The mod records the town once a game day while the game runs.')); return; }
    const grp = group(canonDays), a = canonDays[0], z = canonDays[canonDays.length - 1];
    page.body.append(h('p', { class: 'an-sum' },
      canonDays.length + ' days, ' + dateOf(a) + ' to ' + dateOf(z) + ' on ' + (ix.timelines[A.tl].level || 'this map') + '. ',
      marks.length ? h('span', { class: 'dim' }, 'The dashed lines are loads of an older save; the abandoned days after them are left out. ') : null,
      grp.line = h('b', { class: 'an-day' })));
    page.body.append(UI.section('The town', grid(TOWN, grp, marks, false)));
    page.body.append(UI.section('Weather', grid(WEATHER, grp, marks, true)));
    page.body.append(UI.section('Buildings', buildingsTable(canonDays)));
    const evHost = h('div');
    const drawEvents = () => { evHost.innerHTML = ''; evHost.append(eventsTable(events.rows || [], canonDays)); };
    page.body.append(UI.section('Events',
      h('div', { class: 'row wrap', style: 'margin-bottom:10px' },
        h('div', { class: 'seg' }, EV_KINDS.map(([k, t]) => h('button', { class: (A.evKind || 'all') === k ? 'on' : '', onclick: e => { A.evKind = k; e.target.parentNode.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === e.target)); drawEvents(); } }, t))),
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: A.showCalendar, onchange: e => { A.showCalendar = e.target.checked; drawEvents(); } }), h('span', null, 'Show the turn of each month and season'))),
      evHost));
    drawEvents();
    page.body.append(UI.section('Timelines', h('p', { class: 'help', style: 'margin:0 0 10px' }, 'Loading a save made earlier than the latest records starts a new timeline that branches off at that save. Click one to read it.'), timelines(ix, pick)));
    page.body.append(UI.section('Every day',
      h('details', null, h('summary', { class: 'dim' }, 'Show the days as a table'),
        UI.table(['Date', 'People', 'Families', 'Silver', 'Influence', 'Wealth', 'Firewood', 'Built', 'Sites', 'Timeline'], canonDays.slice().reverse().map(r => h('tr', null,
          h('td', { class: 'nowrap' }, dateOf(r)), ...[r.people, sum(r, 'families'), r.silver, r.influence, sum(r, 'wealth'), sum(r, 'firewood'), r.built, r.sites].map(v => h('td', { class: 'right' }, int(v))), h('td', { class: 'mono dim' }, r.timeline))), 'compact')),
      h('p', { class: 'help' }, 'The records are in ', h('span', { class: 'mono' }, 'Mods\\DomesdayBridge\\data\\warehouse'), ' in the game’s folder. The CSV holds every day of this timeline, abandoned days included, with a column per kind of building.')));
  }

  // ---------- tab 2: the history a save keeps ----------
  const gName = k => sure(D.labels.goods && D.labels.goods[k]) || GN('goods', k) || (D.labels.goods && D.labels.goods[k]) || 'Good ' + k;
  // a game day (days since the game began) as a row the charts can date; k comes from the save
  const rowOf = (dt, k) => { const d = dt - k, year = Math.floor((d - 1) / 365); return { day: dt, year, dayOfYear: d - year * 365 }; };
  const sumMaps = (into, m) => { for (const key in m) into[key] = (into[key] || 0) + m[key]; return into; };

  async function fromSave(page) {
    page.body.append(UI.spinner('Finding your saves…'));
    let saves;
    try { saves = (await D.api.get('/api/history/saves')).saves || []; } catch (e) { fail(page, e); return; }
    if (!saves.length) { page.body.lastChild.remove(); page.body.append(UI.empty('library', 'No saves found', 'Save a game in Manor Lords first.')); return; }
    if (!A.slot || !saves.some(s => s.slot === A.slot)) A.slot = saves[0].slot;
    page.body.querySelector('.page-head').append(h('div', { class: 'row' },
      h('label', { class: 'dim small' }, 'Save'),
      h('select', { 'aria-label': 'Save', onchange: e => { A.slot = e.target.value; A.region = null; D.go('annals'); } },
        saves.map(s => h('option', { value: s.slot, selected: s.slot === A.slot }, (s.name || s.slot) + ' · ' + (s.level || '') + (s.savedOn ? ' · ' + s.savedOn : ''))))));
    page.body.lastChild.remove(); page.body.append(UI.spinner(A.join ? 'Reading the save and the older saves of the same map (the first time takes a few seconds each)…' : 'Reading the save…'));
    let H;
    try { H = await D.api.get('/api/history?slot=' + encodeURIComponent(A.slot) + (A.join ? '&join=1' : '')); } catch (e) { fail(page, e); return; }
    if (D.view !== 'annals' || A.tab !== 'save') return;
    page.body.lastChild.remove();
    const mine = H.regions.filter(r => r.mine), myIdx = new Set(mine.map(r => r.i));
    const logs = H.logs.filter(l => l.days && l.days.length);
    if (A.region == null || !(A.region === 'mine' || logs.some(l => l.region === A.region))) A.region = mine.length ? 'mine' : (logs[0] && logs[0].region);
    const chosen = A.region === 'mine' ? logs.filter(l => l.mine) : logs.filter(l => l.region === A.region);
    const placeName = A.region === 'mine' ? (mine.length === 1 ? mine[0].name : 'your ' + mine.length + ' regions') : A.region;

    page.body.append(h('p', { class: 'an-sum' },
      (H.name || H.slot) + ', saved on ' + D.dateText(H.day, H.year) + ' (game day ' + H.daysTotal + ') on ' + (H.level || 'this map') + '. ',
      h('span', { class: 'dim' }, 'Every save keeps the last 365 days of each region’s stores, every trade on the map, and each workshop’s output by day. '),
      h('label', { class: 'check', style: 'display:inline-flex;margin:0 10px 0 4px' }, h('input', { type: 'checkbox', checked: A.join, onchange: e => { A.join = e.target.checked; D.go('annals'); } }), h('span', null, 'Join older saves of this game')),
      h('span', { class: 'row tight', style: 'display:inline-flex;margin-left:4px' }, h('label', { class: 'dim small' }, 'Region'),
        h('select', { 'aria-label': 'Region', onchange: e => { A.region = e.target.value; D.go('annals'); } },
          mine.length ? h('option', { value: 'mine', selected: A.region === 'mine' }, 'Yours' + (mine.length > 1 ? ' (' + mine.length + ' together)' : ' (' + mine[0].name + ')')) : null,
          logs.map(l => h('option', { value: l.region, selected: A.region === l.region }, l.region + (l.mine ? ' (yours)' : '')))))));

    page.body.append(sourcesNote(H));
    // one row a day: the chosen regions' logs added together; a day no save holds is a gap in the lines
    const byDay = new Map();
    for (const l of chosen) for (const e of l.days) {
      let r = byDay.get(e.t);
      if (!r) byDay.set(e.t, r = Object.assign(rowOf(e.t, H.k), { stock: {}, made: {}, used: {}, src: e.src }));
      sumMaps(r.stock, e.stock); sumMaps(r.made, e.made); sumMaps(r.used, e.used);
    }
    const have = [...byDay.keys()].sort((a, b) => a - b), days = [], marks = [];
    let lastSrc = null;
    if (have.length) for (let d = have[0]; d <= have[have.length - 1]; d++) {
      const r = byDay.get(d) || Object.assign(rowOf(d, H.k), { stock: null, made: {}, used: {}, src: null });
      if (r.src != null) {
        if (lastSrc != null && r.src !== lastSrc) { const s = H.sources[r.src]; marks.push({ i: days.length, why: 'from here on, ' + (s ? s.name || s.slot : 'the save') }); }
        lastSrc = r.src;
      }
      days.push(r);
    }
    if (days.length) {
      const grp = group(days), totals = {}, made = {}, used = {}, last30 = { made: {}, used: {} };
      for (const r of days) { if (!r.stock) continue; for (const g in r.stock) totals[g] = Math.max(totals[g] || 0, r.stock[g]); sumMaps(made, r.made); sumMaps(used, r.used); }
      for (const r of days.slice(-30)) { sumMaps(last30.made, r.made); sumMaps(last30.used, r.used); }
      const goods = Object.keys(totals).filter(g => totals[g] > 0).sort((a, b) => totals[b] - totals[a]);
      const shown = A.allGoods ? goods : goods.slice(0, 12);
      const specs = shown.map(g => [gName(g), r => r.stock ? r.stock[g] || 0 : null, int, 'end-of-day stock in ' + placeName]);
      page.body.append(UI.section(days.length > 366 ? 'Stores, day by day' : 'Stores over the year',
        h('p', { class: 'help', style: 'margin:0 0 10px' }, 'Stock at the end of each day in ' + placeName + ', ' + dateOf(days[0]) + ' to ' + dateOf(days[days.length - 1]) + '. ', grp.line = h('b', { class: 'an-day' })),
        grid(specs, grp, marks, false),
        goods.length > 12 ? h('button', { style: 'margin-top:10px', onclick: () => { A.allGoods = !A.allGoods; D.go('annals'); } }, A.allGoods ? 'Show the 12 largest stores' : 'Show all ' + goods.length + ' goods') : null));
      const flow = [...new Set([...Object.keys(made), ...Object.keys(used)])].map(g => ({ g, m: made[g] || 0, u: used[g] || 0, m30: last30.made[g] || 0, u30: last30.used[g] || 0 })).sort((a, b) => (b.m + b.u) - (a.m + a.u));
      page.body.append(UI.section('Made and used',
        flow.length ? UI.table(['Good', days.length > 366 ? 'Made, all ' + days.length + ' days' : 'Made in the year', days.length > 366 ? 'Used, all ' + days.length + ' days' : 'Used in the year', 'Balance', 'Made, last 30 days', 'Used, last 30 days'], flow.map(f => h('tr', null,
          h('td', null, gName(f.g)), h('td', { class: 'right' }, int(f.m)), h('td', { class: 'right' }, int(f.u)),
          h('td', { class: 'right ' + (f.m - f.u < 0 ? 'bad' : '') }, (f.m - f.u > 0 ? '+' : '') + int(f.m - f.u)),
          h('td', { class: 'right' }, int(f.m30)), h('td', { class: 'right' }, int(f.u30)))), 'compact an-narrow2') : UI.empty('annals', 'Nothing made or used', 'The log for ' + placeName + ' is empty.')));
    } else page.body.append(UI.empty('annals', 'No daily log for ' + placeName, 'The save holds no production log for this region.'));

    page.body.append(UI.section('Trade', tradeView(H, myIdx)));
    page.body.append(UI.section('Workshops’ output', outputView(H, myIdx)));
    page.body.append(UI.section('When your villagers arrived', arrivalsView(H)));
  }

  // which saves the history was put together from, and which saves of the same map were left out and why
  function sourcesNote(H) {
    if (!H.joined) return h('p', { class: 'help' }, 'This save alone. Tick “Join older saves of this game” to reach further back.');
    const src = H.sources || [], left = H.notJoined || [];
    const range = s => s.firstDay ? dateOf(rowOf(s.firstDay, H.k)) + ' to ' + dateOf(rowOf(s.daysTotal, H.k)) : 'up to ' + dateOf(rowOf(s.daysTotal, H.k));
    return h('div', { class: 'an-sources' },
      src.length > 1
        ? h('p', { class: 'help' }, 'Put together from ' + src.length + ' saves of this game; where they overlap, the newer one is used. ', h('span', null, src.map(s => (s.name || s.slot) + ' (' + range(s) + ')').join(' · ')))
        : h('p', { class: 'help' }, 'No older save of this game was found, so this is the save alone.'),
      left.length ? h('details', null, h('summary', { class: 'dim small' }, left.length + ' other save' + (left.length > 1 ? 's' : '') + ' of this map not joined'),
        UI.table(['Save', 'Why not'], left.map(l => h('tr', null, h('td', null, l.name || l.slot), h('td', { class: 'dim' }, l.why))), 'compact an-narrow2')) : null);
  }

  // The save's trade log covers the whole map: every lord's trading post. Its region numbers are the save's own
  // region order (255 is abroad), so a trade is yours when it leaves or reaches one of your regions.
  function tradeView(H, myIdx) {
    const all = H.trade || [];
    if (!all.length) return UI.empty('annals', 'No trades yet', 'Nobody on this map has traded in this save.');
    const regionName = i => i === 255 ? 'abroad' : ((H.regions || []).find(r => r.i === i) || {}).name || 'region ' + i;
    const yours = all.filter(e => myIdx.has(e.from) || myIdx.has(e.to)), others = all.filter(e => !myIdx.has(e.from) && !myIdx.has(e.to));
    const otherPart = () => {
      if (!others.length) return null;
      const by = new Map();
      for (const e of others) for (const [i, k] of [[e.from, 'got'], [e.to, 'paid']]) { if (i === 255) continue; let r = by.get(i); if (!r) by.set(i, r = { n: 0, got: 0, paid: 0 }); r.n++; r[k] += e.price; }
      return h('div', { style: 'margin-top:16px' }, h('div', { class: 'an-title' }, 'The other lords’ trade on this map'),
        UI.table(['Region', 'Trades', 'Silver from sales', 'Silver paid'], [...by.entries()].sort((a, b) => b[1].got - a[1].got).map(([i, r]) => h('tr', null, h('td', null, regionName(i)), h('td', { class: 'right' }, r.n), h('td', { class: 'right' }, int(r.got)), h('td', { class: 'right' }, int(r.paid)))), 'compact an-narrow2'));
    };
    if (!yours.length) return h('div', null, h('p', { class: 'an-sum', style: 'margin:0' }, 'You have not traded yet: all ' + all.length + ' trades in this save are other lords’.'), otherPart());
    const t = yours;
    const sold = e => myIdx.has(e.from) && !myIdx.has(e.to), bought = e => myIdx.has(e.to) && !myIdx.has(e.from);
    const months = new Map();
    for (const e of t) {
      const r = rowOf(e.day, H.k), mth = D.dayToDate(r.dayOfYear).month, key = r.year * 12 + mth;
      let m = months.get(key); if (!m) months.set(key, m = { year: r.year, month: mth, n: 0, got: 0, paid: 0 });
      m.n++; if (sold(e)) m.got += e.price; else if (bought(e)) m.paid += e.price;
    }
    const ms = [...months.entries()].sort((a, b) => a[0] - b[0]).map(x => x[1]), top = Math.max(1, ...ms.map(m => Math.max(m.got, m.paid)));
    const got = t.filter(sold).reduce((s, e) => s + e.price, 0), paid = t.filter(bought).reduce((s, e) => s + e.price, 0);
    const bar = (v, cls) => h('div', { class: 'an-bar ' + cls, style: 'width:' + (v / top * 100).toFixed(1) + '%' });
    return h('div', null,
      h('p', { class: 'an-sum', style: 'margin:0 0 10px' }, 'Your ' + t.length + ' trade' + (t.length > 1 ? 's' : '') + ' since ' + dateOf(rowOf(t[0].day, H.k)) + ': ' + int(got) + ' silver from sales' + (paid ? ', ' + int(paid) + ' paid for purchases' : '') + '.'),
      UI.table(['Month', 'Trades', 'Silver from sales', '', 'Silver paid'], ms.slice().reverse().map(m => h('tr', null,
        h('td', { class: 'nowrap' }, MONTHS[m.month][0] + ', year ' + m.year), h('td', { class: 'right' }, m.n), h('td', { class: 'right' }, int(m.got)),
        h('td', { class: 'an-bar-cell' }, bar(m.got, 'got'), m.paid ? bar(m.paid, 'paid') : null), h('td', { class: 'right' }, m.paid ? int(m.paid) : h('span', { class: 'dim' }, '–')))), 'compact an-narrow2'),
      h('details', { style: 'margin-top:12px' }, h('summary', { class: 'dim' }, 'Every trade'),
        UI.table(['Date', 'Trader', 'Good', 'Amount', 'Silver', ''], t.slice().reverse().map(e => h('tr', null,
          h('td', { class: 'nowrap' }, dateOf(rowOf(e.day, H.k))), h('td', null, e.trader === 'trader_unknown' ? h('span', { class: 'dim' }, 'unnamed') : e.trader),
          h('td', null, gName(e.good)), h('td', { class: 'right' }, e.amt), h('td', { class: 'right' }, e.price),
          h('td', { class: 'dim' }, sold(e) ? 'sold' : bought(e) ? 'bought' : '–'))), 'compact')),
      otherPart());
  }

  function outputView(H, myIdx) {
    // by owner only: a building's region is a guess (the nearest region centre) and puts a neighbour's workshops in yours
    const out = (H.output || []).filter(o => o.owner === H.player);
    if (!out.length) return UI.empty('annals', 'No output recorded', 'None of your workplaces has a production log in this save.');
    const now = H.daysTotal, rows = new Map();
    for (const o of out) {
      const key = o.bType + ':' + o.good; let r = rows.get(key);
      if (!r) rows.set(key, r = { bType: o.bType, good: o.good, places: new Set(), year: 0, d30: 0, best: 0, days: new Map() });
      r.places.add(o.b);
      for (const [day, q] of o.days) { if (day > now - 365) r.year += q; if (day > now - 30) r.d30 += q; r.days.set(day, (r.days.get(day) || 0) + q); }
    }
    for (const r of rows.values()) r.best = Math.max(0, ...r.days.values());
    const list = [...rows.values()].sort((a, b) => b.year - a.year);
    return h('div', null, h('p', { class: 'help', style: 'margin:0 0 10px' }, 'Your workplaces’ own counts, from each one’s production log. They add up to the region’s “made” figures above.'), UI.table(['Workplace', 'Good', 'Buildings', 'Last 365 days', 'Last 30 days', 'Best day'], list.map(r => h('tr', null,
      h('td', null, bName(r.bType)), h('td', null, gName(r.good)), h('td', { class: 'right' }, r.places.size),
      h('td', { class: 'right' }, int(r.year)), h('td', { class: 'right' }, int(r.d30)), h('td', { class: 'right' }, int(r.best)))), 'compact an-narrow2'));
  }

  function arrivalsView(H) {
    // everyone of yours but the beasts: family members and retainers (a test save: 70 people = 65 family + 5 retainers)
    const BEASTS = new Set(['Ox', 'Horse', 'Mule', 'Cow', 'Calf', 'Bull', 'Sheep', 'Lamb', 'Ram', 'Pig', 'Piglet', 'Boar', 'Goat', 'Chicken', 'Hare', 'Deer', 'Stag', 'Wolf', 'Bear', 'Fox']);
    const a = (H.arrivals || []).filter(x => !BEASTS.has(x[1])).map(x => x[0]).sort((p, q) => p - q);
    if (!a.length) return UI.empty('annals', 'No villagers found', 'This save has no villagers of yours.');
    const first = a[0], last = H.daysTotal, days = []; let i = 0, n = 0;
    for (let d = first; d <= last; d++) { while (i < a.length && a[i] <= d) { i++; n++; } days.push(Object.assign(rowOf(d, H.k), { n })); }
    const grp = group(days);
    return h('div', null,
      h('p', { class: 'help', style: 'margin:0 0 10px' }, 'The game has no births: families arrive. This counts your ' + a.length + ' people alive today, retainers included, by the day each came; those who died or left are not in the save. ', grp.line = h('b', { class: 'an-day' })),
      h('div', { class: 'an-wide' }, grid([['People alive today, by the day they came', r => r.n, int, '']], grp, [], false)));
  }

  // ---------- tab 3: the people register ----------
  // the mod's tables come through as arrays when their keys happen to be 1..n: always read them as key -> value
  const asObj = x => Array.isArray(x) ? Object.fromEntries(x.map((v, i) => [String(i + 1), v])) : (x || {});
  const RANKS = ['Novice', 'Apprentice', 'Journeyman', 'Expert', 'Master'];
  const EXT = { 1: 'chicken coop', 2: 'goats or pigs', 3: 'blacksmith', 8: 'vegetable garden', 9: 'joiner', 11: 'bowyer', 12: 'orchard', 14: 'hives', 16: 'another artisan' };
  const jobName = j => (window.GAME_NAMES && GAME_NAMES.jobs[j]) || 'job ' + j;
  // a trade key from the expertise module: "j17" a workplace's job, "e8j0" a plot's extension (and its artisan's job)
  const tradeName = key => { let m = /^j(\d+)$/.exec(key); if (m) return jobName(m[1]); m = /^e(\d+)j(\d+)$/.exec(key); if (m) { const e = EXT[m[1]] || 'extension ' + m[1]; return +m[2] ? jobName(m[2]) + ' (' + e + ')' : 'backyard ' + e; } return key; };
  const rankOf = pts => Math.max(0, Math.min(4, Math.floor((+pts || 0) / 100)));
  const span = days => { days = Math.floor(days || 0); if (days < 30) return days + ' d'; const y = Math.floor(days / 365), mo = Math.min(11, Math.floor((days - y * 365) / 30)); return y ? y + ' yr' + (mo ? ' ' + mo + ' mo' : '') : mo + ' mo'; };

  async function people(page) {
    page.body.append(UI.spinner('Finding your saves…'));
    let saves;
    try { saves = (await D.api.get('/api/history/saves')).saves || []; } catch (e) { fail(page, e); return; }
    if (!saves.length) { page.body.lastChild.remove(); page.body.append(UI.empty('library', 'No saves found', 'Save a game in Manor Lords first.')); return; }
    if (!A.slot || !saves.some(s => s.slot === A.slot)) A.slot = saves[0].slot;
    page.body.querySelector('.page-head').append(h('div', { class: 'row' },
      h('label', { class: 'dim small' }, 'Save'),
      h('select', { 'aria-label': 'Save', onchange: e => { A.slot = e.target.value; A.open = {}; D.go('annals'); } },
        saves.map(s => h('option', { value: s.slot, selected: s.slot === A.slot }, (s.name || s.slot) + ' · ' + (s.level || '') + (s.savedOn ? ' · ' + s.savedOn : ''))))));
    page.body.lastChild.remove(); page.body.append(UI.spinner('Reading the save and the mod’s records of its people…'));
    let P;
    try { P = await D.api.get('/api/people?slot=' + encodeURIComponent(A.slot)); } catch (e) { fail(page, e); return; }
    if (D.view !== 'annals' || A.tab !== 'people') return;
    page.body.lastChild.remove();

    const S = P.save || {}, M = P.mod || {}, fams = S.families || {}, at = d => dateOf(rowOf(d, P.k));
    // the mod's records, by "family|name" (its own keys start with the village's name, which the save does not hold)
    const journal = {}, expert = {};
    if (M.ok) {
      for (const [key, rec] of Object.entries(M.journal || {})) { const p = key.split('|'); journal[p[p.length - 2] + '|' + p[p.length - 1]] = Object.assign({ key }, rec); }
      for (const byFam of Object.values(M.expertise || {})) for (const [fam, f] of Object.entries(asObj(byFam))) for (const [name, rec] of Object.entries(asObj(f && f.p))) expert[fam + '|' + name] = rec;
    }
    const list = (S.people || []).map(p => {
      const key = p.fam + '|' + p.n, ex = expert[key], trades = ex ? Object.entries(asObj(ex.t)).map(([k, v]) => ({ k, pts: +v, rank: rankOf(v), days: +(asObj(ex.dy)[k] || 0) })).sort((a, b) => b.pts - a.pts) : [];
      const f = fams[p.fam] || {};
      return Object.assign({}, p, { key, j: journal[key], trades, home: (f.home || [])[0], work: f.work || [] });
    });
    const here = new Set(list.map(p => p.key));
    const gone = M.ok ? Object.entries(journal).filter(([k]) => !here.has(k)).map(([k, r]) => ({ key: k, name: k.split('|')[1], fam: k.split('|')[0], r, last: (r.j || []).slice(-1)[0] })) : [];
    const famCount = new Set(list.filter(p => p.fam >= 0).map(p => p.fam)).size, retainers = list.filter(p => p.role === 'Retainer').length;

    page.body.append(h('p', { class: 'an-sum' },
      (P.name || P.slot) + ', ' + D.dateText(P.day, P.year) + ': ' + list.length + ' people, ' + famCount + ' families' + (retainers ? ' and ' + retainers + ' retainers' : '') + '. ',
      M.ok ? h('span', { class: 'dim' }, 'The mod’s journal of this save knows ' + Object.keys(journal).length + ' people' + (M.began != null ? ', kept since ' + at(M.began) : '') + (M.stampDay != null && M.stampDay !== P.daysTotal ? ' (its copy is of game day ' + M.stampDay + ', the save’s ' + P.daysTotal + ')' : '') + '.')
        : h('span', { class: 'dim' }, M.why || 'No records from the mod for this save.')));

    // search and filters
    const host = h('div');
    const FILTERS = [['all', 'Everyone'], ['hungry', 'Hungry'], ['cold', 'Cold'], ['quirk', 'With a quirk'], ['master', 'Journeyman or better']];
    const keep = p => {
      if (A.who && !(p.n + ' ' + p.role + ' ' + (p.trades[0] ? tradeName(p.trades[0].k) : '')).toLowerCase().includes(A.who.toLowerCase())) return false;
      switch (A.whoFilter) { case 'hungry': return p.hungry; case 'cold': return p.cold; case 'quirk': return p.quirks.length > 0; case 'master': return p.trades.some(t => t.rank >= 2); default: return true; }
    };
    const draw = () => { host.innerHTML = ''; host.append(register(list.filter(keep), at)); };
    page.body.append(UI.section('The register',
      h('div', { class: 'row wrap', style: 'margin-bottom:10px' },
        h('input', { type: 'search', placeholder: 'Find by name, role or trade', value: A.who, style: 'width:240px', oninput: e => { A.who = e.target.value; draw(); } }),
        h('div', { class: 'seg' }, FILTERS.map(([k, t]) => h('button', { class: A.whoFilter === k ? 'on' : '', onclick: e => { A.whoFilter = k; e.target.parentNode.querySelectorAll('button').forEach(b => b.classList.toggle('on', b === e.target)); draw(); } }, t)))),
      host));
    draw();

    if (gone.length) page.body.append(UI.section('No longer in the village',
      h('p', { class: 'help', style: 'margin:0 0 10px' }, 'In the mod’s journal but not in the save: they died, left, or married out. The game keeps no record of which; the journal’s last line is shown.'),
      UI.table(['Name', 'Family', 'First seen', 'Last line in the journal'], gone.sort((a, b) => ((b.last || {}).d || 0) - ((a.last || {}).d || 0)).map(g => h('tr', null,
        h('td', null, g.name), h('td', { class: 'right' }, g.fam), h('td', { class: 'nowrap' }, g.r.first != null ? at(g.r.first) : '–'),
        h('td', { class: 'dim' }, g.last ? at(g.last.d) + ': ' + g.last.t : '–'))), 'compact an-narrow2')));

    const village = (M.village || []).slice().reverse();
    if (village.length) page.body.append(UI.section('The village chronicle',
      h('details', null, h('summary', { class: 'dim' }, village.length + ' entries the mod wrote about the whole village'),
        UI.table(['Date', 'What'], village.map(v => h('tr', null, h('td', { class: 'nowrap' }, at(v.d)), h('td', null, v.t))), 'compact an-narrow2'))));
  }

  // the people as a table, one family after another; a click opens a person's journal and trades
  function register(list, at) {
    if (!list.length) return UI.empty('annals', 'Nobody matches', 'Try another name or filter.');
    const ROLE_ORDER = { Husband: 0, Wife: 1, Son: 2, Daughter: 3, Retainer: 4, Soldier: 5 };
    list.sort((a, b) => (a.fam < 0) - (b.fam < 0) || a.fam - b.fam || (ROLE_ORDER[a.role] - ROLE_ORDER[b.role]) || a.n.localeCompare(b.n));
    const rows = [];
    for (const p of list) {
      const best = p.trades[0], open = A.open[p.key];
      rows.push(h('tr', { class: 'clickable' + (open ? ' an-on' : ''), onclick: () => { A.open[p.key] = !A.open[p.key]; tr.classList.toggle('an-on'); const d = tr.nextSibling; if (d && d.classList.contains('an-detail')) d.remove(); else tr.after(detail(p, at)); } },
        h('td', null, h('b', null, p.n)), h('td', { class: 'dim' }, p.role), h('td', { class: 'right' }, p.fam >= 0 ? p.fam : '–'),
        h('td', { class: 'nowrap' }, p.came > 0 ? at(p.came) : h('span', { class: 'dim' }, 'from the start')),
        h('td', null, p.home ? bName(p.home.bType) : h('span', { class: 'dim' }, p.role === 'Retainer' ? 'the manor' : 'no home')),
        h('td', null, p.work.length ? p.work.map(w => bName(w.bType)).join(', ') : h('span', { class: 'dim' }, '–')),
        h('td', null, best ? RANKS[best.rank] + ' ' + tradeName(best.k).toLowerCase() : h('span', { class: 'dim' }, '–')),
        h('td', null, p.hungry ? h('span', { class: 'chip warn' }, 'hungry') : null, p.cold ? h('span', { class: 'chip warn', style: 'margin-left:4px' }, 'cold') : null, p.hp < 100 ? h('span', { class: 'dim', style: 'margin-left:4px' }, Math.round(p.hp) + ' hp') : null),
        h('td', null, p.quirks.join(', ')),
        h('td', { class: 'right dim' }, p.j && p.j.j ? p.j.j.length : '–')));
      const tr = rows[rows.length - 1];
      if (open) rows.push(detail(p, at));
    }
    return UI.table(['Name', 'Role', 'Family', 'Came', 'Home', 'Family’s work', 'Best trade', 'Now', 'Quirk', 'Journal'], rows, 'compact');
  }
  function detail(p, at) {
    const lines = ((p.j && p.j.j) || []).slice().reverse();
    return h('tr', { class: 'an-detail' }, h('td', { colspan: 10 },
      h('div', { class: 'an-person' },
        h('div', null, h('div', { class: 'an-title' }, 'Trades'),
          p.trades.length ? UI.table(['Trade', 'Rank', 'Points', 'Days worked'], p.trades.map(t => h('tr', null, h('td', null, tradeName(t.k)), h('td', null, RANKS[t.rank]), h('td', { class: 'right' }, Math.round(t.pts)), h('td', { class: 'right' }, span(t.days)))), 'compact')
            : h('p', { class: 'dim small' }, 'No trade learned yet (or no record from the mod).'),
          p.melee ? h('p', { class: 'small' }, 'Melee training ' + p.melee) : null),
        h('div', null, h('div', { class: 'an-title' }, 'Journal' + (lines.length ? ' (' + lines.length + ', newest first)' : '')),
          lines.length ? h('div', { class: 'an-journal' }, lines.map(l => h('div', null, h('span', { class: 'dim nowrap' }, at(l.d)), ' ', l.t)))
            : h('p', { class: 'dim small' }, 'Nothing in the mod’s journal.')))));
  }

  // ---------- tab 4: the building ledger ----------
  const HOMES = new Set([3, 8, 60, 484]), STORES = new Set([6, 68, 72, 80, 99, 91, 92, 93, 85]);
  // how a workplace's time went, as the game tracks it; slots 1, 3, 4, 7, 8 of the dark categorical palette
  const TIME = [['Labor', 'labour', '#3987e5'], ['Transportation', 'carrying', '#199e70'], ['Waiting', 'waiting', '#c98500'], ['Extensions', 'extensions', '#9085e9'], ['Militia', 'militia', '#e66767']];
  const goodsLine = (list, n) => list.slice(0, n).map(([g, a]) => int(a) + ' ' + gName(g).toLowerCase()).join(', ');

  async function buildings(page) {
    page.body.append(UI.spinner('Finding your saves…'));
    let saves;
    try { saves = (await D.api.get('/api/history/saves')).saves || []; } catch (e) { fail(page, e); return; }
    if (!saves.length) { page.body.lastChild.remove(); page.body.append(UI.empty('library', 'No saves found', 'Save a game in Manor Lords first.')); return; }
    if (!A.slot || !saves.some(s => s.slot === A.slot)) A.slot = saves[0].slot;
    page.body.querySelector('.page-head').append(h('div', { class: 'row' },
      h('label', { class: 'dim small' }, 'Save'),
      h('select', { 'aria-label': 'Save', onchange: e => { A.slot = e.target.value; A.bOpen = {}; D.go('annals'); } },
        saves.map(s => h('option', { value: s.slot, selected: s.slot === A.slot }, (s.name || s.slot) + ' · ' + (s.level || '') + (s.savedOn ? ' · ' + s.savedOn : ''))))));
    page.body.lastChild.remove(); page.body.append(UI.spinner('Reading the save’s buildings…'));
    let B;
    try { B = await D.api.get('/api/buildings?slot=' + encodeURIComponent(A.slot)); } catch (e) { fail(page, e); return; }
    if (D.view !== 'annals' || A.tab !== 'buildings') return;
    page.body.lastChild.remove();
    const at = d => dateOf(rowOf(d, B.k));
    // families by number, named after their head (the husband, else the first member)
    const members = {};
    for (const p of ((B.people || {}).people || [])) (members[p.fam] = members[p.fam] || []).push(p);
    const headOf = f => { const m = members[f] || []; return m.find(p => p.role === 'Husband') || m[0]; };
    const heads = {}; for (const f of Object.keys(members)) { const hd = headOf(f); if (hd) heads[hd.n] = (heads[hd.n] || 0) + 1; }
    // a family is named after its head; two heads of one name are told apart by the family's number
    const famName = f => { const hd = headOf(f); return hd ? hd.n + '’s family' + (heads[hd.n] > 1 ? ' (' + f + ')' : '') : 'family ' + f; };
    const kindOf = b => HOMES.has(b.bType) ? 'home' : STORES.has(b.bType) ? 'store' : (b.families.length || b.output.length || b.workers) ? 'work' : 'other';
    const all = (B.buildings || []).map(b => Object.assign(b, { kind: kindOf(b), y: b.output.reduce((s, o) => s + o.year, 0), m30: b.output.reduce((s, o) => s + o.month, 0) }));
    const n = k => all.filter(b => b.kind === k).length;
    page.body.append(h('p', { class: 'an-sum' }, (B.name || B.slot) + ', ' + D.dateText(B.day, B.year) + ': ' + all.length + ' buildings of yours: ' + n('work') + ' workplaces, ' + n('home') + ' homes, ' + n('store') + ' stores and stalls, ' + n('other') + ' others. ',
      h('span', { class: 'dim' }, 'Click a building for its output day by day, its stock, its families and how its time went.')));

    const host = h('div');
    const KINDS = [['work', 'Workplaces'], ['home', 'Homes'], ['store', 'Stores & stalls'], ['other', 'Other'], ['all', 'All']];
    const draw = () => { host.innerHTML = ''; host.append(ledger(all.filter(b => A.bKind === 'all' || b.kind === A.bKind), B, at, famName, members)); };
    page.body.append(UI.section('The ledger',
      h('div', { class: 'row wrap', style: 'margin-bottom:10px' },
        h('div', { class: 'seg' }, KINDS.map(([k, t]) => h('button', { class: A.bKind === k ? 'on' : '', onclick: e => { A.bKind = k; e.target.parentNode.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === e.target)); draw(); } }, t))),
        h('div', { class: 'an-legend' }, h('span', { class: 'dim small' }, 'Time at work:'), TIME.map(([, word, col]) => h('span', { class: 'small' }, h('i', { style: 'background:' + col }), word)))),
      host));
    draw();
  }

  function ledger(list, B, at, famName, members) {
    if (!list.length) return UI.empty('annals', 'None of these', 'No building of this kind in the save.');
    list.sort((a, b) => b.y - a.y || a.bType - b.bType || a.b - b.b);
    const rows = [];
    for (const b of list) {
      const outs = b.output.slice().sort((p, q) => q.month - p.month || q.year - p.year);
      const stock = b.stock.slice().sort((p, q) => q[1] - p[1]);
      const fams = (b.kind === 'home' ? b.occupants : b.families);
      const total = b.time.reduce((s, t) => s + t.time, 0);
      const state = [!b.built ? ['being built', 'warn'] : null, b.paused ? ['paused', 'warn'] : null, b.upgrading ? ['upgrading', ''] : null, b.onFire ? ['on fire', 'bad'] : null].filter(Boolean);
      const tr = h('tr', { class: 'clickable' + (A.bOpen[b.b] ? ' an-on' : ''), onclick: () => { A.bOpen[b.b] = !A.bOpen[b.b]; tr.classList.toggle('an-on'); const d = tr.nextSibling; if (d && d.classList.contains('an-detail')) d.remove(); else tr.after(bDetail(b, B, at, famName, members)); } },
        h('td', null, h('b', null, bName(b.bType)), b.ext ? h('span', { class: 'dim' }, ' + ' + (EXT[b.ext] || 'extension ' + b.ext)) : null),
        h('td', { class: 'nowrap dim' }, b.builtOn > 0 ? at(b.builtOn) : b.built ? 'from the start' : '–'),
        h('td', null, fams.length ? fams.map(famName).join(', ') : h('span', { class: 'dim' }, '–')),
        h('td', null, outs.length ? goodsLine(outs.map(o => [o.good, o.month]).filter(x => x[1] > 0), 2) || h('span', { class: 'dim' }, 'none lately') : h('span', { class: 'dim' }, '–')),
        h('td', { class: 'right' }, b.y ? int(b.y) : h('span', { class: 'dim' }, '–')),
        h('td', null, stock.length ? goodsLine(stock, 3) : h('span', { class: 'dim' }, '–')),
        h('td', { class: 'an-time-cell' }, total > 0 ? timeBar(b.time, total) : null),
        h('td', null, state.map(([t, c]) => h('span', { class: 'chip ' + c, style: 'margin-right:4px' }, t))));
      rows.push(tr);
      if (A.bOpen[b.b]) rows.push(bDetail(b, B, at, famName, members));
    }
    return UI.table(['Building', 'Built', 'Families', 'Made, last 30 days', 'Made, last 365', 'In store', 'Time at work', ''], rows, 'compact');
  }
  function timeBar(time, total) {
    const by = Object.fromEntries(time.map(t => [t.what, t.time]));
    return h('div', { class: 'an-tbar', title: TIME.filter(([k]) => by[k] > 0).map(([k, w]) => w + ' ' + Math.round(by[k] / total * 100) + '%').join(', ') },
      TIME.filter(([k]) => by[k] > 0).map(([k, , col]) => h('i', { style: 'flex:' + by[k] + ';background:' + col })));
  }
  function bDetail(b, B, at, famName, members) {
    // weekly totals over the last 52 weeks (a day's count jumps about too much to read), dated by each week's last day
    const now = B.daysTotal, map = new Map(b.daily.map(([d, q]) => [d, q])), days = [];
    for (let end = now - 51 * 7; end <= now; end += 7) { let q = 0; for (let d = end - 6; d <= end; d++) q += map.get(d) || 0; days.push(Object.assign(rowOf(end, B.k), { q })); }
    const grp = group(days), total = b.time.reduce((s, t) => s + t.time, 0);
    const fams = (b.kind === 'home' ? b.occupants : b.families);
    const parts = [];
    if (b.y) parts.push(h('div', null, h('div', { class: 'an-title' }, 'Made each week, last 52 weeks ', grp.line = h('b', { class: 'an-day' })), grid([['All goods together, week ending', r => r.q, int, '']], grp, [], false)));
    parts.push(h('div', null,
      b.output.length ? h('div', null, h('div', { class: 'an-title' }, 'Output by good'), UI.table(['Good', 'Last 30 days', 'Last 365', 'Since ' + (b.output[0].since ? at(Math.min(...b.output.map(o => o.since || now))) : 'records began')], b.output.slice().sort((p, q) => q.all - p.all).map(o => h('tr', null, h('td', null, gName(o.good)), h('td', { class: 'right' }, int(o.month)), h('td', { class: 'right' }, int(o.year)), h('td', { class: 'right' }, int(o.all)))), 'compact')) : null,
      b.stock.length ? h('div', { style: 'margin-top:10px' }, h('div', { class: 'an-title' }, 'In store'), UI.table(['Good', 'Amount'], b.stock.slice().sort((p, q) => q[1] - p[1]).map(([g, a]) => h('tr', null, h('td', null, gName(g)), h('td', { class: 'right' }, int(a)))), 'compact')) : null,
      fams.length ? h('div', { style: 'margin-top:10px' }, h('div', { class: 'an-title' }, b.kind === 'home' ? 'Living here' : 'Working here'), fams.map(f => h('p', { class: 'small', style: 'margin:2px 0' }, h('b', null, famName(f)), ': ', (members[f] || []).map(p => p.n + ' (' + p.role.toLowerCase() + ')').join(', ') || h('span', { class: 'dim' }, 'nobody in the save')))) : null,
      total > 0 ? h('div', { style: 'margin-top:10px' }, h('div', { class: 'an-title' }, 'Time at work, since it was built'), UI.table(['', 'Share', 'Tasks done'], TIME.map(([k, w, col]) => { const t = b.time.find(x => x.what === k) || { time: 0, tasks: 0 }; return h('tr', null, h('td', null, h('i', { class: 'an-sw', style: 'background:' + col }), w), h('td', { class: 'right' }, Math.round(t.time / total * 100) + '%'), h('td', { class: 'right' }, int(t.tasks))); }), 'compact')) : null,
      h('p', { class: 'small dim', style: 'margin-top:10px' }, [b.workers ? b.workers + ' at work when saved' : null, 'priority ' + b.priority, b.expertise ? 'the game’s expertise figure ' + b.expertise : null, b.upgrades ? b.upgrades + ' upgrade' + (b.upgrades > 1 ? 's' : '') : null, b.crop && b.crop !== 'None' ? 'crop: ' + b.crop.toLowerCase() : null, 'health ' + b.hp].filter(Boolean).join(' · '))));
    if ((b.bType === 6 || b.bType === 79) && B.trade) {
      const T = B.trade, goods = (T.goods || []).filter(g => g.soldAmt || g.boughtAmt).sort((p, q) => q.soldFor - p.soldFor || q.paidFor - p.paidFor);
      parts.push(!T.count ? h('div', null, h('div', { class: 'an-title' }, 'Your trade'), h('p', { class: 'small dim' }, 'None yet: of the ' + T.mapCount + ' trades on this map, none is yours.')) : h('div', null, h('div', { class: 'an-title' }, 'Your trade (all your posts together), since ' + at(T.since)),
        h('p', { class: 'small' }, int(T.sold) + ' silver from ' + T.nSold + ' sales (' + int(T.soldYear) + ' in the last 365 days); ' + int(T.paid) + ' silver paid for ' + T.nBought + ' purchases.'),
        UI.table(['Good', 'Sold', 'For', 'Bought', 'Paid'], goods.map(g => h('tr', null, h('td', null, gName(g.good)), h('td', { class: 'right' }, g.soldAmt ? int(g.soldAmt) : '–'), h('td', { class: 'right' }, g.soldFor ? int(g.soldFor) : '–'), h('td', { class: 'right' }, g.boughtAmt ? int(g.boughtAmt) : '–'), h('td', { class: 'right' }, g.paidFor ? int(g.paidFor) : '–'))), 'compact')));
    }
    return h('tr', { class: 'an-detail' }, h('td', { colspan: 8 }, h('div', { class: 'an-bdetail' }, parts)));
  }

  return { mount, canon };
})();
Object.assign(Views, { annals(host) { Annals.mount(host); } });
