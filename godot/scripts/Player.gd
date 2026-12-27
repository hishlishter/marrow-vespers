class_name Player
extends RefCounted
## The monk. Owns movement, the step (dash), the rite and the melee / ranged
## state machines; area damage, ash and tolls are resolved by Game.gd.
## Numbers ported from src/game/player.ts.

const R := 11.0
const TURN := 0.0

## [sprite, flip, hand dx, hand dy] for the eight facings (Iso.octant order).
const LOOKS := [
	["p_side", false, -7.0, -21.0], ["p_dr", false, -11.0, -18.0], ["p_down", false, -14.0, -20.0], ["p_dr", true, 11.0, -18.0],
	["p_side", true, 7.0, -21.0], ["p_ur", true, -15.0, -18.0], ["p_up", false, 14.0, -20.0], ["p_ur", false, 15.0, -18.0],
]

var x := 0.0
var y := 0.0
var z := 0.0
var face := -PI * 0.5
var look := 6
var flip := false
var hand := Vector2(0, -20)

var hp := 5.0
var max_hp := 5
var rot := 0.0
var inv := 0.0
var flash := 0.0
var dead := false
var dead_t := 0.0
var hurt_t := 0.0

var act := "none"
var act_t := 0.0
var charge := 0.0
var atk_angle := 0.0
var hit_done := false
var whirl_tick := 0.0
var hurl_t := -1.0
var hurl_dir := 0.0
var hurl_len := 0.0
var hurl_tip := Vector2.ZERO
var slam_r := 0.0
var slam_pt := Vector2.ZERO
var slam_full := false

var shoot_cd := 0.0
var kick_flash := 0.0
## Ranged presentation state. These values never affect firing or damage.
var ranged_raise := 0.0
var ranged_t := 99.0
var ranged_aim := 0.0
var ranged_cd := 0.0
var dash_cd := 0.0
var dash_t := 0.0
var dash_n := 1
var dash_dx := 1.0
var dash_dy := 0.0
var ghosts: Array = []

var walk := 0.0
var bob := 0.0
var moving := 0.0

var _prev_melee := false
var _prev_ranged := false
var _prev_dash := false
var _prev_rite := false
var _ghost_acc := 0.0
var _trail_acc := 0.0
## The striking head of the melee weapon in floor coordinates, for the
## swinging animation (the censer's chain is simulated around the hand).
var cx := 0.0
var cy := 0.0
var cz := 0.0
var cvx := 0.0
var cvy := 0.0
var ca := PI * 0.5
var cr := 0.0
var pcx := 0.0
var pcy := 0.0
var la := NAN
var lr := 0.0
var aimA := 0.0
var trail: Array = []
## Time since a hammer/maul blow was released, and the direction it fell in.
var slam_t := -1.0
var slam_aim := 0.0


func reset_room(dash_steps: int) -> void:
	dash_n = dash_steps
	act = "none"
	act_t = 0.0
	charge = 0.0
	whirl_tick = 0.0
	hurl_t = -1.0
	ghosts.clear()
	_prev_melee = false
	_prev_ranged = false
	_prev_dash = false
	_prev_rite = false
	cx = x
	cy = y
	cz = z
	cvx = 0.0
	cvy = 0.0
	ca = PI * 0.5
	cr = 0.0
	pcx = x
	pcy = y
	la = NAN
	lr = 0.0
	aimA = face
	trail.clear()
	slam_t = -1.0
	slam_aim = face
	kick_flash = 0.0
	ranged_raise = 0.0
	ranged_t = 99.0
	ranged_aim = face
	ranged_cd = 0.0


func hand_screen() -> Vector2:
	return Vector2(Iso.iso_x(x, y) + hand.x, Iso.iso_y(x, y, z) + hand.y)


func is_free() -> bool:
	return act == "none" or act == "whirl" or act == "wind" or act == "hurl" or (act == "recover" and act_t > 0.1)


func _face_to(a: float) -> void:
	face = lerp_angle(face, a, 0.42)


func update(g, dt: float) -> void:
	# Timers.
	inv = maxf(0.0, inv - dt)
	flash = maxf(0.0, flash - dt)
	hurt_t = maxf(0.0, hurt_t - dt)
	shoot_cd = maxf(0.0, shoot_cd - dt)
	dash_cd = maxf(0.0, dash_cd - dt)
	kick_flash = maxf(0.0, kick_flash - dt)
	ranged_t = minf(ranged_t + dt, 10.0)
	if slam_t >= 0.0:
		slam_t += dt
	# Ghosts.
	var gi := ghosts.size() - 1
	while gi >= 0:
		ghosts[gi].t += dt
		if ghosts[gi].t > 0.26:
			ghosts.remove_at(gi)
		gi -= 1

	if dead:
		dead_t += dt
		ranged_raise = move_toward(ranged_raise, 0.0, dt * 8.0)
		return

	var mods: Dictionary = g.mods
	var mst: Dictionary = WeaponData.melee(g.melee_id)
	cur_mst = mst
	var mkind: String = str(mst.kind)

	var mvx := Input.get_axis("mv_left", "mv_right")
	var mvy := Input.get_axis("mv_up", "mv_down")
	var mlen := sqrt(mvx * mvx + mvy * mvy)
	var fl := Iso.to_floor(mvx, mvy)
	var fdir := fl.normalized() if fl.length() > 0.01 else Vector2.RIGHT
	var move_mag := clampf(mlen, 0.0, 1.0)

	var steer: float = g.aim_angle()

	if is_free():
		if not is_nan(steer):
			_face_to(steer)
		elif move_mag > 0.2:
			_face_to(atan2(fdir.y, fdir.x))

	# Look direction and hand anchor (also needed by the swinging weapon head).
	look = Iso.octant(face)
	var lk: Array = LOOKS[look]
	flip = lk[1]
	hand = Vector2(float(lk[2]), float(lk[3]))

	# A click that closed a menu (or pressed a HUD button) must not swing the weapon.
	var blocked: bool = g.main != null and g.main.input_guard > 0.0
	var melee_held := Input.is_action_pressed("melee") and not blocked
	var melee_down := melee_held and not _prev_melee
	var ranged_held := Input.is_action_pressed("ranged") and not blocked
	var ranged_down := ranged_held and not _prev_ranged
	# Keep the last shot direction while the weapon is being lowered again.
	if ranged_held and (act == "none" or act == "recover" or act == "whirl"):
		ranged_aim = face
	var dash_down := Input.is_action_pressed("dash") and not blocked and not _prev_dash
	var rite_down := Input.is_action_pressed("rite") and not blocked and not _prev_rite

	# ------------------------------------------------------------- step/dash
	if dash_t > 0.0:
		dash_t -= dt
		var v := 560.0 * (0.5 + 0.5 * minf(1.0, dash_t / 0.12))
		g.move_player(self, dash_dx * v * dt, dash_dy * v * dt)
		_ghost_acc += dt * 30.0
		if _ghost_acc >= 1.0:
			_ghost_acc -= 1.0
			ghosts.append({"x": x, "y": y, "z": z, "look": look, "flip": flip, "t": 0.0})
		if mods.trail:
			_trail_acc += dt * 26.0
			if _trail_acc >= 1.0:
				_trail_acc -= 1.0
				g.add_hazard({"kind": "fire", "x": x, "y": y, "r": 22.0, "life": 1.5, "max_life": 1.5, "friendly": true})
	elif dash_down and dash_cd <= 0.0 and dash_n > 0:
		dash_n -= 1
		dash_cd = Content.DASH_CD / maxf(0.1, float(mods.stepFast))
		dash_t = 0.2
		inv = maxf(inv, 0.27)
		if move_mag > 0.2:
			var dd := fl.normalized()
			dash_dx = dd.x
			dash_dy = dd.y
		else:
			dash_dx = cos(face)
			dash_dy = sin(face)
		Sfx.play("dash", 1.0, 0.8)
		g.add_fx({"kind": "puff", "x": x, "y": y, "z": 6.0, "dur": 0.35, "r": 14.0, "color": Color(0.55, 0.5, 0.55)})

	# ---------------------------------------------------------------- ranged
	if shoot_cd <= 0.0:
		if ranged_down or (ranged_held and (act == "none" or act == "whirl" or act == "wind")):
			shoot_cd = float(WeaponData.ranged(g.ranged_id).cd) / maxf(0.2, float(mods.fireRate))
			ranged_cd = shoot_cd
			g.fire_ranged(self, face)

	# ----------------------------------------------------------------- melee
	if melee_down or (melee_held and act == "none" and mkind == "hatchet"):
		if mkind == "censer" or mkind == "hatchet":
			_start_sweep(g, mst)
		elif mkind == "hammer" or mkind == "maul":
			act = "wind"
			act_t = 0.0
			charge = 0.0
			atk_angle = face
			slam_t = -1.0
			Sfx.play("wind", 1.0, 0.7)
	elif mkind == "censer" and melee_held and act == "sweep" and hit_done and act_t >= _sweep_dur(mst) * 0.75:
		# Flow from a held sweep straight into the whirl.
		act = "whirl"
		act_t = 0.0
		whirl_tick = 0.04
		atk_angle = face
		Sfx.play("whirl", 1.0, 0.7)

	match act:
		"sweep":
			act_t += dt
			var dur := _sweep_dur(mst)
			if not hit_done and act_t < dur * 0.45:
				atk_angle = lerp_angle(atk_angle, face if not is_nan(steer) else atk_angle, 0.5)
			if not hit_done and act_t >= dur * 0.3:
				hit_done = true
				var reach: float = Content.REACH * float(mst.reach) * float(mods.reach)
				var dmg: float = 8.5 * float(mst.dmg) * float(mods.meleeDmg)
				g.melee_arc(self, atk_angle, 4.1 * 0.5, reach, dmg, mst, {"ash": int(mst.ash), "crit": true})
				Sfx.play("sweep", 1.0 if mkind == "censer" else 1.25, 0.8)
			if act_t >= dur:
				if mkind == "censer" and melee_held:
					act = "whirl"
					act_t = 0.0
					whirl_tick = 0.06
					atk_angle = face
				else:
					act = "none"
					act_t = 0.0
		"whirl":
			act_t += dt
			atk_angle = face
			whirl_tick -= dt
			if whirl_tick <= 0.0:
				whirl_tick = 0.27
				var reach2: float = Content.REACH * float(mst.reach) * float(mods.reach) * 0.98
				g.melee_circle(self, reach2, 7.0 * float(mst.dmg) * float(mods.meleeDmg), mst, {"ash": int(mst.ash), "crit": true})
				Sfx.play("sweep", 0.9, 0.55)
			if not melee_held and act_t >= 0.18:
				# Let go: hurl the censer on its long chain.
				hurl_dir = face
				hurl_len = Content.REACH * float(mst.reach) * float(mods.reach) * 2.6
				hurl_tip = Vector2(x + cos(hurl_dir) * hurl_len, y + sin(hurl_dir) * hurl_len)
				trail.clear()
				la = NAN
				g.hurl_chain(self, hurl_dir, hurl_len, 13.0 * float(mst.dmg) * float(mods.meleeDmg), mst)
				act = "hurl"
				act_t = 0.0
				hurl_t = 0.0
				Sfx.play("hurl", 1.0, 0.9)
		"hurl":
			act_t += dt
			hurl_t += dt
			if act_t >= 0.24:
				act = "recover"
				act_t = 0.0
				hurl_t = -1.0
		"wind":
			act_t += dt
			charge = minf(1.0, charge + dt / 0.55)
			atk_angle = face if not is_nan(steer) else atk_angle
			if not melee_held:
				var full := charge >= 0.999
				slam_r = (70.0 if full else 48.0) * float(mods.slam) * float(mst.reach)
				slam_pt = Vector2(x + cos(face) * 50.0 * float(mst.reach), y + sin(face) * 50.0 * float(mst.reach))
				slam_full = full
				slam_t = 0.0
				slam_aim = face
				var dmg: float = (25.0 + 27.0 * charge) * float(mst.dmg) * float(mods.meleeDmg)
				g.melee_slam(self, slam_pt, slam_r, dmg, mst, {"ash": int(mst.ash), "crit": true, "stun": 0.42 if mkind == "hammer" else 0.5, "full": full, "kb": 400.0 if full else 270.0})
				act = "recover"
				act_t = 0.0
				charge = 0.0
				Sfx.play("slam", 0.9 if full else 1.1, 1.0)
		"recover":
			act_t += dt
			if act_t >= 0.2:
				act = "none"
				act_t = 0.0
				slam_t = -1.0
		_:
			act = "none"
			slam_t = -1.0

	# ------------------------------------------------------------------ rite
	if rite_down and rot >= float(Content.RITE_COST):
		g.do_rite(self)

	# -------------------------------------------------------------- movement
	var pace := 1.0
	match act:
		"sweep":
			pace = 0.82
		"whirl":
			pace = 0.74
		"hurl":
			pace = 0.85
		"wind":
			pace = 0.45
		"slam":
			pace = 0.0
		"recover":
			pace = 0.45
	if dash_t <= 0.0 and move_mag > 0.05:
		var sp: float = Content.PLAYER_SPEED * float(mods.speed) * pace
		var d := fl * (sp * minf(1.0, mlen) * dt)
		g.move_player(self, d.x, d.y)
		walk += dt * 7.5 * (sp / 162.0)
		moving = move_mag
	else:
		moving = 0.0
		walk += dt * 2.0

	# The web's walking cadence: two bobbing half-steps per stride.
	var walking := moving > 0.08 and dash_t <= 0.0
	var step := sin(walk * PI)
	if walking:
		bob = roundf(absf(step) * 2.2)
	else:
		bob = 1.0 if sin(float(g.time) * 2.4) > 0.4 else 0.0

	_update_weapon_head(g, dt, mst, mkind)
	for q in trail:
		q.t = float(q.t) + dt
	var keep: Array = []
	for q in trail:
		if float(q.t) < 0.15:
			keep.append(q)
	trail = keep

	# Raise the ranged weapon while aiming, keep it up briefly after a shot,
	# then let it settle back onto the monk's back.
	var ranged_wanted := ranged_held and (act == "none" or act == "recover" or act == "whirl")
	if ranged_t < 0.22:
		ranged_wanted = true
	var raise_target := 1.0 if ranged_wanted else 0.0
	var raise_speed := 9.0 if raise_target > ranged_raise else 5.0
	ranged_raise = move_toward(ranged_raise, raise_target, dt * raise_speed)

	_prev_melee = melee_held
	_prev_ranged = ranged_held
	_prev_dash = Input.is_action_pressed("dash") and not blocked
	_prev_rite = Input.is_action_pressed("rite") and not blocked


func _place_head(a: float, r: float, zoff: float) -> void:
	pcx = cx
	pcy = cy
	cx = x + cos(a) * r
	cy = y + sin(a) * r
	cz = z + zoff
	cvx = (cx - pcx) * 20.0
	cvy = (cy - pcy) * 20.0
	cr = r
	aimA = a


## At rest the chain hangs from the monk's hand and settles with a spring.
func _hang_head(dt: float) -> void:
	var out: float = float(LOOKS[look][2]) * sqrt(0.5)
	var rx := x + out + 3.0
	var ry := y - out + 3.0
	var far := Vector2(cx - rx, cy - ry).length() > 60.0
	var k := 70.0 if far else 140.0
	cvx += ((rx - cx) * k - cvx * 6.0) * dt
	cvy += ((ry - cy) * k - cvy * 6.0) * dt
	cx += cvx * dt
	cy += cvy * dt
	cz = lerpf(cz, z + 9.0, 1.0 - exp(-dt * 12.0))
	pcx = cx
	pcy = cy


## Advances the visible weapon head along the same arc the blow sweeps.
## The censer's head and chain come from this state; for steel it lets the
## sprite lean into the cut and feeds the spark trail.
func _update_weapon_head(g, dt: float, mst: Dictionary, mkind: String) -> void:
	var swinging: bool = (mkind == "censer" or mkind == "hatchet") and (act == "sweep" or act == "whirl" or act == "hurl")
	if swinging:
		var reach: float = Content.REACH * float(mst.reach) * float(g.mods.reach)
		var aa := face
		var rr := reach * 0.6
		var zz := 16.0
		match act:
			"sweep":
				var k := clampf(act_t / maxf(0.01, _sweep_dur(mst)), 0.0, 1.0)
				aa = atk_angle - 2.0 + 4.0 * Iso.ease_out(k)
				rr = reach * (0.4 + 0.6 * sin(minf(1.0, k * 1.5) * PI * 0.5))
				zz = 14.0 if mkind == "hatchet" else 16.0
			"whirl":
				aa = atk_angle + act_t * 26.0
				rr = reach * minf(1.12, 0.95 + act_t * 0.3)
				zz = 18.0
			"hurl":
				aa = hurl_dir
				if act_t < 0.12:
					rr = lerpf(reach * 0.7, hurl_len, Iso.ease_out(clampf(act_t / 0.12, 0.0, 1.0)))
				else:
					rr = lerpf(hurl_len, 16.0, pow(clampf((act_t - 0.12) / 0.12, 0.0, 1.0), 1.6))
				zz = 16.0
		_place_head(aa, rr, zz)
	else:
		_hang_head(dt)

	var hs := hand_screen()
	var sx := Iso.iso_x(cx, cy)
	var sy := Iso.iso_y(cx, cy, cz)
	if swinging:
		ca = atan2(sy - hs.y, sx - hs.x)
		if act != "hurl" and not is_nan(la):
			var n := mini(10, int(ceil(absf(aimA - la) / 0.12)))
			for i in range(1, n):
				var a2 := lerpf(la, aimA, float(i) / float(n))
				var r2 := lerpf(lr, cr, float(i) / float(n))
				var wx := x + cos(a2) * r2
				var wy := y + sin(a2) * r2
				trail.append({"x": Iso.iso_x(wx, wy), "y": Iso.iso_y(wx, wy, cz), "t": dt * (1.0 - float(i) / float(n)), "key": wx + wy})
		la = NAN if act == "hurl" else aimA
		lr = cr
		trail.append({"x": sx, "y": sy, "t": 0.0, "key": cx + cy})
		# A few sparks and puffs fly from the head as it sweeps.
		if mkind == "censer":
			if randf() < dt * 40.0:
				g.add_fx({"kind": "puff", "x": cx, "y": cy, "z": cz, "dur": 0.3, "r": 3.0, "color": Color(0.62, 0.86, 0.4) if rot >= float(Content.ROT_PERIL) else Color(0.56, 0.5, 0.46)})
			if randf() < dt * 50.0:
				g.add_fx({"kind": "burst", "x": cx, "y": cy, "z": cz, "dur": 0.28, "r": 30.0, "n": 1, "color": Color(0.72, 0.9, 0.4) if rot >= float(Content.ROT_TAINT) else Color(1.0, 0.75, 0.36)})
		elif act == "sweep" and randf() < dt * 26.0:
			g.add_fx({"kind": "burst", "x": cx, "y": cy, "z": cz, "dur": 0.28, "r": 34.0, "n": 1, "color": Color(0.92, 0.86, 0.74) if mkind == "hatchet" else Color(0.78, 0.7, 0.55)})
	else:
		ca = PI * 0.5 - clampf((sx - hs.x) * 0.05, -0.7, 0.7)
		la = NAN
		if mkind == "censer" and randf() < dt * 3.5:
			g.add_fx({"kind": "puff", "x": cx, "y": cy, "z": cz + 8.0, "dur": 0.4, "r": 1.0, "color": Color(0.62, 0.86, 0.4) if rot >= float(Content.ROT_PERIL) else Color(0.56, 0.5, 0.46)})


func _start_sweep(g, mst: Dictionary) -> void:
	act = "sweep"
	act_t = 0.0
	hit_done = false
	charge = 0.0
	atk_angle = face
	hurl_t = -1.0
	la = NAN


func _sweep_dur(mst: Dictionary) -> float:
	var base := 0.26 if str(mst.kind) == "hatchet" else 0.36
	return base / maxf(0.2, float(mst.speed))


func weapon_angle() -> float:
	# Angle the held weapon points, in floor-angle terms (rendered via Iso.seen).
	match act:
		"sweep":
			var k := clampf(act_t / maxf(0.01, _sweep_dur(cur_mst)), 0.0, 1.0)
			return atk_angle + lerpf(-2.0, 2.0, Iso.ease_out(k))
		"whirl":
			return atk_angle + act_t * 26.0
		"hurl":
			return atk_angle
		"wind":
			return atk_angle + 1.9
	return face


var cur_mst: Dictionary = {}
