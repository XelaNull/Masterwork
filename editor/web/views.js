// Domesday pages: Library, Foundry, Rules & Calendar, Chronicle, Survey, Ledger.
// The Realm page lives in realm.js, the dialogs in dialogs.js.
const RES_TYPES = ['Fish', 'SmallGame', 'Clay', 'Stone', 'Iron', 'Salt', 'Berries', 'Mushrooms', 'Eel'];
const Views = {
  ledgerPath: '',
  // scroll the current page to a section (sections carry data-anchor = first word of their title)
  scrollTo(anchor) { setTimeout(() => { const el = document.querySelector('.page [data-anchor="' + anchor + '"]'); if (el) el.scrollIntoView({ block: 'start' }); }, 30); },
  showOnMap(sel, across) { D.go('atlas'); Atlas.select(sel, { focus: across }); },

  // ---------------- Library ----------------
  async library(host) {
    const page = UI.page('Library', 'Your Manor Lords saves. Open one to edit it; nothing on disk changes until you save to the game.',
      [h('button', { onclick: () => D.api.post('/api/reveal') }, icon('folder'), 'Open folder'), h('button', { onclick: () => D.go('library') }, icon('refresh'), 'Refresh')]);
    host.append(page); const body = page.body, box = h('div', null, UI.spinner('Reading your saves…')); body.append(box);
    let lib; try { lib = await D.api.get('/api/library'); } catch (e) { box.innerHTML = ''; box.append(UI.note('Could not read the save folder: ' + e.message, 'bad')); return; }
    box.innerHTML = '';
    if (D.status && !D.status.oodle) box.append(UI.note('The Oodle runtime was not found, so saves cannot be opened. ' + (D.status.oodleError || ''), 'bad'));
    const slots = lib.slots.slice().sort((a, b) => b.savedOn.localeCompare(a.savedOn));
    if (!slots.length) { box.append(UI.empty('library', 'No saves found', 'Domesday looked in ' + lib.dir + '. Save a game in Manor Lords, then refresh.')); return; }
    const grid = h('div', { class: 'cards saves' }), count = h('span', { class: 'dim' });
    const filter = h('input', { type: 'search', placeholder: 'Filter by name, map or slot', 'aria-label': 'Filter saves', oninput: () => draw() });
    const when = s => { const d = new Date(s); return isNaN(d) ? s.replace('T', ' ') : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) + ', ' + d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); };
    const draw = () => {
      grid.innerHTML = ''; const k = filter.value.trim().toLowerCase();
      const list = slots.filter(s => !k || (s.name + ' ' + s.slot + ' ' + s.level).toLowerCase().includes(k));
      count.textContent = list.length + (list.length === 1 ? ' save' : ' saves');
      for (const s of list) {
        const isOpen = D.world && D.world.meta.source === s.slot;
        const open = async () => {
          if (!s.ok) return;
          const dirty = !!(D.world && D.world.meta.dirty);
          if (dirty && !(await D.ask('Unsaved changes', 'The save you have open has changes that were not saved to the game. Open another anyway?', 'Open'))) return;
          D.openSlot(s.slot, dirty);
        };
        grid.append(h('article', { class: 'card save' + (isOpen ? ' current' : '') + (s.ok ? '' : ' broken'), ondblclick: open },
          h('div', { class: 'thumb', style: s.hasThumb ? { backgroundImage: `url(/api/thumb?slot=${s.slot}&t=${encodeURIComponent(s.savedOn)})` } : {} },
            s.hasThumb ? null : icon('image', 28),
            h('span', { class: 'chip on-image' }, D.levelName(s.level) || 'Unknown map'),
            isOpen ? h('span', { class: 'chip on-image accent right' }, 'Open now') : null),
          h('div', { class: 'card-body' },
            h('div', { class: 'card-title' }, s.name || s.slot),
            h('div', { class: 'card-sub' }, s.slot + ' · ' + when(s.savedOn)),
            s.ok ? null : h('div', { class: 'card-sub bad' }, s.error || 'The main save file is missing'),
            h('div', { class: 'card-foot' },
              h('button', { class: isOpen ? '' : 'primary', disabled: !s.ok, onclick: open }, isOpen ? 'Reopen' : 'Open'),
              h('span', { class: 'dim' }, fmt(s.size / 1048576, 1) + ' MB' + (s.version ? ' · ' + s.version.replace('Version ', 'v') : ''))))));
      }
      if (!list.length) grid.append(UI.empty('search', 'No save matches “' + filter.value + '”', 'Try the map name or the slot.'));
    };
    box.append(h('div', { class: 'toolbar' }, filter, count, h('span', { class: 'grow' }), h('span', { class: 'dim path', title: lib.dir }, lib.dir)), grid,
      UI.note('This folder syncs with Steam Cloud, so saves written here follow you to other machines. Backups of anything Domesday overwrites are kept beside the program, outside this folder.'));
    draw();
  },

  // ---------------- Foundry ----------------
  composeForm(defaults) {
    const st = { wants: {}, rich: {}, bring: 'move', ring: 150, pair: 80, maxDist: 260, keepGame: false, free: false, seed: 1 };
    for (const t of RES_TYPES) { st.wants[t] = ['Fish', 'SmallGame', 'Clay', 'Stone'].includes(t); st.rich[t] = st.wants[t]; }
    Object.assign(st, defaults || {});
    const range = (label, key, min, max, unit) => {
      const out = h('span', { class: 'val' }, st[key] + unit);
      return [label, h('span', { class: 'row tight' }, h('input', { type: 'range', min, max, step: 5, value: st[key], oninput: e => { st[key] = +e.target.value; out.textContent = st[key] + unit; } }), out)];
    };
    const surveyed = !!MapData.survey;
    const el = h('div', { class: 'compose' },
      UI.table(['Resource', 'In my region', 'Rich'], RES_TYPES.map(t => h('tr', null,
        h('td', null, h('span', { class: 'row tight' }, resBadge(t, false, 20), resLabel(t))),
        h('td', null, h('input', { type: 'checkbox', checked: st.wants[t], 'aria-label': resLabel(t) + ' in my region', onchange: e => { st.wants[t] = e.target.checked; } })),
        h('td', null, h('input', { type: 'checkbox', checked: st.rich[t], 'aria-label': 'Rich ' + resLabel(t), onchange: e => { st.rich[t] = e.target.checked; } })))), 'compact'),
      UI.kv([
        ['If my region lacks one', h('select', { onchange: e => { st.bring = e.target.value; } }, h('option', { value: 'move' }, 'Take it from the nearest unclaimed region'), h('option', { value: 'clone' }, 'Copy it, leaving the original'), h('option', { value: 'none' }, 'Leave it out'))],
        range('Distance from camp', 'ring', 60, 320, ' m'), range('Pond to herd', 'pair', 40, 220, ' m'), range('Search no further than', 'maxDist', 150, 520, ' m'),
        ['Herd', UI.check('Leave the hares where they are (otherwise the herd is brought near the pond)', st.keepGame, v => { st.keepGame = v; })],
        ['New sites', h('div', null, UI.check('Also allow brand-new sites for ponds, rocks and bushes', st.free, v => { st.free = v; }),
          h('div', { class: 'help' }, surveyed
            ? 'Off, these only go where the game itself has placed a resource on this map. On, they go wherever the soil is poorest; this map’s roads and river are known, so they are kept clear.'
            : 'Off, these only go where the game itself has placed a resource on this map, which keeps them off roads. On, they go wherever the soil is poorest, and Domesday cannot see this map’s roads: capture the map through the game link first, or check the result in the game.'))],
        ['Seed', h('input', { type: 'number', value: st.seed, onchange: e => { st.seed = +e.target.value; } })]
      ]),
      h('div', { class: 'help' }, 'The game itself gives a region either fish or hares, never both, and two rich resources. This goes beyond that on purpose.'));
    el.value = () => ({ wants: RES_TYPES.filter(t => st.wants[t]).map(t => ({ type: t, rich: st.rich[t], bring: st.bring })), ring: st.ring, pair: st.pair, maxDist: st.maxDist, keepGame: st.keepGame, free: st.free, seed: st.seed });
    return el;
  },
  async foundry(host) {
    const page = UI.page('Foundry', 'Make a fresh start: pick a map, pick a save of it to copy from, and choose what your region holds.');
    host.append(page); const body = page.body, box = h('div', null, UI.spinner('Looking through your saves…')); body.append(box);
    let data; try { data = await D.api.get('/api/maps'); } catch (e) { box.innerHTML = ''; box.append(UI.note(e.message, 'bad')); return; }
    box.innerHTML = '';
    if (!data.maps.length) { box.append(UI.empty('foundry', 'No maps yet', 'A map appears here once you have one save of it. Start a new game in Manor Lords, save on the first day, and come back.')); return; }
    const st = { map: null, tpl: null, reshuffle: false, seed: Math.floor(Math.random() * 9000) + 1, crowns: false, compose: true, soil: 'none' };
    const mapCards = h('div', { class: 'cards maps' }), mapInfo = h('div'), tplBox = h('div'), optBox = h('div');
    const mini = pts => {
      const cv = h('canvas', { class: 'mini', width: 96, height: 96 }), c = cv.getContext('2d');
      c.fillStyle = '#262a2f'; c.fillRect(0, 0, 96, 96); c.fillStyle = '#e0a84a';
      for (let k = 0; k < pts.length; k += 2) { c.beginPath(); c.arc(48 + pts[k] / 128000 * 44, 48 + pts[k + 1] / 128000 * 44, 1.6, 0, 7); c.fill(); }
      return cv;
    };
    const step = (n, title, ...kids) => h('section', { class: 'step' }, h('div', { class: 'step-n' }, n), h('div', { class: 'step-body' }, h('h2', null, title), kids));
    let form;
    const drawInfo = async () => {
      mapInfo.innerHTML = ''; const mp = st.map; if (!mp) return;
      let md = null; try { md = await D.api.get('/api/mapdata?level=' + encodeURIComponent(mp.level)); } catch (e) { }
      if (st.map !== mp) return;
      const sv = md && md.survey, roads = sv && sv.roads ? sv.roads.length : 0, rivers = sv && sv.rivers ? sv.rivers.length : 0;
      mapInfo.append(sv
        ? UI.note('Roads and water are known for ' + D.levelName(mp.level) + ' (' + roads + (roads === 1 ? ' road' : ' roads') + ' and ' + rivers + (rivers === 1 ? ' river' : ' rivers') + ', captured from the game). New resources are kept off them.')
        : UI.note('Domesday has not seen ' + D.levelName(mp.level) + ' from inside the game, so it cannot tell where its roads and rivers are. Resources stay on sites the game has used unless you allow new ones. Capture the map through the game link to lift this.', 'warn'));
    };
    const drawTpl = () => {
      tplBox.innerHTML = ''; optBox.innerHTML = ''; if (!st.map) { tplBox.append(h('div', { class: 'help' }, 'Choose a map first.')); return; }
      if (!st.tpl && st.map.templates.length) st.tpl = st.map.templates[0].slot;
      tplBox.append(UI.table(['', 'Save', 'Slot', 'Game date', 'Resources'], st.map.templates.map(t => h('tr', { class: 'clickable', onclick: () => { st.tpl = t.slot; drawTpl(); } },
        h('td', null, h('input', { type: 'radio', name: 'tpl', checked: st.tpl === t.slot, 'aria-label': 'Use ' + t.name })), h('td', null, t.name), h('td', { class: 'dim' }, t.slot), h('td', null, D.dateText(t.day, t.year)), h('td', null, t.nodes)))),
        h('div', { class: 'help' }, 'The earliest save makes the cleanest start: your camp is unbuilt and nobody has moved.'));
      drawOpt();
    };
    const drawOpt = () => {
      optBox.innerHTML = ''; if (!st.tpl) return;
      form = this.composeForm({ seed: st.seed });
      const formWrap = h('div', { class: 'indent' + (st.compose ? '' : ' hidden') }, form);
      optBox.append(
        h('h3', null, 'Resources across the map'),
        UI.check('Re-roll where resources sit, using the ' + st.map.sites + ' sites the game has used on this map', st.reshuffle, v => { st.reshuffle = v; }),
        h('div', { class: 'row tight indent' }, h('label', { class: 'dim' }, 'Seed'), h('input', { type: 'number', value: st.seed, onchange: e => { st.seed = +e.target.value; } }), UI.check('Also re-roll which resources are rich', st.crowns, v => { st.crowns = v; })),
        h('h3', null, 'Your home region'),
        UI.check('Compose it to order', st.compose, v => { st.compose = v; formWrap.classList.toggle('hidden', !v); }), formWrap,
        h('h3', null, 'Soil at home'),
        h('select', { onchange: e => { st.soil = e.target.value; } }, h('option', { value: 'none' }, 'Leave the soil as the game rolled it'), h('option', { value: 'amplify' }, 'Sharpen contrast: push each crop’s best patches near camp to top quality'), h('option', { value: 'rich' }, 'Make the whole region fertile, like the game’s rich-fertility regions')),
        h('div', { class: 'step-go' }, h('button', { class: 'primary large', onclick: forge }, icon('foundry', 18), 'Create the new start'), h('span', { class: 'dim' }, 'It opens on the map for finishing touches. Nothing is written until you save to the game.')));
    };
    const forge = async () => {
      const unsaved = 'The save you have open has changes that were not saved to the game. Replace it with a new start anyway?';
      const dirty = !!(D.world && D.world.meta.dirty);
      if (dirty && !(await D.ask('Unsaved changes', unsaved, 'Create'))) return;
      const req = { template: st.tpl, reshuffle: st.reshuffle, seed: st.seed, crowns: st.crowns, soil: st.soil, discard: dirty };
      if (st.compose) { req.compose = form.value(); req.compose.seed = st.seed; }
      try {
        let r;
        try { r = await D.api.post('/api/foundry', req); }
        catch (e) {
          // the program knew of unsaved changes this page did not (another tab): ask now
          if (e.status !== 409 || req.discard) throw e;
          if (!(await D.ask('Unsaved changes', unsaved, 'Create'))) return;
          req.discard = true; r = await D.api.post('/api/foundry', req);
        }
        D.grid = null; D.terrain = null;
        D.toast(r.msg, /skipped/i.test(r.msg || '') ? 'err' : 'ok');
        await D.refresh({ grid: true, terrain: true });
        D.go('atlas'); Atlas.sel = null; Atlas.goHome(); Atlas.showInspector(true, false); Atlas.inspect();
        const issues = Atlas.audit();
        if (issues.length) D.toast(issues.length + (issues.length === 1 ? ' resource sits' : ' resources sit') + ' on a road or in water. See “Placement warnings” in the panel on the right.', 'err');
      } catch (e) { D.toast(D.friendly(e), 'err'); }
    };
    for (const mp of data.maps) {
      const card = h('button', { class: 'card map', onclick: () => { st.map = mp; st.tpl = null; mapCards.querySelectorAll('.card').forEach(c => c.classList.remove('current')); card.classList.add('current'); drawInfo(); drawTpl(); } },
        mini(mp.sitePts), h('div', null, h('div', { class: 'card-title' }, D.levelName(mp.level)), h('div', { class: 'card-sub' }, mp.regions + ' regions · ' + mp.templates.length + (mp.templates.length === 1 ? ' save' : ' saves') + ' · ' + mp.sites + ' known resource sites')));
      mapCards.append(card);
    }
    box.append(h('div', { class: 'steps' },
      step(1, 'Choose the map', mapCards, mapInfo, h('div', { class: 'help' }, 'A map appears here once you have one save of it. Domesday reshapes what the game has written; it cannot build a map the game has never saved.')),
      step(2, 'Choose the save to start from', tplBox),
      step(3, 'Deal the land', optBox)));
    drawTpl();
    if (data.maps.length === 1) mapCards.firstChild.click();
    else { const cur = D.world && [...mapCards.children][data.maps.findIndex(mp => mp.level === D.world.meta.level)]; if (cur) cur.click(); }
  },

  // ---------------- Rules & Calendar ----------------
  rules(host) {
    const w = D.world, page = UI.page('Rules & Calendar', 'Change the date and season, the weather, and the rules this game is played under.');
    host.append(page); const body = page.body;
    const d = D.dayToDate(w.meta.day); let month = d.month, dom = d.dom, year = w.meta.year, mode = 'calendar';
    const season = h('span', { class: 'chip' }, D.season(w.meta.day)), dayOut = h('span', { class: 'dim' }, 'day ' + w.meta.day + ' of 365');
    const upd = () => { const day = D.dateToDay(month, dom); season.textContent = D.season(day); dayOut.textContent = 'day ' + day + ' of 365'; };
    body.append(UI.section('Calendar', h('div', { class: 'card pad' }, UI.kv([
      ['Game date', h('span', { class: 'row tight wrap' },
        h('input', { type: 'number', min: 1, max: 31, value: dom, class: 'narrow', 'aria-label': 'Day', onchange: e => { dom = +e.target.value; upd(); } }),
        h('select', { 'aria-label': 'Month', onchange: e => { month = +e.target.value; upd(); } }, ...MONTHS.map((mn, i) => h('option', { value: i, selected: i === month }, mn[0]))),
        h('span', { class: 'dim' }, 'year'), h('input', { type: 'number', min: 1, value: year, class: 'narrow', 'aria-label': 'Year', onchange: e => { year = +e.target.value; } }), season, dayOut)],
      ['Timers', h('div', { class: 'stack' },
        h('label', { class: 'check' }, h('input', { type: 'radio', name: 'dm', checked: true, onchange: () => { mode = 'calendar'; } }), h('span', null, 'Only turn the calendar: seasons change; quests, raids and ages keep their count')),
        h('label', { class: 'check' }, h('input', { type: 'radio', name: 'dm', onchange: () => { mode = 'elapsed'; } }), h('span', null, 'Also move the count of days elapsed by the same amount')))],
      ['', h('button', { class: 'primary', onclick: () => D.op({ type: 'setDate', day: D.dateToDay(month, dom), year, mode }) }, icon('calendar'), 'Set the date')],
      ['File saved on', h('span', { class: 'row tight wrap' }, h('input', { type: 'datetime-local', step: 1, value: w.meta.savedOn, onchange: e => D.set('date', e.target.value, 'Set file timestamp', { quiet: false }) }), h('span', { class: 'dim' }, 'the real-world time shown in the game’s load menu'))]
    ])), UI.note('Day 1 is taken as 1 January, which puts the default start (day 61) at the beginning of March. Jumping the season does not regrow or strip crops and berries by itself; the game catches up as days pass.')));
    const worldKeys = ['rainMeter', 'snowing', 'snowingTarget', 'snowLevel', 'wetness', 'cloudiness', 'targetCloudiness', 'daysTotal', 'monthsTotal', 'daysUntilNextRaid', 'daysSinceLastRaid', 'kingsFavour_daysLeft', 'lastBanditCampSpawnedDay'];
    body.append(
      UI.section('Weather and timers', D.tree('', { friendly: true, filter: it => worldKeys.includes(it.name) })),
      UI.section('Rules in force', h('p', { class: 'help' }, 'Only settings that differ from the stock preset are stored here, so the list can be short.'), D.tree('gameSetup/currentGameSetup', { friendly: true })),
      UI.section('Difficulty presets', h('p', { class: 'help' }, 'The three stock presets kept in the save. Open one to see every rule the game knows.'), D.tree('gameSetup/gameSetupData', { friendly: true })),
      UI.section('Tutorials still to show', D.tree('', { friendly: true, filter: it => it.name === 'tutorialsLeftToShow' })));
  },

  // ---------------- Chronicle ----------------
  chronicle(host) {
    const w = D.world, page = UI.page('Chronicle', 'Quests, objectives, rewards and letters: change them, or write your own victory terms.');
    host.append(page); const body = page.body;
    body.append(UI.note('To add a quest, hover an existing one and duplicate it, then edit the copy. An objective of type HavePopulation or HaveBuildings counts towards “At least”; rewards can grant goods, treasury, development points, release raiders, or win the game.'));
    for (const l of w.lords) {
      body.append(UI.section(l.name + (l.i === w.meta.player ? ' (you)' : ''),
        h('h3', null, 'Active quests'), D.tree(`savedLords/${l.i}/quests`, { friendly: true, open: 1 }),
        h('h3', null, 'Offered quests'), D.tree(`savedLords/${l.i}/proposedQuests`, { friendly: true }),
        h('h3', null, 'Letters and claims'), D.tree(`savedLords/${l.i}`, { friendly: true, filter: it => ['InBox', 'outbox', 'issuedQuests', 'claims'].includes(it.name) })));
    }
  },

  // ---------------- Survey ----------------
  async survey(host) {
    const w = D.world, page = UI.page('Survey', 'How the regions compare: farmland by crop, the best field in each, and what each is rich in.');
    host.append(page); const body = page.body;
    if (!D.analysis) {
      const wait = UI.spinner('Measuring the soil of every region…'); body.append(wait);
      try { D.analysis = await D.api.get('/api/analysis'); } catch (e) { wait.remove(); body.append(UI.note(e.message, 'bad')); return; }
      wait.remove();
    }
    const A = D.analysis.regions || [];
    if (!A.length) { body.append(UI.empty('survey', 'Nothing to survey', 'This save has no fertility grid.')); return; }
    const share = (hist, from) => { let a = 0, t = 0; hist.forEach((v, k) => { t += v; if (k >= from) a += v; }); return t ? a / t : 0; };
    const rows = w.regions.map(r => ({ r, a: A[r.i] })).filter(x => x.a).sort((x, y) => (y.r.i === w.meta.home) - (x.r.i === w.meta.home));
    const richTags = r => r.tags.filter(t => t.startsWith('strength_')).map(t => { const k = t.slice(9); return h('span', { class: 'tag gold' }, RES[k] ? resBadge(k, false, 16) : null, RES[k] ? RES[k].label : k); });
    body.append(UI.section('Farmland at a glance',
      UI.table(['Region', 'Area', ...[2, 1, 0].map(c => D.cropName(c) + ': good land'), 'Rich in'], rows.map(({ r, a }) => h('tr', null,
        h('td', null, h('b', null, r.name.trim()), r.i === w.meta.home ? h('span', { class: 'chip accent' }, 'yours') : null), h('td', null, fmt(a.ha) + ' ha'),
        ...[2, 1, 0].map(c => {
          const s50 = share(a.hist[c], 8), s75 = share(a.hist[c], 12);
          return h('td', null, h('div', { class: 'bar', 'data-tip': 'Solid: 75% fertility or better. Faint: 50% or better.', 'data-tip-side': 'top' }, h('i', { style: { width: Math.round(s50 * 100) + '%', background: `linear-gradient(90deg, rgb(${CROP_COL[c]}) ${s50 ? Math.round(s75 / s50 * 100) : 0}%, rgba(${CROP_COL[c]},.4) 0)` } })),
            h('div', { class: 'dim small' }, fmt(a.ha * s50) + ' ha at 50%+ · ' + fmt(a.ha * s75) + ' ha at 75%+'));
        }),
        h('td', null, h('div', { class: 'tags' }, richTags(r)))))),
      h('p', { class: 'help' }, 'Region areas are estimated from region centres. “Good land” counts cells at or above half, and three-quarters, of maximum fertility.')));
    body.append(UI.section('Best field in each region',
      h('div', { class: 'cards' }, ...rows.map(({ r, a }) => h('div', { class: 'card pad' },
        h('div', { class: 'card-title' }, r.name.trim()), h('div', { class: 'card-sub' }, r.lord === w.meta.player ? 'Your region' : r.lord >= 0 ? 'Held by ' + D.lordName(r.lord) : 'Unclaimed'),
        h('div', { class: 'stack tight', style: { marginTop: '8px' } }, ...[2, 1, 0].map(c => h('div', { class: 'row tight' }, h('span', { class: 'swatch', style: { background: `rgb(${CROP_COL[c]})` } }), h('span', { class: 'grow' }, D.cropName(c)), h('b', null, pct(a.best[c][0]) + '%'),
          h('button', {
            class: 'small', onclick: () => {
              D.go('atlas'); Atlas.showSoil('crop', c); Atlas.setTool('field');
              Atlas.field = { x0: a.best[c][1] - 4000, y0: a.best[c][2] - 4000, x1: a.best[c][1] + 4000, y1: a.best[c][2] + 4000 };
              Atlas.focus(a.best[c][1], a.best[c][2], 600); Atlas.showInspector(true, false); Atlas.inspect();
            }
          }, 'Show')))),
        h('div', { class: 'tags', style: { marginTop: '8px' } }, w.nodes.filter(n => n.region === r.i).map(n => h('span', { class: 'tag' + (n.rich ? ' gold' : '') }, resBadge(n.type, false, 16), resLabel(n.type))))))),
      h('p', { class: 'help' }, 'The best 80 m square for each crop. “Show” marks it on the map and reads its soil.')));
  },

  // ---------------- Ledger ----------------
  openLedger(path) { this.ledgerPath = path || ''; D.go('ledger'); },
  async ledger(host) {
    const page = UI.page('Ledger', 'Every value in the save, exactly as the game wrote it. If the game stored it, it is here and can be changed.');
    host.append(page); const body = page.body, content = h('div');
    const showTree = () => {
      content.innerHTML = ''; const segs = this.ledgerPath.split('/').filter(Boolean);
      const go = p => e => { e.preventDefault(); this.ledgerPath = p; showTree(); };
      const crumbs = h('nav', { class: 'crumbs', 'aria-label': 'Path' }, h('a', { href: '#', onclick: go('') }, 'save'), ...segs.flatMap((s, i) => [h('span', { class: 'dim' }, '/'), h('a', { href: '#', onclick: go(segs.slice(0, i + 1).join('/')) }, s)]));
      const q = h('input', { type: 'search', placeholder: 'Search property names and text values', 'aria-label': 'Search the save' }), hits = h('div', { class: 'hits hidden' }); let timer;
      q.oninput = () => {
        clearTimeout(timer); timer = setTimeout(async () => {
          if (q.value.length < 2) { hits.classList.add('hidden'); return; }
          const r = await D.api.get('/api/search?q=' + encodeURIComponent(q.value)); hits.innerHTML = ''; hits.classList.remove('hidden');
          if (!r.hits.length) hits.append(h('div', { class: 'dim' }, 'Nothing found'));
          for (const ht of r.hits) hits.append(h('button', { onclick: () => { const p = ht.path.split('/'); p.pop(); this.ledgerPath = p.join('/'); showTree(); } }, h('span', null, ht.path), ht.v != null ? h('span', { class: 'dim' }, ' = ' + JSON.stringify(ht.v)) : null));
          if (r.truncated) hits.append(h('div', { class: 'dim' }, 'More matches exist; refine the search.'));
        }, 250);
      };
      content.append(h('div', { class: 'toolbar' }, q), hits, crumbs, D.tree(this.ledgerPath, { open: 0, limit: 200 }), h('p', { class: 'help' }, 'Hover a name to see what it means, where that is known. Hover a row for duplicate, remove and copy-path buttons.'));
    };
    const showGuide = async () => {
      content.innerHTML = ''; content.append(UI.spinner());
      const txt = await D.api.text('/api/schema'), lines = txt.split('\n');
      const f = h('input', { type: 'search', placeholder: 'Filter the field guide', 'aria-label': 'Filter the field guide' }), pre = h('pre', { class: 'schema' });
      const draw = () => { const k = f.value.toLowerCase(); pre.textContent = lines.filter(l => !k || l.toLowerCase().includes(k)).join('\n'); }; f.oninput = draw; draw();
      content.innerHTML = '';
      content.append(h('p', { class: 'help' }, lines.length + ' distinct properties found across the saves surveyed, with their type, how often they occur, and the values seen. “[]” means “for each entry”.'), h('div', { class: 'toolbar' }, f), pre,
        UI.section('What is understood', UI.table(['Property', 'Meaning', 'Notes'], Object.entries(NOTES).map(([k, v]) => h('tr', null, h('td', { class: 'mono' }, k), h('td', null, v[0]), h('td', { class: 'dim' }, v[1]))))));
    };
    body.append(UI.segmented([['tree', 'The save'], ['guide', 'Field guide']], 'tree', v => v === 'tree' ? showTree() : showGuide(), { cls: 'tabs' }), content);
    showTree();
  }
};
