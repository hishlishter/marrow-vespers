import { THEMES, type Art, type RGB, type Tex } from './art';
import { AX, RNG, TAU, clamp, isoX, isoY } from './core';
import type { Dir, Prop, Room } from './types';

/**
 * Isometric room painter.
 *
 * A room is painted once, pixel by pixel, from true geometry: every pixel gets
 * its colour, the way its surface faces and its place in the world. The GPU
 * lights it from there, so carved lids, pilasters and steps react to every
 * flame in the room.
 *
 * Lengths here are measured in wall columns (u along the northern wall, v along
 * the western one): one unit is one screen column.
 */
export const FLOOR = 1;
export const WALL = 2;
export const SOLID = 3;
/** Height of one step of a dais, and how deep it is. */
export const RISE = 6;
export const TREAD = 10;

const CAP = 14; // wall thickness
const LIP = 9; // kerb width
const KERB = 8; // kerb height
const DEEP = 80; // how far the masonry shows below the floor
const REACH = 74; // length of the causeways
const HALF = 22; // half their width
const PIL = 6; // how far pilasters stand out

export interface RoomArt {
  w: number;
  h: number;
  /** Where the north-western corner of the floor sits in the picture. */
  ox: number;
  oy: number;
  col: Uint8ClampedArray;
  nrm: Uint8ClampedArray;
  pos: Int16Array;
  /** Light that never changes: moonlight through windows. */
  bake: Uint8ClampedArray;
  /** Region changed since the last upload: x0, y0, x1, y1. */
  dirty: [number, number, number, number] | null;
}

/* ------------------------------------------------------- shading registers */

let r = 0;
let g = 0;
let b = 0;
/** Facing: along the surface, up it (or south, on a floor), and out of it. */
let tx = 0;
let ty = 0;
let tz = 1;
let wet = 0;
let shine = 0;
/** Pixel being painted. */
let PX = 0;
let PY = 0;

/** Sets the registers for a point of a surface; returning false leaves it unpainted. */
type Shade = (a: number, b: number) => boolean | void;

const mod = (a: number, n: number) => ((a % n) + n) % n;
const smooth = (t: number) => t * t * (3 - 2 * t);
const hash = (x: number, y: number) => {
  let h = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};
function noise(x: number, y: number) {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const fx = smooth(x - ix);
  const fy = smooth(y - iy);
  const a = hash(ix, iy);
  const c = hash(ix, iy + 1);
  return (a + (hash(ix + 1, iy) - a) * fx) * (1 - fy) + (c + (hash(ix + 1, iy + 1) - c) * fx) * fy;
}
const mul = (k: number) => {
  r *= k;
  g *= k;
  b *= k;
};
const plain = () => {
  tx = ty = 0;
  tz = 1;
  wet = shine = 0;
};
const paint = (c: RGB, k = 1) => {
  r = c[0] * k;
  g = c[1] * k;
  b = c[2] * k;
  plain();
};

function sample(t: Tex, x: number, y: number, m: RGB, upright: boolean): boolean {
  const i = clamp(Math.floor(y), 0, t.h - 1) * t.w + mod(Math.floor(x), t.w);
  if (t.c[i * 4 + 3] < 128) return false;
  r = t.c[i * 4] * m[0];
  g = t.c[i * 4 + 1] * m[1];
  b = t.c[i * 4 + 2] * m[2];
  tx = t.n[i * 3];
  ty = upright ? -t.n[i * 3 + 1] : t.n[i * 3 + 1];
  tz = t.n[i * 3 + 2];
  wet = shine = 0;
  return true;
}

const STONE: RGB[] = [[50, 45, 45], [76, 70, 66], [104, 97, 90], [134, 126, 115], [168, 158, 143]];
const WOOD: RGB[] = [[40, 24, 17], [62, 38, 25], [88, 55, 33], [118, 77, 45], [150, 104, 62]];
const CLOTH: RGB[] = [[56, 13, 19], [88, 20, 27], [116, 29, 34], [142, 40, 42], [170, 58, 52]];
const PLAIN: RGB = [1.06, 1.01, 0.96];
const GOLD: RGB = [190, 138, 58];

/** Mottled material: a five-tone ramp picked by noise around a level. */
function grain(p: RGB[], a: number, c: number, seed: number, level: number) {
  const q = noise(a * 0.17 + seed, c * 0.17 + seed * 3) * 1.6 + hash(Math.floor(a) + seed * 31, Math.floor(c)) * 0.8 - 1.2 + level;
  paint(p[clamp(Math.round(q), 0, 4)]);
  tx = (hash(Math.floor(a) + 7, Math.floor(c) + seed) - 0.5) * 0.2;
  ty = (hash(Math.floor(a) + seed, Math.floor(c) + 13) - 0.5) * 0.2;
}

/* ---------------------------------------------------------------- painter */

class Painter {
  readonly a: RoomArt;
  constructor(lu: number, lv: number, wall: number) {
    const ox = lv + REACH + 6;
    const oy = wall + CAP + 6;
    const w = ox + lu + REACH + 6;
    const h = oy + Math.ceil((lu + lv) / 2) + DEEP + 44;
    const n = w * h * 4;
    this.a = {
      w, h, ox, oy, col: new Uint8ClampedArray(n), nrm: new Uint8ClampedArray(n), pos: new Int16Array(n), bake: new Uint8ClampedArray(n), dirty: null,
    };
  }

  /** Write one pixel; the facing is given along world axes. */
  put(X: number, Y: number, u: number, v: number, z: number, type: number, nx: number, ny: number, nz: number) {
    const { a } = this;
    const px = X + a.ox;
    const py = Y + a.oy;
    if (px < 0 || py < 0 || px >= a.w || py >= a.h) return;
    const i = (py * a.w + px) * 4;
    a.col[i] = r;
    a.col[i + 1] = g;
    a.col[i + 2] = b;
    a.col[i + 3] = 255;
    const l = 127.5 / Math.hypot(nx, ny, nz);
    a.nrm[i] = nx * l + 127.5;
    a.nrm[i + 1] = ny * l + 127.5;
    a.nrm[i + 2] = nz * l + 127.5;
    a.nrm[i + 3] = wet;
    a.pos[i] = u * AX * 8;
    a.pos[i + 1] = v * AX * 8;
    a.pos[i + 2] = z * 8;
    a.pos[i + 3] = type | ((shine | 0) << 2);
  }

  /** Level surface at height z. */
  top(u0: number, v0: number, u1: number, v1: number, z: number, f: Shade, type = SOLID) {
    const y1 = Math.ceil((u1 + v1) / 2 - z) + 1;
    for (let Y = Math.floor((u0 + v0) / 2 - z) - 1; Y <= y1; Y++) {
      const m = Y + 0.5 + z;
      const x1 = Math.ceil(2 * Math.min(u1 - m, m - v0)) + 1;
      for (let X = Math.floor(2 * Math.max(u0 - m, m - v1)) - 1; X <= x1; X++) {
        const u = m + (X + 0.5) / 2;
        const v = m - (X + 0.5) / 2;
        if (u < u0 || u >= u1 || v < v0 || v >= v1) continue;
        PX = X;
        PY = Y;
        if (f(u, v) !== false) this.put(X, Y, u, v, z, type, tx, ty, tz);
      }
    }
  }

  /** Upright surface facing south, on the line v. */
  south(u0: number, u1: number, v: number, z0: number, z1: number, f: Shade, type = SOLID) {
    for (let X = Math.floor(u0 - v) - 1; X <= u1 - v; X++) {
      const u = X + 0.5 + v;
      if (u < u0 || u >= u1) continue;
      const foot = (u + v) / 2 - 0.5;
      for (let Y = Math.ceil(foot - z1); ; Y++) {
        const z = foot - Y;
        if (z < z0) break;
        if (z >= z1) continue;
        PX = X;
        PY = Y;
        if (f(u, z) !== false) this.put(X, Y, u, v, z, type, tx, tz, ty);
      }
    }
  }

  /** Upright surface facing east, on the line u. */
  east(u: number, v0: number, v1: number, z0: number, z1: number, f: Shade, type = SOLID) {
    for (let X = Math.floor(u - v1) - 1; X <= u - v0; X++) {
      const v = u - X - 0.5;
      if (v < v0 || v >= v1) continue;
      const foot = (u + v) / 2 - 0.5;
      for (let Y = Math.ceil(foot - z1); ; Y++) {
        const z = foot - Y;
        if (z < z0) break;
        if (z >= z1) continue;
        PX = X;
        PY = Y;
        if (f(v, z) !== false) this.put(X, Y, u, v, z, type, tz, tx, ty);
      }
    }
  }

  box(u0: number, v0: number, u1: number, v1: number, z0: number, z1: number, top: Shade, south: Shade, east: Shade, type = SOLID) {
    this.south(u0, u1, v1, z0, z1, south, type);
    this.east(u1, v0, v1, z0, z1, east, type);
    this.top(u0, v0, u1, v1, z1, top, type);
  }

  /** Sculpted surface: marches each pixel down the line of sight until it meets the height field. */
  carve(u0: number, v0: number, u1: number, v1: number, z: number, rise: number, h: (u: number, v: number) => number, f: (u: number, v: number, h: number) => void) {
    const y1 = Math.ceil((u1 + v1) / 2 - z) + 1;
    for (let Y = Math.floor((u0 + v0) / 2 - z - rise) - 1; Y <= y1; Y++)
      for (let X = Math.floor(u0 - v1) - 1; X <= u1 - v0; X++) {
        const c = (X + 0.5) / 2;
        for (let q = z + rise; q >= z; q -= 0.5) {
          const u = Y + 0.5 + q + c;
          const v = Y + 0.5 + q - c;
          if (u < u0 || u >= u1 || v < v0 || v >= v1) continue;
          const e = h(u, v);
          if (e < q - z && q > z) continue;
          f(u, v, e);
          this.put(X, Y, u, v, z + e, SOLID, (h(u - 1, v) - h(u + 1, v)) * 0.7 + tx, (h(u, v - 1) - h(u, v + 1)) * 0.7 + ty, 1);
          break;
        }
      }
  }
}

/* --------------------------------------------------------------- shapes */

/** Signed distance into a pointed arch: positive inside. */
const lancet = (dc: number, dz: number, half: number, high: number) => {
  const R = half * 1.7;
  const spring = high - Math.sqrt(R * R - (R - half) ** 2);
  if (dz < 0 || dz > high) return -9;
  const w = dz < spring ? half : Math.sqrt(Math.max(0, R * R - (dz - spring) ** 2)) - (R - half);
  return w - Math.abs(dc);
};

/** Stained glass by distance and angle from the middle of the rose. */
function rose(dx: number, dz: number): RGB | null {
  const d = Math.hypot(dx, dz);
  if (d > 0.93) return null;
  const a = ((Math.atan2(dz, dx) / TAU + 1) % 1) * 12;
  const n = Math.floor(a);
  if (Math.abs(d - 0.6) < 0.035 || Math.abs(d - 0.27) < 0.045 || (d > 0.27 && Math.abs((a % 1) - 0.5) > 0.44)) return [10, 7, 10];
  if (d < 0.27) return [255, 196, 96];
  if (d < 0.6) return n % 2 ? [206, 34, 40] : [58, 92, 190];
  return ([[236, 150, 50], [176, 26, 38], [60, 140, 132]] as RGB[])[n % 3];
}

/** How sunk light travels: sideways and downward per column away from the wall. */
const SKEW = 0.2;
const FALL = 0.6;
/** Where the middle of the bishop's rose window lands, counted from its wall. */
const ROSE = 218;

interface Pane {
  face: 'n' | 'w';
  c: number;
  z: number;
  half: number;
  high: number;
}

/* ----------------------------------------------------------------- rooms */

export function paintRoom(R: Room, art: Art, hour: number, rng: RNG): RoomArt {
  const th = THEMES[hour];
  const T = art.tex;
  const { lu, lv, wall: H } = R;
  const P = new Painter(lu, lv, H);
  const du = lu / 2;
  const dv = lv / 2;
  const door = (d: Dir) => R.doors.some((q) => q.dir === d);
  const seed = rng.int(1, 999);
  const ue = lu + LIP;
  const ve = lv + LIP;

  /* The two far walls: skull courses between pilasters, centred on the doors. */
  const row = (z: number) => {
    const q = H - 1 - Math.floor(z);
    return q < 17 ? q : q >= H - 15 ? 81 + q - (H - 15) : 17 + ((q - 17) % 64);
  };
  const bones = (c0: number): Shade => (c, z) => {
    const q = c - c0;
    const col = mod(Math.floor(q), 64);
    const at = row(z);
    sample(T.wall, col, at, th.wall, true);
    const course = Math.floor((H - 18 - Math.floor(z)) / 16);
    if (col >= 12 && at >= 17 && at < 81 && !(course & 1)) {
      const k = hash(Math.floor(q / 64) * 7 + Math.floor((col - 12) / 10.4) + seed, course);
      mul(k < 0.05 ? 0.25 : 0.8 + k * 0.32);
    }
    mul(0.84 + noise(c * 0.09 + seed, z * 0.02) * 0.3);
    if (z < 12) mul(0.6 + z * 0.033);
    if (c < 12) mul(0.55 + c * 0.0375);
    mul(1 - 0.55 * smooth(clamp((z - 56) / (H - 50), 0, 1)));
  };
  P.south(0, lu, 0, 0, H, bones(du - 38), WALL);
  P.east(0, 0, lv, 0, H, bones(dv - 38), WALL);

  /* Wall tops and cut ends: dressed stone falling away into the dark. */
  const cap: Shade = (u, v) => {
    const d = Math.max(-u, -v);
    grain(STONE, u, v, 5, d < 2 ? 2.8 : 1.2);
    if (mod(u + v, 24) < 1) mul(0.6);
    mul(Math.max(0.06, 0.8 - d / CAP));
  };
  P.top(-CAP, -CAP, lu, 0, H, cap, WALL);
  P.top(-CAP, 0, 0, lv, H, cap, WALL);
  const section: Shade = (c, z) => {
    grain(STONE, c * 1.4, z, 11, 1.5);
    const k = Math.floor(z / 13);
    if (mod(z, 13) < 1.2 || mod(c + (k & 1) * 6, 12) < 1) mul(0.5);
    if (z > H - 2) mul(1.5);
    mul(z < 0 ? (1 + z / DEEP) ** 1.4 : 1 - 0.5 * smooth(clamp((z - 56) / (H - 50), 0, 1)));
  };
  P.east(lu, -CAP, 0, -DEEP, H, section, WALL);
  P.south(-CAP, 0, lv, -DEEP, H, section, WALL);

  /* The floor is a slab standing on stacked bones above the void. */
  const under: Shade = (c, z) => {
    const d = -z;
    if (d < 7) {
      grain(STONE, c, z, 3, d < 1.6 ? 3.2 : 2.2);
      if (mod(c, 32) < 1) mul(0.5);
    } else {
      sample(T.wall, 12 + mod(c, 52), 17 + (Math.floor(d - 7) % 64), th.wall, true);
      mul(0.8);
    }
    mul((1 - d / DEEP) ** 1.25);
  };
  const ledge: Shade = (u, v) => {
    grain(STONE, u, v, 9, 2.2);
  };
  P.top(-CAP, lv, 0, ve, 0, ledge, WALL);
  P.top(lu, -CAP, ue, 0, 0, ledge, WALL);
  P.south(-CAP, ue, ve, -DEEP, 0, under, WALL);
  P.east(ue, -CAP, ve, -DEEP, 0, under, WALL);

  /* Flagstones. */
  const bands = Array.from({ length: 12 }, () => [rng.int(0, 15) * 16, rng.chance(0.5) ? 1 : 0]);
  const seal = R.kind === 'boss' ? { u: du, v: dv + 26, r: 84 } : R.kind === 'warden' ? { u: du, v: dv, r: 70 } : null;
  const damp = hour === 2 ? 0.58 : hour === 3 ? 0.72 : 9;
  const ground: Shade = (u, v) => {
    const q = bands[mod(Math.floor(v / 128), 12)];
    let x = Math.floor(u) + q[0];
    if (q[1]) x = 255 - mod(x, 256);
    sample(T.floor, x, mod(v, 128), th.floor, false);
    if (q[1]) tx = -tx;
    mul(0.82 + noise(u * 0.022 + seed, v * 0.022) * 0.38);
    if (seal) {
      const [su, sv] = [u - seal.u, v - seal.v];
      const d = Math.hypot(su, sv);
      const s = d / seal.r;
      const spoke = s > 0.66 && s < 0.86 && mod((Math.atan2(sv, su) / TAU) * 24, 1) * d * 0.26 < 1.3;
      const line = Math.min(Math.abs(d - seal.r), Math.abs(d - seal.r * 0.92), Math.abs(d - seal.r * 0.6)) < 0.9;
      const cross = (Math.abs(su) < 1.4 && Math.abs(sv) < seal.r * 0.42) || (Math.abs(sv + seal.r * 0.14) < 1.4 && Math.abs(su) < seal.r * 0.25);
      if ((spoke || line || cross) && hash(Math.floor(u), Math.floor(v)) > 0.12) {
        mul(0.5);
        tx += su / (d + 1) * 0.5;
        ty += sv / (d + 1) * 0.5;
      }
    }
    const w = noise(u * 0.027 + seed * 2, v * 0.027 + 5) * 0.8 + noise(u * 0.09, v * 0.09 + seed) * 0.2;
    if (w > damp) {
      const k = Math.min(1, (w - damp) * 16);
      mul(1 - 0.5 * k);
      if (hour === 3) r += 34 * k;
      else b += 14 * k;
      tx *= 1 - k;
      ty *= 1 - k;
      tx += (noise(u * 0.3, v * 0.3) - 0.5) * 0.16 * k;
      wet = 235 * k;
    }
    const e = Math.min(u, v);
    if (e < 22) mul(0.48 + 0.52 * smooth(Math.max(0, e) / 22));
  };
  P.top(0, 0, lu, lv, 0, ground, FLOOR);

  /* Causeways out over the void. */
  const span = (far: (u: number, v: number) => number, s: Shade): Shade => (u, v) => {
    if (s(u, v) === false) return false;
    mul(Math.max(0, 1 - far(u, v) / REACH) ** 1.2);
  };
  if (door('s')) {
    P.east(du + HALF, lv, lv + REACH, -DEEP * 0.6, 0, (c, z) => {
      under(c, z * 1.6);
      mul(Math.max(0, 1 - (c - lv) / REACH) ** 1.2);
    }, WALL);
    P.top(du - HALF, lv, du + HALF, lv + REACH, 0, span((_, v) => v - lv, ground), FLOOR);
  }
  if (door('e')) {
    P.south(lu, lu + REACH, dv + HALF, -DEEP * 0.6, 0, (c, z) => {
      under(c, z * 1.6);
      mul(Math.max(0, 1 - (c - lu) / REACH) ** 1.2);
    }, WALL);
    P.top(lu, dv - HALF, lu + REACH, dv + HALF, 0, span((u) => u - lu, ground), FLOOR);
  }

  /* Carpets. */
  const rug = (half: number): Shade => (u, v) => {
    const e = half - Math.abs(u - du);
    const m = Math.abs(u - du);
    grain(CLOTH, u * 2, v * 2, 17, 1.6);
    if ((Math.floor(u) + Math.floor(v)) % 2) mul(0.88);
    if (e < 1.2) mul(0.6);
    else if (e > 3 && e < 5) paint(GOLD, 0.85 + hash(Math.floor(v), 3) * 0.3);
    const k = mod(v, 28);
    if ((m < 1.2 && k > 7 && k < 20) || (m < 4.2 && k > 10 && k < 12.4)) paint(GOLD, 0.9);
    ty += Math.sin(v * 0.5) * 0.06;
  };
  if (R.kind === 'boss') P.top(du - 19, 30, du + 19, lv, 0, rug(19), FLOOR);
  if ((R.kind === 'relic' || R.kind === 'chapel') && door('s')) P.top(du - 16, dv, du + 16, lv, 0, rug(16), FLOOR);

  /* Steps. */
  for (const d of R.dais) {
    for (let k = 0; k < d.steps; k++) {
      const i = k * TREAD;
      const [u0, v0, u1, v1] = [d.u0 + i, Math.max(0, d.v0 + i), d.u1 - i, d.v1 - i];
      const [z0, z1] = [k * RISE, (k + 1) * RISE];
      const face: Shade = (c, z) => {
        grain(STONE, c, z, 23 + k, z > z1 - 1.4 ? 3.6 : 2);
        if (z < z0 + 1.2) mul(0.6);
      };
      P.south(u0, u1, v1, z0, z1, face, WALL);
      P.east(u1, v0, v1, z0, z1, face, WALL);
      P.top(u0, v0, u1, v1, z1, (u, v) => {
        ground(u + 40, v + 24);
        mul(1.16);
        wet = 0;
        if (u1 - u < 1.6 || v1 - v < 1.6) mul(1.35);
        // Shade where the next step stands on this one.
        else if (k + 1 < d.steps && (u1 - u > TREAD - 3 && u1 - u < TREAD + 1 || v1 - v > TREAD - 3 && v1 - v < TREAD + 1)) mul(0.72);
      }, FLOOR);
    }
  }

  /* Pilasters stand proud of the wall and show their sides. */
  const panes: Pane[] = [];
  const free: { face: 'n' | 'w'; c: number }[] = [];
  for (const face of ['n', 'w'] as const) {
    const len = face === 'n' ? lu : lv;
    const mid = len / 2;
    const open = door(face);
    const first = mid - 38 - Math.ceil((mid - 38) / 64) * 64;
    for (let c = first; c < len; c += 64) {
      if (c >= 4 && c + 12 <= len) {
        const front: Shade = (q, z) => {
          sample(T.wall, q - c, row(z), th.wall, true);
          mul((z < 10 ? 0.7 + z * 0.03 : 1) * (1.06 - 0.5 * smooth(clamp((z - 56) / (H - 50), 0, 1))));
        };
        const side: Shade = (_, z) => {
          sample(T.wall, 10, row(z), th.wall, true);
          tx = 0;
          mul(0.55 * (1 - 0.5 * smooth(clamp((z - 56) / (H - 50), 0, 1))));
        };
        if (face === 'n') {
          P.east(c + 12, 0, PIL, 0, H, side, WALL);
          P.south(c, c + 12, PIL, 0, H, front, WALL);
          P.top(c, 0, c + 12, PIL, H, ledge, WALL);
        } else {
          P.south(0, PIL, c + 12, 0, H, side, WALL);
          P.east(PIL, c, c + 12, 0, H, front, WALL);
          P.top(0, c, PIL, c + 12, H, ledge, WALL);
        }
      }
      const bay = c + 38;
      if (bay > 26 && bay < len - 26 && !(open && Math.abs(bay - mid) < 40)) free.push({ face, c: bay });
    }
  }
  const on = (face: 'n' | 'w', c0: number, c1: number, z0: number, z1: number, f: Shade) =>
    face === 'n' ? P.south(c0, c1, 0, z0, z1, f, WALL) : P.east(0, c0, c1, z0, z1, f, WALL);

  /* Doorways with real depth: a jamb, a threshold, then nothing. */
  for (const face of ['n', 'w'] as const) {
    if (!door(face)) continue;
    const mid = face === 'n' ? du : dv;
    on(face, mid - 28, mid + 28, 0, 82, (c, z) => {
      const ix = Math.floor(c - mid + 28);
      const iy = 81 - Math.floor(z);
      const i = (iy * 56 + ix) * 4;
      if (T.door.c[i + 3] < 128) return false;
      if (iy < 13 || T.door.c[i] + T.door.c[i + 1] + T.door.c[i + 2] > 24) {
        sample(T.door, ix, iy, th.wall, true);
        mul(1.05);
        return;
      }
      const jamb = c - (mid - 18);
      const s = Math.min(jamb, z);
      const D = 34;
      if (s > D) {
        paint([5, 3, 4]);
        P.put(PX, PY, face === 'n' ? c : -1, face === 'n' ? -1 : c, z, WALL, 0, 0, 1);
      } else if (jamb < z) {
        grain(STONE, jamb, z - jamb, 7, 1.8);
        mul(0.75 * (1 - jamb / D));
        if (face === 'n') P.put(PX, PY, c - s, -s, z - s, WALL, 1, 0, 0);
        else P.put(PX, PY, -s, c - s, z - s, WALL, 0, 1, 0);
      } else {
        ground(face === 'n' ? c - s : 60 + s, face === 'n' ? 60 + s : c - s);
        mul(0.95 * (1 - s / D) ** 0.8);
        P.put(PX, PY, face === 'n' ? c - s : -s, face === 'n' ? -s : c - s, 0, FLOOR, tx, ty, tz);
      }
      return false;
    });
  }

  /* What hangs on, or is bricked into, the bays between pilasters. */
  const glass = (p: Pane) => {
    panes.push(p);
    on(p.face, p.c - p.half - 5, p.c + p.half + 5, p.z - 4, p.z + p.high + 6, (c, z) => {
      const dc = c - p.c;
      const dz = z - p.z;
      const d = lancet(dc, dz, p.half, p.high);
      const o = Math.max(lancet(dc, dz + 1, p.half + 4, p.high + 5), dz < 0 && dz > -4 && Math.abs(dc) < p.half + 5 ? 1 : -9);
      if (d > 0) {
        const lead = mod(dc + dz, 8) < 1 || mod(dc - dz, 8) < 1 || Math.abs(dc) < 0.8;
        const m = th.moon;
        const k = lead ? 40 : 170 + hash(Math.floor((dc + dz) / 8), Math.floor((dc - dz) / 8)) * 90;
        paint([m[0] * k, m[1] * k, m[2] * k]);
        shine = lead ? 60 : 205;
        return;
      }
      if (o < 0) return false;
      grain(STONE, c, z, 31, o < 1.2 ? 1.6 : d > -1.2 ? 0.8 : 3);
      tx = Math.sign(dc) * 0.4;
    });
  };
  const cell = (face: 'n' | 'w', c: number) => {
    const eyes = rng.chance(0.55);
    on(face, c - 20, c + 20, 0, 74, (q, z) => {
      const d = lancet(q - c, z, 15, 66);
      const o = lancet(q - c, z, 19, 72);
      if (o < 0) return false;
      if (d < 0) {
        grain(STONE, q, z, 37, o < 1 ? 1.4 : 2.7);
        return;
      }
      const k = Math.floor(z / 6);
      const slit = z > 40 && z < 47 && Math.abs(q - c) < 7;
      if (slit) {
        paint([6, 4, 5]);
        if (eyes && z > 42.5 && z < 44.5 && Math.abs(Math.abs(q - c) - 2.6) < 1) {
          paint([190, 205, 150]);
          shine = 230;
        }
        return;
      }
      grain(WOOD, q, z, 41 + k, 1.9);
      mul(1.02);
      if (mod(z, 6) < 1 || mod(q + (k & 1) * 6, 12) < 1) mul(0.45);
      if (d < 2) mul(0.6);
    });
  };
  const banner = (face: 'n' | 'w', c: number) => {
    const z1 = H - 26;
    const len = 66;
    on(face, c - 13, c + 13, z1 - len, z1 + 2, (q, z) => {
      const i = q - c + 13;
      const j = z1 - z;
      if (j < 0) {
        paint(GOLD);
        return;
      }
      if (i < 1 || i > 25) return false;
      if (j > len - 11 && mod(Math.floor(i) * 7 + (Math.floor(i) >> 1) * 3, 10) < j - (len - 11)) return false;
      const fold = Math.sin(i * 0.75 + 0.6);
      const cross = (Math.abs(i - 13) < 1.7 && j > 10 && j < 40) || (Math.abs(j - 19) < 1.7 && Math.abs(i - 13) < 6.5);
      if (cross || i < 3 || i > 23) paint(GOLD, 0.9);
      else grain(CLOTH, i, j * 0.4, 19, 2.1 + fold * 0.7);
      mul(1 - j / 170);
      tx = Math.cos(i * 0.75 + 0.6) * 0.5;
    });
  };
  rng.shuffle(free);
  if (R.kind === 'boss') {
    const zc = 92;
    R.window = { x: du * AX, z: zc, r: 32 };
    P.south(du - 36, du + 36, 0, zc - 36, zc + 36, (c, z) => {
      const d = Math.hypot(c - du, z - zc);
      if (d > 36) return false;
      const q = rose((c - du) / 32, (z - zc) / 32);
      if (q && d < 31) {
        paint(q);
        shine = q[0] < 20 ? 40 : 205;
        return;
      }
      grain(STONE, c, z, 43, d > 35 ? 1.4 : d > 32 ? 3.4 : 2);
      tx = ((c - du) / d) * 0.5;
      ty = ((z - zc) / d) * 0.5;
    }, WALL);
    for (const f of free) if (!(f.face === 'n' && Math.abs(f.c - du) < 50)) banner(f.face, f.c);
  } else {
    free.forEach((f, i) => {
      if (R.kind === 'warden' || R.kind === 'chapel') {
        if (i % 2) glass({ ...f, z: 46, half: 11, high: 58 });
        else banner(f.face, f.c);
      } else if (hour === 1) {
        if (i < 4) cell(f.face, f.c);
      } else if (hour === 3) {
        if (i < 3) banner(f.face, f.c);
      } else if (i < 3) glass({ ...f, z: 44, half: 11, high: 60 });
    });
  }

  /* Furniture, far to near. */
  const S: RGB = PLAIN;
  const tomb = (q: Prop, z: number) => {
    const [L, W, Z] = [33, 14, 24];
    const [cu, cv] = [q.x / AX, q.y / AX];
    const [hu, hv] = q.along ? [L, W] : [W, L];
    const [u0, v0, u1, v1] = [cu - hu, cv - hv, cu + hu, cv + hv];
    const long = (o: number, k: number): Shade => (c, y) => {
      sample(T.sarc, clamp(c - o, 0, 66), 16 + (Z - 1 - Math.floor(y - z)), S, true);
      mul(k);
    };
    const short = (o: number, k: number): Shade => (c, y) => {
      const i = c - o;
      sample(T.sarc, i < W ? i : 67 - (W * 2 - i), 16 + (Z - 1 - Math.floor(y - z)), S, true);
      mul(k);
    };
    P.south(u0, u1, v1, z, z + Z, q.along ? long(u0, 1) : short(u0, 1));
    P.east(u1, v0, v1, z, z + Z, q.along ? short(v0, 0.84) : long(v0, 0.84));
    // A brother asleep in stone: pillow, hood, folded hands, robe, feet.
    const dome = (a: number, c: number, x: number, y: number, rx: number, ry: number) => {
      const e = ((a - x) / rx) ** 2 + ((c - y) / ry) ** 2;
      return e < 1 ? Math.sqrt(1 - e) : 0;
    };
    const body = (u: number, v: number) => {
      const a = q.along ? u - u0 : v - v0;
      const c = q.along ? v - v0 : u - u0;
      let h = Math.min(a, L * 2 - a, c, W * 2 - c) < 2.4 ? 1.3 : 0;
      if (a > 5 && a < 17 && Math.abs(c - 14) < 9) h = Math.max(h, 1.8);
      h = Math.max(h, dome(a, c, 11, 14, 5.4, 5) * 4.6 + (dome(a, c, 11, 14, 5.4, 5) ? 1.8 : 0));
      h = Math.max(h, dome(a, c, 23, 14, 9.5, 8) * 5.4);
      if (a > 19 && a < 28 && Math.abs(c - 14) < 1.7) h = Math.max(h, 7);
      if (a > 26 && a < 58) {
        const w = 6.8 - (a - 26) * 0.06;
        const e = (c - 14) / w;
        if (Math.abs(e) < 1) h = Math.max(h, 4.4 * Math.sqrt(1 - e * e) + Math.sin(c * 2.1) * 0.6);
      }
      return Math.max(h, dome(a, c, 58, 14, 3.4, 5) * 6);
    };
    P.carve(u0, v0, u1, v1, z + Z, 8, body, (u, v, h) => {
      grain(STONE, u, v, 47, 2.5 + Math.min(1, h * 0.16));
    });
  };
  const altar = (q: Prop, z: number) => {
    const [cu, cv] = [q.x / AX, q.y / AX];
    const [u0, v0, u1, v1, Z] = [cu - 32, cv - 14, cu + 32, cv + 14, 26];
    P.south(u0, u1, v1, z, z + Z, (c, y) => sample(T.altar, c - u0 + 0.5, 37 + (Z - 1 - Math.floor(y - z)), S, true));
    P.east(u1, v0, v1, z, z + Z, (c, y) => {
      const i = c - v0;
      sample(T.altar, i < 14 ? i + 1 : 64 - (28 - i), 37 + (Z - 1 - Math.floor(y - z)), S, true);
      mul(0.82);
    });
    P.top(u0, v0, u1, v1, z + Z, (u, v) => {
      const i = u - u0;
      if (i > 12 && i < 53) {
        grain(CLOTH, u, v, 51, 2.7);
        if ((i > 13.5 && i < 15.5) || (i > 49.5 && i < 51.5)) paint(GOLD, 1.05);
      } else grain(STONE, u, v, 53, 3);
      if (v1 - v < 1.4) mul(1.2);
    });
  };
  const throne = (q: Prop, z: number) => {
    const u0 = q.x / AX - 20.5;
    const v0 = q.y / AX - 13;
    const t = T.throne;
    const at = (c: number, y: number) => sample(t, clamp(c - u0, 0, 40), 84 - Math.floor(y - z), S, true);
    // The back is a carved panel with thickness: stacked cut-outs, the last one painted.
    for (let k = 0; k < 6; k++)
      P.south(u0, u0 + 41, v0 + k, z + 28, z + 85, (c, y) => {
        if (!at(c, y)) return false;
        if (k < 5) {
          paint(WOOD[1], 0.8);
          tx = 0.6;
        }
      });
    const wood = (level: number): Shade => (c, y) => grain(WOOD, c, y, 57, level);
    const [a0, a1] = [v0 + 6, v0 + 27];
    P.top(u0 + 8, a0, u0 + 33, a1, z + 26, (u, v) => {
      grain(CLOTH, u, v, 59, 2.6);
      ty = (v - (a0 + a1) / 2) * 0.03;
    });
    P.east(u0 + 9, a0, a1, z + 26, z + 34, wood(1.2));
    P.top(u0 + 1, a0, u0 + 9, a1, z + 34, wood(3.2));
    P.top(u0 + 32, a0, u0 + 40, a1, z + 34, wood(3.2));
    P.east(u0 + 40, a0, a1, z, z + 34, (c, y) => {
      grain(WOOD, c, y, 61, 1.7);
      if (y > z + 6 && y < z + 24 && (Math.abs(c - a0 - 5) < 1.6 || Math.abs(c - a1 + 5) < 1.6)) paint([196, 178, 136], 0.9);
      if (y > z + 32) mul(1.4);
    });
    P.south(u0, u0 + 41, a1, z, z + 34, (c, y) => at(c, y));
  };
  const plinth = (q: Prop, z: number) => {
    const [cu, cv] = [q.x / AX, q.y / AX];
    const side = (k: number): Shade => (c, y) => {
      const e = y - z;
      grain(STONE, c, e, 63, e > 10 ? 3.3 : e < 3 ? 2.6 : 2.1);
      if (Math.abs(e - 3) < 0.7 || Math.abs(e - 10) < 0.7) mul(0.6);
      mul(k);
    };
    P.box(cu - 11, cv - 11, cu + 11, cv + 11, z, z + 13, (u, v) => {
      grain(STONE, u, v, 67, 3.1);
    }, side(1), side(0.82));
  };
  const level = (q: Prop) => heightAt(R, q.x, q.y);
  for (const q of [...R.props].sort((m, n) => m.x + m.y - n.x - n.y)) {
    if (q.k === 'sarcophagus') tomb(q, level(q));
    else if (q.k === 'altar') altar(q, level(q));
    else if (q.k === 'throne') throne(q, level(q));
    else if (q.k === 'statue') plinth(q, level(q));
  }

  /* Dirt: old blood and splinters of bone. */
  const rnd = () => rng.next();
  const stains = [2, 2, 2, 8, 3][hour] + (R.kind === 'warden' ? 2 : 0);
  for (let i = 0; i < stains; i++) stain(P.a, rng.range(40, R.w - 30), rng.range(30, R.h - 30), rng.range(8, 26), hour === 3 ? [0.32, 0.05, 0.08] : [0.2, 0.06, 0.07], rnd);
  for (let i = 0; i < 60; i++) {
    const edge = rng.chance(0.6);
    litter(P.a, edge && i % 2 ? rng.range(6, 50) : rng.range(6, R.w - 8), edge && !(i % 2) ? rng.range(6, 50) : rng.range(6, R.h - 8), rng.int(0, 3));
  }

  /* The kerb along the two near edges, broken where causeways leave. */
  const kt: Shade = (u, v) => {
    grain(STONE, u, v, 71, 2.7);
    if (u > ue - 1.4 || v > ve - 1.4) mul(1.25);
    if (mod(u, 32) < 1 && v > lv) mul(0.6);
    if (mod(v, 32) < 1 && u > lu) mul(0.6);
  };
  const kf = (k: number): Shade => (c, z) => {
    grain(STONE, c, z, 73, 2);
    if (mod(c, 32) < 1) mul(0.55);
    mul(k);
  };
  const kerb = (u0: number, v0: number, u1: number, v1: number) => P.box(u0, v0, u1, v1, 0, KERB, kt, kf(1), kf(0.84));
  const post = (u: number, v: number) => {
    P.box(u - 5, v - 5, u + 5, v + 5, 0, 17, (a, c) => {
      grain(STONE, a, c, 79, 3.2);
    }, kf(1.12), kf(0.9));
    R.vigils.push({ x: u * AX, y: v * AX, z: 17 });
  };
  if (door('e')) {
    kerb(lu, 0, ue, dv - HALF);
    post(lu + 5, dv - HALF - 3);
    kerb(lu, dv + HALF, ue, lv);
    post(lu + 5, dv + HALF + 3);
  } else kerb(lu, 0, ue, lv);
  if (door('s')) {
    kerb(-CAP, lv, du - HALF, ve);
    post(du - HALF - 3, lv + 5);
    kerb(du + HALF, lv, ue, ve);
    post(du + HALF + 3, lv + 5);
  } else kerb(-CAP, lv, ue, ve);

  /* Light through the windows, laid on the floor once and for all. */
  const { a } = P;
  const win = R.window;
  if (panes.length || win) {
    for (let i = 0; i < a.w * a.h; i++) {
      if ((a.pos[i * 4 + 3] & 3) !== FLOOR || !a.col[i * 4 + 3]) continue;
      const u = a.pos[i * 4] / 8 / AX;
      const v = a.pos[i * 4 + 1] / 8 / AX;
      let [lr, lg, lb] = [0, 0, 0];
      for (const p of panes) {
        const [along, out] = p.face === 'n' ? [u, v] : [v, u];
        const dc = along - SKEW * out - p.c;
        const dz = FALL * out - p.z + 8;
        if (Math.abs(dc) > p.half + 3 || dz < -3 || dz > p.high + 3) continue;
        const k = clamp(lancet(dc, clamp(dz, 0, p.high), p.half + 1, p.high + 1) * 0.3 + 0.12, 0, 1) * (Math.abs(dc) < 0.9 ? 0.6 : 1) * 0.62;
        lr += th.moon[0] * k;
        lg += th.moon[1] * k;
        lb += th.moon[2] * k;
      }
      if (win) {
        // The picture spreads as it falls, and lands across the middle of the hall.
        const dc = (u - win.x / AX - 14) / (win.r * 2.3);
        const dz = (v - ROSE) / (win.r * 3.1);
        if (Math.abs(dc) < 1 && Math.abs(dz) < 1) {
          const c = rose(dc, dz);
          if (c) {
            const k = 0.0031 * clamp((0.98 - Math.hypot(dc, dz)) * 6, 0, 1);
            lr += c[0] * k;
            lg += c[1] * k;
            lb += c[2] * k;
          }
        }
      }
      a.bake[i * 4] = lr * 255;
      a.bake[i * 4 + 1] = lg * 255;
      a.bake[i * 4 + 2] = lb * 255;
    }
    for (const p of panes) {
      const out = (p.z + p.high * 0.42 - 8) / FALL;
      const c = p.c + SKEW * out;
      const s = p.face === 'n' ? 1 : -1;
      R.shafts.push({ x0: p.c * s, y0: p.c / 2 - p.z - p.high * 0.5, x1: (c - out) * s, y1: (c + out) / 2, w0: p.half + 3, w1: p.half * 2 + 9, c: th.moon });
    }
    if (win) {
      const c = win.x / AX + 14;
      R.shafts.push({ x0: win.x / AX, y0: win.x / AX / 2 - win.z, x1: c - ROSE, y1: (c + ROSE) / 2, w0: win.r * 0.8, w1: win.r * 2.1, c: [1, 0.72, 0.5] });
    }
  }
  a.dirty = null;
  return a;
}

/** Height of the floor at a point: steps count, pits do not. */
export function heightAt(R: Room, x: number, y: number) {
  const u = x / AX;
  const v = y / AX;
  for (const d of R.dais)
    for (let k = d.steps - 1; k >= 0; k--) {
      const i = k * TREAD;
      if (u >= d.u0 + i && u < d.u1 - i && v >= d.v0 + i && v < d.v1 - i) return (k + 1) * RISE;
    }
  return 0;
}

/* --------------------------------------------------- changes during play */

function touch(a: RoomArt, x0: number, y0: number, x1: number, y1: number) {
  x0 = clamp(x0, 0, a.w - 1);
  y0 = clamp(y0, 0, a.h - 1);
  x1 = clamp(x1, x0 + 1, a.w);
  y1 = clamp(y1, y0 + 1, a.h);
  const d = a.dirty;
  a.dirty = d ? [Math.min(d[0], x0), Math.min(d[1], y0), Math.max(d[2], x1), Math.max(d[3], y1)] : [x0, y0, x1, y1];
}

function blot(a: RoomArt, X: number, Y: number, c: RGB, k: number, gloss = -1) {
  if (X < 0 || Y < 0 || X >= a.w || Y >= a.h) return;
  const i = (Y * a.w + X) * 4;
  if (!a.col[i + 3] || (a.pos[i + 3] & 3) !== FLOOR) return;
  for (let q = 0; q < 3; q++) a.col[i + q] = a.col[i + q] * (1 - k) + c[q] * 255 * k;
  if (gloss >= 0) a.nrm[i + 3] = Math.max(a.nrm[i + 3], gloss);
}

/** Splash something onto the floor. */
export function stain(a: RoomArt, x: number, y: number, rad: number, c: RGB, rnd: () => number = Math.random) {
  for (let i = 0; i < rad * 3.4; i++) {
    const t = rnd() * TAU;
    const d = rad * rnd() ** 0.7;
    const X = Math.floor(isoX(x + Math.cos(t) * d, y + Math.sin(t) * d)) + a.ox;
    const Y = Math.floor(isoY(x + Math.cos(t) * d, y + Math.sin(t) * d)) + a.oy;
    const n = d < rad * 0.5 ? 4 : rnd() < 0.4 ? 2 : 1;
    for (let k = 0; k < n; k++) blot(a, X + (k % 3), Y + (k > 2 ? 1 : 0), c, 0.72, 90);
  }
  const X = Math.floor(isoX(x, y)) + a.ox;
  const Y = Math.floor(isoY(x, y)) + a.oy;
  touch(a, X - rad - 4, Y - rad / 2 - 3, X + rad + 8, Y + rad / 2 + 5);
}

/** Leave a splinter of bone where it fell. */
export function litter(a: RoomArt, x: number, y: number, kind: number) {
  const X = Math.floor(isoX(x, y)) + a.ox;
  const Y = Math.floor(isoY(x, y)) + a.oy;
  const shapes = [[0, 0, 1, 0], [0, 0, 1, -1], [0, 0, 1, 0, 2, 1], [0, 0]];
  const s = shapes[kind & 3];
  for (let i = 0; i < s.length; i += 2) {
    blot(a, X + s[i], Y + s[i + 1] + 1, [0.08, 0.06, 0.06], 0.7);
    blot(a, X + s[i], Y + s[i + 1], i ? [0.72, 0.62, 0.46] : [0.9, 0.83, 0.66], 1);
  }
  touch(a, X - 1, Y - 2, X + 4, Y + 4);
}

/** Split the flagstones where the hammer lands. */
export function crack(a: RoomArt, x: number, y: number, rad: number) {
  for (let i = 0; i < 7; i++) {
    let t = (i / 7) * TAU + (Math.random() - 0.5) * 0.6;
    let [px, py] = [x, y];
    for (let k = 0; k < rad; k++) {
      px += Math.cos(t) * 1.4;
      py += Math.sin(t) * 1.4;
      if (k % 4 === 0) t += (Math.random() - 0.5) * 1.3;
      const X = Math.floor(isoX(px, py)) + a.ox;
      const Y = Math.floor(isoY(px, py)) + a.oy;
      blot(a, X, Y, [0.07, 0.05, 0.055], 0.85);
      if (k < rad * 0.4) blot(a, X, Y + 1, [0.34, 0.3, 0.27], 0.35);
    }
  }
  const X = Math.floor(isoX(x, y)) + a.ox;
  const Y = Math.floor(isoY(x, y)) + a.oy;
  touch(a, X - rad * 2, Y - rad, X + rad * 2, Y + rad);
}

/** Open the stairwell to the next hour: `k` from 0 to 1. */
export function openPit(a: RoomArt, x: number, y: number, k: number) {
  const P = Object.assign(Object.create(Painter.prototype) as Painter, { a });
  const [cu, cv] = [x / AX, y / AX];
  const [hu, hv] = [25 * k, 20 * k];
  const rim: Shade = (u, v) => {
    grain(STONE, u, v, 83, 3);
    const e = Math.max(Math.abs(u - cu) - hu, Math.abs(v - cv) - hv);
    if (e < 1) mul(0.55);
    if (e > 3) mul(0.8);
  };
  P.top(cu - hu - 4, cv - hv - 4, cu + hu + 4, cv + hv + 4, 0, rim, FLOOR);
  P.top(cu - hu, cv - hv, cu + hu, cv + hv, 0, (u, v) => {
    // Follow the line of sight down until it meets a tread, a riser or a wall of the shaft.
    const step = (q: number) => -(Math.floor((q - (cv - hv)) / 6) + 1) * 6;
    for (let s = 0; s < 60; s += 0.5) {
      const [p, q, z] = [u - s, v - s, -s];
      const deep = Math.min(1, s / 40);
      if (p < cu - hu || q < cv - hv) {
        grain(STONE, p < cu - hu ? q : p, z, 89, 1.5);
        mul(1 - deep * 0.6);
        P.put(PX, PY, p, q, z, FLOOR, p < cu - hu ? 1 : 0, p < cu - hu ? 0 : 1, 0);
        return false;
      }
      if (z <= step(q)) {
        const riser = step(q + 0.5) !== step(q);
        grain(STONE, p, q, 97, riser ? 1.4 : 2.9);
        mul(1 - deep * 0.35);
        const warm = smooth(clamp((q - cv + hv * 0.3) / (hv * 1.2), 0, 1));
        r += 120 * warm;
        g += 48 * warm;
        shine = 150 * warm;
        P.put(PX, PY, p, q, z, FLOOR, 0, riser ? 1 : 0, riser ? 0 : 1);
        return false;
      }
    }
    return false;
  });
  const X = Math.floor(isoX(x, y)) + a.ox;
  const Y = Math.floor(isoY(x, y)) + a.oy;
  touch(a, X - 66, Y - 36, X + 66, Y + 38);
}
