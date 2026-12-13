// Domesday UI kit: tooltips, context menus, popovers and a few small form controls.
const UI = {};

(() => {
  const layer = () => $('#layer');
  const place = (el, x, y) => { el.style.left = Math.round(x) + 'px'; el.style.top = Math.round(y) + 'px'; };
  // keep a floating box inside the window
  const fitInside = (el, x, y) => {
    const w = el.offsetWidth, hh = el.offsetHeight, vw = window.innerWidth, vh = window.innerHeight;
    place(el, clamp(x, 6, Math.max(6, vw - w - 6)), clamp(y, 6, Math.max(6, vh - hh - 6)));
  };

  // ---------- tooltips: any element with data-tip (and optionally data-key for its shortcut) ----------
  let tipEl = null, tipTimer = 0, tipFor = null;
  const hideTip = () => { clearTimeout(tipTimer); tipFor = null; if (tipEl) { tipEl.remove(); tipEl = null; } };
  const showTip = t => {
    if (!document.body.contains(t)) return;
    const text = t.getAttribute('data-tip'); if (!text) return;
    const key = t.getAttribute('data-key');
    tipEl = h('div', { class: 'tooltip', role: 'tooltip' }, h('span', null, text), key ? h('kbd', null, key) : null);
    layer().append(tipEl);
    const r = t.getBoundingClientRect(), side = t.getAttribute('data-tip-side') || 'bottom', w = tipEl.offsetWidth, hh = tipEl.offsetHeight, gap = 8;
    let x, y;
    if (side === 'right') { x = r.right + gap; y = r.top + r.height / 2 - hh / 2; }
    else if (side === 'left') { x = r.left - gap - w; y = r.top + r.height / 2 - hh / 2; }
    else if (side === 'top') { x = r.left + r.width / 2 - w / 2; y = r.top - gap - hh; }
    else { x = r.left + r.width / 2 - w / 2; y = r.bottom + gap; }
    if (y + hh > window.innerHeight - 4 && side === 'bottom') y = r.top - gap - hh;
    fitInside(tipEl, x, y);
  };
  document.addEventListener('mouseover', e => {
    const t = e.target.closest ? e.target.closest('[data-tip]') : null;
    if (t === tipFor) return;
    hideTip(); if (!t) return;
    tipFor = t; tipTimer = setTimeout(() => showTip(t), 350);
  });
  document.addEventListener('mousedown', hideTip, true);
  document.addEventListener('keydown', hideTip, true);
  window.addEventListener('blur', hideTip);
  UI.hideTip = hideTip;

  // ---------- context menu ----------
  // items: { label, icon | badge (node), key, hint, onClick, danger, disabled, checked, sub: [items], alt: { icon, tip, onClick } }
  //        { sep: true }   { header: 'text' }   { node: element }
  let openMenus = [];
  const closeFrom = depth => { while (openMenus.length > depth) openMenus.pop().remove(); };
  UI.closeMenu = () => { const was = openMenus.length > 0; closeFrom(0); return was; };
  UI.menuOpen = () => openMenus.length > 0;

  const buildMenu = (items, depth, title) => {
    const el = h('div', { class: 'menu', role: 'menu' });
    if (title) el.append(title.nodeType ? title : h('div', { class: 'menu-title' }, title));
    let subTimer = 0;
    for (const it of items) {
      if (!it) continue;
      if (it.sep) { el.append(h('div', { class: 'menu-sep' })); continue; }
      if (it.header) { el.append(h('div', { class: 'menu-label' }, it.header)); continue; }
      if (it.node) { el.append(it.node); continue; }
      const lead = it.badge || (it.checked != null ? (it.checked ? icon('check', 16) : h('span', { class: 'menu-ic' })) : it.icon ? icon(it.icon, 16) : h('span', { class: 'menu-ic' }));
      const main = h('button', { class: 'menu-item' + (it.danger ? ' danger' : ''), disabled: !!it.disabled, role: 'menuitem' },
        lead, h('span', { class: 'menu-text' }, it.label),
        it.hint ? h('span', { class: 'menu-hint' }, it.hint) : null,
        it.key ? h('kbd', null, it.key) : null,
        it.sub ? icon('chevronRight', 14, 'menu-more') : null);
      const openSub = () => {
        closeFrom(depth + 1);
        const sub = buildMenu(it.sub, depth + 1);
        layer().append(sub); openMenus.push(sub);
        const r = main.getBoundingClientRect(), w = sub.offsetWidth;
        const x = r.right + w + 4 > window.innerWidth ? r.left - w + 2 : r.right - 2;
        fitInside(sub, x, r.top - 5);
      };
      main.addEventListener('mouseenter', () => {
        clearTimeout(subTimer);
        subTimer = setTimeout(() => { if (it.sub) openSub(); else closeFrom(depth + 1); }, it.sub ? 120 : 220);
      });
      main.addEventListener('mouseleave', () => clearTimeout(subTimer));
      main.addEventListener('click', e => {
        e.stopPropagation();
        if (it.sub) { openSub(); return; }
        closeFrom(0);
        if (it.onClick) it.onClick();
      });
      if (it.alt) {
        const alt = h('button', { class: 'menu-alt', 'data-tip': it.alt.tip, 'data-tip-side': 'right', disabled: !!it.disabled, onclick: e => { e.stopPropagation(); closeFrom(0); it.alt.onClick(); } }, icon(it.alt.icon, 14), it.alt.label ? h('span', null, it.alt.label) : null);
        el.append(h('div', { class: 'menu-row' }, main, alt));
      } else el.append(main);
    }
    return el;
  };
  UI.menu = (items, opts = {}) => {
    closeFrom(0); hideTip();
    const el = buildMenu(items, 0, opts.title);
    if (opts.width) el.style.minWidth = opts.width + 'px';
    layer().append(el); openMenus.push(el);
    if (opts.anchor) {
      const r = opts.anchor.getBoundingClientRect();
      if (opts.side === 'right') fitInside(el, r.right + 6, r.top);
      else fitInside(el, r.left, r.bottom + 4);
    } else {
      // open below-right of the cursor; flip up or left when there is no room
      const w = el.offsetWidth, hh = el.offsetHeight;
      let x = opts.x, y = opts.y;
      if (x + w > window.innerWidth - 6) x = Math.max(6, x - w);
      if (y + hh > window.innerHeight - 6) y = Math.max(6, window.innerHeight - hh - 6);
      place(el, x, y);
    }
    return el;
  };
  document.addEventListener('mousedown', e => { if (openMenus.length && !e.target.closest('.menu')) closeFrom(0); }, true);
  document.addEventListener('wheel', e => { if (openMenus.length && !e.target.closest('.menu')) closeFrom(0); }, { capture: true, passive: true });
  window.addEventListener('blur', () => closeFrom(0));
  window.addEventListener('resize', () => closeFrom(0));

  // ---------- popover anchored to a button ----------
  let pop = null;
  UI.closePopover = () => {
    if (!pop) return false;
    pop.el.remove(); if (pop.anchor) pop.anchor.classList.remove('on');
    const fn = pop.onClose; pop = null; if (fn) fn();
    return true;
  };
  UI.popoverOpen = () => !!pop;
  UI.popover = (anchor, content, opts = {}) => {
    if (pop && pop.anchor === anchor) { UI.closePopover(); return null; }
    UI.closePopover(); hideTip();
    const el = h('div', { class: 'popover ' + (opts.cls || '') }, content);
    layer().append(el); anchor.classList.add('on');
    pop = { el, anchor, onClose: opts.onClose };
    const position = () => {
      const r = anchor.getBoundingClientRect(), w = el.offsetWidth, hh = el.offsetHeight;
      let x, y;
      if (opts.side === 'right') { x = r.right + 8; y = opts.align === 'end' ? r.bottom - hh : r.top; }
      else if (opts.side === 'top') { x = opts.align === 'end' ? r.right - w : r.left; y = r.top - hh - 8; }
      else { x = opts.align === 'end' ? r.right - w : r.left; y = r.bottom + 8; }
      fitInside(el, x, y);
    };
    position(); el.reposition = position;
    return el;
  };
  document.addEventListener('mousedown', e => {
    if (!pop) return;
    if (e.target.closest('.popover') || e.target.closest('.menu') || (pop.anchor && pop.anchor.contains(e.target))) return;
    UI.closePopover();
  }, true);
  window.addEventListener('resize', () => UI.closePopover());

  // Esc closes the innermost floating thing first; returns true if something was closed
  UI.escape = () => UI.closeMenu() || UI.closePopover();

  // ---------- small controls ----------
  UI.stepper = (value, opts = {}) => {
    const min = opts.min == null ? 0 : opts.min, max = opts.max == null ? 9999 : opts.max, step = opts.step || 1;
    const inp = h('input', { type: 'number', value, min, max, step, 'aria-label': opts.label || 'Value' });
    const commit = v => {
      v = clamp(Math.round(v / step) * step, min, max); inp.value = v;
      if (v !== value) { value = v; if (opts.onChange) opts.onChange(v); }
    };
    inp.onchange = () => { if (inp.value === '') inp.value = value; else commit(Number(inp.value)); };
    return h('span', { class: 'stepper' },
      h('button', { class: 'icon', 'aria-label': 'Decrease', onclick: () => commit(value - step) }, icon('minus', 14)),
      inp,
      h('button', { class: 'icon', 'aria-label': 'Increase', onclick: () => commit(value + step) }, icon('plus', 14)),
      opts.unit ? h('span', { class: 'unit' }, opts.unit) : null);
  };
  // options: [[value, label, tip?], ...]
  UI.segmented = (options, value, onChange, opts = {}) => {
    const el = h('div', { class: 'seg' + (opts.cls ? ' ' + opts.cls : ''), role: 'radiogroup' });
    for (const [v, label, tip, disabled] of options) {
      el.append(h('button', {
        class: v === value ? 'on' : '', role: 'radio', 'aria-checked': v === value, disabled: !!disabled, 'data-tip': tip || null,
        onclick: e => { el.querySelectorAll('button').forEach(b => b.classList.remove('on')); e.currentTarget.classList.add('on'); onChange(v); }
      }, label));
    }
    return el;
  };
  UI.check = (label, checked, onChange, opts = {}) => h('label', { class: 'check' + (opts.cls ? ' ' + opts.cls : ''), 'data-tip': opts.tip || null, 'data-tip-side': opts.tipSide || null },
    h('input', { type: 'checkbox', checked: !!checked, disabled: !!opts.disabled, onchange: e => onChange(e.target.checked) }), h('span', null, label));
  UI.iconBtn = (name, tip, onClick, opts = {}) => h('button', {
    class: 'icon ' + (opts.cls || 'ghost'), 'data-tip': tip, 'data-key': opts.key || null, 'data-tip-side': opts.tipSide || null, 'aria-label': tip, disabled: !!opts.disabled, onclick: onClick
  }, icon(name, opts.size || 16));
  UI.empty = (iconName, title, text, action) => h('div', { class: 'empty' }, icon(iconName, 28), h('div', { class: 'empty-title' }, title), text ? h('div', { class: 'empty-text' }, text) : null, action || null);
  UI.spinner = text => h('div', { class: 'loading' }, h('span', { class: 'spin' }), text || 'Loading…');
  UI.note = (text, kind) => h('div', { class: 'note ' + (kind || '') }, icon(kind === 'warn' || kind === 'bad' ? 'warning' : 'info', 16), h('div', null, text));
  // a page: title, one-line subtitle, optional actions on the right
  // returns the scrolling page element; put content into its .body
  UI.page = (title, subtitle, actions) => {
    const body = h('div', { class: 'page-in' },
      h('header', { class: 'page-head' }, h('div', null, h('h1', null, title), h('p', { class: 'sub' }, subtitle)), actions ? h('div', { class: 'row' }, actions) : null));
    const page = h('div', { class: 'page' }, body); page.body = body;
    return page;
  };
  // a titled block on a page; `anchor` lets other views scroll to it
  UI.section = (title, ...kids) => h('section', { class: 'sec', 'data-anchor': typeof title === 'string' ? title.toLowerCase().split(' ')[0] : null }, title ? h('h2', null, title) : null, kids);
  UI.table = (heads, rows, cls) => h('div', { class: 'table-wrap' }, h('table', { class: 'tbl ' + (cls || '') }, h('thead', null, h('tr', null, heads.map(t => h('th', null, t)))), h('tbody', null, rows)));
  UI.kv = rows => h('div', { class: 'kv' }, rows.filter(Boolean).flatMap(([k, v]) => [h('label', null, k), h('div', null, v)]));
})();
