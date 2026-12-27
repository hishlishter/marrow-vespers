import type { RGB } from './art';
import type { EnemyKind, MeleeKind, RangedKind } from './content';
import type { RoomArt } from './paint';
import type { Occ } from './shadow';

export type Dir = 'n' | 'e' | 's' | 'w';
export type RoomKind = 'hub' | 'start' | 'combat' | 'relic' | 'chapel' | 'warden' | 'boss';
export type HubSpotKind = 'melee' | 'ranged' | 'vow';

/** Altars in the armoury: the three choices, and the gate that leads into the night. */
export interface Hub {
  spots: { k: HubSpotKind; x: number; y: number; z: number }[];
  exit: { x: number; y: number };
}

export interface Solid {
  x: number;
  y: number;
  w: number;
  h: number;
}

export type PropKind = 'pillar' | 'statue' | 'sarcophagus' | 'altar' | 'throne' | 'urn' | 'heap';

export interface Prop {
  k: PropKind;
  /** Middle of the footprint. */
  x: number;
  y: number;
  /** The long side runs east to west. */
  along: boolean;
  flip: boolean;
  hp: number;
  solid: Solid;
  occ: Occ[];
  shake: number;
  dead: boolean;
}

export interface Candle {
  x: number;
  y: number;
  lit: boolean;
  glow: number;
  seed: number;
  /** Seconds until this candle lights itself, or 0. */
  delay: number;
  /** Shadow map of everything that never moves. */
  stat: Float32Array;
}

export interface Door {
  dir: Dir;
  x: number;
  y: number;
  to: number;
  kind: RoomKind;
  shut: number;
}

export interface Pool {
  x: number;
  y: number;
  r: number;
  seed: number;
}

/** Raised floor with steps on every side, measured in wall columns. */
export interface Dais {
  u0: number;
  v0: number;
  u1: number;
  v1: number;
  steps: number;
}

/** Light falling through a window, in room pixels. */
export interface Shaft {
  x0: number;
  y0: number;
  x1: number;
  y1: number;
  w0: number;
  w1: number;
  c: RGB;
}

export interface SpawnReq {
  kind: EnemyKind;
  elite?: boolean;
  warden?: boolean;
}

export interface Room {
  id: number;
  kind: RoomKind;
  /** Floor extents in world units. */
  w: number;
  h: number;
  /** The same two walls in screen columns, and their height. */
  lu: number;
  lv: number;
  wall: number;
  props: Prop[];
  solids: Solid[];
  candles: Candle[];
  doors: Door[];
  pools: Pool[];
  dais: Dais[];
  shafts: Shaft[];
  /** Small flames on the kerb posts beside the causeways. */
  vigils: { x: number; y: number; z: number }[];
  window: { x: number; z: number; r: number } | null;
  nav: Uint8Array;
  nw: number;
  nh: number;
  art: RoomArt;
  waves: SpawnReq[][];
  altar: { x: number; y: number; z: number; kind: 'relic' | 'chapel'; used: boolean; armed: boolean } | null;
  exit: { x: number; y: number; open: number } | null;
  hub?: Hub | null;
}

export interface FloorNode {
  id: number;
  gx: number;
  gy: number;
  kind: RoomKind;
  links: Partial<Record<Dir, number>>;
  seen: boolean;
  visited: boolean;
  cleared: boolean;
  step: number;
  relic: boolean;
  room?: Room;
}

export interface Floor {
  hour: number;
  nodes: FloorNode[];
}

export interface BossState {
  phase: 1 | 2;
  pat: string;
  last: string;
  t: number;
  n: number;
  rest: number;
  /** Cinematic countdown: the bishop neither acts nor takes harm. */
  cine: number;
  cineKind: 'intro' | 'turn' | 'end' | '';
  posture: number;
  kneel: number;
  ang: number;
  /** Crozier: turn, and offset from the bishop's feet in screen pixels. */
  crozA: number;
  crozX: number;
  crozY: number;
  arms: { x: number; y: number; z: number; tx: number; ty: number; t: number; dur: number; st: 'hover' | 'raise' | 'down' }[];
}

export interface Foe {
  id: number;
  kind: EnemyKind;
  x: number;
  y: number;
  z: number;
  r: number;
  hp: number;
  max: number;
  spd: number;
  dmg: number;
  st: string;
  t: number;
  cd: number;
  vx: number;
  vy: number;
  kx: number;
  ky: number;
  flip: boolean;
  /** Turned away from the camera. */
  back: boolean;
  fly: boolean;
  elite: boolean;
  warden: boolean;
  name: string;
  /** How often a warden has called for help. */
  calls: number;
  flash: number;
  hurtT: number;
  stun: number;
  ash: number;
  ashT: number;
  spawn: number;
  walk: number;
  seed: number;
  n: number;
  dead: boolean;
  b?: BossState;
}

export type HazardKind = 'circle' | 'cone' | 'line' | 'ring' | 'fire' | 'rot';

export interface Hazard {
  k: HazardKind;
  x: number;
  y: number;
  r: number;
  t: number;
  /** Seconds of warning before it strikes; for lasting hazards, their lifetime. */
  warn: number;
  dmg: number;
  a: number;
  half: number;
  x2: number;
  y2: number;
  fx: 'slam' | 'wax' | 'hand' | 'bones' | 'whip' | 'aim' | '';
  from: { x: number; y: number } | null;
  owner: Foe | null;
  friendly: boolean;
  spd: number;
  hit: boolean;
  tick: number;
  seed: number;
}

export interface Shot {
  k: 'bone' | 'bead' | 'skull';
  x: number;
  y: number;
  vx: number;
  vy: number;
  r: number;
  life: number;
  dmg: number;
  spin: number;
  friendly: boolean;
  ghost: boolean;
  /** Ash marks a friendly hit leaves, and the shove it gives. */
  ash?: number;
  kb?: number;
  /** Friendly shots that burst into fire on landing. */
  fire?: number;
}

export interface Part {
  k: 'spark' | 'chip' | 'puff';
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  t: number;
  life: number;
  size: number;
  col: RGB;
  /** Which bone splinter to draw, or -1 for a plain grain. */
  chip: number;
}

export interface Ring {
  x: number;
  y: number;
  r0: number;
  r1: number;
  t: number;
  life: number;
  col: RGB;
  th: number;
}

export interface FloatText {
  x: number;
  y: number;
  z: number;
  t: number;
  life: number;
  str: string;
  col: RGB;
  big: boolean;
}

export interface Drop {
  k: 'candle' | 'relic';
  x: number;
  y: number;
  t: number;
  armed: boolean;
}

export interface Mods {
  slam: number;
  reach: number;
  speed: number;
  crit: number;
  ashMax: number;
  shards: boolean;
  marrow: boolean;
  steps: number;
  martyr: boolean;
  rosary: boolean;
  trail: boolean;
  clapper: boolean;
  ward: boolean;
  /** Starting vow modifiers. */
  meleeDmg: number;
  rangedDmg: number;
  rotFromKills: number;
  rotFromDark: number;
  lightRadius: number;
  hurtTaken: number;
  stepFast: number;
  tollDmg: number;
  vowRot: number;
  fireRate: number;
}

export type PlayerAct = 'none' | 'sweep' | 'whirl' | 'hurl' | 'wind' | 'slam' | 'recover';

export interface Player {
  x: number;
  y: number;
  /** Height of the floor underfoot. */
  z: number;
  vx: number;
  vy: number;
  r: number;
  face: number;
  aim: number;
  /** Which of eight ways the body is drawn: 0 right, 2 toward the camera, 6 away. */
  look: number;
  hp: number;
  maxHp: number;
  rot: number;
  inv: number;
  flash: number;
  walk: number;
  moving: number;
  dashT: number;
  dashCd: number;
  dashN: number;
  dashX: number;
  dashY: number;
  act: PlayerAct;
  /** Chosen arsenal: one melee and one ranged weapon. */
  melee: MeleeKind;
  ranged: RangedKind;
  /** Ranged cooldown. */
  shotT: number;
  /** Presentation-only ranged raise, shot age, aim and reload duration. */
  rangedRaise: number;
  rangedT: number;
  rangedAim: number;
  rangedCd: number;
  t: number;
  charge: number;
  chain: number;
  chainT: number;
  swing: 1 | -1;
  slams: number;
  ward: boolean;
  dead: boolean;
  deadT: number;
  /** Censer: floor position, height, how it hangs. */
  cx: number;
  cy: number;
  cz: number;
  cvx: number;
  cvy: number;
  ca: number;
  cr: number;
  pcx: number;
  pcy: number;
  /** Swing angle and radius last frame, NaN when a new attack begins. */
  la: number;
  lr: number;
  aimA: number;
  hits: Map<number, number>;
  trail: { x: number; y: number; t: number; key: number }[];
  ghosts: { x: number; y: number; z: number; t: number; look: number }[];
}
