// Domesday dialogs: compose, re-roll, names for numbers, save to game, and the command palette.
Object.assign(Views, {
  composeDialog() {
    const form = this.composeForm();
    D.dialog({
      title: 'Compose home region', cls: 'wide',
      lead: 'Choose what your region should hold. Domesday places each resource near your camp on the poorest soil it can find, so the best land stays free for fields.',
      body: form,
      foot: [h('button', { onclick: () => D.closeModal() }, 'Cancel'), h('button', {
        class: 'primary', onclick: async () => {
          D.closeModal();
          await D.run(() => D.api.post('/api/compose', form.value()));
          if (D.view !== 'atlas') D.go('atlas');
          Atlas.goHome();
          const issues = Atlas.audit();
          if (issues.length) D.toast(issues.length + (issues.length === 1 ? ' resource sits' : ' resources sit') + ' on a road or in water. See “Placement warnings” in the panel on the right.', 'err');
        }
      }, icon('foundry'), 'Compose')]
    });
  },
  reshuffleDialog() {
    const seed = h('input', { type: 'number', value: Math.floor(Math.random() * 9000) + 1 }); let rich = false;
    D.dialog({
      title: 'Re-roll resource sites', cls: 'narrow',
      lead: 'Moves every resource in every region to a different site, drawn from places the game has used on this map across all your saves of it. The same seed always gives the same roll.',
      body: UI.kv([['Seed', seed], ['Rich resources', UI.check('Also re-roll which two resources are rich in each region', false, v => { rich = v; })]]),
      foot: [h('button', { onclick: () => D.closeModal() }, 'Cancel'), h('button', { class: 'primary', onclick: () => { D.closeModal(); D.op({ type: 'reshuffle', seed: +seed.value, crowns: rich }); } }, icon('dice'), 'Re-roll')]
    });
  },
  rosetta() {
    const L = D.labels, crops = [2, 1, 0].map(c => h('input', { type: 'text', value: L.crops[c], onchange: e => { L.crops[c] = e.target.value; } }));
    const table = (obj, title) => {
      const holder = h('div');
      const draw = () => {
        holder.innerHTML = '';
        const nk = h('input', { type: 'number', class: 'narrow', placeholder: 'No.' }), nv = h('input', { type: 'text', placeholder: 'Name' });
        holder.append(UI.table(['No.', title], [
          ...Object.keys(obj).sort((a, b) => a - b).map(k => h('tr', null, h('td', { class: 'dim' }, k), h('td', null, h('input', { type: 'text', value: obj[k], onchange: e => { if (e.target.value) obj[k] = e.target.value; else delete obj[k]; } })))),
          h('tr', null, h('td', null, nk), h('td', null, h('span', { class: 'row tight' }, nv, h('button', { class: 'small', onclick: () => { if (nk.value && nv.value) { obj[nk.value] = nv.value; draw(); } } }, 'Add'))))], 'compact'));
      };
      draw(); return holder;
    };
    const sw = c => h('span', { class: 'row tight' }, h('span', { class: 'swatch', style: { background: `rgb(${CROP_COL[c]})` } }), ['Blue layer', 'Green layer', 'Red layer'][c]);
    D.dialog({
      title: 'Names for numbers', cls: 'wide',
      lead: 'The save stores crops, goods and buildings as bare numbers. These are the names Domesday shows for them. Those marked (?) are guesses; correct them as you confirm them in the game.',
      body: [h('h3', null, 'Soil layers'), UI.kv([[sw(2), crops[0]], [sw(1), crops[1]], [sw(0), crops[2]]]),
      h('p', { class: 'help' }, 'To check: open the fertility overlay in the game for one crop and compare its bright patches with each layer here.'),
      h('div', { class: 'two-col' }, h('div', null, h('h3', null, 'Goods'), table(L.goods, 'Good')), h('div', null, h('h3', null, 'Buildings'), table(L.buildings, 'Building')))],
      foot: [h('button', { onclick: () => D.closeModal() }, 'Cancel'), h('button', { class: 'primary', onclick: () => { D.saveLabels(); D.closeModal(); if (Atlas.mounted) { Atlas.legend(); Atlas.inspect(); } D.toast('Names saved', 'ok'); } }, 'Save names')]
    });
  },

  // ---------------- save to game ----------------
  async exportDialog() {
    if (!D.world) return;
    const w = D.world; let lib, j;
    try { lib = await D.api.get('/api/library'); j = await D.api.get('/api/journal'); } catch (e) { D.toast(D.friendly(e), 'err'); return; }
    const exists = lib.slots.some(s => s.slot === w.meta.slot);
    const name = h('input', { type: 'text', value: w.meta.saveName, style: { width: '100%' } });
    let target = exists ? lib.nextSlot : w.meta.slot, overwrite = false, stamp = true, touch = true, saved = false;
    const result = h('div');
    const choice = exists
      ? h('div', { class: 'stack' },
        h('label', { class: 'check' }, h('input', { type: 'radio', name: 'tg', checked: true, onchange: () => { target = lib.nextSlot; overwrite = false; } }), h('span', null, 'A new slot (', h('b', null, lib.nextSlot), '), leaving the original untouched')),
        h('label', { class: 'check' }, h('input', { type: 'radio', name: 'tg', onchange: () => { target = w.meta.slot; overwrite = true; } }), h('span', null, 'Overwrite ', h('b', null, w.meta.slot), ' (a backup is kept)')))
      : h('span', null, 'New slot ', h('b', null, w.meta.slot));
    const go = h('button', {
      class: 'primary', onclick: async () => {
        if (saved) { D.closeModal(); return; }     // after a save the button reads "Done"
        go.disabled = true; result.innerHTML = ''; result.append(UI.spinner('Writing and checking the save…'));
        try {
          const r = await D.api.post('/api/export', { slot: target, name: name.value, overwrite, touchDate: touch, png: stamp ? Atlas.poster() : null });
          result.innerHTML = '';
          result.append(UI.note([h('b', null, 'Saved to ' + r.slot + '. '), 'It was read back byte for byte before and after compression (' + fmt(r.fileBytes / 1048576, 2) + ' MB on disk). Load “' + r.name + '” from the game’s menu.' + (r.backup ? ' The previous files were backed up to ' + r.backup + '.' : '')], 'ok'));
          await D.refresh();
          // done: the choices above no longer describe the save folder, so the button becomes a way out
          saved = true; go.textContent = 'Done';
        } catch (e) { result.innerHTML = ''; result.append(UI.note(D.friendly(e), 'bad')); }
        go.disabled = false;
      }
    }, icon('save'), 'Save to game');
    D.dialog({
      title: 'Save to game',
      lead: 'Writes this save into your Manor Lords save folder, where the game’s load menu will find it.',
      body: [UI.kv([
        ['Name in the load menu', name], ['Save as', choice],
        ['Picture', UI.check('Replace the save’s picture with a map of the area around your camp', true, v => { stamp = v; })],
        ['Timestamp', UI.check('Mark it as saved now, so it sorts first in the load menu', true, v => { touch = v; })]]),
      h('h3', null, j.done.length + (j.done.length === 1 ? ' change' : ' changes') + ' since it was opened'),
      h('div', { class: 'journal' }, ...(j.done.length ? j.done.map(t => h('div', null, h('span', { class: 'dim' }, t.when), h('span', null, t.desc))) : [h('div', { class: 'dim' }, 'No changes yet; this writes a faithful copy.')])),
        result],
      foot: [h('button', { onclick: () => D.closeModal() }, 'Close'), go]
    });
  },

  // ---------------- command palette ----------------
  palette() {
    const w = D.world, inp = h('input', { type: 'text', placeholder: 'Search pages, actions, regions, resources and values…', 'data-autofocus': '', 'aria-label': 'Search' });
    const list = h('div', { class: 'pal-list', role: 'listbox' });
    let active = 0, shown = [], timer, seq = 0;
    const go = v => () => D.go(v);
    const items = [
      ['Go to', 'Library', 'library', go('library')], ['Go to', 'Foundry: make a new start', 'foundry', go('foundry')], ['Go to', 'Mod: see and tune the mod in the running game', 'sliders', go('mod')],
      ['Actions', 'Game link: connect to the running game', 'plug', () => GameLink.open()], ['Actions', 'Names for numbers', 'pencil', () => this.rosetta()]
    ];
    if (w) {
      items.unshift(['Go to', 'Atlas: the map', 'map', go('atlas')], ['Go to', 'Realm: regions, lords, bandits, retinue', 'realm', go('realm')], ['Go to', 'Rules & Calendar: set the date', 'calendar', go('rules')],
        ['Go to', 'Chronicle: quests and letters', 'chronicle', go('chronicle')], ['Go to', 'Survey: compare regions', 'survey', go('survey')], ['Go to', 'Ledger: every value in the save', 'ledger', () => this.openLedger('')]);
      items.push(['Actions', 'Save to game…', 'save', () => this.exportDialog()], ['Actions', 'Undo', 'undo', D.undo], ['Actions', 'Redo', 'redo', D.redo],
        ['Actions', 'Compose home region…', 'foundry', () => { D.go('atlas'); this.composeDialog(); }], ['Actions', 'Re-roll resource sites…', 'dice', () => this.reshuffleDialog()], ['Actions', 'Re-roll soil…', 'dice', () => { D.go('atlas'); SoilRoll.open(); }],
        ['Actions', 'Edit the retinue…', 'users', () => this.retinueDialog()], ['Actions', 'Add a bandit camp on the map', 'swords', () => { D.go('atlas'); Atlas.startPlacing('Bandits'); }],
        ['Map', 'Go to your camp', 'camp', () => { D.go('atlas'); Atlas.goHome(); }], ['Map', 'Show the whole map', 'fit', () => { D.go('atlas'); Atlas.fit(); Atlas.draw(); }],
        ['Map', 'Layers and base map', 'layers', () => { D.go('atlas'); Atlas.toggleLayers(); }], ['Map', 'Soil brush', 'brush', () => { D.go('atlas'); Atlas.setTool('brush'); }],
        ['Map', 'Field check', 'field', () => { D.go('atlas'); Atlas.setTool('field'); }], ['Map', 'Measure a distance', 'ruler', () => { D.go('atlas'); Atlas.setTool('measure'); }]);
      for (const t of RES_ORDER) items.push(['Add to the map', 'Add ' + resLabel(t).toLowerCase(), RES[t].icon, () => { D.go('atlas'); Atlas.startPlacing(t, false); }]);
      for (const r of w.regions) items.push(['Regions', r.name.trim(), 'flag', () => this.showOnMap({ kind: 'region', i: r.i }, 1300)]);
      for (const n of w.nodes) items.push(['Resources', nodeName(n) + ' in ' + D.regionName(n.region), RES[n.type] ? RES[n.type].icon : 'help', () => this.showOnMap({ kind: 'node', i: n.i }, 500)]);
      w.squads.filter(q => q.type === 'Bandits').forEach(q => items.push(['Bandit camps', 'Bandit camp, ' + q.units + ' fighters', 'swords', () => this.showOnMap({ kind: 'squad', i: q.i }, 600)]));
    }
    const mark = () => { [...list.querySelectorAll('.pal-item')].forEach((el, i) => { el.classList.toggle('on', i === active); if (i === active) el.scrollIntoView({ block: 'nearest' }); }); };
    const render = extra => {
      const k = inp.value.trim().toLowerCase(), words = k.split(/\s+/).filter(Boolean);
      const match = items.filter(a => !words.length || words.every(wd => (a[0] + ' ' + a[1]).toLowerCase().includes(wd)));
      shown = (k ? match : match.filter(a => a[0] === 'Go to' || a[0] === 'Actions' || a[0] === 'Map')).slice(0, 40).concat(extra || []);
      list.innerHTML = ''; active = clamp(active, 0, Math.max(0, shown.length - 1));
      if (!shown.length) { list.append(h('div', { class: 'pal-empty' }, 'Nothing matches “' + inp.value + '”.')); return; }
      let group = null;
      shown.forEach((a, i) => {
        if (a[0] !== group) { group = a[0]; list.append(h('div', { class: 'pal-group' }, group)); }
        list.append(h('button', { class: 'pal-item', role: 'option', onmousemove: () => { if (active !== i) { active = i; mark(); } }, onclick: () => { D.closeModal(); a[3](); } }, icon(a[2], 16), h('span', { class: 'grow' }, a[1]), a[4] ? h('span', { class: 'dim' }, a[4]) : null));
      });
      mark();
    };
    const search = () => {
      active = 0; render();
      const k = inp.value.trim(); clearTimeout(timer);
      if (!w || k.length < 2) return;
      const mine = ++seq;
      timer = setTimeout(async () => {
        try {
          const r = await D.api.get('/api/search?q=' + encodeURIComponent(k)); if (mine !== seq) return;
          render(r.hits.slice(0, 30).map(ht => ['Values in the save', ht.path, 'ledger', () => { const p = ht.path.split('/'); p.pop(); this.openLedger(p.join('/')); }, ht.type]));
        } catch (e) { }
      }, 180);
    };
    inp.oninput = search;
    inp.onkeydown = e => {
      if (e.key === 'ArrowDown') { e.preventDefault(); active = Math.min(shown.length - 1, active + 1); mark(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); active = Math.max(0, active - 1); mark(); }
      else if (e.key === 'Enter' && shown[active]) { e.preventDefault(); const a = shown[active]; D.closeModal(); a[3](); }
    };
    D.modal(h('div', { class: 'dlg pal', role: 'dialog', 'aria-label': 'Search' },
      h('div', { class: 'pal-input' }, icon('search', 18), inp, h('kbd', null, 'Esc')), list,
      h('div', { class: 'pal-foot' }, h('span', null, h('kbd', null, icon('chevronUp', 11)), h('kbd', null, icon('chevronDown', 11)), ' to move'), h('span', null, h('kbd', null, 'Enter'), ' to run'))));
    render();
  }
});
