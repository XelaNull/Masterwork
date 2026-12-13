// Domesday shell: navigation rail, top bar, keyboard shortcuts, start-up.
// [view, icon, name, what it is for, needs an open save]
const RAIL = [
  ['library', 'library', 'Library', 'Your saves', false],
  ['foundry', 'foundry', 'Foundry', 'Make a new start', false],
  null,
  ['atlas', 'map', 'Atlas', 'The map', true],
  ['realm', 'realm', 'Realm', 'Regions, lords, bandits, retinue', true],
  ['rules', 'calendar', 'Rules & Calendar', 'Date, weather, game rules', true],
  ['chronicle', 'chronicle', 'Chronicle', 'Quests and letters', true],
  ['survey', 'survey', 'Survey', 'Compare the regions’ farmland', true],
  ['ledger', 'ledger', 'Ledger', 'Every value in the save', true],
  null,
  ['mod', 'sliders', 'Mod', 'See and tune the mod in the running game', false],
  ['annals', 'annals', 'Annals', 'The town over time, as the mod recorded it', false]
];

D.go = view => {
  if (!D.world && RAIL.some(r => r && r[0] === view && r[4])) view = 'library';
  const main = $('#main'), same = D.view === view, old = main.querySelector('.page');
  const scroll = same && old ? old.scrollTop : 0, fk = same && document.activeElement ? document.activeElement.getAttribute('data-fk') : null;
  D.view = view; UI.escape();
  document.querySelectorAll('#rail button[data-view]').forEach(b => { b.classList.toggle('on', b.dataset.view === view); b.setAttribute('aria-current', b.dataset.view === view ? 'page' : 'false'); });
  main.querySelectorAll('.page').forEach(p => p.remove());
  if (view === 'atlas') {
    if (!Atlas.mounted) { Atlas.mount(main); Atlas.onGrid(); Atlas.onTerrain(); Atlas.onWorld(); }
    $('#atlas').classList.remove('hidden'); Atlas.resize(); Atlas.inspect(); return;
  }
  if ($('#atlas')) $('#atlas').classList.add('hidden');
  Views[view](main);
  // a page redrawn after an edit keeps its place and the field being edited
  const page = main.querySelector('.page');
  if (page && same) { page.scrollTop = scroll; if (fk) { const el = page.querySelector('[data-fk="' + fk + '"]'); if (el) el.focus(); } }
};

function drawRail() {
  const rail = $('#rail'); rail.innerHTML = '';
  for (const r of RAIL) {
    if (!r) { rail.append(h('div', { class: 'rail-sep' })); continue; }
    const off = r[4] && !D.world;
    rail.append(h('button', {
      'data-view': r[0], disabled: off, class: D.view === r[0] ? 'on' : '', 'data-tip': off ? r[2] + ': open a save first' : r[2] + ': ' + r[3], 'data-tip-side': 'right', onclick: () => D.go(r[0])
    }, icon(r[1], 18), h('span', { class: 'rail-text' }, h('span', { class: 'rail-name' }, r[2]), h('span', { class: 'rail-sub' }, r[3]))));
  }
  rail.append(h('div', { class: 'rail-foot' }, 'Runs only on this computer. Your saves are never overwritten unless you ask.'));
}
function drawHeader() {
  const c = $('#doc'); c.innerHTML = ''; const w = D.world, meta = D.status && D.status.meta;
  if (w) put(c,
    h('span', { class: 'doc-name', title: w.meta.slot }, w.meta.saveName || w.meta.slot),
    h('span', { class: 'chip hide-narrow' }, D.levelName(w.meta.level)),
    h('button', { class: 'chip link hide-narrow', 'data-tip': 'Change the date', onclick: () => D.go('rules') }, D.dateText(w.meta.day, w.meta.year)),
    w.meta.dirty ? h('span', { class: 'chip warn', 'data-tip': 'Changes that are not saved to the game yet' }, h('i', { class: 'dot' }), h('span', { class: 'hide-narrow' }, 'Unsaved changes')) : null);
  else c.append(h('span', { class: 'dim hide-narrow' }, 'No save open'));
  const u = $('#btnUndo'), r = $('#btnRedo');
  u.disabled = !w || !w.meta.undo; r.disabled = !w || !w.meta.redo; $('#btnExport').disabled = !w;
  u.setAttribute('data-tip', meta && meta.lastUndo ? 'Undo: ' + meta.lastUndo : 'Undo');
  r.setAttribute('data-tip', meta && meta.lastRedo ? 'Redo: ' + meta.lastRedo : 'Redo');
}
D.on('world', () => { drawRail(); drawHeader(); if (D.world && ['realm', 'survey'].includes(D.view)) D.go(D.view); });

// static parts of the top bar
(() => {
  $('#btnUndo').append(icon('undo', 18)); $('#btnRedo').append(icon('redo', 18));
  $('#btnPalette').prepend(icon('search', 16)); $('#btnExport').prepend(icon('save', 16));
  $('#btnUndo').onclick = D.undo; $('#btnRedo').onclick = D.redo;
  $('#btnPalette').onclick = () => Views.palette();
  $('#btnExport').onclick = () => Views.exportDialog();
  $('#btnLink').onclick = () => GameLink.open();
  $('.brand').onclick = e => { e.preventDefault(); D.go(D.world ? 'atlas' : 'library'); };
})();

window.addEventListener('keydown', e => {
  const tag = document.activeElement ? document.activeElement.tagName : '', typing = /INPUT|TEXTAREA|SELECT/.test(tag), mod = e.ctrlKey || e.metaKey, k = e.key.toLowerCase();
  if (mod && k === 'k') { e.preventDefault(); Views.palette(); return; }
  if (e.key === 'Escape') {
    if (UI.escape()) return;
    if (D.closeModal()) return;
    if (typing) { document.activeElement.blur(); return; }
    if (D.view === 'atlas' && Atlas.mounted) { Atlas.measureLive = false; if (!Atlas.cancelModes() && Atlas.sel) Atlas.select(null); }
    return;
  }
  if (typing || D.modalOpen()) return;
  if (mod && k === 'z') { e.preventDefault(); e.shiftKey ? D.redo() : D.undo(); return; }
  if (mod && k === 'y') { e.preventDefault(); D.redo(); return; }
  if (D.view !== 'atlas' || mod || e.altKey || !Atlas.mounted || !D.world) return;
  if (k === ' ') { if (!Atlas.space) { Atlas.space = true; Atlas.setCursor(); } e.preventDefault(); return; }
  const tools = { v: 'select', h: 'hand', a: 'add', b: 'brush', f: 'field', m: 'measure', r: 'road' };
  if (tools[k]) Atlas.setTool(tools[k]);
  else if (k === 'c') Atlas.goHome();
  else if (k === '0') { Atlas.fit(); Atlas.draw(); }
  else if (k === '+' || k === '=') Atlas.zoomBy(1.5);
  else if (k === '-' || k === '_') Atlas.zoomBy(1 / 1.5);
  else if (k === 'l') Atlas.toggleLayers();
  else if (k === 'i') Atlas.showInspector(!Atlas.inspOpen());
  else if (k === 'delete' || k === 'backspace') { e.preventDefault(); Atlas.deleteSelection(); }
});
window.addEventListener('keyup', e => { if (e.key === ' ' && Atlas.space) { Atlas.space = false; Atlas.setCursor(); } });
window.addEventListener('beforeunload', e => { if (D.world && D.world.meta.dirty) { e.preventDefault(); e.returnValue = ''; } });

(async () => {
  drawRail(); drawHeader(); GameLink.renderPill();
  await D.loadLabels();
  try { await D.refresh({ grid: true, terrain: true }); }
  catch (e) { D.toast('Cannot reach the Domesday program: ' + e.message + '. Is its window still open?', 'err'); }
  drawRail(); drawHeader();
  D.go(D.world ? 'atlas' : 'library');
  if (D.world && Atlas.mounted) { Atlas.fit(); Atlas.draw(); }
  GameLink.poll();
})();
