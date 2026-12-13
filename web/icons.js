// Domesday icons: one hand-drawn set on a 24 x 24 grid, a single stroke weight, round caps and joins.
// Every icon is plain SVG path data, so the same definition is used in the page (inline SVG)
// and on the map canvas (Path2D).
const Icons = (() => {
  // helpers that write circles and rounded rectangles as path data
  const C = (cx, cy, r) => `M${cx - r} ${cy}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0`;
  const R = (x, y, w, hh, r) => r
    ? `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${hh - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a${r} ${r} 0 0 1 ${-r} ${-r}v${-(hh - 2 * r)}a${r} ${r} 0 0 1 ${r} ${-r}Z`
    : `M${x} ${y}h${w}v${hh}h${-w}Z`;

  const P = {
    // ---- navigation ----
    library: R(3, 3, 7.5, 7.5, 1.5) + R(13.5, 3, 7.5, 7.5, 1.5) + R(3, 13.5, 7.5, 7.5, 1.5) + R(13.5, 13.5, 7.5, 7.5, 1.5),
    foundry: 'M4 20 15 9M17.5 3v4M15.5 5h4M20 11.5v3M18.5 13h3M8.5 3.5v3M7 5h3',
    map: 'M9 4 3 6.5V20l6-2.5 6 2.5 6-2.5V4l-6 2.5ZM9 4v13.5M15 6.5V20',
    realm: 'M5 21V10L3.5 8.5V4h3v2h3V4h5v2h3V4h3v4.5L19 10v11ZM10 21v-4.5a2 2 0 0 1 4 0V21',
    calendar: R(3, 5, 18, 16, 2) + 'M3 10h18M8 3v4M16 3v4',
    chronicle: 'M12 6.5C10 5 7 4.5 4 5v13.5c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V5c-3-.5-6 0-8 1.5ZM12 6.5V20',
    survey: 'M3 20.5h18M6 20.5v-7M12 20.5V5M18 20.5V10',
    ledger: 'M4 6h1.5M9 6h11M4 12h1.5M9 12h11M4 18h1.5M9 18h11',
    annals: 'M3.5 3.5v17h17M7 15.5l4-4.5 3 2.5 5.5-6.5',

    // ---- top bar ----
    undo: 'M9 14 4 9l5-5M4 9h10.5a5.5 5.5 0 0 1 0 11H11',
    redo: 'M15 14l5-5-5-5M20 9H9.5a5.5 5.5 0 0 0 0 11H13',
    search: C(11, 11, 7) + 'M21 21l-4.3-4.3',
    save: 'M12 3v12M7 10l5 5 5-5M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2',
    plug: 'M9 2.5v5M15 2.5v5M6 7.5h12V11a6 6 0 0 1-12 0ZM12 17v4.5',

    // ---- map tools ----
    cursor: 'M5 3.5l5.2 15.5 2.3-6.7 6.7-2.3Z',
    pan: 'M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3',
    add: C(12, 12, 9) + 'M12 8v8M8 12h8',
    brush: 'M12.5 11.5l8-8M13 11c1.7 1.7 1.7 4.3 0 6-2 2-5.5 2.500-9.500 1.5 2.500-1 1.800-3.700 3.500-5.500s4.300-3.700 6-2Z',
    field: R(3.5, 3.5, 17, 17, 2) + 'M3.5 12 12 3.5M3.5 20.5l17-17M12 20.5l8.5-8.5',
    ruler: 'M2.800 16.200 16.200 2.800l5 5L7.800 21.200ZM6.500 12.500l2 2M9.500 9.500l2.500 2.500M12.500 6.500l2 2',
    road: 'M8 21 10.500 3M16 21 13.500 3M12 4.500V7M12 10.500v3M12 17v3',
    layers: 'M12 3 3 7.5l9 4.5 9-4.5ZM3 12l9 4.5 9-4.5M3 16.500l9 4.500 9-4.500',
    fit: 'M4 9V5.5A1.5 1.5 0 0 1 5.5 4H9M15 4h3.5A1.5 1.5 0 0 1 20 5.5V9M20 15v3.5a1.5 1.5 0 0 1-1.5 1.5H15M9 20H5.5A1.5 1.5 0 0 1 4 18.5V15',
    target: C(12, 12, 7) + 'M12 2v4M12 18v4M2 12h4M18 12h4' + C(12, 12, 1),
    panel: R(3, 4, 18, 16, 2) + 'M15 4v16',

    // ---- actions ----
    plus: 'M12 5v14M5 12h14',
    minus: 'M5 12h14',
    close: 'M6 6l12 12M18 6 6 18',
    check: 'M5 12.500l4.500 4.500L19 7.500',
    chevronDown: 'M6 9l6 6 6-6',
    chevronUp: 'M6 15l6-6 6 6',
    chevronRight: 'M9 6l6 6-6 6',
    trash: 'M4 7h16M9 7V4.500h6V7M6.500 7l.800 13h9.400l.800-13M10 11v5.500M14 11v5.500',
    copy: R(8.5, 8.5, 12, 12, 2) + 'M15.500 8.500v-3a2 2 0 0 0-2-2h-8a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h3',
    swap: 'M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4',
    resize: 'M4 12h16M8 8l-4 4 4 4M16 8l4 4-4 4',
    pencil: 'M4 20l1-4.500L16.500 4 20 7.500 8.500 19ZM14 6.500l3.500 3.500',
    open: 'M14 4h6v6M20 4l-9 9M18 14v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4',
    refresh: 'M20 11A8 8 0 0 0 5.500 6.500L4 8.500M4 4v4.500h4.500M4 13a8 8 0 0 0 14.500 4.500L20 15.500M20 20v-4.500h-4.500',
    folder: 'M3 7a2 2 0 0 1 2-2h4l2 2.500h8a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z',
    eye: 'M2 12s3.600-7 10-7 10 7 10 7-3.600 7-10 7S2 12 2 12Z' + C(12, 12, 3),
    info: C(12, 12, 9) + 'M12 11v6M12 7.500v.5',
    help: C(12, 12, 9) + 'M9.500 9.500a2.500 2.500 0 1 1 3.700 2.200c-.800.400-1.200 1-1.200 1.800M12 17v.5',
    warning: 'M12 3.500 2.500 20h19ZM12 10v4.500M12 17v.5',
    sliders: 'M4 7h9.500M18.500 7H20M4 17h1.500M10.500 17H20' + C(16, 7, 2.5) + C(8, 17, 2.5),
    image: R(3, 4, 18, 16, 2) + C(8.5, 9.5, 1.5) + 'M21 15.500l-5-5L6 20',
    camera: 'M4 8.500a2 2 0 0 1 2-2h2.200L9.700 4h4.600l1.500 2.500H18a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2Z' + C(12, 12.5, 3.5),
    dice: R(4, 4, 16, 16, 3) + C(9, 9, .6) + C(15, 15, .6) + C(15, 9, .6) + C(9, 15, .6),
    grid: R(4, 4, 16, 16, 1.5) + 'M4 12h16M12 4v16',

    // ---- things on the map ----
    crown: 'M3.500 8 5 18h14l1.500-10-5 4L12 5.500 8.500 12Z',
    camp: 'M12 5 3 20h18ZM12 5l-1.500-2.500M12 5l1.500-2.500M12 12.500 8.500 20M12 12.500 15.500 20',
    house: 'M3.500 11.500 12 4l8.500 7.500M6 9.500V20h12V9.500M10 20v-5h4v5',
    swords: 'M4 4l11.500 11.500M12 18l6-6M16 16l4 4M20 4 8.500 15.500M6 12l6 6M8 16l-4 4',
    users: C(9, 8, 3.5) + 'M2.500 20a6.500 6.500 0 0 1 13 0M16 4.700a3.500 3.500 0 0 1 0 6.600M18 13.900a6.500 6.500 0 0 1 3.500 6.100',
    person: C(12, 8, 4) + 'M4.500 20.500a7.500 7.500 0 0 1 15 0',
    shield: 'M12 3l8 3v6c0 4.500-3.200 8-8 9.500C7.200 20 4 16.500 4 12V6Z',
    flag: 'M5 21V4M5 4h12l-2.500 4.500L17 13H5',
    drop: 'M12 3.500c3 3.800 6 6.900 6 10.500a6 6 0 0 1-12 0c0-3.600 3-6.700 6-10.500Z',

    // ---- resources ----
    clay: 'M8.500 4h7M9.500 4c0 3-4 4.500-4 9.500a6.500 6.500 0 0 0 13 0c0-5-4-6.500-4-9.500',
    stone: 'M3.500 17 6 9.500 11.500 5 18 7.500l2.500 7-3 5h-11ZM11.500 5 13 11.500l7.500 3',
    iron: 'M7.500 9.500h9l3.500 9H4ZM7.500 9.500 9 5.500h6l1.500 4',
    salt: 'M12 3l7.500 4.500v9L12 21l-7.500-4.500v-9ZM12 12l7.500-4.500M12 12v9M12 12 4.500 7.500',
    berries: C(8, 15.5, 3.5) + C(16, 15.5, 3.5) + C(12, 9.5, 3.5) + 'M12 6c0-1.500.800-2.500 2.500-3',
    mushrooms: 'M3.500 12.500a8.500 8 0 0 1 17 0ZM10 12.500V18a2 2 0 0 0 4 0v-5.500',
    fish: 'M2.500 12c3-4.500 8.500-5.500 12.500-2.500l5-3.500v12l-5-3.500c-4 3-9.500 2-12.500-2.500Z' + C(7.5, 11.5, .5),
    eel: 'M2.500 14c2-5.500 5-5.500 7 0s5 5.500 7 0c1-2.800 2.500-4 4.500-4' + C(20.4, 7.4, .4),
    hare: 'M9.200 10.500C7.500 7 7.800 3 9.500 3s2.300 3.500 2 7M12.800 10c.200-3.500 1.200-7 3-7s1.700 4.500-.800 8' + C(12, 15.5, 5.5)
  };

  const NS = 'http://www.w3.org/2000/svg';
  const WEIGHT = 1.75;
  const pathCache = {};

  // an inline SVG element; inherits its colour from the text colour around it
  function el(name, size, cls) {
    const s = document.createElementNS(NS, 'svg');
    s.setAttribute('viewBox', '0 0 24 24');
    s.setAttribute('width', size || 16); s.setAttribute('height', size || 16);
    s.setAttribute('fill', 'none'); s.setAttribute('stroke', 'currentColor');
    s.setAttribute('stroke-width', WEIGHT); s.setAttribute('stroke-linecap', 'round'); s.setAttribute('stroke-linejoin', 'round');
    s.setAttribute('aria-hidden', 'true'); s.setAttribute('class', 'ic' + (cls ? ' ' + cls : ''));
    const p = document.createElementNS(NS, 'path'); p.setAttribute('d', P[name] || P.help); s.append(p);
    return s;
  }
  function path(name) { return pathCache[name] || (pathCache[name] = new Path2D(P[name] || P.help)); }

  // stroke an icon on a canvas, centred on (cx, cy) and `size` pixels across
  function draw(ctx, name, cx, cy, size, color, weight) {
    const k = size / 24;
    ctx.save();
    ctx.translate(cx - size / 2, cy - size / 2); ctx.scale(k, k);
    ctx.strokeStyle = color; ctx.lineWidth = weight || WEIGHT; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    ctx.stroke(path(name));
    ctx.restore();
  }

  return { P, el, path, draw, names: () => Object.keys(P) };
})();

// shorthand used all over the UI
const icon = (name, size, cls) => Icons.el(name, size, cls);
