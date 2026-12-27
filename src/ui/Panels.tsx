import { useEffect, type ReactNode } from 'react';
import portraitUrl from '../assets/bishop-portrait.png';
import { fmtT, getLang, L, saveLang, T, useLang } from '../i18n';
import { halo, toURL } from '../game/art';
import { HOURS, NUMERALS, relicById } from '../game/content';
import type { EndStats } from '../game/game';
import { BoneRule, Choice, Key, Px, Rubric, useGame, useMenu, useUI } from './bits';

const H = 'font-head text-[clamp(38px,6vh,68px)] leading-none';

function Overlay({ children, className = '' }: { children: ReactNode; className?: string }) {
  return (
    <div className={`scrim absolute inset-0 z-30 overflow-y-auto overflow-x-hidden overscroll-contain ${className}`}>
      <div className="mx-auto flex min-h-full w-full max-w-[1120px] flex-col justify-center px-5 py-[max(24px,env(safe-area-inset-top))] sm:px-10">{children}</div>
    </div>
  );
}

/* ------------------------------------------------------------ how to play */

export function HowTo({ onClose }: { onClose: () => void }) {
  useLang();
  const { art } = useGame();
  const touch = useUI((s) => s.touch);
  const [ref] = useMenu();
  useEffect(() => {
    const f = (e: KeyboardEvent) => e.code === 'Escape' && onClose();
    window.addEventListener('keydown', f);
    return () => window.removeEventListener('keydown', f);
  }, [onClose]);

  const moves: [ReactNode, string, string][] = [
    [<Key>{T('moveKey')}</Key>, T('move'), touch ? T('touchMove') : T('moveText')],
    [<Key>{T('meleeKey')}</Key>, T('btnMelee'), T('meleeText')],
    [<Key>{T('rangedKey')}</Key>, T('btnRanged'), T('rangedText')],
    [<Key>{T('stepKey')}</Key>, T('btnDash'), T('stepText')],
    [<Key>{T('riteKey')}</Key>, T('btnRite'), T('riteText')],
  ];
  const rules: [keyof typeof art.s, string, string][] = [
    ['censer', T('ashName'), T('ashText')],
    ['marrow', T('lightName'), T('lightText')],
    ['skullcap', T('rotName'), T('rotText')],
    ['rosary', T('relicsName'), T('relicsText')],
  ];

  return (
    <Overlay className="!bg-ink">
      <div ref={ref} className="enter flex flex-col gap-6">
        <h2 className={H}><Rubric>{T('howTitle')}</Rubric></h2>
        <BoneRule />
        <div className="grid gap-x-14 gap-y-8 lg:grid-cols-2">
          <dl className="grid content-start gap-4 text-[clamp(23px,3vh,31px)]">
            {moves.map(([keys, name, text]) => (
              <div key={name} className="grid grid-cols-[auto_1fr] gap-x-4">
                <dt className="font-head text-[1.25em] leading-none text-gold whitespace-nowrap">{name}</dt>
                <dd>
                  {!touch && <div className="mb-1 text-dust">{keys}</div>}
                  <div>{text}</div>
                </dd>
              </div>
            ))}
          </dl>
          <dl className="grid content-start gap-5 text-[clamp(23px,3vh,31px)]">
            {rules.map(([icon, name, text]) => (
              <div key={name} className="grid grid-cols-[84px_1fr] items-center gap-x-4">
                <div className="flex justify-center"><Px cv={art.s[icon].base} k={0.75} /></div>
                <div>
                  <dt className="font-head text-[1.25em] leading-none text-gold">{name}</dt>
                  <dd className="mt-1">{text}</dd>
                </div>
              </div>
            ))}
          </dl>
        </div>
        <Choice data-first onClick={onClose} className="self-start text-[clamp(24px,3.2vh,34px)]">{T('back')}</Choice>
      </div>
    </Overlay>
  );
}

/* ----------------------------------------------------------------- scores */

export function Scores({ onClose }: { onClose: () => void }) {
  useLang();
  const scores = useUI((s) => s.scores);
  const [ref] = useMenu();
  return (
    <Overlay className="!bg-ink">
      <div ref={ref} className="enter mx-auto flex w-full max-w-[640px] flex-col gap-6">
        <h2 className={H}><Rubric>{T('scoresTitle')}</Rubric></h2>
        <BoneRule />
        {scores.length === 0 ? (
          <p className="text-[clamp(21px,2.8vh,29px)] text-dust">{T('noScores')}</p>
        ) : (
          <table className="w-full text-left text-[clamp(21px,2.8vh,29px)]">
            <thead className="text-dust">
              <tr>
                <th className="pb-2 font-normal">{T('colScore')}</th>
                <th className="pb-2 font-normal">{T('colReached')}</th>
                <th className="pb-2 text-right font-normal">{T('colSlain')}</th>
              </tr>
            </thead>
            <tbody>
              {scores.map((s, i) => (
                <tr key={s.at} className={i ? '' : 'text-flame'}>
                  <td className="py-1 tabular-nums">{s.score.toLocaleString()}</td>
                  <td className="py-1">{s.won ? `${s.hour}, ${T('bishopSlain')}` : s.hour}</td>
                  <td className="py-1 text-right tabular-nums">{s.kills}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
        <Choice data-first onClick={onClose} className="self-start text-[clamp(24px,3.2vh,34px)]">{T('back')}</Choice>
      </div>
    </Overlay>
  );
}

/* ------------------------------------------------------------- relic niche */

export function RelicChoice() {
  useLang();
  const g = useGame();
  const { art } = g;
  const offer = useUI((s) => s.offer);
  const rot = useUI((s) => s.rot);
  const hud = useUI((s) => s.hud);
  const [ref, ready] = useMenu(480);

  useEffect(() => {
    if (!ready) return;
    const f = (e: KeyboardEvent) => {
      const i = ['Digit1', 'Digit2', 'Digit3'].indexOf(e.code);
      if (i >= 0 && offer[i]) g.chooseRelic(offer[i]);
    };
    window.addEventListener('keydown', f);
    return () => window.removeEventListener('keydown', f);
  }, [ready, offer, g]);

  const light = halo(30, [255, 160, 70], 0.75);
  return (
    <Overlay>
      <div ref={ref} className="enter flex flex-col items-center gap-[2.4vh]">
        <h2 className={`${H} text-center`}><Rubric>{T('takeRelic')}</Rubric></h2>
        <div className="grid w-full gap-x-8 gap-y-3 sm:grid-cols-3">
          {offer.map((id) => {
            const r = relicById(id);
            const after = Math.min(100, rot + r.rot);
            const icon = art.s[id].base;
            return (
              <button
                key={id}
                type="button"
                disabled={!ready}
                onClick={() => g.chooseRelic(id)}
                className="niche flex items-center gap-4 text-left sm:flex-col sm:gap-2 sm:text-center"
              >
                <span className="relative shrink-0 max-sm:[zoom:0.82]">
                  <Px cv={art.arch} k={1.5} />
                  <img
                    src={toURL(light)} alt="" className="glow px absolute left-1/2 top-[58%] max-w-none -translate-x-1/2 -translate-y-1/2"
                    style={{ width: 60 * hud * 1.5, height: 60 * hud * 1.5, mixBlendMode: 'screen' }}
                  />
                  <Px cv={icon} k={1.5} className="absolute bottom-[7%] left-1/2 -translate-x-1/2" />
                </span>
                <span className="flex flex-col gap-1 sm:items-center">
                  <span className="font-head text-[clamp(25px,3.5vh,38px)] leading-[0.95] text-bone">{L(r.name)}</span>
                  <span className="max-w-[17em] text-[clamp(20px,2.6vh,27px)]">{L(r.text)}</span>
                  <span className={`text-[clamp(20px,2.4vh,25px)] ${after >= 70 ? 'text-rubric' : 'text-rot'}`}>
                    {fmtT('corruptionFromTo', { a: rot, b: after })}
                  </span>
                </span>
              </button>
            );
          })}
        </div>
        <Choice disabled={!ready} onClick={() => g.chooseRelic(null)} className="text-[clamp(21px,2.7vh,28px)]">
          {T('leaveRelics')}
        </Choice>
      </div>
    </Overlay>
  );
}

/* ----------------------------------------------------------------- chapel */

export function Chapel() {
  useLang();
  const g = useGame();
  const { art } = g;
  const relics = useUI((s) => s.relics);
  const rot = useUI((s) => s.rot);
  const hp = useUI((s) => s.hp);
  const maxHp = useUI((s) => s.maxHp);
  const [ref, ready] = useMenu(480);
  const first = relics[0] ? relicById(relics[0]) : null;

  const rows: { act: 'confess' | 'kindle' | 'give'; icon: string; name: string; text: string; off: boolean }[] = [
    { act: 'confess', icon: 'sacrum', name: T('confess'), text: fmtT('confessText', { a: rot, b: Math.max(0, rot - 60) }), off: rot < 1 },
    { act: 'kindle', icon: 'marrow', name: T('kindle'), text: hp < maxHp ? T('kindleText') : T('kindleFull'), off: hp >= maxHp },
    {
      act: 'give', icon: relics[0] ?? 'rosary', name: T('giveBack'), off: !first,
      text: first ? fmtT('giveBackText', { name: L(first.name) }) : T('giveBackNone'),
    },
  ];
  return (
    <Overlay>
      <div ref={ref} className="enter mx-auto flex w-full max-w-[720px] flex-col gap-[2.4vh]">
        <h2 className={H}><Rubric>{T('kneelOnce')}</Rubric></h2>
        <BoneRule />
        {rows.map((r) => (
          <button
            key={r.act} type="button" disabled={!ready || r.off} onClick={() => g.chapel(r.act)}
            className={`niche flex items-center gap-5 py-1 text-left ${r.off ? 'opacity-50' : ''}`}
          >
            <span className="flex w-24 shrink-0 justify-center"><Px cv={art.s[r.icon].base} k={0.9} /></span>
            <span>
              <span className="font-head block text-[clamp(30px,4.2vh,44px)] leading-none">{r.name}</span>
              <span className="mt-1 block text-[clamp(21px,2.7vh,28px)] text-dust">{r.text}</span>
            </span>
          </button>
        ))}
        <Choice disabled={!ready} onClick={() => g.chapel(null)} className="text-[clamp(21px,2.7vh,28px)]">{T('walkOn')}</Choice>
      </div>
    </Overlay>
  );
}

/* -------------------------------------------------------------- hour card */

export function HourCard() {
  useLang();
  const g = useGame();
  const hour = useUI((s) => s.hour);
  const loop = useUI((s) => s.loop);
  const touch = useUI((s) => s.touch);
  const h = HOURS[hour];
  useEffect(() => {
    const t0 = performance.now();
    const f = (e: KeyboardEvent) => {
      if (performance.now() - t0 > 500 && !e.repeat) g.begin();
    };
    window.addEventListener('keydown', f);
    return () => window.removeEventListener('keydown', f);
  }, [g]);
  return (
    <button type="button" onClick={() => g.begin()} className="absolute inset-0 z-30 flex w-full cursor-default flex-col items-center justify-center gap-[2.2vh] bg-ink px-6 text-center">
      <span className="gutter text-[clamp(22px,3vh,32px)] text-dust">
        {loop > 0 ? fmtT('nightHour', { loop: NUMERALS[loop] ?? loop + 1, n: NUMERALS[hour] }) : fmtT('hourOf', { n: NUMERALS[hour] })}
      </span>
      <span
        className="font-title gutter max-w-full whitespace-nowrap leading-[0.85]"
        style={{ fontSize: `min(${Math.min(24, 96 / Math.max(4, L(h.name).length))}vw, 24vh)` }}
      >
        <Rubric>{L(h.name)}</Rubric>
      </span>
      <span className="gutter text-[clamp(28px,4.2vh,46px)] leading-none text-gold">{L(h.place)}</span>
      <span className="enter mt-[2vh] max-w-[24em] text-[clamp(23px,3.2vh,34px)]" style={{ animationDelay: '.5s' }}>{L(h.line)}</span>
      <span className="enter mt-[4vh] text-[clamp(19px,2.3vh,24px)] text-dust" style={{ animationDelay: '1.3s' }}>{touch ? T('tapToGoIn') : T('pressAnyKey')}</span>
    </button>
  );
}

/* -------------------------------------------------------------- boss card */

export function BossCard() {
  useLang();
  const card = useUI((s) => s.card);
  if (!card) return null;
  return (
    <div className="pointer-events-none absolute inset-0 z-20 overflow-hidden" role="status">
      {card.portrait && (
        <div className="slide absolute inset-y-0 right-0 flex w-full items-center justify-end">
          <img
            src={portraitUrl} alt="" className="px h-full w-auto max-w-none object-cover"
            style={{ maskImage: 'linear-gradient(90deg, #0000 4%, #000 34%)', WebkitMaskImage: 'linear-gradient(90deg, #0000 4%, #000 34%)' }}
          />
        </div>
      )}
      <div className="slide absolute inset-x-0 bottom-[7%] bg-ink/85 px-[6vw] py-[2.6vh]">
        <p className="font-title text-[min(13vw,13vh)] leading-[0.9]"><Rubric>{card.title}</Rubric></p>
        <p className="mt-1 text-[clamp(22px,3vh,32px)] text-dust">{card.sub}</p>
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------ pause */

export function Pause({ onHow }: { onHow: () => void }) {
  useLang();
  const g = useGame();
  const muted = useUI((s) => s.muted);
  const shake = useUI((s) => s.shake);
  const fog = useUI((s) => s.fog);
  const [ref] = useMenu();
  const row = 'text-[clamp(26px,3.8vh,40px)]';
  const lang = getLang();
  return (
    <Overlay>
      <div ref={ref} className="enter mx-auto flex w-full max-w-[460px] flex-col gap-2">
        <h2 className={H}><Rubric>{T('paused')}</Rubric></h2>
        <BoneRule className="my-3" />
        <Choice data-first onClick={() => g.togglePause()} className={row}>{T('resume')}</Choice>
        <Choice onClick={onHow} className={row}>{T('how')}</Choice>
        <Choice onClick={() => g.toggleMute()} className={row}>{muted ? T('soundOff') : T('soundOn')}</Choice>
        <Choice onClick={() => g.toggleShake()} className={row}>{shake ? T('shakeOn') : T('shakeOff')}</Choice>
        <Choice onClick={() => g.toggleFog()} className={row}>{fog ? T('fogOff') : T('fogOn')}</Choice>
        <Choice onClick={() => saveLang(lang === 'ru' ? 'en' : 'ru')} className={row}>
          {`${T('lang')}: ${lang === 'ru' ? 'English' : 'Русский'}`}
        </Choice>
        <Choice onClick={() => g.toTitle()} className={row}>{T('abandon')}</Choice>
      </div>
    </Overlay>
  );
}

/* -------------------------------------------------------------------- end */

const clock = (s: number) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

function Stats({ end }: { end: EndStats }) {
  useLang();
  const { art } = useGame();
  return (
    <>
      <p className="text-[clamp(56px,10vh,112px)] leading-[0.9] tabular-nums text-flame">
        {end.score.toLocaleString()}
        <span className="ml-3 text-[0.3em] text-dust">{end.best ? T('bestNight') : T('points')}</span>
      </p>
      <dl className="flex flex-wrap gap-x-9 gap-y-1 text-[clamp(22px,2.9vh,31px)]">
        {([[T('reached'), end.hour], [T('slainStat'), end.kills], [T('tollsStat'), end.tolls], [T('timeStat'), clock(end.time)]] as const).map(([k, v]) => (
          <div key={k} className="flex gap-2">
            <dt className="text-dust">{k}</dt>
            <dd className="tabular-nums">{v}</dd>
          </div>
        ))}
      </dl>
      {end.relics.length > 0 && (
        <ul className="flex flex-wrap items-center gap-3" aria-label={T('ariaRelics')}>
          {end.relics.map((id, i) => <li key={i}><Px cv={art.s[`${id}_s`].base} alt={L(relicById(id).name)} /></li>)}
        </ul>
      )}
    </>
  );
}

export function End() {
  useLang();
  const g = useGame();
  const end = useUI((s) => s.end);
  const won = useUI((s) => s.mode) === 'won';
  const hour = useUI((s) => s.hour);
  const [ref, ready] = useMenu(500);
  if (!end) return null;
  const big = 'font-head text-[clamp(36px,5.4vh,60px)] !text-bone';
  const small = 'text-[clamp(24px,3.2vh,34px)]';
  const title = won ? T('laudsSung') : T('cameApart');
  return (
    <Overlay className={won ? '!bg-ink/70' : ''}>
      <div ref={ref} className="enter flex flex-col gap-[2.6vh]">
        <div>
          <h2
            className="font-title leading-[0.86]"
            style={{ fontSize: `min(${Math.min(17, 100 / Math.max(5, title.length))}vw, 17vh)` }}
          >
            <Rubric>{title}</Rubric>
          </h2>
          <p className="mt-[1.6vh] text-[clamp(22px,3vh,32px)] text-dust">
            {won ? T('wonSub') : fmtT('deadSub', { hour: L(HOURS[hour].name) })}
          </p>
        </div>
        <BoneRule />
        <Stats end={end} />
        <div className="flex flex-wrap items-center gap-x-8 gap-y-1">
          {won ? (
            <>
              <Choice data-first disabled={!ready} onClick={() => g.descend()} className={big} wick={1.3}>{T('goDownAgain')}</Choice>
              <span className="max-w-[17em] text-[clamp(20px,2.5vh,26px)] text-dust">{T('goDownAgainNote')}</span>
            </>
          ) : (
            <Choice data-first disabled={!ready} onClick={() => g.toHub(0)} className={big} wick={1.3}>{T('riseAgain')}</Choice>
          )}
          <Choice disabled={!ready} onClick={() => g.toTitle()} className={small}>{T('titleScreen')}</Choice>
        </div>
      </div>
    </Overlay>
  );
}
