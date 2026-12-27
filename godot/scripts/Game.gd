class_name Game
extends RefCounted
## One run of the night: floor climbing, waves, scoring, ash and tolls,
## corruption, relics, chapel, the boss cinematic and the camera.
## Ported and condensed from src/game/game.ts.

const VIEW_W := 640.0
const VIEW_H := 360.0
const HURT_INV := 1.1
## Doors sit on the room edge while collision keeps the monk 29–45 px inside,
## so the trigger band must reach the nearest reachable position.
const DOOR_TRIGGER_RADIUS := 48.0

var main = null
var rng: Iso.Rng = Iso.Rng.new(1)
var hour := 0
var loop := 0
var nodes: Array = []
var node: Dictionary = {}
var node_id := 0
var room: RoomData = null
var player: Player = Player.new()
var melee_id := "flail"
var ranged_id := "xbow"
var vow_id := ""
var mods: Dictionary = {}
var relics: Array = []
var max_hp_base := 5
var lost_candles := 0

var score := 0
var combo := 0
var comboT := 0.0
var kills := 0
var tolls := 0
var run_t := 0.0
var stage := 1
var depth := 0
var power := 1.0
var haste := 1.0
var mult := 1

var foes: Array = []
var shots: Array = []
var hazards: Array = []
var fx: Array = []
var drops: Array = []
var toasts: Array = []

var locked := false
var lit := false
var lit_val := 0.0
var wave_i := 0
var wave_timer := 0.0
var hurt_this_room := false
var ward_used := false
var clapper_n := 0
var rot_marks := {"r35": false, "r40": false, "r70": false}
var dark_warned := false
var time := 0.0

var cam := Vector2.ZERO
var cam_target := Vector2.ZERO
var shake_t := 0.0
var shake_amp := 0.0
var dawn := 0.0
var wash_col := Color(0.0, 0.0, 0.0)
var wash_a := 0.0
## Shutter-of-tiles fade drawn by the post pass after a room is entered.
var fade := 0.0
var cine := ""
var boss: Enemy = null
var room_t := 0.0

var awaiting_hour := true
var pending_relic: Array = []
var pending_chapel := false
var pending_dead := false
var pending_won := false
var pending_dead_t := 0.0
var last_best := false
var last_won := false


func _init(main_ref = null) -> void:
	main = main_ref
	mods = Content.base_mods()


# ------------------------------------------------------------------ run setup

func new_run(from_hour: int, p_melee: String, p_ranged: String, p_vow: String) -> void:
	melee_id = p_melee
	ranged_id = p_ranged
	vow_id = p_vow
	relics.clear()
	score = 0
	combo = 0
	comboT = 0.0
	kills = 0
	tolls = 0
	run_t = 0.0
	loop = 0
	lost_candles = 0
	rot_marks = {"r35": false, "r40": false, "r70": false}
	pending_relic = []
	pending_chapel = false
	pending_dead = false
	pending_won = false
	pending_dead_t = 0.0
	last_best = false
	last_won = false
	rebuild_mods()
	player = Player.new()
	player.max_hp = player.max_hp
	player.max_hp = max_hp_base
	player.hp = float(player.max_hp)
	player.rot = 0.0
	player.dead = false
	player.dead_t = 0.0
	player.inv = 0.0
	UpdatePower()
	rng = Iso.Rng.new(int(Time.get_ticks_usec()) & 0x7FFFFFFF)
	# Starting late: carry the relics an earlier hour would have given.
	var start_h: int = clampi(from_hour, 0, 4)
	if start_h > 0:
		for i in start_h * 2:
			var pool := roll_relics(1)
			if pool.is_empty():
				break
			relics.append(str(pool[0]))
		rebuild_mods()
		player.hp = float(player.max_hp)
	go_hour(start_h)


## Rebuilds all derived modifiers from the starting vow and the relics carried.
func rebuild_mods() -> void:
	mods = Content.base_mods()
	mods = Content.apply_vow(mods, vow_id)
	var mh := 5
	if vow_id == "candle":
		mh += 1
	for id in relics:
		match str(id):
			"knuckles":
				mods.slam *= 1.3
			"rib":
				mh += 1
			"femur":
				mods.speed *= 1.14
			"spine":
				mods.reach *= 1.22
			"tooth":
				mods.crit += 1.0 / 6.0
			"skullcap":
				mods.ashMax += 2
			"socket":
				mods.shards = true
			"marrow":
				mods.marrow = true
			"collar":
				mods.steps += 1
			"sacrum":
				mods.martyr = true
			"rosary":
				mods.rosary = true
			"shin":
				mods.trail = true
			"clapper":
				mods.clapper = true
			"scapula":
				mods.ward = true
	max_hp_base = mini(12, mh)
	if player != null:
		player.max_hp = maxi(1, max_hp_base - lost_candles)
		player.hp = minf(player.hp, float(player.max_hp))
	UpdatePower()


func UpdatePower() -> void:
	var r: float = player.rot if player != null else 0.0
	power = 1.4 if r >= float(Content.ROT_PERIL) else (1.18 if r >= float(Content.ROT_TAINT) else 1.0)


func go_hour(h: int, keep_cam: bool = false) -> void:
	hour = clampi(h, 0, 4)
	stage = hour + 1
	depth = hour + loop * 5
	haste = maxf(0.62, 1.0 - depth * 0.04)
	if hour > Save.unlocked:
		Save.set_value("unlocked", hour)
	rng = Iso.Rng.new(hash("floor:%d:%d:%d" % [hour, loop, Time.get_ticks_usec()]) & 0x7FFFFFFF)
	nodes = Dungeon.gen_floor(rng, hour, loop)
	foes.clear()
	shots.clear()
	hazards.clear()
	fx.clear()
	drops.clear()
	toasts.clear()
	boss = null
	cine = ""
	dawn = 0.0
	node_id = 0
	load_room(nodes[0], "")
	awaiting_hour = true
	UpdatePower()


func load_room(p_node: Dictionary, from_dir: String) -> void:
	node = p_node
	node_id = int(node.id)
	node.visited = true
	node.seen = true
	for d in node.links:
		var other: Dictionary = nodes[int(node.links[d])]
		# The basement is not known until the bishop's exit is revealed.
		if str(node.kind) == "boss" and str(other.kind) == "basement" and not bool(node.get("cleared", false)):
			continue
		other.seen = true
	var rr := Iso.Rng.new(hash("%d:%d:%d:%d" % [hour, loop, node_id, 7919]) & 0x7FFFFFFF)
	room = RoomData.build(node, hour, loop, rr)
	# Link metadata is filled by Game because RoomData only receives the node,
	# not the complete floor graph. The basement door stays hidden until the
	# bishop is actually dead.
	for d in room.doors:
		var target: Dictionary = nodes[int(d.to)]
		d["target_kind"] = str(target.kind)
		if room.kind == "boss" and str(target.kind) == "basement":
			d["hidden"] = not bool(node.get("cleared", false))
			d["open"] = bool(node.get("cleared", false))
			# The visible arch is decorative; the staircase owns the transition.
			# This prevents the door trigger from bypassing staircase arming.
			d["stairs_only"] = true
	if room.kind == "basement":
		room.exit = {"x": room.w * 0.5, "y": room.h * 0.22, "kind": "victory", "finish": true, "dir": "n"}
	locked = room.kind in ["combat", "warden", "boss"] and not bool(node.cleared)
	set_doors(not locked)
	if room.kind == "boss" and bool(node.get("cleared", false)):
		_reveal_boss_exit()
	elif room.kind == "warden" and bool(node.get("cleared", false)):
		_reveal_warden_exit()
	var pos := Vector2(room.w * 0.5, room.h - 96.0)
	if from_dir != "":
		var od: String = Dungeon.OPPOSITE[from_dir]
		pos = room.inward_point_of(od, 54.0)
		if not room.point_free(pos.x, pos.y, Player.R + 3.0):
			pos = room.free_spot(rr, pos.x, pos.y, 16.0, 0.0, 90, pos.x, pos.y, 76.0)
		pos = room.resolve(pos, Player.R)
	else:
		if room.kind == "boss":
			pos = Vector2(room.w * 0.5, room.h - 74.0)
		pos = room.resolve(pos, Player.R)
	player.x = pos.x
	player.y = pos.y
	# A staircase is armed only after the player has had a chance to leave the
	# entry threshold. In particular, returning from the basement must not
	# immediately send the player back down the stairs.
	if not room.exit.is_empty():
		room.exit["armed"] = _dist(pos.x, pos.y, float(room.exit.x), float(room.exit.y)) > 76.0
	player.z = 0.0
	player.face = -PI * 0.5 if from_dir == "" else _face_inward(from_dir)
	# Update the hand anchor with the new facing immediately; the first rendered
	# frame after a door transition must not retain the previous room's pose.
	player.look = Iso.octant(player.face)
	var spawn_look: Array = Player.LOOKS[player.look]
	player.flip = bool(spawn_look[1])
	player.hand = Vector2(float(spawn_look[2]), float(spawn_look[3]))
	player.reset_room(int(mods.steps))
	player.dead = false
	player.dead_t = 0.0
	player.inv = 0.0
	foes.clear()
	shots.clear()
	hazards.clear()
	fx.clear()
	drops.clear()
	wave_i = 0
	wave_timer = 0.5
	hurt_this_room = false
	ward_used = false
	clapper_n = 0
	room_t = 0.0
	lit_val = 0.0
	lit = false
	dark_warned = false
	cine = ""
	boss = null
	dawn = 0.0
	if locked:
		if room.kind == "boss":
			boss = Enemy.make("bishop", false, true, depth, loop, rr, hour)
			boss.x = room.w * 0.5
			boss.y = 150.0
			boss.z = 18.0
			foes.append(boss)
			cine = "intro"
			wave_timer = 9999.0
			Sfx.play("roar", 0.6, 0.9)
		else:
			wave_timer = 0.55
	# Relic choices are deliberately not granted on entry. The central table
	# is touched and opened with the interact action (see interact()).
	fade = 1.0
	snap_cam()
	if room.kind == "basement" and not bool(node.get("basement_announced", false)):
		node["basement_announced"] = true
		toast("basementName", "basementSub", "gold")


func _face_inward(from_dir: String) -> float:
	# from_dir is the door in the PREVIOUS room. The player enters the new
	# room through its opposite door, so face away from that entry threshold.
	match from_dir:
		"n":
			return -PI * 0.5
		"s":
			return PI * 0.5
		"e":
			return 0.0
		"w":
			return PI
	return -PI * 0.5


func set_doors(open: bool) -> void:
	if room == null:
		return
	for d in room.doors:
		d.open = open


func enter_node(target_id: int, from_dir: String) -> void:
	if target_id < 0 or target_id >= nodes.size():
		return
	Sfx.play("stone", 1.0, 0.6)
	load_room(nodes[target_id], from_dir)


func start_hour() -> void:
	awaiting_hour = false
	Sfx.play("open", 1.0, 0.7)


func hour_advance() -> void:
	if hour >= 4:
		return
	score += 150 * stage
	go_hour(hour + 1)
	Sfx.play("gate", 1.0, 0.8)


# --------------------------------------------------------------------- update

func update(dt: float) -> void:
	time += dt
	shake_t = maxf(0.0, shake_t - dt)
	wash_a = maxf(0.0, wash_a - dt * 1.5)
	fade = maxf(0.0, fade - dt * 4.5)
	# Toasts.
	var ti := toasts.size() - 1
	while ti >= 0:
		toasts[ti].t += dt
		if toasts[ti].t >= float(toasts[ti].dur):
			toasts.remove_at(ti)
		ti -= 1
	update_fx(dt)
	update_cine()
	if player.dead:
		player.update(self, dt)
		update_cam(dt)
		if pending_dead_t > 0.0:
			pending_dead_t -= dt
			if pending_dead_t <= 0.0:
				pending_dead = true
		return
	run_t += dt
	# Combo fades if no kill follows.
	if comboT > 0.0:
		comboT -= dt
		if comboT <= 0.0:
			combo = 0
			comboT = 0.0
			mult = 1
	elif combo > 0:
		combo = 0
		mult = 1
	# Like the web build: while the bishop is speaking or turning, the monk stands frozen.
	if not cinema():
		player.update(self, dt)
	update_cam(dt)
	update_cine()
	# Foes.
	for e in foes.duplicate():
		if e.gone:
			continue
		e.update(self, dt)
	var kept: Array = []
	for e in foes:
		if not e.dead or (e.is_boss and not e.gone):
			kept.append(e)
	foes = kept
	update_shots(dt)
	update_hazards(dt)
	update_drops(dt)
	if not player.dead:
		update_room(dt)
	update_cine()


func update_cine() -> void:
	if boss != null and not boss.gone:
		if boss.cine_kind == "intro" or boss.cine_kind == "turn" or boss.cine_kind == "end":
			cine = boss.cine_kind
		else:
			cine = ""
	else:
		cine = ""


func cinema() -> bool:
	return cine != ""


func cine_ended(kind: String) -> void:
	if kind == "intro":
		toast("bishopName", "")
	elif kind == "turn":
		toast("bishopBare", "")


func update_room(dt: float) -> void:
	room_t += dt
	# Waves: spawn the next one once the room is empty.
	if not bool(node.cleared):
		wave_timer -= dt
		if foes.is_empty() and wave_timer <= 0.0 and room.kind != "boss":
			if wave_i < room.waves.size():
				_spawn_wave(room.waves[wave_i])
				wave_i += 1
				wave_timer = 1.5
			else:
				_clear_room()
	# Candle light at the vessel's feet.
	lit_val = candle_light_at(player.x, player.y)
	lit = lit_val > 0.13
	if locked:
		if lit:
			add_rot(-0.7 * dt)
		else:
			add_rot(2.8 * (1.0 + depth * 0.06) * (0.5 if mods.marrow else 1.0) * float(mods.rotFromDark) * dt)
			if not dark_warned:
				dark_warned = true
				toast("darkT", "darkS")
	elif lit:
		add_rot(-0.5 * dt)
	# Corrupt pools on the floor.
	for q in room.pools:
		if _dist(player.x, player.y, float(q.x), float(q.y)) < float(q.r):
			add_rot(9.0 * dt)
	# Central tables are touched, not automatic reward dispensers. The player
	# must stand beside one and press E/F to open its panel.
	if room.kind == "relic" or room.kind == "chapel":
		if not room.altar.is_empty():
			var ad := _dist(player.x, player.y, float(room.altar.x), float(room.altar.y))
			room.altar["touched"] = ad < 64.0
			if room.kind == "chapel" and ad > 86.0:
				room.altar["armed"] = true
	if Input.is_action_just_pressed("interact") and interact():
		return
	# The gate that opens after a warden falls, the boss's staircase, and the
	# final staircase in the basement all use the same proximity trigger.
	if not room.exit.is_empty():
		var exit_data: Dictionary = room.exit.duplicate()
		var exit_distance := _dist(player.x, player.y, float(exit_data.x), float(exit_data.y))
		if not bool(room.exit.get("armed", true)) and exit_distance > 76.0:
			room.exit["armed"] = true
		if bool(room.exit.get("armed", true)) and exit_distance < 44.0:
			room.exit = {}
			if bool(exit_data.get("finish", false)):
				finish_run(true)
			elif exit_data.has("to"):
				enter_node(int(exit_data.to), str(exit_data.get("dir", "")))
			else:
				hour_advance()
			return
	# Doors.
	if not locked:
		var d: Dictionary = room.touched_door(Vector2(player.x, player.y), DOOR_TRIGGER_RADIUS)
		if not d.is_empty():
			var target := int(d.to)
			var from_dir := str(d.dir)
			enter_node(target, from_dir)
			return


func _spawn_wave(wave: Array) -> void:
	var i := 0
	for req in wave:
		var pos: Vector2 = room.free_spot(rng, player.x, player.y, 13.0, 150.0)
		var e := Enemy.make(str(req.kind), bool(req.elite), bool(req.warden), depth, loop, rng, hour)
		e.x = pos.x
		e.y = pos.y
		e.spawn = 0.9 + i * 0.14
		e.spawn_t = e.spawn
		foes.append(e)
		add_fx({"kind": "ring", "x": pos.x, "y": pos.y, "z": 4.0, "dur": 0.8, "r": 6.0, "r1": 34.0, "color": Color(0.95, 0.3, 0.22)})
		i += 1
	Sfx.play("rise", 1.0, 0.7)


func spawn_add(kind: String, elite: bool, x: float, y: float, delay: float = 0.6) -> void:
	if foes.size() >= 22:
		return
	var e := Enemy.make(kind, elite, false, depth, loop, rng, hour)
	e.x = clampf(x, 40.0, room.w - 40.0)
	e.y = clampf(y, 46.0, room.h - 40.0)
	e.spawn = delay
	e.spawn_t = delay
	foes.append(e)
	add_fx({"kind": "ring", "x": e.x, "y": e.y, "z": 4.0, "dur": 0.7, "r": 6.0, "r1": 30.0, "color": Color(0.95, 0.3, 0.22)})


func _clear_room() -> void:
	if bool(node.cleared):
		return
	node.cleared = true
	locked = false
	set_doors(true)
	var gain := 60 * stage
	if room.kind == "warden":
		gain = 250 * stage
		_reveal_warden_exit()
		add_fx({"kind": "ring", "x": room.w * 0.5, "y": 60.0, "z": 16.0, "dur": 1.6, "r": 10.0, "r1": 120.0, "color": Color(1.0, 0.82, 0.45)})
	if not hurt_this_room:
		gain += 120 * stage
		toast("notWoundT", "")
	score += gain
	# Every cold candle left in the hall kindles now that the room is safe.
	for c in room.candles:
		if not c.lit:
			light_candle(c, true)
	add_rot(-3.0)
	Sfx.play("clear", 1.0, 0.8)
	Sfx.play("open", 1.0, 0.7)
	add_fx({"kind": "say", "x": player.x, "y": player.y, "z": 46.0, "dur": 1.1, "text": "+" + str(gain), "color": Style.GOLD})


func UpdatePowerSafe() -> void:
	UpdatePower()


func update_drops(dt: float) -> void:
	var i := drops.size() - 1
	while i >= 0:
		var d: Dictionary = drops[i]
		d.t += dt
		d.z = 7.0 + sin(float(d.t) * 5.0) * 2.0
		if float(d.t) > 0.35 and _dist(player.x, player.y, float(d.x), float(d.y)) < 28.0:
			var got := false
			if d.kind == "candle":
				if player.hp < float(player.max_hp) - 0.01:
					player.hp = minf(float(player.max_hp), player.hp + 1.0)
					add_fx({"kind": "say", "x": d.x, "y": d.y, "z": 30.0, "dur": 0.9, "text": "+1", "color": Style.FLAME})
				else:
					score += 60
					add_fx({"kind": "say", "x": d.x, "y": d.y, "z": 30.0, "dur": 0.9, "text": "+60", "color": Style.GOLD})
				got = true
			elif d.kind == "shard":
				score += 80
				add_fx({"kind": "say", "x": d.x, "y": d.y, "z": 30.0, "dur": 0.9, "text": "+80", "color": Style.GOLD})
				got = true
			if got:
				Sfx.play("pick", 1.0, 0.8)
				add_fx({"kind": "ring", "x": d.x, "y": d.y, "z": d.z, "dur": 0.4, "r": 4.0, "r1": 26.0, "color": Style.FLAME})
				drops.remove_at(i)
		i -= 1


# ------------------------------------------------------------ corruption / rot

func add_rot(v: float) -> void:
	if player.dead or v == 0.0:
		return
	player.rot = clampf(player.rot + v, 0.0, 100.0)
	if v > 0.0:
		if player.rot >= float(Content.RITE_COST) and not bool(rot_marks.r35):
			rot_marks.r35 = true
			toast("riteReadyT", "riteReadyS", "flame")
			Sfx.play("pick", 1.2, 0.6)
		if player.rot >= float(Content.ROT_TAINT) and not bool(rot_marks.r40):
			rot_marks.r40 = true
			toast("rottingT", "rottingS", "rot")
		if player.rot >= float(Content.ROT_PERIL) and not bool(rot_marks.r70):
			rot_marks.r70 = true
			toast("perilT", "perilS", "rot")
		if player.rot >= 100.0:
			_claim()
	else:
		if player.rot < float(Content.RITE_COST) - 4.0:
			rot_marks.r35 = false
		if player.rot < float(Content.ROT_TAINT) - 6.0:
			rot_marks.r40 = false
		if player.rot < float(Content.ROT_PERIL) - 6.0:
			rot_marks.r70 = false
	UpdatePower()


func _claim() -> void:
	lost_candles = mini(lost_candles + 1, maxi(0, max_hp_base - 1))
	player.max_hp = maxi(1, max_hp_base - lost_candles)
	player.hp = minf(player.hp, float(player.max_hp))
	player.rot = 50.0
	rot_marks.r70 = false
	rot_marks.r40 = true
	rot_marks.r35 = true
	Sfx.play("claim", 0.9, 1.0)
	shake(10.0)
	flash_screen(Color("#7da057"), 0.5)
	add_fx({"kind": "ring", "x": player.x, "y": player.y, "z": 14.0, "dur": 0.7, "r": 16.0, "r1": 160.0, "color": Color(0.72, 0.9, 0.4)})
	add_fx({"kind": "shock", "x": player.x, "y": player.y, "z": 4.0, "dur": 0.5, "r": 20.0, "r1": 150.0, "color": Color(0.72, 0.9, 0.4)})
	add_fx({"kind": "burst", "x": player.x, "y": player.y, "z": 22.0, "dur": 0.6, "r": 60.0, "color": Color(0.72, 0.9, 0.4), "n": 26})
	toast("rotCandleT", "rotCandleS", "rot")
	for e in foes.duplicate():
		if e.dead:
			continue
		if _dist(e.x, e.y, player.x, player.y) < 150.0 + e.r:
			strike(e, 45.0, {"crit": false, "a": atan2(e.y - player.y, e.x - player.x), "kb": 260.0, "posture": 0.5})
	UpdatePower()


# -------------------------------------------------------------------- candles

func candle_light_at(x: float, y: float) -> float:
	var total := 0.0
	var g2 := Content.GLOW * Content.GLOW
	for c in room.candles:
		if not c.lit:
			continue
		var dx: float = float(c.x) - x
		var dy: float = float(c.y) - y
		var d2 := dx * dx + dy * dy
		if d2 < g2:
			var t := 1.0 - d2 / g2
			total += t * t
	for h in hazards:
		if h.kind == "fire" and h.get("friendly", false) and float(h.life) > 0.0:
			var dx2: float = float(h.x) - x
			var dy2: float = float(h.y) - y
			var d := sqrt(dx2 * dx2 + dy2 * dy2)
			if d < 110.0:
				total += 0.55 * (1.0 - d / 110.0)
	return total


func light_candle(c: Dictionary, quiet: bool = false) -> void:
	if bool(c.lit):
		return
	c.lit = true
	c.delay = 0.0
	if not quiet:
		score += 5 * stage
		add_rot(-3.0)
		Sfx.play("light", 1.0, 0.7)
	add_fx({"kind": "ring", "x": float(c.x), "y": float(c.y), "z": 44.0, "dur": 0.5, "r": 4.0, "r1": 30.0, "color": Color(1.0, 0.78, 0.42)})
	add_fx({"kind": "burst", "x": float(c.x), "y": float(c.y), "z": 46.0, "dur": 0.5, "r": 18.0, "color": Color(1.0, 0.8, 0.45), "n": 6})


func snuff_candle(c: Dictionary, by_enemy: bool = true) -> void:
	if not bool(c.lit):
		return
	c.lit = false
	add_fx({"kind": "puff", "x": float(c.x), "y": float(c.y), "z": 46.0, "dur": 0.5, "r": 12.0, "color": Color(0.4, 0.38, 0.48)})
	if by_enemy:
		Sfx.play("snuff", 1.0, 0.7)


func snuff_all_candles() -> void:
	var any_lit := false
	for c in room.candles:
		if bool(c.lit):
			c.lit = false
			any_lit = true
			add_fx({"kind": "puff", "x": float(c.x), "y": float(c.y), "z": 46.0, "dur": 0.7, "r": 16.0, "color": Color(0.45, 0.4, 0.5)})
	if any_lit:
		Sfx.play("snuff", 0.7, 0.9)


func light_candles_in(x: float, y: float, radius: float, quiet: bool = false) -> int:
	var n := 0
	for c in room.candles:
		if not bool(c.lit) and _dist(float(c.x), float(c.y), x, y) < radius:
			light_candle(c, quiet)
			n += 1
	return n


func nearest_lit_candle(x: float, y: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for c in room.candles:
		if not bool(c.lit):
			continue
		var d := _dist(float(c.x), float(c.y), x, y)
		if d < best_d:
			best_d = d
			best = c
	return best


func nearest_cold_candle(x: float, y: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for c in room.candles:
		if bool(c.lit):
			continue
		var d := _dist(float(c.x), float(c.y), x, y)
		if d < best_d:
			best_d = d
			best = c
	return best


# -------------------------------------------------------------- relics/chapel

## The central table is a proximity interaction, never an on-entry reward.
func near_altar() -> Dictionary:
	if room == null or room.altar.is_empty():
		return {}
	if room.kind != "relic" and room.kind != "chapel":
		return {}
	if _dist(player.x, player.y, float(room.altar.x), float(room.altar.y)) > 64.0:
		return {}
	return room.altar


func interact() -> bool:
	var table := near_altar()
	if table.is_empty():
		return false
	if room.kind == "relic":
		if bool(node.get("relic_used", false)) or not pending_relic.is_empty():
			return false
		pending_relic = roll_relics(3)
		if pending_relic.is_empty():
			# There is nothing left to offer, so do not leave a dead interaction
			# prompting the player on every visit.
			node["relic_used"] = true
			room.altar["used"] = true
			return false
		Sfx.play("ui", 1.0, 0.7)
		return true
	if room.kind == "chapel":
		if bool(room.altar.get("used", false)):
			return false
		room.altar["armed"] = false
		pending_chapel = true
		Sfx.play("ui", 1.0, 0.7)
		return true
	return false


func interaction_hint() -> String:
	if room == null:
		return ""
	var table := near_altar()
	if not table.is_empty():
		if room.kind == "relic" and not bool(node.get("relic_used", false)):
			return Loc.t("relicTableHint")
		if room.kind == "chapel" and not bool(room.altar.get("used", false)):
			return Loc.t("chapelTableHint")
	if not room.exit.is_empty() and _dist(player.x, player.y, float(room.exit.x), float(room.exit.y)) < 76.0:
		if bool(room.exit.get("finish", false)):
			return Loc.t("basementExitHint")
		if room.exit.has("to"):
			return Loc.t("basementDoorHint")
	return ""


func roll_relics(n: int) -> Array:
	var pool: Array = []
	for r in Content.RELICS:
		var have := 0
		for id in relics:
			if id == r.id:
				have += 1
		if have < int(r.max):
			pool.append(str(r.id))
	rng.shuffle(pool)
	var out: Array = []
	for i in mini(n, pool.size()):
		out.append(pool[i])
	return out


func relic_cost(id: String) -> int:
	return int(round(float(Content.relic_by_id(id).rot) * float(mods.vowRot)))


func _consume_relic_table() -> void:
	# The table is spent when the player resolves the offer, not merely when it
	# is opened. RoomData is rebuilt on entry, so persist the same state on the
	# floor node as well as on the current altar.
	if room == null or room.kind != "relic":
		return
	if not node.is_empty():
		node["relic_used"] = true
	if not room.altar.is_empty():
		room.altar["used"] = true


func choose_relic(id: String) -> void:
	if id == "":
		skip_relic()
		return
	if not pending_relic.has(id):
		return
	pending_relic = []
	_consume_relic_table()
	relics.append(id)
	rebuild_mods()
	if id == "rib":
		player.hp = minf(float(player.max_hp), player.hp + 2.0)
	add_rot(float(relic_cost(id)))
	score += 50 * stage
	Sfx.play("relic", 1.0, 0.9)
	toast_text(str(Content.relic_by_id(id).name.get(Loc.lang, "")), str(Content.relic_by_id(id).text.get(Loc.lang, "")), "gold")


func skip_relic() -> void:
	if not pending_relic.is_empty():
		_consume_relic_table()
	pending_relic = []
	add_rot(-25.0)
	if player.hp < float(player.max_hp) - 0.01:
		player.hp = minf(float(player.max_hp), player.hp + 1.0)
	toast("leftInPeaceT", "leftInPeaceS", "bone")
	Sfx.play("pick", 1.0, 0.8)


func chapel_action(kind: String) -> void:
	var ax := float(room.altar.get("x", room.w * 0.5))
	var ay := float(room.altar.get("y", room.h * 0.5))
	if kind != "" and not room.altar.is_empty():
		room.altar["used"] = true
		# RoomData is rebuilt on entry; persist a spent chapel blessing on the
		# floor node so leaving and returning cannot grant it again.
		node["chapel_used"] = true
	match kind:
		"confess":
			add_rot(-60.0)
			toast("confessedT", "confessedS", "bone")
			Sfx.play("heal", 1.0, 0.9)
			add_fx({"kind": "ring", "x": ax, "y": ay, "z": 30.0, "dur": 0.7, "r": 10.0, "r1": 90.0, "color": Color(0.7, 0.86, 1.0)})
		"kindle":
			if player.hp < float(player.max_hp) - 0.01:
				player.hp = minf(float(player.max_hp), player.hp + 2.0)
				toast("votiveT", "votiveS", "flame")
				Sfx.play("heal", 1.1, 0.9)
				add_fx({"kind": "ring", "x": ax, "y": ay, "z": 30.0, "dur": 0.7, "r": 10.0, "r1": 80.0, "color": Style.FLAME})
		"give":
			if not relics.is_empty():
				var gone: String = str(relics.pop_front())
				rebuild_mods()
				if max_hp_base < 12:
					max_hp_base += 1
				player.max_hp = maxi(1, max_hp_base - lost_candles)
				player.hp = float(player.max_hp)
				var nm := Loc.s(Content.relic_by_id(gone).name)
				toast_text(Loc.t("boneT"), Loc.fmt_t("boneS", {"name": nm}), "gold")
				Sfx.play("relic", 0.85, 0.9)
				Sfx.play("heal", 1.0, 0.8)
				add_fx({"kind": "ring", "x": ax, "y": ay, "z": 30.0, "dur": 0.8, "r": 10.0, "r1": 100.0, "color": Style.GOLD})


# ---------------------------------------------------------------------- toasts

func toast(title_key: String, sub_key: String = "", tone: String = "bone") -> void:
	var entry := {"t": 0.0, "dur": 3.6, "title": title_key, "sub": sub_key, "raw": false, "tone": tone}
	_push_toast(entry)


func toast_text(title: String, sub: String = "", tone: String = "bone") -> void:
	var entry := {"t": 0.0, "dur": 4.0, "title": title, "sub": sub, "raw": true, "tone": tone}
	_push_toast(entry)


func _push_toast(entry: Dictionary) -> void:
	# Keep the newest three; a repeat of the newest is not stacked.
	if toasts.size() > 0 and toasts[toasts.size() - 1].title == entry.title and not entry.raw and toasts[toasts.size() - 1].t < 0.6:
		return
	toasts.append(entry)
	while toasts.size() > 3:
		toasts.remove_at(0)


func say(x: float, y: float, text: String, color: Color, dur: float = 0.75) -> void:
	add_fx({"kind": "say", "x": x, "y": y, "z": Content.FOE_HEIGHT.get("ossicle", 24.0) + 26.0, "dur": dur, "text": text, "color": color})


# ------------------------------------------------------------- movement / aim

func move_player(pl: Player, dx: float, dy: float) -> void:
	var p := room.move_circle(Vector2(pl.x, pl.y), dx, dy, Player.R)
	pl.x = p.x
	pl.y = p.y


func move_foe(e: Enemy, dx: float, dy: float) -> Vector2:
	if e.fly:
		var p := Vector2(clampf(e.x + dx, 26.0 + e.r, room.w - 26.0 - e.r), clampf(e.y + dy, 30.0 + e.r, room.h - 22.0 - e.r))
		e.x = p.x
		e.y = p.y
		return p
	var p2 := room.move_circle(Vector2(e.x, e.y), dx, dy, maxf(5.0, e.r - 4.0))
	e.x = p2.x
	e.y = p2.y
	return p2


## Floor angle from the monk's hand to the mouse cursor (NAN when unavailable).
func aim_angle() -> float:
	if main == null:
		return NAN
	var m: Vector2 = main.mouse_pos_view()
	if is_nan(m.x) or is_nan(m.y):
		return NAN
	var hs := player.hand_screen()
	var lx: float = m.x + cam.x - hs.x
	var ly: float = m.y + cam.y - (hs.y - 2.0)
	var f := Iso.to_floor(lx, ly)
	if f.length() < 0.001:
		return NAN
	return atan2(f.y, f.x)


func _dist(ax: float, ay: float, bx: float, by: float) -> float:
	return sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by))


func shake(amount: float) -> void:
	shake_amp = maxf(shake_amp, amount)
	shake_t = maxf(shake_t, 0.28)


## Full-screen flash washed over the room by the post pass. With screen shake
## disabled the wash is softened, exactly as in the web build.
func flash_screen(col: Color, amount: float) -> void:
	wash_col = col
	wash_a = amount if Save.shake else amount * 0.4


# --------------------------------------------------------------- player blows

func melee_arc(pl: Player, a: float, half: float, reach: float, dmg: float, mst: Dictionary, opts: Dictionary) -> int:
	var hits := 0
	for e in foes.duplicate():
		if e.dead or e.spawn > 0.0 or e.is_invulnerable():
			continue
		var dx: float = e.x - pl.x
		var dy: float = e.y - pl.y
		var d := sqrt(dx * dx + dy * dy)
		if d > reach + e.r:
			continue
		var ang := atan2(dy, dx)
		if d > 34.0 and absf(Iso.ang_delta(a, ang)) > half:
			continue
		hits += 1
		var o := {"crit": bool(opts.get("crit", true)), "a": ang, "kb": 70.0, "ash": int(opts.get("ash", 0))}
		strike(e, dmg, o)
		if bool(mst.toll) and not e.dead and e.ash > 0:
			toll(e)
	light_candles_in(pl.x, pl.y, reach + 12.0)
	break_props_in(pl.x, pl.y, reach * 0.9, 1)
	if hits > 0:
		shake(1.6)
	return hits


func melee_circle(pl: Player, radius: float, dmg: float, mst: Dictionary, opts: Dictionary) -> int:
	var hits := 0
	for e in foes.duplicate():
		if e.dead or e.spawn > 0.0 or e.is_invulnerable():
			continue
		if _dist(e.x, e.y, pl.x, pl.y) > radius + e.r:
			continue
		hits += 1
		var ang := atan2(e.y - pl.y, e.x - pl.x)
		strike(e, dmg, {"crit": bool(opts.get("crit", true)), "a": ang, "kb": 45.0, "ash": int(opts.get("ash", 0))})
		if bool(mst.toll) and not e.dead and e.ash > 0:
			toll(e)
	light_candles_in(pl.x, pl.y, radius + 16.0)
	break_props_in(pl.x, pl.y, radius, 1)
	return hits


func hurl_chain(pl: Player, a: float, length: float, dmg: float, mst: Dictionary) -> int:
	var dirx := cos(a)
	var diry := sin(a)
	var hit_set: Array = []
	var hit_any := false
	var steps := int(length / 12.0) + 1
	for i in steps:
		var t := float(i + 1) / float(steps)
		if t < 0.28:
			continue
		var px: float = pl.x + dirx * length * t
		var py: float = pl.y + diry * length * t
		for e in foes.duplicate():
			if e.dead or e.spawn > 0.0 or e.is_invulnerable() or e in hit_set:
				continue
			if _dist(e.x, e.y, px, py) < 30.0 + e.r:
				hit_set.append(e)
				hit_any = true
				var ang := atan2(e.y - pl.y, e.x - pl.x)
				strike(e, dmg, {"crit": true, "a": ang, "kb": 150.0, "ash": int(mst.ash)})
				if bool(mst.toll) and not e.dead and e.ash > 0:
					toll(e)
		for c in room.candles:
			if not bool(c.lit) and _dist(float(c.x), float(c.y), px, py) < 30.0:
				light_candle(c, false)
		for p in room.props:
			if p.dead or int(p.hp) <= 0:
				continue
			var sr: Rect2 = p.solid
			if sr.grow(10.0).has_point(Vector2(px, py)):
				var d2 := Vector2(px - sr.position.x, py - sr.position.y)
				if d2.length() > 0.1:
					break_prop(p, 2)
	add_fx({"kind": "chain", "x": pl.x, "y": pl.y, "z": 24.0, "x1": pl.x + dirx * length, "y1": pl.y + diry * length, "dur": 0.26, "color": Color(0.86, 0.78, 0.62)})
	shake(4.0)
	if hit_any:
		Sfx.play("hit", 0.8, 0.8)
	return hit_set.size()


func melee_slam(pl: Player, pt: Vector2, radius: float, dmg: float, mst: Dictionary, opts: Dictionary) -> int:
	var full := bool(opts.get("full", false))
	var hits := 0
	for e in foes.duplicate():
		if e.dead or e.spawn > 0.0 or e.is_invulnerable():
			continue
		if _dist(e.x, e.y, pt.x, pt.y) > radius + e.r:
			continue
		hits += 1
		var ang := atan2(e.y - pt.y, e.x - pt.x)
		var o := {"crit": true, "a": ang, "kb": float(opts.get("kb", 270.0)), "ash": int(opts.get("ash", 1)), "stun": float(opts.get("stun", 0.0))}
		strike(e, dmg, o)
		if bool(mst.toll) and not e.dead and e.ash > 0:
			toll(e)
	break_props_in(pt.x, pt.y, radius, 2)
	light_candles_in(pt.x, pt.y, radius + 14.0)
	var col := Color(1.0, 0.72, 0.4)
	add_fx({"kind": "shock", "x": pt.x, "y": pt.y, "z": 4.0, "dur": 0.36, "r": 16.0, "r1": radius, "color": col})
	add_fx({"kind": "ring", "x": pt.x, "y": pt.y, "z": 8.0, "dur": 0.3, "r": radius * 0.4, "r1": radius * 1.05, "color": col})
	add_fx({"kind": "burst", "x": pt.x, "y": pt.y, "z": 8.0, "dur": 0.45, "r": radius * 0.8, "color": Color(0.85, 0.7, 0.55), "n": 16 if full else 10})
	add_fx({"kind": "puff", "x": pt.x, "y": pt.y, "z": 10.0, "dur": 0.55, "r": radius * 0.7, "color": Color(0.55, 0.42, 0.4)})
	shake(8.0 if full else 4.5)
	# Bone clapper: every third hammer blow tolls all the ash in the room.
	if bool(mst.toll) and bool(mods.clapper):
		clapper_n += 1
		if clapper_n % 3 == 0:
			for e in foes.duplicate():
				if not e.dead and e.ash > 0:
					toll(e)
				elif not e.dead and e.ash == 0 and not e.is_boss:
					pass
			add_fx({"kind": "ring", "x": pl.x, "y": pl.y, "z": 22.0, "dur": 0.5, "r": 20.0, "r1": 240.0, "color": Color(1.0, 0.85, 0.5)})
	if full:
		shake(2.0)
	return hits


func fire_ranged(pl: Player, a: float) -> void:
	var st: Dictionary = WeaponData.ranged(ranged_id)
	var n := int(st.n)
	var spread := float(st.spread)
	for i in n:
		var ang := a
		if n > 1:
			ang = a + (float(i) - float(n - 1) * 0.5) * spread
		var kk := str(st.k)
		var spd := float(st.spd)
		var max_d := 250.0 if bool(st.ghost) else 460.0
		shots.append({
			"x": pl.x + cos(ang) * 12.0, "y": pl.y + sin(ang) * 12.0, "z": 22.0,
			"vx": cos(ang) * spd, "vy": sin(ang) * spd, "a": ang,
			"dmg": float(st.dmg), "k": kk, "r": 6.0 if kk == "skull" else 4.5, "friendly": true,
			"life": max_d / spd, "ash": int(st.ash), "kb": float(st.kb), "ghost": bool(st.ghost),
			"fire": int(st.fire), "max_dist": max_d, "dist": 0.0, "spd": spd,
		})
	var pitch := 1.0
	match str(st.kind):
		"xbow":
			pitch = 1.25
		"pistol":
			pitch = 1.1
		"gonne":
			pitch = 0.72
		"caster":
			pitch = 0.92
	Sfx.play("shot", pitch, 0.85)
	pl.ranged_t = 0.0
	pl.ranged_aim = a
	pl.ranged_raise = maxf(pl.ranged_raise, 0.75)
	pl.kick_flash = 0.18 if str(st.kind) == "gonne" else (0.14 if str(st.kind) == "caster" else 0.11)
	add_fx({"kind": "burst", "x": pl.x + cos(a) * 18.0, "y": pl.y + sin(a) * 18.0, "z": 24.0, "dur": 0.18, "r": 10.0, "color": Color(1.0, 0.82, 0.5), "n": 4})
	if str(st.kind) == "gonne" or str(st.kind) == "caster":
		add_fx({"kind": "puff", "x": pl.x + cos(a) * 20.0, "y": pl.y + sin(a) * 20.0, "z": 24.0, "dur": 0.42, "r": 12.0, "color": Color(0.55, 0.48, 0.42) if str(st.kind) == "gonne" else Color(0.62, 0.72, 0.38)})


func do_rite(pl: Player) -> void:
	if pl.rot < float(Content.RITE_COST):
		return
	add_rot(-float(Content.RITE_COST))
	pl.inv = maxf(pl.inv, 0.7)
	Sfx.play("rite", 1.0, 1.0)
	shake(7.0)
	add_fx({"kind": "ring", "x": pl.x, "y": pl.y, "z": 16.0, "dur": 0.55, "r": 20.0, "r1": 190.0, "color": Color(1.0, 0.8, 0.45)})
	add_fx({"kind": "shock", "x": pl.x, "y": pl.y, "z": 4.0, "dur": 0.45, "r": 24.0, "r1": 190.0, "color": Color(1.0, 0.7, 0.36)})
	add_fx({"kind": "burst", "x": pl.x, "y": pl.y, "z": 20.0, "dur": 0.6, "r": 95.0, "color": Color(1.0, 0.72, 0.4), "n": 30})
	light_candles_in(pl.x, pl.y, 180.0)
	break_props_in(pl.x, pl.y, 160.0, 3)
	var dmg := 30.0 * float(mods.meleeDmg)
	for e in foes.duplicate():
		if e.dead or e.spawn > 0.0 or e.is_invulnerable():
			continue
		if _dist(e.x, e.y, pl.x, pl.y) < 190.0 + e.r:
			var ang := atan2(e.y - pl.y, e.x - pl.x)
			strike(e, dmg, {"crit": false, "a": ang, "kb": 240.0, "ash": 2, "posture": 1.2})


# -------------------------------------------------------------- strike and toll

func strike(e: Enemy, dmg: float, o: Dictionary = {}) -> float:
	if e.dead or e.is_invulnerable() or e.gone:
		return 0.0
	var crit := bool(o.get("crit", true)) and rng.chance(float(mods.crit))
	var d := dmg
	if e.is_boss and e.kneel > 0.0:
		d *= 1.3
	if e.is_guarding():
		d *= 0.25
	if crit:
		d *= 2.0
	e.hp -= d
	e.flash = 0.14
	e.hurt_t = 3.0
	if not e.is_boss and float(o.get("stun", 0.0)) > 0.0:
		e.stun = maxf(e.stun, float(o.stun))
	if o.has("kb"):
		var kb := float(o.kb)
		if e.is_boss:
			kb *= 0.1
		elif e.warden or e.kind == "sexton":
			kb *= 0.45
		var ka: float = float(o.get("a", 0.0))
		e.kx += cos(ka) * kb
		e.ky += sin(ka) * kb
	if int(o.get("ash", 0)) > 0 and not bool(o.get("from_toll", false)):
		add_ash(e, int(o.ash))
	if e.is_boss:
		e.posture += d * float(o.get("posture", 1.0)) * 2.3
	var col := Style.GOLD if crit else Style.BONE
	var top: float = Content.FOE_HEIGHT.get(e.kind, 30.0)
	add_fx({"kind": "say", "x": e.x + rng.range_f(-6.0, 6.0), "y": e.y, "z": e.z + top + 8.0, "dur": 0.65, "text": str(int(round(d))) + ("!" if crit else ""), "color": col})
	add_fx({"kind": "burst", "x": e.x, "y": e.y, "z": e.z + 16.0, "dur": 0.3, "r": 16.0, "color": Color(1.0, 0.7, 0.5) if not crit else Color(1.0, 0.9, 0.6), "n": 5})
	if e.hp <= 0.0:
		if e.is_boss:
			_boss_zero(e)
		else:
			kill(e, bool(o.get("clean", false)), 1.25 if bool(o.get("clean", false)) else 1.0)
	return d


func add_ash(e: Enemy, n: int) -> void:
	if e.is_boss or n <= 0:
		return
	e.ash = mini(int(mods.ashMax), e.ash + n)


func toll(e: Enemy) -> void:
	if e.dead or e.is_boss or e.ash <= 0:
		return
	var n := e.ash
	e.ash = 0
	tolls += 1
	Sfx.play("toll", 1.0 + 0.04 * n, 0.95)
	shake(2.6)
	add_fx({"kind": "ring", "x": e.x, "y": e.y, "z": 12.0, "dur": 0.42, "r": 8.0, "r1": 52.0 + n * 12.0, "color": Color(1.0, 0.82, 0.46)})
	add_fx({"kind": "say", "x": e.x, "y": e.y, "z": e.z + 34.0, "dur": 0.9, "text": Loc.t("tollWord") if Loc.STR.has("tollWord") else ("ЗВОН" if Loc.lang == "ru" else "TOLL"), "color": Color(1.0, 0.85, 0.5)})
	var touch := 48.0 + n * 11.0
	for other in foes.duplicate():
		if other == e or other.dead or other.is_boss or other.is_invulnerable():
			continue
		if _dist(other.x, other.y, e.x, e.y) < touch + other.r:
			var ang := atan2(other.y - e.y, other.x - e.x)
			strike(other, (5.0 + n * 6.0) * power, {"crit": false, "clean": true, "from_toll": true, "a": ang, "kb": 90.0, "posture": 0.0})
	add_rot(-n * 0.8)
	if not e.dead:
		strike(e, (8.0 + n * 12.0) * power * float(mods.tollDmg), {"crit": false, "clean": true, "from_toll": true, "posture": 1.0})


func kill(e: Enemy, clean: bool = false, bonus: float = 1.0) -> void:
	if e.dead:
		return
	e.dead = true
	kills += 1
	combo += 1
	comboT = 2.8
	mult = mini(5, 1 + int(combo / 5.0))
	var base := float(Content.ENEMIES[e.kind].score)
	if e.warden:
		base *= 4.0
	elif e.elite:
		base *= 1.8
	var gain := base * float(mult) * bonus * (1.0 + 0.15 * loop)
	score += int(round(gain))
	if not clean:
		var rr := 3.4 if e.warden else 2.3 if e.elite else 1.7
		add_rot(rr * float(mods.rotFromKills))
	var top: float = Content.FOE_HEIGHT.get(e.kind, 30.0)
	add_fx({"kind": "burst", "x": e.x, "y": e.y, "z": e.z + top * 0.5, "dur": 0.55, "r": 34.0 + top * 0.3, "color": Color(0.9, 0.78, 0.62), "n": 16 if e.warden else 9})
	add_fx({"kind": "puff", "x": e.x, "y": e.y, "z": e.z + top * 0.4, "dur": 0.6, "r": 22.0, "color": Color(0.45, 0.4, 0.44)})
	if e.warden or e.elite or clean:
		add_fx({"kind": "say", "x": e.x, "y": e.y - 4.0, "z": e.z + top + 26.0, "dur": 1.0, "text": "+" + str(int(round(gain))), "color": Style.GOLD})
	if clean:
		add_fx({"kind": "ring", "x": e.x, "y": e.y, "z": e.z + 10.0, "dur": 0.45, "r": 10.0, "r1": 64.0, "color": Color(1.0, 0.9, 0.62)})
	Sfx.play("death", 1.25 - top * 0.004, 0.75)
	shake(2.0 if not e.warden else 6.0)
	# Extras that hang off a kill.
	if bool(mods.rosary) and kills % 15 == 0:
		if player.hp < float(player.max_hp) - 0.01:
			player.hp = minf(float(player.max_hp), player.hp + 1.0)
			add_fx({"kind": "say", "x": e.x, "y": e.y, "z": e.z + top + 20.0, "dur": 1.0, "text": "+1", "color": Style.FLAME})
			Sfx.play("heal", 1.1, 0.8)
	if e.kind == "snuffer":
		var c := nearest_cold_candle(e.x, e.y)
		if not c.is_empty():
			light_candle(c, true)
	if clean and bool(mods.shards):
		for i in 2:
			drops.append({"kind": "shard", "x": clampf(e.x + rng.range_f(-14.0, 14.0), 40.0, room.w - 40.0), "y": clampf(e.y + rng.range_f(-12.0, 12.0), 44.0, room.h - 40.0), "z": 6.0, "t": 0.0})
	var chance := 0.16 + (0.2 if e.elite else 0.0) + (0.55 if e.warden else 0.0)
	if rng.chance(chance):
		drops.append({"kind": "candle", "x": e.x, "y": e.y, "z": 6.0, "t": 0.0})
	if e.warden:
		# A warden's fall relights what it can.
		for i in 3:
			var c2 := nearest_cold_candle(e.x, e.y)
			if c2.is_empty():
				break
			light_candle(c2, true)


func _boss_zero(e: Enemy) -> void:
	if e.phase == 1:
		e.phase = 2
		e.cine_kind = "turn"
		e.cine_t = 0.0
		e.st = "cine"
		e.pat = ""
		e.pat_queue.clear()
		e.kneel = 0.0
		e.posture = 0.0
		e.stun = 0.0
		e.ash = 0
		e.kx = 0.0
		e.ky = 0.0
		e.max_hp = Enemy.PHASE_HP[1] * (1.0 + 0.4 * loop)
		e.hp = e.max_hp
		e.bdata.clear()
		snuff_all_candles()
		Sfx.play("roar", 0.7, 1.0)
		shake(11.0)
		flash_screen(Color("#ffd0a0"), 0.5)
		add_fx({"kind": "ring", "x": e.x, "y": e.y, "z": 30.0, "dur": 1.0, "r": 20.0, "r1": 240.0, "color": Color(0.9, 0.15, 0.12)})
		add_fx({"kind": "burst", "x": e.x, "y": e.y, "z": 60.0, "dur": 1.2, "r": 90.0, "color": Color(0.95, 0.3, 0.25), "n": 30})
	else:
		e.hp = 0.0
		e.dead = true
		e.cine_kind = "end"
		e.cine_t = 0.0
		e.st = "cine"
		e.pat = ""
		e.pat_queue.clear()
		e.kneel = 0.0
		e.stun = 0.0
		e.kx = 0.0
		e.ky = 0.0
		e.bdata.clear()
		Sfx.play("roar", 0.55, 1.0)
		shake(13.0)
		flash_screen(Color("#fff2b8"), 0.8)
		add_fx({"kind": "ring", "x": e.x, "y": e.y, "z": 40.0, "dur": 1.2, "r": 20.0, "r1": 300.0, "color": Color(1.0, 0.85, 0.55)})


func boss_slain() -> void:
	if room == null or room.kind != "boss" or bool(node.get("cleared", false)) or not room.exit.is_empty():
		return
	node.cleared = true
	locked = false
	set_doors(true)
	score += int(2500.0 * (loop + 1) + maxf(0.0, player.hp) * 200.0)
	if not hurt_this_room:
		score += 500
	_reveal_boss_exit()
	toast("basementOpenT", "basementOpenS", "gold")
	Sfx.play("gate", 0.8, 0.85)


## The warden's exit is part of the cleared-room state, not just a one-frame
## reward. Recreate it whenever a cleared warden room is loaded again.
func _reveal_warden_exit() -> void:
	if room == null or room.kind != "warden":
		return
	var exit_x := room.w * 0.5
	var exit_y := 34.0 + 30.0
	room.exit = {"x": exit_x, "y": exit_y, "armed": _dist(player.x, player.y, exit_x, exit_y) > 76.0}


## Reveals the previously hidden north door and puts a real staircase beside
## it. Walking onto that staircase enters the separate basement room.
func _reveal_boss_exit() -> void:
	if room == null or room.kind != "boss":
		return
	for d in room.doors:
		if str(d.get("target_kind", "")) != "basement":
			continue
		d["hidden"] = false
		d["open"] = true
		nodes[int(d.to)].seen = true
		var dir := str(d.dir)
		var p := room.inward_point_of(dir, 34.0)
		p = room.resolve(p, Player.R)
		room.exit = {"x": p.x, "y": p.y, "kind": "stairs", "to": int(d.to), "dir": dir, "armed": _dist(player.x, player.y, p.x, p.y) > 76.0}
		add_fx({"kind": "ring", "x": p.x, "y": p.y, "z": 12.0, "dur": 1.4, "r": 12.0, "r1": 100.0, "color": Color(1.0, 0.82, 0.45)})
		return


func hurt_player(dmg: float, fx_x: float = NAN, fy: float = NAN) -> bool:
	if player.dead or player.inv > 0.0:
		return false
	if bool(mods.ward) and not ward_used:
		ward_used = true
		player.inv = 0.55
		Sfx.play("ward", 1.0, 0.9)
		toast("warded", "")
		add_fx({"kind": "ring", "x": player.x, "y": player.y, "z": 24.0, "dur": 0.45, "r": 10.0, "r1": 54.0, "color": Color(1.0, 0.9, 0.6)})
		return false
	var d := dmg
	if player.rot >= float(Content.ROT_PERIL):
		d *= 2.0
	d *= float(mods.hurtTaken)
	player.hp -= d
	player.inv = HURT_INV
	player.flash = 0.3
	player.hurt_t = 1.0
	combo = 0
	comboT = 0.0
	mult = 1
	hurt_this_room = true
	add_rot(7.0 * float(mods.rotFromKills))
	shake(6.0)
	flash_screen(Color("#b3261f"), 0.34)
	Sfx.play("hurt", 1.0, 0.95)
	add_fx({"kind": "burst", "x": player.x, "y": player.y, "z": 22.0, "dur": 0.45, "r": 32.0, "color": Color(0.92, 0.24, 0.18), "n": 11})
	add_fx({"kind": "ring", "x": player.x, "y": player.y, "z": 22.0, "dur": 0.32, "r": 8.0, "r1": 42.0, "color": Color(0.95, 0.3, 0.22)})
	if bool(mods.martyr) and not player.dead:
		# When struck, everything near you is struck harder.
		for e in foes.duplicate():
			if e.dead or e.spawn > 0.0 or e.is_invulnerable():
				continue
			if _dist(e.x, e.y, player.x, player.y) < 135.0 + e.r:
				strike(e, 16.0 * power, {"crit": false, "a": atan2(e.y - player.y, e.x - player.x), "kb": 160.0})
		add_fx({"kind": "shock", "x": player.x, "y": player.y, "z": 4.0, "dur": 0.4, "r": 16.0, "r1": 135.0, "color": Color(1.0, 0.85, 0.55)})
	if player.hp <= 0.0:
		_die()
	return true


func _die() -> void:
	player.hp = 0.0
	player.dead = true
	player.dead_t = 0.0
	combo = 0
	mult = 1
	Sfx.play("death", 0.85, 1.0)
	shake(9.0)
	pending_dead_t = 1.15
	_record(false)


func _record(won: bool) -> void:
	last_won = won
	last_best = Save.record_run(score, _hour_label(), kills, won)


func _hour_label() -> String:
	# The label written into the score table: "Nocturns" or "Night II, Vespers".
	var nm := Loc.s(Content.HOURS[clampi(hour, 0, 4)].name)
	if loop > 0:
		var n := str(Content.NUMERALS[loop]) if loop < Content.NUMERALS.size() else str(loop + 1)
		return "%s, %s" % [Loc.fmt_t("nightLabel", {"n": n}), nm]
	return nm


func finish_run(won: bool) -> void:
	if pending_won:
		return
	if won:
		dawn = 0.001
	_record(won)
	pending_won = true


## After Lauds: the same night again, harder, keeping the vessel's relics and score.
func descend() -> void:
	if not pending_won:
		return
	pending_won = false
	Save.drop_score(score)
	loop += 1
	dawn = 0.0
	player.hp = minf(float(player.max_hp), player.hp + 3.0)
	player.rot = minf(player.rot, 30.0)
	go_hour(0)


# ------------------------------------------------------------------ props

func break_prop(p: Dictionary, hits: int = 1) -> void:
	if bool(p.dead) or int(p.hp) <= 0:
		return
	p.hp = int(p.hp) - hits
	p.shake = 0.22
	if int(p.hp) <= 0:
		p.dead = true
		var sr: Rect2 = p.solid
		var cx := sr.position.x + sr.size.x * 0.5
		var cy := sr.position.y + sr.size.y * 0.5
		var tall := 34.0 if p.k == "urn" else 16.0
		add_fx({"kind": "burst", "x": cx, "y": cy, "z": tall, "dur": 0.5, "r": 26.0 if p.k == "urn" else 36.0, "color": Color(0.88, 0.8, 0.66), "n": 14})
		add_fx({"kind": "puff", "x": cx, "y": cy, "z": tall * 0.5, "dur": 0.45, "r": 16.0, "color": Color(0.6, 0.55, 0.52)})
		Sfx.play("urn", 1.0 if p.k == "urn" else 0.75, 0.85)


func break_props_in(x: float, y: float, radius: float, hits: int = 1) -> void:
	for p in room.props:
		if bool(p.dead) or int(p.hp) <= 0:
			continue
		var sr: Rect2 = p.solid
		var px := clampf(x, sr.position.x, sr.position.x + sr.size.x)
		var py := clampf(y, sr.position.y, sr.position.y + sr.size.y)
		if _dist(px, py, x, y) < radius + 6.0:
			break_prop(p, hits)


# ---------------------------------------------------------------------- fx

func add_fx(d: Dictionary) -> void:
	if not d.has("t"):
		d["t"] = 0.0
	if not d.has("seed"):
		d["seed"] = rng.range_f(0.0, 100.0)
	fx.append(d)


func update_fx(dt: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		fx[i].t += dt
		if float(fx[i].t) >= float(fx[i].dur):
			fx.remove_at(i)
		i -= 1


# ------------------------------------------------------------------- shots

func update_shots(dt: float) -> void:
	var i := shots.size() - 1
	while i >= 0:
		var s: Dictionary = shots[i]
		s.life = float(s.life) - dt
		s.dist = float(s.dist) + float(s.spd) * dt
		var ox: float = float(s.x)
		var oy: float = float(s.y)
		s.x = ox + float(s.vx) * dt
		s.y = oy + float(s.vy) * dt
		if bool(s.ghost):
			var k := clampf(float(s.dist) / float(s.max_dist), 0.0, 1.0)
			s.z = 24.0 + sin(k * PI) * 42.0 - (k * k) * 8.0
		var remove := false
		var wall := room.segment_blocked(ox, oy, float(s.x), float(s.y)) or float(s.x) < 10.0 or float(s.y) < 12.0 or float(s.x) > room.w - 8.0 or float(s.y) > room.h - 8.0
		if float(s.life) <= 0.0 or float(s.dist) >= float(s.max_dist):
			remove = true
		elif wall:
			remove = true
		if remove:
			if bool(s.friendly) and int(s.get("fire", 0)) > 0:
				_explode_votive(s, null)
			elif wall:
				add_fx({"kind": "puff", "x": float(s.x), "y": float(s.y), "z": float(s.z), "dur": 0.28, "r": 9.0, "color": Color(0.7, 0.62, 0.56)})
			shots.remove_at(i)
			i -= 1
			continue
		if bool(s.friendly):
			for e in foes:
				if e.dead or e.spawn > 0.0 or e.gone or e.is_invulnerable():
					continue
				if _dist(float(s.x), float(s.y), e.x, e.y) < e.r + float(s.r) + 2.0:
					if int(s.get("fire", 0)) > 0:
						_explode_votive(s, e)
					else:
						strike(e, float(s.dmg) * float(mods.rangedDmg), {"crit": true, "a": float(s.a), "kb": float(s.kb), "ash": int(s.ash)})
						Sfx.play("hit", 1.1, 0.7)
						add_fx({"kind": "burst", "x": float(s.x), "y": float(s.y), "z": float(s.z), "dur": 0.22, "r": 14.0, "color": Color(1.0, 0.82, 0.55), "n": 4})
					shots.remove_at(i)
					break
		else:
			if not player.dead and _dist(float(s.x), float(s.y), player.x, player.y) < Player.R + float(s.r) - 2.0:
				hurt_player(float(s.dmg), float(s.x), float(s.y))
				add_fx({"kind": "burst", "x": float(s.x), "y": float(s.y), "z": float(s.z), "dur": 0.2, "r": 12.0, "color": Color(1.0, 0.5, 0.35), "n": 4})
				shots.remove_at(i)
		i -= 1


func _explode_votive(s: Dictionary, hit_e) -> void:
	var sx: float = float(s.x)
	var sy: float = float(s.y)
	var dmg := float(s.dmg) * float(mods.rangedDmg)
	if hit_e != null:
		strike(hit_e, dmg * 0.65, {"crit": true, "a": float(s.a), "kb": float(s.kb), "ash": int(s.ash)})
	else:
		for e in foes.duplicate():
			if e.dead or e.spawn > 0.0 or e.gone or e.is_invulnerable():
				continue
			if _dist(e.x, e.y, sx, sy) < 46.0 + e.r:
				strike(e, dmg, {"crit": true, "a": atan2(e.y - sy, e.x - sx), "kb": float(s.kb), "ash": int(s.ash)})
	break_props_in(sx, sy, 42.0, 2)
	add_hazard({"kind": "fire", "x": sx, "y": sy, "r": 36.0, "life": 2.2, "max_life": 2.2, "friendly": true, "tick": 0.0, "t": 0.0})
	light_candles_in(sx, sy, 68.0)
	add_fx({"kind": "shock", "x": sx, "y": sy, "z": 4.0, "dur": 0.35, "r": 12.0, "r1": 46.0, "color": Color(1.0, 0.66, 0.32)})
	add_fx({"kind": "burst", "x": sx, "y": sy, "z": 16.0, "dur": 0.45, "r": 40.0, "color": Color(1.0, 0.7, 0.36), "n": 16})
	Sfx.play("slam", 1.35, 0.7)


# ------------------------------------------------------------------ hazards

func add_shot(s: Dictionary) -> void:
	if not s.has("dist"):
		s["dist"] = 0.0
	if not s.has("spd"):
		s["spd"] = sqrt(float(s.get("vx", 0.0)) * float(s.get("vx", 0.0)) + float(s.get("vy", 0.0)) * float(s.get("vy", 0.0)))
	if not s.has("max_dist"):
		s["max_dist"] = maxf(1.0, float(s["spd"]) * maxf(0.1, float(s.get("life", 3.0))))
	if not s.has("a"):
		s["a"] = atan2(float(s.get("vy", 0.0)), float(s.get("vx", 1.0)))
	shots.append(s)


func add_hazard(h: Dictionary) -> void:
	if not h.has("t"):
		h["t"] = 0.0
	hazards.append(h)


func _haz_origin(h: Dictionary) -> Vector3:
	var owner = h.get("owner", null)
	if owner != null and not owner.dead:
		var a: float = owner.aim_a if bool(h.get("use_aim", false)) else float(h.get("a", 0.0))
		return Vector3(owner.x, owner.y, a)
	return Vector3(float(h.get("x", 0.0)), float(h.get("y", 0.0)), float(h.get("a", 0.0)))


func update_hazards(dt: float) -> void:
	var i := hazards.size() - 1
	while i >= 0:
		var h: Dictionary = hazards[i]
		h.t = float(h.t) + dt
		var owner = h.get("owner", null)
		var owner_ok: bool = owner == null or (not owner.dead and not owner.is_invulnerable())
		match str(h.kind):
			"ring":
				h.r = float(h.r) + float(h.speed) * dt
				if not bool(h.hit) and not player.dead:
					var dd := _dist(float(h.x), float(h.y), player.x, player.y)
					if absf(dd - float(h.r)) < 17.0:
						h.hit = true
						hurt_player(1.0, float(h.x), float(h.y))
				if float(h.r) >= float(h.max_r):
					hazards.remove_at(i)
			"fire":
				h.life = float(h.life) - dt
				h.tick = float(h.get("tick", 0.0)) - dt
				if float(h.tick) <= 0.0:
					h.tick = 0.3
					for e in foes.duplicate():
						if not e.dead and e.spawn <= 0.0 and not e.gone and not e.is_invulnerable() and _dist(e.x, e.y, float(h.x), float(h.y)) < float(h.r) + e.r * 0.6:
							strike(e, 7.0, {"crit": false})
					light_candles_in(float(h.x), float(h.y), 66.0, true)
				if float(h.life) <= 0.0:
					hazards.remove_at(i)
			"rot":
				h.life = float(h.life) - dt
				if not player.dead and _dist(player.x, player.y, float(h.x), float(h.y)) < float(h.r) + 6.0:
					add_rot(15.0 * dt)
				if float(h.life) <= 0.0:
					hazards.remove_at(i)
			_:
				if not bool(h.resolved) and float(h.t) >= float(h.warn):
					h.resolved = true
					if owner_ok:
						_resolve_hazard(h)
				if bool(h.resolved) and float(h.t) >= float(h.warn) + float(h.dur):
					hazards.remove_at(i)
		i -= 1


func _resolve_hazard(h: Dictionary) -> void:
	var hitp := false
	var src := Vector3(player.x, player.y, 0.0)
	match str(h.kind):
		"circle":
			var hx: float = float(h.x)
			var hy: float = float(h.y)
			var hr: float = float(h.r)
			var tone := str(h.get("tone", "slam"))
			if not player.dead and _dist(hx, hy, player.x, player.y) < hr + 5.0:
				hitp = true
				src = Vector3(hx, hy, 0.0)
			var col := Color(1.0, 0.45, 0.3) if tone == "hand" else Color(1.0, 0.66, 0.36)
			add_fx({"kind": "shock", "x": hx, "y": hy, "z": 4.0, "dur": 0.38, "r": 14.0, "r1": hr, "color": col})
			if tone == "hand":
				add_fx({"kind": "burst", "x": hx, "y": hy, "z": 12.0, "dur": 0.5, "r": hr * 0.8, "color": Color(0.95, 0.35, 0.28), "n": 14})
				add_fx({"kind": "puff", "x": hx, "y": hy, "z": 8.0, "dur": 0.6, "r": hr * 0.6, "color": Color(0.4, 0.3, 0.42)})
				if bool(h.get("pool", false)):
					add_hazard({"kind": "rot", "x": hx, "y": hy, "r": hr * 0.8, "life": 3.6, "t": 0.0})
				Sfx.play("slam", 0.72, 0.8)
			else:
				add_fx({"kind": "burst", "x": hx, "y": hy, "z": 10.0, "dur": 0.42, "r": hr * 0.75, "color": Color(0.9, 0.75, 0.6), "n": 12})
				add_fx({"kind": "puff", "x": hx, "y": hy, "z": 10.0, "dur": 0.5, "r": hr * 0.6, "color": Color(0.6, 0.5, 0.5)})
				Sfx.play("slam", 1.0, 0.8)
				shake(4.0)
			var rs := int(h.get("ring_shots", 0))
			if rs > 0:
				for k in rs:
					var a := float(k) / float(rs) * TAU + 0.15
					add_shot({"x": hx, "y": hy, "z": 18.0, "vx": cos(a) * 170.0, "vy": sin(a) * 170.0, "dmg": 1.0, "k": "skull", "r": 7.0, "friendly": false, "life": 3.0})
		"cone":
			var o := _haz_origin(h)
			var reach: float = float(h.r)
			var half: float = float(h.half)
			var a := o.z
			if not player.dead:
				var dx: float = player.x - o.x
				var dy: float = player.y - o.y
				var d := sqrt(dx * dx + dy * dy)
				if d < reach + 6.0 and (d < 30.0 or absf(Iso.ang_delta(a, atan2(dy, dx))) < half):
					hitp = true
					src = Vector3(o.x, o.y, 0.0)
			add_fx({"kind": "slash", "x": o.x, "y": o.y, "z": 20.0, "a": a, "r": reach, "half": half, "dur": 0.26, "color": Color(1.0, 0.42, 0.3)})
			var fan := int(h.get("fan", 0))
			if fan > 0:
				var fs := float(h.get("fan_spread", 0.16))
				for k in fan:
					var fa := a + (float(k) - float(fan - 1) * 0.5) * fs
					add_shot({"x": o.x, "y": o.y, "z": 22.0, "vx": cos(fa) * 205.0, "vy": sin(fa) * 205.0, "dmg": 1.0, "k": "bone", "r": 5.5, "friendly": false, "life": 2.8})
			Sfx.play("whip", 1.0, 0.8)
		"line":
			var o2 := _haz_origin(h)
			var a2 := o2.z
			var length: float = float(h.len)
			var ax := o2.x
			var ay := o2.y
			var bx := o2.x + cos(a2) * length
			var by := o2.y + sin(a2) * length
			var mx := (ax + bx) * 0.5
			var my := (ay + by) * 0.5
			if bool(h.get("both", false)):
				ax = o2.x - cos(a2) * length
				ay = o2.y - sin(a2) * length
			else:
				mx = o2.x + cos(a2) * length * 0.5
				my = o2.y + sin(a2) * length * 0.5
			if not player.dead and Iso.seg_dist(player.x, player.y, ax, ay, bx, by) < float(h.halfw) + Player.R * 0.35:
				hitp = true
				src = Vector3(mx, my, 0.0)
			add_fx({"kind": "burst", "x": mx, "y": my, "z": 14.0, "dur": 0.4, "r": 40.0, "color": Color(1.0, 0.6, 0.4), "n": 10})
			add_fx({"kind": "shock", "x": mx, "y": my, "z": 4.0, "dur": 0.35, "r": 8.0, "r1": 46.0, "color": Color(1.0, 0.55, 0.38)})
			Sfx.play("slam", 1.15, 0.8)
			shake(4.0)
	if hitp:
		hurt_player(1.0, src.x, src.y)


# ------------------------------------------------------------------- camera

func _fit(v: float, a: float, z: float, view: float) -> float:
	if z - a <= view:
		return (a + z - view) * 0.5
	return clampf(v - view * 0.5, a, z - view)


func cam_local_target() -> Vector2:
	if room == null:
		return Vector2.ZERO
	var px := Iso.iso_x(player.x, player.y)
	var py := Iso.iso_y(player.x, player.y, player.z)
	var tx := px + Iso.iso_x(cos(player.face), sin(player.face)) * 16.0
	var ty := py - 26.0 + Iso.iso_y(cos(player.face), sin(player.face)) * 20.0
	var cxr := Iso.iso_x(room.w * 0.5, room.h * 0.5)
	var cyr := Iso.iso_y(room.w * 0.5, room.h * 0.5) - 24.0
	tx += clampf((cxr - px) * 0.22, -80.0, 80.0)
	ty += clampf((cyr - py) * 0.22, -40.0, 40.0)
	if boss != null and not boss.gone:
		var bx := Iso.iso_x(boss.x, boss.y)
		var by := Iso.iso_y(boss.x, boss.y)
		if cinema():
			tx = bx
			ty = by - 64.0
		else:
			tx = clampf(lerpf(px, bx, 0.5), px - 190.0, px + 190.0)
			ty = clampf(lerpf(py - 20.0, by - 80.0, 0.56), py - 108.0, py + 118.0)
	if dawn > 0.0:
		# Morning belongs to the room, not the vessel: drift toward the middle and upward.
		tx = lerpf(tx, cxr, 0.6)
		ty = lerpf(ty, cyr - 30.0, 0.6)
	var xmin := -room.h * Iso.C - 26.0
	var xmax := room.w * Iso.C + 26.0
	var ymin := -(room.wall + 26.0)
	var ymax := (room.w + room.h) * Iso.C * 0.5 + 52.0
	return Vector2(_fit(tx, xmin, xmax, VIEW_W), _fit(ty, ymin, ymax, VIEW_H))


func snap_cam() -> void:
	cam_target = cam_local_target()
	cam = cam_target


func update_cam(dt: float) -> void:
	if room == null:
		return
	cam_target = cam_local_target()
	var rate := 7.0
	if cinema():
		rate = 3.0
	if dawn > 0.0:
		rate = 1.4
	var k := 1.0 - exp(-dt * rate)
	cam = cam.lerp(cam_target, k)


func shake_offset() -> Vector2:
	if shake_t <= 0.0 or not Save.shake:
		return Vector2.ZERO
	var s := shake_amp * clampf(shake_t / 0.28, 0.0, 1.0) * 0.6
	return Vector2(rng.range_f(-s, s), rng.range_f(-s, s))


func bar_foe() -> Enemy:
	if boss != null and not boss.gone and boss.cine_kind != "intro" and boss.cine_kind != "end":
		return boss
	for e in foes:
		if e.warden and not e.is_boss and not e.dead and e.spawn <= 0.0:
			return e
	return null
