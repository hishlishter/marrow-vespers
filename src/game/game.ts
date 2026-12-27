import { fmtT, L, T } from '../i18n';
import { loadArt, type Art } from './art';
import { Sound } from './audio';
import { bossBroken, makeBoss, updateBoss } from './boss';
import {
  ENEMIES, HOURS, MELEE, NUMERALS, RANGED, RELICS, RITE_COST, ROT_PERIL, ROT_TAINT, relicById, vowById,
  type EnemyKind, type MeleeKind, type RangedKind,
} from './content';
import { RNG, Store, TAU, angDelta, clamp, gdist, isoX, isoY, lerp, octant, pick, rand, unIso } from './core';
import { GLOW, NAV, OPPOSITE, buildRoom, cellAt, genFloor, removeProp } from './dungeon';
import { foeHeight, makeFoe, updateFoe } from './enemies';
import { burst, puff, ring, say, settle, shoot, updateFx, updateHazards, updateShots } from './fx';
import { Gfx } from './gl';
import { Input } from './input';
import { openPit } from './paint';
import { makePlayer, updatePlayer } from './player';
import { drawScene } from './scene';
import { blocked } from './shadow';
import type {
  Candle, Dir, Drop, FloatText, Floor, FloorNode, Foe, Hazard, HubSpotKind, Mods, Part, Player, Prop, Ring, Room, RoomKind, Shot,
} from './types';

export type Mode = 'boot' | 'title' | 'play' | 'pause' | 'relic' | 'chapel' | 'hour' | 'dead' | 'won' | 'altar';

/** What the vessel carries out of the armoury. */
export interface Loadout {
  melee: MeleeKind | null;
  ranged: RangedKind | null;
  vow: string | null;
}

/** In the armoury: one of the three altars, or the northern gate. */
export type HubSpot = HubSpotKind | 'exit';

export interface ScoreRow {
  score: number;
  hour: string;
  kills: number;
  won: boolean;
  at: number;
}

export interface MapCell {
  id: number;
  gx: number;
  gy: number;
  kind: RoomKind;
  state: 'here' | 'done' | 'open' | 'known';
  links: Dir[];
}

export interface EndStats {
  score: number;
  best: boolean;
  hour: string;
  kills: number;
  tolls: number;
  relics: string[];
  time: number;
}

export interface UI {
  mode: Mode;
  /** The browser could not start WebGL 2. */
  broken: boolean;
  /** CSS pixels per scene pixel, and per interface pixel. */
  px: number;
  hud: number;
  touch: boolean;
  hp: number;
  maxHp: number;
  rot: number;
  /** Whether light or darkness is working on the vessel; null once a room is safe. */
  lit: boolean | null;
  score: number;
  mult: number;
  chain: number;
  hour: number;
  loop: number;
  relics: string[];
  map: MapCell[];
  boss: { name: string; frac: number; phase: number } | null;
  card: { title: string; sub: string; portrait: boolean } | null;
  toast: { id: number; title: string; sub: string; tone: 'gold' | 'rot' | 'red' } | null;
  offer: string[];
  tut: { move: boolean; melee: boolean; ranged: boolean; dash: boolean } | null;
  end: EndStats | null;
  scores: ScoreRow[];
  unlocked: number;
  muted: boolean;
  shake: boolean;
  fog: boolean;
  nudge: number;
  /** The weapons and vow chosen in the armoury. */
  loadout: Loadout;
  /** Which altar panel is open, if any. */
  altar: HubSpotKind | null;
  /** What the vessel is standing next to in the armoury. */
  hubNear: HubSpot | null;
  /** True while the current room is the armoury. */
  hubRoom: boolean;
}

const SAVE_KEY = 'marrow-vespers';
interface Save {
  scores: ScoreRow[];
  unlocked: number;
  muted: boolean;
  shake: boolean;
  fog: boolean;
  loadout: Loadout;
}

const NO_LOADOUT: Loadout = { melee: null, ranged: null, vow: null };

function cleanLoadout(v: Partial<Loadout> | undefined): Loadout {
  return {
    melee: v && MELEE.includes(v.melee as MeleeKind) ? (v.melee as MeleeKind) : null,
    ranged: v && RANGED.includes(v.ranged as RangedKind) ? (v.ranged as RangedKind) : null,
    vow: v && typeof v.vow === 'string' && vowById(v.vow) ? v.vow : null,
  };
}

function readSave(): Save {
  const base: Save = {
    scores: [], unlocked: 0, muted: false, shake: !window.matchMedia?.('(prefers-reduced-motion: reduce)').matches,
    fog: true, loadout: { ...NO_LOADOUT },
  };
  try {
    const s = { ...base, ...(JSON.parse(localStorage.getItem(SAVE_KEY) ?? '{}') as Partial<Save>) };
    s.loadout = cleanLoadout(s.loadout);
    if (typeof s.fog !== 'boolean') s.fog = true;
    return s;
  } catch {
    return base;
  }
}

const WHISPERS = ['whispers0', 'whispers1', 'whispers2', 'whispers3', 'whispers4', 'whispers5'];
type Source = 'censer' | 'hammer' | 'toll' | 'rite' | 'fire' | 'shard';

const baseMods = (): Mods => ({
  slam: 1, reach: 1, speed: 1, crit: 0.04, ashMax: 3, shards: false, marrow: false, steps: 1,
  martyr: false, rosary: false, trail: false, clapper: false, ward: false,
  meleeDmg: 1, rangedDmg: 1, rotFromKills: 1, rotFromDark: 1, lightRadius: 1, hurtTaken: 1, stepFast: 1, tollDmg: 1, vowRot: 1, fireRate: 1,
});

export class Game {
  private save = readSave();
  /** The armoury picks, remembered between visits and nights. */
  loadout: Loadout = this.save.loadout;
  readonly store = new Store<UI>({
    mode: 'boot', broken: false, px: 2, hud: 2, touch: window.matchMedia?.('(pointer: coarse)').matches ?? false, hp: 5, maxHp: 5, rot: 0, lit: null,
    score: 0, mult: 1, chain: 0, hour: 0, loop: 0, relics: [], map: [], boss: null, card: null, toast: null, offer: [], tut: null,
    end: null, scores: this.save.scores, unlocked: this.save.unlocked, muted: this.save.muted, shake: this.save.shake, fog: this.save.fog, nudge: 0,
    loadout: this.save.loadout, altar: null, hubNear: null, hubRoom: false,
  });
  readonly input = new Input();
  readonly audio = new Sound();
  art!: Art;
  gfx!: Gfx;

  room!: Room;
  floor!: Floor;
  p: Player = makePlayer();
  foes: Foe[] = [];
  shots: Shot[] = [];
  haz: Hazard[] = [];
  parts: Part[] = [];
  rings: Ring[] = [];
  texts: FloatText[] = [];
  drops: Drop[] = [];
  mods = baseMods();
  relics: string[] = [];

  time = 0;
  score = 0;
  hour = 0;
  loop = 0;
  nudge = 0;

  /** View: top-left corner in room pixels, and size. */
  cam = { x: 0, y: 0 };
  fade = 1;
  wash: { col: string; a: number } = { col: '#000000', a: 0 };
  dawn = 0;
  locked = false;
  readonly motes = Array.from({ length: 46 }, () => ({ x: Math.random(), y: Math.random(), z: rand(0, 96), s: rand(3, 9), p: rand(0, 9) }));

  private canvas!: HTMLCanvasElement;
  private W = 640;
  private H = 360;
  private view: [number, number, number] | null = null;
  private lag = 0;
  /** Moves the camera closer when even that is not enough. */
  private near = 0;
  private raf = 0;
  private boot = 0;
  private last = 0;
  private rng = new RNG(1);
  private shakeT = 0;
  private kick = { x: 0, y: 0 };
  private stopT = 0;
  private slowT = 0;
  private swap: (() => void) | null = null;
  private cardT = 0;
  private waveT = 0;
  private wave = 0;
  private clean = true;
  private combo = 0;
  private comboT = 0;
  private kills = 0;
  private tolls = 0;
  private runT = 0;
  private endT = 0;
  private whisperT = 4;
  private darkT = 0;
  private heartT = 0;
  private toastT = 0;
  private toastId = 0;
  private told = new Set<string>();
  private flow = new Int16Array(0);
  private flowT = 0;
  private lit = true;
  /** Hour the night begins at once the vessel steps through the armoury gate. */
  private hubFrom = 0;
  /** Altars that have been stepped away from since they last opened. */
  private hubArm = new Map<HubSpotKind, boolean>();
  private hubGateT = 0;
  private hubNear: HubSpot | null = null;

  /* ---------------------------------------------------------- lifecycle */

  async start(canvas: HTMLCanvasElement) {
    const boot = ++this.boot;
    this.canvas = canvas;
    this.audio.muted = this.save.muted;
    const [art] = await Promise.all([
      loadArt(),
      document.fonts?.load('19px "Jersey 10"').catch(() => null),
      document.fonts?.load('43px "Jacquard 24"').catch(() => null),
      document.fonts?.load('19px "Pixelify Sans"').catch(() => null),
      document.fonts?.load('43px "Ruslan Display"').catch(() => null),
    ]);
    // A strict-mode remount may have disposed this start while it was loading.
    if (boot !== this.boot) return;
    this.art = art;
    const gfx = Gfx.create(canvas, art);
    if (!gfx) {
      this.store.set({ broken: true });
      return;
    }
    this.gfx = gfx;
    if (this.view) this.resize(...this.view);
    this.input.attach();
    this.input.onKey = (code) => {
      this.audio.unlock();
      if (this.store.get().touch) this.store.set({ touch: false });
      if (code === 'KeyM') this.toggleMute();
      const m = this.store.get().mode;
      if (code === 'Escape' || code === 'KeyP') {
        if (m === 'altar') this.closeAltar();
        else this.togglePause();
      }
      // From the armoury the Enter key walks straight through the gate (or says what is missing).
      if (code === 'Enter' && m === 'play' && this.room?.kind === 'hub') this.tryEnterNight();
    };
    document.addEventListener('visibilitychange', this.onHide);
    window.addEventListener('blur', this.onBlur);
    this.store.set({ mode: 'title' });
    this.last = performance.now();
    this.raf = requestAnimationFrame(this.frame);
  }

  dispose() {
    this.boot++;
    cancelAnimationFrame(this.raf);
    this.input.detach();
    this.audio.dispose();
    document.removeEventListener('visibilitychange', this.onHide);
    window.removeEventListener('blur', this.onBlur);
  }

  private onHide = () => {
    this.audio.suspend(document.hidden);
    if (document.hidden) this.onBlur();
  };

  private onBlur = () => {
    // The armoury is a safe room: leaving the window there must not throw a pause screen over it.
    if (this.store.get().mode === 'play' && !this.p.dead && this.room?.kind !== 'hub') this.setMode('pause');
  };

  resize(cssW: number, cssH: number, dpr: number) {
    if (cssW < 10 || cssH < 10) return;
    this.view = [cssW, cssH, dpr];
    if (!this.gfx) return;
    const portrait = cssH > cssW;
    // Wide enough to take in most of a hall at once.
    const raw = (Math.min(cssW, cssH) * dpr) / (portrait ? 480 : 456) + this.near;
    // Whole device pixels on ordinary screens; half steps are invisible on dense ones.
    const scale = Math.max(1, dpr >= 2 ? Math.round(raw * 2) / 2 : Math.round(raw));
    // One spare pixel each way lets the picture glide between whole pixels.
    this.W = Math.ceil((cssW * dpr) / scale) + 1;
    this.H = Math.ceil((cssH * dpr) / scale) + 1;
    const cv = this.canvas;
    cv.width = this.W;
    cv.height = this.H;
    cv.style.width = `${(this.W * scale) / dpr}px`;
    cv.style.height = `${(this.H * scale) / dpr}px`;
    this.gfx.resize(this.W, this.H);
    const want = clamp(Math.min(window.innerWidth, window.innerHeight) / 420, 1.3, 4);
    this.store.set({ px: scale / dpr, hud: Math.max(1, Math.round(want * dpr)) / dpr });
    if (this.room) this.snapCamera();
  }

  setMode(mode: Mode) {
    const was = this.store.get().mode;
    if (was === mode) return;
    this.store.set({ mode });
    this.input.live = mode === 'play';
    this.input.clear();
    this.refreshMood();
  }

  private refreshMood() {
    const m = this.store.get().mode;
    if (m === 'title' || m === 'boot') this.audio.setMood('title');
    else if (m === 'won') this.audio.setMood('dawn');
    else if (m === 'dead') this.audio.setMood('calm');
    else if (this.boss()) this.audio.setMood('boss');
    else this.audio.setMood(this.locked ? 'fight' : 'calm');
  }

  togglePause() {
    const m = this.store.get().mode;
    if (m === 'play' && !this.p.dead) this.setMode('pause');
    else if (m === 'pause') this.setMode('play');
  }

  toggleMute() {
    this.save.muted = !this.save.muted;
    this.audio.setMuted(this.save.muted);
    this.store.set({ muted: this.save.muted });
    this.persist();
  }

  toggleShake() {
    this.save.shake = !this.save.shake;
    this.store.set({ shake: this.save.shake });
    this.persist();
  }

  toggleFog() {
    this.save.fog = !this.save.fog;
    this.store.set({ fog: this.save.fog });
    this.persist();
  }

  private persist() {
    try {
      localStorage.setItem(SAVE_KEY, JSON.stringify(this.save));
    } catch {
      /* private browsing: the run still works, it just is not remembered */
    }
  }

  /* ---------------------------------------------------------------- run */

  newRun(from = 0) {
    this.audio.unlock();
    this.rng = new RNG((Math.random() * 2 ** 32) >>> 0);
    const p = (this.p = makePlayer());
    this.relics = [];
    this.mods = baseMods();
    this.score = 0;
    this.loop = 0;
    this.darkT = 0;
    this.combo = this.comboT = this.kills = this.tolls = this.runT = 0;
    this.dawn = 0;
    this.endT = 0;
    this.slowT = 0;
    this.stopT = 0;
    this.told.clear();
    // The arsenal chosen in the armoury, and the vow that binds the night.
    p.melee = this.loadout.melee ?? 'flail';
    p.ranged = this.loadout.ranged ?? 'xbow';
    this.applyVow(this.loadout.vow, p);
    this.store.set({ end: null, boss: null, card: null, toast: null, relics: [], altar: null, hubNear: null });
    // Starting late: carry the relics an earlier hour would have given.
    for (let i = 0; i < from * 2; i++) {
      const r = this.rng.pick(this.available());
      this.gain(r.id, false);
    }
    this.goHour(from);
  }

  /* ---------------------------------------------------------------- hub */

  /** Back to the armoury: rest, choose weapons and a vow, then go in through the north gate. */
  toHub(from = 0) {
    this.audio.unlock();
    this.hubFrom = from;
    this.rng = new RNG((Math.random() * 2 ** 32) >>> 0);
    this.relics = [];
    this.mods = baseMods();
    this.score = 0;
    this.loop = 0;
    this.hour = from;
    this.darkT = 0;
    this.combo = this.comboT = this.kills = this.tolls = this.runT = 0;
    this.dawn = 0;
    this.endT = 0;
    this.slowT = 0;
    this.stopT = 0;
    this.wash.a = 0;
    this.swap = null;
    this.hubGateT = 0;
    this.hubArm.clear();
    this.told.clear();
    const p = (this.p = makePlayer());
    p.melee = this.loadout.melee ?? 'flail';
    p.ranged = this.loadout.ranged ?? 'xbow';
    this.applyVow(this.loadout.vow, p);
    const node: FloorNode = {
      id: 0, gx: 0, gy: 0, kind: 'hub', links: {}, seen: true, visited: true, cleared: true, step: 0, relic: false,
    };
    this.floor = { hour: from, nodes: [node] };
    this.store.set({ end: null, boss: null, card: null, toast: null, relics: [], altar: null, hour: from, loop: 0, tut: null });
    this.setMode('play');
    this.enter(0, null);
  }

  /** Applies the starting vow to the vessel's modifiers (and, when given, to its candles). */
  private applyVow(vow: string | null, p: Player | null = null) {
    const m = this.mods;
    m.meleeDmg = 1; m.rangedDmg = 1; m.rotFromKills = 1; m.rotFromDark = 1; m.lightRadius = 1;
    m.hurtTaken = 1; m.stepFast = 1; m.tollDmg = 1; m.vowRot = 1; m.fireRate = 1;
    if (vow === 'silence') {
      m.meleeDmg = 1.25;
      m.rotFromKills = 1.2;
      m.rotFromDark = 1.2;
    } else if (vow === 'candle') {
      m.lightRadius = 1.15;
      m.rotFromKills = 1.3;
      if (p) {
        p.maxHp += 1;
        p.hp += 1;
      }
    } else if (vow === 'flesh') {
      m.speed *= 1.15;
      m.stepFast = 1.2;
      m.hurtTaken = 1.25;
    } else if (vow === 'ash') {
      m.ashMax += 1;
      m.tollDmg = 1.2;
      m.vowRot = 1.3;
    }
  }

  /** Opens one of the armoury's altars (also called by the armoury bar). */
  openAltar(k: HubSpotKind) {
    if (this.room?.kind !== 'hub' || this.store.get().mode !== 'play') return;
    this.hubArm.set(k, false);
    this.audio.play('pick');
    this.store.set({ altar: k });
    this.setMode('altar');
  }

  closeAltar() {
    if (this.store.get().mode !== 'altar') return;
    this.store.set({ altar: null });
    this.setMode('play');
  }

  pickWeapon(slot: 'melee' | 'ranged', id: string) {
    if (slot === 'melee' && MELEE.includes(id as MeleeKind)) this.loadout = { ...this.loadout, melee: id as MeleeKind };
    else if (slot === 'ranged' && RANGED.includes(id as RangedKind)) this.loadout = { ...this.loadout, ranged: id as RangedKind };
    else return;
    this.save.loadout = this.loadout;
    this.persist();
    const p = this.p;
    p.melee = this.loadout.melee ?? 'flail';
    p.ranged = this.loadout.ranged ?? 'xbow';
    p.act = 'none';
    p.t = 0;
    p.charge = 0;
    p.trail = [];
    p.hits.clear();
    this.store.set({ loadout: this.loadout });
    this.audio.play('relic');
    this.closeAltar();
  }

  pickVow(id: string | null) {
    const vow = id && vowById(id) ? id : null;
    this.loadout = { ...this.loadout, vow };
    this.save.loadout = this.loadout;
    this.persist();
    this.mods = baseMods();
    const p = this.p;
    p.maxHp = 5;
    p.hp = 5;
    this.applyVow(vow, p);
    this.store.set({ loadout: this.loadout, maxHp: p.maxHp, hp: p.hp });
    this.audio.play(vow ? 'relic' : 'pick');
    if (vow) burst(this, p.x, p.y, 30, 26, 'gold', 120);
    this.closeAltar();
  }

  /** Step through the armoury gate into the night, if both hands are armed. */
  tryEnterNight(): boolean {
    if (this.room?.kind !== 'hub') return false;
    if (!this.loadout.melee || !this.loadout.ranged) {
      if (this.hubGateT <= 0) {
        this.hubGateT = 1.4;
        this.audio.play('tick');
        this.toast(T('hubNeedMore'), T('hubHint'), 'gold');
      }
      return false;
    }
    this.audio.play('gate');
    this.newRun(this.hubFrom);
    return true;
  }

  toTitle() {
    this.hubNear = null;
    this.store.set({ altar: null, hubNear: null });
    this.setMode('title');
    this.store.set({ boss: null, card: null, toast: null, end: null });
  }

  private goHour(hour: number) {
    this.hour = hour;
    this.floor = genFloor(this.rng, hour, this.loop);
    if (hour > this.save.unlocked) {
      this.save.unlocked = hour;
      this.persist();
    }
    this.store.set({ hour, loop: this.loop, unlocked: this.save.unlocked, tut: null, boss: null });
    this.enter(0, null);
    this.cardT = 3.4;
    this.setMode('hour');
    this.audio.play('clear');
  }

  /** Dismiss the hour card. */
  begin() {
    if (this.store.get().mode !== 'hour') return;
    if (this.hour === 0 && this.loop === 0) this.store.set({ tut: { move: false, melee: false, ranged: false, dash: false } });
    this.setMode('play');
  }

  private node() {
    return this.floor.nodes[this.room.id];
  }

  private enter(id: number, from: Dir | null) {
    const n = this.floor.nodes[id];
    n.room ??= buildRoom(n, this.floor, this.art, this.loop, this.rng);
    n.visited = n.seen = true;
    for (const to of Object.values(n.links)) this.floor.nodes[to].seen = true;
    const R = (this.room = n.room);
    this.gfx.stale = true;
    this.foes = [];
    this.shots = [];
    this.haz = [];
    this.parts = [];
    this.rings = [];
    this.texts = [];
    this.drops = [];
    const p = this.p;
    p.act = 'none';
    p.dashT = 0;
    p.trail = [];
    p.ghosts = [];
    p.ward = this.mods.ward && !n.cleared;
    if (from) {
      const d = R.doors.find((q) => q.dir === from)!;
      const [ix, iy] = { n: [0, 26], s: [0, -26], w: [26, 0], e: [-26, 0] }[from];
      p.x = d.x + ix;
      p.y = d.y + iy;
      p.face = Math.atan2(iy, ix);
    } else {
      p.x = R.w / 2 + 40;
      p.y = R.h - 60;
      p.face = -Math.PI / 2;
    }
    p.look = octant(p.face);
    p.rangedRaise = 0;
    p.rangedT = 99;
    p.rangedAim = p.face;
    p.rangedCd = 0;
    p.z = 0;
    p.cx = p.x;
    p.cy = p.y;
    if (id !== 0) this.store.set({ tut: null });
    this.hubNear = null;
    this.toastT = 0;
    this.store.set({ toast: null, hubNear: null, hubRoom: R.kind === 'hub' });
    this.clean = true;
    this.wave = 0;
    this.locked = false;
    this.waveT = 0.55;
    this.flowT = 0;
    if (!n.cleared) {
      this.locked = true;
      this.audio.play('gate');
      if (R.kind === 'boss') {
        this.foes.push(makeBoss(this, R.w / 2, 150));
        this.card(T('bishopName'), T('bishopCardSub'), true);
      }
    }
    if (R.kind === 'chapel' || R.kind === 'relic') R.altar!.armed = true;
    this.snapCamera();
    this.fade = 1;
    this.syncMap();
    this.refreshMood();
  }

  private syncMap() {
    this.store.set({
      map: this.floor.nodes.filter((n) => n.seen).map((n) => ({
        id: n.id, gx: n.gx, gy: n.gy, kind: n.kind, links: Object.keys(n.links) as Dir[],
        state: n.id === this.room.id ? 'here' : n.cleared && n.visited ? 'done' : n.visited ? 'open' : 'known',
      })),
    });
  }

  private available() {
    const pool = RELICS.filter((r) => !this.relics.includes(r.id));
    if (pool.length >= 3) return pool;
    return RELICS.filter((r) => this.relics.filter((x) => x === r.id).length < r.max);
  }

  private offerRelics() {
    const pool = this.available();
    this.rng.shuffle(pool);
    this.store.set({ offer: pool.slice(0, 3).map((r) => r.id) });
    this.audio.play('relic');
    this.setMode('relic');
  }

  chooseRelic(id: string | null) {
    if (this.store.get().mode !== 'relic') return;
    if (id) {
      this.gain(id, true);
      this.audio.play('relic');
      burst(this, this.p.x, this.p.y, 30, 26, 'gold', 120);
      this.toast(L(relicById(id).name), L(relicById(id).text), 'gold');
    } else {
      this.addRot(-25);
      this.heal(1);
      this.toast(T('leftInPeaceT'), T('leftInPeaceS'), 'gold');
    }
    this.score += 50 * this.stage();
    if (this.room.altar?.kind === 'relic') this.room.altar.used = true;
    this.drops = this.drops.filter((d) => d.k !== 'relic');
    this.node().relic = false;
    this.p.inv = 0.8;
    this.setMode('play');
  }

  private gain(id: string, cost: boolean) {
    this.relics = [...this.relics, id];
    const m = this.mods;
    switch (id) {
      case 'knuckles': m.slam *= 1.3; break;
      case 'rib': this.p.maxHp = Math.min(12, this.p.maxHp + 1); this.heal(2); break;
      case 'femur': m.speed *= 1.14; break;
      case 'spine': m.reach *= 1.22; break;
      case 'tooth': m.crit += 0.165; break;
      case 'skullcap': m.ashMax += 2; break;
      case 'socket': m.shards = true; break;
      case 'marrow': m.marrow = true; break;
      case 'collar': m.steps = 2; this.p.dashN = 2; break;
      case 'sacrum': m.martyr = true; break;
      case 'rosary': m.rosary = true; break;
      case 'shin': m.trail = true; break;
      case 'clapper': m.clapper = true; break;
      case 'scapula': m.ward = true; break;
    }
    if (cost) this.addRot(relicById(id).rot * this.mods.vowRot);
    this.store.set({ relics: this.relics });
  }

  chapel(act: 'confess' | 'kindle' | 'give' | null) {
    if (this.store.get().mode !== 'chapel') return;
    const p = this.p;
    if (act) {
      if (this.room.altar) this.room.altar.used = true;
      if (act === 'confess') {
        this.addRot(-60);
        this.toast(T('confessedT'), T('confessedS'), 'gold');
      } else if (act === 'kindle') {
        this.heal(2);
        this.toast(T('votiveT'), T('votiveS'), 'gold');
      } else {
        const lost = this.relics[0];
        const kept = this.relics.slice(1);
        this.relics = [];
        this.mods = baseMods();
        this.applyVow(this.loadout.vow);
        // Candles are rebuilt from scratch: five, plus the vow's own, plus every kept rib, plus the chapel's gift.
        p.maxHp = 5 + (this.loadout.vow === 'candle' ? 1 : 0);
        for (const id of kept) this.gain(id, false);
        p.maxHp = Math.min(12, p.maxHp + 1);
        p.hp = p.maxHp;
        this.store.set({ relics: this.relics });
        this.toast(T('boneT'), fmtT('boneS', { name: L(relicById(lost).name) }), 'gold');
      }
      this.audio.play('heal');
      this.audio.play('relic');
      ring(this, p.x, p.y, 10, 120, 0.8, '#fff2b8', 6);
      burst(this, p.x, p.y, 20, 30, 'gold', 130);
    }
    p.inv = 0.6;
    this.setMode('play');
  }

  /* ------------------------------------------------------------- helpers */

  depth() {
    return this.hour + this.loop * 5;
  }
  stage() {
    return this.depth() + 1;
  }
  /** Windups shorten as the night goes on. */
  haste() {
    return Math.max(0.62, 1 - this.depth() * 0.04);
  }
  power() {
    return this.p.rot >= ROT_PERIL ? 1.4 : this.p.rot >= ROT_TAINT ? 1.18 : 1;
  }
  boss() {
    return this.foes.find((f) => f.b) ?? null;
  }
  private cinema() {
    return (this.boss()?.b?.cine ?? 0) > 0;
  }

  shake(n: number, dir?: number) {
    if (!this.save.shake) return;
    this.shakeT = Math.min(16, Math.max(this.shakeT, n));
    if (dir !== undefined) {
      this.kick.x += Math.cos(dir) * n * 0.8;
      this.kick.y += Math.sin(dir) * n * 0.8;
    }
  }
  stop(t: number) {
    this.stopT = Math.max(this.stopT, t);
  }
  flashScreen(col: string, a: number) {
    this.wash = { col, a: this.save.shake ? a : a * 0.4 };
  }
  toast(title: string, sub: string, tone: 'gold' | 'rot' | 'red') {
    this.toastT = 3;
    this.store.set({ toast: { id: ++this.toastId, title, sub, tone } });
  }
  card(title: string | null, sub = '', portrait = false) {
    this.store.set({ card: title ? { title, sub, portrait } : null });
  }
  tutor(k: 'move' | 'melee' | 'ranged' | 'dash' | 'rite') {
    const t = this.store.get().tut;
    if (t && k !== 'rite' && !t[k]) this.store.set({ tut: { ...t, [k]: true } });
  }

  mouseAngle() {
    const m = this.input.mouse;
    if (!m || performance.now() > m.until) return null;
    const px = this.store.get().px;
    const [x, y] = unIso(m.x / px + this.cam.x, m.y / px + this.cam.y + 20 + this.p.z);
    return Math.atan2(y - this.p.y, x - this.p.x);
  }

  /** Nudge an attack toward the nearest foe inside a cone, so touch and keys can hit what they mean to. */
  assist(a: number, range: number, cone: number) {
    let best = a;
    let bs = 1e9;
    const loose = this.input.move().m < 0.2 && !this.mouseAngle();
    for (const f of this.foes) {
      if (f.spawn > 0 || f.z > 120) continue;
      const d = gdist(f.x - this.p.x, f.y - this.p.y) - f.r;
      if (d > range) continue;
      const q = Math.atan2(f.y - this.p.y, f.x - this.p.x);
      const off = Math.abs(angDelta(a, q));
      if (off > (loose ? Math.PI : cone)) continue;
      const s = d + off * 46;
      if (s < bs) {
        bs = s;
        best = q;
      }
    }
    return best;
  }

  moveBody(b: { x: number; y: number }, dx: number, dy: number, r: number, fly = false, player = false): boolean {
    const R = this.room;
    let nx = b.x + dx;
    let ny = b.y + dy;
    let hit = false;
    if (!fly) {
      const rr = r * 0.8;
      for (const s of R.solids) {
        const qx = clamp(nx, s.x, s.x + s.w);
        const qy = clamp(ny, s.y, s.y + s.h);
        const ex = nx - qx;
        const ey = ny - qy;
        const d = Math.hypot(ex, ey);
        if (d >= rr) continue;
        hit = true;
        if (d > 0.001) {
          nx = qx + (ex / d) * rr;
          ny = qy + (ey / d) * rr;
        } else {
          const l = nx - s.x;
          const q = s.x + s.w - nx;
          const t = ny - s.y;
          const u = s.y + s.h - ny;
          const m = Math.min(l, q, t, u);
          if (m === l) nx = s.x - rr;
          else if (m === q) nx = s.x + s.w + rr;
          else if (m === t) ny = s.y - rr;
          else ny = s.y + s.h + rr;
        }
      }
    }
    let x0 = r + 9;
    let x1 = R.w - r * 0.7;
    let y0 = r + 9;
    let y1 = R.h - r * 0.7;
    if (player && !this.locked) {
      for (const d of R.doors) {
        const across = d.dir === 'n' || d.dir === 's';
        const off = across ? nx - d.x : ny - d.y;
        // Arches are narrow, causeways wider; ease the vessel into line with either.
        const wide = d.dir === 'n' || d.dir === 'w' ? 15 : 22;
        const edge = d.dir === 'n' ? ny <= y0 + 1 && dy < 0 : d.dir === 'w' ? nx <= x0 + 1 && dx < 0 : d.dir === 's' ? ny >= y1 - 1 && dy > 0 : nx >= x1 - 1 && dx > 0;
        // Already inside the passage, not merely leaning on the wall next to it.
        const past = d.dir === 'n' ? b.y < r + 8 : d.dir === 'w' ? b.x < r + 8 : d.dir === 's' ? b.y > R.h - 4 : b.x > R.w - 4;
        if (past && Math.abs(across ? b.x - d.x : b.y - d.y) <= wide + 2) {
          if (across) nx = clamp(nx, d.x - wide, d.x + wide);
          else ny = clamp(ny, d.y - wide, d.y + wide);
        } else if (edge && Math.abs(off) < 40) {
          // Pushing at the wall beside an exit slides along to it instead of past it.
          if (across) nx = b.x + clamp(d.x - b.x, -Math.abs(dy), Math.abs(dy));
          else ny = b.y + clamp(d.y - b.y, -Math.abs(dx), Math.abs(dx));
        }
        if (Math.abs(across ? nx - d.x : ny - d.y) > wide + 1) continue;
        if (d.dir === 'n') y0 = -26;
        else if (d.dir === 'w') x0 = -26;
        else if (d.dir === 's') y1 = R.h + 52;
        else x1 = R.w + 52;
      }
    }
    const cx = clamp(nx, x0, x1);
    const cy = clamp(ny, y0, y1);
    if (cx !== nx || cy !== ny) hit = true;
    b.x = cx;
    b.y = cy;
    return hit;
  }

  los(x0: number, y0: number, x1: number, y1: number) {
    const n = Math.ceil(Math.hypot(x1 - x0, y1 - y0) / 11);
    for (let i = 1; i < n; i++) if (this.room.nav[cellAt(this.room, lerp(x0, x1, i / n), lerp(y0, y1, i / n))]) return false;
    return true;
  }

  /** Breadth-first distances from the vessel, rebuilt a few times a second. */
  private rebuildFlow() {
    const { nw, nh, nav } = this.room;
    if (this.flow.length !== nw * nh) this.flow = new Int16Array(nw * nh);
    this.flow.fill(-1);
    const s = cellAt(this.room, this.p.x, this.p.y);
    const q = [s];
    this.flow[s] = 0;
    for (let i = 0; i < q.length; i++) {
      const k = q[i];
      const x = k % nw;
      const v = this.flow[k] + 1;
      for (const [o, ok] of [[-1, x > 0], [1, x < nw - 1], [-nw, k >= nw], [nw, k < nw * (nh - 1)]] as [number, boolean][]) {
        const t = k + o;
        if (ok && this.flow[t] < 0 && !nav[t]) {
          this.flow[t] = v;
          q.push(t);
        }
      }
    }
  }

  flowDir(x: number, y: number): [number, number] | null {
    const { nw, nh } = this.room;
    const k = cellAt(this.room, x, y);
    const gx = k % nw;
    const gy = Math.floor(k / nw);
    let best = this.flow[k] < 0 ? 9999 : this.flow[k];
    let dir: [number, number] | null = null;
    for (let j = -1; j <= 1; j++)
      for (let i = -1; i <= 1; i++) {
        const a = gx + i;
        const b = gy + j;
        if (a < 0 || b < 0 || a >= nw || b >= nh) continue;
        const v = this.flow[b * nw + a];
        if (v >= 0 && v < best) {
          best = v;
          const tx = (a + 0.5) * NAV - x;
          const ty = (b + 0.5) * NAV - y;
          const l = Math.hypot(tx, ty) || 1;
          dir = [tx / l, ty / l];
        }
      }
    return dir;
  }

  private freeSpot(minD: number, maxD = 9999): [number, number] {
    const R = this.room;
    let best: [number, number] = [R.w / 2, R.h / 2];
    for (let i = 0; i < 60; i++) {
      const x = rand(36, R.w - 30);
      const y = rand(36, R.h - 30);
      if (R.nav[cellAt(R, x, y)]) continue;
      best = [x, y];
      const d = gdist(x - this.p.x, y - this.p.y);
      if (d >= minD && d <= maxD) break;
    }
    return best;
  }

  spawnNear(kind: EnemyKind, x: number, y: number) {
    const R = this.room;
    for (let i = 0; i < 20; i++) {
      const a = rand(0, TAU);
      const r = rand(54, 130);
      const sx = clamp(x + Math.cos(a) * r, 30, R.w - 26);
      const sy = clamp(y + Math.sin(a) * r, 30, R.h - 26);
      if (R.nav[cellAt(R, sx, sy)] || gdist(sx - this.p.x, sy - this.p.y) < 64) continue;
      this.foes.push(makeFoe(this, kind, sx, sy));
      this.audio.play('rise');
      return;
    }
  }

  /* -------------------------------------------------------------- combat */

  strike(f: Foe, base: number, src: Source, ang: number, kb: number, ash = 1) {
    if (f.dead || f.spawn > 0 || (f.b && f.b.cine > 0) || f.z > 120) return;
    let dmg = base * this.power();
    const crit = (src === 'censer' || src === 'hammer') && Math.random() < this.mods.crit;
    if (crit) dmg *= 2;
    if (f.b && f.b.kneel > 0) dmg *= 1.3;
    // The coffin lid eats censer blows from the front unless its bearer is off balance.
    const open = f.st === 'rest' || f.st === 'stuck' || f.stun > 0;
    const guard = f.kind === 'sexton' && src === 'censer' && !open && (Math.cos(ang) - Math.sin(ang)) * Math.SQRT1_2 * (f.flip ? 1 : -1) < 0.2;
    if (guard) dmg *= 0.25;
    f.hp -= dmg;
    f.flash = 0.08;
    f.hurtT = 1.5;
    const mass = f.b ? 0 : f.kind === 'sexton' ? 0.25 : f.warden ? 0.35 : 1;
    f.kx = clamp(f.kx + Math.cos(ang) * kb * mass, -420, 420);
    f.ky = clamp(f.ky + Math.sin(ang) * kb * mass, -420, 420);
    say(this, f.x, f.y, f.z + foeHeight(f) * (f.b ? 0.75 : 0.8), String(Math.max(1, Math.round(dmg))), crit ? '#ffc04a' : guard ? '#94806c' : src === 'rite' ? '#c8e07c' : '#f0e4c0', crit);
    const meat = f.kind === 'penitent' || f.kind === 'sexton' || f.kind === 'chandler';
    const n = src === 'fire' ? 1 : src === 'hammer' ? 10 : 4;
    burst(this, f.x, f.y, f.z + 24, n, guard ? 'wood' : f.kind === 'snuffer' ? 'dark' : meat ? 'blood' : 'bone', 110);
    if (src === 'censer' || src === 'rite') {
      f.ash = Math.min(this.mods.ashMax, f.ash + ash);
      f.ashT = 7;
      if (src === 'censer') {
        this.audio.play('hit');
        this.stop(0.018);
      }
      if (f.ash >= this.mods.ashMax && !this.told.has('ash')) {
        this.told.add('ash');
        this.toast(T('markedT'), T('markedS'), 'gold');
      }
    } else if (src === 'hammer') {
      this.audio.play('crack');
      if (!f.b) f.stun = f.warden ? 0.18 : 0.42;
      if (f.ash > 0) this.toll(f);
    }
    if (f.b && f.b.kneel <= 0 && !f.dead) {
      f.b.posture += dmg * (src === 'hammer' ? 1 : 0.35);
      if (f.b.posture > 330 + f.b.phase * 60) this.kneel(f);
    }
    if (f.hp <= 0 && !f.dead) this.kill(f, src);
  }

  private kneel(f: Foe) {
    const b = f.b!;
    b.posture = 0;
    b.kneel = 2.8;
    b.pat = '';
    this.haz = this.haz.filter((h) => h.owner !== f);
    this.audio.play('toll', 5);
    this.shake(9);
    this.stop(0.1);
    ring(this, f.x, f.y, 20, 150, 0.5, '#fff2b8', 7);
    say(this, f.x, f.y, 160, T('heKneels'), '#ffc04a', true, 1.6);
  }

  /** Thrown into stone: walls and pillars hit back. */
  smash(f: Foe) {
    const dmg = 16 * this.power();
    f.hp -= dmg;
    f.flash = 0.1;
    f.hurtT = 1.5;
    f.stun = Math.max(f.stun, f.warden ? 0.25 : 0.6);
    this.audio.play('slam', 0.6);
    this.shake(5);
    this.stop(0.03);
    burst(this, f.x, f.y, 16, 12, 'dust', 120);
    burst(this, f.x, f.y, 26, 6, 'bone', 120);
    ring(this, f.x, f.y, 8, 40, 0.25, '#c8b288', 4);
    say(this, f.x, f.y, foeHeight(f) + 4, String(Math.round(dmg)), '#f0e4c0');
    if (f.hp <= 0) this.kill(f, 'hammer');
  }

  /** Ring every mark of ash on a foe at once. */
  toll(f: Foe) {
    const n = f.ash;
    if (!n || f.dead) return;
    f.ash = 0;
    this.tolls++;
    this.audio.play('toll', n);
    const R = 48 + n * 11;
    ring(this, f.x, f.y, 12, R, 0.42, '#ffc04a', 3 + n);
    ring(this, f.x, f.y, 6, R * 0.7, 0.5, '#fff2b8', 2);
    burst(this, f.x, f.y, 24, 8 + n * 5, 'gold', 150);
    const dmg = (8 + n * 12) * this.power() * this.mods.tollDmg;
    f.hp -= dmg;
    say(this, f.x, f.y, f.z + foeHeight(f) + 6, String(Math.round(dmg)), '#ffc04a', true);
    if (f.b) f.b.posture += dmg * 1.2;
    for (const o of [...this.foes]) {
      if (o === f || o.dead || gdist(o.x - f.x, o.y - f.y) > R + o.r) continue;
      this.strike(o, (5 + n * 6) * this.mods.tollDmg, 'toll', Math.atan2(o.y - f.y, o.x - f.x), 170);
    }
    this.addRot(-n * 0.8);
    if (f.hp <= 0) this.kill(f, 'toll');
  }

  kill(f: Foe, src: Source) {
    if (f.dead) return;
    if (f.b) {
      if (f.b.cine <= 0) bossBroken(this, f);
      return;
    }
    f.dead = true;
    this.foes = this.foes.filter((o) => o !== f);
    this.kills++;
    this.combo++;
    this.comboT = 5;
    const pts = Math.round(ENEMIES[f.kind].score * (f.warden ? 6 : f.elite ? 2 : 1) * this.mult() * (src === 'toll' ? 1.25 : 1));
    this.score += pts;
    say(this, f.x, f.y, 20, `+${pts}`, '#dca645');
    // Whatever dies unabsolved leaves some of itself on you. A toll lets it go clean.
    if (src !== 'toll') this.addRot((f.warden ? 6 : f.elite ? 3 : 1.7) * this.mods.rotFromKills);
    const h = foeHeight(f);
    const meat = f.kind === 'penitent' || f.kind === 'sexton' || f.kind === 'chandler';
    burst(this, f.x, f.y, h * 0.4, f.warden ? 60 : 22, f.kind === 'snuffer' ? 'dark' : 'bone', f.warden ? 240 : 160);
    if (meat) {
      burst(this, f.x, f.y, h * 0.5, 14, 'blood', 130);
      settle(this, f.x, f.y, f.r * 1.5, '#3a1013');
    }
    if (f.kind === 'chandler') burst(this, f.x, f.y, h, 14, 'spark', 110);
    puff(this, f.x, f.y, h * 0.4, 0, 6, 12);
    this.audio.play('crack');
    if (src === 'toll' && this.mods.shards) {
      for (let i = 0; i < 9; i++) shoot(this, f.x, f.y, (i / 9) * TAU + f.seed, 210, 'bone', { friendly: true, dmg: 13, life: 0.7 });
    }
    if (this.mods.rosary && this.kills % 15 === 0) this.heal(1);
    if (f.kind === 'snuffer') {
      // The stolen light goes back to the nearest cold stand.
      const cold = this.room.candles.filter((c) => !c.lit).sort((a, b) => gdist(a.x - f.x, a.y - f.y) - gdist(b.x - f.x, b.y - f.y))[0];
      if (cold) cold.delay = 0.3;
    }
    if (Math.random() < (f.warden ? 1 : f.elite ? 0.4 : 0.06)) this.drops.push({ k: 'candle', x: f.x, y: f.y, t: 0, armed: true });
    if (!this.foes.length && this.wave >= this.room.waves.length) {
      this.slowT = 0.5;
      this.stop(0.08);
    }
  }

  mult() {
    return Math.min(5, 1 + Math.floor(this.combo / 5));
  }

  /** Returns true when the blow lands (and should be spent). */
  hurt(dmg: number, x: number, y: number): boolean {
    const { p } = this;
    if (p.dead || p.inv > 0 || p.dashT > 0 || this.cinema()) return false;
    if (p.ward) {
      p.ward = false;
      p.inv = 0.9;
      this.audio.play('urn');
      ring(this, p.x, p.y, 8, 50, 0.35, '#f0e4c0', 4);
      burst(this, p.x, p.y, 24, 14, 'bone', 130);
      say(this, p.x, p.y, 66, T('warded'), '#f0e4c0');
      return true;
    }
    if (p.rot >= ROT_PERIL) dmg *= 2;
    dmg *= this.mods.hurtTaken;
    p.hp -= dmg;
    p.inv = 1.1;
    p.flash = 0.12;
    p.act = 'none';
    this.combo = 0;
    this.clean = false;
    this.stop(0.09);
    this.shake(11);
    this.flashScreen('#b3261f', 0.34);
    this.audio.play('hurt');
    burst(this, p.x, p.y, 26, 12, 'bone', 130);
    burst(this, p.x, p.y, 26, 8, 'spark', 110);
    settle(this, p.x, p.y, 8, '#4a0f17');
    if (navigator.vibrate) navigator.vibrate(45);
    const a = Math.atan2(p.y - y, p.x - x);
    this.moveBody(p, Math.cos(a) * 16, Math.sin(a) * 16, p.r, false, true);
    if (p.hp <= 0) {
      this.die();
      return true;
    }
    this.addRot(7);
    if (this.mods.martyr) this.nova(122, 42, '#f0e4c0');
    return true;
  }

  private nova(R: number, dmg: number, col: string) {
    const { p } = this;
    ring(this, p.x, p.y, 12, R, 0.45, col, 7);
    for (const f of [...this.foes]) if (gdist(f.x - p.x, f.y - p.y) < R + f.r) this.strike(f, dmg, 'fire', Math.atan2(f.y - p.y, f.x - p.x), 300);
  }

  heal(n: number) {
    const { p } = this;
    const was = p.hp;
    p.hp = Math.min(p.maxHp, p.hp + n);
    if (p.hp > was && this.room) {
      this.audio.play('heal');
      burst(this, p.x, p.y, 20, 12, 'gold', 70);
    }
  }

  addRot(v: number) {
    const { p } = this;
    if (p.dead) return;
    const was = p.rot;
    p.rot = clamp(p.rot + v, 0, 100);
    if (was < RITE_COST && p.rot >= RITE_COST && !this.told.has('rite')) {
      this.told.add('rite');
      this.toast(T('riteReadyT'), this.store.get().touch ? T('riteReadyTouch') : T('riteReadyS'), 'rot');
    }
    if (was < ROT_PERIL && p.rot >= ROT_PERIL) {
      this.audio.play('claim');
      this.toast(T('rottingT'), T('rottingS'), 'rot');
    }
    if (p.rot >= 100) this.claim();
  }

  /** At full corruption the rot takes a candle for good. */
  private claim() {
    const { p } = this;
    p.maxHp--;
    p.hp = Math.min(p.hp, p.maxHp);
    p.rot = 50;
    p.inv = Math.max(p.inv, 1.2);
    this.audio.play('claim');
    this.shake(12);
    this.flashScreen('#7da057', 0.5);
    this.nova(150, 45, '#c8e07c');
    burst(this, p.x, p.y, 20, 40, 'rot', 200);
    if (p.maxHp <= 0) this.die();
    else this.toast(T('rotCandleT'), T('rotCandleS'), 'red');
  }

  private die() {
    const { p } = this;
    p.hp = 0;
    p.dead = true;
    p.deadT = 0;
    this.endT = 2.4;
    this.slowT = 1.2;
    this.stop(0.25);
    this.shake(15);
    this.audio.play('death');
    this.audio.setMood('off');
    burst(this, p.x, p.y, 24, 50, 'bone', 190);
    burst(this, p.x, p.y, 28, 26, 'spark', 150);
    this.haz = [];
  }

  /* --------------------------------------------------------------- room */

  lightCandle(c: Candle, byHand: boolean) {
    if (c.lit) return;
    c.lit = true;
    c.delay = 0;
    this.audio.play('light');
    burst(this, c.x, c.y, 60, 9, 'spark', 60);
    if (byHand) {
      const pts = 5 * this.stage();
      this.score += pts;
      say(this, c.x, c.y, 72, `+${pts}`, '#dca645');
      this.addRot(-3);
    }
  }

  snuffCandle(c: Candle) {
    if (!c.lit) return;
    c.lit = false;
    this.audio.play('snuff');
    puff(this, c.x, c.y, 62, 0, 5, 6);
  }

  breakProp(q: Prop) {
    if (q.dead) return;
    q.hp -= q.k === 'heap' ? 2 : 1;
    q.shake = 0.2;
    if (q.hp > 0) return;
    removeProp(this.room, q);
    this.audio.play(q.k === 'urn' ? 'urn' : 'crack');
    burst(this, q.x, q.y, 10, q.k === 'heap' ? 30 : 14, q.k === 'heap' ? 'bone' : 'dust', 130);
    puff(this, q.x, q.y, 6, 0, 4, 10);
    this.score += (q.k === 'heap' ? 8 : 4) * this.stage();
    if (Math.random() < (q.k === 'heap' ? 0.1 : 0.07)) this.drops.push({ k: 'candle', x: q.x, y: q.y, t: 0, armed: true });
  }

  private cleared() {
    const n = this.node();
    const R = this.room;
    n.cleared = true;
    this.locked = false;
    this.shots = [];
    this.haz = this.haz.filter((h) => h.k === 'rot' || h.friendly);
    const base = (R.kind === 'warden' ? 250 : 60) * this.stage();
    const bonus = this.clean ? base : 0;
    this.score += base + bonus;
    this.audio.play('clear');
    this.audio.play('open');
    R.candles.forEach((c, i) => !c.lit && (c.delay = 0.15 + i * 0.12));
    this.addRot(-3);
    this.toast(bonus ? T('notWoundT') : T('laidT'), `+${base + bonus}`, 'gold');
    if (n.relic || R.kind === 'warden') {
      const [x, y] = R.kind === 'warden' ? [R.w / 2 + 84, R.h / 2 + 60] : [R.w / 2, R.h / 2];
      const at = R.nav[cellAt(R, x, y)] ? this.freeSpot(40, 200) : ([x, y] as [number, number]);
      this.drops.push({ k: 'relic', x: at[0], y: at[1], t: 0, armed: true });
    }
    if (R.kind === 'warden') {
      R.exit = { x: R.w / 2, y: R.h / 2, open: 0 };
      this.audio.play('stone');
      this.shake(8);
    }
    this.syncMap();
    this.refreshMood();
  }

  bossSlain(e: Foe) {
    e.dead = true;
    this.foes = [];
    this.shots = [];
    this.haz = [];
    this.kills++;
    this.score += 2500 * (this.loop + 1) + this.p.hp * 200;
    this.node().cleared = true;
    this.locked = false;
    this.store.set({ boss: null });
    this.room.candles.forEach((c, i) => (c.delay = 0.3 + i * 0.16));
    this.dawn = 0.001;
    this.endT = 5.2;
    this.audio.setMood('dawn');
    this.syncMap();
  }

  private finish(won: boolean) {
    const hourName = L(HOURS[this.hour].name);
    const label = this.loop ? `${fmtT('nightLabel', { n: NUMERALS[this.loop] ?? this.loop + 1 })}, ${hourName}` : hourName;
    const row: ScoreRow = { score: this.score, hour: label, kills: this.kills, won, at: Date.now() };
    const best = this.score > 0 && this.score >= Math.max(0, ...this.save.scores.map((s) => s.score));
    this.save.scores = [...this.save.scores, row].sort((a, b) => b.score - a.score).slice(0, 8);
    this.persist();
    this.store.set({
      scores: this.save.scores,
      end: { score: this.score, best, hour: label, kills: this.kills, tolls: this.tolls, relics: this.relics, time: this.runT },
    });
    this.setMode(won ? 'won' : 'dead');
  }

  /** After Lauds: the same night again, worse, with everything you carry. */
  descend() {
    if (this.store.get().mode !== 'won') return;
    // The finished run was recorded; replace it when this one ends rather than listing both.
    this.save.scores = this.save.scores.filter((s) => s.score !== this.store.get().end?.score);
    this.loop++;
    this.dawn = 0;
    this.heal(3);
    this.p.rot = Math.min(this.p.rot, 30);
    this.store.set({ end: null });
    this.goHour(0);
  }

  /* -------------------------------------------------------------- update */

  private frame = (ts: number) => {
    this.raf = requestAnimationFrame(this.frame);
    let dt = (ts - this.last) / 1000;
    this.last = ts;
    if (dt > 0.3 || dt <= 0) dt = 1 / 60;
    dt = Math.min(dt, 1 / 24);
    const mode = this.store.get().mode;
    if (mode === 'boot' || mode === 'title' || !this.room) return;
    this.time += dt;
    if (mode === 'hour') {
      this.cardT -= dt;
      if (this.cardT <= 0) this.begin();
    }
    if (mode === 'play') this.step(dt);
    this.render();
    // Light on every other pixel when the machine cannot hold thirty frames a second.
    if (mode === 'play' && !this.near) {
      this.lag = lerp(this.lag, dt > (this.gfx.step === 1 ? 0.036 : 0.044) ? 1 : 0, 0.02);
      if (this.lag > 0.6) {
        this.lag = 0;
        if (this.gfx.step === 1) this.gfx.step = 2;
        else if (this.view) {
          this.near = 1;
          this.resize(...this.view);
        }
      }
    }
  };

  /** One tick of the world. Public so it can be driven without a display. */
  step(dt: number) {
    if (this.toastT > 0 && (this.toastT -= dt) <= 0) this.store.set({ toast: null });
    this.wash.a = Math.max(0, this.wash.a - dt * 1.5);
    this.shakeT = Math.max(0, this.shakeT - dt * 32);
    this.kick.x *= Math.exp(-dt * 16);
    this.kick.y *= Math.exp(-dt * 16);
    if (this.swap) {
      this.fade = Math.min(1, this.fade + dt * 7);
      if (this.fade >= 1) {
        const f = this.swap;
        this.swap = null;
        f();
      }
    } else this.fade = Math.max(0, this.fade - dt * 4.5);

    if (this.stopT > 0) {
      this.stopT -= dt;
      this.sync();
      return;
    }
    if (this.slowT > 0) {
      this.slowT -= dt;
      dt *= 0.32;
    }
    this.runT += dt;
    if (this.comboT > 0 && (this.comboT -= dt) <= 0) this.combo = 0;
    if ((this.flowT -= dt) <= 0) {
      this.flowT = 0.22;
      this.rebuildFlow();
    }

    if (!this.swap && !this.cinema()) updatePlayer(this, dt);
    for (const f of [...this.foes]) {
      if (f.dead) continue;
      if (f.b) updateBoss(this, f, dt);
      else updateFoe(this, f, dt);
    }
    updateHazards(this, dt);
    updateShots(this, dt);
    updateFx(this, dt);
    this.updateRoom(dt);
    this.updateCamera(dt);

    if (this.endT > 0 && (this.endT -= dt) <= 0) this.finish(!this.p.dead);
    this.sync();
  }

  private updateRoom(dt: number) {
    const R = this.room;
    const { p } = this;
    for (const d of R.doors) d.shut = clamp(d.shut + (this.locked ? 5 : -3) * dt, 0, 1);
    for (const c of R.candles) {
      if (c.delay > 0 && (c.delay -= dt) <= 0) this.lightCandle(c, false);
      c.glow = clamp(c.glow + (c.lit ? 4 : -5) * dt, 0, 1);
    }
    for (const q of R.props) q.shake = Math.max(0, q.shake - dt);
    if (this.dawn > 0) this.dawn = Math.min(1, this.dawn + dt * 0.3);

    if (R.kind === 'hub' && R.hub) {
      this.updateHub(dt);
      if (this.store.get().mode !== 'play') return;
    }

    if (this.locked && R.kind !== 'boss' && !this.foes.length && !p.dead) {
      this.waveT -= dt;
      if (this.waveT <= 0) {
        if (this.wave < R.waves.length) {
          for (const s of R.waves[this.wave]) {
            const [x, y] = this.freeSpot(150, 380);
            this.foes.push(makeFoe(this, s.kind, x, y, { elite: s.elite, warden: s.warden, name: s.warden ? L(HOURS[this.hour].warden!.name) : '', delay: 0.8 + Math.random() * 0.5 }));
          }
          this.audio.play('rise');
          this.wave++;
          this.waveT = 0.45;
        } else this.cleared();
      }
    }

    // Candlelight starves the rot; darkness feeds it.
    this.lit = this.litAt(p.x, p.y) > 0.13;
    if (!p.dead && p.hp === 1 && (this.heartT -= dt) <= 0) {
      this.heartT = 1.05;
      this.audio.play('heart');
    }
    if (!p.dead && !this.cinema()) {
      if (this.locked && !this.lit && !this.told.has('dark') && (this.darkT += dt) > 2.2) {
        this.told.add('dark');
        this.toast(T('darkT'), T('darkS'), 'rot');
      }
      if (this.locked) {
        if (this.lit) this.addRot(-0.7 * dt);
        else this.addRot(2.8 * (1 + this.depth() * 0.06) * (this.mods.marrow ? 0.5 : 1) * this.mods.rotFromDark * dt);
      }
      const inPool = R.pools.some((q) => gdist(p.x - q.x, p.y - q.y) < q.r) || this.haz.some((h) => h.k === 'rot' && gdist(p.x - h.x, p.y - h.y) < h.r);
      if (inPool && p.dashT <= 0) {
        this.addRot(9 * dt);
        if (Math.random() < dt * 12) burst(this, p.x, p.y, 2, 1, 'rot', 40);
      }
      if (p.rot >= ROT_PERIL && (this.whisperT -= dt) <= 0) {
        this.whisperT = rand(2.4, 5);
        say(this, p.x + rand(-90, 90), p.y + rand(-90, 90), rand(10, 60), T(pick(WHISPERS)), '#7da057', false, 1.6);
      }
    }

    for (const d of this.drops) {
      d.t += dt;
      const near = gdist(p.x - d.x, p.y - d.y);
      if (d.k === 'relic') {
        if (near < 22 && d.t > 0.6 && !p.dead && !this.swap) {
          this.offerRelics();
          return;
        }
      } else if (near < 20 && d.t > 0.3 && !p.dead) {
        if (p.hp < p.maxHp) this.heal(1);
        else {
          this.score += 25 * this.stage();
          say(this, p.x, p.y, 60, `+${25 * this.stage()}`, '#dca645');
          this.audio.play('light');
        }
        d.armed = false;
      }
    }
    this.drops = this.drops.filter((d) => d.armed);

    if (R.altar && !R.altar.used && !p.dead) {
      const near = gdist(p.x - R.altar.x, p.y - R.altar.y);
      if (near > 98) R.altar.armed = true;
      else if (near < 74 && R.altar.armed) {
        R.altar.armed = false;
        if (R.altar.kind === 'relic') this.offerRelics();
        else {
          this.audio.play('pick');
          this.setMode('chapel');
        }
        return;
      }
    }

    if (R.exit) {
      if (R.exit.open < 1) {
        const was = Math.floor(R.exit.open * 9);
        R.exit.open = Math.min(1, R.exit.open + dt * 0.9);
        if (Math.floor(R.exit.open * 9) !== was) openPit(R.art, R.exit.x, R.exit.y, Math.max(0.15, R.exit.open));
      }
      if (R.exit.open >= 1 && !this.swap && !p.dead && Math.abs(p.x - R.exit.x) < 26 && Math.abs(p.y - R.exit.y) < 20) {
        this.score += Math.max(0, Math.round((300 - this.runT * 0.2) * this.stage()));
        this.swap = () => this.goHour(this.hour + 1);
        this.audio.play('stone');
        return;
      }
    }

    if (!this.locked && !this.swap && !p.dead && R.kind !== 'hub') {
      for (const d of R.doors) {
        const out = d.dir === 'n' ? p.y < -10 : d.dir === 's' ? p.y > R.h + 30 : d.dir === 'w' ? p.x < -10 : p.x > R.w + 30;
        if (out) {
          this.swap = () => this.enter(d.to, OPPOSITE[d.dir]);
          break;
        }
      }
    }
  }

  /** The armoury: three altars that open as the vessel steps up to them, and the gate north. */
  private updateHub(dt: number) {
    const H = this.room.hub;
    if (!H) return;
    const { p } = this;
    this.hubGateT = Math.max(0, this.hubGateT - dt);
    let near: HubSpot | null = null;
    if (!this.swap && !p.dead) {
      for (const s of H.spots) {
        const d = gdist(p.x - s.x, p.y - s.y);
        if (d > 94) this.hubArm.set(s.k, true);
        else if (d < 58 && this.hubArm.get(s.k) !== false) {
          this.hubArm.set(s.k, false);
          this.setHubNear(s.k);
          this.openAltar(s.k);
          return;
        }
        if (d < 106) near = s.k;
      }
    }
    if (Math.abs(p.x - H.exit.x) < 30 && p.y < 25) {
      near = 'exit';
      const armed = !!(this.loadout.melee && this.loadout.ranged);
      if (!armed) p.y = Math.max(p.y, 24);
      if (!p.dead && !this.swap && this.hubGateT <= 0 && this.tryEnterNight()) return;
    }
    this.setHubNear(near);
  }

  private setHubNear(near: HubSpot | null) {
    if (near === this.hubNear) return;
    this.hubNear = near;
    this.store.set({ hubNear: near });
  }

  /** Candlelight at a point of the floor, shadows included. */
  litAt(x: number, y: number) {
    let v = 0;
    for (const c of this.room.candles) {
      if (!c.lit) continue;
      const dx = x - c.x;
      const dy = y - c.y;
      const rad = GLOW * this.mods.lightRadius;
      const t = 1 - (dx * dx + dy * dy) / (rad * rad);
      if (t <= 0 || (dx * dx + dy * dy > 64 && blocked(c.stat, dx, dy))) continue;
      v += t * t;
    }
    return v;
  }

  /* -------------------------------------------------------------- camera */

  private camTarget(): [number, number] {
    const { p, room: R, W, H } = this;
    const b = this.boss();
    const px = isoX(p.x, p.y);
    const py = isoY(p.x, p.y, p.z);
    let tx = px + isoX(Math.cos(p.face), Math.sin(p.face)) * 22;
    let ty = py - 26 + isoY(Math.cos(p.face), Math.sin(p.face)) * 26;
    // Lean toward the middle of the hall, so the void takes up less of the picture.
    tx += clamp((isoX(R.w / 2, R.h / 2) - px) * 0.24, -W * 0.13, W * 0.13);
    ty += clamp((isoY(R.w / 2, R.h / 2) - 24 - py) * 0.24, -H * 0.12, H * 0.12);
    if (b) {
      const bx = isoX(b.x, b.y);
      const by = isoY(b.x, b.y);
      if (this.cinema()) {
        tx = bx;
        ty = by - 70;
      } else {
        // Hold both fighters in frame, but never lose the vessel to do it.
        tx = clamp(lerp(px, bx, 0.5), px - W / 2 + 90, px + W / 2 - 90);
        ty = clamp(lerp(py - 20, by - 80, 0.56), py + 52 - H / 2, py - 84 + H / 2);
      }
    }
    // Morning belongs to the window, not to the vessel.
    if (this.dawn > 0 && R.window) {
      tx = lerp(px, isoX(R.window.x, 0) - 40, 0.8);
      ty = isoY(R.window.x, 0) + 10;
    }
    const fit = (v: number, a: number, z: number, view: number) => (z - a <= view ? (a + z - view) / 2 : clamp(v - view / 2, a, z - view));
    return [fit(tx, -R.lv - 54, R.lu + 54, W), fit(ty, -R.wall - 14, (R.lu + R.lv) / 2 + 66, H)];
  }

  private snapCamera() {
    [this.cam.x, this.cam.y] = this.camTarget();
  }

  private updateCamera(dt: number) {
    const [x, y] = this.camTarget();
    const k = 1 - Math.exp(-dt * (this.dawn > 0 ? 1.3 : this.cinema() ? 3 : 7));
    this.cam.x = lerp(this.cam.x, x, k);
    this.cam.y = lerp(this.cam.y, y, k);
  }

  private sync() {
    const { p } = this;
    const b = this.boss();
    const w = this.foes.find((f) => f.warden && f.spawn <= 0);
    const bar = b && b.b!.cineKind !== 'intro' && b.b!.cineKind !== 'end' ? b : w;
    const frac = bar ? Math.max(0, Math.round((bar.hp / bar.max) * 200) / 200) : 0;
    const old = this.store.get().boss;
    const name = bar ? (bar.b ? (bar.b.phase === 1 ? T('bishopName') : T('bishopBare')) : bar.name) : '';
    this.store.set({
      hp: Math.max(0, p.hp), maxHp: p.maxHp, rot: Math.round(p.rot), lit: this.locked ? this.lit : null, score: this.score, mult: this.mult(),
      chain: this.combo, nudge: this.nudge,
      boss: !bar ? null : old && old.frac === frac && old.name === name ? old : { name, frac, phase: bar.b?.phase ?? 0 },
    });
  }

  private render() {
    const sh = this.shakeT * 0.5;
    const x = this.cam.x + this.kick.x + rand(-sh, sh);
    const y = this.cam.y + this.kick.y + rand(-sh, sh);
    const [ix, iy] = [Math.floor(x), Math.floor(y)];
    // The picture is drawn on whole pixels, then slid by the remainder, so scrolling stays smooth.
    const dpr = window.devicePixelRatio || 1;
    const slide = (v: number) => -Math.round(v * this.store.get().px * dpr) / dpr;
    this.canvas.style.transform = `translate(${slide(x - ix)}px, ${slide(y - iy)}px)`;
    drawScene(this, ix, iy);
  }
}
