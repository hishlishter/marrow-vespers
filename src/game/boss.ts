import { T } from '../i18n';
import type { RGB } from './art';
import { TAU, clamp, easeInOut, easeOut, gdist, isoX, isoY, lerp, rand, seen } from './core';
import { drawAsh, makeFoe } from './enemies';
import { burst, hazard, ring, shoot } from './fx';
import type { Game } from './game';
import { MARK } from './gl';
import { heightAt } from './paint';
import type { BossState, Foe } from './types';

const PHASE_HP = [950, 1250];
const C = Math.SQRT1_2;

export function makeBoss(g: Game, x: number, y: number): Foe {
  const e = makeFoe(g, 'bishop', x, y, { delay: 0 });
  e.spawn = 0;
  e.hp = e.max = PHASE_HP[0] * (1 + 0.4 * g.loop);
  e.b = {
    phase: 1, pat: '', last: '', t: 0, n: 0, rest: 0.7, cine: 3, cineKind: 'intro', posture: 0, kneel: 0, ang: 0,
    crozA: 0, crozX: 46, crozY: -66,
    arms: [0, 1, 2, 3].map((i) => ({ x: x + (i % 2 ? 50 : -50), y: y + (i % 2 ? -50 : 50), z: 40, tx: x, ty: y, t: 0, dur: 1, st: 'hover' as const })),
  };
  return e;
}

/** Called when a phase's health runs out. */
export function bossBroken(g: Game, e: Foe) {
  const b = e.b!;
  e.hp = 0;
  e.ash = 0;
  b.pat = '';
  b.kneel = 0;
  b.t = 0;
  b.n = 0;
  g.shots = [];
  g.haz = [];
  for (const f of [...g.foes]) if (f !== e) g.kill(f, 'rite');
  g.stop(0.18);
  g.shake(14);
  if (b.phase === 1) {
    b.cine = 3.6;
    b.cineKind = 'turn';
    g.audio.play('toll', 4);
  } else {
    b.cine = 4.4;
    b.cineKind = 'end';
    g.audio.play('death');
    g.audio.setMood('off');
  }
}

function cinema(g: Game, e: Foe, b: BossState, dt: number) {
  const left = b.cine;
  e.z = Math.max(0, e.z - dt * 300);
  if (b.cineKind === 'turn') {
    if (left > 1.6) {
      if (Math.random() < dt * 16) burst(g, e.x + rand(-20, 20), e.y + rand(-20, 20), rand(20, 120), 5, Math.random() < 0.5 ? 'blood' : 'bone', 120);
      if (Math.random() < dt * 7) {
        const lit = g.room.candles.filter((c) => c.lit);
        if (lit.length) g.snuffCandle(lit[(Math.random() * lit.length) | 0]);
      }
      if (Math.random() < dt * 9) g.shake(4);
    } else if (b.phase === 1) {
      b.phase = 2;
      for (const c of g.room.candles) if (c.lit) g.snuffCandle(c);
      e.max = e.hp = PHASE_HP[1] * (1 + 0.4 * g.loop);
      g.audio.play('roar');
      g.audio.play('rite');
      g.flashScreen('#ffd0a0', 0.5);
      g.shake(16);
      ring(g, e.x, e.y, 20, 360, 0.8, '#e5573a', 13);
      ring(g, e.x, e.y, 10, 280, 0.9, '#dca645', 8);
      burst(g, e.x, e.y, 70, 60, 'bone', 260);
      burst(g, e.x, e.y, 80, 40, 'blood', 220);
      g.card(T('bishopBare'), T('bishopBareSub'));
    }
  } else if (b.cineKind === 'end') {
    if (Math.random() < dt * 24) burst(g, e.x + rand(-24, 24), e.y + rand(-24, 24), rand(10, 140), 4, Math.random() < 0.6 ? 'bone' : 'spark', 170);
    if (Math.random() < dt * 5) {
      g.shake(5);
      g.audio.play('crack');
    }
    const n = Math.floor((4.4 - left) / 0.9);
    if (n > b.n) {
      b.n = n;
      g.audio.play('toll', n);
      ring(g, e.x, e.y, 10, 130 + n * 64, 0.7, '#fff2b8', 7);
    }
  }
}

function endCinema(g: Game, e: Foe, b: BossState) {
  const kind = b.cineKind;
  b.cineKind = '';
  b.rest = 0.7;
  g.card(null);
  if (kind === 'end') {
    burst(g, e.x, e.y, 60, 90, 'bone', 300);
    burst(g, e.x, e.y, 60, 60, 'gold', 260);
    g.flashScreen('#fff2b8', 0.8);
    g.bossSlain(e);
  }
}

export function updateBoss(g: Game, e: Foe, dt: number) {
  const b = e.b!;
  const { p } = g;
  e.flash -= dt;
  if (e.ashT > 0 && (e.ashT -= dt) <= 0) e.ash = 0;
  moveArms(g, e, b, dt);
  if (b.phase === 1) moveCrozier(g, b, dt);
  if (b.cine > 0) {
    b.cine -= dt;
    cinema(g, e, b, dt);
    if (b.cine <= 0) endCinema(g, e, b);
    return;
  }
  if (b.kneel > 0) {
    b.kneel -= dt;
    e.z = Math.max(0, e.z - dt * 300);
    if (Math.random() < dt * 14) burst(g, e.x + rand(-16, 16), e.y + rand(-16, 16), rand(40, 110), 1, 'gold', 40);
    if (b.kneel <= 0) b.rest = 0.45;
    return;
  }
  if (p.dead) return;
  // The robes shove: nobody stands inside the bishop.
  if (gdist(p.x - e.x, p.y - e.y) < e.r + 8 && e.z < 20) {
    const a = Math.atan2(p.y - e.y, p.x - e.x);
    g.moveBody(p, Math.cos(a) * 130 * dt, Math.sin(a) * 130 * dt, p.r, false, true);
  }
  b.t += dt;
  if (!b.pat) {
    b.rest -= dt;
    hover(g, e, b, dt);
    if (b.rest <= 0) choose(g, e, b);
  } else PATTERNS[b.pat](g, e, b, dt);
}

/** Keep a measured distance, on the far side of the player whenever there is room, so the fight faces the camera. */
function hover(g: Game, e: Foe, b: BossState, dt: number) {
  const { p, room } = g;
  const away = Math.atan2(e.y - p.y, e.x - p.x);
  let turn = (-Math.PI * 0.75 - away) % TAU;
  if (turn > Math.PI) turn -= TAU;
  if (turn < -Math.PI) turn += TAU;
  const a = away + clamp(turn, -0.5, 0.5) + Math.sin(g.time * 0.5) * 0.5;
  const r = b.phase === 1 ? 145 : 122;
  const tx = clamp(p.x + Math.cos(a) * r, 74, room.w - 60);
  const ty = clamp(p.y + Math.sin(a) * r, 74, room.h - 60);
  const dx = tx - e.x;
  const dy = ty - e.y;
  const d = Math.hypot(dx, dy);
  if (d < 6) return;
  const v = Math.min(d * 2.4, b.phase === 1 ? 88 : 116);
  g.moveBody(e, (dx / d) * v * dt, (dy / d) * v * dt, e.r, true);
  e.walk += v * dt * 0.03;
}

function choose(g: Game, e: Foe, b: BossState) {
  const d = gdist(g.p.x - e.x, g.p.y - e.y);
  const lit = g.room.candles.filter((c) => c.lit).length;
  const adds = g.foes.length - 1;
  const opts: [string, number][] = b.phase === 1
    ? [['sweep', d < 175 ? 5 : 0.6], ['litany', 3], ['interdict', 3], ['call', adds < 2 ? 1.7 : 0], ['snuff', lit > 3 ? 1.5 : 0]]
    : [['hands', 3.4], ['procession', 2.6], ['rosary', 2.8], ['fall', 2.8], ['call', adds < 2 ? 1.2 : 0]];
  const fit = opts.filter(([k, w]) => w > 0 && k !== b.last);
  let r = Math.random() * fit.reduce((s, o) => s + o[1], 0);
  b.pat = b.last = (fit.find((o) => (r -= o[1]) <= 0) ?? fit[0])[0];
  b.t = 0;
  b.n = 0;
}

const done = (g: Game, b: BossState, rest: number) => {
  b.pat = '';
  b.t = 0;
  b.rest = rest * (b.phase === 2 ? 0.85 : 1) * g.haste();
};

const PATTERNS: Record<string, (g: Game, e: Foe, b: BossState, dt: number) => void> = {
  /** Crozier swung through a wide arc, shards thrown off the end of it. */
  sweep(g, e, b) {
    const w = 0.66 * g.haste();
    if (b.n === 0) {
      b.n = 1;
      b.ang = Math.atan2(g.p.y - e.y, g.p.x - e.x);
      hazard(g, 'cone', e.x, e.y, 168, w, { a: b.ang, half: 1.25, owner: e, fx: 'whip' });
      g.audio.play('charge');
    }
    if (b.n === 1 && b.t >= w) {
      b.n = 2;
      g.shake(5);
      for (let i = -4; i <= 4; i++) shoot(g, e.x + Math.cos(b.ang) * 40, e.y + Math.sin(b.ang) * 40, b.ang + i * 0.24, 144);
    }
    if (b.t > w + 0.55) done(g, b, 0.75);
  },

  /** Three expanding rings with staggered gaps. */
  litany(g, e, b) {
    const n = 17 + g.loop * 2;
    if (b.t > 0.55 + b.n * 0.5) {
      const o = b.n * (Math.PI / n) + b.ang;
      for (let i = 0; i < n; i++) shoot(g, e.x, e.y, o + (i / n) * TAU, 118, b.n === 1 ? 'bead' : 'bone');
      b.n++;
      g.audio.play('sing');
      ring(g, e.x, e.y, 10, 66, 0.3, '#dca645', 4);
    }
    if (b.n >= 3 && b.t > 2.1) done(g, b, 0.9);
  },

  /** Crossed lines on the floor; bones come up through them. */
  interdict(g, e, b) {
    const { p, room } = g;
    const w = 0.95 * g.haste();
    const L = 640;
    if (b.n === 0 && b.t > 0.15) {
      b.n = 1;
      g.audio.play('charge');
      hazard(g, 'line', 0, p.y, 20, w, { x2: room.w, y2: p.y, owner: e, fx: 'bones' });
      hazard(g, 'line', p.x, 0, 20, w, { x2: p.x, y2: room.h, owner: e, fx: 'bones' });
    }
    if (b.n === 1 && b.t > 0.95) {
      b.n = 2;
      for (const s of [1, -1]) hazard(g, 'line', p.x - L * C, p.y - L * C * s, 20, w, { x2: p.x + L * C, y2: p.y + L * C * s, owner: e, fx: 'bones' });
    }
    if (b.t > 0.95 + w + 0.35) done(g, b, 0.8);
  },

  call(g, e, b) {
    if (b.n === 0 && b.t > 0.5) {
      b.n = 1;
      g.audio.play('roar');
      g.shake(5);
      const kinds = b.phase === 1 ? (['ossicle', 'ossicle', 'penitent'] as const) : (['snuffer', 'ossicle', 'ossicle'] as const);
      for (const k of kinds) g.spawnNear(k, e.x, e.y);
    }
    if (b.t > 1.2) done(g, b, 0.9);
  },

  /** Puts out the light. The dark does the rest. */
  snuff(g, _e, b) {
    if (b.t > 0.5 + b.n * 0.25 && b.n < 3) {
      b.n++;
      const lit = g.room.candles.filter((c) => c.lit);
      if (lit.length) {
        const c = lit[(Math.random() * lit.length) | 0];
        g.snuffCandle(c);
        for (let i = 0; i < 5; i++) shoot(g, c.x, c.y, Math.atan2(g.p.y - c.y, g.p.x - c.x) + (i - 2) * 0.2, 102, 'bead');
      }
    }
    if (b.t > 1.6) done(g, b, 0.7);
  },

  /** Great hands come down where you stand, and leave rot behind. */
  hands(g, e, b) {
    const { p } = g;
    const count = 6 + g.loop;
    const w = 0.7 * g.haste();
    if (b.n < count && b.t > b.n * 0.46) {
      const x = clamp(p.x + p.vx * 0.32, 24, g.room.w - 20);
      const y = clamp(p.y + p.vy * 0.32, 24, g.room.h - 20);
      hazard(g, 'circle', x, y, 54, w, { owner: e, fx: 'hand' });
      const arm = b.arms[b.n % 4];
      arm.tx = x;
      arm.ty = y;
      arm.t = 0;
      arm.dur = w;
      arm.st = 'raise';
      b.n++;
    }
    if (b.t > count * 0.46 + w + 0.3) done(g, b, 1.3);
  },

  /** Walls of skulls walk the length of the chapel with one gap in each. */
  procession(g, _e, b) {
    const { room } = g;
    if (b.n < 3 && b.t > 0.5 + b.n * 1.15) {
      const speed = 184 + g.loop * 12;
      const south = b.n === 1;
      const len = south ? room.w : room.h;
      const gap = rand(80, len - 80);
      const back = b.n === 2;
      for (let q = 16; q < len - 8; q += 24) {
        if (Math.abs(q - gap) < 58) continue;
        if (south) shoot(g, q, -14, Math.PI / 2, speed, 'skull', { ghost: true, life: 9 });
        else shoot(g, back ? room.w + 14 : -14, q, back ? Math.PI : 0, speed, 'skull', { ghost: true, life: 9 });
      }
      b.n++;
      g.audio.play('sing');
    }
    if (b.t > 4.2) done(g, b, 0.7);
  },

  /** A turning double spiral. */
  rosary(g, e, b, dt) {
    if (b.t > 0.5 && b.t < 3.7) {
      b.ang += dt * 2.3;
      if (b.t - 0.5 > b.n * 0.095) {
        b.n++;
        for (const o of [0, Math.PI]) shoot(g, e.x, e.y, b.ang + o, 124, 'bead');
        if (b.n % 6 === 0) shoot(g, e.x, e.y, Math.atan2(g.p.y - e.y, g.p.x - e.x), 158, 'bone');
        if (b.n % 4 === 0) g.audio.play('shot');
      }
    }
    if (b.t > 4.2) done(g, b, 1);
  },

  /** Up into the vault, then down on your head. */
  fall(g, e, b, dt) {
    const { p } = g;
    if (b.t < 0.5) e.z = easeInOut(b.t / 0.5) * 420;
    else if (b.t < 1.5) {
      e.z = 420;
      const k = 1 - Math.exp(-dt * 5);
      e.x = lerp(e.x, p.x, k);
      e.y = lerp(e.y, p.y, k);
      if (b.n === 0 && b.t > 1.05) {
        b.n = 1;
        g.audio.play('charge');
      }
    } else if (b.t < 1.95) {
      if (b.n === 1) {
        b.n = 2;
        hazard(g, 'circle', e.x, e.y, 80, 0.45, { owner: e, fx: 'slam', dmg: 1 });
      }
      e.z = 420 * (1 - ((b.t - 1.5) / 0.45) ** 3);
    } else {
      e.z = 0;
      if (b.n === 2) {
        b.n = 3;
        g.shake(14, Math.PI / 2);
        g.stop(0.07);
        g.audio.play('slam', 1.3);
        hazard(g, 'ring', e.x, e.y, 30, 560, { spd: 265 });
        for (let i = 0; i < 14; i++) shoot(g, e.x, e.y, (i / 14) * TAU + 0.2, 98);
        burst(g, e.x, e.y, 2, 40, 'bone', 230);
      }
      if (b.t > 2.7) done(g, b, 1.2);
    }
  },
};

/** The crozier floats beside the bishop; its place is kept in screen pixels from his feet. */
function moveCrozier(g: Game, b: BossState, dt: number) {
  let x = 46;
  let y = -70 + Math.sin(g.time * 2) * 4;
  let a = Math.sin(g.time * 1.1) * 0.06;
  let k = 1 - Math.exp(-dt * 8);
  if (b.pat === 'sweep') {
    const q = b.n < 2 ? -1.5 : lerp(-1.5, 1.5, easeOut(clamp((b.t - 0.6) / 0.22, 0, 1)));
    const t = b.ang + q;
    x = isoX(Math.cos(t) * 62, Math.sin(t) * 62);
    y = isoY(Math.cos(t) * 62, Math.sin(t) * 62, 52);
    a = seen(t) + Math.PI / 2;
    k = 1 - Math.exp(-dt * 26);
  } else if (b.pat === 'litany' || b.pat === 'call' || b.pat === 'snuff') y -= 26;
  else if (b.pat === 'interdict') y += b.n ? 18 : -30;
  b.crozX = lerp(b.crozX, x, k);
  b.crozY = lerp(b.crozY, y, k);
  let d = (a - b.crozA) % TAU;
  if (d > Math.PI) d -= TAU;
  if (d < -Math.PI) d += TAU;
  b.crozA += d * k;
}

function moveArms(g: Game, e: Foe, b: BossState, dt: number) {
  b.arms.forEach((m, i) => {
    m.t += dt;
    const s = i % 2 ? 1 : -1;
    const back = i > 1;
    if (m.st === 'raise') {
      const k = clamp(m.t / m.dur, 0, 1);
      const q = 1 - Math.exp(-dt * 12);
      m.x = lerp(m.x, m.tx, q);
      m.y = lerp(m.y, m.ty, q);
      m.z = k < 0.82 ? lerp(m.z, 130, q) : lerp(130, 0, ((k - 0.82) / 0.18) ** 2);
      if (k >= 1) {
        m.st = 'down';
        m.t = 0;
        m.z = 0;
      }
    } else if (m.st === 'down') {
      if (m.t > 0.38) m.st = 'hover';
    } else {
      // Spread left and right as the camera sees it.
      const q = 1 - Math.exp(-dt * 5);
      const sw = Math.sin(g.time * 1.6 + i * 1.7);
      const out = (s * (back ? 90 : 66) + sw * 8) * C;
      const near = back ? -14 : 18;
      m.x = lerp(m.x, e.x + out + near, q);
      m.y = lerp(m.y, e.y - out + near, q);
      m.z = lerp(m.z, e.z + (b.kneel > 0 ? 4 : back ? 82 : 38) + sw * 9, q);
    }
  });
}

/* ------------------------------------------------------------------ draw */

function drawArm(g: Game, e: Foe, b: BossState, i: number) {
  const r = g.gfx;
  const m = b.arms[i];
  const s = i % 2 ? 1 : -1;
  const back = i > 1;
  const [X, Y] = [isoX(e.x, e.y), isoY(e.x, e.y, e.z)];
  const sx = X + s * (back ? 15 : 22);
  const sy = Y - (back ? 98 : 88);
  const hx = isoX(m.x, m.y);
  const hy = isoY(m.x, m.y, m.z) - 44;
  const len = Math.hypot(hx - sx, hy - sy);
  const mx = (sx + hx) / 2 + s * 26;
  const my = Math.min(sy, hy) - 22 - len * 0.12;
  const n = clamp(Math.round(len / 34), 3, 12);
  let px = sx;
  let py = sy;
  for (let k = 1; k <= n; k++) {
    const t = k / n;
    const u = 1 - t;
    const x = u * u * sx + 2 * u * t * mx + t * t * hx;
    const y = u * u * sy + 2 * u * t * my + t * t * hy;
    const q = (k - 0.5) / n;
    r.bone(px, py, x, y, back ? 2 : 2.6, lerp(e.x, m.x, q), lerp(e.y, m.y, q), back ? -4 : 4, 0.14);
    px = x;
    py = y;
  }
  const down = m.st === 'hover' ? Math.PI - s * 0.35 : Math.PI;
  r.spr(g.art.s.hand, m.x, m.y, m.z + 44, { rot: down, bias: back ? -3 : 5, self: 0.16 });
}

export function drawBoss(g: Game, e: Foe) {
  const b = e.b!;
  const r = g.gfx;
  const { s } = g.art;
  const near = clamp(1 - e.z / 420, 0.35, 1);
  r.mark(MARK.shadow, e.x, e.y, 48 * near + 8, [0, 0, 0], 0.8);
  if (b.phase === 2) for (const i of [0, 1]) r.mark(MARK.shadow, b.arms[i].x, b.arms[i].y, 20, [0, 0, 0], 0.6);
  const spr = s[b.phase === 1 ? 'bishop1' : 'bishop2'];
  const shake = b.cine > 0 && b.cineKind !== 'intro' ? rand(-3, 3) : 0;
  const z = e.z + heightAt(g.room, e.x, e.y) - (b.kneel > 0 ? 10 : 0);
  const lean = b.pat === 'sweep' ? Math.cos(seen(b.ang)) * 4 : 0;
  r.spr(spr, e.x, e.y, z, {
    dx: shake, tilt: Math.sin(g.time * 1.4) * 1.4 + lean, wave: Math.floor(g.time * 5) & 3, amp: b.phase === 1 ? 2 : 1,
    flash: e.flash > 0 ? 1 : 0, self: b.phase === 1 ? 0.16 : 0.14, clip: b.kneel > 0, bias: 4,
  });
  if (b.phase === 1) {
    const front = b.pat !== 'sweep' || Math.sin(b.crozA - Math.PI / 2) > -0.2;
    r.spr(s.staff, e.x, e.y, z, { rot: b.crozA, dx: b.crozX, dy: b.crozY, bias: front ? 12 : -2, self: 0.14 });
    r.halo(e.x, e.y, z + 128, 36, [0.9, 0.66, 0.28], 0.26 + Math.sin(g.time * 7) * 0.06);
    if (b.pat === 'litany' || b.pat === 'call') r.halo(e.x, e.y, z, 20, [1, 0.66, 0.28], 0.7, b.crozX + 4, b.crozY - 56);
  } else {
    for (const i of [2, 3, 0, 1]) drawArm(g, e, b, i);
    const pulse = 0.34 + Math.sin(g.time * 7) * 0.09;
    r.halo(e.x, e.y, z + 66, 42, [1, 0.46, 0.16], pulse + 0.14);
    r.halo(e.x, e.y, z + 138, 32, [1, 0.62, 0.24], pulse);
  }
  drawAsh(g, e, z + spr.h);
  if (b.kneel > 0) {
    for (let i = 0; i < 3; i++) {
      const a = g.time * 4 + (i / 3) * TAU;
      r.glow(s[`mini${i % 2}`], e.x, e.y, z + spr.h - 16, { dx: Math.cos(a) * 26, dy: Math.sin(a) * 8, bias: 40 });
    }
  }
}

const ROBE: RGB = [1, 0.7, 0.36];
const PYRE: RGB = [1, 0.46, 0.18];

/** Lamp a boss carries; `row` is its shadow map. */
export function bossLamp(g: Game, e: Foe, row: number) {
  const f = 1 + Math.sin(g.time * 11) * 0.05;
  if (e.b!.phase === 1) g.gfx.lamp(e.x + 14, e.y + 14, e.z + 124, 210 * f, ROBE, 0.75, -1);
  else g.gfx.lamp(e.x + 10, e.y + 10, e.z + 66, 270 * f, PYRE, 1.25, row);
}
