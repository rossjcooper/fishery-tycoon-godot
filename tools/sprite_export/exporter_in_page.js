// Injected into the web game's script (inside its scope, just before the AUDIO section),
// so it can call the game's own drawing functions. Builds every sprite sheet on the
// game's canvas and returns them as PNG data URLs plus frame data.
window.__exportSprites = function () {
  const S = 2; // sprite pixels per game pixel
  const DIRS = [ // the direction the swim faces (toward the water), in grid space, named by screen direction
    ['se', 1, 0], ['s', 1, 1], ['sw', 0, 1], ['w', -1, 1], ['nw', -1, 0], ['n', -1, -1], ['ne', 0, -1], ['e', 1, -1]];
  const unit = (x, y) => { const l = Math.hypot(x, y); return [x / l, y / l]; };
  const setDir = (dx, dy) => { const t = unit(dx, dy), [sx, sy] = iso(t[0], t[1]), sl = Math.hypot(sx, sy); dirCache['0,0'] = { t, s: [sx / sl, sy / sl] }; };
  const ENV = (o = {}) => { Env = Object.assign({ night: false, doy: 200, w: { wet: 0, wind: 0, type: 'Sunny', snowing: false, fog: 0 }, snow: 0, frost: 0, dry: 0, fresh: 0, litter: 0, leafFall: 0 }, o); };
  const sheets = {};
  // A sheet is a grid of equal cells. Each cell's anchor is the point the sprite stands on
  // (normally the centre of its tile, at ground level), so Godot can line sprites up.
  // The cell size is measured: every frame is drawn once on a big scratch canvas to find
  // how far the drawings reach from the anchor, then the sheet is laid out to fit them all.
  function drawFrameAt(f, cx, cy) {
    ctx.save(); ctx.setTransform(S, 0, 0, S, cx, cy);
    ctx.globalAlpha = 1; ctx.lineCap = 'butt'; ctx.lineJoin = 'miter';
    const extra = f.draw() || {};
    ctx.restore();
    return extra;
  }
  function measure(frames) {
    const R = 200 * S; cv.width = 2 * R; cv.height = 2 * R;
    let left = R, top = R, right = 0, bottom = 0;
    for (const f of frames) {
      ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cv.width, cv.height);
      drawFrameAt(f, R, R);
      const d = ctx.getImageData(0, 0, cv.width, cv.height).data;
      for (let y = 0; y < cv.height; y++) for (let x = 0; x < cv.width; x++) if (d[(y * cv.width + x) * 4 + 3] > 4) {
        left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y); }
    }
    const pad = 2 * S;
    return { ax: R - left + pad, ay: R - top + pad, cw: right - left + 1 + 2 * pad, ch: bottom - top + 1 + 2 * pad };
  }
  function sheet(name, cols, frames, note) {
    const { ax, ay, cw, ch } = measure(frames), rows = Math.ceil(frames.length / cols);
    cv.width = cols * cw; cv.height = rows * ch;
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cv.width, cv.height);
    const meta = { image: name + '.png', scale: S, cell_width: cw, cell_height: ch, anchor_x: ax, anchor_y: ay, columns: cols, note, frames: {} };
    frames.forEach((f, i) => {
      const col = i % cols, row = Math.floor(i / cols);
      const extra = drawFrameAt(f, col * cw + ax, row * ch + ay);
      meta.frames[f.name] = Object.assign({ x: col * cw, y: row * ch, w: cw, h: ch }, extra);
    });
    sheets[name] = { png: cv.toDataURL('image/png'), meta, warnings: [] };
  }
  window.__gear = { bobbins: [] };
  const s0 = Sim.s;
  Sim.s = JSON.parse(JSON.stringify(Sim.fresh())); Sim.s.min = 12 * 60; Sim.s.anglers = []; mode = 'look';

  // --- Terrain tiles ---------------------------------------------------------------------
  {
    const frames = [], looks = { normal: {}, dry: { dry: .32 }, fresh: { fresh: 1, doy: 105 }, autumn_leaves: { litter: 1, doy: 300 }, frost: { frost: .8 }, snow: { snow: 1 } };
    for (const [look, env] of Object.entries(looks)) {
      for (let k = 0; k < 4; k++) frames.push({ name: `grass_${look}_${k}`, draw: () => { ENV(env); drawTile({ x: 0, y: 0, t: 'grass', sh: k / 3 * .99 + .005, depth: 0 }, 0) } });
      for (const t of ['gravel', 'path']) frames.push({ name: `${t}_${look}`, draw: () => { ENV(env); drawTile({ x: 0, y: 0, t, sh: .7, depth: 0 }, 0) } });
    }
    for (let k = 0; k < 10; k++) frames.push({ name: `water_depth_${k}`, draw: () => { ENV(); drawTile({ x: 0, y: 0, t: 'water', sh: 0, depth: (k + .5) * .95 }, 0) } });
    sheet('terrain', 6, frames, 'Isometric tiles. grass_<look>_<shade 0-3>, gravel_<look>, path_<look>, water_depth_<0 shallow - 9 deep>. Anchor = tile centre at water level; land tiles are raised 8px (EL).');
  }
  // --- Trees and the hut ---------------------------------------------------------------------
  {
    const looks = [['winter', { doy: 20 }], ['winter_snow', { doy: 20, snow: .9 }], ['spring_buds', { doy: 95 }], ['spring', { doy: 125 }], ['summer', { doy: 200 }], ['early_autumn', { doy: 285 }], ['autumn', { doy: 322 }], ['late_autumn', { doy: 338 }]];
    const frames = [];
    for (const type of ['oak', 'birch', 'willow', 'pine', 'bush']) for (const [look, env] of looks) frames.push({ name: `${type}_${look}`, draw: () => { ENV(env); tree(0, 0, .5, type) } });
    frames.push({ name: 'hut', draw: () => { ENV(); hut(0, 0) } }, { name: 'hut_snow', draw: () => { ENV({ snow: 1 }); hut(0, 0) } });
    sheet('trees', 8, frames, 'Trees at their middle size (scale 0.85-1.15 in Godot for variety), one row per type, one column per season look. Anchor = tile centre at water level.');
  }
  // --- Swims, anglers and bivvies -------------------------------------------------------------
  {
    const LOOKS = [[8, 0], [210, 1], [120, 2], [35, 3], [275, 4], [180, 0]]; // [jacket hue, hair index]
    const frames = [];
    // What export_sprites.js left out of the drawing (see LEAVE_OUT), in sprite pixels from the anchor.
    window.__gear = { bobbins: [] };
    const inSpritePixels = point => point.map(n => n * S);
    const movingGear = st => st === 'carp' ? { bite_alarm_lights: ledPositions(), bobbins: window.__gear.bobbins.map(inSpritePixels) }
      : { rod_tip: [inSpritePixels(window.__gear.rod_tip)], float: [inSpritePixels(window.__gear.float)] };
    const ledPositions = () => { const G = swimGeo({ x: 0, y: 0 }), L = .4, [ux, uy] = unit(...iso(G.dx, G.dy)), sx = ux >= 0 ? 1 : -1;
      return [-.14, .14].map(v => { const [x, y] = isoE(...G.at(L * .82, v), EL + 1); return [(x + sx * .9) * S, (y - 6.5 + .4) * S]; }); };
    for (const [dn, dx, dy] of DIRS) {
      frames.push({ name: `swim_${dn}`, draw: () => { ENV(); setDir(dx, dy); Sim.s.anglers = []; drawSwim({ x: 0, y: 0, peg: '' }) } });
      frames.push({ name: `swim_${dn}_snow`, draw: () => { ENV({ snow: 1, doy: 20 }); setDir(dx, dy); Sim.s.anglers = []; drawSwim({ x: 0, y: 0, peg: '' }) } });
      for (const st of ['carp', 'float']) for (const season of ['summer', 'winter']) LOOKS.forEach(([hue, hair], li) => {
        frames.push({ name: `angler_${st}_${dn}_${season}_${li}`, draw: () => {
          ENV({ doy: season === 'winter' ? 20 : 200 }); setDir(dx, dy);
          Sim.s.anglers = [{ id: hair, peg: '', st, type: 'day', col: hue }];
          drawSwim({ x: 0, y: 0, peg: '' }); Sim.s.anglers = [];
          return movingGear(st);
        } });
      });
      // Night anglers on a 24/48 hour ticket are inside their bivvy: just the platform and the rods.
      frames.push({ name: `angler_carp_${dn}_in_bivvy`, draw: () => { ENV(); setDir(dx, dy); Sim.s.min = 23 * 60; Sim.s.anglers = [{ id: 0, peg: '', st: 'carp', type: 'h24', col: 0 }]; drawSwim({ x: 0, y: 0, peg: '' }); Sim.s.anglers = []; Sim.s.min = 12 * 60; return movingGear('carp'); } });
    }
    sheet('swims_and_anglers', 8, frames,
      'Swim platforms and seated anglers, for 8 directions (named by the screen direction the swim faces, toward the water). angler_<carp|float>_<dir>_<summer|winter>_<look 0-5> includes the platform; draw it instead of swim_<dir>. The peg number board is blank: Godot draws the number. Carp frames list the two bite alarm LED positions for the flashing light and where the two bobbins hang from; float frames list the rod tip and the float. Those move, so they are left out of the sprites (all in sprite pixels from the anchor). Anchor = swim tile centre at water level.');
    const bivvies = [];
    for (const [dn, dx, dy] of DIRS) for (const [look, env, night] of [['day', {}, false], ['night', {}, true], ['snow', { snow: 1 }, false], ['snow_night', { snow: 1 }, true]])
      bivvies.push({ name: `bivvy_${dn}_${look}`, draw: () => { ENV(env); setDir(dx, dy); Sim.s.min = (night ? 23 : 12) * 60; drawBivvy({ x: 0, y: 0, peg: '' }, {}); Sim.s.min = 12 * 60; const G = swimGeo({ x: 0, y: 0 }), [tx, ty] = G.at(-.85, .18); return { grid_offset: [tx, ty] }; } });
    sheet('bivvies', 4, bivvies, 'Bivvies for anglers staying overnight, per swim direction. Drawn at the swim tile (same anchor as the swim) but depth-sorted at grid_offset from the swim tile. Night frames have the lit door; add a warm glow light in Godot.');
  }
  // --- Cars ------------------------------------------------------------------------------
  {
    const frames = [];
    for (const kind of CAR_KINDS) for (const col of CAR_COLS) for (const flip of [0, 1])
      frames.push({ name: `${kind}_${{ '#c8352b': 'red', '#2f5fb3': 'blue', '#eceff1': 'white', '#26292d': 'black' }[col]}_${flip ? 'front' : 'back'}`, draw: () => { ENV(); drawCar({ x: 0, y: 0, kind, col, flip }) } });
    sheet('cars', 8, frames, 'Anglers\' vehicles: <van|pickup|estate|hatch>_<colour>_<front|back> (which end faces the camera). Anchor = parking spot centre at water level.');
  }
  // --- Lake bits: reeds, aerators, fence, security, poacher -----------------------------------------
  {
    const frames = [];
    for (let k = 0; k < 3; k++) frames.push({ name: `reeds_${k}`, draw: () => { ENV(); reeds(0, 0, k / 2) } });
    frames.push({ name: 'aerator_off', draw: () => { ENV(); Sim.s.aer = { n: 1, pos: [{ x: 0, y: 0 }], on: false }; drawAerators(0) } });
    for (let k = 0; k < 8; k++) frames.push({ name: `aerator_on_${k}`, draw: () => { ENV(); Sim.s.aer = { n: 1, pos: [{ x: 0, y: 0 }], on: true }; drawAerators(k / 8 * 1.25) } });
    const pieces = fencePieces();
    for (let side = 0; side < 4; side++) {
      const piece = i => pieces.find(p => p.seg >> 2 === side && p.i === i);
      const drawPiece = (i, cond) => () => { ENV(); const o = Object.assign({}, piece(i)), mid = [(o.a[0] + o.b[0]) / 2, (o.a[1] + o.b[1]) / 2], [mx, my] = isoE(...mid);
        Sim.s.fence[o.seg] = cond; ctx.translate(-mx, -my); drawFence(o); };
      frames.push({ name: `fence_${side}_new`, draw: drawPiece(0, 100) });
      for (const [label, cond] of [['worn', 55], ['old', 26]]) for (const lean of [0, 1, 2]) frames.push({ name: `fence_${side}_${label}_lean${lean}`, draw: drawPiece(lean, cond) });
      frames.push({ name: `fence_${side}_broken`, draw: drawPiece(0, 10) }, { name: `fence_${side}_gap_post`, draw: drawPiece(3, 10) });
    }
    frames.push({ name: 'otter', draw: () => { ENV(); Object.assign(otterA, { on: true, x: 0, y: 0, ang: 0 }); drawOtter(0); otterA.on = false } });
    for (const [dn, dx, dy] of DIRS) for (let k = 0; k < 2; k++) frames.push({ name: `poacher_${dn}_${k}`, draw: () => { ENV(); setDir(dx, dy); Sim.s.raid = { x: 0, y: 0 }; ctx.translate(...(() => { const [a, b] = isoE(dx * .25 / Math.hypot(dx, dy), dy * .25 / Math.hypot(dx, dy)), [c, d] = isoE(0, 0); return [c - a, d - b] })()); drawPoacher(k ? Math.PI / 12 : -Math.PI / 12); Sim.s.raid = null } });
    frames.push({ name: 'cctv', draw: () => { ENV(); Sim.s.sec = { cctv: true }; const [wx, wy] = isoE(0, N - 6); ctx.translate(-wx, -wy); drawExtras(); Sim.s.sec = {} } });
    frames.push({ name: 'gate', draw: () => { ENV(); Sim.s.sec = { gate: true }; const [wx, wy] = isoE(4.5, N - 4); ctx.translate(-wx, -wy); drawExtras(); Sim.s.sec = {} } });
    sheet('lake_objects', 9, frames, 'reeds_<0-2>; aerator_off and aerator_on_<0-7> (animation, about 6fps); fence_<side 0 north,1 east,2 south,3 west>_<state>, anchored at the middle of the fence piece; otter (faces right, rotate it); poacher_<dir>_<bob 0-1> (faces the water), anchored at the bank tile centre; cctv and gate (anchored at their own spot).');
  }
  // --- Fish shadows and wildlife ------------------------------------------------------------
  {
    const WR = { carp: .24, roach: .22, rudd: .24, bream: .3, perch: .26, pike: .15, barbel: .19 }, frames = [];
    // Top-down shadows in "lake space": 1 tile = 64px, the fish 1 tile long, facing right (+x).
    for (const sp of Object.keys(WR)) for (let k = 0; k < 9; k++) frames.push({ name: `shadow_${sp}_${k}`, draw: () => {
      const L = 1, w = L * WR[sp], sway = (k - 4) / 4 * .6; ctx.scale(64, 64); ctx.fillStyle = 'rgb(34,30,18)';
      ctx.beginPath(); ctx.moveTo(L * .5, 0);
      ctx.bezierCurveTo(L * .47, w * .75, L * .25, w * 1.05, L * .05, w); ctx.bezierCurveTo(-L * .15, w * .85, -L * .3, w * .35, -L * .37, w * .2);
      ctx.lineTo(-L * .37, -w * .2);
      ctx.bezierCurveTo(-L * .3, -w * .35, -L * .15, -w * .85, L * .05, -w); ctx.bezierCurveTo(L * .25, -w * 1.05, L * .47, -w * .75, L * .5, 0); ctx.fill();
      for (const sd of [1, -1]) { ctx.beginPath(); ctx.ellipse(L * .26, sd * w * 1.05, L * .08, w * .28, sd * .7, 0, 7); ctx.fill() }
      ctx.translate(-L * .35, 0); ctx.rotate(sway);
      ctx.beginPath(); ctx.moveTo(0, -w * .22); ctx.quadraticCurveTo(-L * .08, -w * .5, -L * .22, -w * 1.15); ctx.lineTo(-L * .13, 0); ctx.lineTo(-L * .22, w * 1.15); ctx.quadraticCurveTo(-L * .08, w * .5, 0, w * .22); ctx.fill(); } });
    sheet('fish_shadows', 9, frames, 'Top-down fish shadows, one row per species, 9 tail positions (0 and 8 fully swung, 4 straight). Drawn flat: 64px = 1 tile, fish 1 tile long facing right. In Godot, scale to the fish length, rotate to its heading, then apply the isometric transform (x axis (32,16), y axis (-32,16) per tile) and fade with depth.');
    const birds = [];
    for (const [nm, swan, male] of [['duck_drake', false, true], ['duck_hen', false, false], ['swan', true, false]]) {
      birds.push({ name: `${nm}_swim`, draw: () => birdSwim({ x: 0, y: 0, ang: 0, ph: -Math.PI / 2, swan, male }, 0) });
      for (let k = 0; k < 8; k++) birds.push({ name: `${nm}_fly_${k}`, draw: () => birdFly({ x: 0, y: 0, z: 0, ang: 0, ph: k / 8 * Math.PI * 2, swan, male }) });
    }
    for (const big of [false, true]) birds.push({ name: big ? 'carp_leap_big' : 'carp_leap', draw: () => { const L = big ? 20 : 14, w = L * .32; ctx.translate(0, 2);
      ctx.fillStyle = '#6e5220'; ctx.beginPath(); ctx.moveTo(-L * .42, 0); ctx.lineTo(-L * .72, -w * .8); ctx.lineTo(-L * .6, 0); ctx.lineTo(-L * .72, w * .8); ctx.fill();
      ctx.beginPath(); ctx.moveTo(-L * .08, -w * .4); ctx.lineTo(L * .1, -w * .95); ctx.lineTo(L * .2, -w * .4); ctx.fill();
      ctx.fillStyle = '#8a6a2c'; ctx.beginPath(); ctx.ellipse(0, 0, L / 2, w / 2, 0, 0, 7); ctx.fill();
      ctx.fillStyle = '#d9b45a'; ctx.beginPath(); ctx.ellipse(.5, w * .17, L * .38, w * .22, 0, 0, 7); ctx.fill(); circ(L * .34, -w * .08, .9, '#1a1408') } });
    for (const kind of ['happy', 'sad']) birds.push({ name: `bubble_${kind}`, draw: () => { pops.length = 0; pops.push({ x: 0, y: 0, kind, age: .5 }); ctx.translate(0, EL + 33); drawPops(); pops.length = 0 } });
    sheet('wildlife_and_effects', 9, birds, 'Ducks and swans facing right (flip for left): <bird>_swim, <bird>_fly_<wing 0-7> (rotate to heading, lift by height). carp_leap(_big) faces right (rotate along the arc). bubble_<happy|sad> pops up above an angler as they leave (anchor = bubble tail).');
  }
  Sim.s = s0;
  return sheets;
};
