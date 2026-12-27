import { fmtT, L, T, useLang } from '../i18n';
import { HOURS, NUMERALS, RITE_COST, ROT_PERIL, WEAPONS, relicById } from '../game/content';
import type { MapCell } from '../game/game';
import { BoneBar, Flame, Key, Px, Rubric, useGame, useUI } from './bits';

/** Life is a row of votive candles. */
function Life() {
  useLang();
  const { art } = useGame();
  const hp = useUI((s) => s.hp);
  const max = useUI((s) => s.maxHp);
  const h = useUI((s) => s.hud);
  return (
    <div role="meter" aria-label={T('ariaLife')} aria-valuemin={0} aria-valuemax={max} aria-valuenow={hp} className="flex" style={{ gap: h, paddingTop: 8 * h }}>
      {Array.from({ length: max }, (_, i) => {
        const lit = i < hp;
        return (
          <span key={i} className="relative">
            <Px cv={lit ? art.candle : art.candleOut} />
            {lit ? (
              <Flame delay={i * 0.13} className="absolute" style={{ left: 2 * h, top: -8 * h }} />
            ) : (
              <Px cv={art.puffs[0][1]} className="smoke absolute" style={{ left: 0, top: -9 * h }} />
            )}
          </span>
        );
      })}
    </div>
  );
}

/** Corruption climbs a spine. The ticks mark where the rite is ready and where wounds count twice. */
function Spine() {
  useLang();
  const { art } = useGame();
  const rot = useUI((s) => s.rot);
  const lit = useUI((s) => s.lit);
  const h = useUI((s) => s.hud);
  const nudge = useUI((s) => s.nudge);
  const touch = useUI((s) => s.touch);
  const width = art.vert.width * h;
  const peril = rot >= ROT_PERIL;
  return (
    <div>
      <div
        key={nudge} role="meter" aria-label={T('ariaRot')} aria-valuemin={0} aria-valuemax={100} aria-valuenow={rot}
        className={`relative ${nudge ? 'refuse' : ''}`} style={{ width, height: 16 * h }}
      >
        <Px cv={art.vertOff} />
        <div className="absolute inset-0 overflow-hidden" style={{ width: `${rot}%` }}><Px cv={art.vert} /></div>
        {[RITE_COST, ROT_PERIL].map((m, i) => (
          <span key={m} aria-hidden className="absolute" style={{ left: `${m}%`, top: 16 * h, width: 2 * h, height: 4 * h, background: i ? '#d3392f' : '#a9c865' }} />
        ))}
      </div>
      <p className="inked flex items-center gap-2 text-[clamp(20px,2.7vh,29px)]" style={{ marginTop: 5 * h }}>
        <span className={peril ? 'text-rubric' : 'text-rot'}>{T('corruption')} {rot}</span>
        {lit !== null && <span className={lit ? 'text-flame' : 'text-dust'}>{lit ? T('inLight') : T('inDark')}</span>}
        {!touch && rot >= RITE_COST && <span className="text-rot">{T('riteHint')}</span>}
      </p>
    </div>
  );
}

const TINT: Record<MapCell['kind'], string> = { hub: '#94806c', start: '#94806c', combat: '#94806c', relic: '#dca645', chapel: '#efe3c0', warden: '#d3392f', boss: '#d3392f' };

/** The hour seen from the same corner as the rooms: north runs up and to the right. */
function FloorMap() {
  useLang();
  const map = useUI((s) => s.map);
  const h = useUI((s) => s.hud);
  if (!map.length) return null;
  const at = (c: MapCell) => [(c.gx - c.gy) * 13, (c.gx + c.gy) * 6.5];
  const xs = map.map((c) => at(c)[0]);
  const ys = map.map((c) => at(c)[1]);
  const [x0, y0] = [Math.min(...xs) - 12, Math.min(...ys) - 7];
  const [W, H] = [Math.max(...xs) + 12 - x0, Math.max(...ys) + 7 - y0];
  const step = { n: [6.5, -3.25], s: [-6.5, 3.25], e: [6.5, 3.25], w: [-6.5, -3.25] } as const;
  return (
    <svg width={W * h * 1.5} height={H * h * 1.5} viewBox={`${x0} ${y0} ${W} ${H}`} role="img" aria-label={T('mapLabel')}>
      {map.filter((c) => c.state !== 'known').flatMap((c) => c.links.map((d) => {
        const [x, y] = at(c);
        return <line key={`${c.id}${d}`} x1={x} y1={y} x2={x + step[d][0]} y2={y + step[d][1]} stroke="#6a5752" strokeWidth={1.4} />;
      }))}
      {map.map((c) => {
        const [x, y] = at(c);
        const plain = c.kind === 'combat' || c.kind === 'start';
        const col = TINT[c.kind];
        const [mx, my] = [Math.round(x), Math.round(y)];
        return (
          <g key={c.id}>
            <path d={`M${x} ${y - 5.5}l11 5.5l-11 5.5l-11 -5.5z`} fill={c.state === 'known' ? '#1b1416' : plain ? '#6a5752' : '#33262a'} stroke={c.state === 'here' ? '#ffb14a' : '#0b0809'} strokeWidth={1.5} />
            <g shapeRendering="crispEdges" fill={col}>
              {c.kind === 'relic' && <path d={`M${mx - 1} ${my - 3}h2v1h1v1h1v2h-1v1h-1v1h-2v-1h-1v-1h-1v-2h1v-1h1z`} />}
              {c.kind === 'chapel' && <path d={`M${mx - 1} ${my - 4}h2v2h2v2h-2v4h-2v-4h-2v-2h2z`} />}
              {(c.kind === 'warden' || c.kind === 'boss') && <path d={`M${mx - 3} ${my - 3}h6v4h-1v2h-1v-1h-2v1h-1v-2h-1z`} />}
            </g>
          </g>
        );
      })}
    </svg>
  );
}

function Tutorial() {
  useLang();
  const tut = useUI((s) => s.tut);
  const loadout = useUI((s) => s.loadout);
  const touch = useUI((s) => s.touch);
  const { art } = useGame();
  if (!tut || (tut.move && tut.melee && tut.ranged && tut.dash)) return null;
  const meleeIcon = art.s[WEAPONS[loadout.melee ?? 'flail'].icon].base;
  const rangedIcon = art.s[WEAPONS[loadout.ranged ?? 'xbow'].icon].base;
  if (touch) {
    const [icon, text] = !tut.move
      ? [null, T('touchMove')]
      : !tut.melee
        ? [meleeIcon, T('touchMelee')]
        : !tut.ranged
          ? [rangedIcon, T('touchRanged')]
          : [null, T('touchDash')];
    return (
      <p key={text} className="enter inked absolute inset-x-3 bottom-2 flex items-center justify-center gap-3 text-center text-[clamp(21px,2.8vh,28px)]">
        {icon && <Px cv={icon} />}
        {text}
      </p>
    );
  }
  const rows: [boolean, string, string][] = [
    [tut.move, 'WASD', T('tutMove')],
    [tut.melee, 'J', T('tutMelee')],
    [tut.ranged, 'K', T('tutRanged')],
    [tut.dash, 'Space', T('tutDash')],
  ];
  return (
    <ul className="enter inked absolute bottom-[3.5vh] left-5 flex max-w-[24em] flex-col gap-2 text-[clamp(20px,2.7vh,28px)]">
      {rows.map(([done, key, text]) => (
        <li key={key} className={`flex items-center gap-3 transition-opacity ${done ? 'opacity-30' : ''}`}>
          <span className="w-[3.4em] shrink-0"><Key>{key}</Key></span>
          {text}
        </li>
      ))}
    </ul>
  );
}

export function Hud() {
  useLang();
  const g = useGame();
  const score = useUI((s) => s.score);
  const mult = useUI((s) => s.mult);
  const chain = useUI((s) => s.chain);
  const relics = useUI((s) => s.relics);
  const boss = useUI((s) => s.boss);
  const toast = useUI((s) => s.toast);
  const card = useUI((s) => s.card);
  const touch = useUI((s) => s.touch);
  const live = useUI((s) => s.mode) === 'play';
  const hour = useUI((s) => s.hour);
  const loop = useUI((s) => s.loop);

  return (
    <div className={`pointer-events-none absolute inset-0 z-10 ${card ? 'opacity-0' : ''}`}>
      <div className="absolute left-[max(14px,env(safe-area-inset-left))] top-[max(10px,env(safe-area-inset-top))] flex flex-col gap-2 landscape:left-[max(20px,env(safe-area-inset-left))]">
        <Life />
        <Spine />
        {relics.length > 0 && (
          <ul className="flex max-w-[52vw] flex-wrap items-center gap-1.5 sm:max-w-[340px]" aria-label={T('ariaRelics')}>
            {relics.map((id, i) => (
              <li key={i} title={`${L(relicById(id).name)}: ${L(relicById(id).text)}`}><Px cv={g.art.s[`${id}_s`].base} k={0.8} alt={L(relicById(id).name)} /></li>
            ))}
          </ul>
        )}
      </div>

      <div className="absolute right-[max(14px,env(safe-area-inset-right))] top-[max(10px,env(safe-area-inset-top))] flex flex-col items-end gap-2 landscape:right-[max(20px,env(safe-area-inset-right))]">
        <div className="flex items-start gap-4">
          <div className="inked text-right leading-[0.85]">
            <p className="text-[clamp(34px,5.4vh,58px)] tabular-nums" aria-label={fmtT('ariaScore', { n: score.toLocaleString() })}>{score.toLocaleString()}</p>
            <p className={`mt-1 text-[clamp(19px,2.6vh,27px)] ${mult > 1 ? 'text-flame' : 'text-dust'}`}>
              {mult > 1 ? fmtT('scoreMult', { m: mult, n: chain }) : T('score')}
            </p>
          </div>
          <button
            type="button" aria-label={T('pause')} onClick={() => g.togglePause()}
            className="pointer-events-auto flex h-11 w-11 items-center justify-center gap-1.5 bg-ink/70 text-dust hover:text-bone"
          >
            <span className="h-5 w-1.5 bg-current" />
            <span className="h-5 w-1.5 bg-current" />
          </button>
        </div>
        <p className="inked text-[clamp(19px,2.5vh,26px)] text-dust">
          {loop > 0 ? fmtT('nightHourShort', { loop: NUMERALS[loop] ?? loop + 1, n: NUMERALS[hour] }) : fmtT('hourShort', { n: NUMERALS[hour] })}, {L(HOURS[hour].name)}
        </p>
        <FloorMap />
      </div>

      {live && toast && (
        <div key={toast.id} role="status" className="enter inked absolute inset-x-4 top-[23%] flex flex-col items-center text-center portrait:top-[31%]">
          <p className={`font-head text-[clamp(32px,5.4vh,58px)] leading-none ${toast.tone === 'rot' ? 'text-rot' : toast.tone === 'red' ? 'text-rubric' : 'text-bone'}`}>{toast.title}</p>
          <p className="mt-1 max-w-[24em] text-[clamp(21px,2.9vh,31px)]">{toast.sub}</p>
        </div>
      )}

      {boss && (
        <div className={`absolute left-1/2 flex w-[min(620px,86%)] -translate-x-1/2 flex-col items-center gap-1 ${touch ? 'bottom-3 landscape:bottom-2 landscape:w-[40%]' : 'bottom-[3.5vh]'}`}>
          <p className="font-head inked text-[clamp(26px,4vh,42px)] leading-none"><Rubric>{boss.name}</Rubric></p>
          <BoneBar frac={boss.frac} label={fmtT('bossBar', { name: boss.name })} />
        </div>
      )}
      {live && <Tutorial />}
    </div>
  );
}
