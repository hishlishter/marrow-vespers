import type { Art } from './art';
import { HOURS, type EnemyKind } from './content';
import { AX, RNG, TAU, clamp } from './core';
import { heightAt, paintRoom, type RoomArt } from './paint';
import { BINS, castRow, clearRow, type Occ } from './shadow';
import type { Dais, Dir, Door, Floor, FloorNode, Hub, Prop, PropKind, Room, RoomKind, Solid, SpawnReq } from './types';

/** Side of one path-finding cell. */
export const NAV = 16;
/** How far candlelight reaches. */
export const GLOW = 205;

export const OPPOSITE: Record<Dir, Dir> = { n: 's', s: 'n', e: 'w', w: 'e' };
const STEP: Record<Dir, [number, number]> = { n: [0, -1], s: [0, 1], e: [1, 0], w: [-1, 0] };

/* ------------------------------------------------------------------ floor */

export function genFloor(rng: RNG, hour: number, loop: number): Floor {
  const nodes: FloorNode[] = [];
  const taken = new Set<string>();
  const add = (gx: number, gy: number, kind: RoomKind, step: number): FloorNode => {
    const n: FloorNode = {
      id: nodes.length, gx, gy, kind, links: {}, seen: false, visited: false, step, relic: false,
      cleared: kind === 'start' || kind === 'relic' || kind === 'chapel',
    };
    nodes.push(n);
    taken.add(`${gx},${gy}`);
    return n;
  };
  const branch = (from: FloorNode, kind: RoomKind, dirs: Dir[]): FloorNode | null => {
    for (const d of rng.shuffle([...dirs])) {
      const gx = from.gx + STEP[d][0];
      const gy = from.gy + STEP[d][1];
      if (taken.has(`${gx},${gy}`)) continue;
      const n = add(gx, gy, kind, from.step + 1);
      from.links[d] = n.id;
      n.links[OPPOSITE[d]] = from.id;
      return n;
    }
    return null;
  };
  const side = (from: FloorNode[], kind: RoomKind) => {
    for (const n of rng.shuffle([...from])) if (branch(n, kind, ['w', 'e', 's', 'n'])) return;
  };

  const start = add(0, 0, 'start', 0);
  if (hour === 4) {
    branch(start, 'boss', ['n']);
    branch(start, 'chapel', ['e', 'w']);
    return { hour, nodes };
  }
  // The way runs away from the camera: north and west, so exits stay in sight.
  const count = [3, 3, 4, 4][hour] + (loop > 0 ? 1 : 0);
  const path: FloorNode[] = [start];
  for (let i = 0; i < count; i++) path.push(branch(path[i], 'combat', i === 0 ? ['n'] : ['n', 'w'])!);
  branch(path[count], 'warden', ['n', 'w']);
  if (hour === 0 && loop === 0) path[1].relic = true;
  side(path.slice(1, count), 'relic');
  side(path.slice(2, count + 1), 'chapel');
  return { hour, nodes };
}

const POOLS: [EnemyKind, number][][] = [
  [['ossicle', 5], ['penitent', 4]],
  [['ossicle', 4], ['penitent', 4], ['snuffer', 3], ['chandler', 4]],
  [['ossicle', 3], ['penitent', 3], ['snuffer', 3], ['chandler', 3], ['chorister', 4]],
  [['ossicle', 3], ['penitent', 4], ['snuffer', 2], ['chandler', 3], ['chorister', 3], ['sexton', 3]],
];
const COST: Record<EnemyKind, number> = { ossicle: 1, penitent: 2, snuffer: 2, chandler: 3, chorister: 4, sexton: 6, bishop: 99 };
const LIMIT: Partial<Record<EnemyKind, number>> = { sexton: 1, chorister: 2, chandler: 2, snuffer: 2 };

function makeWaves(rng: RNG, node: FloorNode, hour: number, loop: number): SpawnReq[][] {
  const depth = hour + loop * 5;
  if (node.kind === 'warden') {
    const adds: SpawnReq[] = Array.from({ length: 2 + Math.min(3, Math.floor(depth / 2)) }, () => ({ kind: 'ossicle' }));
    return [[{ kind: HOURS[hour].warden!.kind, elite: true, warden: true }, ...adds]];
  }
  if (node.kind !== 'combat') return [];
  if (depth === 0 && node.step === 1) {
    return [[{ kind: 'ossicle' }, { kind: 'ossicle' }, { kind: 'ossicle' }], [{ kind: 'penitent' }, { kind: 'penitent' }]];
  }
  const budget = 5.5 + depth * 2.3 + node.step * 1.2;
  const count = budget > 11 ? 3 : 2;
  const pool = POOLS[Math.min(hour, 3)];
  return Array.from({ length: count }, (_, w) => {
    let b = (budget / count) * (0.85 + w * 0.2);
    const wave: SpawnReq[] = [];
    while (b >= 1 && wave.length < 8) {
      const fit = pool.filter(([k]) => COST[k] <= b + 0.6 && wave.filter((e) => e.kind === k).length < (LIMIT[k] ?? 9));
      if (!fit.length) break;
      let r = rng.next() * fit.reduce((s, f) => s + f[1], 0);
      const [kind] = fit.find((f) => (r -= f[1]) <= 0) ?? fit[0];
      const elite = depth > 0 && rng.chance(0.05 + depth * 0.03);
      wave.push({ kind, elite });
      b -= COST[kind] + (elite ? 1.5 : 0);
    }
    return wave;
  });
}

/* ------------------------------------------------------------------- room */

/** Footprint in world units, blows to break, and what it blocks light with: offset along its length, radius, height. */
const BODY: Record<PropKind, { w: number; h: number; hp: number; occ: [number, number, number][] }> = {
  pillar: { w: 24, h: 24, hp: 0, occ: [[0, 14, 82]] },
  statue: { w: 32, h: 32, hp: 0, occ: [[0, 14, 78]] },
  sarcophagus: { w: 93, h: 40, hp: 0, occ: [[-30, 18, 30], [0, 18, 30], [30, 18, 30]] },
  altar: { w: 90, h: 40, hp: 0, occ: [[-28, 18, 28], [0, 18, 28], [28, 18, 28]] },
  throne: { w: 58, h: 40, hp: 0, occ: [[-10, 18, 90], [10, 18, 90]] },
  urn: { w: 15, h: 15, hp: 1, occ: [[0, 7, 30]] },
  heap: { w: 38, h: 32, hp: 2, occ: [[0, 17, 22]] },
};

/** Lengths of the northern and western wall, in columns. */
const SIZES: Record<RoomKind, [number, number][]> = {
  hub: [[368, 280]],
  start: [[384, 320]],
  combat: [[448, 320], [512, 320], [384, 384], [448, 384], [576, 320], [384, 448]],
  relic: [[320, 320]],
  chapel: [[320, 320]],
  warden: [[512, 384], [448, 448]],
  boss: [[512, 448]],
};

export function buildRoom(node: FloorNode, floor: Floor, art: Art, loop: number, rng: RNG): Room {
  const hour = floor.hour;
  const [lu, lv] = rng.pick(SIZES[node.kind]);
  const w = lu * AX;
  const h = lv * AX;
  const cx = w / 2;
  const cy = h / 2;

  const spots: Record<Dir, [number, number]> = { n: [cx, 0], s: [cx, h], w: [0, cy], e: [w, cy] };
  const doors: Door[] = (Object.entries(node.links) as [Dir, number][]).map(([dir, to]) => ({
    dir, to, x: spots[dir][0], y: spots[dir][1], kind: floor.nodes[to].kind, shut: 0,
  }));

  const props: Prop[] = [];
  const solids: Solid[] = [];
  const dais: Dais[] = [];
  const lanes: Solid[] = [
    { x: cx - 48, y: -10, w: 96, h: 96 },
    { x: cx - 48, y: h - 86, w: 96, h: 96 },
    { x: -10, y: cy - 48, w: 96, h: 96 },
    { x: w - 86, y: cy - 48, w: 96, h: 96 },
  ];
  const hits = (a: Solid, b: Solid, gap: number) =>
    a.x < b.x + b.w + gap && a.x + a.w + gap > b.x && a.y < b.y + b.h + gap && a.y + a.h + gap > b.y;

  const put = (k: PropKind, x: number, y: number, gap = 40, force = false, along = true): boolean => {
    const f = BODY[k];
    const [fw, fh] = along ? [f.w, f.h] : [f.h, f.w];
    const s: Solid = { x: x - fw / 2, y: y - fh / 2, w: fw, h: fh };
    if (!force) {
      if (s.x < 14 || s.x + s.w > w - 5 || s.y < 14 || s.y + s.h > h - 5) return false;
      if (lanes.some((l) => hits(s, l, 2)) || solids.some((o) => hits(s, o, gap))) return false;
    }
    const occ = f.occ.map(([o, r, high]): Occ => ({ x: x + (along ? o : 0), y: y + (along ? 0 : o), r, h: high }));
    props.push({ k, x, y, along, flip: rng.chance(0.5), hp: f.hp, solid: s, occ, shake: 0, dead: false });
    solids.push(s);
    return true;
  };
  const raise = (x: number, y: number, hu: number, hv: number, steps: number) =>
    dais.push({ u0: x / AX - hu, v0: y / AX - hv, u1: x / AX + hu, v1: y / AX + hv, steps });

  const fx = (f: number) => w * f;
  const fy = (f: number) => h * f;
  let altar: Room['altar'] = null;
  let hub: Hub | null = null;

  if (node.kind === 'hub') {
    // The armoury: a raised dais with three altars (melee, ranged, vow) and a gate to the north.
    raise(cx, cy - 34, 156, 66, 2);
    const ax = [fx(0.25), fx(0.5), fx(0.75)];
    const ay = fy(0.335);
    for (const x of ax) put('altar', x, ay, 0, true);
    for (const [a, b] of [[0.09, 0.16], [0.91, 0.16], [0.09, 0.66], [0.91, 0.66]]) put('pillar', fx(a), fy(b));
    put('statue', fx(0.3), fy(0.585));
    put('statue', fx(0.7), fy(0.585));
    for (const [a, b] of [[0.16, 0.88], [0.5, 0.9], [0.84, 0.88]]) put('urn', fx(a), fy(b), 12);
    hub = {
      spots: [
        { k: 'melee', x: ax[0], y: ay, z: 0 },
        { k: 'ranged', x: ax[1], y: ay, z: 0 },
        { k: 'vow', x: ax[2], y: ay, z: 0 },
      ],
      exit: { x: cx, y: 0 },
    };
    // The gate north of the armoury: painted and walkable like any arch, but it leads into the night.
    doors.push({ dir: 'n', to: node.id, x: cx, y: 0, kind: 'hub', shut: 0 });
  } else if (node.kind === 'start') {
    raise(cx, cy, 62, 46, 2);
    put('sarcophagus', cx, cy, 0, true);
    put('statue', fx(0.2), fy(0.2));
    put('statue', fx(0.82), fy(0.2));
    put('statue', fx(0.2), fy(0.82));
    put('urn', fx(0.72), fy(0.76), 10);
    put('urn', fx(0.78), fy(0.7), 6);
    put('heap', fx(0.88), fy(0.88), 10);
  } else if (node.kind === 'relic') {
    raise(cx, cy, 60, 44, 2);
    put('altar', cx, cy, 0, true);
    for (const [a, b] of [[0.18, 0.2], [0.82, 0.2], [0.18, 0.82]]) put('pillar', fx(a), fy(b));
    put('heap', fx(0.86), fy(0.86), 10);
    altar = { x: cx, y: cy, z: 0, kind: 'relic', used: false, armed: true };
  } else if (node.kind === 'chapel') {
    raise(cx, cy, 40, 40, 2);
    put('statue', cx, cy, 0, true);
    for (const [a, b] of [[0.2, 0.2], [0.8, 0.2], [0.2, 0.8], [0.8, 0.8]]) put('pillar', fx(a), fy(b));
    altar = { x: cx, y: cy, z: 0, kind: 'chapel', used: false, armed: true };
  } else if (node.kind === 'boss') {
    dais.push({ u0: lu / 2 - 56, v0: -60, u1: lu / 2 + 56, v1: 66, steps: 2 });
    put('throne', cx, 30, 0, true);
    for (const [a, b] of [[0.16, 0.36], [0.84, 0.36], [0.16, 0.84], [0.84, 0.84]]) put('pillar', fx(a), fy(b));
  } else if (node.kind === 'warden') {
    for (const [a, b] of [[0.2, 0.24], [0.8, 0.24], [0.2, 0.78], [0.8, 0.78]]) put('pillar', fx(a), fy(b));
    put('statue', fx(0.32), 34);
    put('statue', fx(0.68), 34);
  } else {
    const layout = rng.int(0, 6);
    if (layout === 0) {
      const n = Math.round(lu / 150);
      for (let i = 0; i < n; i++) for (const b of [0.28, 0.72]) put('pillar', fx((i + 0.75) / (n + 0.5)), fy(b));
    } else if (layout === 1) {
      raise(cx, cy, 58, 40, 1);
      put('sarcophagus', cx, cy, 0, true);
      for (const [a, b] of [[0.22, 0.24], [0.78, 0.24], [0.22, 0.78], [0.78, 0.78]]) put('pillar', fx(a), fy(b));
    } else if (layout === 2) {
      for (const a of [0.2, 0.42, 0.62, 0.84]) for (const b of [0.27, 0.74]) put('sarcophagus', fx(a), fy(b), 34, false, false);
    } else if (layout === 3) {
      for (let i = 0; i < 6; i++) put('pillar', cx + Math.cos((i / 6) * TAU + 0.4) * w * 0.27, cy + Math.sin((i / 6) * TAU + 0.4) * h * 0.29);
    } else if (layout === 4) {
      put('statue', fx(0.28), fy(0.3));
      put('statue', fx(0.72), fy(0.3));
      put('heap', cx, cy);
      put('sarcophagus', fx(0.26), fy(0.78));
      put('sarcophagus', fx(0.76), fy(0.72), 34, false, false);
    } else if (layout === 5) {
      raise(cx, cy, 74, 60, 2);
      for (const [a, b] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) put('pillar', cx + a * 62, cy + b * 44, 20, true);
    } else {
      for (let i = 0; i < 26 && solids.length < 7; i++)
        put(rng.pick(['pillar', 'pillar', 'heap', 'sarcophagus']), rng.range(fx(0.1), fx(0.9)), rng.range(fy(0.12), fy(0.9)), 52, false, rng.chance(0.5));
    }
  }
  if (node.kind === 'combat' || node.kind === 'warden') {
    for (let i = 0; i < 3; i++) put('heap', rng.pick([36, w - 26, rng.range(fx(0.1), fx(0.9))]), rng.chance(0.5) ? 34 : h - 24, 14);
    const urns = rng.int(4, 7);
    for (let i = 0; i < 40 && props.filter((p) => p.k === 'urn').length < urns; i++) {
      const wall = rng.chance(0.5);
      put('urn', wall ? rng.pick([24, w - 16]) : rng.range(fx(0.05), fx(0.95)), wall ? rng.range(24, h - 16) : rng.pick([24, h - 16]), 5);
    }
  }
  if (altar) altar.z = heightAt({ dais } as Room, altar.x, altar.y);
  if (hub) for (const s of hub.spots) s.z = heightAt({ dais } as Room, s.x, s.y);

  // Candle stands: spread along the walls and beside stone, never in a doorway.
  const share = node.kind === 'boss' || node.kind === 'hub' ? 1 : node.cleared ? (node.kind === 'start' ? 0.55 : 1) : [0.58, 0.5, 0.42, 0.36, 1][hour];
  const options: [number, number][] = [
    [fx(0.14), 27], [fx(0.34), 27], [fx(0.66), 27], [fx(0.86), 27],
    [27, fy(0.16)], [27, fy(0.34)], [27, fy(0.68)], [27, fy(0.88)],
    [fx(0.26), h - 20], [fx(0.74), h - 20], [w - 20, fy(0.24)], [w - 20, fy(0.76)],
    ...props.filter((p) => p.k === 'pillar' || p.k === 'sarcophagus' || p.k === 'statue').map((p): [number, number] => {
      const s = rng.pick([-1, 1]);
      return rng.chance(0.5) ? [p.x + s * (p.solid.w / 2 + 17), p.y + 6] : [p.x + 6, p.y + s * (p.solid.h / 2 + 17)];
    }),
  ];
  const stands: [number, number][] = [];
  const want = node.kind === 'hub' ? 10 : node.kind === 'boss' ? 9 : node.kind === 'combat' || node.kind === 'warden' ? rng.int(7, 9) : 6;
  for (const [x, y] of rng.shuffle(options)) {
    if (stands.length >= want) break;
    const me: Solid = { x: x - 7, y: y - 7, w: 14, h: 14 };
    if (x < 20 || x > w - 14 || y < 20 || y > h - 14) continue;
    if (lanes.some((l) => hits(me, l, -10)) || solids.some((o) => hits(me, o, 1))) continue;
    if (stands.some(([a, b]) => Math.hypot(a - x, b - y) < 118)) continue;
    stands.push([Math.round(x), Math.round(y)]);
  }
  const candles = stands.map(([x, y], i) => {
    const lit = i / Math.max(1, stands.length) < share;
    return { x, y, lit, glow: lit ? 1 : 0, seed: rng.range(0, 99), delay: 0, stat: new Float32Array(BINS * 4) };
  });

  const nw = Math.floor(w / NAV);
  const nh = Math.floor(h / NAV);
  const pools: Room['pools'] = [];
  if (node.kind === 'combat' && hour > 0) {
    const n = rng.int(0, Math.min(3, 1 + hour));
    for (let i = 0; i < n; i++) {
      const p = { x: rng.range(fx(0.18), fx(0.82)), y: rng.range(fy(0.2), fy(0.82)), r: rng.range(26, 42), seed: rng.range(0, 99) };
      if (!pools.some((q) => Math.hypot(q.x - p.x, q.y - p.y) < 120)) pools.push(p);
    }
  }

  const room: Room = {
    id: node.id, kind: node.kind, w, h, lu, lv, wall: node.kind === 'boss' ? 160 : 128, props, solids, candles, doors, pools, dais,
    shafts: [], vigils: [], window: null, nav: new Uint8Array(nw * nh), nw, nh, art: null as unknown as RoomArt,
    waves: node.cleared ? [] : makeWaves(rng, node, hour, loop), altar, exit: null, hub,
  };
  settleRoom(room);
  room.art = paintRoom(room, art, hour, rng);
  return room;
}

/** Recompute what depends on standing stone: paths and candle shadows. */
function settleRoom(R: Room) {
  for (let y = 0; y < R.nh; y++)
    for (let x = 0; x < R.nw; x++) {
      const px = (x + 0.5) * NAV;
      const py = (y + 0.5) * NAV;
      // Nobody fits against the two walls, so paths keep a cell away from them.
      R.nav[y * R.nw + x] = !x || !y || R.solids.some((s) => px > s.x - 9 && px < s.x + s.w + 9 && py > s.y - 9 && py < s.y + s.h + 9) ? 1 : 0;
    }
  const occ = R.props.flatMap((p) => p.occ);
  for (const c of R.candles) {
    clearRow(c.stat);
    castRow(c.stat, 0, c.x, c.y, GLOW, occ);
  }
}

export function removeProp(R: Room, p: Prop) {
  p.dead = true;
  R.props = R.props.filter((q) => q !== p);
  R.solids = R.solids.filter((s) => s !== p.solid);
  settleRoom(R);
}

/** Cell of the path grid under a point. */
export const cellAt = (R: Room, x: number, y: number) =>
  clamp(Math.floor(y / NAV), 0, R.nh - 1) * R.nw + clamp(Math.floor(x / NAV), 0, R.nw - 1);
