import { createContext, useContext, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import type { ButtonHTMLAttributes, CSSProperties, ReactNode, RefObject } from 'react';
import { toURL, type Cv } from '../game/art';
import type { Game, UI } from '../game/game';

export const GameContext = createContext<Game>(null as unknown as Game);
export const useGame = () => useContext(GameContext);

export function useUI<T>(select: (s: UI) => T): T {
  const g = useGame();
  return useSyncExternalStore(g.store.subscribe, () => select(g.store.get()));
}

/** A sprite in the interface, always scaled on the interface pixel grid. */
export function Px({ cv, k = 1, className = '', style, alt = '' }: { cv: Cv; k?: number; className?: string; style?: CSSProperties; alt?: string }) {
  const h = useUI((s) => s.hud) * k;
  return <img src={toURL(cv)} alt={alt} draggable={false} className={`px block max-w-none ${className}`} style={{ width: cv.width * h, height: cv.height * h, ...style }} />;
}

export function Flame({ k = 1, delay = 0, className = '', style }: { k?: number; delay?: number; className?: string; style?: CSSProperties }) {
  const { art } = useGame();
  const h = useUI((s) => s.hud) * k;
  return (
    <span
      aria-hidden
      className={`flame block shrink-0 ${className}`}
      style={{
        width: 7 * h, height: 10 * h, backgroundImage: `url(${toURL(art.flameStrip)})`, backgroundSize: `${21 * h}px ${10 * h}px`,
        '--strip': `${21 * h}px`, animationDelay: `${-delay}s`, ...style,
      } as CSSProperties}
    />
  );
}

/** Headings follow the manuscript habit of painting the first letter red. */
export function Rubric({ children }: { children: string }) {
  return (
    <>
      <span className="text-rubric">{children[0]}</span>
      {children.slice(1)}
    </>
  );
}

export function BoneRule({ className = '' }: { className?: string }) {
  const { art } = useGame();
  const h = useUI((s) => s.hud);
  const u = `${h}px`;
  return (
    <div aria-hidden className={`flex items-stretch ${className}`} style={{ height: 8 * h }}>
      <Px cv={art.ruleEnd} />
      <div
        className="flex-1"
        style={{ background: `linear-gradient(#0000 calc(${u}*3), #f0e4c0 0 calc(${u}*4), #c8b288 0 calc(${u}*5), #937b58 0 calc(${u}*6), #0000 0)` }}
      />
      <Px cv={art.ruleEnd} style={{ transform: 'scaleX(-1)' }} />
    </div>
  );
}

/** Boss health: marrow inside a long bone. */
export function BoneBar({ frac, label }: { frac: number; label: string }) {
  const { art } = useGame();
  const h = useUI((s) => s.hud);
  const u = (n: number) => `${n * h}px`;
  return (
    <div role="meter" aria-label={label} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(frac * 100)} className="flex w-full" style={{ height: 14 * h }}>
      <Px cv={art.boneEnd} />
      <div
        className="relative flex-1"
        style={{
          background: `linear-gradient(#0000 ${u(3)}, #c8b288 0 ${u(4)}, #f0e4c0 0 ${u(5)}, #1c1416 0 ${u(9)}, #c8b288 0 ${u(10)}, #937b58 0 ${u(11)}, #0000 0)`,
        }}
      >
        <div
          className="absolute left-0"
          style={{
            top: u(5), height: u(4), width: `${frac * 100}%`,
            background: `linear-gradient(#e5573a ${u(1)}, #b32a2b 0 ${u(3)}, #73171f 0)`,
          }}
        />
      </div>
      <Px cv={art.boneEnd} style={{ transform: 'scaleX(-1)' }} />
    </div>
  );
}

export function Choice({ children, className = '', wick = 1, ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { children: ReactNode; wick?: number }) {
  return (
    <button type="button" className={`choice flex min-h-11 items-center gap-3 ${className}`} {...rest}>
      <span className="wick -mt-1">
        <Flame k={wick} />
      </span>
      <span>{children}</span>
    </button>
  );
}

export function Key({ children }: { children: string }) {
  return (
    <kbd className="inline-block min-w-[1.6em] border-2 border-b-4 border-[#6f5d4c] bg-soot px-1.5 text-center font-body leading-[1.25] text-bone not-italic">
      {children}
    </kbd>
  );
}

/**
 * Overlays open mid-fight, so they ignore input for a moment, then take focus.
 * Arrow keys and WASD walk between the buttons.
 */
export function useMenu(delay = 0): [RefObject<HTMLDivElement | null>, boolean] {
  const ref = useRef<HTMLDivElement>(null);
  const [ready, setReady] = useState(delay === 0);
  useEffect(() => {
    if (!delay) return;
    const t = window.setTimeout(() => setReady(true), delay);
    return () => window.clearTimeout(t);
  }, [delay]);
  useEffect(() => {
    if (!ready) return;
    const root = ref.current;
    if (!root) return;
    const items = () => [...root.querySelectorAll<HTMLButtonElement>('button:not(:disabled)')];
    const first = () => root.querySelector<HTMLButtonElement>('[data-first]:not(:disabled)') ?? items()[0];
    // Embedded in another page, wait for the player to touch the frame before taking focus.
    if (window.top === window.self || navigator.userActivation?.hasBeenActive) first()?.focus({ preventScroll: true });
    const onKey = (e: KeyboardEvent) => {
      if ((e.code === 'Enter' || e.code === 'Space') && !e.repeat && !root.contains(document.activeElement)) {
        e.preventDefault();
        first()?.click();
        return;
      }
      const step = { ArrowDown: 1, ArrowRight: 1, KeyS: 1, KeyD: 1, ArrowUp: -1, ArrowLeft: -1, KeyW: -1, KeyA: -1 }[e.code];
      if (!step) return;
      const list = items();
      if (!list.length) return;
      e.preventDefault();
      const i = list.indexOf(document.activeElement as HTMLButtonElement);
      list[(i + step + list.length) % list.length].focus();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [ready]);
  return [ref, ready];
}
