import { useMemo, useRef, useState, type PointerEvent } from 'react';
import { T, useLang } from '../i18n';
import { BAYER, cx2, mk, toURL, type Cv } from '../game/art';
import { RITE_COST, WEAPONS } from '../game/content';
import type { Act } from '../game/input';
import { Px, useGame, useUI } from './bits';

/** Pixel disc with a hard rim and a dithered body. */
function disc(r: number, rim: string, body: string): Cv {
  const c = mk(r * 2, r * 2);
  const g = cx2(c);
  for (let y = 0; y < r * 2; y++)
    for (let x = 0; x < r * 2; x++) {
      const d = Math.hypot(x + 0.5 - r, y + 0.5 - r);
      if (d > r) continue;
      g.fillStyle = d > r - 1.6 ? '#0b0809' : d > r - 3 ? rim : (d / r) * 10 > BAYER[((y & 3) << 2) | (x & 3)] ? body : '#1b1416';
      g.fillRect(x, y, 1, 1);
    }
  return c;
}

const STICK = 56;

function Stick() {
  useLang();
  const g = useGame();
  const [at, setAt] = useState<{ x: number; y: number; kx: number; ky: number } | null>(null);
  const id = useRef<number | null>(null);
  const base = useMemo(() => disc(32, '#94806c', '#33262a'), []);
  const knob = useMemo(() => disc(15, '#efe3c0', '#6a5752'), []);

  const move = (e: PointerEvent<HTMLDivElement>, ox: number, oy: number) => {
    const r = e.currentTarget.getBoundingClientRect();
    let kx = e.clientX - r.left - ox;
    let ky = e.clientY - r.top - oy;
    const l = Math.hypot(kx, ky);
    if (l > STICK) {
      kx *= STICK / l;
      ky *= STICK / l;
    }
    const m = Math.min(1, l / (STICK * 0.7));
    g.input.stick.x = l > 8 ? (kx / Math.max(1, Math.min(l, STICK))) * m : 0;
    g.input.stick.y = l > 8 ? (ky / Math.max(1, Math.min(l, STICK))) * m : 0;
    setAt({ x: ox, y: oy, kx, ky });
  };
  const end = (e: PointerEvent) => {
    if (e.pointerId !== id.current) return;
    id.current = null;
    g.input.stick.x = g.input.stick.y = 0;
    setAt(null);
  };
  return (
    <div
      className="pointer-events-auto absolute inset-y-0 left-0 w-[46%] touch-none landscape:top-[30%]"
      aria-label={T('walkAria')} role="application"
      onPointerDown={(e) => {
        if (id.current !== null) return;
        id.current = e.pointerId;
        e.currentTarget.setPointerCapture(e.pointerId);
        const r = e.currentTarget.getBoundingClientRect();
        move(e, e.clientX - r.left, e.clientY - r.top);
      }}
      onPointerMove={(e) => {
        if (e.pointerId === id.current && at) move(e, at.x, at.y);
      }}
      onPointerUp={end} onPointerCancel={end} onLostPointerCapture={end}
    >
      <div
        className={`pointer-events-none absolute ${at ? '' : 'opacity-50'}`}
        style={at ? { left: at.x, top: at.y } : { left: 'max(84px, 50%)', bottom: 86 }}
      >
        <img src={toURL(base)} alt="" className="px absolute max-w-none" style={{ width: 128, height: 128, left: -64, top: -64 }} />
        <img src={toURL(knob)} alt="" className="px absolute max-w-none" style={{ width: 60, height: 60, left: -30 + (at?.kx ?? 0), top: -30 + (at?.ky ?? 0) }} />
      </div>
    </div>
  );
}

function Button({ act, label, icon, size, right, bottom, k = 1.5, on = true, rim = '#94806c' }: {
  act: Act; label: string; icon: Cv; size: number; right: number; bottom: number; k?: number; on?: boolean; rim?: string;
}) {
  const g = useGame();
  const [down, setDown] = useState(false);
  const face = useMemo(() => disc(size / 4, rim, '#33262a'), [size, rim]);
  const up = () => {
    g.input.release(act);
    setDown(false);
  };
  return (
    <button
      type="button" aria-label={label} tabIndex={-1}
      className={`pointer-events-auto absolute flex touch-none items-center justify-center ${on ? '' : 'opacity-55'}`}
      style={{ width: size, height: size, right, bottom, transform: down ? 'scale(.9)' : undefined }}
      onPointerDown={(e) => {
        e.preventDefault();
        g.audio.unlock();
        g.input.press(act);
        setDown(true);
        e.currentTarget.setPointerCapture(e.pointerId);
      }}
      onPointerUp={up} onPointerCancel={up} onLostPointerCapture={up} onContextMenu={(e) => e.preventDefault()}
    >
      <img src={toURL(face)} alt="" className="px absolute inset-0 h-full w-full" />
      <Px cv={icon} className="relative" style={{ width: icon.width * k, height: icon.height * k }} />
    </button>
  );
}

export function TouchControls({ simple = false }: { simple?: boolean }) {
  useLang();
  const { art } = useGame();
  const rot = useUI((s) => s.rot);
  const loadout = useUI((s) => s.loadout);
  const melee = art.s[WEAPONS[loadout.melee ?? 'flail'].icon].base;
  const ranged = art.s[WEAPONS[loadout.ranged ?? 'xbow'].icon].base;
  // Fit whatever weapon was chosen in the armoury into the same round button (CSS pixels per sprite pixel).
  const fit = (cv: Cv, px: number) => px / Math.max(1, cv.height);
  // Two fading copies of the vessel mid-stride say "step" better than a word.
  const step = useMemo(() => {
    const c = mk(36, 28);
    const g = cx2(c);
    const s = art.s.p_side.base;
    [0.25, 0.5, 1].forEach((a, i) => {
      g.globalAlpha = a;
      g.drawImage(s, 0, 0, s.width, s.height, i * 8, 0, 18, 28);
    });
    return c;
  }, [art]);
  const ready = rot >= RITE_COST;
  return (
    <div className="pointer-events-none absolute inset-0 z-10 pb-[env(safe-area-inset-bottom)]">
      <Stick />
      <div className="absolute bottom-[max(14px,env(safe-area-inset-bottom))] right-[max(10px,env(safe-area-inset-right))]">
        <Button act="melee" label={T('btnMelee')} icon={melee} k={fit(melee, 52)} size={88} right={82} bottom={6} rim="#dca645" />
        <Button act="ranged" label={T('btnRanged')} icon={ranged} k={fit(ranged, 52)} size={88} right={0} bottom={72} rim="#dca645" />
        {!simple && <Button act="dash" label={T('btnDash')} icon={step} size={64} right={0} bottom={0} />}
        {!simple && <Button act="rite" label={T('btnRite')} icon={art.s.skullcap_s.base} size={64} right={100} bottom={106} on={ready} rim={ready ? '#c8e07c' : '#6a5752'} />}
      </div>
    </div>
  );
}
