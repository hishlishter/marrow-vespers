export const TAU = Math.PI * 2;

export const clamp = (v: number, a: number, b: number) => (v < a ? a : v > b ? b : v);
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
export const gdist = (dx: number, dy: number) => Math.hypot(dx, dy);
export const rand = (a: number, b: number) => a + Math.random() * (b - a);
export const pick = <T,>(a: readonly T[]): T => a[(Math.random() * a.length) | 0];
export const easeOut = (t: number) => 1 - (1 - t) ** 3;
export const easeInOut = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2);

export const angDelta = (from: number, to: number) => {
  let d = (to - from) % TAU;
  if (d > Math.PI) d -= TAU;
  if (d < -Math.PI) d += TAU;
  return d;
};

export function segDist(px: number, py: number, ax: number, ay: number, bx: number, by: number) {
  const dx = bx - ax;
  const dy = by - ay;
  const l2 = dx * dx + dy * dy || 1;
  const t = clamp(((px - ax) * dx + (py - ay) * dy) / l2, 0, 1);
  return Math.hypot(px - ax - dx * t, py - ay - dy * t);
}

/* ------------------------------------------------------------- projection
 *
 * The world is a flat floor: x runs east, y runs south, z is height. The camera
 * hangs in the south-east and looks north-west, so on screen north goes up and
 * to the right, west goes up and to the left, and the two walls you can see are
 * the northern and the western one. Strict 2:1 keeps every edge pixel-clean.
 */
const C = Math.SQRT1_2;
/** World units covered by one screen column when walking along a world axis. */
export const AX = Math.SQRT2;

export const isoX = (x: number, y: number) => (x - y) * C;
export const isoY = (x: number, y: number, z = 0) => (x + y) * C * 0.5 - z;
export const unIso = (sx: number, sy: number): [number, number] => [(sy + sx * 0.5) * AX, (sy - sx * 0.5) * AX];

/** Screen direction to floor direction. */
export const toFloor = (mx: number, my: number): [number, number] => [(mx + my) * C, (my - mx) * C];
/** The angle at which a floor direction appears on screen. */
export const seen = (a: number) => Math.atan2((Math.cos(a) + Math.sin(a)) * 0.5, Math.cos(a) - Math.sin(a));
/** Which way a body faces the camera: 0 right, 2 toward us, 4 left, 6 away. */
export const octant = (a: number) => ((Math.round(a / (Math.PI / 4) + 1) % 8) + 8) % 8;

/** Seeded generator (mulberry32) so a floor can be rebuilt from its seed. */
export class RNG {
  private s: number;
  constructor(seed: number) {
    this.s = seed >>> 0 || 1;
  }
  next() {
    this.s = (this.s + 0x6d2b79f5) >>> 0;
    let t = this.s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  range(a: number, b: number) {
    return a + this.next() * (b - a);
  }
  int(a: number, b: number) {
    return Math.floor(this.range(a, b + 1));
  }
  chance(p: number) {
    return this.next() < p;
  }
  pick<T>(a: readonly T[]): T {
    return a[Math.floor(this.next() * a.length)];
  }
  shuffle<T>(a: T[]): T[] {
    for (let i = a.length - 1; i > 0; i--) {
      const j = this.int(0, i);
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a;
  }
}

/** Minimal external store consumed through useSyncExternalStore. */
export class Store<T extends object> {
  private listeners = new Set<() => void>();
  private state: T;
  constructor(initial: T) {
    this.state = initial;
  }
  get = () => this.state;
  set(patch: Partial<T>) {
    let changed = false;
    for (const k in patch) {
      if (!Object.is(this.state[k], patch[k])) {
        changed = true;
        break;
      }
    }
    if (!changed) return;
    this.state = { ...this.state, ...patch };
    this.listeners.forEach((f) => f());
  }
  subscribe = (f: () => void) => {
    this.listeners.add(f);
    return () => {
      this.listeners.delete(f);
    };
  };
}
