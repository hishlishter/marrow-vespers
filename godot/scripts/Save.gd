extends Node
## Persistent preferences and high scores (ConfigFile at user://marrow.cfg).

signal changed

const PATH := "user://marrow.cfg"

var scores: Array = []
var unlocked: int = 0
var muted: bool = false
var shake: bool = true
var fog: bool = true
var lang: String = "ru"
# The armoury loadout: chosen melee, ranged and vow ("" = none yet / no vow).
var loadout_melee: String = ""
var loadout_ranged: String = ""
var loadout_vow: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	Loc.lang = lang


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	scores = cfg.get_value("marrow", "scores", [])
	unlocked = int(cfg.get_value("marrow", "unlocked", 0))
	muted = bool(cfg.get_value("marrow", "muted", false))
	shake = bool(cfg.get_value("marrow", "shake", true))
	fog = bool(cfg.get_value("marrow", "fog", true))
	var l := str(cfg.get_value("marrow", "lang", "ru"))
	lang = l if l == "en" else "ru"
	loadout_melee = str(cfg.get_value("marrow", "loadout_melee", ""))
	loadout_ranged = str(cfg.get_value("marrow", "loadout_ranged", ""))
	loadout_vow = str(cfg.get_value("marrow", "loadout_vow", ""))
	if not loadout_melee in Content.MELEE:
		loadout_melee = ""
	if not loadout_ranged in Content.RANGED:
		loadout_ranged = ""
	if loadout_vow != "" and Content.vow_by_id(loadout_vow) == null:
		loadout_vow = ""
	# Keep only sane score rows.
	var clean: Array = []
	for row in scores:
		if row is Dictionary and row.has("score"):
			clean.append(row)
	scores = clean.slice(0, 8)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("marrow", "scores", scores)
	cfg.set_value("marrow", "unlocked", unlocked)
	cfg.set_value("marrow", "muted", muted)
	cfg.set_value("marrow", "shake", shake)
	cfg.set_value("marrow", "fog", fog)
	cfg.set_value("marrow", "lang", Loc.lang)
	cfg.set_value("marrow", "loadout_melee", loadout_melee)
	cfg.set_value("marrow", "loadout_ranged", loadout_ranged)
	cfg.set_value("marrow", "loadout_vow", loadout_vow)
	cfg.save(PATH)


## Remembers the armoury loadout between sessions.
func set_loadout(melee: String, ranged: String, vow: String) -> void:
	loadout_melee = melee if melee in Content.MELEE else ""
	loadout_ranged = ranged if ranged in Content.RANGED else ""
	loadout_vow = vow if (vow != "" and Content.vow_by_id(vow) != null) else ""
	_save()


func set_value(key: String, value) -> void:
	match key:
		"scores":
			scores = value
		"unlocked":
			unlocked = int(value)
		"muted":
			muted = bool(value)
		"shake":
			shake = bool(value)
		"fog":
			fog = bool(value)
		"lang":
			lang = str(value)
	_save()
	changed.emit()


func toggle_mute() -> bool:
	muted = not muted
	_save()
	changed.emit()
	return muted


func toggle_shake() -> bool:
	shake = not shake
	_save()
	changed.emit()
	return shake


func toggle_fog() -> bool:
	fog = not fog
	_save()
	changed.emit()
	return fog


func toggle_lang() -> void:
	Loc.set_lang("en" if Loc.lang == "ru" else "ru")
	lang = Loc.lang
	_save()
	changed.emit()


## Records a finished run; keeps the best eight nights.
func record_run(score: int, hour_label: String, kills: int, won: bool) -> bool:
	var at := int(Time.get_unix_time_from_system() * 1000.0)
	var row := {"score": score, "hour": hour_label, "kills": kills, "won": won, "at": at}
	var best_score := 0
	for s in scores:
		best_score = maxi(best_score, int(s.get("score", 0)))
	var best := score > 0 and score >= best_score
	var all := scores.duplicate()
	all.append(row)
	all.sort_custom(func(a, b): return int(a.get("score", 0)) > int(b.get("score", 0)))
	scores = all.slice(0, 8)
	_save()
	changed.emit()
	return best


## Removes a just-recorded run when the player chooses to descend and replace
## that result with the harder night's ending (the web build does the same).
func drop_score(score: int) -> void:
	var kept: Array = []
	for s in scores:
		if int(s.get("score", -1)) != score:
			kept.append(s)
	scores = kept
	_save()
	changed.emit()
