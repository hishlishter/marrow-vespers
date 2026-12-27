class_name Hub
extends RefCounted
## The Armoury ("Придел"): a walkable isometric room with three altars
## (melee rack, ranged rack, vow lectern) and the north gate into the night.

const VIEW_W := 640.0
const VIEW_H := 360.0
const WALK_SPEED := 150.0

var main = null
var room: RoomData = null
var player: Player = Player.new()
var rng: Iso.Rng = Iso.Rng.new(7)
var time := 0.0
var cam := Vector2.ZERO
var near_spot := -1
var active_spot := -1
var sel_melee := ""
var sel_ranged := ""
var sel_vow := ""
var toasts: Array = []
var gate_cd := 0.0
var _prev_enter := false
## An altar re-arms for auto-opening only after the monk steps well away
## from it (> 94 px), the same rule as the web build.
var armed: Dictionary = {"melee": true, "ranged": true, "vow": true}
## Hour to start from once the monk walks through the north gate.
var from_hour := 0


func _init(main_ref = null) -> void:
	main = main_ref
	rng = Iso.Rng.new(int(Time.get_ticks_usec()) & 0x7FFFFFFF ^ 0x5A5A)
	build()


func build() -> void:
	sync_loadout()
	toasts.clear()
	armed = {"melee": true, "ranged": true, "vow": true}
	room = RoomData.build({"id": -1, "kind": "hub", "links": {}, "step": 0, "cleared": true}, 0, 0, rng)
	player = Player.new()
	player.x = room.w * 0.5
	player.y = room.h - 86.0
	player.face = -PI * 0.5
	player.z = 0.0
	player.max_hp = 5
	player.hp = 5.0
	player.look = Iso.octant(player.face)
	var lk: Array = Player.LOOKS[player.look]
	player.flip = lk[1]
	player.hand = Vector2(float(lk[2]), float(lk[3]))
	player.reset_room(1)
	near_spot = -1
	active_spot = -1
	gate_cd = 0.0
	snap_cam()


func sync_loadout() -> void:
	sel_melee = Save.loadout_melee if Save.loadout_melee in Content.MELEE else ""
	sel_ranged = Save.loadout_ranged if Save.loadout_ranged in Content.RANGED else ""
	sel_vow = Save.loadout_vow if Content.vow_by_id(Save.loadout_vow) != null else ""


func pick_weapon(slot: String, id: String) -> void:
	if slot == "melee" and id in Content.MELEE:
		sel_melee = id
	elif slot == "ranged" and id in Content.RANGED:
		sel_ranged = id
	else:
		return
	Save.set_loadout(sel_melee, sel_ranged, sel_vow)
	close_panel()
	Sfx.play("relic", 1.0, 0.9)


func pick_vow(id: String) -> void:
	sel_vow = id if Content.vow_by_id(id) != null else ""
	Save.set_loadout(sel_melee, sel_ranged, sel_vow)
	close_panel()
	Sfx.play("relic" if sel_vow != "" else "pick", 1.0, 0.9)


func disarm_altar(kind: String) -> void:
	if kind == "melee" or kind == "ranged" or kind == "vow":
		armed[kind] = false


func ready() -> bool:
	return sel_melee != "" and sel_ranged != ""


func close_panel() -> void:
	if active_spot >= 0:
		active_spot = -1
		Sfx.play("ui", 0.9, 0.6)
	near_spot = -1
	for i in room.hub.spots.size():
		var sp: Dictionary = room.hub.spots[i]
		if Vector2(player.x, player.y).distance_to(Vector2(float(sp.x), float(sp.y))) < 60.0:
			near_spot = i
			break


func toast(title_key: String, sub_key: String = "", tone: String = "bone") -> void:
	toasts.append({"t": 0.0, "dur": 3.4, "title": title_key, "sub": sub_key, "raw": false, "tone": tone})
	while toasts.size() > 2:
		toasts.remove_at(0)


func update(dt: float) -> void:
	time += dt
	gate_cd = maxf(0.0, gate_cd - dt)
	var ti := toasts.size() - 1
	while ti >= 0:
		toasts[ti].t += dt
		if toasts[ti].t >= float(toasts[ti].dur):
			toasts.remove_at(ti)
		ti -= 1

	if active_spot < 0:
		var mvx := Input.get_axis("mv_left", "mv_right")
		var mvy := Input.get_axis("mv_up", "mv_down")
		var fl := Iso.to_floor(mvx, mvy)
		var mlen := clampf(fl.length(), 0.0, 1.0)
		if mlen > 0.08:
			var dir := fl.normalized()
			var d := dir * WALK_SPEED * mlen * dt
			var p := room.move_circle(Vector2(player.x, player.y), d.x, d.y, Player.R)
			player.x = p.x
			player.y = p.y
			player.face = lerp_angle(player.face, atan2(dir.y, dir.x), 0.3)
			player.walk += dt * 7.5
			player.moving = mlen
			player.bob = absf(sin(player.walk)) * 1.5
		else:
			player.walk += dt * 2.0
			player.moving = 0.0
			player.bob = 0.0
		player.look = Iso.octant(player.face)
		var lk: Array = Player.LOOKS[player.look]
		player.flip = lk[1]
		player.hand = Vector2(float(lk[2]), float(lk[3]))
		# Let the censer hang and sway while walking around the armoury.
		player._hang_head(dt)
		var hs := player.hand_screen()
		player.ca = atan2(Iso.iso_y(player.cx, player.cy, player.cz) - hs.y, Iso.iso_x(player.cx, player.cy) - hs.x)

		# Walking up to an altar opens its panel. It stays closed after Back
		# until the monk has stepped well away from it.
		var hit := -1
		var near := -1
		for i in room.hub.spots.size():
			var sp: Dictionary = room.hub.spots[i]
			var d := Vector2(player.x, player.y).distance_to(Vector2(float(sp.x), float(sp.y)))
			var kind := str(sp.k)
			if d > 94.0:
				armed[kind] = true
			if d < 60.0 and near < 0:
				near = i
			if d < 58.0 and hit < 0 and bool(armed.get(kind, true)):
				hit = i
		near_spot = near
		if hit >= 0:
			armed[str(room.hub.spots[hit].k)] = false
			active_spot = hit
			Sfx.play("ui", 1.0, 0.7)
		# The north gate.
		var ex: float = float(room.hub.exit.x)
		var ey: float = float(room.hub.exit.y)
		if Vector2(player.x, player.y).distance_to(Vector2(ex, ey)) < 58.0:
			if ready():
				if gate_cd <= 0.0:
					gate_cd = 2.5
					main.hub_enter_night()
			elif gate_cd <= 0.0:
				gate_cd = 2.8
				toast("gateLocked", "", "rubric")
				Sfx.play("ui", 0.6, 0.8)
	update_cam(dt)


func _fit(v: float, a: float, z: float, view: float) -> float:
	if z - a <= view:
		return (a + z - view) * 0.5
	return clampf(v - view * 0.5, a, z - view)


func cam_local_target() -> Vector2:
	var px := Iso.iso_x(player.x, player.y)
	var py := Iso.iso_y(player.x, player.y) - 24.0
	var cx := Iso.iso_x(room.w * 0.5, room.h * 0.5)
	var cy := Iso.iso_y(room.w * 0.5, room.h * 0.5) - 30.0
	var tx := lerpf(px, cx, 0.5)
	var ty := lerpf(py, cy, 0.42)
	var xmin := -room.h * Iso.C - 26.0
	var xmax := room.w * Iso.C + 26.0
	var ymin := -(room.wall + 26.0)
	var ymax := (room.w + room.h) * Iso.C * 0.5 + 52.0
	return Vector2(_fit(tx, xmin, xmax, VIEW_W), _fit(ty, ymin, ymax, VIEW_H))


func snap_cam() -> void:
	cam = cam_local_target()


func update_cam(dt: float) -> void:
	var t := cam_local_target()
	cam = cam.lerp(t, 1.0 - exp(-dt * 5.0))
