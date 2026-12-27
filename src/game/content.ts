import type { Str } from '../i18n';

export type EnemyKind = 'ossicle' | 'penitent' | 'chandler' | 'snuffer' | 'chorister' | 'sexton' | 'bishop';

export interface Relic {
  id: string;
  name: Str;
  text: Str;
  /** Corruption taken on when the relic is claimed. */
  rot: number;
  /** How many copies a vessel can carry. */
  max: number;
}

export const RELICS: Relic[] = [
  {
    id: 'knuckles', rot: 8, max: 2,
    name: { ru: 'Костяшки святого Браннока', en: 'Knuckles of Saint Brannoc' },
    text: { ru: 'Тяжёлые удары ложатся на 30% шире.', en: 'Heavy blows land 30% wider.' },
  },
  {
    id: 'rib', rot: 10, max: 3,
    name: { ru: 'Ребро брата Ансельма', en: 'Rib of Brother Anselm' },
    text: { ru: 'Ещё одна свеча жизни, и две зажжены вновь.', en: 'One more candle of life, and two relit.' },
  },
  {
    id: 'femur', rot: 6, max: 2,
    name: { ru: 'Бедро паломника', en: 'Pilgrim’s Femur' },
    text: { ru: 'Ходьба на 14% быстрее.', en: 'Walk 14% faster.' },
  },
  {
    id: 'spine', rot: 8, max: 2,
    name: { ru: 'Хребет повешенного приора', en: 'Spine of the Hanged Prior' },
    text: { ru: 'Оружие ближнего боя достаёт на 22% дальше.', en: 'Melee weapons reach 22% further.' },
  },
  {
    id: 'tooth', rot: 9, max: 2,
    name: { ru: 'Зуб еретика', en: 'Heretic’s Tooth' },
    text: { ru: 'Один удар из шести бьёт вдвое сильнее.', en: 'One blow in six strikes twice as hard.' },
  },
  {
    id: 'skullcap', rot: 9, max: 1,
    name: { ru: 'Черепная крышка из пепла', en: 'Skullcap of Ash' },
    text: { ru: 'Враги держат на два пепла больше.', en: 'Enemies can hold two more marks of ash.' },
  },
  {
    id: 'socket', rot: 11, max: 1,
    name: { ru: 'Плачущая глазница', en: 'The Weeping Socket' },
    text: { ru: 'Враги, убитые сбором пепла, рассыпаются осколками.', en: 'Enemies killed by a toll burst into shards.' },
  },
  {
    id: 'marrow', rot: 5, max: 1,
    name: { ru: 'Мозговая свеча', en: 'Marrow Candle' },
    text: { ru: 'Твой уголёк горит шире. Тьма портит тебя вдвое медленнее.', en: 'Your own ember burns wider. Darkness corrupts you half as fast.' },
  },
  {
    id: 'collar', rot: 9, max: 1,
    name: { ru: 'Скрещённые ключицы', en: 'Crossed Collarbones' },
    text: { ru: 'Шагни дважды, прежде чем отдохнуть.', en: 'Step twice before you must rest.' },
  },
  {
    id: 'sacrum', rot: 10, max: 1,
    name: { ru: 'Крестец мученика', en: 'Martyr’s Sacrum' },
    text: { ru: 'Когда тебя бьют, всё рядом с тобой получает сильнее.', en: 'When you are struck, everything near you is struck harder.' },
  },
  {
    id: 'rosary', rot: 12, max: 1,
    name: { ru: 'Чётки на пальцах', en: 'Finger Rosary' },
    text: { ru: 'Каждое пятнадцатое убийство зажигает свечу жизни.', en: 'Every fifteenth kill relights a candle of life.' },
  },
  {
    id: 'shin', rot: 8, max: 1,
    name: { ru: 'Пылающая голень', en: 'Burning Shin' },
    text: { ru: 'Твой шаг оставляет за собой огонь.', en: 'Your step leaves fire behind it.' },
  },
  {
    id: 'clapper', rot: 12, max: 1,
    name: { ru: 'Костяной било', en: 'Bone Clapper' },
    text: { ru: 'Каждый третий тяжёлый приём сбивает весь пепел в комнате.', en: 'Every third heavy move tolls all the ash in the room.' },
  },
  {
    id: 'scapula', rot: 10, max: 1,
    name: { ru: 'Лопатка святой Изольды', en: 'Shoulder of Saint Ysolt' },
    text: { ru: 'Первый удар по тебе в каждой комнате не делает ничего.', en: 'The first blow against you in each room does nothing.' },
  },
];

export const relicById = (id: string) => RELICS.find((r) => r.id === id)!;

/* ---------------------------------------------------------------- weapons */

export type MeleeKind = 'hammer' | 'flail' | 'cleaver' | 'maul';
export type RangedKind = 'xbow' | 'pistol' | 'gonne' | 'caster';

export interface WDef {
  id: string;
  slot: 'melee' | 'ranged';
  name: Str;
  text: Str;
  /** Sprite in art.s used for the armoury rack and the hub card. */
  icon: string;
  /** Bars for the hub cards, 1 to 5. */
  stats: { dmg: number; speed: number; reach: number };
}

export const MELEE: MeleeKind[] = ['flail', 'hammer', 'cleaver', 'maul'];
export const RANGED: RangedKind[] = ['xbow', 'pistol', 'gonne', 'caster'];

export const WEAPONS: Record<string, WDef> = {
  flail: {
    id: 'flail', slot: 'melee',
    name: { ru: 'Кадильная цепь', en: 'Censer Chain' },
    text: { ru: 'Быстрые широкие взмахи. Зажми удар — вихрь, отпусти — бросок на длинной цепи, он сбивает весь пепел. Зажигает свечи.', en: 'Fast wide sweeps. Hold to whirl; release to hurl on a long chain, tolling all ash. Lights candles.' },
    icon: 'censer', stats: { dmg: 3, speed: 4, reach: 4 },
  },
  hammer: {
    id: 'hammer', slot: 'melee',
    name: { ru: 'Молот сбора', en: 'Toll Hammer' },
    text: { ru: 'Тяжёлый удар по площади. Взмах и зажатый удар сбивают весь пепел с врагов. Зажми и отпусти — сокрушительная атака по площади.', en: 'Heavy area blows. Sweeps and held blows toll all ash on foes. Hold and release for a crushing slam.' },
    icon: 'hammer', stats: { dmg: 4, speed: 3, reach: 3 },
  },
  cleaver: {
    id: 'cleaver', slot: 'melee',
    name: { ru: 'Топор послушника', en: 'Acolyte’s Cleaver' },
    text: { ru: 'Очень быстрые короткие взмахи. Зажми удар — тяжёлый замах, он сбивает пепел. Меньше урона, зато враг не успевает ответить.', en: 'Very fast, short swings. Hold for a heavy chop that tolls ash. Less damage, but foes rarely answer.' },
    icon: 'hatchet', stats: { dmg: 2, speed: 5, reach: 2 },
  },
  maul: {
    id: 'maul', slot: 'melee',
    name: { ru: 'Булава понтифика', en: 'Pontiff’s Maul' },
    text: { ru: 'Медленный, но огромный удар. Бьёт дальше и сильнее молота, сбивает пепел. Зажми и отпусти — сокрушительный удар.', en: 'Slow but enormous blows. Reaches further and hits harder than the hammer, tolls ash. Hold and release for a crushing slam.' },
    icon: 'maul', stats: { dmg: 5, speed: 1, reach: 4 },
  },
  xbow: {
    id: 'xbow', slot: 'ranged',
    name: { ru: 'Костяной арбалет', en: 'Bone Crossbow' },
    text: { ru: 'Меткий болт на средней дистанции. Быстрая перезарядка.', en: 'Accurate bolt at mid range. Quick reload.' },
    icon: 'xbow', stats: { dmg: 3, speed: 4, reach: 4 },
  },
  pistol: {
    id: 'pistol', slot: 'ranged',
    name: { ru: 'Реликварий-пистоль', en: 'Reliquary Pistol' },
    text: { ru: 'Веер из трёх освящённых дробин в упор. Хорош против толпы.', en: 'A fan of three blessed pellets up close. Good against a crowd.' },
    icon: 'pistol', stats: { dmg: 3, speed: 3, reach: 2 },
  },
  gonne: {
    id: 'gonne', slot: 'ranged',
    name: { ru: 'Кадильная пищаль', en: 'Censer Handgonne' },
    text: { ru: 'Тяжёлый заряд с дымом: отмечает врагов пеплом и отбрасывает.', en: 'Heavy smoking charge: marks foes with ash and knocks them back.' },
    icon: 'gonne', stats: { dmg: 5, speed: 1, reach: 3 },
  },
  caster: {
    id: 'caster', slot: 'ranged',
    name: { ru: 'Лампадомёт', en: 'Votive Caster' },
    text: { ru: 'Бросает горящую лампаду: взрыв огня на земле и свет для погасших свечей.', en: 'Lobs a burning votive: a burst of fire on the ground and light for cold candles.' },
    icon: 'caster', stats: { dmg: 4, speed: 2, reach: 3 },
  },
};

/* ------------------------------------------------------------------ vows */

export interface Vow {
  id: string;
  name: Str;
  buff: Str;
  debuff: Str;
  /** Sprite in art.s for the votive card and the lectern. */
  icon: string;
}

export const VOWS: Vow[] = [
  {
    id: 'silence', icon: 'skullcap',
    name: { ru: 'Обет молчания', en: 'Vow of Silence' },
    buff: { ru: 'Урон ближнего боя +25%.', en: 'Melee damage +25%.' },
    debuff: { ru: 'Пепел и тьма портят тебя на 20% быстрее.', en: 'Ash and darkness corrupt you 20% faster.' },
  },
  {
    id: 'candle', icon: 'marrow',
    name: { ru: 'Обет свечи', en: 'Vow of the Candle' },
    buff: { ru: '+1 свеча жизни и +15% к радиусу света.', en: '+1 candle of life and +15% light radius.' },
    debuff: { ru: 'Скверна от убийств растёт на 30% быстрее.', en: 'Corruption from kills grows 30% faster.' },
  },
  {
    id: 'flesh', icon: 'femur',
    name: { ru: 'Обет плоти', en: 'Vow of the Flesh' },
    buff: { ru: 'Скорость ходьбы +15%, шаг восстанавливается быстрее.', en: 'Walk speed +15%, step recovers faster.' },
    debuff: { ru: 'Получаемый урон +25%.', en: 'Damage taken +25%.' },
  },
  {
    id: 'ash', icon: 'censer',
    name: { ru: 'Обет пепла', en: 'Vow of Ash' },
    buff: { ru: 'Враг держит +1 пепел, сбор пепла бьёт на 20% сильнее.', en: 'Foes hold +1 ash, and tolling deals 20% more.' },
    debuff: { ru: 'Мощи дают на 30% больше скверны.', en: 'Relics give 30% more corruption.' },
  },
];

export const vowById = (id: string | null) => VOWS.find((v) => v.id === id) ?? null;
export const VOW_NONE_ICON = 'rosary';

/* ----------------------------------------------------------------- hours */

export interface Hour {
  name: Str;
  place: Str;
  line: Str;
  warden: { kind: EnemyKind; name: Str } | null;
}

export const HOURS: Hour[] = [
  {
    name: { ru: 'Вечерня', en: 'Vespers' },
    place: { ru: 'Нижняя костница', en: 'The Lower Ossuary' },
    line: { ru: 'Колокол считает мёртвых. Сегодня он насчитал одного лишнего.', en: 'The bell counts the dead. Tonight it counts one too many.' },
    warden: { kind: 'penitent', name: { ru: 'Брат Гонт', en: 'Brother Gaunt' } },
  },
  {
    name: { ru: 'Повечерие', en: 'Compline' },
    place: { ru: 'Замурованные кельи', en: 'The Walled Cells' },
    line: { ru: 'Братьев замуровали в стенах на молитве. Они не остановились.', en: 'The brothers were bricked in at prayer. They kept going.' },
    warden: { kind: 'chandler', name: { ru: 'Приор-Свечник', en: 'The Chandler Prior' } },
  },
  {
    name: { ru: 'Полунощница', en: 'Nocturns' },
    place: { ru: 'Утонувший хор', en: 'The Drowned Choir' },
    line: { ru: 'Вода залила хор до самых стропил. Гимн не смолк.', en: 'Water filled the choir to the rafters. The hymn did not stop.' },
    warden: { kind: 'chorister', name: { ru: 'Троеглавый певчий', en: 'The Threefold Cantor' } },
  },
  {
    name: { ru: 'Утреня', en: 'Matins' },
    place: { ru: 'Обезкоженный неф', en: 'The Flayed Nave' },
    line: { ru: 'Они отдали пищу, потом сон, потом кожу.', en: 'They gave up food, then sleep, then skin.' },
    warden: { kind: 'sexton', name: { ru: 'Гробовщик', en: 'The Sexton' } },
  },
  {
    name: { ru: 'Хвала', en: 'Lauds' },
    place: { ru: 'Кафедра епископа', en: 'The Bishop’s Chair' },
    line: { ru: 'Малахию так и не похоронили. Он не позволил.', en: 'Malachy was never buried. He would not allow it.' },
    warden: null,
  },
];

export const NUMERALS = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];

export const RITE_COST = 35;
export const ROT_TAINT = 40;
export const ROT_PERIL = 70;

export interface EnemyDef {
  hp: number;
  r: number;
  spd: number;
  score: number;
  cost: number;
  fly?: boolean;
}

export const ENEMIES: Record<EnemyKind, EnemyDef> = {
  ossicle: { hp: 16, r: 12, spd: 96, score: 20, cost: 1 },
  penitent: { hp: 46, r: 12, spd: 54, score: 45, cost: 2 },
  snuffer: { hp: 28, r: 12, spd: 104, score: 55, cost: 2, fly: true },
  chandler: { hp: 38, r: 13, spd: 46, score: 70, cost: 3 },
  chorister: { hp: 66, r: 15, spd: 32, score: 90, cost: 4, fly: true },
  sexton: { hp: 150, r: 19, spd: 44, score: 140, cost: 6 },
  bishop: { hp: 1000, r: 26, spd: 46, score: 2500, cost: 0, fly: true },
};
