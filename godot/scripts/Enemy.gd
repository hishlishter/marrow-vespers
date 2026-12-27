class_name Enemy
extends RefCounted
## One foe: stats, AI and (for the bishop) the two-phase boss script.
## Ported and condensed from src/game/enemies.ts and src/game/boss.ts.

const PHASE_HP := [950.0, 1250.0]
const BACK_KINDS := ["ossicle", "penitent", "chandler", "snuffer", "chorister", "sexton"]
const BOSS_CYCLE_1 := ["sweep", "litany", "interdict", "call", "snuff"]

var kind := "ossicle"
var x := 0.0
var y := 0.0
var z := 0.0
var r := 12.0
var hp := 16.0
var max_hp := 16.0
var spd := 96.0
var elite := false
var warden := false
var is_boss := false
var fly := false
var dead := false
var gone := false
var spawn := 0.9
var st := "idle"
var t := 0.0
var cd := 0.6
var flip := false
var back := false
var walk := 0.0
var seed_f := 0.0
var stun := 0.0
var flash := 0.0
var hurt_t := 0.0
var ash := 0
var kx := 0.0
var ky := 0.0
var aim_a := 0.0
var sub := 0
var hit := false
var name_key := ""
var name_ru := ""
var name_en := ""
var called := [false, false]
var spawn_t: float = 0.9

# Boss-only state.
var phase := 1
var posture := 0.0
var kneel := 0.0
var cine_kind := ""
var cine_t := 0.0
var pat := ""
var pat_queue: Array = []
var bdata: Dictionary = {}
var bcd := 0.6
var targets: Array = []
var _snuffed := 0
var _moved := true


static func make(kind_: String, elite_: bool, warden_: bool, depth: int, loop: int, rng: Iso.Rng, hour: int = 0) -> Enemy:
	var e := Enemy.new()
	e.kind = kind_
	e.elite = elite_
	e.warden = warden_
	e.seed_f = rng.range_f(0.0, 99.0)
	var base: Dictionary = Content.ENEMIES.get(kind_, Content.ENEMIES["ossicle"])
	e.r = float(base.r)
	e.fly = bool(base.fly)
	e.spd = float(base.spd) * 1.1 * (1.0 + 0.035 * depth) * (1.12 if elite_ else 1.0)
	var hp_mult := 1.0 + 0.2 * depth
	if warden_:
		hp_mult *= 3.6
	elif elite_:
		hp_mult *= 1.9
	e.max_hp = float(base.hp) * hp_mult
	e.hp = e.max_hp
	e.cd = rng.range_f(0.5, 1.3)
	e.spawn_t = 0.9
	e.spawn = 0.9
	if kind_ == "bishop":
		e.is_boss = true
		e.warden = true
		e.elite = false
		e.phase = 1
		e.max_hp = PHASE_HP[0] * (1.0 + 0.4 * loop)
		e.hp = e.max_hp
		e.r = 26.0
		e.spd = 46.0
		e.fly = true
		e.spawn = 0.0
		e.spawn_t = 0.0
		e.cine_kind = "intro"
		e.cine_t = 0.0
		e.cd = 1.2
		e.cd = 1.2
	elif warden_:
		var wd = Content.HOURS[clampi(hour, 0, 4)].warden
		if wd != null:
			e.name_ru = str(wd.name.ru)
			e.name_en = str(wd.name.en)
		e.cd = 0.9
		e.spawn = 1.1
		e.spawn_t = 1.1
	return e


func display_name() -> String:
	if is_boss:
		if phase == 1:
			return Loc.t("bishopName")
		return Loc.t("bishopBare")
	if Loc.lang == "en":
		return name_en if name_en != "" else kind.capitalize()
	return name_ru if name_ru != "" else kind.capitalize()


func sprite_name() -> String:
	if is_boss:
		return "bishop1" if phase == 1 else "bishop2"
	if back and kind in BACK_KINDS:
		return kind + "_b"
	return kind


func is_guarding() -> bool:
	return kind == "sexton" and (st == "charge" or st == "stuck" or st == "charge_wind")


func is_invulnerable() -> bool:
	return is_boss and (cine_kind == "intro" or cine_kind == "turn" or cine_kind == "end")


func advance(dt: float) -> void:
	# World-space movement for this foe, handled here so the boss can fly.
	pass


func update(g, dt: float) -> void:
	flash = maxf(0.0, flash - dt)
	hurt_t = maxf(0.0, hurt_t - dt)
	if gone:
		return
	if is_boss:
		_boss_update(g, dt)
		return
	if spawn > 0.0:
		spawn -= dt
		# Still allow knockback while rising out of the floor.
		_apply_knock(g, dt)
		return
	# Knocback from blows.
	_apply_knock(g, dt)
	if stun > 0.0:
		stun -= dt
		return
	if warden:
		_warden_checks(g)
	var p = g.player
	var dx: float = p.x - x
	var dy: float = p.y - y
	var dist := sqrt(dx * dx + dy * dy)
	var ang := atan2(dy, dx)
	flip = dx < 0.0
	back = dy < -absf(dx) * 0.8
	var hast: float = g.haste
	var moved := false
	var base_speed := spd

	match kind:
		"ossicle":
			match st:
				"idle":
					cd -= dt
					if dist < 76.0 and cd <= 0.0:
						st = "crouch"
						t = 0.0
					elif dist > 26.0:
						moved = _step(g, ang, spd, dt)
				"crouch":
					t += dt
					if t >= 0.34 * hast:
						st = "leap"
						t = 0.0
						aim_a = ang
						hit = false
						g.add_fx({"kind": "puff", "x": x, "y": y, "z": 4.0, "dur": 0.3, "r": 10.0, "color": Color(0.6, 0.55, 0.5)})
				"leap":
					t += dt
					z = sin(clampf(t / 0.36, 0.0, 1.0) * PI) * 14.0
					moved = _step(g, aim_a, 350.0, dt)
					if not hit and dist < r + p.R + 5.0:
						hit = true
						g.hurt_player(1.0, x, y)
					if t >= 0.36:
						z = 0.0
						st = "idle"
						t = 0.0
						cd = 1.25
						Sfx.play("leap", 1.3, 0.5)
		"penitent":
			match st:
				"idle":
					cd -= dt
					var reach := 114.0 if warden else 88.0
					if cd <= 0.0 and dist < reach + 22.0:
						st = "wind"
						t = 0.0
						aim_a = ang
						var wdur := (0.56 if not warden else 0.62) * hast
						var half := 1.5 if warden else 1.0
						g.add_hazard({"kind": "cone", "owner": self, "x": x, "y": y, "a": aim_a, "r": reach, "half": half, "warn": wdur, "dur": 0.24, "t": 0.0, "resolved": false, "fan": 9 if warden else 0, "fan_spread": 0.16})
						Sfx.play("whip", 0.6, 0.5)
					elif dist > 74.0:
						moved = _step(g, ang, spd, dt)
					elif dist < 44.0:
						moved = _step(g, ang + PI, spd * 0.6, dt)
				"wind":
					t += dt
					var wdur2 := (0.56 if not warden else 0.62) * hast
					if t >= wdur2:
						# The blow itself is resolved by the telegraphed cone hazard in Game.
						st = "rest"
						t = 0.0
				"rest":
					t += dt
					if t >= 0.5:
						st = "idle"
						t = 0.0
						cd = (1.2 if warden else 1.35) * hast
		"chandler":
			match st:
				"idle":
					cd -= dt
					if dist < 140.0:
						moved = _step(g, ang + PI + 0.5, spd, dt)
					elif dist > 235.0:
						moved = _step(g, ang, spd, dt)
					elif cd > 0.6:
						moved = _step(g, ang + PI * 0.5 * (1.0 if int(seed_f) % 2 == 0 else -1.0), spd * 0.7, dt)
					if cd <= 0.0:
						st = "cast"
						t = 0.0
						var n := (4 if warden else 1) + (1 if g.depth > 2 else 0) + (1 if (elite and not warden) else 0)
						for i in n:
							var off := Vector2.ZERO
							if i > 0:
								var oa := float(i) / float(n) * TAU + seed_f
								off = Vector2(cos(oa), sin(oa)) * 58.0
							g.add_hazard({
								"kind": "circle", "x": p.x + off.x, "y": p.y + off.y, "r": 40.0,
								"warn": (0.9 + i * 0.1) * hast, "dur": 0.26, "t": 0.0, "resolved": false, "tone": "fire",
							})
						Sfx.play("sing", 0.8, 0.5)
				"cast":
					t += dt
					if t >= 0.45:
						st = "idle"
						t = 0.0
						cd = 2.4 * hast
		"snuffer":
			match st:
				"idle":
					cd -= dt
					z = 18.0 + sin(g.time * 4.0 + seed_f) * 3.0
					if dist < 138.0 and cd <= 0.0:
						st = "aim"
						t = 0.0
						aim_a = ang
						g.add_hazard({"kind": "line", "owner": self, "a": aim_a, "len": 320.0, "both": false, "halfw": 14.0, "warn": 0.5 * hast, "dur": 0.16, "t": 0.0, "resolved": false, "use_aim": true})
						Sfx.play("whip", 0.5, 0.4)
					else:
						var c = g.nearest_lit_candle(x, y)
						if not c.is_empty():
							var ca := atan2(float(c.y) - y, float(c.x) - x)
							if Vector2(x, y).distance_to(Vector2(float(c.x), float(c.y))) < 20.0:
								st = "snuff"
								t = 0.0
								bdata["candle"] = c
							else:
								moved = _step(g, ca, spd, dt)
						elif dist > 110.0:
							moved = _step(g, ang, spd * 0.8, dt)
				"aim":
					t += dt
					aim_a = ang
					if t >= 0.5 * hast:
						st = "rush"
						t = 0.0
						hit = false
						aim_a = ang
				"rush":
					t += dt
					moved = _step(g, aim_a, 430.0, dt)
					if not hit and dist < r + p.R + 5.0:
						hit = true
						g.hurt_player(1.0, x, y)
					if t >= 0.36:
						st = "idle"
						t = 0.0
						cd = 1.3 * hast
				"snuff":
					t += dt
					if bdata.has("candle"):
						var cc: Dictionary = bdata["candle"]
						if t >= 0.95 * hast:
							if cc.lit:
								g.snuff_candle(cc, true)
							bdata.erase("candle")
							st = "idle"
							t = 0.0
							cd = 0.5
		"chorister":
			match st:
				"idle":
					cd -= dt
					z = 12.0 + sin(g.time * 3.0 + seed_f) * 3.0
					if dist < 130.0:
						moved = _step(g, ang + PI, spd, dt)
					elif dist > 235.0:
						moved = _step(g, ang, spd, dt)
					else:
						moved = _step(g, ang + PI * 0.5 * (1.0 if int(seed_f) % 2 == 0 else -1.0), spd * 0.6, dt)
					if cd <= 0.0:
						st = "sing"
						t = 0.0
						sub = 0
						hit = false
				"sing":
					t += dt
					var volleys := 3 if warden else 1
					var step := 0.36 * hast
					if sub < volleys and t >= sub * step:
						sub += 1
						Sfx.play("sing", 1.0 + sub * 0.08, 0.6)
						var radial := (sub + int(seed_f)) % 2 == 0 if not warden else (sub == 2)
						if radial:
							var n2 := 11 + mini(7, g.depth)
							var offa: float = (g.time * 0.7) + sub * 0.37
							for i in n2:
								var a2: float = offa + float(i) / float(n2) * TAU
								g.add_shot({"x": x, "y": y, "z": 16.0, "vx": cos(a2) * 150.0, "vy": sin(a2) * 150.0, "dmg": 1.0, "k": "bead", "r": 6.0, "friendly": false, "life": 3.2})
						else:
							for i in 5:
								var a3 := ang + (float(i) - 2.0) * 0.17
								g.add_shot({"x": x, "y": y, "z": 16.0, "vx": cos(a3) * 190.0, "vy": sin(a3) * 190.0, "dmg": 1.0, "k": "bone", "r": 5.5, "friendly": false, "life": 3.0})
					if t >= volleys * step + 0.3:
						st = "idle"
						t = 0.0
						cd = 2.5 * hast
		"sexton":
			match st:
				"idle":
					cd -= dt
					if dist < 104.0 and cd <= 0.25:
						st = "wind"
						t = 0.0
						aim_a = ang
						var sr := 80.0 if warden else 64.0
						var wd2 := 0.76 * hast
						g.add_hazard({
							"kind": "circle", "x": x + cos(ang) * 50.0, "y": y + sin(ang) * 50.0, "r": sr,
							"warn": wd2, "dur": 0.3, "t": 0.0, "resolved": false, "tone": "slam",
							"ring_shots": 10 if warden else 0,
						})
						Sfx.play("wind", 0.6, 0.7)
					elif dist >= 120.0 and dist < 330.0 and cd <= 0.0:
						st = "charge_wind"
						t = 0.0
						aim_a = ang
						g.add_hazard({"kind": "line", "owner": self, "a": aim_a, "len": 360.0, "both": false, "halfw": 18.0, "warn": 0.6 * hast, "dur": 0.2, "t": 0.0, "resolved": false})
						Sfx.play("charge", 0.8, 0.7)
					elif dist > 62.0:
						moved = _step(g, ang, spd, dt)
				"wind":
					t += dt
					if t >= 0.76 * hast:
						st = "recover"
						t = 0.0
						cd = 1.5 * hast
				"recover":
					t += dt
					if t >= 0.25:
						st = "idle"
						t = 0.0
				"charge_wind":
					t += dt
					aim_a = lerp_angle(aim_a, ang, 0.06)
					if t >= 0.6 * hast:
						st = "charge"
						t = 0.0
						hit = false
						bdata["stuck_n"] = 0
				"charge":
					t += dt
					var before := Vector2(x, y)
					var after: Vector2 = g.move_foe(self, cos(aim_a) * 410.0 * dt, sin(aim_a) * 410.0 * dt)
					moved = true
					if after.distance_to(before) < 410.0 * dt * 0.5:
						bdata["stuck_n"] = int(bdata.get("stuck_n", 0)) + 1
					else:
						bdata["stuck_n"] = 0
					if not hit and dist < r + p.R + 8.0:
						hit = true
						g.hurt_player(1.0, x, y)
					if int(bdata.get("stuck_n", 0)) >= 2:
						st = "stuck"
						t = 0.0
						g.shake(5.0)
						Sfx.play("stone", 1.0, 0.9)
						g.add_fx({"kind": "burst", "x": x, "y": y, "z": 10.0, "dur": 0.4, "r": 26.0, "color": Color(0.75, 0.7, 0.66), "n": 10})
					elif t >= 0.86:
						st = "idle"
						t = 0.0
						cd = 1.4 * hast
				"stuck":
					t += dt
					if t >= 1.5:
						st = "idle"
						t = 0.0
						cd = 0.7 * hast

	if moved:
		walk += dt * 8.0 * clampf(base_speed / 80.0, 0.6, 1.6)
	else:
		walk += dt * 1.5


func _step(g, ang: float, speed: float, dt: float) -> bool:
	var before := Vector2(x, y)
	var got: Vector2 = g.move_foe(self, cos(ang) * speed * dt, sin(ang) * speed * dt)
	return got.distance_to(before) > speed * dt * 0.25


func _apply_knock(g, dt: float) -> void:
	if absf(kx) < 1.0 and absf(ky) < 1.0:
		kx = 0.0
		ky = 0.0
		return
	g.move_foe(self, kx * dt, ky * dt)
	var f := maxf(0.0, 1.0 - dt * 9.0)
	kx *= f
	ky *= f


func _warden_checks(g) -> void:
	var ths := [[0.66, 0], [0.33, 1]]
	for th in ths:
		var idx: int = int(th[1])
		if not called[idx] and hp <= max_hp * float(th[0]):
			called[idx] = true
			var n := 2 + int(floor(g.depth / 3.0))
			var add_kind := "snuffer" if kind == "chandler" else "ossicle"
			Sfx.play("roar", 1.1, 0.8)
			g.shake(4.0)
			g.add_fx({"kind": "shock", "x": x, "y": y, "z": 4.0, "dur": 0.5, "r": 30.0, "r1": 110.0, "color": Color(1.0, 0.3, 0.22)})
			for i in n:
				var pos: Vector2 = g.room.free_spot(g.rng, g.player.x, g.player.y, 12.0, 90.0)
				g.spawn_add(add_kind, false, pos.x, pos.y, 0.6 + i * 0.18)


# ------------------------------------------------------------------ the bishop

func _boss_update(g, dt: float) -> void:
	var p = g.player
	if cine_kind == "intro":
		cine_t += dt
		z = 18.0 + sin(g.time * 2.0) * 4.0
		if cine_t >= 3.0:
			cine_kind = ""
			cine_t = 0.0
			bcd = 0.9
			g.cine_ended("intro")
		return
	if cine_kind == "turn":
		cine_t += dt
		z = sin(clampf(cine_t / 3.6, 0.0, 1.0) * PI) * 26.0 + 18.0
		if int(cine_t * 5.0) != int((cine_t - dt) * 5.0):
			g.add_fx({"kind": "ring", "x": x, "y": y, "z": 20.0, "dur": 0.6, "r": 20.0, "r1": 120.0, "color": Color(0.85, 0.12, 0.1)})
		if cine_t >= 3.6:
			cine_kind = ""
			cine_t = 0.0
			z = 18.0
			bcd = 0.8
			g.cine_ended("turn")
		return
	if cine_kind == "end":
		cine_t += dt
		z = maxf(0.0, 18.0 - cine_t * 5.0)
		if int(cine_t * 8.0) != int((cine_t - dt) * 8.0):
			g.add_fx({"kind": "burst", "x": x + g.rng.range_f(-30.0, 30.0), "y": y + g.rng.range_f(-20.0, 20.0), "z": 40.0 + g.rng.range_f(0.0, 60.0), "dur": 0.9, "r": 40.0, "color": Color(1.0, 0.75, 0.4), "n": 14})
			Sfx.play("toll", 1.0 + cine_t * 0.08, 0.5)
		if cine_t >= 4.4:
			cine_kind = "done"
			gone = true
			g.boss_slain()
		return

	_apply_knock(g, dt)
	if stun > 0.0:
		stun -= dt
		return
	if kneel > 0.0:
		kneel -= dt
		z = 10.0 + kneel * 1.2
		return
	var dx: float = p.x - x
	var dy: float = p.y - y
	var dist := sqrt(dx * dx + dy * dy)
	var ang := atan2(dy, dx)
	flip = dx < 0.0
	back = false
	var hast: float = g.haste
	z = 18.0 + sin(g.time * 1.8) * 5.0

	if st == "pat":
		_boss_pattern(g, dt, dist, ang)
		return

	# Drift around the vessel, keeping some distance.
	posture = maxf(0.0, posture - 3.0 * dt)
	if posture >= 330.0 + phase * 60.0:
		posture = 0.0
		kneel = 2.8
		st = "idle"
		bdata.clear()
		g.shake(4.0)
		Sfx.play("roar", 0.85, 0.9)
		g.toast("heKneels", "")
		g.add_fx({"kind": "ring", "x": x, "y": y, "z": 30.0, "dur": 0.5, "r": 20.0, "r1": 110.0, "color": Color(1.0, 0.85, 0.5)})
		return
	var move_spd := spd * (1.5 if phase == 2 else 1.0) * (1.0 - clampf(kneel, 0.0, 1.0))
	var moved := false
	if dist > 180.0:
		moved = _step(g, ang, move_spd, dt)
	elif dist < 105.0:
		moved = _step(g, ang + PI, move_spd, dt)
	else:
		moved = _step(g, ang + PI * 0.5 * (1.0 if int(g.time * 0.25) % 2 == 0 else -1.0), move_spd * 0.7, dt)
	walk += dt * (4.0 if moved else 1.0)
	bcd -= dt
	if bcd <= 0.0:
		_boss_pick(g)


func _boss_pick(g) -> void:
	if pat_queue.is_empty():
		if phase == 1:
			pat_queue = g.rng.shuffle(BOSS_CYCLE_1.duplicate())
		else:
			pat_queue = g.rng.shuffle(["hands", "procession", "rosary", "fall", "hands", "rosary"])
	pat = str(pat_queue.pop_back())
	st = "pat"
	t = 0.0
	sub = 0
	hit = false
	bdata = {"name": pat, "step": 0}
	var p = g.player
	match pat:
		"sweep":
			aim_a = atan2(p.y - y, p.x - x)
			g.add_hazard({"kind": "cone", "x": x, "y": y, "a": aim_a, "r": 168.0, "half": 1.25, "warn": 0.66 * g.haste, "dur": 0.26, "t": 0.0, "resolved": false, "owner": self, "boss": true})
			Sfx.play("wind", 0.75, 0.9)
		"litany":
			pass
		"interdict":
			bdata["px"] = p.x
			bdata["py"] = p.y
			var w1: float = 0.95 * g.haste
			for a in [0.0, PI * 0.5]:
				g.add_hazard({"kind": "line", "x": p.x, "y": p.y, "a": a, "len": 560.0, "both": true, "halfw": 20.0, "warn": w1, "dur": 0.22, "t": 0.0, "resolved": false, "owner": self})
			Sfx.play("charge", 0.6, 0.9)
		"call":
			var kinds := ["ossicle", "snuffer", "ossicle"] if phase == 1 else ["snuffer", "ossicle", "ossicle"]
			for i in 3:
				var pos: Vector2 = g.room.free_spot(g.rng, p.x, p.y, 12.0, 110.0)
				g.spawn_add(str(kinds[i]), false, pos.x, pos.y, 0.5 + i * 0.2)
			g.add_fx({"kind": "ring", "x": x, "y": y, "z": 8.0, "dur": 0.7, "r": 20.0, "r1": 150.0, "color": Color(0.9, 0.25, 0.2)})
			Sfx.play("roar", 1.0, 0.8)
		"snuff":
			targets = []
			for c in g.room.candles:
				if c.lit:
					targets.append(c)
			g.rng.shuffle(targets)
			targets = targets.slice(0, 3)
			sub = 0
		"hands":
			var n: int = 6 + g.loop
			var pred := Vector2(p.x + cos(p.face) * 0.0, p.y)
			var base_a: float = g.rng.range_f(0.0, TAU)
			for i in n:
				var off := Vector2.ZERO
				if i > 0:
					off = Vector2(cos(base_a + i * TAU / float(n - 1)), sin(base_a + i * TAU / float(n - 1))) * (78.0 + (i % 2) * 30.0)
				var hx := clampf(pred.x + off.x, 50.0, g.room.w - 50.0)
				var hy := clampf(pred.y + off.y, 60.0, g.room.h - 50.0)
				g.add_hazard({"kind": "circle", "x": hx, "y": hy, "r": 54.0, "warn": (0.7 + (0.06 if i == 0 else 0.0)) * g.haste, "dur": 0.3, "t": 0.0, "resolved": false, "tone": "hand", "pool": true, "owner": self})
			Sfx.play("wind", 0.5, 1.0)
		"procession":
			bdata["gap"] = g.rng.int_range(1, 7)
			sub = 0
		"rosary":
			bdata["base"] = g.rng.range_f(0.0, TAU)
			bdata["tick"] = 0.0
			Sfx.play("sing", 0.8, 0.8)
		"fall":
			bdata["tx"] = p.x
			bdata["ty"] = p.y
			Sfx.play("roar", 1.2, 0.8)
			g.add_fx({"kind": "puff", "x": x, "y": y, "z": 6.0, "dur": 0.5, "r": 30.0, "color": Color(0.7, 0.5, 0.7)})
		_:
			pass


func _boss_pattern(g, dt: float, dist: float, ang: float) -> void:
	var p = g.player
	t += dt
	var hast: float = g.haste
	match pat:
		"sweep":
			var wt: float = 0.66 * hast
			if sub == 0 and t >= wt:
				sub = 1
				g.add_fx({"kind": "slash", "x": x, "y": y, "z": 26.0, "a": aim_a, "r": 168.0, "half": 1.25, "dur": 0.3, "color": Color(1.0, 0.35, 0.25)})
				for i in 9:
					var a := aim_a + (float(i) - 4.0) * 0.135
					g.add_shot({"x": x, "y": y, "z": 34.0, "vx": cos(a) * 200.0, "vy": sin(a) * 200.0, "dmg": 1.0, "k": "bone", "r": 5.5, "friendly": false, "life": 2.8})
				Sfx.play("whip", 0.7, 1.0)
			if t >= wt + 0.36:
				_boss_done(1.2)
		"litany":
			var n: int = 17 + g.loop * 2
			if sub < 3 and t >= sub * 0.42 * hast:
				sub += 1
				var offa: float = sub * PI / float(n) + g.rng.range_f(-0.05, 0.05)
				var speed := 128.0 + sub * 14.0
				for i in n:
					var a: float = offa + float(i) / float(n) * TAU
					g.add_shot({"x": x, "y": y, "z": 34.0, "vx": cos(a) * speed, "vy": sin(a) * speed, "dmg": 1.0, "k": "bead", "r": 6.0, "friendly": false, "life": 4.2})
				Sfx.play("sing", 0.9 + sub * 0.08, 0.8)
				g.add_fx({"kind": "ring", "x": x, "y": y, "z": 28.0, "dur": 0.4, "r": 20.0, "r1": 70.0, "color": Color(0.95, 0.75, 0.4)})
			if t >= (2 * 0.42 + 0.5) * hast:
				_boss_done(1.25)
		"interdict":
			var w1: float = 0.95 * hast
			if sub == 0 and t >= w1 + 0.22:
				sub = 1
				var w2: float = 0.62 * hast
				for a in [PI * 0.25, -PI * 0.25]:
					g.add_hazard({"kind": "line", "x": p.x, "y": p.y, "a": a, "len": 560.0, "both": true, "halfw": 20.0, "warn": w2, "dur": 0.22, "t": 0.0, "resolved": false, "owner": self})
				Sfx.play("charge", 0.8, 0.9)
				bdata["t2"] = t
			elif sub == 1 and t >= float(bdata.get("t2", 0.0)) + 0.62 * hast + 0.3:
				_boss_done(1.25)
		"call":
			if t >= 0.7:
				_boss_done(1.2)
		"snuff":
			if sub == 0:
				sub = 1
				_snuffed = 0
				for c in targets:
					if c.lit:
						g.snuff_candle(c, true)
						_snuffed += 1
				Sfx.play("snuff", 0.8, 0.9)
			elif sub == 1 and t >= 0.35:
				sub = 2
				for c in targets:
					var ca := atan2(p.y - float(c.y), p.x - float(c.x))
					for i in 5:
						var a := ca + (float(i) - 2.0) * 0.13
						g.add_shot({"x": float(c.x), "y": float(c.y), "z": 22.0, "vx": cos(a) * 190.0, "vy": sin(a) * 190.0, "dmg": 1.0, "k": "bone", "r": 5.5, "friendly": false, "life": 3.0})
				Sfx.play("sing", 0.7, 0.7)
			if t >= 0.85:
				_boss_done(1.2)
		"hands":
			if t >= 0.95:
				_boss_done(1.15)
		"procession":
			if sub < 3 and t >= sub * 0.52:
				var nn := 9
				var gapx: int = int(bdata.get("gap", 4)) + sub
				var a2 := atan2(p.y - y, p.x - x)
				var d := Vector2(cos(a2), sin(a2))
				var perp := Vector2(-d.y, d.x)
				var org := Vector2(x, y) + d * 80.0
				for i in nn:
					if posmod(i, nn) == posmod(gapx, nn):
						continue
					var sp := org + perp * (float(i) - 4.0) * 36.0
					if sp.x < 30.0 or sp.y < 30.0 or sp.x > g.room.w - 30.0 or sp.y > g.room.h - 30.0:
						continue
					g.add_shot({"x": sp.x, "y": sp.y, "z": 26.0, "vx": d.x * 165.0, "vy": d.y * 165.0, "dmg": 1.0, "k": "skull", "r": 7.5, "friendly": false, "life": 4.2})
				Sfx.play("whip", 0.45, 0.6)
				sub += 1
			if t >= 3 * 0.52 + 0.45:
				_boss_done(1.25)
		"rosary":
			var tick: float = float(bdata.get("tick", 0.0)) - dt
			if t < 2.2:
				while tick <= 0.0:
					tick += 0.085
					var base_a: float = float(bdata.get("base", 0.0)) + t * 4.1
					for arm in 2:
						var a3 := base_a + arm * PI
						g.add_shot({"x": x, "y": y, "z": 26.0, "vx": cos(a3) * 158.0, "vy": sin(a3) * 158.0, "dmg": 1.0, "k": "bead", "r": 5.5, "friendly": false, "life": 4.4})
				bdata["tick"] = tick
			if t >= 2.5:
				_boss_done(1.25)
		"fall":
			var t0 := 0.45
			var t1 := 1.3
			if t < t0:
				z = lerpf(18.0, 420.0, Iso.ease_out(t / t0))
				bdata["tx"] = p.x
				bdata["ty"] = p.y
			elif t < t1:
				bdata["tx"] = lerpf(float(bdata.get("tx", x)), p.x, 0.14)
				bdata["ty"] = lerpf(float(bdata.get("ty", y)), p.y, 0.14)
				z = 420.0
			elif sub == 0:
				sub = 1
				var tx: float = clampf(float(bdata.get("tx", x)), 60.0, g.room.w - 60.0)
				var ty: float = clampf(float(bdata.get("ty", y)), 70.0, g.room.h - 60.0)
				bdata["sx"] = tx
				bdata["sy"] = ty
				g.add_hazard({"kind": "circle", "x": tx, "y": ty, "r": 80.0, "warn": 0.42 * hast, "dur": 0.32, "t": 0.0, "resolved": false, "tone": "slam", "owner": self})
				g.add_hazard({"kind": "ring", "x": tx, "y": ty, "r": 24.0, "max_r": 560.0, "speed": 265.0, "warn": 0.0, "dur": 0.0, "t": 0.0, "resolved": true, "hit": false, "owner": self})
				for i in 14:
					var a4 := float(i) / 14.0 * TAU + 0.2
					g.add_shot({"x": tx, "y": ty, "z": 20.0, "vx": cos(a4) * 160.0, "vy": sin(a4) * 160.0, "dmg": 1.0, "k": "bead", "r": 5.5, "friendly": false, "life": 4.0})
				Sfx.play("roar", 1.3, 0.9)
				g.shake(8.0)
			elif t >= t1 + 0.42 * hast and sub == 1:
				sub = 2
				x = float(bdata.get("sx", x))
				y = float(bdata.get("sy", y))
				z = 18.0
				g.add_fx({"kind": "shock", "x": x, "y": y, "z": 4.0, "dur": 0.5, "r": 30.0, "r1": 130.0, "color": Color(1.0, 0.4, 0.3)})
				Sfx.play("slam", 0.7, 1.0)
				g.shake(9.0)
				kneel = 1.5
				_boss_done(0.6)
		_:
			_boss_done(1.0)


func _boss_done(next_cd: float) -> void:
	st = "idle"
	pat = ""
	t = 0.0
	bdata.clear()
	bcd = next_cd
