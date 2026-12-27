class_name Content
extends RefCounted
## Game data: relics, weapons, vows, hours, enemies and tuning constants.
## Ported from src/game/content.ts and src/game/player.ts.

const RITE_COST := 35
const ROT_TAINT := 40
const ROT_PERIL := 70
const NAV := 16
const GLOW := 205
const REACH := 80.0
const LIFT := 1.26
const DASH_CD := 0.62
const PLAYER_SPEED := 162.0

const NUMERALS := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

const RELICS := [
	{
		"id": "knuckles", "rot": 8, "max": 2,
		"name": {"ru": "Костяшки святого Браннока", "en": "Knuckles of Saint Brannoc"},
		"text": {"ru": "Удары молота ложатся на 30% шире.", "en": "Hammer blows land 30% wider."},
	},
	{
		"id": "rib", "rot": 10, "max": 3,
		"name": {"ru": "Ребро брата Ансельма", "en": "Rib of Brother Anselm"},
		"text": {"ru": "Ещё одна свеча жизни, и две зажжены вновь.", "en": "One more candle of life, and two relit."},
	},
	{
		"id": "femur", "rot": 6, "max": 2,
		"name": {"ru": "Бедро паломника", "en": "Pilgrim’s Femur"},
		"text": {"ru": "Ходьба на 14% быстрее.", "en": "Walk 14% faster."},
	},
	{
		"id": "spine", "rot": 8, "max": 2,
		"name": {"ru": "Хребет повешенного приора", "en": "Spine of the Hanged Prior"},
		"text": {"ru": "Цепь кадила достаёт на 22% дальше.", "en": "The censer chain reaches 22% further."},
	},
	{
		"id": "tooth", "rot": 9, "max": 2,
		"name": {"ru": "Зуб еретика", "en": "Heretic’s Tooth"},
		"text": {"ru": "Один удар из шести бьёт вдвое сильнее.", "en": "One blow in six strikes twice as hard."},
	},
	{
		"id": "skullcap", "rot": 9, "max": 1,
		"name": {"ru": "Черепная крышка из пепла", "en": "Skullcap of Ash"},
		"text": {"ru": "Враги держат на два пепла больше.", "en": "Enemies can hold two more marks of ash."},
	},
	{
		"id": "socket", "rot": 11, "max": 1,
		"name": {"ru": "Плачущая глазница", "en": "The Weeping Socket"},
		"text": {"ru": "Враги, убитые сбором пепла, рассыпаются осколками.", "en": "Enemies killed by a toll burst into shards."},
	},
	{
		"id": "marrow", "rot": 5, "max": 1,
		"name": {"ru": "Мозговая свеча", "en": "Marrow Candle"},
		"text": {"ru": "Твой уголёк горит шире. Тьма портит тебя вдвое медленнее.", "en": "Your own ember burns wider. Darkness corrupts you half as fast."},
	},
	{
		"id": "collar", "rot": 9, "max": 1,
		"name": {"ru": "Скрещённые ключицы", "en": "Crossed Collarbones"},
		"text": {"ru": "Шагни дважды, прежде чем отдохнуть.", "en": "Step twice before you must rest."},
	},
	{
		"id": "sacrum", "rot": 10, "max": 1,
		"name": {"ru": "Крестец мученика", "en": "Martyr’s Sacrum"},
		"text": {"ru": "Когда тебя бьют, всё рядом с тобой получает сильнее.", "en": "When you are struck, everything near you is struck harder."},
	},
	{
		"id": "rosary", "rot": 12, "max": 1,
		"name": {"ru": "Чётки на пальцах", "en": "Finger Rosary"},
		"text": {"ru": "Каждое пятнадцатое убийство зажигает свечу жизни.", "en": "Every fifteenth kill relights a candle of life."},
	},
	{
		"id": "shin", "rot": 8, "max": 1,
		"name": {"ru": "Пылающая голень", "en": "Burning Shin"},
		"text": {"ru": "Твой шаг оставляет за собой огонь.", "en": "Your step leaves fire behind it."},
	},
	{
		"id": "clapper", "rot": 12, "max": 1,
		"name": {"ru": "Костяное било", "en": "Bone Clapper"},
		"text": {"ru": "Каждый третий удар молота сбивает весь пепел в комнате.", "en": "Every third hammer blow tolls all the ash in the room."},
	},
	{
		"id": "scapula", "rot": 10, "max": 1,
		"name": {"ru": "Лопатка святой Изольды", "en": "Shoulder of Saint Ysolt"},
		"text": {"ru": "Первый удар по тебе в каждой комнате не делает ничего.", "en": "The first blow against you in each room does nothing."},
	},
]

const MELEE := ["flail", "hammer", "cleaver", "maul"]
const RANGED := ["xbow", "pistol", "gonne", "caster"]

## Per-melee tuning: damage, reach, speed, ash marks per hit, whether it tolls ash.
const MELEE_STYLE := {
	"flail": {"dmg": 1.0, "reach": 1.0, "speed": 1.0, "ash": 1, "toll": false},
	"hammer": {"dmg": 1.15, "reach": 0.92, "speed": 0.88, "ash": 1, "toll": true},
	"cleaver": {"dmg": 0.72, "reach": 0.78, "speed": 1.45, "ash": 1, "toll": false},
	"maul": {"dmg": 1.5, "reach": 1.08, "speed": 0.72, "ash": 1, "toll": true},
}

## Ranged tuning: pellets, spread, speed, damage, cooldown, projectile kind, ash, knockback, fire patch, ghost.
const RANGED_STYLE := {
	"xbow": {"n": 1, "spread": 0.0, "spd": 560.0, "dmg": 16.0, "cd": 0.34, "k": "bone", "ash": 0, "kb": 60.0, "fire": 0, "ghost": false},
	"pistol": {"n": 3, "spread": 0.24, "spd": 500.0, "dmg": 9.0, "cd": 0.52, "k": "bead", "ash": 0, "kb": 40.0, "fire": 0, "ghost": false},
	"gonne": {"n": 1, "spread": 0.0, "spd": 420.0, "dmg": 30.0, "cd": 1.0, "k": "skull", "ash": 2, "kb": 260.0, "fire": 0, "ghost": false},
	"caster": {"n": 1, "spread": 0.0, "spd": 340.0, "dmg": 22.0, "cd": 0.8, "k": "bead", "ash": 1, "kb": 80.0, "fire": 1, "ghost": true},
}

const WEAPONS := {
	"flail": {
		"id": "flail", "slot": "melee",
		"icon": "censer", "stats": {"dmg": 3, "speed": 4, "reach": 4},
		"name": {"ru": "Кадильная цепь", "en": "Censer Chain"},
		"text": {"ru": "Быстрые широкие взмахи. Удержание — вихрь, отпускание — бросок на длинной цепи. Зажигает свечи.", "en": "Fast wide sweeps. Hold to whirl, release to hurl on a long chain. Lights candles."},
		"short": {"ru": "Быстрая дуга · удержание: вихрь и бросок", "en": "Fast arc · hold: whirl and hurl"},
	},
	"hammer": {
		"id": "hammer", "slot": "melee",
		"icon": "hammer", "stats": {"dmg": 4, "speed": 3, "reach": 3},
		"name": {"ru": "Молот сбора", "en": "Toll Hammer"},
		"text": {"ru": "Тяжёлый удар по площади. Сбивает весь пепел с врага. Удержание — сокрушительная атака.", "en": "Heavy area blow. Tolls all ash on a foe. Hold for a crushing blow."},
		"short": {"ru": "Удар по площади · сбивает весь пепел", "en": "Area slam · tolls all ash"},
	},
	"cleaver": {
		"id": "cleaver", "slot": "melee",
		"icon": "hatchet", "stats": {"dmg": 2, "speed": 5, "reach": 2},
		"name": {"ru": "Топор послушника", "en": "Acolyte’s Cleaver"},
		"text": {"ru": "Очень быстрые взмахи с коротким замахом. Меньше урона, но враг не успевает ответить.", "en": "Very fast swings with a short wind-up. Less damage, but foes rarely answer."},
		"short": {"ru": "Очень быстро · короткий замах", "en": "Very fast · short reach"},
	},
	"maul": {
		"id": "maul", "slot": "melee",
		"icon": "maul", "stats": {"dmg": 5, "speed": 1, "reach": 4},
		"name": {"ru": "Булава понтифика", "en": "Pontiff’s Maul"},
		"text": {"ru": "Медленный, но огромный удар. Бьёт дальше и сильнее молота, сбивает пепел.", "en": "Slow but enormous blow. Reaches further and hits harder than the hammer, tolls ash."},
		"short": {"ru": "Медленно · огромный урон и дальность", "en": "Slow · huge damage and reach"},
	},
	"xbow": {
		"id": "xbow", "slot": "ranged",
		"icon": "xbow", "stats": {"dmg": 3, "speed": 4, "reach": 4},
		"name": {"ru": "Костяной арбалет", "en": "Bone Crossbow"},
		"text": {"ru": "Меткий болт на средней дистанции. Быстрая перезарядка.", "en": "Accurate bolt at mid range. Quick reload."},
		"short": {"ru": "Точный болт · быстрая перезарядка", "en": "Accurate bolt · quick reload"},
	},
	"pistol": {
		"id": "pistol", "slot": "ranged",
		"icon": "pistol", "stats": {"dmg": 3, "speed": 3, "reach": 2},
		"name": {"ru": "Реликварий-пистоль", "en": "Reliquary Pistol"},
		"text": {"ru": "Веер из трёх освящённых дробин в упор. Хорош против толпы.", "en": "A fan of three blessed pellets up close. Good against a crowd."},
		"short": {"ru": "Веер из трёх дробин · в упор", "en": "Three-pellet fan · close range"},
	},
	"gonne": {
		"id": "gonne", "slot": "ranged",
		"icon": "gonne", "stats": {"dmg": 5, "speed": 1, "reach": 3},
		"name": {"ru": "Кадильная пищаль", "en": "Censer Handgonne"},
		"text": {"ru": "Тяжёлый заряд с дымом: отмечает врагов пеплом и отбрасывает.", "en": "Heavy smoking charge: marks foes with ash and knocks them back."},
		"short": {"ru": "Тяжёлый заряд · пепел и отбрасывание", "en": "Heavy charge · ash and knockback"},
	},
	"caster": {
		"id": "caster", "slot": "ranged",
		"icon": "caster", "stats": {"dmg": 4, "speed": 2, "reach": 3},
		"name": {"ru": "Лампадомёт", "en": "Votive Caster"},
		"text": {"ru": "Бросает горящую лампаду: взрыв огня на земле и свет для погасших свечей.", "en": "Lobs a burning votive: a burst of fire on the ground and light for cold candles."},
		"short": {"ru": "Лампада по дуге · огонь и свет свечам", "en": "Lobbed votive · fire and light"},
	},
}

const VOWS := [
	{
		"id": "silence",
		"icon": "skullcap",
		"name": {"ru": "Обет молчания", "en": "Vow of Silence"},
		"buff": {"ru": "Урон ближнего боя +25%.", "en": "Melee damage +25%."},
		"debuff": {"ru": "Пепел и тьма портят тебя на 20% быстрее.", "en": "Ash and darkness corrupt you 20% faster."},
	},
	{
		"id": "candle",
		"icon": "marrow",
		"name": {"ru": "Обет свечи", "en": "Vow of the Candle"},
		"buff": {"ru": "+1 свеча жизни и +15% к радиусу света.", "en": "+1 candle of life and +15% light radius."},
		"debuff": {"ru": "Скверна от убийств растёт на 30% быстрее.", "en": "Corruption from kills grows 30% faster."},
	},
	{
		"id": "flesh",
		"icon": "femur",
		"name": {"ru": "Обет плоти", "en": "Vow of the Flesh"},
		"buff": {"ru": "Скорость ходьбы +15%, шаг восстанавливается быстрее.", "en": "Walk speed +15%, step recovers faster."},
		"debuff": {"ru": "Получаемый урон +25%.", "en": "Damage taken +25%."},
	},
	{
		"id": "ash",
		"icon": "censer",
		"name": {"ru": "Обет пепла", "en": "Vow of Ash"},
		"buff": {"ru": "Враг держит +1 пепел, сбор пепла бьёт на 25% сильнее.", "en": "Foes hold +1 ash, and tolling deals 25% more."},
		"debuff": {"ru": "Мощи дают на 30% больше скверны.", "en": "Relics give 30% more corruption."},
	},
]

const VOW_NONE_ICON := "rosary"

const HOURS := [
	{
		"name": {"ru": "Вечерня", "en": "Vespers"},
		"place": {"ru": "Нижняя костница", "en": "The Lower Ossuary"},
		"line": {"ru": "Колокол считает мёртвых. Сегодня он насчитал одного лишнего.", "en": "The bell counts the dead. Tonight it counts one too many."},
		"warden": {"kind": "penitent", "name": {"ru": "Брат Гонт", "en": "Brother Gaunt"}},
	},
	{
		"name": {"ru": "Повечерие", "en": "Compline"},
		"place": {"ru": "Замурованные кельи", "en": "The Walled Cells"},
		"line": {"ru": "Братьев замуровали в стенах на молитве. Они не остановились.", "en": "The brothers were bricked in at prayer. They kept going."},
		"warden": {"kind": "chandler", "name": {"ru": "Приор-Свечник", "en": "The Chandler Prior"}},
	},
	{
		"name": {"ru": "Полунощница", "en": "Nocturns"},
		"place": {"ru": "Утонувший хор", "en": "The Drowned Choir"},
		"line": {"ru": "Вода залила хор до самых стропил. Гимн не смолк.", "en": "Water filled the choir to the rafters. The hymn did not stop."},
		"warden": {"kind": "chorister", "name": {"ru": "Троеглавый певчий", "en": "The Threefold Cantor"}},
	},
	{
		"name": {"ru": "Утреня", "en": "Matins"},
		"place": {"ru": "Обезкоженный неф", "en": "The Flayed Nave"},
		"line": {"ru": "Они отдали пищу, потом сон, потом кожу.", "en": "They gave up food, then sleep, then skin."},
		"warden": {"kind": "sexton", "name": {"ru": "Гробовщик", "en": "The Sexton"}},
	},
	{
		"name": {"ru": "Хвала", "en": "Lauds"},
		"place": {"ru": "Кафедра епископа", "en": "The Bishop’s Chair"},
		"line": {"ru": "Малахию так и не похоронили. Он не позволил.", "en": "Malachy was never buried. He would not allow it."},
		"warden": null,
	},
]

const ENEMIES := {
	"ossicle": {"hp": 16.0, "r": 12.0, "spd": 96.0, "score": 20, "cost": 1.0, "fly": false},
	"penitent": {"hp": 46.0, "r": 12.0, "spd": 54.0, "score": 45, "cost": 2.0, "fly": false},
	"snuffer": {"hp": 28.0, "r": 12.0, "spd": 104.0, "score": 55, "cost": 2.0, "fly": true},
	"chandler": {"hp": 38.0, "r": 13.0, "spd": 46.0, "score": 70, "cost": 3.0, "fly": false},
	"chorister": {"hp": 66.0, "r": 15.0, "spd": 32.0, "score": 90, "cost": 4.0, "fly": true},
	"sexton": {"hp": 150.0, "r": 19.0, "spd": 44.0, "score": 140, "cost": 6.0, "fly": false},
	"bishop": {"hp": 1000.0, "r": 26.0, "spd": 46.0, "score": 2500, "cost": 0.0, "fly": true},
}

## How tall each foe stands, for floating ash marks, health bars and numbers.
const FOE_HEIGHT := {"ossicle": 24.0, "penitent": 62.0, "chandler": 64.0, "snuffer": 66.0, "chorister": 61.0, "sexton": 64.0, "bishop": 152.0}

## Visual themes per hour: [ambient (darkness tint), flame tint, fog tint].
const THEMES := [
	{"amb": Color(0.34, 0.29, 0.46), "flame": Color(1.0, 0.68, 0.36), "fog": Color(0.26, 0.17, 0.34), "moon": Color(0.40, 0.50, 0.86)},
	{"amb": Color(0.24, 0.40, 0.38), "flame": Color(1.0, 0.76, 0.42), "fog": Color(0.10, 0.30, 0.22), "moon": Color(0.32, 0.72, 0.60)},
	{"amb": Color(0.26, 0.36, 0.60), "flame": Color(1.0, 0.76, 0.52), "fog": Color(0.09, 0.20, 0.46), "moon": Color(0.36, 0.58, 1.00)},
	{"amb": Color(0.46, 0.26, 0.32), "flame": Color(1.0, 0.62, 0.32), "fog": Color(0.44, 0.10, 0.12), "moon": Color(0.90, 0.26, 0.24)},
	{"amb": Color(0.40, 0.30, 0.50), "flame": Color(1.0, 0.70, 0.40), "fog": Color(0.32, 0.16, 0.28), "moon": Color(0.90, 0.60, 0.80)},
]
const HUB_THEME := {"amb": Color(0.36, 0.30, 0.46), "flame": Color(1.0, 0.70, 0.38), "fog": Color(0.26, 0.20, 0.36), "moon": Color(0.50, 0.46, 0.86)}


static func relic_by_id(id: String) -> Dictionary:
	for r in RELICS:
		if r.id == id:
			return r
	return RELICS[0]


static func vow_by_id(id: String):
	if id == "" or id == null:
		return null
	for v in VOWS:
		if v.id == id:
			return v
	return null


static func base_mods() -> Dictionary:
	return {
		"slam": 1.0, "reach": 1.0, "speed": 1.0, "crit": 0.04, "ashMax": 3,
		"shards": false, "marrow": false, "steps": 1, "martyr": false, "rosary": false,
		"trail": false, "clapper": false, "ward": false,
		"meleeDmg": 1.0, "rangedDmg": 1.0, "rotFromKills": 1.0, "rotFromDark": 1.0,
		"lightRadius": 1.0, "hurtTaken": 1.0, "stepFast": 1.0, "tollDmg": 1.0,
		"vowRot": 1.0, "fireRate": 1.0,
	}


## Applies the chosen starting vow to a fresh mods dictionary.
static func apply_vow(mods: Dictionary, vow_id: String) -> Dictionary:
	match vow_id:
		"silence":
			mods.meleeDmg *= 1.25
			mods.rotFromKills *= 1.2
			mods.rotFromDark *= 1.2
		"candle":
			mods.lightRadius *= 1.15
			mods.rotFromKills *= 1.3
		"flesh":
			mods.speed *= 1.15
			mods.stepFast *= 1.4
			mods.hurtTaken *= 1.25
		"ash":
			mods.ashMax += 1
			mods.tollDmg *= 1.25
			mods.vowRot *= 1.3
	return mods


static func theme_for(hour: int, is_hub: bool = false) -> Dictionary:
	if is_hub:
		return HUB_THEME
	return THEMES[clampi(hour, 0, THEMES.size() - 1)]
