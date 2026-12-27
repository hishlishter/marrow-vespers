import atlasUrl from '../assets/atlas.png';
import rects from '../assets/atlas.json';
import { clamp } from './core';

export type Cv = HTMLCanvasElement;
export type G2 = CanvasRenderingContext2D;
export type RGB = [number, number, number];

export const INK = '#0b0809';
export const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

const PAL: Record<string, string> = {
  k: '#0b0809', '1': '#1c1416', '2': '#33262a', '3': '#524347',
  b: '#5f4b39', c: '#937b58', d: '#c8b288', e: '#f0e4c0',
  r: '#3f0d15', s: '#73171f', t: '#b32a2b', u: '#e5573a',
  g: '#5a3b17', h: '#a26c25', i: '#dca645', j: '#fff2b8',
  o: '#ff9f3d', p: '#d84a1b', q: '#7b2010',
  w: '#f4f8ff', y: '#c8d8ea', z: '#8a9cb8', v: '#44506a',
};

export const mk = (w: number, h: number): Cv => {
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.round(w));
  c.height = Math.max(1, Math.round(h));
  return c;
};

export const cx2 = (c: Cv, read = false): G2 => {
  const g = c.getContext('2d', read ? { willReadFrequently: true } : undefined)!;
  g.imageSmoothingEnabled = false;
  return g;
};

const hexes = new Map<string, RGB>();
/** '#rrggbb' as floats, remembered. */
export function hex(s: string): RGB {
  let c = hexes.get(s);
  if (!c) {
    const n = parseInt(s.slice(1), 16);
    hexes.set(s, (c = [(n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255]));
  }
  return c;
}

function asc(rows: string[], swap?: Record<string, string>): Cv {
  const c = mk(Math.max(...rows.map((r) => r.length)), rows.length);
  const g = cx2(c);
  rows.forEach((r, y) => {
    for (let x = 0; x < r.length; x++) {
      const k = swap?.[r[x]] ?? r[x];
      if (k === '.') continue;
      g.fillStyle = PAL[k] ?? '#f0f';
      g.fillRect(x, y, 1, 1);
    }
  });
  return c;
}

/** Every opaque pixel replaced by one colour. */
function solid(src: Cv, color: string): Cv {
  const c = mk(src.width, src.height);
  const g = cx2(c);
  g.drawImage(src, 0, 0);
  g.globalCompositeOperation = 'source-in';
  g.fillStyle = color;
  g.fillRect(0, 0, c.width, c.height);
  return c;
}

function outlined(src: Cv, color = INK): Cv {
  const c = mk(src.width + 2, src.height + 2);
  const g = cx2(c);
  const s = solid(src, color);
  for (const [x, y] of [[0, 1], [2, 1], [1, 0], [1, 2]]) g.drawImage(s, x, y);
  g.drawImage(src, 1, 1);
  return c;
}

function cut(src: Cv, x: number, y: number, w: number, h: number): Cv {
  const c = mk(w, h);
  cx2(c).drawImage(src, x, y, w, h, 0, 0, w, h);
  return c;
}

function tint(src: Cv, m: RGB): Cv {
  const c = mk(src.width, src.height);
  const g = cx2(c, true);
  g.drawImage(src, 0, 0);
  const im = g.getImageData(0, 0, c.width, c.height);
  for (let i = 0; i < im.data.length; i += 4) for (let k = 0; k < 3; k++) im.data[i + k] = Math.min(255, im.data[i + k] * m[k]);
  g.putImageData(im, 0, 0);
  return c;
}

/* ---------------------------------------------------------------- pieces */

const FLAME = [
  ['...p...', '...p...', '..pop..', '..poo..', '.pooop.', '.pojop.', '.ojjop.', '.ojjjo.', '.pjjjp.', '..pjp..'],
  ['....p..', '...pp..', '...po..', '..poop.', '..pojp.', '.pojjo.', '.ojjjo.', '.ojjjp.', '.pjjjp.', '..pjp..'],
  ['..p....', '..pp...', '...op..', '..poo..', '.poojp.', '.pojjp.', '.ojjjo.', '.pjjjo.', '.pjjjp.', '..pjp..'],
];
const MINI = [['.p.', '.o.', 'poo', 'ojo', 'pjp'], ['..p', '.po', '.oo', 'ojp', 'pjp']];
const CANDLE = [
  '....k....', '..cdedc..', '.cdeeedc.', '.deeeedc.', '.deedddc.', '.dedeedc.', '.deeeddc.',
  '.ddeeddc.', '.deeeddb.', '.deeddcb.', '.cdeddcb.', 'bcddddccb', '.bbbbbbb.',
];
const BONE = ['dd.......ed', 'eeddddddeee', 'ddccccccddd', 'cc.......cc'];
const BEAD = ['..ttttt..', '.tssssst.', 'tssuuusst', 'tsuujuust', 'tsujjjust', 'tsuujuust', 'tssuuusst', '.tssssst.', '..ttttt..'];
const GLOB = ['...ppp...', '..pooop..', '.pooooop.', 'pooojooop', 'poojjjoop', 'poojjjoop', '.pojjjop.', '..poopp..', '...ppp...'];
const FENCE = [
  '.dd.dd..', 'deeeeec.', 'deeeeec.', '.deeedb.', '..dedb..', '..dec...', '..dec...', '..dec...', '..dec...', '..dec...', '..dec...',
  '..dec...', '..ddc...', '..dec...', '..dec...', '..dec...', '..dec...', '..dec...', '..ddc...', '..dec...', '..dedb..', '.deeedb.',
  'deeeeec.', 'cddcddb.',
];
const CHIPS = [['dd.', 'cdd', '.cd'], ['ed', 'dc'], ['eddc', '.ccb'], ['.d.', 'dec', '.c.']];
const BONE_END = [
  '..dddd......', '.deeeed.....', 'deeeeeed....', 'deeeeeeedddd', 'ceeeeeeeeeee', '.ceeeeee1111', '.deeeeee1111',
  'deeeeeed1111', 'deeeeddd1111', 'deeedddddddd', 'cddddddccccc', '.cdddddb....', '..cdddb.....', '...bbb......',
];
const RULE_END = ['.dd....', 'deed...', 'eeeedd.', 'deeeeee', 'cdddddd', 'dedcccc', 'dddc...', '.cc....'];

/* Weapons added for the hub: one melee and one ranged for every choice. */
const HATCHET = [
  '.....vzyyyyzv..', '...vzyyyyyyyzv.', '..vzyyyyyyyyyvv', 'wyzyyyyyyyyyyvv', 'wyyyyyyyyyyyyvv',
  'wyyyyyygjgyvzv.', 'wyzzzzzgigzvv..', '...vzzzgggzv...', '......vzzzv....',
  '...........dc..', '...........dc..', '..........bbbb.', '...........bd..', '...........dc..',
  '...........dc..', '...........dc..', '..........bbbb.', '...........bd..', '...........dc..',
  '...........dc..', '...........dc..', '..........bbbb.', '...........bd..', '...........bb..',
  '...........bb..',
];
const MAUL = [
  'vvvvvvvvvvvvvv', 'vyywwwwwwwwyyv', 'vyzzzzzzzzzzyv', 'zyzjzzzzzzjzyz', 'zyzgzzzzzzgzyz',
  'vyvvvvvvvvvvyv', 'vvvvgiiiigvvvv', '....gdcggg....', '.....dc.......', '.....dc.......',
  '....bbbb......', '.....bd.......', '.....dc.......', '.....dc.......', '.....dc.......',
  '....bbbb......', '.....bd.......', '.....dc.......', '.....dc.......', '.....dc.......',
  '....bbbb......', '.....bd.......', '.....dc.......', '.....dc.......', '.....dc.......',
  '....bbbb......', '.....bd.......', '.....bb.......', '.....bb.......',
];
const XBOW = [
  '...............eb.....', '...............bweb...', '...............wbbeb..', '..............w...eb..',
  '.............w.....d..', '............w..ccccd..', 'bdddyyyyyyyyyyyyyyyyyw', 'bbcczzzzzzzzzzzzzzzzzw',
  'bbbbbbbbbbbwbbbcdddd..', '..bdd.c...c.w..ccccd..', '..bdd..i.c...w.....d..', '..bdd..c.c...w.....d..',
  '..bdd...c.....w...d...', '..bdd..........w..eb..', '..bdd...........webb..', '..bbb..........bbbb...',
  '..bbb..........bb.....',
];
const PISTOL = [
  '.cdc..........vyy', 'bccc...vyyyyyyvyy', 'bbb....vvwwwwwvvw', 'bbbjjjjvzzzzzzvvv',
  '.gijwjjvvvvvvvvzz', '.giiijiig.....vzz', '.ghhhhhhg........', '.ghhhhhhgi.......',
  '.gggbdggg.ii.....', '....bd....j.i....', '....bbd..i..i....', '.....bd...ii.....',
  '.....bbd...i.....', '.....bbd.........', '....bbcb.........', '....bbbb.........',
];
const GONNE = [
  '..................vyyyy.', '..................vywww.', '........gig.......vvwwvv',
  '....vzyygigyyyyyyzvvvvvw', '....vzzzgjgzzzzzzzvvvvvv', '..gijjiggigvvvvvvvvvvvvv',
  'bccbjjiggigzzzzzzzvvvvvz', 'bccbiiiggjgzzzzzzzvvvvvv', 'bbbbhhhggigvvvvvvvvzzzz.',
  'bbbbhhhggggi......vzzzz.', '..gggbdg....ii....vvvvv.', '.....bd.....j.i.........',
  '.....bbd...i..i.........', '......bd....ii..........', '......bbd....i..........',
  '......bbd...............', '.....bbcb...............', '.....bbbb...............',
];
const CASTER = [
  '.........o.......o', '.........i.......i', '..........i......i', '...........iiiiii.',
  '...........hiiiih.', '...........hojjoh.', '...........hojwoh.', 'giig.......hpjjoh.',
  'gjigdddddddhoooph.', 'giigdddddddhiiiih.', 'giigccccccciiiiii.', 'ggggbddbibibb....i',
  'ggggbdd..ii......i', '....bdd..j.i......', '....bdd.i..i......', '....bdd..ii.......',
  '....bdd...i.......', '....bdd...........', '....bbcb..........', '....bbbb..........',
];

/** Where each drawing stands: pivot from its left edge (null for the middle) and up from its bottom edge. */
const FOOT: Record<string, [number | null, number]> = {
  pillar: [null, 8], saint: [null, 3], candelabrum: [null, 5], urn: [null, 6], heap: [null, 11], fence: [null, 1], votive: [null, 1], reliquary: [null, 2],
  p_down: [null, 3], p_dr: [null, 3], p_side: [null, 3], p_ur: [null, 3], p_up: [null, 3],
  ossicle: [null, 9], ossicle_b: [null, 8], penitent: [26, 3], penitent_b: [14, 3], chandler: [null, 4], chandler_b: [null, 4],
  snuffer: [23, 0], snuffer_b: [23, 0], chorister: [null, 0], chorister_b: [null, 0], sexton: [36, 5], sexton_b: [29, 4],
  bishop1: [null, 5], bishop2: [null, 13], hammer: [15, 11], censer_s: [9, 22], hand: [null, 6], staff: [10, 66],
  hatchet: [12.5, 4], maul: [6.5, 5], xbow: [4, 6], pistol: [6.5, 6], gonne: [7.5, 6], caster: [6, 6],
};

type Hot = [number, number, number, number, (r: number, g: number, b: number) => boolean];
const ember = (r: number, g: number, b: number) => r > 170 && r - b > 92 && g < r * 0.88;
const flame = (r: number, _g: number, b: number) => r > 200 && r - b > 80;
/** Pixels that shine by themselves: eyes, embers, wicks. */
const GLOWS: Record<string, Hot[]> = {
  p_down: [[8, 12, 30, 24, ember], [13, 28, 25, 44, ember]],
  p_side: [[18, 12, 33, 24, ember], [15, 28, 30, 44, ember]],
  p_dr: [[8, 8, 36, 24, ember], [8, 27, 34, 46, ember]],
  ossicle: [[14, 8, 32, 20, (r, g) => r > 110 && r - g > 55]],
  chandler: [[0, 0, 34, 26, flame]],
  chandler_b: [[0, 0, 36, 30, flame]],
  snuffer: [[14, 5, 34, 17, (r, g, b) => (r + g + b) / 3 > 140]],
  bishop1: [[20, 32, 47, 44, ember]],
  bishop2: [[16, 0, 48, 18, flame], [18, 32, 47, 46, ember], [16, 62, 50, 98, (r, g, b) => r > 150 && r - b > 90 && g < r * 0.86]],
  censer_s: [[0, 4, 18, 21, (r, g) => r > 160 && g < r * 0.66]],
};

export interface Theme {
  floor: RGB;
  wall: RGB;
  /** Light from below and from above when no flame reaches. */
  amb: RGB;
  sky: RGB;
  flame: RGB;
  fog: RGB;
  moon: RGB;
}

export const THEMES: Theme[] = [
  { floor: [1.46, 1.38, 1.34], wall: [1.26, 1.18, 1.12], amb: [0.17, 0.14, 0.25], sky: [0.26, 0.25, 0.42], flame: [1.0, 0.68, 0.36], fog: [0.24, 0.15, 0.3], moon: [0.4, 0.5, 0.86] },
  { floor: [1.16, 1.44, 1.3], wall: [1.06, 1.22, 1.08], amb: [0.08, 0.18, 0.17], sky: [0.13, 0.31, 0.28], flame: [1.0, 0.76, 0.42], fog: [0.09, 0.27, 0.2], moon: [0.32, 0.72, 0.6] },
  { floor: [1.08, 1.32, 1.74], wall: [1.0, 1.12, 1.4], amb: [0.1, 0.15, 0.33], sky: [0.16, 0.26, 0.54], flame: [1.0, 0.76, 0.52], fog: [0.08, 0.18, 0.42], moon: [0.36, 0.58, 1.0] },
  { floor: [1.54, 1.16, 1.1], wall: [1.34, 1.06, 1.0], amb: [0.24, 0.1, 0.15], sky: [0.4, 0.15, 0.21], flame: [1.0, 0.62, 0.32], fog: [0.44, 0.08, 0.1], moon: [0.9, 0.26, 0.24] },
  { floor: [1.34, 1.24, 1.36], wall: [1.28, 1.16, 1.1], amb: [0.19, 0.13, 0.26], sky: [0.29, 0.21, 0.44], flame: [1.0, 0.7, 0.4], fog: [0.32, 0.14, 0.25], moon: [0.9, 0.6, 0.8] },
];

export interface Sprite {
  w: number;
  h: number;
  /** The pixel that stands on the floor position. */
  ax: number;
  ay: number;
  base: Cv;
  /** Corner of the drawing in the GPU atlas. */
  u: number;
  v: number;
}

/** Pixels plus bump normals (x right, y down, z out of the surface). */
export interface Tex {
  w: number;
  h: number;
  c: Uint8ClampedArray;
  n: Float32Array;
}

export interface Glyph {
  fill: Sprite;
  line: Sprite;
  adv: number;
}

export interface Art {
  s: Record<string, Sprite>;
  /** Colour and relief atlases for the GPU. Relief alpha marks self-lit pixels. */
  gpu: { w: number; h: number; col: Uint8ClampedArray; rel: Uint8ClampedArray };
  font: Record<string, Glyph>;
  tex: Record<'floor' | 'wall' | 'door' | 'sarc' | 'altar' | 'throne', Tex>;
  /** Interface pieces. */
  candle: Cv;
  candleOut: Cv;
  vert: Cv;
  vertOff: Cv;
  flameStrip: Cv;
  boneEnd: Cv;
  ruleEnd: Cv;
  arch: Cv;
  brick: Cv;
  puffs: Cv[][];
}

/** Dithered smoke discs for the interface, densest first. */
function makePuffs(): Cv[][] {
  return ['#8f8078'].map((col) =>
    [0, 1, 2, 3, 4].map((k) => {
      const r = 4 + k * 2;
      const c = mk(r * 2, r * 2);
      const g = cx2(c);
      g.fillStyle = col;
      for (let y = 0; y < r * 2; y++)
        for (let x = 0; x < r * 2; x++) {
          const d = Math.hypot(x + 0.5 - r, y + 0.5 - r) / r;
          if ((1 - d) * (1.15 - k * 0.2) * 16 > BAYER[((y & 3) << 2) | (x & 3)] + 0.5) g.fillRect(x, y, 1, 1);
        }
      return c;
    }),
  );
}

const glowCache = new Map<string, Cv>();
/** Banded, dithered halo as a canvas, for the title and the menus. */
export function halo(r: number, col: RGB, a = 0.6): Cv {
  const key = `${r}|${col.join()}|${a}`;
  let c = glowCache.get(key);
  if (c) return c;
  c = mk(r * 2, r * 2);
  const g = cx2(c);
  const im = g.createImageData(r * 2, r * 2);
  for (let y = 0; y < r * 2; y++)
    for (let x = 0; x < r * 2; x++) {
      const d = Math.hypot(x + 0.5 - r, y + 0.5 - r) / r;
      if (d >= 1) continue;
      const v = (1 - d) * (1 - d) * 5 + BAYER[((y & 3) << 2) | (x & 3)] / 16;
      const i = (y * r * 2 + x) * 4;
      im.data[i] = col[0];
      im.data[i + 1] = col[1];
      im.data[i + 2] = col[2];
      im.data[i + 3] = (Math.min(5, Math.floor(v)) / 5) * a * 255;
    }
  g.putImageData(im, 0, 0);
  glowCache.set(key, c);
  return c;
}

const urlCache = new Map<Cv, string>();
export const toURL = (c: Cv) => {
  let u = urlCache.get(c);
  if (!u) urlCache.set(c, (u = c.toDataURL()));
  return u;
};

/** Relief from brightness: mortar sinks, skulls and flagstones stand proud. */
function texture(src: Cv, bump: number): Tex {
  const { width: w, height: h } = src;
  const c = cx2(src, true).getImageData(0, 0, w, h).data;
  const lum = new Float32Array(w * h);
  for (let i = 0; i < w * h; i++) lum[i] = c[i * 4 + 3] > 127 ? (c[i * 4] * 0.3 + c[i * 4 + 1] * 0.59 + c[i * 4 + 2] * 0.11) / 255 : 0;
  const at = (x: number, y: number) => lum[clamp(y, 0, h - 1) * w + ((x + w) % w)];
  const soft = (x: number, y: number) => at(x, y) * 0.5 + (at(x - 1, y) + at(x + 1, y) + at(x, y - 1) + at(x, y + 1)) * 0.125;
  const n = new Float32Array(w * h * 3);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const nx = (soft(x - 1, y) - soft(x + 1, y)) * bump;
      const ny = (soft(x, y - 1) - soft(x, y + 1)) * bump;
      const l = 1 / Math.hypot(nx, ny, 1);
      const i = (y * w + x) * 3;
      n[i] = nx * l;
      n[i + 1] = ny * l;
      n[i + 2] = l;
    }
  return { w, h, c, n };
}

/** Rounded relief for a flat drawing: edges fall away, bright patches stand proud. */
function relief(px: Uint8ClampedArray, out: Uint8ClampedArray, W: number, s: Sprite, hot?: Hot[]) {
  const { w, h, u, v } = s;
  const d = new Float32Array(w * h);
  const lum = new Float32Array(w * h);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const k = ((v + y) * W + u + x) * 4;
      d[y * w + x] = px[k + 3] > 127 ? 99 : 0;
      lum[y * w + x] = (px[k] * 0.3 + px[k + 1] * 0.59 + px[k + 2] * 0.11) / 255;
    }
  const D = (x: number, y: number) => (x < 0 || y < 0 || x >= w || y >= h ? 0 : d[y * w + x]);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const i = y * w + x;
      if (d[i]) d[i] = Math.min(d[i], D(x - 1, y) + 1, D(x, y - 1) + 1, D(x - 1, y - 1) + 1.4, D(x + 1, y - 1) + 1.4);
    }
  for (let y = h - 1; y >= 0; y--)
    for (let x = w - 1; x >= 0; x--) {
      const i = y * w + x;
      if (d[i]) d[i] = Math.min(d[i], D(x + 1, y) + 1, D(x, y + 1) + 1, D(x + 1, y + 1) + 1.4, D(x - 1, y + 1) + 1.4);
    }
  const R = clamp(Math.min(w, h) * 0.3, 2.5, 10);
  const H = (x: number, y: number) => {
    const q = D(x, y);
    return q ? Math.sqrt(1 - (1 - Math.min(1, q / R)) ** 2) * R + lum[y * w + x] * 2 : 0;
  };
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const k = ((v + y) * W + u + x) * 4;
      const nx = clamp((H(x - 1, y) - H(x + 1, y)) * 0.5, -1.7, 1.7);
      const ny = clamp((H(x, y + 1) - H(x, y - 1)) * 0.5, -1.7, 1.7);
      const l = 127.5 / Math.hypot(nx, ny, 1);
      out[k] = nx * l + 127.5;
      out[k + 1] = ny * l + 127.5;
      out[k + 2] = l + 127.5;
      const lit = hot?.some(([a, b, c, e, f]) => x >= a && x < c && y >= b && y < e && f(px[k], px[k + 1], px[k + 2]));
      out[k + 3] = lit ? 255 : 0;
    }
}

export async function loadArt(): Promise<Art> {
  const img = new Image();
  img.src = atlasUrl;
  await img.decode();
  const atlas = mk(img.width, img.height);
  cx2(atlas, true).drawImage(img, 0, 0);

  const s: Record<string, Sprite> = {};
  const add = (name: string, base: Cv) => {
    const f = FOOT[name];
    const [w, h] = [base.width, base.height];
    s[name] = { w, h, base, ax: f?.[0] ?? w >> 1, ay: f ? h - f[1] : h >> 1, u: 0, v: 0 };
  };
  for (const [name, r] of Object.entries(rects as unknown as Record<string, number[]>)) add(name, cut(atlas, r[0], r[1], r[2], r[3]));

  FLAME.forEach((f, i) => add(`flame${i}`, asc(f)));
  MINI.forEach((f, i) => add(`mini${i}`, asc(f)));
  CHIPS.forEach((f, i) => add(`chip${i}`, asc(f)));
  add('votive', outlined(asc(CANDLE)));
  add('shard', outlined(asc(BONE), '#7d1a1d'));
  add('bead', asc(BEAD));
  add('glob', asc(GLOB));
  add('fence', outlined(asc(FENCE)));
  add('skull', cut(s.wallraw.base, 22, 18, 11, 14));
  add('mitre', cut(s.bishop1.base, 19, 5, 29, 28));
  add('reliquary', cut(s.altar.base, 25, 0, 15, 30));
  // Weapons carried in the hub and in the run.
  add('hatchet', outlined(asc(HATCHET)));
  add('maul', outlined(asc(MAUL)));
  add('xbow', outlined(asc(XBOW)));
  add('pistol', outlined(asc(PISTOL)));
  add('gonne', outlined(asc(GONNE)));
  add('caster', outlined(asc(CASTER)));

  {
    const c = mk(28, 11);
    const g = cx2(c);
    for (let y = 0; y < 11; y++)
      for (let x = 0; x < 28; x++) {
        const d = Math.hypot((x - 13.5) / 14, (y - 5) / 5.5);
        if (d > 1 || d < 0.72) continue;
        g.fillStyle = y < 4 ? PAL.h : d > 0.86 ? PAL.i : PAL.j;
        g.fillRect(x, y, 1, 1);
      }
    add('nimbus', c);
  }

  // The statue without its plinth: the plinth is built in the room, at the right angle.
  {
    const c = mk(32, 65);
    const g = cx2(c);
    g.drawImage(s.statue.base, 0, 0);
    g.clearRect(0, 53, 5, 12);
    g.clearRect(27, 53, 5, 12);
    add('saint', c);
  }
  // The staff below the crozier hook is drawn on, so the whole thing reads at boss height.
  {
    const hook = s.crozier.base;
    const c = mk(hook.width, 132);
    const g = cx2(c);
    const len = 132 - hook.height;
    g.fillStyle = INK;
    g.fillRect(7, hook.height - 4, 6, len + 4);
    g.fillStyle = '#4b3d3a';
    g.fillRect(8, hook.height - 4, 4, len + 3);
    g.fillStyle = '#8a7468';
    g.fillRect(8, hook.height - 4, 1, len + 3);
    g.drawImage(hook, 0, 0);
    add('staff', c);
  }

  // Letters that live inside the scene: hard pixels, with a separate ink outline.
  const font: Record<string, Glyph> = {};
  const FONT = '18.6667px "Jersey 10", "Pixelify Sans", monospace';
  const probe = cx2(mk(1, 1));
  probe.font = FONT;
  // ASCII first; then the Cyrillic block, because the game speaks Russian too.
  const glyph = (ch: string) => {
    const adv = Math.max(1, Math.round(probe.measureText(ch).width));
    const c = mk(adv + 2, 20);
    const g = cx2(c, true);
    g.font = FONT;
    g.fillStyle = '#fff';
    g.fillText(ch, 1, 15);
    const im = g.getImageData(0, 0, c.width, c.height);
    let ink = 0;
    for (let k = 3; k < im.data.length; k += 4) {
      im.data[k] = im.data[k] > 110 ? 255 : 0;
      im.data[k - 1] = im.data[k - 2] = im.data[k - 3] = 255;
      if (im.data[k]) ink++;
    }
    if (!ink) return;
    g.putImageData(im, 0, 0);
    const key = ch.charCodeAt(0).toString(16);
    add(`f${key}`, c);
    add(`o${key}`, solid(outlined(c), INK));
    font[ch] = { fill: s[`f${key}`], line: s[`o${key}`], adv };
  };
  for (let i = 33; i < 127; i++) glyph(String.fromCharCode(i));
  for (let i = 0x0400; i <= 0x045f; i++) glyph(String.fromCharCode(i));

  // Pack everything the scene draws into one GPU atlas.
  const skip = new Set(['floor', 'wallraw', 'doorraw', 'sarcophagus', 'altar', 'throne', 'statue', 'crozier', 'censer']);
  const names = Object.keys(s).filter((n) => !skip.has(n) && !(s[`${n}_s`] && n !== 'hammer')).sort((a, b) => s[b].h - s[a].h);
  const W = 1024;
  let x = 0;
  let y = 0;
  let row = 0;
  for (const n of names) {
    const q = s[n];
    if (x + q.w + 1 > W) {
      x = 0;
      y += row + 1;
      row = 0;
    }
    q.u = x;
    q.v = y;
    x += q.w + 1;
    row = Math.max(row, q.h);
  }
  const H = y + row + 1;
  const sheet = mk(W, H);
  const sg = cx2(sheet, true);
  for (const n of names) sg.drawImage(s[n].base, s[n].u, s[n].v);
  const col = sg.getImageData(0, 0, W, H).data;
  const rel = new Uint8ClampedArray(col.length);
  for (const n of names) relief(col, rel, W, s[n], GLOWS[n]);

  // Relic niches and doorways reuse the arch, with the bone infill outside it cleared away.
  const arch = cut(s.doorraw.base, 0, 0, 56, 82);
  {
    const g = cx2(arch);
    for (let j = 0; j < 82; j++) {
      const half = j < 2 ? 6 : j < 42 ? Math.min(28, 6 + Math.sqrt((j - 1) / 41) * 22.5) : 28;
      g.clearRect(0, j, Math.floor(28 - half), 1);
      g.clearRect(Math.ceil(28 + half), j, 28, 1);
    }
  }

  // The corruption gauge is the hanged prior's spine laid on its side, three lengths long.
  const spine = mk(120, 16);
  {
    const g = cx2(spine);
    g.translate(0, 16);
    g.rotate(-Math.PI / 2);
    for (let i = 0; i < 3; i++) g.drawImage(s.spine.base, 0, 10, 16, 40, 0, i * 40, 16, 40);
  }
  const strip = mk(21, 10);
  [0, 1, 2].forEach((i) => cx2(strip).drawImage(s[`flame${i}`].base, i * 7, 0));
  const wall = cut(s.wallraw.base, 10, 0, 64, 96);

  return {
    s,
    gpu: { w: W, h: H, col, rel },
    font,
    tex: {
      floor: texture(s.floor.base, 5),
      wall: texture(wall, 3.4),
      door: texture(arch, 3),
      sarc: texture(s.sarcophagus.base, 3),
      altar: texture(s.altar.base, 2.4),
      throne: texture(s.throne.base, 2.4),
    },
    candle: outlined(asc(CANDLE)),
    candleOut: outlined(asc(CANDLE, { e: '3', d: '3', c: '2', b: '1' })),
    vert: tint(spine, [0.72, 1.02, 0.5]),
    vertOff: tint(spine, [0.52, 0.47, 0.46]),
    flameStrip: strip,
    boneEnd: asc(BONE_END),
    ruleEnd: asc(RULE_END),
    arch,
    brick: tint(wall, [0.34, 0.31, 0.32]),
    puffs: makePuffs(),
  };
}
