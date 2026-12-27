import { hex, type RGB } from './art';
import { ENEMIES, type EnemyKind } from './content';
import { TAU, clamp, gdist, isoX, isoY, rand } from './core';
import { burst, hazard, puff, shoot } from './fx';
import type { Game } from './game';
import { MARK } from './gl';
import type { Candle, Foe } from './types';

let nextId = 1;

export function makeFoe(g: Game, kind: EnemyKind, x: number, y: number, o: { elite?: boolean; warden?: boolean; name?: string; delay?: number } = {}): Foe {
  const d = ENEMIES[kind];
  const depth = g.depth();
  const hp = d.hp * (1 + 0.2 * depth) * (o.warden ? 3.6 : o.elite ? 1.9 : 1);
  return {
    id: nextId++, kind, x, y, z: 0, r: d.r, hp, max: hp, spd: d.spd * 1.1 * (1 + 0.035 * depth) * (o.elite ? 1.12 : 1),
    dmg: 1, st: 'idle', t: 0, cd: rand(0.4, 1.3), vx: 0, vy: 0, kx: 0, ky: 0, flip: false, back: false, fly: !!d.fly,
    elite: !!o.elite, warden: !!o.warden, name: o.name ?? '', calls: 0, flash: 0, hurtT: 0, stun: 0, ash: 0, ashT: 0,
    spawn: o.delay ?? 0.9, walk: rand(0, 9), seed: rand(0, 99), n: 0, dead: false,
  };
}

const set = (e: Foe, st: string) => {
  e.st = st;
  e.t = 0;
  e.n = 0;
};

/** Turn the drawing toward a floor direction, as the camera sees it. */
function turn(e: Foe, dx: number, dy: number) {
  const sx = dx - dy;
  const sy = dx + dy;
  e.back = sy < -0.3 * Math.abs(sx) - 6;
  // These two carry their weapon on the left of the drawing, the rest face right.
  const left = sx < 0;
  e.flip = e.kind === 'sexton' || (e.kind === 'penitent' && !e.back) ? !left : left;
}

/** Head for a point, around stone if needed, keeping a little space between bodies. */
function steer(g: Game, e: Foe, tx: number, ty: number, spd: number, dt: number) {
  let dx = tx - e.x;
  let dy = ty - e.y;
  const d = Math.hypot(dx, dy) || 1;
  dx /= d;
  dy /= d;
  if (!e.fly && !g.los(e.x, e.y, tx, ty)) {
    const f = g.flowDir(e.x, e.y);
    if (f) [dx, dy] = f;
  }
  for (const o of g.foes) {
    if (o === e || o.spawn > 0) continue;
    const sx = e.x - o.x;
    const sy = e.y - o.y;
    const q = Math.hypot(sx, sy);
    const m = e.r + o.r + 8;
    if (q > 0 && q < m) {
      dx += (sx / q) * (1 - q / m) * 1.7;
      dy += (sy / q) * (1 - q / m) * 1.7;
    }
  }
  const l = Math.hypot(dx, dy) || 1;
  g.moveBody(e, (dx / l) * spd * dt, (dy / l) * spd * dt, e.r, e.fly);
  e.walk += spd * dt * 0.05;
}

export function updateFoe(g: Game, e: Foe, dt: number) {
  e.flash -= dt;
  e.hurtT -= dt;
  if (e.ashT > 0 && (e.ashT -= dt) <= 0) e.ash = 0;
  const { p } = g;
  const dx = p.x - e.x;
  const dy = p.y - e.y;
  if (e.spawn > 0) {
    turn(e, dx, dy);
    e.spawn -= dt;
    if (Math.random() < dt * 22) burst(g, e.x + rand(-12, 12), e.y + rand(-12, 12), 0, 1, 'dust', 40);
    if (e.spawn <= 0) puff(g, e.x, e.y, 3, 0, 4, 10);
    return;
  }
  if (e.kx || e.ky) {
    const v = Math.hypot(e.kx, e.ky);
    const hit = g.moveBody(e, e.kx * dt, e.ky * dt, e.r, e.fly);
    const k = Math.exp(-dt * 8.5);
    e.kx *= k;
    e.ky *= k;
    if (hit && v > 210) {
      e.kx = e.ky = 0;
      g.smash(e);
      if (e.dead) return;
    }
    if (Math.abs(e.kx) + Math.abs(e.ky) < 6) e.kx = e.ky = 0;
  }
  if (e.stun > 0) {
    e.stun -= dt;
    e.z = Math.max(0, e.z - dt * 120);
    if (e.st !== 'idle') {
      set(e, 'idle');
      e.cd = Math.max(e.cd, 0.7);
    }
    return;
  }
  e.t += dt;
  e.cd -= dt;
  const d = gdist(dx, dy);
  const wm = g.haste() * (e.warden ? 0.9 : 1);
  const depth = g.depth();
  if (e.st === 'idle') turn(e, dx, dy);
  if (p.dead) {
    if (e.kind === 'chorister' || e.kind === 'snuffer') e.z = 8 + Math.sin(g.time * 2.2 + e.seed) * 3;
    return;
  }

  if (e.warden && e.calls < 2 && e.hp < e.max * [0.66, 0.33][e.calls]) {
    e.calls++;
    g.audio.play('roar');
    g.shake(5);
    for (let i = 0; i < 2 + Math.floor(depth / 3); i++) g.spawnNear(e.kind === 'chandler' ? 'snuffer' : 'ossicle', e.x, e.y);
  }

  switch (e.kind) {
    case 'ossicle':
      if (e.st === 'idle') {
        steer(g, e, p.x + Math.cos(e.seed) * 28 + Math.sin(g.time * 2.6 + e.seed) * 36, p.y + Math.sin(e.seed) * 28, e.spd, dt);
        if (e.cd <= 0 && d < 134 && g.los(e.x, e.y, p.x, p.y)) set(e, 'crouch');
      } else if (e.st === 'crouch') {
        if (e.t > 0.4 * wm) {
          const a = Math.atan2(dy, dx);
          e.vx = Math.cos(a) * 350;
          e.vy = Math.sin(a) * 350;
          set(e, 'leap');
          g.audio.play('leap');
        }
      } else if (e.st === 'leap') {
        e.z = Math.sin(clamp(e.t / 0.38, 0, 1) * Math.PI) * 26;
        g.moveBody(e, e.vx * dt, e.vy * dt, e.r, e.fly);
        if (!e.n && d < e.r + 14 && g.hurt(e.dmg, e.x, e.y)) e.n = 1;
        if (e.t > 0.38) {
          e.z = 0;
          set(e, 'rest');
          puff(g, e.x, e.y, 1, 0, 2, 8);
        }
      } else if (e.t > 0.55) {
        set(e, 'idle');
        e.cd = rand(0.9, 1.9);
      }
      break;

    case 'penitent':
      if (e.st === 'idle') {
        const rage = e.hp < e.max * 0.5 && depth > 1 ? 1.45 : 1;
        if (d > 50) steer(g, e, p.x, p.y, e.spd * rage, dt);
        if (e.cd <= 0 && d < 74) {
          hazard(g, 'cone', e.x, e.y, e.warden ? 114 : 88, 0.56 * wm, { a: Math.atan2(dy, dx), half: e.warden ? 1.5 : 1.0, owner: e, fx: 'whip', dmg: e.dmg });
          set(e, 'wind');
        }
      } else if (e.st === 'wind') {
        if (e.t > 0.56 * wm) {
          set(e, 'rest');
          burst(g, e.x, e.y, 20, 4, 'blood', 60);
          if (e.warden) for (let i = 0; i < 9; i++) shoot(g, e.x, e.y, Math.atan2(dy, dx) + (i - 4) * 0.26, 126);
        }
      } else if (e.t > (e.warden ? 0.6 : 0.85)) {
        set(e, 'idle');
        e.cd = rand(0.25, 0.8);
      }
      break;

    case 'chandler':
      if (e.st === 'idle') {
        const a = Math.atan2(dy, dx);
        const s = Math.sign(Math.sin(e.seed));
        if (d < 170) steer(g, e, e.x - Math.cos(a) * 80, e.y - Math.sin(a) * 80, e.spd, dt);
        else if (d > 270 || !g.los(e.x, e.y, p.x, p.y)) steer(g, e, p.x, p.y, e.spd, dt);
        else steer(g, e, e.x + Math.cos(a + 1.57) * s * 60, e.y + Math.sin(a + 1.57) * s * 60, e.spd * 0.6, dt);
        if (e.cd <= 0 && d < 350) set(e, 'cast');
      } else if (e.st === 'cast') {
        if (e.t > 0.6 * wm) {
          const n = (e.warden ? 4 : 1) + (depth > 2 ? 1 : 0) + (e.elite && !e.warden ? 1 : 0);
          for (let i = 0; i < n; i++) {
            const o = i ? 64 : 0;
            const a = rand(0, TAU);
            const x = p.x + p.vx * 0.35 + Math.cos(a) * o;
            const y = p.y + p.vy * 0.35 + Math.sin(a) * o;
            hazard(g, 'circle', x, y, 40, (0.78 + i * 0.12) * Math.max(0.8, wm), { fx: 'wax', from: { x: e.x, y: e.y }, dmg: e.dmg });
          }
          g.audio.play('shot');
          set(e, 'rest');
        }
      } else if (e.t > 0.6) {
        set(e, 'idle');
        e.cd = rand(2, 3) * wm;
      }
      break;

    case 'snuffer': {
      e.z = 7 + Math.sin(g.time * 2.6 + e.seed) * 2.5;
      if (e.st === 'idle') {
        let best: Candle | null = null;
        let bd = 1e9;
        for (const c of g.room.candles) {
          const q = gdist(c.x - e.x, c.y - e.y);
          if (c.lit && q < bd) {
            bd = q;
            best = c;
          }
        }
        if (d < 138 && e.cd <= 0) {
          set(e, 'aim');
          const l = d || 1;
          hazard(g, 'line', e.x, e.y, 14, 0.5 * wm, { x2: e.x + (dx / l) * 160, y2: e.y + (dy / l) * 160, owner: e, fx: 'aim' });
          e.vx = (dx / l) * 430;
          e.vy = (dy / l) * 430;
        } else if (best && bd > 26) steer(g, e, best.x + 12, best.y + 12, e.spd, dt);
        else if (best) set(e, 'snuff');
        else steer(g, e, p.x, p.y, e.spd * 0.85, dt);
      } else if (e.st === 'snuff') {
        if (e.t > 0.95 * wm) {
          const near = g.room.candles.find((c) => c.lit && gdist(c.x - e.x, c.y - e.y) < 34);
          if (near) g.snuffCandle(near);
          set(e, 'idle');
          e.cd = Math.min(e.cd, 0.6);
        }
      } else if (e.st === 'aim') {
        if (e.t > 0.5 * wm) {
          set(e, 'rush');
          g.audio.play('dash');
        }
      } else if (e.st === 'rush') {
        g.moveBody(e, e.vx * dt, e.vy * dt, e.r, true);
        if (Math.random() < dt * 40) puff(g, e.x, e.y, 12, 0, 1, 6);
        if (!e.n && d < e.r + 14 && g.hurt(e.dmg, e.x, e.y)) e.n = 1;
        if (e.t > 0.36) set(e, 'rest');
      } else if (e.t > 0.7) {
        set(e, 'idle');
        e.cd = rand(1.8, 2.8);
      }
      break;
    }

    case 'chorister':
      e.z = 12 + Math.sin(g.time * 1.7 + e.seed) * 4;
      if (e.st === 'idle') {
        if (d > 185) steer(g, e, p.x, p.y, e.spd, dt);
        else if (d < 120) steer(g, e, e.x - dx, e.y - dy, e.spd * 0.8, dt);
        else steer(g, e, e.x + dy, e.y - dx, e.spd * 0.6, dt);
        if (e.cd <= 0) {
          set(e, 'sing');
          g.audio.play('sing');
        }
      } else if (e.st === 'sing') {
        const waves = e.warden ? 3 : 1;
        if (e.t > 0.8 * wm + e.n * 0.42) {
          const aimed = !e.warden && Math.floor(e.seed + g.time) % 2 === 0;
          if (aimed) {
            for (let i = -2; i <= 2; i++) shoot(g, e.x, e.y, Math.atan2(dy, dx) + i * 0.17, 144 + depth * 3, 'bead', { dmg: e.dmg });
          } else {
            const n = 11 + Math.min(7, depth) + (e.warden ? 3 : 0);
            const o = rand(0, TAU);
            for (let i = 0; i < n; i++) shoot(g, e.x, e.y, o + (i / n) * TAU, 106 + depth * 3, 'bead', { dmg: e.dmg });
          }
          g.audio.play('shot');
          e.n++;
          if (e.n >= waves) {
            e.st = 'rest';
            e.t = 0;
          }
        }
      } else if (e.t > 0.7) {
        set(e, 'idle');
        e.cd = rand(2, 3) * wm;
      }
      break;

    case 'sexton':
      if (e.st === 'idle') {
        steer(g, e, p.x, p.y, e.spd, dt);
        if (e.cd <= 0 && d < 100) {
          const a = Math.atan2(dy, dx);
          hazard(g, 'circle', e.x + Math.cos(a) * 50, e.y + Math.sin(a) * 50, e.warden ? 80 : 64, 0.76 * wm, { owner: e, fx: 'slam', dmg: e.dmg });
          set(e, 'wind');
        } else if (e.cd <= 0 && d > 150 && g.los(e.x, e.y, p.x, p.y)) {
          const l = d || 1;
          e.kx = e.ky = 0;
          e.vy = Math.atan2(dy, dx);
          hazard(g, 'line', e.x, e.y, 21, 0.8 * wm, { x2: e.x + (dx / l) * 440, y2: e.y + (dy / l) * 440, owner: e, fx: 'aim' });
          set(e, 'aim');
          g.audio.play('charge');
        }
      } else if (e.st === 'wind') {
        if (e.t > 0.76 * wm) {
          if (e.warden || depth > 4) for (let i = 0; i < 10; i++) shoot(g, e.x, e.y, (i / 10) * TAU, 118);
          set(e, 'rest');
        }
      } else if (e.st === 'aim') {
        if (e.t > 0.8 * wm) set(e, 'charge');
      } else if (e.st === 'charge') {
        const stopped = g.moveBody(e, Math.cos(e.vy) * 410 * dt, Math.sin(e.vy) * 410 * dt, e.r, false);
        if (Math.random() < dt * 50) puff(g, e.x, e.y, 1, 0, 1, 10);
        if (!e.n && d < e.r + 15 && g.hurt(e.dmg, e.x, e.y)) e.n = 1;
        if (stopped && e.t > 0.1) {
          set(e, 'stuck');
          g.shake(7);
          g.audio.play('slam', 0.9);
          burst(g, e.x, e.y, 24, 18, 'wood', 150);
        } else if (e.t > 0.95) set(e, 'rest');
      } else if (e.t > (e.st === 'stuck' ? 1.5 : 0.95)) {
        set(e, 'idle');
        e.cd = rand(0.6, 1.4);
      }
      break;
  }
}

/* ------------------------------------------------------------------ draw */

const tall: Record<EnemyKind, number> = { ossicle: 24, penitent: 62, chandler: 64, snuffer: 66, chorister: 61, sexton: 64, bishop: 152 };
export const foeHeight = (e: Foe) => tall[e.kind];

const SHADE: RGB = [0, 0, 0];
const FIRE: RGB = [1, 0.58, 0.24];

export function drawFoe(g: Game, e: Foe) {
  const r = g.gfx;
  const { s } = g.art;
  const spr = s[e.back ? `${e.kind}_b` : e.kind];
  r.mark(MARK.shadow, e.x, e.y, e.r + (e.kind === 'sexton' ? 12 : 7) - e.z * 0.12, SHADE, 0.72);
  if (e.spawn > 0) {
    const k = clamp(1 - e.spawn / 0.55, 0, 1);
    if (k > 0) r.spr(spr, e.x, e.y, 0, { flip: e.flip, clip: true, py: Math.max(1, Math.round(spr.ay * k)), dx: Math.round(Math.sin(g.time * 50)), self: 0.1 });
    return;
  }

  const lead = (e.flip ? -1 : 1) * (e.kind === 'sexton' || (e.kind === 'penitent' && !e.back) ? -1 : 1);
  const step = Math.sin(e.walk * Math.PI);
  const float = e.kind === 'chorister' || e.kind === 'snuffer';
  let tilt = e.st === 'idle' ? step * (e.kind === 'sexton' ? 2 : 1.6) : 0;
  let shake = 0;
  if (e.st === 'wind' || e.st === 'cast') tilt = -lead * 4 * clamp(e.t / 0.25, 0, 1);
  if (e.st === 'rest' && e.t < 0.2) tilt = lead * 6;
  if (e.st === 'crouch' || e.st === 'aim' || e.st === 'stuck') shake = Math.round(Math.sin(g.time * 60));
  if (e.st === 'charge' || e.st === 'rush') tilt = lead * 7;
  if (e.stun > 0) tilt = Math.sin(g.time * 30) * 2;
  const bob = float || e.st !== 'idle' ? 0 : Math.round(Math.abs(step) * (e.kind === 'ossicle' ? 3 : 2));
  r.spr(spr, e.x, e.y, e.z + bob, {
    flip: e.flip, tilt, dx: shake, wave: Math.floor(float ? g.time * 6 + e.seed : e.walk * 2) & 3, amp: float ? 3 : e.kind === 'ossicle' ? 0 : 1,
    step: float || e.kind === 'ossicle' || e.st !== 'idle' ? 0 : step * 3.2, flash: e.flash > 0 ? 1 : 0, self: e.elite ? 0.16 : 0.1,
  });

  const top = e.z + tall[e.kind];
  if (e.kind === 'chandler') r.halo(e.x, e.y, top - 8, e.st === 'cast' ? 32 : 21, FIRE, e.st === 'cast' ? 0.65 : 0.36);
  if (e.kind === 'chorister' && e.st === 'sing' && !e.back) for (const [x, y] of [[0, -40], [-15, -37], [16, -37]]) r.halo(e.x, e.y, e.z, 12, [0.95, 0.25, 0.16], 0.75, e.flip ? -x : x, y);
  if (e.elite) {
    r.halo(e.x, e.y, top + 2, 23, [0.9, 0.66, 0.28], 0.34);
    r.glow(s.nimbus, e.x, e.y, top + 7 + Math.sin(g.time * 2 + e.seed) * 1.5, { bias: 1 });
  }
  drawAsh(g, e, top);
  if (e.hurtT > 0 && !e.warden) {
    const w = e.r * 2;
    const x = isoX(e.x, e.y) - e.r;
    const y = isoY(e.x, e.y) + 8;
    r.fdot(x - 1, y, w + 2, 4, hex('#0b0809'));
    r.fdot(x, y + 1, w, 2, hex('#4a0f17'));
    r.fdot(x, y + 1, Math.max(1, Math.round((w * Math.max(0, e.hp)) / e.max)), 2, hex('#e23a30'));
  }
}

/** Marks of ash burn over a victim until the hammer rings them. */
export function drawAsh(g: Game, e: Foe, top: number) {
  if (!e.ash) return;
  const full = e.ash >= g.mods.ashMax;
  for (let i = 0; i < e.ash; i++) {
    const dx = Math.round((i - (e.ash - 1) / 2) * 7);
    const up = full ? Math.abs(Math.sin(g.time * 9 + i)) * 3 : 0;
    if (full) g.gfx.halo(e.x, e.y, top + 8 + up, 9, FIRE, 0.7, dx);
    g.gfx.glow(g.art.s[`mini${Math.floor(g.time * 10 + i) % 2}`], e.x, e.y, top + 8 + up, { dx, bias: 40 });
  }
}
