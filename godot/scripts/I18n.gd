extends Node
## Localisation autoload ("Loc"). Russian is the default; English can be chosen
## on the title screen or in the pause menu. Strings are reused from src/i18n.ts.

signal lang_changed

var lang: String = "ru"

const STR := {
	"begin": {"ru": "Начать", "en": "Begin"},
	"hub": {"ru": "Придел", "en": "The Armoury"},
	"hubSub": {"ru": "Кости срослись. Выбери, чем будешь бить и каким обетом свяжешь себя до утра.", "en": "The bones have knit. Choose what you will strike with, and the vow that binds you until morning."},
	"hubMelee": {"ru": "Ближний бой", "en": "Melee"},
	"hubRanged": {"ru": "Дальний бой", "en": "Ranged"},
	"hubVow": {"ru": "Начальный обет", "en": "Starting vow"},
	"hubEnter": {"ru": "Войти в ночь", "en": "Enter the night"},
	"hubBack": {"ru": "Назад", "en": "Back"},
	"hubVowNone": {"ru": "Без обета", "en": "No vow"},
	"hubVowNoneText": {"ru": "Ни благословения, ни кары. Только ты и тьма.", "en": "Neither blessing nor scourge. Only you and the dark."},
	"vowBuff": {"ru": "Благословение", "en": "Blessing"},
	"vowDebuff": {"ru": "Кара", "en": "Scourge"},
	"hubPickMelee": {"ru": "Выбери оружие ближнего боя", "en": "Choose a melee weapon"},
	"hubPickRanged": {"ru": "Выбери оружие дальнего боя", "en": "Choose a ranged weapon"},
	"hubPickVow": {"ru": "Выбери обет", "en": "Choose a vow"},
	"startFrom": {"ru": "Начать с часа", "en": "Start from"},
	"how": {"ru": "Как играть", "en": "How to play"},
	"scores": {"ru": "Лучшие ночи", "en": "High scores"},
	"soundOn": {"ru": "Звук вкл", "en": "Sound on"},
	"soundOff": {"ru": "Звук выкл", "en": "Sound off"},
	"lang": {"ru": "Язык", "en": "Language"},
	"langName": {"ru": "Русский", "en": "English"},
	"tagline": {"ru": "Тебе сковали кости и отправили обратно вниз — допеть ночную молитву.", "en": "They wired your bones together and sent you back down to finish the night prayer."},
	"riseAgain": {"ru": "Восстать снова", "en": "Rise again"},
	"goDownAgain": {"ru": "Спуститься снова", "en": "Go down again"},
	"titleScreen": {"ru": "В главное меню", "en": "Title screen"},
	"goDownAgainNote": {"ru": "Тяжелее. Ты сохраняешь очки и мощи.", "en": "Harder. You keep your score and your relics."},
	"resume": {"ru": "Продолжить", "en": "Resume"},
	"paused": {"ru": "Пауза", "en": "Paused"},
	"abandon": {"ru": "Оставить этот заход", "en": "Abandon this run"},
	"shakeOn": {"ru": "Тряска экрана вкл", "en": "Screen shake on"},
	"shakeOff": {"ru": "Тряска экрана выкл", "en": "Screen shake off"},
	"pressAnyKey": {"ru": "Нажми любую клавишу, чтобы войти", "en": "Press any key to go in"},
	"tapToGoIn": {"ru": "Коснись, чтобы войти", "en": "Tap to go in"},
	"life": {"ru": "Жизнь", "en": "Life"},
	"corruption": {"ru": "Скверна", "en": "Corruption"},
	"inLight": {"ru": "на свету", "en": "in the light"},
	"inDark": {"ru": "во тьме", "en": "in the dark"},
	"riteHint": {"ru": "L — обряд", "en": "L rite"},
	"mapLabel": {"ru": "Карта этого часа", "en": "Map of this hour"},
	"score": {"ru": "очки", "en": "score"},
	"slain": {"ru": "убито", "en": "slain"},
	"pause": {"ru": "Пауза", "en": "Pause"},
	"howTitle": {"ru": "Как играть", "en": "How to play"},
	"back": {"ru": "Назад", "en": "Back"},
	"move": {"ru": "Движение", "en": "Move"},
	"moveKey": {"ru": "WASD или стрелки", "en": "WASD or arrows"},
	"moveText": {"ru": "Идти по комнате. У центрального стола нажми E.", "en": "Walk the room. Press E at the central table."},
	"meleeKey": {"ru": "J или левая кнопка мыши", "en": "J or left click"},
	"meleeText": {"ru": "Ударь выбранным оружием ближнего боя. Удерживай для особого приёма — у каждого оружия он свой.", "en": "Strike with your melee weapon. Hold for its special move — each weapon has its own."},
	"rangedKey": {"ru": "K или правая кнопка мыши", "en": "K or right click"},
	"rangedText": {"ru": "Выстрели из выбранного оружия дальнего боя. Удерживай, чтобы стрелять снова и снова.", "en": "Fire your ranged weapon. Hold to keep firing."},
	"stepKey": {"ru": "Пробел", "en": "Space"},
	"stepText": {"ru": "Пока ты в шаге, ничто не может тебя коснуться.", "en": "Nothing can touch you while you step."},
	"riteKey": {"ru": "L", "en": "L"},
	"riteText": {"ru": "Потрать 35 скверны, чтобы выжечь всё вокруг.", "en": "Spend 35 corruption to burn everything near you."},
	"ashName": {"ru": "Пепел", "en": "Ash"},
	"ashText": {"ru": "Удары ближнего боя отмечают врага пеплом. Особый приём (зажми удар и отпусти, а цепь — раскрути и отпусти) сбивает весь пепел разом и бьёт сильнее. Убийство сбиванием не пачкает.", "en": "Melee blows mark an enemy with ash. Each weapon’s special move (hold the strike, then let go; for the chain, whirl and release) tolls all the marks at once and hits harder. Kills by toll do not stain you."},
	"lightName": {"ru": "Свет", "en": "Light"},
	"lightText": {"ru": "Свет свечей гасит скверну, тьма питает её. Зажги погасшую свечу ударом ближнего боя, обрядом или огнём.", "en": "Candlelight drains corruption and darkness feeds it. Light a cold candle with a melee blow, the rite, or fire."},
	"rotName": {"ru": "Скверна", "en": "Corruption"},
	"rotText": {"ru": "После 40 ты бьёшь сильнее. После 70 — намного сильнее, и каждая рана считается за две. На 100 ты навсегда теряешь свечу жизни.", "en": "Past 40 you hit harder. Past 70 you hit much harder and every wound counts twice. At 100 you lose a candle of life for good."},
	"relicsName": {"ru": "Мощи", "en": "Relics"},
	"relicsText": {"ru": "Каждая кость делает тебя сильнее и сквернее. Подойди к центральному столу и нажми E, чтобы выбрать мощи; вход в комнату ничего не выдаёт автоматически.", "en": "Each bone makes you stronger and more corrupt. Approach the central table and press E to choose relics; entering the room grants nothing automatically."},
	"scoresTitle": {"ru": "Лучшие ночи", "en": "High scores"},
	"colScore": {"ru": "Очки", "en": "Score"},
	"colReached": {"ru": "Дошёл", "en": "Reached"},
	"colSlain": {"ru": "Убито", "en": "Slain"},
	"bishopSlain": {"ru": "епископ повержен", "en": "bishop slain"},
	"noScores": {"ru": "Ночь ещё не записана.", "en": "No night has been written down yet."},
	"takeRelic": {"ru": "Возьми мощи", "en": "Take a relic"},
	"corruptionFromTo": {"ru": "Скверна {a} – {b}", "en": "Corruption {a} – {b}"},
	"leaveRelics": {"ru": "Оставить их: −25 скверны и одна зажжённая свеча", "en": "Leave them: lose 25 corruption and relight a candle"},
	"kneelOnce": {"ru": "Один поклон", "en": "Kneel once"},
	"confess": {"ru": "Исповедаться", "en": "Confess"},
	"confessText": {"ru": "Скверна {a} – {b}.", "en": "Corruption {a} – {b}."},
	"kindle": {"ru": "Затеплить лампаду", "en": "Light a votive"},
	"kindleText": {"ru": "Вернуть две свечи жизни.", "en": "Relight two candles of life."},
	"kindleFull": {"ru": "Все свечи и так горят.", "en": "Every candle is already lit."},
	"giveBack": {"ru": "Вернуть кость", "en": "Give back a bone"},
	"giveBackText": {"ru": "Потерять {name}. Получить свечу жизни навсегда и сгореть целым.", "en": "Lose {name}. Gain a candle for good and burn whole."},
	"giveBackNone": {"ru": "Ты не несёшь мощей.", "en": "You carry no relics."},
	"walkOn": {"ru": "Идти дальше", "en": "Walk on"},
	"hourOf": {"ru": "Час {n} из V", "en": "Hour {n} of V"},
	"nightHour": {"ru": "Ночь {loop}, час {n}", "en": "Night {loop}, hour {n}"},
	"reached": {"ru": "Дошёл до", "en": "Reached"},
	"slainStat": {"ru": "Убито", "en": "Slain"},
	"tollsStat": {"ru": "Сбито пепла", "en": "Tolls rung"},
	"timeStat": {"ru": "Время", "en": "Time"},
	"relicsCarried": {"ru": "Мощи при себе", "en": "Relics carried"},
	"bestNight": {"ru": "твоя лучшая ночь", "en": "your best night"},
	"points": {"ru": "очков", "en": "points"},
	"laudsSung": {"ru": "Хвала отпета", "en": "Lauds is sung"},
	"cameApart": {"ru": "Ты рассыпался", "en": "You came apart"},
	"wonSub": {"ru": "Колокол звонит сам. Впервые за годы внутрь пробивается утро.", "en": "The bell rings on its own. For the first time in years, morning gets in."},
	"deadSub": {"ru": "Тебя соберут до следующего колокола. Ты пал в час {hour}.", "en": "They will gather you up before the next bell. You fell at {hour}."},
	"broken": {"ru": "Игра рисует комнаты через WebGL 2, а в этом браузере он отключён. Включи аппаратное ускорение или открой другой браузер.", "en": "This game draws its rooms with WebGL 2, and this browser has it switched off. Turn on hardware acceleration or try another browser."},
	"touchMove": {"ru": "Веди по левой части экрана, чтобы идти", "en": "Drag on the left to walk"},
	"touchMelee": {"ru": "Удар. Он зажигает погасшие свечи.", "en": "Strike. It lights cold candles."},
	"touchRanged": {"ru": "Дальний бой. Пробуй по урнам.", "en": "Ranged weapon. Try an urn."},
	"touchDash": {"ru": "Шаг сквозь опасность", "en": "Step through harm"},
	"touchRite": {"ru": "Обряд", "en": "Rite"},
	"btnMelee": {"ru": "Удар", "en": "Strike"},
	"btnRanged": {"ru": "Залп", "en": "Shot"},
	"btnDash": {"ru": "Шаг", "en": "Step"},
	"btnRite": {"ru": "Обряд", "en": "Rite"},
	"walkAria": {"ru": "Идти: веди, чтобы двигаться", "en": "Walk: drag to move"},
	"menuAria": {"ru": "Главное меню", "en": "Main menu"},
	"gameView": {"ru": "Игровое поле Marrow Vespers", "en": "Marrow Vespers game view"},
	"leftInPeaceT": {"ru": "Оставлено с миром", "en": "Left in peace"},
	"leftInPeaceS": {"ru": "Скверна отступает. Одна свеча зажжена вновь.", "en": "Corruption eases. One candle relit."},
	"confessedT": {"ru": "Исповедано", "en": "Confessed"},
	"confessedS": {"ru": "Скверна отпускает большую часть тебя.", "en": "The rot lets go of most of you."},
	"votiveT": {"ru": "Лампада зажжена", "en": "Votive lit"},
	"votiveS": {"ru": "Две свечи снова горят.", "en": "Two candles burn again."},
	"boneT": {"ru": "Кость возвращена", "en": "Bone returned"},
	"boneS": {"ru": "{name} — прощай. Ты горишь целым.", "en": "{name} is gone. You burn whole."},
	"notWoundT": {"ru": "Ни одной раны", "en": "Not one wound"},
	"laidT": {"ru": "Упокоено", "en": "Laid to rest"},
	"markedT": {"ru": "Отмечен пеплом", "en": "Marked with ash"},
	"markedS": {"ru": "Зажми удар и отпусти — особый приём собьёт весь пепел.", "en": "Hold the strike and let go — the special move tolls all the ash."},
	"darkT": {"ru": "Тьма кормит скверну", "en": "The dark feeds the rot"},
	"darkS": {"ru": "Стой у огня или зажги погасшую свечу ударом, огнём или обрядом.", "en": "Stand by a flame, or light a cold candle with a blow, fire or the rite."},
	"riteReadyT": {"ru": "Обряд готов", "en": "The rite is ready"},
	"riteReadyS": {"ru": "Нажми L — потратить 35 скверны и выжечь всё вокруг.", "en": "Press L to spend 35 corruption and burn everything near you."},
	"riteReadyTouch": {"ru": "Коснись чаши с пеплом — потрать 35 скверны и выжги всё вокруг.", "en": "Tap the ash bowl to spend 35 corruption and burn everything near you."},
	"rottingT": {"ru": "Скверна проросла", "en": "Rotting through"},
	"rottingS": {"ru": "Ты бьёшь на 40% сильнее. Каждая рана считается за две.", "en": "You strike 40% harder. Every wound counts twice."},
	"rotCandleT": {"ru": "Скверна забрала свечу", "en": "The rot takes a candle"},
	"rotCandleS": {"ru": "Сегодня она больше не загорится.", "en": "It will not burn again tonight."},
	"warded": {"ru": "Защищён", "en": "Warded"},
	"heKneels": {"ru": "Он на коленях", "en": "He kneels"},
	"bishopName": {"ru": "Епископ Малахия", "en": "Bishop Malachy"},
	"bishopCardSub": {"ru": "Мёртв девятнадцать лет и всё ещё не в земле", "en": "Dead nineteen years and still not in the ground"},
	"bishopBare": {"ru": "Малахия, обнажённый", "en": "Malachy, bared"},
	"bishopBareSub": {"ru": "Вот что скрывали ризы", "en": "This is what the vestments were holding in"},
	"whispers0": {"ru": "на колени", "en": "kneel"},
	"whispers1": {"ru": "открой", "en": "open"},
	"whispers2": {"ru": "мы — это ты", "en": "we are you"},
	"whispers3": {"ru": "положи это", "en": "put it down"},
	"whispers4": {"ru": "впусти нас", "en": "let us in"},
	"whispers5": {"ru": "останься", "en": "stay"},
	"bossBar": {"ru": "Здоровье: {name}", "en": "{name} health"},
	"fogToggle": {"ru": "Туман", "en": "Fog"},
	"fogOn": {"ru": "Туман вкл", "en": "Fog on"},
	"fogOff": {"ru": "Туман выкл", "en": "Fog off"},
	"hubHint": {"ru": "Подойди к пьедесталу и нажми E, чтобы выбрать оружие. Обет доступен на панели снаряжения; затем войди во врата на севере.", "en": "Stand by a pedestal and press E to choose a weapon. The vow is available in the loadout bar; then enter the north gate."},
	"hubPedestalHint": {"ru": "{name} · E — открыть", "en": "{name} · E — open"},
	"relicTableHint": {"ru": "E — взять мощи со стола", "en": "E — take relics from the table"},
	"chapelTableHint": {"ru": "E — поклониться столу", "en": "E — kneel at the table"},
	"basementDoorHint": {"ru": "Лестница ведёт в подвал", "en": "The stairs lead to the basement"},
	"basementExitHint": {"ru": "Подняться к рассвету", "en": "Climb towards the dawn"},
	"basementOpenT": {"ru": "Открылся проход в подвал", "en": "A passage to the basement opens"},
	"basementOpenS": {"ru": "За дверью видна лестница вниз.", "en": "Stairs descend beyond the door."},
	"basementName": {"ru": "Подвал", "en": "The Basement"},
	"basementSub": {"ru": "Холодная лестница ведёт к рассвету.", "en": "The cold stairs lead towards the dawn."},
	"hubReady": {"ru": "Ты готов войти в ночь.", "en": "You are ready to enter the night."},
	"hubNeed": {"ru": "Нужно выбрать оружие ближнего и дальнего боя.", "en": "Choose one melee and one ranged weapon first."},
	"hubChosen": {"ru": "Выбрано", "en": "Chosen"},
	"hubEmpty": {"ru": "не выбрано", "en": "not chosen"},
	"hubNoVow": {"ru": "без обета", "en": "no vow"},
	"hubEnterKeyHint": {"ru": "Enter — войти в ночь", "en": "Enter — enter the night"},
	"hubNeedMore": {"ru": "Сначала выбери оба оружия", "en": "Choose both weapons first"},
	"hubAltarMelee": {"ru": "Оружейная стойка", "en": "Weapon rack"},
	"hubAltarRanged": {"ru": "Стойка дальнобоя", "en": "Ranged rack"},
	"hubAltarVow": {"ru": "Обет", "en": "Vow"},
	"hubGate": {"ru": "Врата в ночь", "en": "Gate into the night"},
	"hubStepCloser": {"ru": "Подойди ближе", "en": "Step closer"},
	"hubPicked": {"ru": "Выбрано", "en": "Chosen"},
	"hubPick": {"ru": "Выбрать", "en": "Choose"},
	"hubPickOther": {"ru": "Сменить", "en": "Change"},
	"vowTaken": {"ru": "Обет принят", "en": "Vow taken"},
	"vowNoneToast": {"ru": "Без обета", "en": "No vow"},
	"prefs": {"ru": "Настройки", "en": "Settings"},
	"close": {"ru": "Закрыть", "en": "Close"},
	"statDmg": {"ru": "Урон", "en": "Damage"},
	"statSpeed": {"ru": "Скорость", "en": "Speed"},
	"statReach": {"ru": "Дальность", "en": "Reach"},
	"hubBeltMelee": {"ru": "Ближний бой", "en": "Melee"},
	"hubBeltRanged": {"ru": "Дальний бой", "en": "Ranged"},
	"hubBeltVow": {"ru": "Обет", "en": "Vow"},
	"hubDeny": {"ru": "Сначала выбери оружие ближнего и дальнего боя", "en": "Choose one melee and one ranged weapon first"},
	"hubEnterFrom": {"ru": "Войти в ночь", "en": "Enter the night"},
	"startFromHour": {"ru": "Начать с часа", "en": "Start from"},
	"tutMove": {"ru": "Идти по комнате", "en": "Walk the room"},
	"tutMelee": {"ru": "Удар ближним оружием: зажигает свечи и бьёт урны", "en": "Melee strike: lights candles and breaks urns"},
	"tutRanged": {"ru": "Выстрел из дальнего оружия", "en": "Fire your ranged weapon"},
	"tutDash": {"ru": "Шаг сквозь опасность", "en": "Step through harm"},
	"ariaLife": {"ru": "Жизнь", "en": "Life"},
	"ariaRot": {"ru": "Скверна", "en": "Corruption"},
	"ariaRelics": {"ru": "Мощи при себе", "en": "Relics carried"},
	"ariaScore": {"ru": "Очки: {n}", "en": "Score {n}"},
	"ariaWeapons": {"ru": "Оружие", "en": "Weapons"},
	"scoreMult": {"ru": "×{m}, убито {n}", "en": "×{m}, {n} slain"},
	"hourShort": {"ru": "Час {n}", "en": "Hour {n}"},
	"nightHourShort": {"ru": "Ночь {loop}, час {n}", "en": "Night {loop}, hour {n}"},
	"nightLabel": {"ru": "Ночь {n}", "en": "Night {n}"},
	"backToHub": {"ru": "Вернуться в придел", "en": "Back to the armoury"},
	"hubStartHour": {"ru": "Начать с часа: {hour}", "en": "Start from {hour}"},
	"hubArmoury": {"ru": "Оружейная", "en": "Armoury"},
	"hubVowTaken": {"ru": "Обет: {vow}", "en": "Vow: {vow}"},
	"tutRite": {"ru": "Обряд: выжечь всё вокруг (35 скверны)", "en": "Rite: burn everything near you (35 corruption)"},
	"hubInteract": {"ru": "E — открыть", "en": "E — open"},
	"gateLocked": {"ru": "Врата заперты, пока не выбраны оба оружия", "en": "The gate is shut until both weapons are chosen"},
	"clickToStart": {"ru": "Нажми, чтобы продолжить", "en": "Click or press any key"},
	"audioCredit": {"ru": "Звук: простые синтезированные тона", "en": "Audio: simple synthesized tones"},
	"finalHour": {"ru": "Последний час", "en": "The final hour"},
	"lvlMelee": {"ru": "Ближний бой", "en": "Melee"},
	"lvlRanged": {"ru": "Дальний бой", "en": "Ranged"},
	"lvlVow": {"ru": "Обет", "en": "Vow"},
	"perilT": {"ru": "Скверна у предела", "en": "Rot at the brink"},
	"perilS": {"ru": "Ещё немного — и она навсегда заберёт свечу жизни.", "en": "A little more and it will take a candle of life for good."},
	"tollWord": {"ru": "ЗВОН", "en": "TOLL"},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()


func t(key: String) -> String:
	if not STR.has(key):
		return key
	return STR[key].get(lang, STR[key].get("ru", key))


## Picks the string for the active language from a bilingual {ru, en} dictionary.
func s(d) -> String:
	if d is String:
		return d
	if d == null:
		return ""
	return d.get(lang, d.get("ru", d.get("en", "")))


## Fills {name} holes in a bilingual string.
func fmt(d, vars: Dictionary) -> String:
	var out := s(d)
	for k in vars:
		out = out.replace("{" + str(k) + "}", str(vars[k]))
	return out


func fmt_t(key: String, vars: Dictionary) -> String:
	var out := t(key)
	for k in vars:
		out = out.replace("{" + str(k) + "}", str(vars[k]))
	return out


func set_lang(l: String, persist: bool = true) -> void:
	if l != "ru" and l != "en":
		return
	if l == lang:
		return
	lang = l
	if persist:
		Save.set_value("lang", lang)
	lang_changed.emit()


func toggle_lang() -> void:
	set_lang("en" if lang == "ru" else "ru")


func _add_action(action: String, keys: Array, mouse_buttons: Array = []) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.35)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for b in mouse_buttons:
		var mb := InputEventMouseButton.new()
		mb.button_index = b
		InputMap.action_add_event(action, mb)


func _setup_input() -> void:
	_add_action("mv_up", [KEY_W, KEY_UP])
	_add_action("mv_down", [KEY_S, KEY_DOWN])
	_add_action("mv_left", [KEY_A, KEY_LEFT])
	_add_action("mv_right", [KEY_D, KEY_RIGHT])
	_add_action("melee", [KEY_J, KEY_Z], [MOUSE_BUTTON_LEFT])
	_add_action("ranged", [KEY_K, KEY_X], [MOUSE_BUTTON_RIGHT])
	_add_action("dash", [KEY_SPACE, KEY_C])
	_add_action("rite", [KEY_L, KEY_V])
	_add_action("interact", [KEY_E, KEY_F])
	_add_action("pause", [KEY_ESCAPE, KEY_P])
	_add_action("mute", [KEY_M])
