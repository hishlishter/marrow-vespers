import { THEMES, cx2, hex, mk, type Cv, type RGB } from './art';
import { bossLamp, drawBoss } from './boss';
import { RNG, clamp, isoX, isoY, lerp } from './core';
import { GLOW } from './dungeon';
import { drawFoe, foeHeight } from './enemies';
import { drawFx, drawHazards, drawShots } from './fx';
import type { Game } from './game';
import { MARK } from './gl';
import { heightAt } from './paint';
import { drawPlayer } from './player';
import { BINS, castRow, clearRow, type Occ } from './shadow';
import type { Candle, Door, Drop, Prop, RoomKind } from './types';

const EMBER: RGB = [1, 0.62, 0.34];
const HALO: RGB = [1, 0.6, 0.25];
const GOLDEN: RGB = [1, 0.72, 0.36];
const BEYOND: Partial<Record<RoomKind, RGB>> = { relic: [1, 0.74, 0.3], chapel: [0.8, 0.88, 1], warden: [1, 0.2, 0.14], boss: [1, 0.2, 0.14] };
/** Sprites floating above the three altars of the armoury, keyed by weapon or vow id. */
const HUB_ICONS: Record<string, string> = {
  flail: 'censer', hammer: 'hammer', cleaver: 'hatchet', maul: 'maul',
  xbow: 'xbow', pistol: 'pistol', gonne: 'gonne', caster: 'caster',
  silence: 'skullcap', candle: 'marrow', flesh: 'femur', ash: 'censer', none: 'rosary',
};

const mix = (a: RGB, b: RGB, k: number): RGB => [lerp(a[0], b[0], k), lerp(a[1], b[1], k), lerp(a[2], b[2], k)];

/** Draw one frame of the room with its corner of view at a room pixel. */
export function drawScene(g: Game, camX: number, camY: number) {
  const { gfx: r, room: R, art, p, time } = g;
  const { s } = art;
  const th = THEMES[g.hour];
  r.begin(camX, camY, R.w, R.h);

  for (const q of R.pools) r.mark(MARK.pool, q.x, q.y, q.r * 1.25, HALO, 1, q.r, q.seed);
  drawHazards(g);
  for (const q of R.props) drawProp(g, q);
  for (const c of R.candles) drawCandle(g, c);
  for (const d of R.doors) if (d.shut > 0) drawGate(g, d);
  for (const d of g.drops) drawDrop(g, d);
  if (R.altar && !R.altar.used && R.altar.kind === 'relic') {
    const z = R.altar.z + 27 + Math.sin(time * 2) * 1.5;
    r.spr(s.reliquary, R.altar.x, R.altar.y, z, { bias: 30, self: 0.4 });
    r.halo(R.altar.x, R.altar.y, z + 14, 32, GOLDEN, 0.4);
  }
  if (R.hub) {
    // Each altar in the armoury keeps its promise hanging in the air above it.
    const l = g.store.get().loadout;
    for (const q of R.hub.spots) {
      const z = q.z + 32 + Math.sin(time * 2 + q.x * 0.02) * 1.5;
      const id = q.k === 'melee' ? (l.melee ?? 'flail') : q.k === 'ranged' ? (l.ranged ?? 'xbow') : (l.vow ?? 'none');
      const icon = s[HUB_ICONS[id] ?? 'rosary'] ?? s.reliquary;
      r.halo(q.x, q.y, z + 10, 30, q.k === 'vow' ? [0.82, 0.94, 0.72] : GOLDEN, 0.42);
      r.glow(icon, q.x, q.y, z, { bias: 34, px: icon.w * 0.5, py: icon.h * 0.5 });
    }
  }
  for (const f of g.foes) (f.b ? drawBoss : drawFoe)(g, f);
  drawPlayer(g);
  drawShots(g);
  drawFx(g);

  // Dust: each mote is a real point in the room, so it shows only where light catches it.
  for (const m of g.motes) {
    const z = 8 + ((m.z + time * m.s) % 96);
    r.dot(m.x * R.w + Math.sin(time * 0.4 + m.p) * 16, m.y * R.h + Math.cos(time * 0.3 + m.p) * 16, z, 1, 1, [1, 0.9, 0.72]);
  }
  for (const q of R.shafts) r.beam(q.x0, q.y0, q.x1, q.y1, q.w0, q.w1, q.c, 0.2 + g.dawn * 0.34);

  light(g);

  // What waits behind each unexplored door.
  if (!g.locked) {
    for (const d of R.doors) {
      const icon = { relic: s.rosary_s, chapel: s.marrow_s, warden: s.clapper_s, boss: s.mitre }[d.kind as string];
      if (!icon || g.floor.nodes[d.to].visited) continue;
      const z = (d.dir === 'n' || d.dir === 'w' ? 48 : 40) + Math.sin(time * 2.6) * 2;
      r.halo(d.x, d.y, z, 26, BEYOND[d.kind]!, 0.42);
      r.glow(icon, d.x, d.y, z, { bias: 40 });
    }
  }

  veil(g);
  const dawn = g.dawn;
  const low = p.hp === 1 && !p.dead ? Math.max(0, Math.sin(time * 6)) * 0.55 : 0;
  r.finish(R.art, {
    amb: mix(th.amb, [0.6, 0.44, 0.34], dawn * 0.8), sky: mix(th.sky, [0.86, 0.68, 0.5], dawn * 0.8), fog: mix(th.fog, [0.9, 0.55, 0.36], dawn * 0.7),
    rim: mix([0, 0, 0], th.moon, 0.3), time, bake: 1 + dawn * 1.6, wash: hex(g.wash.col), washA: Math.min(1, g.wash.a), fade: g.fade, pulse: low, sat: 1.14,
    mist: g.store.get().fog ? 1 : 0,
  });
}

function drawProp(g: Game, q: Prop) {
  const { gfx: r, p } = g;
  const s = g.art.s;
  const shake = q.shake > 0 ? Math.round(Math.sin(g.time * 90) * 2) : 0;
  if (q.k === 'pillar' || q.k === 'statue') {
    const spr = q.k === 'pillar' ? s.pillar : s.saint;
    const z = heightAt(g.room, q.x, q.y) + (q.k === 'statue' ? 13 : 0);
    // Stone thins out when it stands between the camera and the vessel.
    const dx = isoX(p.x, p.y) - isoX(q.x, q.y);
    const dy = isoY(p.x, p.y) - isoY(q.x, q.y);
    const veiled = p.x + p.y < q.x + q.y && Math.abs(dx) < 27 && dy > -spr.h - 6;
    r.spr(spr, q.x, q.y, z, { flip: q.flip, dx: shake, a: veiled ? 0.46 : 1, bias: q.k === 'statue' ? 8 : 0 });
    if (q.k === 'pillar') r.mark(MARK.shadow, q.x, q.y, 21, HALO, 0.6);
  } else if (q.k === 'urn' || q.k === 'heap') {
    r.mark(MARK.shadow, q.x, q.y, q.k === 'urn' ? 12 : 26, HALO, 0.55);
    r.spr(s[q.k], q.x, q.y, 0, { flip: q.flip, dx: shake });
  }
}

const WICKS = [[-12, -53], [0, -60], [12, -53]];

function drawCandle(g: Game, c: Candle) {
  const { gfx: r, time } = g;
  const { s } = g.art;
  r.mark(MARK.shadow, c.x, c.y, 14, HALO, 0.45);
  const { p } = g;
  const dx = isoX(p.x, p.y) - isoX(c.x, c.y);
  const dy = isoY(p.x, p.y) - isoY(c.x, c.y);
  r.spr(s.candelabrum, c.x, c.y, 0, { a: dy < 0 && dy > -62 && Math.abs(dx) < 20 ? 0.5 : 1 });
  if (c.glow > 0.3) WICKS.forEach(([dx, dy], i) => r.glow(s[`flame${Math.floor(time * 9 + c.seed + i * 1.3) % 3}`], c.x, c.y, 0, { dx, dy, px: 3, py: 9, bias: 0.5 }));
  if (c.glow > 0.4) r.halo(c.x, c.y, 58, 34, HALO, 0.42 * c.glow);
}

/** A fence of long bones lashed with cord rises across an exit. */
function drawGate(g: Game, d: Door) {
  const { gfx: r } = g;
  const { fence } = g.art.s;
  const across = d.dir === 'n' || d.dir === 's';
  const n = d.dir === 'n' || d.dir === 'w' ? 5 : 6;
  const at = (i: number): [number, number] => {
    const o = (i - (n - 1) / 2) * 10.4;
    return across ? [d.x + o, d.y + 6] : [d.x + 6, d.y + o];
  };
  for (let i = 0; i < n; i++) {
    const [x, y] = at(i);
    r.spr(fence, x, y, 0, { clip: true, py: Math.max(1, Math.round(fence.ay * d.shut)) + (i & 1), self: 0.08 });
  }
  if (d.shut < 0.7) return;
  const [x0, y0] = at(0);
  const [x1, y1] = at(n - 1);
  const ends = across ? [x0 - 5, y0, x1 + 5, y1] : [x0, y0 - 5, x1, y1 + 5];
  const key = Math.max(x0 + y0, x1 + y1) + 18;
  for (const [z, w, c] of [[17, 2.2, '#0b0809'], [17, 1, '#8b1d24']] as [number, number, string][])
    r.stroke(isoX(ends[0], ends[1]), isoY(ends[0], ends[1], z), isoX(ends[2], ends[3]), isoY(ends[2], ends[3], z), w, w, hex(c), 1, key);
}

function drawDrop(g: Game, d: Drop) {
  const { gfx: r, time } = g;
  const { s } = g.art;
  const z = heightAt(g.room, d.x, d.y) + 5 + Math.sin(time * 3 + d.x) * 2 + (d.t < 0.3 ? Math.sin((d.t / 0.3) * Math.PI) * 18 : 0);
  r.mark(MARK.shadow, d.x, d.y, 11, HALO, 0.6);
  r.spr(d.k === 'relic' ? s.reliquary : s.votive, d.x, d.y, z, { self: 0.4 });
  if (d.k === 'candle') r.glow(s[`flame${Math.floor(time * 9) % 3}`], d.x, d.y, z, { dy: -13, px: 3, py: 9, bias: 0.5 });
  r.halo(d.x, d.y, z + 14, 30, GOLDEN, 0.42);
}

/* ----------------------------------------------------------------- light */

/** Shadow map rows: one per candle stand, then the vessel's ember, the censer, and up to four enemies. */
const EMBER_ROW = 12;
const CENSER_ROW = 13;
const FOE_ROW = 14;

function light(g: Game) {
  const { gfx: r, room: R, p, time } = g;
  const th = THEMES[g.hour];
  const row = (i: number) => i * BINS * 4;
  const hard = R.props.flatMap((q) => q.occ);
  const dyn: Occ[] = [];
  const self: Occ = { x: p.x, y: p.y, r: 9, h: 58 };
  if (!p.dead) dyn.push(self);
  const own = new Map<number, Occ>();
  for (const f of g.foes) {
    if (f.spawn > 0 || f.z > 40) continue;
    const o: Occ = { x: f.x, y: f.y, r: f.b ? 22 : f.r * 0.85, h: Math.min(68, foeHeight(f) + f.z) };
    own.set(f.id, o);
    dyn.push(o);
  }
  const shadows = (i: number, x: number, y: number, rad: number, skip?: Occ) => {
    clearRow(r.shadow, row(i));
    castRow(r.shadow, row(i), x, y, rad, hard);
    castRow(r.shadow, row(i), x, y, rad, dyn, skip);
    return i;
  };

  R.candles.forEach((c, i) => {
    if (c.glow <= 0.01) return;
    r.shadow.set(c.stat, row(i));
    castRow(r.shadow, row(i), c.x, c.y, GLOW, dyn);
    const k = c.glow * (1 + Math.sin(time * 9 + c.seed) * 0.035 + Math.sin(time * 23 + c.seed * 3) * 0.03);
    r.lamp(c.x, c.y, 62, GLOW * (0.9 + k * 0.1), th.flame, 1.5 * k, i);
  });
  for (const v of R.vigils) {
    const f = Math.floor(time * 9 + v.x) % 3;
    r.glow(g.art.s[`flame${f}`], v.x, v.y, v.z, { px: 3, py: 9, bias: 8 });
    r.halo(v.x, v.y, v.z + 4, 15, HALO, 0.4);
    r.lamp(v.x, v.y, v.z + 10, 74, th.flame, 0.5);
  }

  const sick = clamp((p.rot - 30) / 60, 0, 1);
  if (!p.dead) {
    const er = (g.mods.marrow ? 200 : 146) * (1 - sick * 0.14) * g.mods.lightRadius;
    shadows(EMBER_ROW, p.x, p.y, er, self);
    r.lamp(p.x + 5, p.y + 5, p.z + 36, er, mix(EMBER, [0.6, 0.86, 0.42], sick), 1.05, EMBER_ROW);
  }
  const hot = p.act === 'sweep' || p.act === 'whirl' || p.act === 'hurl';
  if (!p.dead || p.deadT < 1) {
    const cr = hot ? 235 : 104;
    shadows(CENSER_ROW, p.cx, p.cy, cr);
    r.lamp(p.cx, p.cy, p.cz + 8, cr, mix([1, 0.64, 0.3], [0.62, 0.9, 0.34], sick), (hot ? 1.5 : 0.5) * (1 + Math.sin(time * 31) * 0.05), CENSER_ROW);
  }
  let next = FOE_ROW;
  for (const f of g.foes) {
    if (f.spawn > 0) continue;
    if (f.b) bossLamp(g, f, shadows(next++, f.x + 10, f.y + 10, 270, own.get(f.id)));
    else if (f.kind === 'chandler') r.lamp(f.x, f.y, 66, 128, th.flame, 0.95, next < FOE_ROW + 4 ? shadows(next++, f.x, f.y, 128, own.get(f.id)) : -1);
    else if (f.elite) r.lamp(f.x + 6, f.y + 6, 70, 84, GOLDEN, 0.5);
  }

  if (R.exit) r.lamp(R.exit.x, R.exit.y + 8, 6, 170 * R.exit.open, [1, 0.56, 0.24], 1.2);
  if (R.hub) {
    for (const q of R.hub.spots) r.lamp(q.x + 12, q.y + 14, q.z + 58, 150, q.k === 'vow' ? [0.82, 0.94, 0.72] : q.k === 'ranged' ? [0.78, 0.86, 1] : GOLDEN, 0.75);
    r.lamp(R.hub.exit.x, R.hub.exit.y + 10, 34, 190, [1, 0.56, 0.24], 0.85 + Math.sin(time * 2.2) * 0.08);
  }
  if (R.altar && !R.altar.used) r.lamp(R.altar.x + 14, R.altar.y + 14, R.altar.z + 56, 140, R.altar.kind === 'relic' ? GOLDEN : [0.8, 0.86, 1], 0.7);
  for (const d of g.drops) r.lamp(d.x + 4, d.y + 4, 24, d.k === 'relic' ? 116 : 78, GOLDEN, 0.95);
  for (const q of R.pools) r.lamp(q.x, q.y, 16, q.r * 2.3, [0.45, 1, 0.4], 0.16);
  // Open exits breathe a little of what lies beyond.
  if (!g.locked) for (const d of R.doors) r.lamp(d.x + (d.dir === 'w' ? 14 : 0), d.y + (d.dir === 'n' ? 14 : 0), 34, 104, g.floor.nodes[d.to].visited ? th.flame : BEYOND[d.kind] ?? th.flame, g.floor.nodes[d.to].visited ? 0.25 : 0.8);
}

/* ------------------------------------------------------------ corruption */

const lace: { cv: Cv; step: number; w: number; h: number } = { cv: mk(1, 1), step: -1, w: 0, h: 0 };

/** Corruption grows in from the edges of sight. */
function veil(g: Game) {
  const { W, H } = g.gfx;
  const step = g.p.rot < 25 ? 0 : Math.ceil((g.p.rot - 25) / 3);
  if (step === lace.step && W === lace.w && H === lace.h) return;
  Object.assign(lace, { cv: mk(W, H), step, w: W, h: H });
  const c = cx2(lace.cv);
  const line = (x0: number, y0: number, x1: number, y1: number, w: number) => {
    const n = Math.max(1, Math.ceil(Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0))));
    for (let i = 0; i <= n; i++) c.fillRect(Math.round(lerp(x0, x1, i / n)) - (w >> 1), Math.round(lerp(y0, y1, i / n)) - (w >> 1), w, w);
  };
  const rng = new RNG(77);
  const count = step ? Math.round((W + H) / 26) : 0;
  for (let i = 0; i < count; i++) {
    const side = rng.int(0, 3);
    let x = side === 0 ? 0 : side === 1 ? W : rng.range(0, W);
    let y = side === 2 ? 0 : side === 3 ? H : rng.range(0, H);
    let a = [0, Math.PI, Math.PI / 2, -Math.PI / 2][side];
    const len = Math.round(rng.range(3, 13) * (step / 25) * 1.5);
    for (let k = 0; k < len; k++) {
      a += rng.range(-0.62, 0.62);
      const nx = x + Math.cos(a) * 6;
      const ny = y + Math.sin(a) * 6;
      const t = k / len;
      c.fillStyle = '#121a16';
      line(x, y, nx, ny, t < 0.4 ? 5 : 3);
      c.fillStyle = t < 0.4 ? '#3c5c47' : '#5d8050';
      line(x, y, nx, ny, t < 0.4 ? 2 : 1);
      if (rng.chance(0.22)) {
        const q = a + rng.pick([-1, 1]) * 0.9;
        line(nx, ny, nx + Math.cos(q) * 9, ny + Math.sin(q) * 9, 1);
      }
      x = nx;
      y = ny;
    }
  }
  g.gfx.veins(lace.cv);
}
