// Domesday Realm page: regions, lords, bandit camps, the retinue roster, mercenaries and relations.
Object.assign(Views, {
  realm(host) {
    const w = D.world, page = UI.page('Realm', 'Regions, lords, bandit camps and your retinue. Changes apply at once and can be undone.');
    host.append(page); const body = page.body;
    const num = (path, val, label, fk) => h('input', { type: 'number', value: val, 'data-fk': fk, 'aria-label': label, onchange: e => D.set(path, +e.target.value, 'Set ' + label, { quiet: false }) });
    const jump = (label, anchor) => h('button', { class: 'small ghost', onclick: () => this.scrollTo(anchor) }, label);
    const bandits = w.squads.filter(q => q.type === 'Bandits'), retainers = (w.retinue || []).reduce((a, t) => a + t.units.length, 0);
    body.append(h('div', { class: 'toolbar' }, jump('Regions (' + w.regions.length + ')', 'regions'), jump('Lords (' + w.lords.length + ')', 'lords'), jump('Bandit camps (' + bandits.length + ')', 'bandit'), jump('Retinue (' + retainers + ')', 'retinue'), jump('Mercenaries', 'mercenary'), jump('Relations', 'relations')));

    // regions
    body.append(UI.section('Regions', UI.table(['Region', 'Held by', 'Rich in', 'Approval', 'Order', 'Wealth', 'Families', ''], w.regions.map(r => h('tr', null,
      h('td', null, h('input', { type: 'text', value: r.name.trim(), 'data-fk': 'rn' + r.i, 'aria-label': 'Region name', onchange: e => D.op({ type: 'renameRegion', i: r.i, name: e.target.value }) })),
      h('td', null, r.lord === w.meta.player ? h('span', { class: 'chip accent' }, 'You') : r.lord >= 0 ? D.lordName(r.lord) : h('span', { class: 'dim' }, 'Unclaimed')),
      h('td', null, h('div', { class: 'tags' }, r.tags.filter(t => t.startsWith('strength_')).map(t => { const k = t.slice(9); return h('span', { class: 'tag gold' }, RES[k] ? resBadge(k, false, 16) : null, RES[k] ? RES[k].label : k); }))),
      h('td', null, num(`savedRegions/${r.i}/Approval`, r.approval, 'approval of ' + r.name.trim(), 'ra' + r.i)),
      h('td', null, num(`savedRegions/${r.i}/publicOrder`, r.order, 'public order of ' + r.name.trim(), 'ro' + r.i)),
      h('td', null, num(`savedRegions/${r.i}/regionalWealth`, r.wealth, 'wealth of ' + r.name.trim(), 'rw' + r.i)),
      h('td', null, r.families || h('span', { class: 'dim' }, '–')),
      h('td', { class: 'right' }, h('button', { class: 'small', onclick: () => this.showOnMap({ kind: 'region', i: r.i }, 1300) }, icon('target', 14), 'Show on map')))))));

    // lords
    body.append(UI.section('Lords', h('div', { class: 'cards' }, ...w.lords.map(l => h('div', { class: 'card pad' },
      h('div', { class: 'row tight' }, h('span', { class: 'swatch big', style: { background: `rgb(${l.color})` } }),
        h('input', { type: 'text', class: 'title-input', value: l.name, 'data-fk': 'ln' + l.i, 'aria-label': 'Lord name', onchange: e => D.set(`savedLords/${l.i}/CustomName`, e.target.value, 'Rename lord', { quiet: false }) })),
      h('div', { class: 'card-sub' }, (l.i === w.meta.player ? 'You' : l.bandit ? 'Outlaw faction' : l.ai ? 'AI lord' : 'Lord') + (l.traits.length ? ' · ' + l.traits.map(t => t.replace(/_/g, ' ')).join(', ') : '')),
      UI.kv([
        ['Treasury', num(`savedLords/${l.i}/treasury`, l.treasury, 'treasury of ' + l.name, 'lt' + l.i)],
        ['Influence', num(`savedLords/${l.i}/influence`, l.influence, 'influence of ' + l.name, 'li' + l.i)],
        ['King’s favour', num(`savedLords/${l.i}/favour`, l.favour, 'favour of ' + l.name, 'lf' + l.i)],
        ['Quests', l.quests + ' active, ' + l.proposed + ' offered']
      ]),
      h('div', { class: 'card-foot' }, h('button', { class: 'small', onclick: () => this.openLedger('savedLords/' + l.i) }, icon('ledger', 14), 'Everything about this lord')))))));

    // bandit camps
    const cp = w.meta.camp;
    const campRows = bandits.map(q => [dist(q.x, q.y, cp[0], cp[1]), q]).sort((a, b) => a[0] - b[0]).map(([d, q]) => h('tr', null,
      h('td', null, h('span', { class: 'row tight' }, resBadge('Bandits', false, 20), D.regionName(q.region != null && q.region >= 0 ? q.region : Atlas.regionAt(q.x, q.y)))),
      h('td', null, UI.stepper(q.units, { min: 1, max: 200, label: 'Number of fighters', onChange: v => D.op({ type: 'setSquadSize', i: q.i, size: v }) })),
      h('td', null, fmt(m(d)) + ' m'),
      h('td', null, q.control || '–'),
      h('td', { class: 'right' }, h('span', { class: 'row tight end' },
        h('button', { class: 'small', onclick: () => this.showOnMap({ kind: 'squad', i: q.i }, 600) }, icon('target', 14), 'Show on map'),
        h('button', { class: 'small danger', 'aria-label': 'Delete camp', 'data-tip': 'Delete this camp', onclick: async () => { if (await D.ask('Delete bandit camp', 'Remove this camp and its ' + q.units + ' fighters from the save? You can undo it.', 'Delete', { danger: true })) D.op({ type: 'deleteSquad', i: q.i }); } }, icon('trash', 14))))));
    body.append(UI.section('Bandit camps',
      bandits.length ? UI.table(['Region', 'Fighters', 'From your camp', 'Stance', ''], campRows) : UI.empty('swords', 'No bandit camps', 'There are no outlaws on the map in this save.'),
      h('div', { class: 'row', style: { marginTop: '12px' } }, h('button', { onclick: () => { D.go('atlas'); Atlas.startPlacing('Bandits'); } }, icon('plus'), 'Add a camp on the map…'), h('span', { class: 'dim' }, 'Or right-click the map where it should go.'))));

    // retinue
    body.append(UI.section('Retinue', this.retinueEditor()));

    // mercenaries, relations
    body.append(UI.section('Mercenary companies', w.mercs.length ? UI.table(['Company', 'Hire cost', 'Arrives in (days)'], w.mercs.map((mc, i) => h('tr', null,
      h('td', null, mc.name.replace(/_/g, ' ')),
      h('td', null, num(`availableMercs/${i}/cost`, mc.cost, 'cost of ' + mc.name, 'mc' + i)),
      h('td', null, num(`availableMercs/${i}/arrivesIn`, mc.arrivesIn, 'arrival of ' + mc.name, 'ma' + i))))) : h('div', { class: 'help' }, 'None on offer.')));
    body.append(UI.section('Relations',
      w.relations.length ? h('div', { class: 'list plain' }, ...w.relations.map(r => h('div', { class: 'list-row static' }, h('span', { class: 'grow' }, D.lordName(r.a) + ' and ' + D.lordName(r.b)), h('span', { class: 'chip' + (/war/.test(r.tag) ? ' bad' : '') }, r.tag.replace(/_/g, ' '))))) : h('div', { class: 'help' }, 'None recorded.'),
      h('div', { class: 'row', style: { marginTop: '12px' } }, h('button', { class: 'small', onclick: () => this.openLedger('relationshipTags') }, icon('ledger', 14), 'Edit in the Ledger'))));
  },

  // ---------------- the retinue roster ----------------
  // region: only that region's retinue (omit for all). Returns an element that can be dropped into a page or a dialog.
  retinueEditor(region) {
    const w = D.world, box = h('div', { class: 'retinue' });
    if (!w.retinue) { box.append(UI.note('The Domesday program that is running is older than this page and does not report the retinue. Close its window and start Domesday again.', 'warn')); return box; }
    const groups = w.retinue.filter(t => region == null || t.region === region);
    if (!groups.length) { box.append(UI.empty('users', 'No retinue yet', 'Build a manor in the game and its lord’s retinue appears here.')); return box; }
    const live = this._liveRetinue || {}, gl = GameLink.st, connected = !!(gl && gl.alive);
    box.append(UI.note(['The game does not store combat experience in the save: it sets every retainer back to 5 when a save loads. Domesday keeps the values you set here and applies them through its game link mod whenever the game is running with that mod. ',
      h('a', { href: '#', onclick: e => { e.preventDefault(); GameLink.open(); } }, connected ? 'The game is connected now.' : gl && gl.modInstalled ? 'The mod is installed; the game is not running.' : gl && gl.found ? 'The mod is not installed.' : 'Open the game link.')]));
    const send = (body, quiet) => D.op(body, { quiet });
    for (const g of groups) {
      const all = { melee: h('input', { type: 'number', min: 0, max: 100, placeholder: '0–100', 'aria-label': 'Melee training for all' }), archery: h('input', { type: 'number', min: 0, max: 100, placeholder: '0–100', 'aria-label': 'Archery training for all' }), xp: h('input', { type: 'number', min: 0, max: 1000, placeholder: '5', 'aria-label': 'Experience for all' }) };
      const applyAll = async () => {
        const mv = all.melee.value, av = all.archery.value, xv = all.xp.value;
        if (mv === '' && av === '' && xv === '') { D.toast('Type a value in the “Set all” row first.'); return; }
        try {
          if (mv !== '' || av !== '') for (const u of g.units) { const b = { type: 'setUnit', i: u.i }; if (mv !== '') b.melee = +mv; if (av !== '') b.archery = +av; await D.api.post('/api/op', b); }
          if (xv !== '') { const values = {}; for (const u of g.units) values[u.i] = +xv; await D.api.post('/api/op', { type: 'setRetinueXp', values }); }
          D.toast('Applied to all ' + g.units.length + ' retainers', 'ok');
        } catch (e) { D.toast(D.friendly(e), 'err'); }
        await D.refresh();
      };
      const rows = g.units.map(u => {
        const lv = live[u.name];
        return h('tr', null,
          h('td', null, h('input', { type: 'text', value: u.name, 'data-fk': 'un' + u.i, 'aria-label': 'Name', onchange: e => send({ type: 'setUnit', i: u.i, name: e.target.value }, true) })),
          h('td', null, h('input', { type: 'number', min: 0, max: 100, step: 1, value: Math.round(u.melee * 10) / 10, 'data-fk': 'um' + u.i, 'aria-label': 'Melee training of ' + u.name, onchange: e => send({ type: 'setUnit', i: u.i, melee: +e.target.value }, true) })),
          h('td', null, h('input', { type: 'number', min: 0, max: 100, step: 1, value: Math.round(u.archery * 10) / 10, 'data-fk': 'ua' + u.i, 'aria-label': 'Archery training of ' + u.name, onchange: e => send({ type: 'setUnit', i: u.i, archery: +e.target.value }, true) })),
          h('td', null, h('input', { type: 'number', min: 0, max: 1000, step: 1, value: u.xp == null ? '' : u.xp, placeholder: '5 (game default)', 'data-fk': 'ux' + u.i, 'aria-label': 'Experience of ' + u.name, onchange: e => send({ type: 'setRetinueXp', values: { [u.i]: e.target.value === '' ? null : +e.target.value } }, false) })),
          h('td', { class: 'dim' }, lv ? fmt(lv.xp, 1) : '–'),
          h('td', { class: 'dim' }, u.days != null ? u.days + ' days' + (u.rallied === false ? ', not rallied' : '') : ''));
      });
      rows.push(h('tr', { class: 'setall' }, h('td', null, h('b', null, 'Set all')), h('td', null, all.melee), h('td', null, all.archery), h('td', null, all.xp), h('td', { colSpan: 2 }, h('button', { class: 'small', onclick: applyAll }, icon('check', 14), 'Apply to all'))));
      box.append(h('div', { class: 'retinue-group' },
        h('div', { class: 'row' }, icon('users', 18), h('b', null, (g.name || 'Retinue').replace(/_/g, ' ')), h('span', { class: 'dim' }, D.regionName(g.region) + ' · ' + g.units.length + (g.maxSize ? ' of ' + g.maxSize : '') + ' retainers'), h('span', { class: 'grow' }),
          h('button', { class: 'small', disabled: !connected, 'data-tip': connected ? 'Ask the running game what each retainer has right now' : 'Needs the game running with the game link mod', onclick: () => this.readLiveRetinue() }, icon('refresh', 14), 'Read from the game')),
        UI.table(['Name', 'Melee training', 'Archery training', 'Experience', 'In the game now', 'Served'], rows, 'compact retinue-table')));
    }
    box.append(h('p', { class: 'help' }, 'Melee training is the game’s own base for attack and defence: 2 is a newly hired retainer, and each point adds 2 to both. Archery training is not used by the game. (Both read from the game’s code.) Training runs from 0 to 100 here and is stored in the save. Experience is what the retinue panel in the game shows as a soldier’s veterancy; leave it empty to keep the game’s default.'));
    return box;
  },
  async readLiveRetinue() {
    try {
      const r = await D.api.post('/api/game/run', { cmd: 'retinue', args: {}, timeoutMs: 8000 });
      const res = r && r.result && typeof r.result === 'object' ? r.result : null;
      if (!r.ok || !res || !Array.isArray(res.units)) throw new Error(r.output || 'the game did not report its retinue');
      this._liveRetinue = {}; for (const u of res.units) this._liveRetinue[u.name] = u;
      D.toast('Read ' + res.units.length + ' retainers from the running game', 'ok');
      D.emit('world');
    } catch (e) { D.toast(D.friendly(e), 'err'); }
  },
  retinueDialog(region) {
    const holder = h('div');
    const fill = () => { const fk = document.activeElement && document.activeElement.getAttribute('data-fk'); holder.innerHTML = ''; holder.append(this.retinueEditor(region)); if (fk) { const el = holder.querySelector('[data-fk="' + fk + '"]'); if (el) el.focus(); } };
    fill(); this._retinueRefresh = fill;
    D.dialog({ title: region != null ? 'Retinue of ' + D.regionName(region) : 'Retinue', cls: 'wide', body: holder, onClose: () => { this._retinueRefresh = null; }, foot: [h('button', { class: 'primary', onclick: () => D.closeModal() }, 'Done')] });
  }
});
D.on('world', () => { if (Views._retinueRefresh && D.world) Views._retinueRefresh(); });
D.on('gamelink', () => { if (Views._retinueRefresh && D.world) Views._retinueRefresh(); });
