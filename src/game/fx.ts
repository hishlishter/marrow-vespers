import { hex, type RGB } from './art';
import { TAU, clamp, gdist, isoX, isoY, lerp, pick, rand, segDist } from './core';
import type { Game } from './game';
import { MARK } from './gl';
import { litter, stain } from './paint';
import type { Foe, Hazard, HazardKind, Shot } from './types';

/* ------------------------------------------------------------- particles */

const hues = (...h: string[]): RGB[] => h.map(hex);
const COLORS = {
  spark: hues('#fff2b8', '#ff9f3d', '#d84a1b'),
  gold: hues('#fff2b8', '#dca645', '#a26c25'),
  rot: hues('#e2f09a', '#7da057', '#3c5c47'),
  blood: hues('#b32a2b', '#73171f', '#4a0f17'),
  dust: hues('#94806c', '#6a5752', '#47393b'),
  wood: hues('#785840', '#523a2d', '#a26c25'),
  dark: hues('#33262a', '#1c1416', '#524347'),
  bone: hues('#c8b288', '#f0e4c0', '#937b58'),
};
const SMOKE = hues('#8f8078', '#7da057', '#d84a1b');

export function burst(g: Game, x: number, y: number, z: number, n: number, kind: keyof typeof COLORS, force = 90) {
  const lit = kind === 'spark' || kind === 'gold' || kind === 'rot';
  for (let i = 0; i < n; i++) {
    if (g.parts.length > 460) return;
    const a = rand(0, TAU);
    const f = force * rand(0.25, 1) * 1.15;
    g.parts.push({
      k: lit ? 'spark' : 'chip', x, y, z, vx: Math.cos(a) * f, vy: Math.sin(a) * f, vz: rand(20, 130) * (lit ? 0.8 : 1),
      t: 0, life: rand(0.35, lit ? 0.8 : 1.3), size: lit ? pick([1, 1, 2]) : pick([1, 2, 2, 3]),
      col: pick(COLORS[kind]), chip: kind === 'bone' && Math.random() < 0.7 ? (Math.random() * 4) | 0 : -1,
    });
  }
}

/** pal: 0 incense, 1 rot, 2 ember */
export function puff(g: Game, x: number, y: number, z: number, pal = 0, n = 1, spread = 4) {
  for (let i = 0; i < n; i++) {
    if (g.parts.length > 460) return;
    g.parts.push({
      k: 'puff', x: x + rand(-spread, spread), y: y + rand(-spread, spread), z, vx: rand(-9, 9), vy: rand(-9, 9), vz: rand(8, 22),
      t: 0, life: rand(0.5, 1.1), size: 1, col: SMOKE[pal], chip: -1,
    });
  }
}

export function ring(g: Game, x: number, y: number, r0: number, r1: number, life: number, col: string, th = 3) {
  g.rings.push({ x, y, r0, r1, t: 0, life, col: hex(col), th });
}

/** Words and numbers that rise from a point in the room. */
export function say(g: Game, x: number, y: number, z: number, str: string, col: string, big = false, life = 0.9) {
  if (g.texts.length > 40) g.texts.shift();
  g.texts.push({ x: x + rand(-4, 4), y: y + rand(-4, 4), z, t: 0, life, str, col: hex(col), big });
}

export const settle = (g: Game, x: number, y: number, r: number, col: string) => stain(g.room.art, x, y, r, hex(col));

export function updateFx(g: Game, dt: number) {
  const R = g.room;
  for (const p of g.parts) {
    p.t += dt;
    p.x += p.vx * dt;
    p.y += p.vy * dt;
    p.z += p.vz * dt;
    if (p.k === 'puff') {
      p.vx *= 1 - dt * 1.4;
      p.vy *= 1 - dt * 1.4;
      continue;
    }
    p.vz -= (p.k === 'spark' ? 170 : 420) * dt;
    const inside = p.x > 4 && p.y > 4 && p.x < R.w - 4 && p.y < R.h - 4;
    if (p.z < 0 && inside) {
      p.z = 0;
      p.vz *= -0.38;
      p.vx *= 0.5;
      p.vy *= 0.5;
    }
    // Debris that settles inside the room stays there; past the edge it falls into the dark.
    if (p.t >= p.life && p.chip >= 0 && inside && p.z < 3 && Math.random() < 0.5) litter(R.art, p.x, p.y, p.chip);
  }
  g.parts = g.parts.filter((p) => p.t < p.life);
  for (const r of g.rings) r.t += dt;
  g.rings = g.rings.filter((r) => r.t < r.life);
  for (const t of g.texts) {
    t.t += dt;
    t.z += (t.t < 0.2 ? 60 : 12) * dt;
  }
  g.texts = g.texts.filter((t) => t.t < t.life);
}

const DARK: RGB = [0.48, 0.13, 0.06];

export function drawFx(g: Game) {
  const r = g.gfx;
  const { s } = g.art;
  for (const p of g.parts) {
    if (p.k === 'puff') r.puff(p.x, p.y, p.z, 4 + Math.floor((p.t / p.life) * 5) * 2, 0.1 + (p.t / p.life) * 0.8, p.col);
    else if (p.k === 'spark') r.fdot(isoX(p.x, p.y), isoY(p.x, p.y, p.z), p.size, p.size, p.t > p.life * 0.65 ? DARK : p.col, 1, p.x + p.y + 17);
    else if (p.chip >= 0) r.spr(s[`chip${p.chip}`], p.x, p.y, p.z);
    else r.dot(p.x, p.y, p.z, p.size, p.size, p.col);
  }
  for (const q of g.rings) {
    const k = q.t / q.life;
    const rad = lerp(q.r0, q.r1, 1 - (1 - k) ** 2.4);
    r.mark(MARK.ring, q.x, q.y, rad + q.th + 2, q.col, k > 0.6 ? (1 - k) * 2.5 : 1, rad, Math.max(1.3, q.th * (1 - k) + 0.6));
  }
  for (const t of g.texts) {
    if (t.t > t.life - 0.16 && Math.floor(t.t * 40) % 2) continue;
    r.text(t.str, t.x, t.y, t.z, t.col, t.big ? 2 : 1);
  }
}

/* --------------------------------------------------------------- hazards */

export function hazard(g: Game, k: HazardKind, x: number, y: number, r: number, warn: number, o: Partial<Hazard> = {}): Hazard {
  const h: Hazard = {
    k, x, y, r, t: 0, warn, dmg: 1, a: 0, half: 0, x2: x, y2: y, fx: '', from: null, owner: null,
    friendly: false, spd: 0, hit: false, tick: 0, seed: rand(0, 99), ...o,
  };
  g.haz.push(h);
  return h;
}

const inside = (h: Hazard, x: number, y: number, pad: number) => {
  if (h.k === 'line') return segDist(x, y, h.x, h.y, h.x2, h.y2) < h.r + pad;
  const d = gdist(x - h.x, y - h.y);
  if (h.k !== 'cone') return d < h.r + pad;
  if (d > h.r + pad) return false;
  if (d < 14) return true;
  let q = (Math.atan2(y - h.y, x - h.x) - h.a) % TAU;
  if (q > Math.PI) q -= TAU;
  if (q < -Math.PI) q += TAU;
  return Math.abs(q) < h.half + 0.08;
};

export function updateHazards(g: Game, dt: number) {
  const p = g.p;
  const next: Hazard[] = [];
  for (const h of g.haz) {
    h.t += dt;
    if (h.owner && (h.owner.dead || (h.owner.stun > 0 && !h.owner.b))) continue;
    if (h.k === 'ring') {
      h.r += h.spd * dt;
      if (!h.hit && !p.dead && Math.abs(gdist(p.x - h.x, p.y - h.y) - h.r) < 10) {
        if (g.hurt(h.dmg, h.x, h.y)) h.hit = true;
      }
      if (h.r < h.warn) next.push(h);
      continue;
    }
    if (h.k === 'fire') {
      h.tick -= dt;
      if (Math.random() < dt * 14) {
        const a = rand(0, TAU);
        const d = Math.sqrt(Math.random()) * h.r;
        g.parts.push({ k: 'spark', x: h.x + Math.cos(a) * d, y: h.y + Math.sin(a) * d, z: 2, vx: 0, vy: 0, vz: rand(30, 70), t: 0, life: rand(0.2, 0.5), size: 1, col: pick(COLORS.spark), chip: -1 });
      }
      if (h.friendly) {
        if (h.tick <= 0) {
          h.tick = 0.35;
          for (const f of g.foes) if (inside(h, f.x, f.y, f.r * 0.5)) g.strike(f, 6, 'fire', 0, 0);
        }
      } else if (!p.dead && inside(h, p.x, p.y, 0)) g.hurt(h.dmg, h.x, h.y);
      if (h.t < h.warn) next.push(h);
      continue;
    }
    if (h.k === 'rot') {
      if (h.t < h.warn) next.push(h);
      continue;
    }
    if (h.t < h.warn) {
      next.push(h);
      continue;
    }
    resolve(g, h);
    if (h.fx !== 'aim' && !p.dead && inside(h, p.x, p.y, 3)) g.hurt(h.dmg, h.x, h.y);
    if (h.fx === 'wax') next.push({ ...h, k: 'fire', t: 0, warn: 2.6, r: h.r * 0.86, from: null, fx: '' });
    if (h.fx === 'hand') next.push({ ...h, k: 'rot', t: 0, warn: 6, r: h.r * 0.75, from: null, fx: '', owner: null });
  }
  g.haz = next;
}

function resolve(g: Game, h: Hazard) {
  switch (h.fx) {
    case 'slam':
      g.audio.play('slam', 0.7);
      g.shake(4);
      ring(g, h.x, h.y, h.r * 0.4, h.r * 1.15, 0.35, '#c8b288', 5);
      burst(g, h.x, h.y, 2, 16, 'dust', 130);
      puff(g, h.x, h.y, 2, 0, 6, h.r * 0.6);
      break;
    case 'hand':
      g.audio.play('slam', 1);
      g.shake(6);
      ring(g, h.x, h.y, 12, h.r * 1.25, 0.35, '#c8e07c', 5);
      burst(g, h.x, h.y, 2, 14, 'bone', 150);
      burst(g, h.x, h.y, 2, 12, 'rot', 120);
      break;
    case 'wax':
      g.audio.play('urn');
      burst(g, h.x, h.y, 4, 14, 'spark', 110);
      break;
    case 'bones': {
      g.audio.play('crack');
      g.shake(5);
      const n = Math.round(Math.hypot(h.x2 - h.x, h.y2 - h.y) / 26);
      for (let i = 0; i <= n; i++) burst(g, lerp(h.x, h.x2, i / n), lerp(h.y, h.y2, i / n), 0, 3, 'bone', 60);
      break;
    }
    case 'whip':
      g.audio.play('whip');
      break;
  }
}

const RED: RGB = [0.88, 0.16, 0.12];
const HOT: RGB = [1, 0.74, 0.5];
const EMBER: RGB = [1, 0.55, 0.2];
const BILE: RGB = [0.5, 1, 0.35];

export function drawHazards(g: Game) {
  const r = g.gfx;
  const { s } = g.art;
  for (const h of g.haz) {
    const k = clamp(h.t / h.warn, 0, 1);
    if (h.k === 'rot') {
      const rad = h.r * Math.min(1, h.t * 6, (h.warn - h.t) * 2);
      if (rad > 3) r.mark(MARK.pool, h.x, h.y, rad * 1.25, RED, 1, rad, h.seed);
      r.lamp(h.x, h.y, 14, h.r * 2.2, BILE, 0.24);
    } else if (h.k === 'fire') {
      const fade = Math.min(1, (h.warn - h.t) * 3);
      r.mark(MARK.scorch, h.x, h.y, h.r, RED, 1, h.r, h.seed, fade);
      r.lamp(h.x, h.y, 18, h.r * 3.4, EMBER, 0.85 * fade);
      for (let i = 0; i < 6; i++) {
        const a = h.seed + i * 1.9;
        const d = h.r * (0.18 + ((i * 0.37) % 0.6));
        r.glow(s[`flame${Math.floor(g.time * 11 + i * 1.7) % 3}`], h.x + Math.cos(a) * d, h.y + Math.sin(a) * d, 0, { py: 9 });
      }
    } else if (h.k === 'ring') {
      r.mark(MARK.ring, h.x, h.y, h.r + 6, hex('#d6ee8a'), 1, h.r, 3.4);
      if (h.r > 14) r.mark(MARK.ring, h.x, h.y, h.r, hex('#7da057'), 0.7, h.r - 9, 3);
      if (h.r > 24) r.mark(MARK.ring, h.x, h.y, h.r, hex('#3c5c47'), 0.55, h.r - 18, 3);
      r.lamp(h.x, h.y, 10, h.r + 40, BILE, 0.3);
    } else {
      const c = k > 0.8 ? HOT : RED;
      if (h.k === 'circle') r.mark(MARK.circle, h.x, h.y, h.r, c, 1, h.r, k);
      else if (h.k === 'cone') r.mark(MARK.cone, h.x, h.y, h.r, c, 1, h.r, k, h.a, h.half);
      else r.mark(MARK.line, h.x, h.y, gdist(h.x2 - h.x, h.y2 - h.y) + h.r, c, 1, h.x2 - h.x, h.y2 - h.y, h.r, k);
      if (h.k !== 'line') r.lamp(h.x, h.y, 8, h.r * 1.6, RED, 0.2 + 0.3 * k);
      if (h.fx === 'wax' && h.from) {
        const x = lerp(h.from.x, h.x, k);
        const y = lerp(h.from.y, h.y, k);
        const z = 58 * (1 - k) + Math.sin(k * Math.PI) * 64;
        r.halo(x, y, z, 17, EMBER, 0.55);
        r.glow(s.glob, x, y, z, { bias: 20 });
        r.lamp(x, y, z, 80, EMBER, 0.6);
      }
    }
  }
}

/* ----------------------------------------------------------------- shots */

export function shoot(g: Game, x: number, y: number, a: number, spd: number, k: Shot['k'] = 'bone', o: Partial<Shot> = {}) {
  if (g.shots.length > 340) return;
  g.shots.push({ k, x, y, vx: Math.cos(a) * spd, vy: Math.sin(a) * spd, r: k === 'skull' ? 9 : 5.5, life: 7, dmg: 1, spin: rand(0, 12), friendly: false, ghost: false, ...o });
}

export function breakShot(g: Game, s: Shot) {
  s.life = 0;
  burst(g, s.x, s.y, 12, 3, s.k === 'bone' ? 'bone' : 'spark', 50);
}

export function updateShots(g: Game, dt: number) {
  const { p, room: R } = g;
  for (const s of g.shots) {
    s.x += s.vx * dt;
    s.y += s.vy * dt;
    s.life -= dt;
    s.spin += dt * 14;
    if (s.x < 4 || s.x > R.w - 3 || s.y < 4 || s.y > R.h - 3) {
      if (!s.ghost) breakShot(g, s);
      else if (s.x < -40 || s.x > R.w + 40 || s.y < -40 || s.y > R.h + 40) s.life = 0;
      continue;
    }
    if (!s.ghost) {
      for (const q of R.solids) {
        if (s.x > q.x && s.x < q.x + q.w && s.y > q.y && s.y < q.y + q.h) {
          if (s.fire && s.friendly && s.life > 0) explodeShot(g, s);
          breakShot(g, s);
          break;
        }
      }
      if (s.life <= 0) continue;
    }
    if (s.friendly) {
      let hit: Foe | null = null;
      for (const f of g.foes) if (f.spawn <= 0 && gdist(f.x - s.x, f.y - s.y) < f.r + s.r) hit = f;
      if (hit) {
        g.strike(hit, s.dmg, 'shard', Math.atan2(s.vy, s.vx), s.kb ?? 40, s.ash ?? 0);
        if (s.fire) { s.fire = 0; explodeShot(g, s); }
        breakShot(g, s);
      }
    } else if (!p.dead && gdist(p.x - s.x, p.y - s.y) < s.r + 7) {
      if (g.hurt(s.dmg, s.x, s.y)) breakShot(g, s);
    }
    if (s.life <= 0 && s.fire && s.friendly) { s.fire = 0; explodeShot(g, s); }
  }
  g.shots = g.shots.filter((s) => s.life > 0);
}

/** A votive shatters: a patch of burning ground that also lights nearby candles. */
function explodeShot(g: Game, s: Shot) {
  hazard(g, 'fire', s.x, s.y, 30, 2.2, { friendly: true });
  ring(g, s.x, s.y, 6, 44, 0.3, '#ffb04a', 5);
  burst(g, s.x, s.y, 8, 16, 'spark', 120);
  g.audio.play('urn', 0.6);
  for (const c of g.room.candles) if (!c.lit && gdist(c.x - s.x, c.y - s.y) < 64) g.lightCandle(c, true);
}

export function drawShots(g: Game) {
  const r = g.gfx;
  const { s: S } = g.art;
  let lamps = 0;
  for (const s of g.shots) {
    r.mark(MARK.shadow, s.x, s.y, 7, RED, 0.7);
    const c: RGB = s.friendly ? [1, 0.7, 0.3] : s.k === 'skull' ? [0.36, 0.52, 0.2] : [0.9, 0.2, 0.12];
    r.halo(s.x, s.y, 14, s.k === 'skull' ? 18 : 13, c, 0.5);
    if (lamps++ < 44) r.lamp(s.x, s.y, 14, 42, c, 0.62);
    if (s.k === 'bone') r.glow(S.shard, s.x, s.y, 14, { rot: (Math.floor(s.spin) / 12) * TAU, bias: 3 });
    else r.glow(s.k === 'skull' ? S.skull : S.bead, s.x, s.y, 14, { bias: 3 });
  }
}
