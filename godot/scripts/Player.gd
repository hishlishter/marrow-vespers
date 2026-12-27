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
	# Ghosts.
	var gi := ghosts.size() - 1
	while gi >= 0:
		ghosts[gi].t += dt
		if ghosts[gi].t > 0.26:
			ghosts.remove_at(gi)
		gi -= 1

	if dead:
		dead_t += dt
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

	# A click that closed a menu (or pressed a HUD button) must not swing the weapon.
	var blocked: bool = g.main != null and g.main.input_guard > 0.0
	var melee_held := Input.is_action_pressed("melee") and not blocked
	var melee_down := melee_held and not _prev_melee
	var ranged_held := Input.is_action_pressed("ranged") and not blocked
	var ranged_down := ranged_held and not _prev_ranged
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
			ghosts.append({"x": x, "y": y, "look": look, "flip": flip, "t": 0.0})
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
		_:
			act = "none"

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
		walk += dt * 9.0 * (sp / 162.0)
		moving = move_mag
	else:
		moving = 0.0
		walk += dt * 2.0

	bob = absf(sin(walk)) * 1.6 if moving > 0.1 else 0.0

	# Look direction and hand anchor.
	look = Iso.octant(face)
	var lk: Array = LOOKS[look]
	flip = lk[1]
	hand = Vector2(float(lk[2]), float(lk[3]))

	_prev_melee = melee_held
	_prev_ranged = ranged_held
	_prev_dash = Input.is_action_pressed("dash") and not blocked
	_prev_rite = Input.is_action_pressed("rite") and not blocked


func _start_sweep(g, mst: Dictionary) -> void:
	act = "sweep"
	act_t = 0.0
	hit_done = false
	charge = 0.0
	atk_angle = face
	hurl_t = -1.0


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
