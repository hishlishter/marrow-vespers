import { hex, type RGB, type Sprite } from './art';
import { RITE_COST, ROT_PERIL, ROT_TAINT, type MeleeKind } from './content';
import { TAU, angDelta, clamp, easeInOut, easeOut, gdist, isoX, isoY, lerp, octant, rand, seen, segDist, toFloor } from './core';
import { breakShot, burst, hazard, puff, ring, shoot } from './fx';
import type { Game } from './game';
import { MARK } from './gl';
import { crack, heightAt } from './paint';
import type { Player, Shot } from './types';

export const makePlayer = (): Player => ({
  x: 0, y: 0, z: 0, vx: 0, vy: 0, r: 10, face: Math.PI / 4, aim: Math.PI / 4, look: 2,
  hp: 5, maxHp: 5, rot: 0, inv: 0, flash: 0, walk: 0, moving: 0,
  dashT: 0, dashCd: 0, dashN: 1, dashX: 0, dashY: 0, act: 'none', melee: 'flail', ranged: 'xbow', shotT: 0,
  rangedRaise: 0, rangedT: 99, rangedAim: Math.PI / 4, rangedCd: 0,
  t: 0, charge: 0, chain: 0, chainT: 0, swing: 1, slams: 0, ward: false,
  dead: false, deadT: 0, cx: 0, cy: 0, cz: 10, cvx: 0, cvy: 0, ca: Math.PI / 2, cr: 0, pcx: 0, pcy: 0, la: NaN, lr: 0, aimA: 0,
  hits: new Map(), trail: [], ghosts: [],
});

const REACH = 80;
/** The camera flattens north-west to south-east, so steps that way are a little longer. */
const LIFT = 1.26;

/** Drawing for each of the eight ways to face, whether it is mirrored, and the hand that holds the weapon. */
const LOOKS: [string, boolean, number, number][] = [
  ['p_side', false, -7, -21], ['p_dr', false, -11, -18], ['p_down', false, -14, -20], ['p_dr', true, 11, -18],
  ['p_side', true, 7, -21], ['p_ur', true, -15, -18], ['p_up', false, 14, -20], ['p_ur', false, 15, -18],
];

/** The weapon hand in room pixels. */
function hand(p: Player): [number, number] {
  const l = LOOKS[p.look];
  return [isoX(p.x, p.y) + l[2], isoY(p.x, p.y, p.z) + l[3]];
}

function faceTo(p: Player, a: number) {
  p.face = a;
  p.look = octant(a);
}

/**
 * Per-melee tuning. Every weapon has a sweep that marks ash and breaks urns;
 * hammer and maul also toll the ash they touch, and can be held for a slam.
 */
interface MeleeStyle {
  dmg: number;
  slam: number;
  slamExtra: number;
  charge: number;
  reach: number;
  speed: number;
  dur: number;
  arc: number;
  kb: number;
  toll: boolean;
  recover: number;
  z: number;
}

const MELEE_STYLE: Record<MeleeKind, MeleeStyle> = {
  flail: { dmg: 8.5, slam: 0, slamExtra: 0, charge: 0, reach: 1, speed: 1, dur: 0.26, arc: 4.1, kb: 110, toll: false, recover: 0.2, z: 16 },
  hammer: { dmg: 14, slam: 25, slamExtra: 27, charge: 0.55, reach: 0.92, speed: 0.92, dur: 0.32, arc: 3.5, kb: 150, toll: true, recover: 0.24, z: 16 },
  cleaver: { dmg: 6.2, slam: 0, slamExtra: 0, charge: 0, reach: 0.78, speed: 1.5, dur: 0.2, arc: 3.3, kb: 65, toll: false, recover: 0.12, z: 14 },
  maul: { dmg: 21, slam: 36, slamExtra: 44, charge: 0.8, reach: 1.08, speed: 0.72, dur: 0.44, arc: 3.9, kb: 260, toll: true, recover: 0.34, z: 18 },
};

const style = (p: Player) => MELEE_STYLE[p.melee];

/** Ranged tuning: pellets, spread, speed, damage, cooldown, lifetime. */
const RANGED_STYLE: Record<string, { n: number; spread: number; spd: number; dmg: number; cd: number; k: Shot['k']; ash: number; kb: number; fire: number; ghost: boolean }> = {
  xbow: { n: 1, spread: 0, spd: 560, dmg: 16, cd: 0.34, k: 'bone', ash: 0, kb: 60, fire: 0, ghost: false },
  pistol: { n: 3, spread: 0.24, spd: 500, dmg: 9, cd: 0.52, k: 'bead', ash: 0, kb: 40, fire: 0, ghost: false },
  gonne: { n: 1, spread: 0, spd: 420, dmg: 30, cd: 1.0, k: 'skull', ash: 2, kb: 260, fire: 0, ghost: false },
  caster: { n: 1, spread: 0, spd: 340, dmg: 22, cd: 0.8, k: 'bead', ash: 1, kb: 80, fire: 1, ghost: true },
};

export function updatePlayer(g: Game, dt: number) {
  const { p, input, mods } = g;
  p.inv = Math.max(0, p.inv - dt);
  p.flash = Math.max(0, p.flash - dt);
  p.shotT = Math.max(0, p.shotT - dt);
  p.rangedT = Math.min(10, p.rangedT + dt);
  p.chainT -= dt;
  if (p.chainT <= 0) p.chain = 0;
  if (p.dashN < mods.steps) {
    p.dashCd -= dt;
    if (p.dashCd <= 0) {
      p.dashN++;
      p.dashCd = 0.62;
    }
  }
  for (const q of p.ghosts) q.t += dt;
  p.ghosts = p.ghosts.filter((q) => q.t < 0.26);
  p.z = lerp(p.z, heightAt(g.room, p.x, p.y), 1 - Math.exp(-dt * 26));
  if (p.dead) {
    p.deadT += dt;
    p.rangedRaise = Math.max(0, p.rangedRaise - dt * 8);
    hang(p, dt);
    return;
  }

  const mv = input.move();
  const [ix, iy] = toFloor(mv.x, mv.y);
  const mouse = g.mouseAngle();
  const steer = mouse ?? (mv.m > 0.2 ? Math.atan2(iy, ix) : null);
  const st = style(p);
  const free = p.act === 'none' || p.act === 'whirl' || p.act === 'wind' || p.act === 'hurl' || (p.act === 'recover' && p.t > 0.1);
  if (steer !== null && free) faceTo(p, steer);

  if (p.dashT > 0) {
    p.dashT -= dt;
    const v = 560 * (0.5 + 0.5 * Math.min(1, p.dashT / 0.12)) * (1 + (mods.stepFast - 1) * 0.5);
    g.moveBody(p, p.dashX * v * dt, p.dashY * v * dt, p.r, false, true);
    if (Math.random() < dt * 30) p.ghosts.push({ x: p.x, y: p.y, z: p.z, t: 0, look: p.look });
    if (mods.trail && Math.random() < dt * 26) hazard(g, 'fire', p.x, p.y, 22, 1.5, { friendly: true });
  } else if (input.take('dash')) {
    if (p.dashN > 0) {
      p.dashN--;
      p.dashCd = 0.62 / mods.stepFast;
      p.dashT = 0.2;
      p.inv = Math.max(p.inv, 0.27);
      const a = mv.m > 0.2 ? Math.atan2(iy, ix) : p.face;
      [p.dashX, p.dashY] = toFloor(Math.cos(a + Math.PI / 4), Math.sin(a + Math.PI / 4) * LIFT);
      faceTo(p, a);
      if (p.act !== 'hurl') p.act = 'none';
      g.audio.play('dash');
      puff(g, p.x, p.y, 4, 0, 5, 9);
      g.tutor('dash');
    }
  }

  if (input.take('rite')) rite(g);

  // Ranged fire: a press fires at once, holding keeps firing at the weapon's pace.
  const rangedHeld = input.held('ranged');
  if (rangedHeld && (p.act === 'none' || p.act === 'recover' || p.act === 'whirl')) p.rangedAim = p.face;
  if (p.shotT <= 0 && (input.take('ranged') || (rangedHeld && (p.act === 'none' || p.act === 'recover' || p.act === 'whirl')))) fire(g);
  // Melee: a press starts a sweep. Flail holds into a whirl; hammer and maul hold into a charged slam.
  if ((p.act === 'none' || (p.act === 'recover' && p.t > st.recover)) && (input.take('melee') || input.held('melee'))) startSweep(g);

  p.t += dt;
  const pace = { none: 1, sweep: 0.82, whirl: 0.74, hurl: 0.85, wind: 0.45, slam: 0, recover: 0.45 }[p.act];
  if (p.dashT <= 0) {
    const v = 162 * mods.speed * pace;
    const [wx, wy] = toFloor(mv.x, mv.y * LIFT);
    const k = 1 - Math.exp(-dt * 16);
    p.vx = lerp(p.vx, wx * v, k);
    p.vy = lerp(p.vy, wy * v, k);
    g.moveBody(p, p.vx * dt, p.vy * dt, p.r, false, true);
    p.moving = Math.hypot(p.vx, p.vy);
    if (p.moving > 20) {
      p.walk += p.moving * dt * 0.046;
      g.tutor('move');
    }
  }

  switch (p.act) {
    case 'none':
      break;
    case 'recover':
      if (p.t > st.recover) p.act = 'none';
      break;
    case 'sweep':
      sweep(g);
      break;
    case 'whirl':
      whirl(g, dt);
      break;
    case 'hurl':
      hurl(g);
      break;
    case 'wind': {
      const was = p.charge;
      p.charge = clamp((p.t - 0.15) / st.charge, 0, 1);
      if (p.charge === 1 && was < 1) {
        g.audio.play('tick');
        ring(g, p.x, p.y, 44, 12, 0.25, '#ffb04a', 3);
        p.flash = 0.06;
      }
      if (!input.held('melee') && p.t > 0.13) {
        p.act = 'slam';
        p.t = 0;
        p.aim = g.assist(p.face, 104 * st.reach, 0.95);
        faceTo(p, p.aim);
      }
      break;
    }
    case 'slam':
      if (p.t > 0.07) impact(g);
      break;
  }
  const swinging = p.act === 'sweep' || p.act === 'whirl' || p.act === 'hurl';
  if (!swinging) hang(p, dt);

  const [hx, hy] = hand(p);
  const sx = isoX(p.cx, p.cy);
  const sy = isoY(p.cx, p.cy, p.cz);
  if (swinging) {
    p.ca = Math.atan2(sy - hy, sx - hx);
    if (p.act !== 'hurl' && !Number.isNaN(p.la)) {
      // Fill the arc between frames so fast swings stay round.
      const now = p.aimA;
      const n = Math.min(10, Math.ceil(Math.abs(now - p.la) / 0.12));
      for (let i = 1; i < n; i++) {
        const a = lerp(p.la, now, i / n);
        const r = lerp(p.lr, p.cr, i / n);
        const [x, y] = [p.x + Math.cos(a) * r, p.y + Math.sin(a) * r];
        p.trail.push({ x: isoX(x, y), y: isoY(x, y, p.cz), t: dt * (1 - i / n), key: x + y });
      }
    }
    p.la = p.act === 'hurl' ? NaN : p.aimA;
    p.lr = p.cr;
    p.trail.push({ x: sx, y: sy, t: 0, key: p.cx + p.cy });
    if (p.melee === 'flail') {
      if (Math.random() < dt * 40) puff(g, p.cx, p.cy, p.cz, p.rot >= ROT_PERIL ? 1 : 0, 1, 3);
      if (Math.random() < dt * 50) burst(g, p.cx, p.cy, p.cz, 1, p.rot >= ROT_TAINT ? 'rot' : 'spark', 30);
    } else if (p.act === 'sweep' && Math.random() < dt * 26) {
      burst(g, p.cx, p.cy, p.cz, 1, p.melee === 'cleaver' ? 'bone' : 'dust', 34);
    }
  } else {
    p.ca = Math.PI / 2 - clamp((sx - hx) * 0.05, -0.7, 0.7);
    if (p.melee === 'flail' && Math.random() < dt * 3.5) puff(g, p.cx, p.cy, p.cz + 8, p.rot >= ROT_PERIL ? 1 : 0, 1, 1);
  }
  for (const q of p.trail) q.t += dt;
  p.trail = p.trail.filter((q) => q.t < 0.15);

  // Presentation only: raise while aiming, hold briefly after a shot, then
  // settle back onto the back without changing the firing state machine.
  let rangedWanted = rangedHeld && (p.act === 'none' || p.act === 'recover' || p.act === 'whirl');
  if (p.rangedT < 0.22) rangedWanted = true;
  const raiseTarget = rangedWanted ? 1 : 0;
  const raiseSpeed = raiseTarget > p.rangedRaise ? 9 : 5;
  p.rangedRaise += clamp(raiseTarget - p.rangedRaise, -dt * raiseSpeed, dt * raiseSpeed);
}

/* ----------------------------------------------------------------- ranged */

function fire(g: Game) {
  const { p } = g;
  const st = RANGED_STYLE[p.ranged];
  const a = g.assist(p.face, 300, 0.6);
  faceTo(p, a);
  p.shotT = st.cd / g.mods.fireRate;
  p.rangedCd = p.shotT;
  p.rangedT = 0;
  p.rangedAim = a;
  p.rangedRaise = Math.max(p.rangedRaise, 0.75);
  p.flash = 0.05;
  const hx = p.x + Math.cos(a) * 12;
  const hy = p.y + Math.sin(a) * 12;
  for (let i = 0; i < st.n; i++) {
    const off = st.n > 1 ? (i - (st.n - 1) / 2) * st.spread : 0;
    shoot(g, hx, hy, a + off, st.spd, st.k, {
      friendly: true, dmg: st.dmg * g.mods.rangedDmg, ghost: st.ghost, ash: st.ash, kb: st.kb, fire: st.fire,
    });
  }
  g.audio.play(p.ranged === 'caster' ? 'hurl' : p.ranged === 'gonne' ? 'slam' : 'shot', 0.8);
  if (p.ranged === 'gonne') {
    puff(g, hx, hy, 16, 0, 6, 18);
    g.shake(2);
  }
  g.tutor('ranged');
}

/* ------------------------------------------------------------------ melee */

/** At rest the weapon hangs from the hand. */
function hang(p: Player, dt: number) {
  const out = LOOKS[p.look][2] * Math.SQRT1_2;
  const [rx, ry] = [p.x + out + 3, p.y - out + 3];
  const far = Math.hypot(p.cx - rx, p.cy - ry) > 60;
  const k = far ? 70 : 140;
  p.cvx += ((rx - p.cx) * k - p.cvx * 6) * dt;
  p.cvy += ((ry - p.cy) * k - p.cvy * 6) * dt;
  p.cx += p.cvx * dt;
  p.cy += p.cvy * dt;
  p.cz = lerp(p.cz, p.z + 9, 1 - Math.exp(-dt * 12));
  p.pcx = p.cx;
  p.pcy = p.cy;
}

/** Places the striking head of the weapon: for the censer its real floor position, for steel the arc of the swing. */
function placeHead(p: Player, a: number, r: number, z: number) {
  p.pcx = p.cx;
  p.pcy = p.cy;
  p.cx = p.x + Math.cos(a) * r;
  p.cy = p.y + Math.sin(a) * r;
  p.cz = p.z + z;
  p.cvx = (p.cx - p.pcx) * 20;
  p.cvy = (p.cy - p.pcy) * 20;
  p.cr = r;
  p.aimA = a;
}

function startSweep(g: Game) {
  const { p } = g;
  const st = style(p);
  p.act = 'sweep';
  p.t = 0;
  p.aim = g.assist(p.face, REACH * g.mods.reach * st.reach + 34, 1.1);
  faceTo(p, p.aim);
  p.swing = p.swing === 1 ? -1 : 1;
  p.hits.clear();
  p.la = NaN;
  g.audio.play(p.melee === 'cleaver' ? 'sweep' : st.toll ? 'wind' : 'sweep');
  g.tutor('melee');
}

function sweep(g: Game) {
  const { p, mods } = g;
  const st = style(p);
  // The censer chain builds a three-swing cadence; the third sweep goes all the way round.
  const full = p.melee === 'flail' && p.chain >= 2;
  const dur = (full ? 0.36 : st.dur) / st.speed;
  const k = clamp(p.t / dur, 0, 1);
  const span = full ? TAU + 0.5 : st.arc;
  const e = k < 0.5 ? 2 * k * k : 1 - (-2 * k + 2) ** 2 / 2;
  const a = p.aim + p.swing * (e - 0.5) * span;
  const reach = REACH * mods.reach * st.reach;
  placeHead(p, a, reach * (0.4 + 0.6 * Math.sin(Math.min(1, k * 1.5) * Math.PI * 0.5)), st.z);
  const dmg = (full ? 11 : st.dmg) * mods.meleeDmg;
  meleeHits(g, dmg, 99, st.kb, 1, st.toll, 0.7);
  if (k >= 1) {
    if (p.melee === 'flail') {
      p.chain = full ? 0 : p.chain + 1;
      p.chainT = 0.42;
    }
    p.hits.clear();
    if (p.melee === 'flail' && g.input.held('melee')) {
      p.act = 'whirl';
      p.t = 0;
      p.aim = a;
    } else if (st.charge > 0 && g.input.held('melee')) {
      startWind(g);
    } else p.act = 'none';
  }
}

function whirl(g: Game, dt: number) {
  const { p, mods } = g;
  const st = style(p);
  const w = Math.min(13.5, 9 + p.t * 9) * st.speed;
  const before = Math.floor(p.aim / TAU);
  p.aim += p.swing * w * dt;
  if (Math.floor(p.aim / TAU) !== before) g.audio.play('sweep');
  placeHead(p, p.aim, REACH * mods.reach * st.reach * Math.min(1.12, 0.95 + p.t * 0.3), 18);
  meleeHits(g, 7 * mods.meleeDmg, 0.27, 70, 1, false, 0.7);
  if (!g.input.held('melee')) {
    p.act = 'hurl';
    p.t = 0;
    p.aim = g.assist(p.face, 240, 0.8);
    p.hits.clear();
    p.trail = [];
    g.audio.play('hurl');
  }
}

function hurl(g: Game) {
  const { p, mods } = g;
  const st = style(p);
  const reach = REACH * mods.reach * st.reach;
  const out = 0.2;
  const back = 0.26;
  if (p.t < out) placeHead(p, p.aim, lerp(reach * 0.7, reach * 2.6, easeOut(p.t / out)), 16);
  else {
    if (p.t - out < 0.03) p.hits.clear();
    placeHead(p, p.aim, lerp(reach * 2.6, 16, Math.min(1, (p.t - out) / back) ** 1.6), 16);
  }
  meleeHits(g, 13 * mods.meleeDmg, 99, 160, 1, false, 0.85);
  if (p.t >= out + back) {
    p.act = 'none';
    p.hits.clear();
  }
}

/** Every melee blow shares this: it hits with the head and along the swing, breaks shots, lights candles, breaks urns. */
function meleeHits(g: Game, dmg: number, again: number, kb: number, ash = 1, toll = false, chainMul = 0.7) {
  const { p } = g;
  for (const f of [...g.foes]) {
    if (f.dead || f.spawn > 0) continue;
    const last = p.hits.get(f.id);
    if (last !== undefined && g.time - last < again) continue;
    const head = Math.min(segDist(f.x, f.y, p.pcx, p.pcy, p.cx, p.cy), gdist(f.x - p.cx, f.y - p.cy));
    const chain = segDist(f.x, f.y, p.x, p.y, p.cx, p.cy);
    if (head > f.r + 16 && chain > f.r + 5) continue;
    p.hits.set(f.id, g.time);
    const a = Math.atan2(f.y - p.y, f.x - p.x);
    g.strike(f, head <= f.r + 16 ? dmg : dmg * chainMul, 'censer', a, kb, ash);
    if (toll && f.ash > 0 && !f.dead) g.toll(f);
  }
  for (const s of g.shots) {
    if (s.friendly || s.k === 'skull') continue;
    if (gdist(s.x - p.cx, s.y - p.cy) < 19 || segDist(s.x, s.y, p.x, p.y, p.cx, p.cy) < 8) {
      breakShot(g, s);
      g.score += 1;
    }
  }
  for (const c of g.room.candles) if (!c.lit && gdist(c.x - p.cx, c.y - p.cy) < 27) g.lightCandle(c, true);
  for (const q of g.room.props) if (q.k === 'urn' && gdist(q.x - p.cx, q.y - p.cy) < 24) g.breakProp(q);
}

/** Hammer and maul: hold the blow to gather force, let go to bring it down on everything in front of you. */
function startWind(g: Game) {
  const { p } = g;
  p.act = 'wind';
  p.t = 0;
  p.charge = 0;
  g.audio.play('wind');
}

function impact(g: Game) {
  const { p, mods } = g;
  const st = style(p);
  const full = p.charge >= 1;
  const heft = p.melee === 'maul' ? 1.12 : 1;
  const R = (full ? 70 : 48) * mods.slam * st.reach * heft;
  const x = p.x + Math.cos(p.aim) * 50 * st.reach;
  const y = p.y + Math.sin(p.aim) * 50 * st.reach;
  p.act = 'recover';
  p.t = 0;
  p.slams++;
  g.audio.play('slam', full ? 1.2 : 0.9);
  g.shake((full ? 9 : 5) * heft, seen(p.aim));
  ring(g, x, y, R * 0.3, R, 0.32, full ? '#ffb04a' : '#c8b288', full ? 8 : 5);
  burst(g, x, y, 2, full ? 26 : 14, 'dust', full ? 190 : 130);
  puff(g, x, y, 2, 0, full ? 12 : 6, R * 0.7);
  crack(g.room.art, x, y, full ? 30 : 17);
  let hit = false;
  for (const f of [...g.foes]) {
    if (f.dead || f.spawn > 0 || gdist(f.x - x, f.y - y) > R + f.r * 0.7) continue;
    hit = true;
    g.strike(f, (st.slam + st.slamExtra * p.charge) * mods.meleeDmg, 'hammer', Math.atan2(f.y - p.y, f.x - p.x), full ? 400 : 270);
  }
  for (const s of g.shots) if (!s.friendly && gdist(s.x - x, s.y - y) < R) breakShot(g, s);
  for (const q of [...g.room.props]) if ((q.k === 'urn' || q.k === 'heap') && gdist(q.x - x, q.y - y) < R + 14) g.breakProp(q);
  if (hit) g.stop(full ? 0.11 : 0.065);
  if (mods.clapper && p.slams % 3 === 0) {
    for (const f of [...g.foes]) if (f.ash > 0 && !f.dead) g.toll(f);
  }
}

function rite(g: Game) {
  const { p } = g;
  if (p.rot < RITE_COST) {
    g.audio.play('tick');
    g.nudge++;
    return;
  }
  p.rot -= RITE_COST;
  p.inv = Math.max(p.inv, 0.7);
  g.audio.play('rite');
  g.shake(8);
  g.stop(0.05);
  g.flashScreen('#c8e07c', 0.3);
  ring(g, p.x, p.y, 10, 190, 0.5, '#c8e07c', 12);
  ring(g, p.x, p.y, 4, 140, 0.6, '#7da057', 8);
  burst(g, p.x, p.y, 20, 44, 'rot', 240);
  puff(g, p.x, p.y, 10, 1, 14, 60);
  for (const s of g.shots) if (!s.friendly) breakShot(g, s);
  for (const f of [...g.foes]) {
    if (f.dead || f.spawn > 0 || gdist(f.x - p.x, f.y - p.y) > 190 + f.r) continue;
    g.strike(f, 30 * g.mods.meleeDmg, 'rite', Math.atan2(f.y - p.y, f.x - p.x), 330, 2);
  }
  for (const c of g.room.candles) if (!c.lit && gdist(c.x - p.x, c.y - p.y) < 180) g.lightCandle(c, true);
  g.tutor('rite');
}

/* ------------------------------------------------------------------ draw */

/** Weapon turn and offset in screen pixels, and whether it is held in front of the body. */
function hammerPose(g: Game): { a: number; dx: number; dy: number; front: boolean } {
  const { p } = g;
  if (p.act === 'wind' || p.act === 'slam' || p.act === 'recover') {
    const target = seen(p.act === 'wind' ? p.face : p.aim);
    const side = Math.cos(target) < -0.05 ? -1 : 1;
    const back = target - side * 2.55;
    const down = target + side * 0.12;
    let a: number;
    if (p.act === 'wind') a = lerp(target - side * 1.6, back, easeOut(clamp(p.t / 0.13, 0, 1))) + (p.charge >= 1 ? Math.sin(g.time * 50) * 0.04 : 0);
    else if (p.act === 'slam') a = lerp(back, down, clamp(p.t / 0.07, 0, 1));
    else a = down - side * (p.t > 0.12 ? (p.t - 0.12) * 5 : 0);
    const away = Math.sin(target) < -0.2;
    return { a: a + Math.PI / 2, dx: Math.cos(target) * 7, dy: -21, front: p.act === 'wind' ? Math.sin(target) < 0.3 : !away };
  }
  switch (p.look) {
    case 6: case 7: return { a: 0.74, dx: -7, dy: -11, front: true };
    case 5: return { a: -0.74, dx: 7, dy: -11, front: true };
    case 2: return { a: 0.62, dx: -3, dy: -18, front: false };
    case 3: case 4: return { a: 0.6, dx: 3, dy: -17, front: false };
    default: return { a: -0.6, dx: -3, dy: -17, front: false };
  }
}

/** While steel sweeps, the head of the weapon follows the arc, so the sprite leans into the cut. */
function swingPose(g: Game, h: { a: number; dx: number; dy: number; front: boolean }) {
  const { p } = g;
  const sx = isoX(p.cx, p.cy) - isoX(p.x, p.y);
  const sy = isoY(p.cx, p.cy, p.cz) - isoY(p.x, p.y, p.z);
  return {
    a: p.ca + Math.PI / 2,
    dx: Math.round(h.dx * 0.25 + sx * 0.42),
    dy: Math.round(h.dy * 0.25 + sy * 0.36),
    front: sy > -8 ? true : h.front,
  };
}

interface RangedPose {
  a: number;
  dx: number;
  dy: number;
  front: boolean;
  raise: number;
  kick: number;
  muzzleDx: number;
  muzzleDy: number;
  dirX: number;
  dirY: number;
}

/** Ranged sprites point right and are pivoted at their grip. */
function rangedPose(g: Game, bob: number, sprite: Sprite): RangedPose {
  const { p } = g;
  const raise = clamp(p.rangedRaise, 0, 1);
  const e = easeInOut(raise);
  const aim = p.rangedT < 0.6 ? p.rangedAim : p.face;
  const screenA = seen(aim);
  const flip = LOOKS[p.look][1];
  const backRot = flip ? Math.PI + 0.55 : -0.55;
  const [hx, hy] = hand(p);
  const ox = isoX(p.x, p.y);
  const oy = isoY(p.x, p.y, p.z);
  let dx = lerp(flip ? -2 : 2, hx - ox, e);
  let dy = lerp(-18 - bob, hy - oy, e);
  let a = backRot + angDelta(backRot, screenA) * e;
  const kick = clamp(1 - p.rangedT / 0.11, 0, 1);
  const dirX = Math.cos(screenA);
  const dirY = Math.sin(screenA);
  dx -= dirX * 3.5 * kick * e;
  dy -= dirY * 3.5 * kick * e;
  a -= 0.09 * kick * e;
  if (p.shotT > 0 && p.rangedCd > 0) {
    const reload = clamp(1 - p.shotT / p.rangedCd, 0, 1);
    dy += 2.2 * reload ** 3 * e;
    a += 0.12 * Math.sin(reload * Math.PI) * e;
  }
  const muzzleDist = Math.max(8, sprite.w - sprite.ax - 1);
  return {
    a, dx, dy, front: raise > 0.55 && dirY > -0.35, raise, kick,
    muzzleDx: dx + dirX * muzzleDist, muzzleDy: dy + dirY * muzzleDist,
    dirX, dirY,
  };
}

const LINK: RGB[] = [hex('#6d5b47'), hex('#c4ad86')];
const INKY = hex('#17110f');

function drawChain(g: Game) {
  const { p, gfx: r } = g;
  const [hx, hy] = hand(p);
  const ex = isoX(p.cx, p.cy) - Math.cos(p.ca) * 11;
  const ey = isoY(p.cx, p.cy, p.cz) - Math.sin(p.ca) * 11;
  const [ox, oy] = [Math.round(isoX(p.x, p.y)), Math.round(isoY(p.x, p.y))];
  const d = Math.hypot(ex - hx, ey - hy);
  const n = Math.max(2, Math.round(d / 4));
  const sag = Math.max(0, 14 - d) * 0.4;
  const drop = p.cx + p.cy - p.x - p.y;
  for (let i = 0; i <= n; i++) {
    const k = i / n;
    const dx = Math.round(lerp(hx, ex, k)) - ox;
    const dy = Math.round(lerp(hy, ey, k) + Math.sin(k * Math.PI) * sag) - oy;
    const bias = Math.max(drop * k, -40) + (drop < -6 ? -2 : 2);
    r.dot(p.x, p.y, 0, 3, 3, INKY, 0, bias, dx - 1, dy - 1);
    r.dot(p.x, p.y, 0, i % 2 ? 1 : 2, i % 2 ? 2 : 1, LINK[i & 1], 0.2, bias + 0.5, dx, dy);
  }
}

function pose(g: Game) {
  const { p } = g;
  const dir = Math.cos((p.look * Math.PI) / 4);
  const walking = p.moving > 20 && p.dashT <= 0;
  const step = Math.sin(p.walk * Math.PI);
  let tilt = walking ? step * 1.4 + dir * 1.8 : 0;
  if (p.dashT > 0) tilt = (p.dashX - p.dashY) * 5;
  else if (p.act === 'wind') tilt = -Math.cos(seen(p.face)) * 3;
  else if (p.act === 'slam' || (p.act === 'recover' && p.t < 0.12)) tilt = Math.cos(seen(p.aim)) * 6;
  else if (p.act === 'sweep' || p.act === 'whirl') tilt = ((p.cx - p.x - (p.cy - p.y)) / REACH) * 2.2;
  return {
    tilt, wave: Math.floor(walking ? p.walk * 2 : g.time * 2.4) & 3, amp: walking || p.dashT > 0 ? 2 : 1,
    step: walking ? step * 3.4 : 0, bob: walking ? Math.round(Math.abs(step) * 2.2) : Math.sin(g.time * 2.4) > 0.4 ? 1 : 0,
  };
}

const GHOST: RGB = [0.82, 0.34, 0.12];
const TRAIL = [hex('#fff2b8'), hex('#ff9f3d'), hex('#d84a1b'), hex('#7b2010')];
const SICK = [hex('#e2f09a'), hex('#9ac05c'), hex('#7da057'), hex('#3c5c47')];
const GOLDEN = [hex('#fff2b8'), hex('#ffd08a'), hex('#dca645'), hex('#8a6a2a')];
const STEEL = [hex('#f4f8ff'), hex('#c8d8ea'), hex('#8a9cb8'), hex('#44506a')];

export function drawPlayer(g: Game) {
  const { p, gfx: r } = g;
  const { s } = g.art;
  const swinging = p.act === 'sweep' || p.act === 'whirl' || p.act === 'hurl';
  const h = hammerPose(g);
  const weapon = p.melee === 'cleaver' ? s.hatchet : p.melee === 'maul' ? s.maul : p.melee === 'hammer' ? s.hammer : null;
  if (p.dead) {
    // The robes fold into the floor and the weapon falls beside them.
    const k = clamp(p.deadT / 0.8, 0, 1);
    r.mark(MARK.shadow, p.x, p.y, 20, TRAIL[3], 0.7);
    r.spr(s.p_down, p.x, p.y, p.z, { clip: true, py: Math.round(s.p_down.ay * (1 - k * 0.78)), tilt: k * 8, amp: 2, wave: g.time * 2, self: 0.2 });
    r.spr(weapon ?? s.censer, p.x, p.y, p.z, { rot: 0.6 + k * 1.1, dx: 16 * k, dy: -16 + 12 * k, bias: 2 });
    return;
  }
  r.mark(MARK.shadow, p.x, p.y, 18, TRAIL[3], 0.7);
  if (swinging) r.mark(MARK.shadow, p.cx, p.cy, 10, TRAIL[3], 0.7);

  const q = pose(g);
  const [name, flip] = LOOKS[p.look];
  const hot = p.charge >= 1 && p.act === 'wind' && Math.floor(g.time * 16) % 2 === 0;
  const ranged = p.ranged === 'xbow' ? s.xbow : p.ranged === 'pistol' ? s.pistol : p.ranged === 'gonne' ? s.gonne : s.caster;
  const rp = ranged ? rangedPose(g, q.bob, ranged) : null;
  if (weapon) {
    const k = swinging && p.act !== 'hurl' ? swingPose(g, h) : p.melee === 'maul' ? { a: h.a * 1.05, dx: h.dx * 1.2, dy: h.dy - 5, front: h.front } : p.melee === 'cleaver' ? { a: h.a + 0.5, dx: h.dx + 2, dy: h.dy - 4, front: h.front } : h;
    r.spr(weapon, p.x, p.y, p.z, {
      rot: k.a, dx: k.dx, dy: k.dy - q.bob, bias: k.front ? 1.5 : -1.5, flash: hot ? 1 : 0,
      col: p.melee === 'hammer' ? [1, 0.7, 0.36] : undefined, self: p.melee === 'hammer' ? 0.12 : 0,
    });
  }
  // Ranged weapon rides on the back or in the off hand.
  if (ranged && rp) r.spr(ranged, p.x, p.y, p.z, {
    rot: rp.a, dx: rp.dx, dy: rp.dy, bias: rp.front ? 1.5 : -2,
    a: lerp(0.9, 1, rp.raise), flip: false, self: p.ranged === 'caster' ? 0.25 : 0,
    flash: rp.kick * 0.35,
  });
  const blink = p.inv > 0 && p.dashT <= 0 && p.flash <= 0 && Math.floor(g.time * 22) % 2 === 0;
  r.spr(s[name], p.x, p.y, p.z + q.bob, { flip, tilt: q.tilt, wave: q.wave, amp: q.amp, step: q.step, flash: p.flash > 0 ? 1 : 0, a: blink ? 0.5 : 1, self: 0.2 });

  if (p.melee === 'flail') {
    drawChain(g);
    const drop = p.cx + p.cy - p.x - p.y;
    r.spr(s.censer_s, p.cx, p.cy, p.cz, { rot: p.ca - Math.PI / 2, py: 13, bias: drop < -6 ? 0 : 3, self: 0.25 });
  }

  for (const w of p.ghosts) {
    const l = LOOKS[w.look];
    r.glow(s[l[0]], w.x, w.y, w.z, { flip: l[1], flash: 1, col: GHOST, a: (1 - w.t / 0.26) * 0.34, bias: -6 });
  }
  // Trail behind the striking head, oldest first.
  const ramp = p.melee === 'flail' ? (p.rot >= ROT_TAINT ? SICK : TRAIL) : p.melee === 'cleaver' ? STEEL : GOLDEN;
  const wide = p.melee === 'maul' ? 5 : p.melee === 'flail' ? 4 : 3;
  for (let i = 1; i < p.trail.length; i++) {
    const a = p.trail[i - 1];
    const b = p.trail[i];
    const k = 1 - b.t / 0.15;
    const w = Math.max(0.6, k * wide);
    const col = p.melee === 'flail' && p.rot >= ROT_TAINT ? SICK : ramp;
    r.stroke(a.x, a.y, b.x, b.y, w, w, col[k > 0.75 ? 0 : k > 0.5 ? 1 : k > 0.25 ? 2 : 3], 0.35 + k * 0.65, b.key + 16);
  }
  const glowCol: RGB = p.melee === 'flail' ? (p.rot >= ROT_TAINT ? [0.5, 0.68, 0.28] : [1, 0.58, 0.22]) : p.melee === 'hammer' || p.melee === 'maul' ? [1, 0.72, 0.36] : [0.82, 0.88, 0.98];
  r.halo(p.cx, p.cy, p.cz, swinging ? 30 : 16, glowCol, swinging ? 0.5 : 0.26);
  if (p.melee === 'flail' && swinging && Math.random() < 0.3) burst(g, p.cx + rand(-4, 4), p.cy, p.cz, 1, 'spark', 20);

  if (ranged && rp && rp.kick > 0) {
    const k = rp.kick;
    const col: RGB = p.ranged === 'pistol' ? hex('#ffd08a') : p.ranged === 'gonne' ? hex('#ff9f3d') : p.ranged === 'caster' ? hex('#e2f09a') : hex('#dce8ff');
    const mx = isoX(p.x, p.y) + rp.muzzleDx;
    const my = isoY(p.x, p.y, p.z) + rp.muzzleDy;
    const dx = rp.dirX;
    const dy = rp.dirY;
    const sx = -dy;
    const sy = dx;
    r.halo(p.x, p.y, p.z, 18, col, 0.55 * k, rp.muzzleDx, rp.muzzleDy);
    r.fdot(mx - 1, my - 1, 3, 3, col, k);
    r.stroke(mx - dx * 4, my - dy * 4, mx + dx * 10 * k, my + dy * 10 * k, 1, 1, hex('#fff2b8'), 0.8 * k);
    r.stroke(mx - sx * 4 * k, my - sy * 4 * k, mx + sx * 4 * k, my + sy * 4 * k, 1, 1, col, 0.75 * k);
  }
}
