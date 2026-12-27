export type Act = 'melee' | 'ranged' | 'dash' | 'rite';
type Key = Act | 'up' | 'down' | 'left' | 'right';

/** Physical key positions, so the layout holds on AZERTY and friends. */
const KEYS: Record<string, Key> = {
  KeyW: 'up', ArrowUp: 'up', KeyS: 'down', ArrowDown: 'down',
  KeyA: 'left', ArrowLeft: 'left', KeyD: 'right', ArrowRight: 'right',
  KeyJ: 'melee', KeyZ: 'melee', KeyK: 'ranged', KeyX: 'ranged',
  KeyI: 'ranged', KeyE: 'ranged',
  Space: 'dash', KeyC: 'dash', KeyL: 'rite', KeyV: 'rite',
};
const ACTS = new Set<string>(['melee', 'ranged', 'dash', 'rite']);

const BUFFER = 0.17;
const now = () => performance.now() / 1000;

export class Input {
  /** Disabled while menus are open so keys reach the page normally. */
  live = false;
  stick = { x: 0, y: 0 };
  /** Aim point in CSS pixels while the mouse is the active aiming device. */
  mouse: { x: number; y: number; until: number } | null = null;
  onKey: ((code: string) => void) | null = null;
  private keys = new Set<string>();
  private touch = new Set<Act>();
  private stamp: Partial<Record<Act, number>> = {};

  private down = (e: KeyboardEvent) => {
    if (!e.repeat) this.onKey?.(e.code);
    const k = KEYS[e.code];
    if (!this.live || !k || e.ctrlKey || e.metaKey || e.altKey) return;
    e.preventDefault();
    if (e.repeat) return;
    this.keys.add(e.code);
    if (ACTS.has(k)) this.stamp[k as Act] = now();
    if (k === 'up' || k === 'down' || k === 'left' || k === 'right') this.mouse = null;
  };
  private up = (e: KeyboardEvent) => {
    this.keys.delete(e.code);
  };

  attach() {
    window.addEventListener('keydown', this.down);
    window.addEventListener('keyup', this.up);
    window.addEventListener('blur', this.clear);
  }

  detach() {
    window.removeEventListener('keydown', this.down);
    window.removeEventListener('keyup', this.up);
    window.removeEventListener('blur', this.clear);
  }

  clear = () => {
    this.keys.clear();
    this.touch.clear();
    this.stamp = {};
    this.stick.x = this.stick.y = 0;
  };

  press(a: Act) {
    this.touch.add(a);
    this.stamp[a] = now();
  }

  release(a: Act) {
    this.touch.delete(a);
  }

  private on(k: Key) {
    for (const c of this.keys) if (KEYS[c] === k) return true;
    return false;
  }

  held(a: Act) {
    return this.touch.has(a) || this.on(a);
  }

  /** True once per press, remembered briefly so a press during recovery is not lost. */
  take(a: Act) {
    const t = this.stamp[a];
    if (t === undefined || now() - t > BUFFER) return false;
    this.stamp[a] = undefined;
    return true;
  }

  move() {
    let x = (this.on('right') ? 1 : 0) - (this.on('left') ? 1 : 0) + this.stick.x;
    let y = (this.on('down') ? 1 : 0) - (this.on('up') ? 1 : 0) + this.stick.y;
    const m = Math.hypot(x, y);
    if (m > 1) {
      x /= m;
      y /= m;
    }
    return { x, y, m: Math.min(1, m) };
  }
}
