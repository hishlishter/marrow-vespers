extends Node
## Marrow Vespers — Godot port.
## Owns the game loop, the window between the simulated world and the
## immediate-mode interface, and all mode changes (title, armoury, hour card,
## play, pause, relic niche, chapel, death and victory).

const VIEW_W := 640.0
const VIEW_H := 360.0
const MODAL_DELAY := 0.45

var hub: Hub
var game: Game
var world: WorldView

var mode := "title"
var in_hub := false
var title_panel := ""
var title_from := 0
var hub_from := 0
var altar_kind := ""
## A pedestal identifies one weapon; an empty value means the loadout bar's
## full melee/ranged rack (or the vow panel).
var altar_weapon := ""
var how_open := false
var focus_id := "title_begin"
var input_guard := 0.0

# Immediate-mode interface bookkeeping.
var _ui_layer: CanvasLayer
var _ui_canvas: Control
var _fog_layer: CanvasLayer
var _fog_rect: ColorRect
var _fog_mat: ShaderMaterial
var _fog_mix := 0.0
var _grade_layer: CanvasLayer
var _grade_rect: ColorRect
var _grade_mat: ShaderMaterial
var _veil_segs: Dictionary = {}
var _veil_key := ""
var _hits: Array = []
var _mouse := Vector2(-1, -1)
var _vp := Vector2(VIEW_W, VIEW_H)
var _world_origin := Vector2.ZERO
var _now := 0.0
var _mode_ms := 0

# Aiming: like the web build, the mouse steers only while a shot or blow is held.
var _mouse_aim := Vector2(NAN, NAN)
var _last_aim_ms := -100000

# Title animation particles (read by TitleUI).
var _title_t := 0.0
var _smoke: Array = []
var _embers: Array = []

# Boss title card.
var _card: Dictionary = {}
var _card_until := 0.0
var _prev_cine := ""

# First-room hints.
var _tut: Dictionary = {}

# Optional screenshot/test hook (used by tools/smoke_ui.gd, never during play).
var _demo_plan: Array = []
var _demo_i := 0
var _demo_t := 0.0
var _demo_dir := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_interface()
	world = WorldView.new()
	world.name = "World"
	add_child(world)
	world.setup(self)
	world.visible = false
	hub = Hub.new(self)
	game = Game.new(self)
	_init_title_particles()
	_parse_demo_args()
	_set_mode("title")
	_sync_view()


# ----------------------------------------------------------------- interface

func _make_interface() -> void:
	_fog_layer = CanvasLayer.new()
	_fog_layer.layer = 5
	add_child(_fog_layer)
	_fog_rect = ColorRect.new()
	_fog_rect.name = "Fog"
	_fog_rect.color = Color.WHITE
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_layer.add_child(_fog_rect)
	_fog_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = load("res://shaders/fog.gdshader")
	_fog_rect.material = _fog_mat
	_fog_layer.visible = false

	_grade_layer = CanvasLayer.new()
	_grade_layer.layer = 6
	add_child(_grade_layer)
	_grade_rect = ColorRect.new()
	_grade_rect.name = "Grade"
	_grade_rect.color = Color.WHITE
	_grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_layer.add_child(_grade_rect)
	_grade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grade_mat = ShaderMaterial.new()
	_grade_mat.shader = load("res://shaders/grade.gdshader")
	_grade_rect.material = _grade_mat
	_grade_layer.visible = false

	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10
	add_child(_ui_layer)
	_ui_canvas = Control.new()
	_ui_canvas.name = "Interface"
	_ui_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_ui_canvas)
	_ui_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_canvas.draw.connect(_draw_ui)

func _sync_view() -> void:
	var vp_size := _ui_canvas.size
	if vp_size.x < 8.0 or vp_size.y < 8.0:
		vp_size = get_viewport().get_visible_rect().size
	if vp_size.x < 8.0:
		vp_size = Vector2(VIEW_W, VIEW_H)
	if not vp_size.is_equal_approx(_vp):
		_vp = vp_size
		_world_origin = (_vp - Vector2(VIEW_W, VIEW_H)) * 0.5
		_fog_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_ui_canvas.queue_redraw()


func _init_title_particles() -> void:
	_smoke.clear()
	for i in 7:
		_smoke.append({"t": float(i) * 0.42, "d": randf_range(-1.0, 1.0)})
	_embers.clear()
	for i in 18:
		_embers.append({"on": false, "x": 0.0, "y": 0.0, "t": randf_range(0.0, 3.0), "life": 3.0, "d": 0.0})


func _update_title_particles(dt: float) -> void:
	_title_t += dt
	for q in _smoke:
		q.t = float(q.t) + dt * 0.42
		if float(q.t) > 3.0:
			q.t = 0.0
			q.d = randf_range(-1.0, 1.0)
	var sc := TitleUI.scene_for(_vp.x / maxf(1.0, _vp.y))
	var flames: Array = sc.flames
	for e in _embers:
		e.t = float(e.t) + dt
		if not bool(e.get("on", false)) or float(e.t) > float(e.life):
			var f: Vector2 = flames[randi() % maxi(1, flames.size())]
			e.x = f.x
			e.y = f.y
			e.t = 0.0
			e.life = randf_range(1.4, 3.4)
			e.d = randf_range(-4.0, 4.0)
			e["on"] = true


# ----------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_now = float(Time.get_ticks_msec()) / 1000.0
	input_guard = maxf(0.0, input_guard - dt)
	_mouse = get_viewport().get_mouse_position()
	_sync_view()
	if mode == "title":
		_update_title_particles(dt)
	elif mode == "play":
		if in_hub:
			# The armoury is a safe room, so its fade/wash timers tick here.
			game.fade = maxf(0.0, game.fade - dt * 4.5)
			game.wash_a = maxf(0.0, game.wash_a - dt * 1.5)
			hub.update(dt)
			if hub.active_spot >= 0 and hub.active_spot < hub.room.hub.spots.size():
				var spot: Dictionary = hub.room.hub.spots[hub.active_spot]
				_open_altar(str(spot.k), str(spot.get("id", "")))
		else:
			_update_tutorial()
			game.update(dt)
			_detect_game_events()

	if not _card.is_empty() and _now > _card_until:
		_card = {}
	_update_fog(dt)
	_update_grade()
	_update_world_position()
	world.visible = mode != "title"
	world.refresh()
	_ui_canvas.queue_redraw()

	if not _demo_plan.is_empty():
		_demo_step(dt)


func _update_world_position() -> void:
	if not world.visible:
		return
	if in_hub:
		world.position = _world_origin - hub.cam
	elif game.room != null:
		world.position = _world_origin - game.cam + game.shake_offset()
	else:
		world.position = _world_origin


func _update_fog(dt: float) -> void:
	var target := 0.0
	var cave := not in_hub and game != null and game.room != null and game.room.is_cave
	if Save.fog and mode != "title":
		if mode == "hour" or mode == "dead" or mode == "won":
			target = 0.35
		else:
			# Cave tunnels have less ambient light and a denser drifting mist.
			target = 1.0 if cave else 0.72
	_fog_mix = move_toward(_fog_mix, target, dt * 1.6)
	_fog_layer.visible = _fog_mix > 0.004
	if _fog_layer.visible:
		var th: Dictionary = Content.theme_for(game.hour, in_hub)
		_fog_mat.set_shader_parameter("u_time", _now)
		_fog_mat.set_shader_parameter("u_mist", _fog_mix)
		_fog_mat.set_shader_parameter("u_cave", 1.0 if cave else 0.0)
		_fog_mat.set_shader_parameter("u_fog", th.fog)
		_fog_mat.set_shader_parameter("u_aspect", _vp.x / maxf(1.0, _vp.y))


func _update_grade() -> void:
	_grade_layer.visible = mode != "title"
	if not _grade_layer.visible:
		return
	var in_run := (not in_hub) and game != null and game.room != null
	var low := 0.0
	if in_run and not game.player.dead and int(floor(game.player.hp + 0.001)) == 1:
		low = maxf(0.0, sin(_now * 6.0)) * 0.55
	var wash := Color(0.0, 0.0, 0.0, 0.0)
	if in_run and game.wash_a > 0.0:
		wash = Color(game.wash_col.r, game.wash_col.g, game.wash_col.b, game.wash_a)
	_grade_mat.set_shader_parameter("u_size", _vp)
	_grade_mat.set_shader_parameter("u_wash", wash)
	_grade_mat.set_shader_parameter("u_fade", clampf(game.fade, 0.0, 1.0))
	_grade_mat.set_shader_parameter("u_pulse", low)
	_grade_mat.set_shader_parameter("u_sat", 1.14)
	_grade_mat.set_shader_parameter("u_dawn", game.dawn if in_run else 0.0)
	_grade_mat.set_shader_parameter("u_time", _now)


func _update_tutorial() -> void:
	if _tut.is_empty():
		return
	if int(game.node_id) != 0:
		_tut = {}
		return
	var mv := Vector2(Input.get_axis("mv_left", "mv_right"), Input.get_axis("mv_up", "mv_down"))
	if mv.length() > 0.15:
		_tut["move"] = true
	if Input.is_action_pressed("melee") and input_guard <= 0.0:
		_tut["melee"] = true
	if Input.is_action_pressed("ranged") and input_guard <= 0.0:
		_tut["ranged"] = true
	if Input.is_action_pressed("dash") and input_guard <= 0.0:
		_tut["dash"] = true


func _detect_game_events() -> void:
	if mode != "play":
		return
	if game.pending_dead:
		game.pending_dead = false
		_on_end(false)
		return
	if game.pending_won:
		_on_end(true)
		return
	if not game.pending_relic.is_empty():
		_set_mode("relic")
		return
	if game.pending_chapel:
		game.pending_chapel = false
		_set_mode("chapel")
		return
	if game.awaiting_hour:
		_set_mode("hour")
		return
	# Boss title cards: on the intro and again when the second phase begins.
	var c := game.cine
	if c == "intro" and _prev_cine != "intro":
		_show_card("bishopName", "bishopCardSub", 3.05)
	elif c == "turn" and _prev_cine != "turn":
		_show_card("bishopBare", "bishopBareSub", 2.95)
	_prev_cine = c


func _show_card(title_key: String, sub_key: String, duration: float) -> void:
	_card = {"title": title_key, "sub": sub_key, "portrait": true}
	_card_until = _now + duration


func _on_end(won: bool) -> void:
	_card = {}
	_prev_cine = ""
	_tut = {}
	_set_mode("won" if won else "dead")


# ----------------------------------------------------------------- mode flow

func _elapsed() -> float:
	return float(Time.get_ticks_msec() - _mode_ms) / 1000.0


func _set_mode(m: String) -> void:
	if mode != m:
		mode = m
		_mode_ms = Time.get_ticks_msec()
		input_guard = maxf(input_guard, 0.22)
		focus_id = _default_focus(m)
	if m == "title":
		world.scene_kind = "title"
	elif in_hub:
		world.scene_kind = "hub"
	else:
		world.scene_kind = "run"
	_ui_canvas.queue_redraw()


func _default_focus(m: String) -> String:
	match m:
		"title":
			return "title_begin" if title_panel == "" else "panel_back"
		"hour":
			return "hour_go"
		"relic":
			return "relic_0"
		"chapel":
			if game.player.rot >= 1.0:
				return "chapel_confess"
			if game.player.hp < float(game.player.max_hp) - 0.01:
				return "chapel_kindle"
			if not game.relics.is_empty():
				return "chapel_give"
			return "chapel_skip"
		"pause":
			return "pause_resume"
		"dead", "won":
			return "end_again"
		"altar":
			if altar_weapon != "":
				return "altar_%s_%s" % [altar_kind, altar_weapon]
			if altar_kind == "melee":
				var mid := hub.sel_melee if hub.sel_melee in Content.MELEE else str(Content.MELEE[0])
				return "altar_melee_" + mid
			if altar_kind == "ranged":
				var rid := hub.sel_ranged if hub.sel_ranged in Content.RANGED else str(Content.RANGED[0])
				return "altar_ranged_" + rid
			return ("altar_vow_" + hub.sel_vow) if hub.sel_vow != "" else "altar_vow_none"
	return ""


func _to_hub(from: int) -> void:
	title_panel = ""
	how_open = false
	_card = {}
	_prev_cine = ""
	_tut = {}
	altar_kind = ""
	altar_weapon = ""
	game.fade = 1.0
	game.wash_a = 0.0
	hub_from = clampi(from, 0, Content.HOURS.size() - 1)
	hub.from_hour = hub_from
	hub.build()
	in_hub = true
	_set_mode("play")
	focus_id = ""
	input_guard = 0.3
	Sfx.play("ui", 0.9, 0.6)


func _to_title() -> void:
	title_panel = ""
	how_open = false
	_card = {}
	_prev_cine = ""
	_tut = {}
	altar_kind = ""
	altar_weapon = ""
	hub_from = 0
	title_from = 0
	in_hub = false
	_set_mode("title")
	focus_id = "title_begin"
	Sfx.play("ui", 0.9, 0.6)


func _open_altar(kind: String, weapon_id: String = "") -> void:
	if mode != "play" or not in_hub:
		return
	# A pedestal opens just its own weapon. The loadout bar still passes an
	# empty id and therefore shows the complete rack for that slot.
	if kind not in ["melee", "ranged", "vow"]:
		return
	if kind == "vow":
		weapon_id = ""
	elif weapon_id != "":
		if not Content.WEAPONS.has(weapon_id) or str(Content.WEAPONS[weapon_id].slot) != kind:
			return
	altar_kind = kind
	altar_weapon = weapon_id
	hub.active_spot = -1
	_set_mode("altar")
	Sfx.play("ui", 1.0, 0.7)


func _close_altar() -> void:
	if mode != "altar":
		return
	hub.close_panel()
	altar_weapon = ""
	_set_mode("play")
	focus_id = ""


## Called by Hub.update when the monk walks up to the north gate.
func hub_enter_night() -> void:
	_try_enter_night()


func _try_enter_night() -> void:
	if mode != "play" or not in_hub:
		return
	if not hub.ready():
		hub.toast("gateLocked", "", "rubric")
		Sfx.play("tick", 0.7, 0.8)
		return
	hub.gate_cd = maxf(hub.gate_cd, 1.0)
	Save.set_loadout(hub.sel_melee, hub.sel_ranged, hub.sel_vow)
	game.new_run(hub_from, hub.sel_melee, hub.sel_ranged, hub.sel_vow)
	in_hub = false
	altar_kind = ""
	altar_weapon = ""
	_card = {}
	_prev_cine = ""
	_tut = {}
	Sfx.play("gate", 1.0, 0.85)
	_set_mode("hour")


func _start_hour() -> void:
	if mode != "hour":
		return
	game.start_hour()
	_tut = {}
	if game.hour == 0 and game.loop == 0:
		_tut = {"move": false, "melee": false, "ranged": false, "dash": false}
	_set_mode("play")
	focus_id = ""
	input_guard = maxf(input_guard, 0.12)


func _toggle_pause() -> void:
	if mode == "play" and not game.player.dead:
		how_open = false
		_set_mode("pause")
	elif mode == "pause":
		how_open = false
		_set_mode("play")
		input_guard = maxf(input_guard, 0.2)


func _toggle_mute() -> void:
	Save.toggle_mute()
	Sfx.play("ui", 1.0, 0.6)


func _toggle_shake() -> void:
	Save.toggle_shake()
	Sfx.play("ui", 1.0, 0.6)


func _toggle_fog() -> void:
	Save.toggle_fog()
	Sfx.play("ui", 1.0, 0.6)


func _toggle_lang() -> void:
	Save.toggle_lang()
	Sfx.play("ui", 1.0, 0.6)


func _open_title_panel(panel: String) -> void:
	title_panel = panel
	focus_id = "panel_back"
	Sfx.play("ui", 0.9, 0.6)


func _close_title_panel() -> void:
	if title_panel == "":
		return
	title_panel = ""
	focus_id = "title_begin"
	Sfx.play("ui", 0.9, 0.6)


# ---------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		if mode == "play" and not in_hub and (Input.is_action_pressed("melee") or Input.is_action_pressed("ranged")):
			_mark_mouse_aim(event.position)
		return
	if event is InputEventMouseButton:
		_mouse = event.position
		if not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			var id := _find_hit(_mouse)
			if id != "":
				get_viewport().set_input_as_handled()
				_activate(id)
				return
			if mode == "hour":
				get_viewport().set_input_as_handled()
				if _elapsed() >= 0.12:
					_start_hour()
				return
			if mode == "play" and not in_hub:
				_mark_mouse_aim(_mouse)
		elif event.button_index == MOUSE_BUTTON_RIGHT and mode == "play" and not in_hub:
			_mark_mouse_aim(_mouse)
		return
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return
		_handle_key(event)


func _handle_key(event: InputEventKey) -> void:
	var key: int = event.keycode
	var phys: int = event.physical_keycode
	# Sound works on every screen.
	if key == KEY_M or phys == KEY_M:
		_toggle_mute()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE or key == KEY_P:
		get_viewport().set_input_as_handled()
		if mode == "altar":
			_close_altar()
		elif mode == "pause":
			if how_open:
				how_open = false
				focus_id = "pause_how"
			else:
				_toggle_pause()
		elif mode == "play":
			_toggle_pause()
		elif mode == "title" and title_panel != "":
			_close_title_panel()
		return
	# Purely decorative modifiers never dismiss a card.
	if key == KEY_SHIFT or key == KEY_CTRL or key == KEY_ALT or key == KEY_META or key == KEY_CAPSLOCK or key == KEY_NUMLOCK or key == KEY_SCROLLLOCK:
		return
	if mode == "hour":
		get_viewport().set_input_as_handled()
		if _elapsed() >= 0.5:
			_start_hour()
		return
	if mode == "relic" and (key == KEY_1 or key == KEY_2 or key == KEY_3 or key == KEY_KP_1 or key == KEY_KP_2 or key == KEY_KP_3):
		get_viewport().set_input_as_handled()
		if _elapsed() >= MODAL_DELAY:
			var idx := 0 if key == KEY_1 or key == KEY_KP_1 else (1 if key == KEY_2 or key == KEY_KP_2 else 2)
			_activate("relic_%d" % idx)
		return
	if (key == KEY_ENTER or key == KEY_KP_ENTER) and mode == "play" and in_hub:
		get_viewport().set_input_as_handled()
		_try_enter_night()
		return
	if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		if mode != "play":
			get_viewport().set_input_as_handled()
			_activate_focused()
		return
	var step := 0
	if key == KEY_DOWN or key == KEY_RIGHT or phys == KEY_S or phys == KEY_D:
		step = 1
	elif key == KEY_UP or key == KEY_LEFT or phys == KEY_W or phys == KEY_A:
		step = -1
	if step != 0 and mode != "play":
		get_viewport().set_input_as_handled()
		_cycle_focus(step)


func _mark_mouse_aim(pos: Vector2) -> void:
	_mouse_aim = pos - _world_origin
	_last_aim_ms = Time.get_ticks_msec()


## Game.aim_angle() asks for the pointer in world-view pixels; NAN means "use facing".
func mouse_pos_view() -> Vector2:
	if is_nan(_mouse_aim.x) or is_nan(_mouse_aim.y):
		return Vector2(NAN, NAN)
	if Time.get_ticks_msec() > _last_aim_ms + 700:
		return Vector2(NAN, NAN)
	return _mouse_aim


func _find_hit(pos: Vector2) -> String:
	for i in range(_hits.size() - 1, -1, -1):
		var h: Dictionary = _hits[i]
		var r: Rect2 = h.r
		if r.has_point(pos):
			return str(h.id)
	return ""


func _cycle_focus(step: int) -> void:
	if _hits.is_empty():
		return
	var idx := -1
	for i in _hits.size():
		if str(_hits[i].id) == focus_id:
			idx = i
			break
	if idx < 0:
		idx = 0 if step > 0 else _hits.size() - 1
	else:
		idx = (idx + step + _hits.size()) % _hits.size()
	focus_id = str(_hits[idx].id)
	Sfx.play("ui", 1.0, 0.5)


func _activate_focused() -> bool:
	if _hits.is_empty():
		return false
	var id := focus_id
	var found := false
	for h in _hits:
		if str(h.id) == id:
			found = true
			break
	if not found:
		id = str(_hits[0].id)
		focus_id = id
	_activate(id)
	return true


func _activate(id: String) -> void:
	# Overlays open mid-fight; swallow the click that opened them.
	if id.begins_with("relic_"):
		if _elapsed() < MODAL_DELAY:
			return
		focus_id = id
		if id == "relic_skip":
			game.choose_relic("")
		else:
			var idx := int(id.substr(6))
			if idx >= 0 and idx < game.pending_relic.size():
				game.choose_relic(str(game.pending_relic[idx]))
			else:
				return
		_set_mode("play")
		focus_id = ""
		input_guard = maxf(input_guard, 0.25)
		return
	if id.begins_with("chapel_"):
		if _elapsed() < MODAL_DELAY:
			return
		focus_id = id
		if id != "chapel_skip":
			game.chapel_action(id.substr(7))
		_set_mode("play")
		focus_id = ""
		input_guard = maxf(input_guard, 0.25)
		_prev_cine = game.cine
		return
	if id.begins_with("altar_"):
		if id == "altar_back":
			_close_altar()
		elif id.begins_with("altar_melee_"):
			hub.pick_weapon("melee", id.substr(12))
			altar_weapon = ""
			_set_mode("play")
			focus_id = ""
		elif id.begins_with("altar_ranged_"):
			hub.pick_weapon("ranged", id.substr(13))
			altar_weapon = ""
			_set_mode("play")
			focus_id = ""
		elif id.begins_with("altar_vow_"):
			var v := id.substr(10)
			hub.pick_vow("" if v == "none" else v)
			altar_weapon = ""
			_set_mode("play")
			focus_id = ""
		input_guard = maxf(input_guard, 0.25)
		return
	if id.begins_with("title_hour_"):
		title_from = clampi(int(id.substr(11)), 0, mini(Save.unlocked, Content.HOURS.size() - 1))
		focus_id = id
		Sfx.play("ui", 1.0, 0.6)
		return
	if id.begins_with("pause_"):
		focus_id = id
		match id:
			"pause_resume":
				_toggle_pause()
			"pause_how":
				how_open = true
				focus_id = "panel_back"
				Sfx.play("ui", 0.9, 0.6)
			"pause_mute":
				_toggle_mute()
			"pause_shake":
				_toggle_shake()
			"pause_fog":
				_toggle_fog()
			"pause_lang":
				_toggle_lang()
			"pause_abandon":
				_to_title()
		return
	match id:
		"title_begin":
			_to_hub(title_from)
		"title_how":
			_open_title_panel("how")
		"title_scores":
			_open_title_panel("scores")
		"title_mute":
			focus_id = id
			_toggle_mute()
		"title_lang":
			focus_id = id
			_toggle_lang()
		"panel_back":
			if mode == "title":
				_close_title_panel()
			elif mode == "pause":
				how_open = false
				focus_id = "pause_how"
				Sfx.play("ui", 0.9, 0.6)
		"hub_pause", "hud_pause":
			_toggle_pause()
		"hub_slot_melee":
			_open_altar("melee")
		"hub_slot_ranged":
			_open_altar("ranged")
		"hub_slot_vow":
			_open_altar("vow")
		"hub_enter":
			_try_enter_night()
		"hour_go":
			_start_hour()
		"end_again":
			if _elapsed() < 0.5:
				return
			if mode == "won":
				game.descend()
				in_hub = false
				_card = {}
				_prev_cine = ""
				_tut = {}
				_set_mode("hour")
			else:
				_to_hub(0)
		"end_title":
			if _elapsed() < 0.5:
				return
			_to_title()


# ----------------------------------------------------------------- per-frame UI

func _ui() -> UIKit:
	var u := UIKit.new(_ui_canvas, _vp, _now, _mouse)
	u.t = _now
	return u


func _draw_ui() -> void:
	if _ui_canvas == null or _vp.x < 2.0:
		return
	if mode == "title":
		var ut := _ui()
		TitleUI.draw_title(ut, self)
		_hits = ut.hits.duplicate()
		return

	# Corruption grows in from the edges of the screen at 25 and above.
	if not in_hub and game.room != null and mode != "hour" and game.player.rot >= 25.0:
		var vkey := "%s|%d" % [str(_vp), int(roundf(game.player.rot))]
		if vkey != _veil_key:
			_veil_key = vkey
			_veil_segs = CorruptionVeil.build(_vp, game.player.rot)
		CorruptionVeil.draw(_ui_canvas, _veil_segs)

	if mode == "play":
		var up := _ui()
		if in_hub:
			HubUI.draw_bar(up, hub, focus_id)
		elif _card.is_empty():
			HudUI.draw(up, game, focus_id, game.bar_foe(), _tut)
		else:
			PanelUI.draw_boss_card(up, _card)
		_hits = up.hits.duplicate()
		return

	# Modal states: paint the room/bar beneath with hits discarded, then draw
	# the foreground panel. This keeps every click behind a scrim inert.
	var bg := _ui()
	if in_hub:
		if mode == "pause":
			HubUI.draw_bar(bg, hub, "")
	elif mode == "relic" or mode == "chapel" or mode == "pause" or mode == "dead" or mode == "won":
		if _card.is_empty() and (mode == "relic" or mode == "chapel"):
			HudUI.draw(bg, game, "", game.bar_foe(), {}, false)
		elif not _card.is_empty() and mode != "dead" and mode != "won":
			PanelUI.draw_boss_card(bg, _card)

	var u := _ui()
	match mode:
		"relic":
			PanelUI.draw_relic(u, game, focus_id)
		"chapel":
			PanelUI.draw_chapel(u, game, focus_id)
		"hour":
			PanelUI.draw_hour(u, game, focus_id)
		"altar":
			HubUI.draw_altar(u, hub, altar_kind, focus_id, altar_weapon)
		"pause":
			if how_open:
				PanelUI.draw_how(u, "panel_back", focus_id)
			else:
				PanelUI.draw_pause(u, focus_id)
		"dead", "won":
			PanelUI.draw_end(u, game, mode == "won", focus_id)
	_hits = u.hits.duplicate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		# The armoury is a safe room; leaving the window there must not pause it.
		if mode == "play" and not in_hub and game != null and not game.player.dead:
			_toggle_pause()


# ------------------------------------------------------------- demo/test hook

## Optional scripted screenshot run. Pass `-- --demo=<plan> --demo-dir=<dir>`.
## Plans are comma-separated actions such as `title:<frames>`, `key:<name>`,
## `click:<id>`, `hub_pick:<seconds>`, `run:<frames>`. It is inert in normal play.
func _parse_demo_args() -> void:
	_demo_dir = ""
	var plan_text := ""
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--demo-dir="):
			_demo_dir = str(a).substr(11)
		elif str(a).begins_with("--demo="):
			plan_text = str(a).substr(7)
	if _demo_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_demo_dir)
	for part in plan_text.split(",", false):
		_demo_plan.append(str(part))


func _demo_step(dt: float) -> void:
	if _demo_i >= _demo_plan.size():
		if _demo_dir != "":
			get_tree().quit()
		_demo_plan.clear()
		return
	var cmd := str(_demo_plan[_demo_i])
	var parts := cmd.split(":", true, 1)
	var op := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	_demo_t += dt
	match op:
		"shot":
			_save_shot(arg)
			_demo_advance()
		"wait":
			if _demo_t >= float(arg):
				_demo_advance()
		"key":
			if _demo_t >= 0.15:
				var kc := OS.find_keycode_from_string(arg)
				var ev := InputEventKey.new()
				ev.keycode = kc
				ev.physical_keycode = kc
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := InputEventKey.new()
				up.keycode = kc
				up.physical_keycode = kc
				up.pressed = false
				Input.parse_input_event(up)
				_demo_advance()
		"clickat":
			if _demo_t >= 0.15:
				var xy := arg.split(":")
				# The test plan gives logical 640x360 coordinates; parsed input
				# events are expressed in window pixels.
				var at := Vector2(float(xy[0]), float(xy[1])) * (Vector2(get_window().size) / _vp)
				var mm := InputEventMouseMotion.new()
				mm.position = at
				mm.global_position = at
				Input.parse_input_event(mm)
				var mb := InputEventMouseButton.new()
				mb.position = at
				mb.global_position = at
				mb.button_index = MOUSE_BUTTON_LEFT
				mb.pressed = true
				Input.parse_input_event(mb)
				var mu := InputEventMouseButton.new()
				mu.position = at
				mu.global_position = at
				mu.button_index = MOUSE_BUTTON_LEFT
				mu.pressed = false
				Input.parse_input_event(mu)
				_demo_advance()
		"focus":
			if _demo_t >= 0.05:
				focus_id = arg
				_demo_advance()
		"enter":
			if _demo_t >= 0.05:
				_activate_focused()
				_demo_advance()
		"activate":
			if _demo_t >= 0.05:
				_activate(arg)
				_demo_advance()
		"newrun":
			if _demo_t >= 0.05:
				in_hub = false
				title_panel = ""
				_card = {}
				_prev_cine = ""
				_tut = {}
				game.new_run(int(arg), "flail", "xbow", "")
				_set_mode("hour")
				_demo_advance()
		"relic":
			if _demo_t >= 0.05:
				game.pending_relic = game.roll_relics(3)
				_set_mode("relic")
				_demo_advance()
		"chapel":
			if _demo_t >= 0.05:
				if arg == "spent":
					game.player.rot = 2.0
					game.player.hp = float(game.player.max_hp)
					game.relics.clear()
				else:
					game.player.rot = 46.0
					game.player.hp = 3.0
					game.relics.assign(["rib", "marrow", "femur"])
					game.rebuild_mods()
					game.player.hp = 3.0
				_set_mode("chapel")
				_demo_advance()
		"end":
			if _demo_t >= 0.05:
				game.score = 12840
				game.kills = 73
				game.tolls = 19
				game.run_t = 754.0
				game.relics.assign(["rib", "marrow", "femur", "tooth"])
				game.rebuild_mods()
				game.last_best = true
				game.last_won = arg == "won"
				_set_mode("won" if arg == "won" else "dead")
				_demo_advance()
		"scores":
			if _demo_t >= 0.05:
				Save.scores = [
					{"score": 12840, "hour": "Хвала", "kills": 73, "won": true, "at": 1},
					{"score": 7320, "hour": "Утреня", "kills": 44, "won": false, "at": 2},
					{"score": 3980, "hour": "Полунощница", "kills": 21, "won": false, "at": 3},
				]
				_demo_advance()
		"en":
			if _demo_t >= 0.05:
				Loc.set_lang("en", false)
				_demo_advance()
		"ru":
			if _demo_t >= 0.05:
				Loc.set_lang("ru", false)
				_demo_advance()
		"drive":
			if _demo_t >= float(arg):
				Input.action_release("mv_up")
				Input.action_release("mv_down")
				Input.action_release("melee")
				Input.action_release("ranged")
				Input.action_release("dash")
				_demo_advance()
				return
			Input.action_press("mv_up")
			var phase := int(_demo_t * 12.0) % 6
			if phase < 2:
				Input.action_press("melee")
			else:
				Input.action_release("melee")
			if int(_demo_t * 3.0) % 4 == 0:
				Input.action_press("ranged")
			else:
				Input.action_release("ranged")
		"hold":
			if _demo_t >= 0.1:
				for a in arg.split("+"):
					Input.action_press(str(a))
				_demo_advance()
		"release":
			if _demo_t >= 0.05:
				for a in arg.split("+"):
					Input.action_release(str(a))
				_demo_advance()
		"weapon":
			if _demo_t >= 0.05:
				game.melee_id = arg
				hub.sel_melee = arg
				_demo_advance()
		"clearroom":
			if _demo_t >= 0.05 and not in_hub and game.room != null and mode == "play":
				game._clear_room()
				_demo_advance()
		"usedoor":
			if _demo_t >= 0.08 and not in_hub and game.room != null and mode == "play":
				if not game.room.doors.is_empty():
					var d: Dictionary = game.room.doors[0]
					game.player.x = float(d.x)
					game.player.y = float(d.y)
					game.player.z = 0.0
				_demo_advance()
		"nextdoor":
			if _demo_t >= 0.08 and not in_hub and game.room != null and mode == "play":
				var pick: Dictionary = {}
				if arg != "":
					for d in game.room.doors:
						var tn: Dictionary = game.nodes[int(d.to)]
						if str(tn.get("kind", "")) == arg:
							pick = d
							break
				for d in game.room.doors:
					var n: Dictionary = game.nodes[int(d.to)]
					if pick.is_empty() and not bool(n.get("visited", false)):
						pick = d
						break
				if pick.is_empty() and not game.room.doors.is_empty():
					pick = game.room.doors[0]
				if not pick.is_empty():
					game.player.x = float(pick.x)
					game.player.y = float(pick.y)
					game.player.z = 0.0
				_demo_advance()
		"neardoor":
			if _demo_t >= 0.08 and not in_hub and game.room != null and mode == "play":
				var nd: Dictionary = {}
				if arg == "away":
					for d in game.room.doors:
						if not bool(game.nodes[int(d.to)].get("visited", false)):
							nd = d
							break
				else:
					nd = game.room.door_in(arg)
				if not nd.is_empty():
					var ddir := str(nd.dir)
					if ddir == "n":
						game.player.x = float(nd.x)
						game.player.y = 34.0 + Player.R + 2.0
					elif ddir == "s":
						game.player.x = float(nd.x)
						game.player.y = game.room.h - 18.0 - Player.R - 2.0
					elif ddir == "w":
						game.player.x = 26.0 + Player.R + 2.0
						game.player.y = float(nd.y)
					else:
						game.player.x = game.room.w - 26.0 - Player.R - 2.0
						game.player.y = float(nd.y)
					game.player.z = 0.0
				_demo_advance()
		"useexit":
			if _demo_t >= 0.1 and not in_hub and game.room != null and mode == "play":
				if not game.room.exit.is_empty():
					game.player.x = float(game.room.exit.x)
					game.player.y = float(game.room.exit.y) + 4.0
					game.player.z = 0.0
				_demo_advance()
		"bossphase":
			if _demo_t >= 0.1 and mode == "play" and game.boss != null:
				game._boss_zero(game.boss)
				_demo_advance()
		"bosskill":
			if _demo_t >= 0.1 and mode == "play" and game.boss != null:
				# Fast-forward the real end cinematic so boss_slain() runs through
				# the same path as a gameplay kill.
				game.boss.phase = 2
				game._boss_zero(game.boss)
				game.boss.cine_t = 4.4
				game.boss.update(game, 0.016)
				_demo_advance()
		"rot":
			if _demo_t >= 0.05 and game.room != null:
				game.player.rot = float(arg)
				game.UpdatePower()
				_demo_advance()
		"flash":
			if _demo_t >= 0.05 and game.room != null:
				game.flash_screen(Color(arg), 0.34)
				_demo_advance()
		"hp":
			if _demo_t >= 0.05 and game.room != null:
				game.player.hp = clampf(float(arg), 1.0, float(game.player.max_hp))
				_demo_advance()
		"behindoccluder":
			if _demo_t >= 0.08 and game.room != null and mode == "play":
				for p in game.room.props:
					if str(p.get("k", "")) == "pillar" or str(p.get("k", "")) == "statue":
						game.player.x = float(p.x) - 18.0
						game.player.y = float(p.y) - 18.0
						game.player.z = 0.0
						game.snap_cam()
						break
				_demo_advance()
		"gotoaltar":
			if _demo_t >= 0.08 and in_hub and mode == "play":
				var sp_i := clampi(int(arg), 0, hub.room.hub.spots.size() - 1)
				var sp: Dictionary = hub.room.hub.spots[sp_i]
				hub.player.x = float(sp.x)
				hub.player.y = float(sp.y) + 50.0
				_demo_advance()
		"botfloor":
			# Scripted play-through of one floor for smoke tests: clears rooms,
			# skips optional panels, follows the floor graph to the warden/boss.
			if mode == "hour" or mode == "won" or mode == "dead":
				_demo_advance()
			elif _demo_t >= float(arg):
				_demo_advance()
			elif mode == "relic":
				if _elapsed() >= MODAL_DELAY + 0.05:
					_activate("relic_skip")
			elif mode == "chapel":
				if _elapsed() >= MODAL_DELAY + 0.05:
					_activate("chapel_skip")
			elif mode == "play" and not in_hub:
				if not game.room.exit.is_empty():
					game.player.x = float(game.room.exit.x)
					game.player.y = float(game.room.exit.y) + 4.0
					game.player.z = 0.0
				elif game.boss != null and not game.boss.gone:
					game.boss.phase = 2
					game._boss_zero(game.boss)
					game.boss.cine_t = 4.4
					game.boss.update(game, 0.016)
				elif not bool(game.node.get("cleared", false)):
					game._clear_room()
				else:
					var next_id := _demo_path_step()
					if next_id >= 0:
						for d in game.room.doors:
							if int(d.to) == next_id:
								game.player.x = float(d.x)
								game.player.y = float(d.y)
								game.player.z = 0.0
								break
		"stop":
			Input.action_release("mv_up")
			Input.action_release("mv_down")
			Input.action_release("melee")
			Input.action_release("ranged")
			Input.action_release("dash")
			get_tree().quit()
			_demo_plan.clear()
		"play":
			# A simple synthetic run for screenshots: duration, then stop.
			if _demo_t >= float(arg):
				get_tree().quit()
				_demo_plan.clear()
				return
			Input.action_press("mv_up")
			if int(_demo_t * 2.0) % 3 == 0:
				Input.action_press("melee")
			else:
				Input.action_release("melee")
		_:
			_demo_advance()


func _demo_advance() -> void:
	_demo_t = 0.0
	_demo_i += 1


## First hop on the shortest floor-graph path to this hour's warden (or bishop).
func _demo_path_step() -> int:
	var goal := "boss" if game.hour >= 4 else "warden"
	var start := int(game.node_id)
	var prev: Dictionary = {start: -1}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur := int(queue.pop_front())
		if str(game.nodes[cur].get("kind", "")) == goal:
			if cur == start:
				return -1
			var walk := cur
			while int(prev[walk]) != start and int(prev[walk]) != -1:
				walk = int(prev[walk])
			return walk
		var links: Dictionary = game.nodes[cur].links
		for l in links.values():
			var nid := int(l)
			if not prev.has(nid):
				prev[nid] = cur
				queue.append(nid)
	return -1


func _save_shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := _demo_dir.path_join(name + ".png")
	var err := img.save_png(path)
	if err != OK:
		push_error("Demo screenshot failed: %s" % path)
