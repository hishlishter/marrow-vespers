import { type ReactNode } from 'react';
import { fmtT, L, T, useLang } from '../i18n';
import type { Cv } from '../game/art';
import { HOURS, MELEE, RANGED, VOWS, VOW_NONE_ICON, WEAPONS, vowById } from '../game/content';
import type { HubSpotKind } from '../game/types';
import { BoneRule, Choice, Flame, Px, Rubric, useGame, useMenu, useUI } from './bits';

const H = 'font-head text-[clamp(34px,5.4vh,60px)] leading-none';

function Overlay({ children }: { children: ReactNode }) {
  return (
    <div className="scrim absolute inset-0 z-30 overflow-y-auto overflow-x-hidden overscroll-contain">
      <div className="mx-auto flex min-h-full w-full max-w-[1160px] flex-col justify-center px-4 py-[max(20px,env(safe-area-inset-top))] sm:px-8">{children}</div>
    </div>
  );
}

/** Five pips for one weapon trait. */
function Stat({ name, n }: { name: string; n: number }) {
  return (
    <div className="flex items-center gap-2" role="img" aria-label={`${name}: ${n}/5`}>
      <span className="w-[6.4em] shrink-0 text-[clamp(17px,2.1vh,22px)] text-dust">{name}</span>
      <span className="flex gap-[3px]">
        {Array.from({ length: 5 }, (_, i) => (
          <span key={i} className="h-[0.62em] w-[0.42em] border border-[#4a3b36]" style={{ background: i < n ? '#ffb14a' : '#1b1416' }} />
        ))}
      </span>
    </div>
  );
}

function Card(p: {
  on: boolean; first?: boolean; onClick: () => void; disabled?: boolean;
  icon: Cv; name: string; children: ReactNode; foot?: ReactNode;
}) {
  const hud = useUI((s) => s.hud);
  // Fit every sprite inside the same little niche, whatever its native proportions.
  const k = 78 / Math.max(1, p.icon.height * hud);
  return (
    <button
      type="button"
      data-first={p.first || undefined}
      disabled={p.disabled}
      onClick={p.onClick}
      className={`niche relative flex h-full w-full flex-col items-stretch gap-2 border-2 px-4 pb-4 pt-3 text-left ${
        p.on ? 'border-flame bg-[#271b1d]' : 'border-[#3d2e2d] bg-[#171113]/90 hover:border-[#6a5752]'
      }`}
    >
      <span className="flex h-[84px] items-center justify-between gap-2">
        <span className="flex h-[84px] w-[84px] shrink-0 items-center justify-center"><Px cv={p.icon} k={k} /></span>
        {p.on && (
          <span className="flex items-center gap-1.5 font-head text-[clamp(18px,2.2vh,24px)] leading-none text-flame">
            <Flame k={0.9} />
            {T('hubChosen')}
          </span>
        )}
      </span>
      <span className="font-head text-[clamp(20px,2.5vh,29px)] leading-[1] text-bone [overflow-wrap:anywhere]">{p.name}</span>
      <span className="flex-1 text-[clamp(18px,2.25vh,23px)] leading-[1.22] text-dust">{p.children}</span>
      {p.foot}
    </button>
  );
}

/** The armoury altars: one panel for melee, one for ranged, one for the starting vow. */
export function HubAltar() {
  useLang();
  const g = useGame();
  const { art } = g;
  const altar = useUI((s) => s.altar);
  const loadout = useUI((s) => s.loadout);
  const [ref, ready] = useMenu(140);
  if (!altar) return null;

  const heading = altar === 'melee' ? T('hubPickMelee') : altar === 'ranged' ? T('hubPickRanged') : T('hubPickVow');
  const place = altar === 'melee' ? T('hubAltarMelee') : altar === 'ranged' ? T('hubAltarRanged') : T('hubAltarVow');

  let cards: ReactNode;
  if (altar === 'vow') {
    cards = (
      <div ref={ref} className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {VOWS.map((v, i) => (
          <Card
            key={v.id}
            on={loadout.vow === v.id}
            first={loadout.vow === v.id || (!loadout.vow && i === 0)}
            disabled={!ready}
            onClick={() => g.pickVow(v.id)}
            icon={art.s[v.icon].base}
            name={L(v.name)}
          >
            <span className="flex flex-col gap-1.5 text-[clamp(17px,2.1vh,22px)] leading-[1.22]">
              <span className="text-bone"><span className="text-gold">{T('vowBuff')}: </span>{L(v.buff)}</span>
              <span className="text-rubric"><span className="text-dust">{T('vowDebuff')}: </span>{L(v.debuff)}</span>
            </span>
          </Card>
        ))}
        <Card
          on={loadout.vow === null}
          first={loadout.vow === null}
          disabled={!ready}
          onClick={() => g.pickVow(null)}
          icon={art.s[VOW_NONE_ICON].base}
          name={T('hubVowNone')}
        >
          {T('hubVowNoneText')}
        </Card>
      </div>
    );
  } else {
    const slot = altar;
    const ids: string[] = slot === 'melee' ? MELEE : RANGED;
    const chosen = slot === 'melee' ? loadout.melee : loadout.ranged;
    cards = (
      <div ref={ref} className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {ids.map((id, i) => {
          const w = WEAPONS[id];
          return (
            <Card
              key={id}
              on={chosen === id}
              first={chosen === id || (!chosen && i === 0)}
              disabled={!ready}
              onClick={() => g.pickWeapon(slot, id)}
              icon={art.s[w.icon].base}
              name={L(w.name)}
              foot={
                <span className="mt-1 flex flex-col gap-1 border-t border-[#3a2d2c] pt-2">
                  <Stat name={T('statDmg')} n={w.stats.dmg} />
                  <Stat name={T('statSpeed')} n={w.stats.speed} />
                  <Stat name={T('statReach')} n={w.stats.reach} />
                </span>
              }
            >
              {L(w.text)}
            </Card>
          );
        })}
      </div>
    );
  }

  return (
    <Overlay>
      <div className="enter flex flex-col gap-4">
        <div>
          <p className="text-[clamp(19px,2.5vh,26px)] text-dust">{place}</p>
          <h2 className={`${H} mt-1 text-bone`}><Rubric>{heading}</Rubric></h2>
        </div>
        <BoneRule className="mb-1" />
        {cards}
        <Choice disabled={!ready} onClick={() => g.closeAltar()} className="mt-1 self-start text-[clamp(23px,3vh,32px)]">
          {T('hubBack')}
        </Choice>
      </div>
    </Overlay>
  );
}

/** Small standing bar in the armoury: what is chosen, what to do next, and the gate. */
export function HubBar({ pad = false }: { pad?: boolean }) {
  useLang();
  const g = useGame();
  const { art } = g;
  const loadout = useUI((s) => s.loadout);
  const near = useUI((s) => s.hubNear);
  const hour = useUI((s) => s.hour);
  const toast = useUI((s) => s.toast);
  const touch = useUI((s) => s.touch);
  const ready = !!(loadout.melee && loadout.ranged);
  const vow = vowById(loadout.vow);

  const slots: { k: HubSpotKind; label: string; icon: Cv; name: string; empty: boolean }[] = [
    {
      k: 'melee', label: T('hubBeltMelee'), icon: art.s[loadout.melee ? WEAPONS[loadout.melee].icon : 'censer'].base,
      name: loadout.melee ? L(WEAPONS[loadout.melee].name) : T('hubEmpty'), empty: !loadout.melee,
    },
    {
      k: 'ranged', label: T('hubBeltRanged'), icon: art.s[loadout.ranged ? WEAPONS[loadout.ranged].icon : 'xbow'].base,
      name: loadout.ranged ? L(WEAPONS[loadout.ranged].name) : T('hubEmpty'), empty: !loadout.ranged,
    },
    {
      k: 'vow', label: T('hubBeltVow'), icon: art.s[vow ? vow.icon : VOW_NONE_ICON].base,
      name: vow ? L(vow.name) : T('hubNoVow'), empty: false,
    },
  ];

  const hint = near === 'exit'
    ? (ready ? T('hubEnterKeyHint') : T('hubNeed'))
    : near === 'melee' ? T('hubAltarMelee')
      : near === 'ranged' ? T('hubAltarRanged')
        : near === 'vow' ? T('hubAltarVow')
          : T('hubHint');

  return (
    <div className="pointer-events-none absolute inset-0 z-20">
      <div className="absolute left-[max(12px,env(safe-area-inset-left))] top-[max(10px,env(safe-area-inset-top))] flex flex-col gap-1 inked">
        <p className="font-head text-[clamp(28px,4.4vh,46px)] leading-none text-bone"><Rubric>{T('hub')}</Rubric></p>
        <p className="text-[clamp(18px,2.4vh,26px)] text-dust">
          {T('hubArmoury')}{hour > 0 ? ` · ${fmtT('hubStartHour', { hour: L(HOURS[hour].name) })}` : ''}
        </p>
      </div>
      <button
        type="button"
        aria-label={T('pause')}
        onClick={() => g.togglePause()}
        className="pointer-events-auto absolute right-[max(12px,env(safe-area-inset-right))] top-[max(10px,env(safe-area-inset-top))] flex h-11 w-11 items-center justify-center gap-1.5 bg-ink/70 text-dust hover:text-bone"
      >
        <span className="h-5 w-1.5 bg-current" />
        <span className="h-5 w-1.5 bg-current" />
      </button>

      {toast && (
        <div key={toast.id} role="status" className="enter inked absolute inset-x-4 top-[19%] flex flex-col items-center px-4 text-center">
          <p className={`font-head text-[clamp(28px,4.6vh,50px)] leading-none ${toast.tone === 'rot' ? 'text-rot' : toast.tone === 'red' ? 'text-rubric' : 'text-bone'}`}>{toast.title}</p>
          {toast.sub && <p className="mt-1 max-w-[26em] text-[clamp(19px,2.6vh,28px)]">{toast.sub}</p>}
        </div>
      )}

      <div
        className={`absolute inset-x-0 bottom-0 flex flex-col items-center gap-2 px-3 pb-[max(10px,env(safe-area-inset-bottom))] ${touch ? 'landscape:left-[46%]' : ''}`}
        style={pad ? { bottom: 'clamp(232px, 33svh, 320px)' } : undefined}
      >
        <p className="inked max-w-[34em] text-center text-[clamp(18px,2.5vh,27px)] leading-[1.2] text-bone">{hint}</p>
        <div className="pointer-events-auto flex flex-wrap items-stretch justify-center gap-2">
          {slots.map((s) => (
            <button
              key={s.k}
              type="button"
              onClick={() => g.openAltar(s.k)}
              className={`flex min-h-11 items-center gap-2 border-2 bg-ink/85 px-2.5 py-1.5 text-left transition-colors ${
                near === s.k ? 'border-flame' : s.empty ? 'border-rubric/70 hover:border-flame' : 'border-[#4a3b36] hover:border-flame'
              }`}
            >
              <span className={s.empty ? 'opacity-40' : ''}><Px cv={s.icon} k={0.9} /></span>
              <span className="flex flex-col leading-[1.05]">
                <span className="text-[clamp(13px,1.7vh,17px)] uppercase tracking-wide text-dust">{s.label}</span>
                <span className={`text-[clamp(17px,2.2vh,23px)] ${s.empty ? 'text-rubric' : 'text-bone'}`}>
                  {s.empty ? T('hubPick') : s.name}
                </span>
              </span>
            </button>
          ))}
          <button
            type="button"
            onClick={() => g.tryEnterNight()}
            className={`flex min-h-11 items-center gap-2 border-2 px-3.5 py-1.5 font-head text-[clamp(22px,3.1vh,33px)] leading-none transition-colors ${
              ready ? 'border-flame bg-[#2a1d1a] text-bone hover:bg-[#3a2822]' : 'border-[#4a3b36] bg-ink/85 text-dust hover:border-flame'
            }`}
          >
            <span className={ready ? '' : 'opacity-30'}><Flame k={1.1} /></span>
            {T('hubEnter')}
          </button>
        </div>
      </div>
    </div>
  );
}
