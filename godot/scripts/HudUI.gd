class_name HudUI
extends RefCounted
## In-run interface: votive-candle life, the corruption spine, carried relics,
## score, hour floor map, notifications, the boss bar and first-room tips.


static func _clip_h(ci: CanvasItem, name: String, tl: Vector2, k: float, frac: float, mod: Color) -> void:
	if frac <= 0.0:
		return
	var inf := Atlas.info(name)
	if inf.is_empty():
		return
	var src: Rect2 = inf.rect
	var w := float(inf.w)
	var h := float(inf.h)
	var f := clampf(frac, 0.0, 1.0)
	var sub := Rect2(src.position.x, src.position.y, src.size.x * f, src.size.y)
	ci.draw_texture_rect_region(inf.tex, Rect2(tl.x, tl.y, w * k * f, h * k), sub, mod)


static func _life(u: UIKit, g: Game, x: float, y: float) -> void:
	var hp := int(floor(g.player.hp + 0.001))
	var mhp := int(g.player.max_hp)
	for i in mhp:
		var px := x + float(i) * 12.0
		var py := y + 6.0
		var lit := i < hp
		u.icon_tl("candle" if lit else "candle_out", Vector2(px, py), 0.86)
		if lit:
			u.flame_c(Vector2(px + 4.8, py + 1.0), 0.82, float(i) * 0.13)
		else:
			u.icon_tl("mini0", Vector2(px + 3.5, py - 2.0), 0.8, Color(0.56, 0.52, 0.5, 0.8 - 0.1 * sin(u.t * 3.0 + i)))


static func _gauge(u: UIKit, g: Game, x: float, y: float) -> void:
	var frac := clampf(g.player.rot / 100.0, 0.0, 1.0)
	var gw := minf(120.0, u.vp.x * 0.24)
	var has_sprite := not Atlas.info("spine_bar").is_empty()
	if has_sprite:
		u.icon_tl("spine_bar", Vector2(x, y), 1.0, Color(0.52, 0.47, 0.46))
		_clip_h(u.ci, "spine_bar", Vector2(x, y), 1.0, frac, Color(0.72, 1.02, 0.5))
	else:
		Style.bar(u.ci, Rect2(x, y + 4.0, gw, 8.0), frac, Style.ROT, Color(0.24, 0.2, 0.2))
	# Thresholds: the rite at 35, the perilous step at 70.
	var marks := [int(Content.RITE_COST), int(Content.ROT_PERIL)]
	for i in 2:
		var mx := x + gw * (float(marks[i]) / 100.0)
		u.ci.draw_rect(Rect2(mx, y + 13.0, 2.0, 4.0), Style.ROT if i == 0 else Style.RUBRIC, true)
	var fb := Fonts.body()
	var rot := int(roundf(g.player.rot))
	var ly := y + 20.0
	var c := Style.RUBRIC if rot >= int(Content.ROT_PERIL) else Style.ROT
	var tx := x
	var s1 := "%s %d" % [Loc.t("corruption"), rot]
	Style.text(u.ci, fb, Vector2(tx, ly), s1, 10, c, 0, true)
	tx += Style.text_w(fb, s1, 10) + 7.0
	if g.locked:
		var s2 := Loc.t("inLight") if g.lit else Loc.t("inDark")
		Style.text(u.ci, fb, Vector2(tx, ly), s2, 10, Style.FLAME if g.lit else Style.DUST, 0, true)
		tx += Style.text_w(fb, s2, 10) + 7.0
	if rot >= int(Content.RITE_COST):
		Style.text(u.ci, fb, Vector2(tx, ly), Loc.t("riteHint"), 10, Style.ROT, 0, true)


static func _relic_row(u: UIKit, g: Game, x: float, y: float) -> void:
	var rx := x
	var count := 0
	for id in g.relics:
		if count >= 28 or rx > x + 300.0:
			break
		u.icon(str(id) + "_s", Vector2(rx, y), 0.8)
		rx += 22.0
		count += 1
		if count % 14 == 0:
			rx = x
			y += 25.0


static func _map_cells(g: Game) -> Array:
	var out: Array = []
	if g.nodes.is_empty():
		return out
	for n in g.nodes:
		if not bool(n.get("seen", false)):
			continue
		var state := "known"
		if int(n.id) == g.node_id:
			state = "here"
		elif bool(n.get("cleared", false)) and bool(n.get("visited", false)):
			state = "done"
		elif bool(n.get("visited", false)):
			state = "open"
		var visible_links: Array = []
		for dir in n.links:
			var target_id := int(n.links[dir])
			if target_id >= 0 and target_id < g.nodes.size() and bool(g.nodes[target_id].get("seen", false)):
				visible_links.append(str(dir))
		out.append({
			"id": int(n.id), "gx": int(n.gx), "gy": int(n.gy), "kind": str(n.kind),
			"links": visible_links, "state": state,
		})
	return out


static func _floor_map(u: UIKit, g: Game, right: float, top: float) -> void:
	var cells := _map_cells(g)
	if cells.is_empty():
		return
	var minx := 1.0e9
	var maxx := -1.0e9
	var miny := 1.0e9
	var maxy := -1.0e9
	for c in cells:
		var px := float(int(c.gx) - int(c.gy)) * 13.0
		var py := float(int(c.gx) + int(c.gy)) * 6.5
		minx = minf(minx, px)
		maxx = maxf(maxx, px)
		miny = minf(miny, py)
		maxy = maxf(maxy, py)
	var x0 := minx - 12.0
	var y0 := miny - 7.0
	var mw := maxx + 12.0 - x0
	var mh := maxy + 7.0 - y0
	var sc := 1.35
	if top + mh * sc > u.vp.y - 24.0:
		sc = maxf(0.7, (u.vp.y - 24.0 - top) / mh)
	var ox := right - mw * sc
	var oy := top
	var steps := {"n": Vector2(6.5, -3.25), "s": Vector2(-6.5, 3.25), "e": Vector2(6.5, 3.25), "w": Vector2(-6.5, -3.25)}
	var tints := {"hub": Color("#94806c"), "start": Color("#94806c"), "combat": Color("#94806c"),
		"relic": Color("#dca645"), "chapel": Color("#efe3c0"), "warden": Color("#d3392f"), "boss": Color("#d3392f"), "basement": Color("#b8a47a")}
	# Passages.
	for c in cells:
		if str(c.state) == "known":
			continue
		var px2 := float(int(c.gx) - int(c.gy)) * 13.0
		var py2 := float(int(c.gx) + int(c.gy)) * 6.5
		var a := Vector2(ox + (px2 - x0) * sc, oy + (py2 - y0) * sc)
		for d in c.links:
			var dv: Vector2 = steps.get(str(d), Vector2.ZERO)
			if dv == Vector2.ZERO:
				continue
			var b := a + dv * sc
			u.ci.draw_line(a, b, Color("#6a5752"), 1.4, true)
	# Cells.
	for c in cells:
		var px3 := float(int(c.gx) - int(c.gy)) * 13.0
		var py3 := float(int(c.gx) + int(c.gy)) * 6.5
		var p := Vector2(ox + (px3 - x0) * sc, oy + (py3 - y0) * sc)
		var kind := str(c.kind)
		var plain := kind == "combat" or kind == "start"
		var fill := Color("#1b1416") if str(c.state) == "known" else (Color("#6a5752") if plain else Color("#33262a"))
		var pts := PackedVector2Array([
			p + Vector2(0.0, -5.5 * sc), p + Vector2(11.0 * sc, 0.0),
			p + Vector2(0.0, 5.5 * sc), p + Vector2(-11.0 * sc, 0.0),
		])
		u.ci.draw_colored_polygon(pts, fill)
		var loop := pts.duplicate()
		loop.append(pts[0])
		u.ci.draw_polyline(loop, Style.FLAME if str(c.state) == "here" else Style.INK, 1.5, true)
		var col: Color = tints.get(kind, Style.DUST)
		var mx := roundf(p.x)
		var my := roundf(p.y)
		match kind:
			"relic":
				u.ci.draw_rect(Rect2(mx - 1.0, my - 3.0, 2.0, 1.0), col, true)
				u.ci.draw_rect(Rect2(mx - 3.0, my - 2.0, 6.0, 4.0), col, true)
				u.ci.draw_rect(Rect2(mx - 1.0, my + 2.0, 2.0, 1.0), col, true)
			"chapel":
				u.ci.draw_rect(Rect2(mx - 1.0, my - 4.0, 2.0, 8.0), col, true)
				u.ci.draw_rect(Rect2(mx - 3.0, my - 2.0, 6.0, 3.0), col, true)
			"warden", "boss":
				u.ci.draw_rect(Rect2(mx - 3.0, my - 3.0, 6.0, 4.0), col, true)
				u.ci.draw_rect(Rect2(mx - 3.0, my + 1.0, 2.0, 2.0), col, true)
				u.ci.draw_rect(Rect2(mx + 1.0, my + 1.0, 2.0, 2.0), col, true)
			"basement":
				for si in 3:
					u.ci.draw_rect(Rect2(mx - 4.0 + si, my - 3.0 + si * 2.0, 8.0 - si * 2.0, 1.0), col, true)


static func _toast(u: UIKit, g: Game) -> void:
	if g.toasts.is_empty():
		return
	var e: Dictionary = g.toasts[g.toasts.size() - 1]
	var dur := float(e.get("dur", 3.6))
	var t := float(e.get("t", 0.0))
	var alpha := clampf(minf(t / 0.16, (dur - t) / 0.3), 0.0, 1.0)
	if alpha <= 0.0:
		return
	var raw := bool(e.get("raw", false))
	var title := str(e.get("title", ""))
	var sub := str(e.get("sub", ""))
	if not raw:
		title = Loc.t(title)
		sub = Loc.t(sub) if sub != "" else ""
	var tone := str(e.get("tone", "bone"))
	var col := Style.BONE
	if tone == "rot":
		col = Style.ROT
	elif tone == "red" or tone == "rubric":
		col = Style.RUBRIC
	elif tone == "gold" or tone == "flame":
		col = Style.FLAME
	col.a = alpha
	var fb := Fonts.body()
	var fh := Fonts.head()
	var cx := u.vp.x * 0.5
	var y := u.vp.y * 0.23
	Style.text(u.ci, fh, Vector2(cx, y), title, 21, col, 1, true)
	if sub != "":
		Style.wrapped(u.ci, fb, Vector2(cx - 210.0, y + 25.0), sub, 11, Color(Style.BONE.r, Style.BONE.g, Style.BONE.b, alpha), 420.0, 2, 1, true)


static func _tutorial(u: UIKit, g: Game, tut: Dictionary) -> void:
	if tut.is_empty():
		return
	if bool(tut.get("move", false)) and bool(tut.get("melee", false)) and bool(tut.get("ranged", false)) and bool(tut.get("dash", false)):
		return
	var fb := Fonts.body()
	var rows := [
		["move", "WASD", "tutMove"],
		["melee", "J", "tutMelee"],
		["ranged", "K", "tutRanged"],
		["dash", "Space", "tutDash"],
	]
	var x := 18.0
	var y := u.vp.y - 92.0
	for r in rows:
		var done := bool(tut.get(str(r[0]), false))
		var col := Style.with_alpha(Style.DUST, 0.32 if done else 0.95)
		u.key_cap(Vector2(x, y), str(r[1]), fb, 8, col)
		Style.text(u.ci, fb, Vector2(x + 52.0, y + 2.0), Loc.t(str(r[2])), 10, col, 0, true)
		y += 17.0


static func draw(u: UIKit, g: Game, focus_id: String, bar: Enemy, tut: Dictionary, notifications: bool = true) -> void:
	var fb := Fonts.body()
	var fh := Fonts.head()
	var left := 14.0
	var top := 8.0
	_life(u, g, left, top)
	_gauge(u, g, left, top + 25.0)
	_relic_row(u, g, left, top + 86.0)

	# Right-hand cluster: score, pause, hour name and floor graph.
	var right := u.vp.x - 14.0
	var bw := 34.0
	var bh := 32.0
	var brect := Rect2(right - bw, top + 1.0, bw, bh)
	var b_hov := u.hit("hud_pause", brect)
	var b_on := b_hov or focus_id == "hud_pause"
	u.ci.draw_rect(brect, Color(Style.INK.r, Style.INK.g, Style.INK.b, 0.72), true)
	if b_on or b_hov:
		Style.draw_cut_rect(u.ci, brect, Style.FLAME, false, 1.5)
	u.ci.draw_rect(Rect2(right - bw + 11.0, top + 9.0, 3.0, 15.0), Style.BONE if b_on else Style.DUST, true)
	u.ci.draw_rect(Rect2(right - bw + 20.0, top + 9.0, 3.0, 15.0), Style.BONE if b_on else Style.DUST, true)
	var sx := right - bw - 8.0
	Style.text(u.ci, fb, Vector2(sx, top - 1.0), u.fmt_num(g.score), 24, Style.BONE, 2, true)
	var mult_s := Loc.fmt_t("scoreMult", {"m": g.mult, "n": g.combo}) if g.mult > 1 else Loc.t("score")
	Style.text(u.ci, fb, Vector2(sx, top + 24.0), mult_s, 10, Style.FLAME if g.mult > 1 else Style.DUST, 2, true)
	var numeral_h := str(Content.NUMERALS[g.hour]) if g.hour < Content.NUMERALS.size() else str(g.hour + 1)
	var numeral_l := str(Content.NUMERALS[g.loop]) if g.loop < Content.NUMERALS.size() else str(g.loop + 1)
	var hour_s := Loc.fmt_t("nightHourShort", {"loop": numeral_l, "n": numeral_h}) if g.loop > 0 else Loc.fmt_t("hourShort", {"n": numeral_h})
	hour_s += ", " + Loc.s(Content.HOURS[clampi(g.hour, 0, 4)].name)
	Style.text(u.ci, fb, Vector2(right, top + 40.0), hour_s, 10, Style.DUST, 2, true)
	_floor_map(u, g, right, top + 59.0)

	# Notifications and boss bar.
	if notifications:
		_toast(u, g)
	var interaction := g.interaction_hint()
	if interaction != "":
		var hint_w := minf(440.0, u.vp.x - 80.0)
		Style.wrapped(u.ci, fb, Vector2((u.vp.x - hint_w) * 0.5, u.vp.y - 112.0), interaction, 10, Style.BONE, hint_w, 1, 1, true)
	if bar != null:
		_boss_bar(u, g, bar)
	_tutorial(u, g, tut)


static func _boss_bar(u: UIKit, g: Game, bar: Enemy) -> void:
	var name := ""
	if bar.is_boss:
		name = Loc.t("bishopName") if bar.phase == 1 else Loc.t("bishopBare")
	else:
		name = bar.display_name()
	var frac := clampf(bar.hp / maxf(1.0, bar.max_hp), 0.0, 1.0)
	var w := minf(480.0, u.vp.x * 0.82)
	var x := roundf((u.vp.x - w) * 0.5)
	var y := u.vp.y - 27.0
	u.rubric(Fonts.head(), Vector2(u.vp.x * 0.5, y - 21.0), name, 16, Style.BONE, 1)
	u.bone_bar(x, x + w, y, frac)


# ------------------------------------------------------------ boss title card

static func draw_boss_card_shadow(u: UIKit) -> void:
	# Kept as a small helper so Main can dim the room behind the likeness.
	u.ci.draw_rect(Rect2(0.0, 0.0, u.vp.x, u.vp.y), Color(0.03, 0.025, 0.03, 0.16), true)
