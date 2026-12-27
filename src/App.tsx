import { useEffect, useRef, useState, type PointerEvent } from 'react';
import { T, useLang } from './i18n';
import { toURL } from './game/art';
import { Game } from './game/game';
import { GameContext, useGame, useUI } from './ui/bits';
import { Hud } from './ui/Hud';
import { HubAltar, HubBar } from './ui/Hub';
import { BossCard, Chapel, End, HourCard, HowTo, Pause, RelicChoice } from './ui/Panels';
import { Title } from './ui/Title';
import { TouchControls } from './ui/Touch';

function useOrientation() {
  const get = () => window.innerHeight > window.innerWidth;
  const [portrait, setPortrait] = useState(get);
  useEffect(() => {
    const f = () => setPortrait(get());
    window.addEventListener('resize', f);
    return () => window.removeEventListener('resize', f);
  }, []);
  return portrait;
}

function Shell() {
  useLang();
  const g = useGame();
  const mode = useUI((s) => s.mode);
  const touch = useUI((s) => s.touch);
  const broken = useUI((s) => s.broken);
  const hubRoom = useUI((s) => s.hubRoom);
  const portrait = useOrientation();
  const stage = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const [how, setHow] = useState(false);
  const inHub = hubRoom && mode === 'play';

  useEffect(() => {
    void g.start(canvas.current!);
    if (import.meta.env.DEV) (window as unknown as { game: Game }).game = g;
    return () => g.dispose();
  }, [g]);

  useEffect(() => {
    const el = stage.current!;
    const fit = () => {
      const r = el.getBoundingClientRect();
      g.resize(r.width, r.height, window.devicePixelRatio || 1);
    };
    fit();
    const ro = new ResizeObserver(fit);
    ro.observe(el);
    return () => ro.disconnect();
  }, [g]);

  useEffect(() => {
    if (mode !== 'pause') setHow(false);
  }, [mode]);

  const inRun = mode !== 'boot' && mode !== 'title';
  const pad = touch && portrait && inRun;

  // The mouse is optional: aim with the pointer, left for the melee weapon, right for the ranged one.
  const aim = (e: PointerEvent, press?: boolean) => {
    if (e.pointerType !== 'mouse') return;
    const r = stage.current!.getBoundingClientRect();
    if (press || g.input.held('melee') || g.input.held('ranged')) {
      g.input.mouse = { x: e.clientX - r.left, y: e.clientY - r.top, until: performance.now() + 700 };
    }
  };

  return (
    <main
      className="fixed inset-0 overflow-hidden bg-ink"
      onPointerDownCapture={(e) => {
        g.audio.unlock();
        if (e.pointerType === 'touch' && !touch) g.store.set({ touch: true });
      }}
      onContextMenu={(e) => e.preventDefault()}
    >
      <div
        ref={stage}
        className="absolute inset-x-0 top-0 overflow-hidden"
        style={{ height: pad ? 'calc(100% - clamp(232px, 33svh, 320px))' : '100%' }}
        onPointerDown={(e) => {
          if (e.pointerType !== 'mouse' || mode !== 'play') return;
          e.currentTarget.setPointerCapture(e.pointerId);
          aim(e, true);
          g.input.press(e.button === 2 ? 'ranged' : 'melee');
        }}
        onPointerMove={(e) => aim(e)}
        onPointerUp={(e) => e.pointerType === 'mouse' && g.input.release(e.button === 2 ? 'ranged' : 'melee')}
        onPointerCancel={() => {
          g.input.release('melee');
          g.input.release('ranged');
        }}
      >
        <canvas ref={canvas} className="px absolute left-0 top-0 max-w-none will-change-transform" aria-label={T('gameView')} role="img" />
        {(mode === 'play' || mode === 'relic' || mode === 'chapel') && !hubRoom && <Hud />}
        <BossCard />
        {touch && !portrait && mode === 'play' && <TouchControls simple={hubRoom} />}
      </div>

      {pad && (
        <div
          className="absolute inset-x-0 bottom-0 border-t-4 border-[#4a3b36]"
          style={{ height: 'clamp(232px, 33svh, 320px)', backgroundImage: `url(${toURL(g.art.brick)})`, backgroundSize: '128px 192px', imageRendering: 'pixelated' }}
        >
          {mode === 'play' && <TouchControls simple={hubRoom} />}
        </div>
      )}

      {inHub && <HubBar pad={pad} />}

      {broken && (
        <p className="absolute inset-0 flex items-center justify-center px-8 text-center text-[clamp(22px,3.2vh,34px)]">
          {T('broken')}
        </p>
      )}
      {mode === 'title' && <Title />}
      {mode === 'hour' && <HourCard />}
      {mode === 'relic' && <RelicChoice />}
      {mode === 'chapel' && <Chapel />}
      {mode === 'altar' && <HubAltar />}
      {mode === 'pause' && (how ? <HowTo onClose={() => setHow(false)} /> : <Pause onHow={() => setHow(true)} />)}
      {(mode === 'dead' || mode === 'won') && <End />}
    </main>
  );
}

export default function App() {
  const [game] = useState(() => new Game());
  return (
    <GameContext.Provider value={game}>
      <Shell />
    </GameContext.Provider>
  );
}
