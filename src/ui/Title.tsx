import { useEffect, useRef, useState } from 'react';
import tallUrl from '../assets/title-tall.png';
import wideUrl from '../assets/title-wide.png';
import { getLang, L, saveLang, T, useLang } from '../i18n';
import { cx2, halo } from '../game/art';
import { HOURS } from '../game/content';
import { rand } from '../game/core';
import { Choice, Rubric, useGame, useMenu, useUI } from './bits';
import { HowTo, Scores } from './Panels';

interface Scene {
  url: string;
  w: number;
  h: number;
  flames: [number, number][];
  censer: [number, number];
  ember: [number, number];
}

const WIDE: Scene = {
  url: wideUrl, w: 320, h: 180, censer: [263, 118], ember: [237, 88],
  flames: [
    [193, 132], [185, 141], [198, 140], [191, 145], [176, 146], [187, 153], [165, 154], [146, 159], [157, 160], [174, 162], [140, 165],
    [284, 134], [277, 141], [292, 138], [287, 146], [270, 154], [297, 157], [279, 163], [290, 164], [306, 166], [259, 167],
  ],
};
const TALL: Scene = {
  url: tallUrl, w: 180, h: 320, censer: [71, 222], ember: [90, 204],
  flames: [
    [39, 238], [48, 237], [55, 236], [47, 241], [34, 246], [40, 249], [57, 247], [51, 252], [45, 258],
    [120, 235], [126, 235], [133, 236], [129, 239], [141, 240], [135, 242], [145, 242], [138, 247], [122, 249], [128, 253], [140, 260],
  ],
};

/** The key art, with its candles, ember and smoke kept alive. */
function TitleArt() {
  const { art } = useGame();
  const ref = useRef<HTMLCanvasElement>(null);
  const [tall, setTall] = useState(() => window.innerWidth / window.innerHeight < 0.85);

  useEffect(() => {
    const f = () => setTall(window.innerWidth / window.innerHeight < 0.85);
    window.addEventListener('resize', f);
    return () => window.removeEventListener('resize', f);
  }, []);

  useEffect(() => {
    const s = tall ? TALL : WIDE;
    const cv = ref.current!;
    cv.width = s.w;
    cv.height = s.h;
    const c = cx2(cv);
    const img = new Image();
    img.src = s.url;
    const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    let raf = 0;
    let last = 0;
    const embers = Array.from({ length: 18 }, () => ({ x: 0, y: 0, t: rand(0, 3), life: 3, d: 0 }));
    const smoke = Array.from({ length: 7 }, (_, i) => ({ t: i * 0.42, d: rand(-1, 1) }));
    const draw = (ts: number) => {
      raf = requestAnimationFrame(draw);
      const dt = Math.min(0.1, (ts - last) / 1000);
      if (dt < 1 / 32) return;
      last = ts;
      const t = ts / 1000;
      c.globalCompositeOperation = 'source-over';
      c.globalAlpha = 1;
      c.drawImage(img, 0, 0);
      c.fillStyle = '#0b0809';
      c.globalAlpha = 0.07 + 0.05 * Math.sin(t * 2.1) + 0.03 * Math.sin(t * 7.3);
      c.fillRect(0, 0, s.w, s.h);
      for (const q of smoke) {
        q.t += dt * 0.42;
        if (q.t > 3) {
          q.t = 0;
          q.d = rand(-1, 1);
        }
        const k = q.t / 3;
        const p = art.puffs[0][Math.min(4, 1 + Math.floor(k * 4))];
        c.globalAlpha = 0.34 * (1 - k);
        c.drawImage(p, Math.round(s.censer[0] + Math.sin(t + q.t * 3) * 3 * k + q.d * 5 * k - p.width / 2), Math.round(s.censer[1] - k * 54 - p.height / 2));
      }
      c.globalCompositeOperation = 'lighter';
      s.flames.forEach(([x, y], i) => {
        c.globalAlpha = 0.34 + 0.2 * Math.sin(t * 8 + i * 2.7) + 0.12 * Math.sin(t * 19 + i);
        c.drawImage(halo(i % 3 ? 11 : 15, [255, 150, 60], 0.5), x - (i % 3 ? 11 : 15), y - (i % 3 ? 11 : 15));
      });
      c.globalAlpha = 0.4 + 0.2 * Math.sin(t * 1.7);
      c.drawImage(halo(18, [255, 110, 40], 0.6), s.ember[0] - 18, s.ember[1] - 18);
      c.globalCompositeOperation = 'source-over';
      for (const e of embers) {
        e.t += dt;
        if (e.t > e.life) {
          const [x, y] = s.flames[(Math.random() * s.flames.length) | 0];
          e.x = x;
          e.y = y;
          e.t = 0;
          e.life = rand(1.4, 3.4);
          e.d = rand(-4, 4);
        }
        if (!e.x) continue;
        const k = e.t / e.life;
        c.globalAlpha = 1 - k;
        c.fillStyle = k < 0.4 ? '#ffd08a' : '#d84a1b';
        c.fillRect(Math.round(e.x + e.d * k + Math.sin(t * 2 + e.d) * 2), Math.round(e.y - k * 46), 1, 1);
      }
      if (still) cancelAnimationFrame(raf);
    };
    void img.decode().then(() => {
      raf = requestAnimationFrame(draw);
    });
    return () => cancelAnimationFrame(raf);
  }, [art, tall]);

  return <canvas ref={ref} aria-hidden className="px absolute inset-0 h-full w-full object-cover" style={{ objectPosition: tall ? '50% 62%' : '82% 78%' }} />;
}

export function Title() {
  useLang();
  const g = useGame();
  const unlocked = useUI((s) => s.unlocked);
  const muted = useUI((s) => s.muted);
  const scores = useUI((s) => s.scores);
  const [from, setFrom] = useState(0);
  const [panel, setPanel] = useState<'how' | 'scores' | null>(null);
  const lang = getLang();

  if (panel === 'how') return <HowTo onClose={() => setPanel(null)} />;
  if (panel === 'scores') return <Scores onClose={() => setPanel(null)} />;

  return (
    <div className="absolute inset-0 overflow-hidden">
      <TitleArt />
      <TitleMenu
        from={from} setFrom={setFrom} unlocked={unlocked} muted={muted} hasScores={scores.length > 0} open={setPanel}
        begin={() => g.toHub(from)} mute={() => { g.audio.unlock(); g.toggleMute(); }}
        langLabel={`${T('lang')}: ${lang === 'ru' ? 'English' : 'Русский'}`}
        switchLang={() => saveLang(lang === 'ru' ? 'en' : 'ru')}
      />
    </div>
  );
}

function TitleMenu(p: {
  from: number; setFrom: (n: number) => void; unlocked: number; muted: boolean; hasScores: boolean;
  open: (v: 'how' | 'scores') => void; begin: () => void; mute: () => void; langLabel: string; switchLang: () => void;
}) {
  const [ref] = useMenu();
  return (
    <div
      ref={ref}
      className="absolute inset-0 flex flex-col justify-between px-[max(6vw,env(safe-area-inset-left))] pt-[max(5vh,env(safe-area-inset-top))] pb-[max(4vh,env(safe-area-inset-bottom))] landscape:justify-center landscape:gap-[4vh]"
    >
      <header className="gutter portrait:text-center">
        <h1
          className="font-title inked text-[min(26vw,15vh)] leading-[0.82] landscape:text-[min(13.5vw,25vh)]"
          aria-label="Marrow Vespers"
        >
          <Rubric>Marrow</Rubric>
          <br />
          <Rubric>Vespers</Rubric>
        </h1>
        <p className="inked mt-[2vh] max-w-[23em] text-[clamp(20px,2.7vh,32px)] text-dust portrait:mx-auto">
          {T('tagline')}
        </p>
      </header>

      <nav className="gutter flex flex-col items-start portrait:items-center" aria-label={T('menuAria')}>
        <Choice data-first onClick={p.begin} wick={1.5} className="font-head inked text-[clamp(44px,7vh,84px)] !text-bone">
          {T('begin')}
        </Choice>
        {p.unlocked > 0 && (
          <div className="inked mb-2 flex flex-wrap items-center gap-x-4 text-[clamp(20px,2.6vh,28px)] portrait:justify-center" role="group" aria-label={T('startFrom')}>
            <span className="text-dust">{T('startFrom')}</span>
            {HOURS.slice(0, p.unlocked + 1).map((h, i) => (
              <button
                key={h.name.en}
                type="button"
                aria-pressed={p.from === i}
                onClick={() => p.setFrom(i)}
                className={`min-h-11 ${p.from === i ? 'text-flame' : 'text-dust hover:text-bone'}`}
              >
                {L(h.name)}
              </button>
            ))}
          </div>
        )}
        <div className="flex flex-wrap items-center gap-x-2 text-[clamp(22px,3vh,32px)] portrait:justify-center">
          <Choice onClick={() => p.open('how')} className="inked">{T('how')}</Choice>
          {p.hasScores && <Choice onClick={() => p.open('scores')} className="inked">{T('scores')}</Choice>}
          <Choice onClick={p.mute} className="inked">{p.muted ? T('soundOff') : T('soundOn')}</Choice>
          <Choice onClick={p.switchLang} className="inked">{p.langLabel}</Choice>
        </div>
      </nav>
    </div>
  );
}
