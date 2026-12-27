class_name PanelUI
extends RefCounted
## Full-screen panels: how-to-play, high scores, the relic niche, chapel,
## the hour title card, pause, the end screen and the boss title card.
## Every function is immediate-mode: it draws through a UIKit for one frame
## and registers its buttons there for Main to dispatch.

const PORTRAIT_TEX: Texture2D = preload("res://assets/img/bishop-portrait.png")


static func _ink(u: UIKit, alpha: float = 1.0) -> void:
	u.ci.draw_rect(Rect2(Vector2.ZERO, u.vp), Color(Style.INK.r, Style.INK.g, Style.INK.b, alpha), true)


static func _write(u: UIKit, font: Font, pos: Vector2, s: String, size: int, col: Color = Style.BONE, align: int = 0, outline: bool = true) -> float:
	return Style.text(u.ci, font, pos, s, size, col, align, outline)


# ------------------------------------------------------------- how to play

static func draw_how(u: UIKit, close_id: String = "panel_back", focus_id: String = "") -> void:
	_ink(u)
	var x := 26.0
	var w := u.vp.x - x * 2.0
	u.rubric(Fonts.head(), Vector2(x, 12.0), Loc.t("howTitle"), 25, Style.BONE)
	u.bone_rule(x, x + w, 43.0)

	var fb := Fonts.body()
	var fh := Fonts.head()
	var touch := false
	var col_w := (w - 28.0) * 0.5
	var left_x := x
	var right_x := x + col_w + 28.0
	var y := 61.0

	var moves := [
		["moveKey", "move", "moveText"],
		["meleeKey", "btnMelee", "meleeText"],
		["rangedKey", "btnRanged", "rangedText"],
		["stepKey", "btnDash", "stepText"],
		["riteKey", "btnRite", "riteText"],
	]
	for m in moves:
		var title := Loc.t(str(m[1]))
		_write(u, fh, Vector2(left_x, y), title, 13, Style.GOLD)
		if not touch:
			_write(u, fb, Vector2(left_x + 2.0, y + 16.0), Loc.t(str(m[0])), 9, Style.DUST, 0, false)
		var dx := left_x + 4.0
		var dh := Style.wrapped(u.ci, fb, Vector2(dx, y + 16.0 + (0.0 if touch else 12.0)), Loc.t(str(m[2])), 9, Style.BONE, col_w - 4.0, 1, 0, false)
		y += 22.0 + (0.0 if touch else 12.0) + dh

	var rules := [
		["censer", "ashName", "ashText"],
		["marrow", "lightName", "lightText"],
		["skullcap", "rotName", "rotText"],
		["rosary", "relicsName", "relicsText"],
	]
	var ry := 61.0
	var icon_box := 46.0
	var text_x := right_x + icon_box + 10.0
	var text_w := w - (text_x - x) - 2.0
	for r in rules:
		var icon_name := str(r[0])
		u.icon_fit(icon_name, Vector2(right_x + icon_box * 0.5, ry + 23.0), 40.0)
		_write(u, fh, Vector2(text_x, ry), Loc.t(str(r[1])), 13, Style.GOLD)
		var h := Style.wrapped(u.ci, fb, Vector2(text_x, ry + 17.0), Loc.t(str(r[2])), 9, Style.BONE, text_w, 1, 0, false)
		ry += maxf(icon_box + 4.0, 19.0 + h)

	var by := u.vp.y - 29.0
	u.choice(close_id, Vector2(x + 14.0, by), Loc.t("back"), Fonts.head(), 18, true, focus_id == close_id, Style.BONE, 1.0)


# ---------------------------------------------------------------- high scores

static func draw_scores(u: UIKit, close_id: String = "panel_back", focus_id: String = "") -> void:
	_ink(u)
	var w := minf(420.0, u.vp.x - 48.0)
	var x := roundf((u.vp.x - w) * 0.5)
	var fb := Fonts.body()
	u.rubric(Fonts.head(), Vector2(x, 20.0), Loc.t("scoresTitle"), 27, Style.BONE)
	u.bone_rule(x, x + w, 56.0)
	var rows: Array = Save.scores
	var y := 82.0
	if rows.is_empty():
		_write(u, fb, Vector2(x + 4.0, y), Loc.t("noScores"), 11, Style.DUST)
	else:
		_write(u, fb, Vector2(x + 4.0, y), Loc.t("colScore"), 9, Style.DUST)
		_write(u, fb, Vector2(x + w * 0.36, y), Loc.t("colReached"), 9, Style.DUST)
		_write(u, fb, Vector2(x + w - 4.0, y), Loc.t("colSlain"), 9, Style.DUST, 2)
		y += 17.0
		for i in rows.size():
			var s: Dictionary = rows[i]
			var col := Style.FLAME if i == 0 else Style.BONE
			_write(u, fb, Vector2(x + 4.0, y), u.fmt_num(int(s.get("score", 0))), 11, col)
			var hour_s := str(s.get("hour", ""))
			if bool(s.get("won", false)):
				hour_s += ", " + Loc.t("bishopSlain")
			_write(u, fb, Vector2(x + w * 0.36, y), hour_s, 10, col)
			_write(u, fb, Vector2(x + w - 4.0, y), str(int(s.get("kills", 0))), 10, col, 2)
			y += 18.0
	u.choice(close_id, Vector2(x + 14.0, u.vp.y - 35.0), Loc.t("back"), Fonts.head(), 18, true, focus_id == close_id, Style.BONE, 1.0)


# --------------------------------------------------------------- relic niche

static func draw_relic(u: UIKit, g: Game, focus_id: String) -> void:
	u.scrim(0.88)
	var fb := Fonts.body()
	var fh := Fonts.head()
	var w := minf(620.0, u.vp.x - 30.0)
	var x := roundf((u.vp.x - w) * 0.5)
	var y0 := 12.0
	u.rubric(fh, Vector2(u.vp.x * 0.5, y0), Loc.t("takeRelic"), 24, Style.BONE, 1)
	u.bone_rule(x, x + w, y0 + 31.0)
	var offer: Array = g.pending_relic
	var gap := 9.0
	var cw := (w - gap * 2.0) / 3.0
	var cy := y0 + 47.0
	var ch := minf(226.0, u.vp.y - cy - 47.0)
	for i in mini(3, offer.size()):
		var id := str(offer[i])
		var r := Content.relic_by_id(id)
		var rect := Rect2(x + i * (cw + gap), cy, cw, ch)
		var card_id := "relic_%d" % i
		var hov := u.hit(card_id, rect)
		var on := hov or focus_id == card_id
		u.card_box(rect, on, hov)
		var cx := rect.position.x + rect.size.x * 0.5
		# A small lit niche with the bone resting under its arch.
		var arch_y := cy + 38.0
		var glow_r := 25.0 + 3.0 * sin(u.t * 2.4 + i)
		u.ci.draw_texture_rect(Style.glow_tex(), Rect2(cx - glow_r, arch_y - glow_r, glow_r * 2.0, glow_r * 2.0), false, Color(1.0, 0.56, 0.25, 0.24))
		u.icon("arch", Vector2(cx, arch_y), 0.72, Color(1, 1, 1, 0.92))
		u.icon_fit(id, Vector2(cx, arch_y + 3.0), 27.0)
		var ty := cy + 83.0
		var max_tw := cw - 16.0
		var nm := Loc.s(r.name)
		var nh := Style.wrapped_h(fh, nm, 13, max_tw, 1)
		Style.wrapped(u.ci, fh, Vector2(rect.position.x + 8.0, ty), nm, 13, Style.BONE, max_tw, 1, 1)
		ty += nh + 3.0
		var tx := Loc.s(r.text)
		var th := Style.wrapped_h(fb, tx, 9, max_tw, 1)
		Style.wrapped(u.ci, fb, Vector2(rect.position.x + 8.0, ty), tx, 9, Style.DUST, max_tw, 1, 1)
		ty += th + 4.0
		var after := mini(100, int(roundf(g.player.rot)) + g.relic_cost(id))
		var rot_col := Style.RUBRIC if after >= int(Content.ROT_PERIL) else Style.ROT
		_write(u, fb, Vector2(cx, minf(ty, rect.end.y - 17.0)), Loc.fmt_t("corruptionFromTo", {"a": int(roundf(g.player.rot)), "b": after}), 9, rot_col, 1)
	var sy := cy + ch + 12.0
	u.choice("relic_skip", Vector2(u.vp.x * 0.5 + 10.0, sy), Loc.t("leaveRelics"), fb, 10, true, focus_id == "relic_skip", Style.DUST, 1.0, 1)


# -------------------------------------------------------------------- chapel

static func draw_chapel(u: UIKit, g: Game, focus_id: String) -> void:
	u.scrim(0.9)
	var fb := Fonts.body()
	var fh := Fonts.head()
	var w := minf(520.0, u.vp.x - 34.0)
	var x := roundf((u.vp.x - w) * 0.5)
	u.rubric(fh, Vector2(x, 14.0), Loc.t("kneelOnce"), 25, Style.BONE)
	u.bone_rule(x, x + w, 47.0)
	var rot := int(roundf(g.player.rot))
	var hp := float(g.player.hp)
	var mhp := int(g.player.max_hp)
	var first: Dictionary = {}
	if not g.relics.is_empty():
		first = Content.relic_by_id(str(g.relics[0]))
	var rows := [
		{"act": "confess", "icon": "sacrum", "name": Loc.t("confess"), "text": Loc.fmt_t("confessText", {"a": rot, "b": maxi(0, rot - 60)}), "off": rot < 1},
		{"act": "kindle", "icon": "marrow", "name": Loc.t("kindle"), "text": Loc.t("kindleText") if hp < float(mhp) - 0.01 else Loc.t("kindleFull"), "off": hp >= float(mhp) - 0.01},
		{"act": "give", "icon": str(g.relics[0]) if not g.relics.is_empty() else "rosary", "name": Loc.t("giveBack"), "text": Loc.fmt_t("giveBackText", {"name": Loc.s(first.name)}) if not first.is_empty() else Loc.t("giveBackNone"), "off": first.is_empty()},
	]
	var y := 61.0
	var rh := 62.0
	for r in rows:
		var id := "chapel_" + str(r.act)
		var rect := Rect2(x, y, w, rh - 5.0)
		var enabled := not bool(r.off)
		var hov := u.hit(id, rect, enabled)
		var on := enabled and (hov or focus_id == id)
		u.ci.draw_rect(rect, Color(0.09, 0.066, 0.075, 0.85 if enabled else 0.45), true)
		var border := Style.FLAME if on else (Color("#6a5752") if hov else Color("#3d2e2d"))
		Style.draw_cut_rect(u.ci, rect, border, false, 2.0 if on else 1.5)
		var mod := Color(1, 1, 1, 1.0 if enabled else 0.42)
		u.icon_fit(str(r.icon), Vector2(x + 48.0, y + rh * 0.5 - 3.0), 39.0, mod)
		_write(u, fh, Vector2(x + 94.0, y + 3.0), str(r.name), 16, Style.BONE if enabled else Style.with_alpha(Style.BONE, 0.45))
		Style.wrapped(u.ci, fb, Vector2(x + 94.0, y + 24.0), str(r.text), 9, Style.DUST if enabled else Style.with_alpha(Style.DUST, 0.5), w - 104.0, 1, 0, false)
		y += rh
	u.choice("chapel_skip", Vector2(x + 14.0, y + 3.0), Loc.t("walkOn"), fb, 11, true, focus_id == "chapel_skip", Style.DUST, 1.0)


# ----------------------------------------------------------------- hour card

static func draw_hour(u: UIKit, g: Game, focus_id: String) -> void:
	u.hit("hour_go", Rect2(Vector2.ZERO, u.vp))
	_ink(u)
	var h: Dictionary = Content.HOURS[clampi(g.hour, 0, Content.HOURS.size() - 1)]
	var cx := u.vp.x * 0.5
	var fb := Fonts.body()
	var ft := Fonts.title()
	var numeral_h := str(Content.NUMERALS[g.hour]) if g.hour < Content.NUMERALS.size() else str(g.hour + 1)
	var numeral_l := str(Content.NUMERALS[g.loop]) if g.loop < Content.NUMERALS.size() else str(g.loop + 1)
	var eyebrow := Loc.fmt_t("nightHour", {"loop": numeral_l, "n": numeral_h}) if g.loop > 0 else Loc.fmt_t("hourOf", {"n": numeral_h})
	_write(u, fb, Vector2(cx, 45.0), eyebrow, 11, Style.DUST, 1)
	var nm := Loc.s(h.name)
	var ns := u.fit_size(ft, nm, 56, u.vp.x - 80.0, 26)
	u.rubric(ft, Vector2(cx, 78.0), nm, ns, Style.BONE, 1)
	_write(u, fb, Vector2(cx, 154.0), Loc.s(h.place), 15, Style.GOLD, 1)
	var line := Loc.s(h.line)
	Style.wrapped(u.ci, fb, Vector2(cx - 220.0, 198.0), line, 11, Style.BONE, 440.0, 2, 1)
	var hint := Loc.t("pressAnyKey")
	_write(u, fb, Vector2(cx, 298.0), hint, 9, Style.DUST, 1)


# --------------------------------------------------------------------- pause

static func draw_pause(u: UIKit, focus_id: String) -> void:
	u.scrim(0.8)
	var fb := Fonts.body()
	var fh := Fonts.head()
	var w := minf(300.0, u.vp.x - 40.0)
	var x := roundf((u.vp.x - w) * 0.5)
	var y := 36.0
	u.rubric(fh, Vector2(x, y), Loc.t("paused"), 26, Style.BONE)
	u.bone_rule(x, x + w, y + 34.0)
	y += 54.0
	var rows := [
		["pause_resume", Loc.t("resume")],
		["pause_how", Loc.t("how")],
		["pause_mute", Loc.t("soundOff") if Save.muted else Loc.t("soundOn")],
		["pause_shake", Loc.t("shakeOn") if Save.shake else Loc.t("shakeOff")],
		["pause_fog", Loc.t("fogOff") if Save.fog else Loc.t("fogOn")],
		["pause_lang", "%s: %s" % [Loc.t("lang"), "English" if Loc.lang == "ru" else "Русский"]],
		["pause_abandon", Loc.t("abandon")],
	]
	for r in rows:
		var id := str(r[0])
		u.choice(id, Vector2(x + 20.0, y), str(r[1]), fh, 15, true, focus_id == id, Style.BONE, 1.0)
		y += 26.0


# ----------------------------------------------------------------- end screen

static func draw_end(u: UIKit, g: Game, won: bool, focus_id: String) -> void:
	_ink(u, 0.74 if won else 0.88)
	var fb := Fonts.body()
	var ft := Fonts.title()
	var fh := Fonts.head()
	var w := minf(580.0, u.vp.x - 40.0)
	var x := roundf((u.vp.x - w) * 0.5)
	var title := Loc.t("laudsSung") if won else Loc.t("cameApart")
	var ts := u.fit_size(ft, title, 48, w, 28)
	u.rubric(ft, Vector2(x, 16.0), title, ts, Style.BONE)
	var hour_name := Loc.s(Content.HOURS[clampi(g.hour, 0, 4)].name)
	var sub := Loc.t("wonSub") if won else Loc.fmt_t("deadSub", {"hour": hour_name})
	Style.wrapped(u.ci, fb, Vector2(x + 2.0, 83.0), sub, 11, Style.DUST, w, 2, 0, false)
	u.bone_rule(x, x + w, 117.0)

	# Score and the small "your best night" caption.
	var score_s := u.fmt_num(g.score)
	_write(u, fb, Vector2(x, 131.0), score_s, 38, Style.FLAME, 0, false)
	_write(u, fb, Vector2(x + Style.text_w(fb, score_s, 38) + 2.0, 154.0), Loc.t("bestNight") if g.last_best else Loc.t("points"), 10, Style.DUST, 0, false)
	var stats := [
		[Loc.t("reached"), g._hour_label()],
		[Loc.t("slainStat"), str(g.kills)],
		[Loc.t("tollsStat"), str(g.tolls)],
		[Loc.t("timeStat"), _clock(g.run_t)],
	]
	var sx := x
	var sy := 183.0
	for s in stats:
		var kw := Style.text_w(fb, str(s[0]), 10)
		var vw := Style.text_w(fb, str(s[1]), 10)
		if sx + kw + vw + 30.0 > x + w:
			sx = x
			sy += 16.0
		_write(u, fb, Vector2(sx, sy), str(s[0]), 10, Style.DUST, 0, false)
		_write(u, fb, Vector2(sx + kw + 5.0, sy), str(s[1]), 10, Style.BONE, 0, false)
		sx += kw + vw + 24.0
	var iy := sy + 22.0
	var ix := x
	for id in g.relics:
		if ix + 24.0 > x + w:
			break
		u.icon(str(id) + "_s", Vector2(ix + 10.0, iy + 9.0), 0.8)
		ix += 24.0
	if not g.relics.is_empty():
		iy += 26.0

	var by := maxf(iy + 30.0, u.vp.y - 88.0)
	var big_font_col := Style.BONE
	if won:
		var again_label := Loc.t("goDownAgain")
		u.choice("end_again", Vector2(x + 16.0, by), again_label, fh, 20, true, focus_id == "end_again", big_font_col, 1.3)
		var note_x := x + 16.0 + Style.text_w(fh, again_label, 20) + 18.0
		Style.wrapped(u.ci, fb, Vector2(note_x, by + 5.0), Loc.t("goDownAgainNote"), 9, Style.DUST, x + w - note_x, 1, 0, false)
	else:
		u.choice("end_again", Vector2(x + 16.0, by), Loc.t("riseAgain"), fh, 20, true, focus_id == "end_again", big_font_col, 1.3)
	u.choice("end_title", Vector2(x + 16.0, by + 34.0), Loc.t("titleScreen"), fb, 11, true, focus_id == "end_title", Style.DUST, 1.0)


static func _clock(s: float) -> String:
	var sec := int(floor(s))
	return "%d:%02d" % [int(sec / 60.0), sec % 60]


# ------------------------------------------------------------------ boss card

static func draw_boss_card(u: UIKit, card: Dictionary) -> void:
	if card.is_empty():
		return
	if bool(card.get("portrait", false)):
		var tex: Texture2D = PORTRAIT_TEX
		if tex != null:
			var ts := tex.get_size()
			var dh := u.vp.y
			var dw := ts.x / maxf(1.0, ts.y) * dh
			var dx := u.vp.x - dw
			# Feather the left edge of the portrait into the room with a strip
			# gradient, so the likeness appears to rise from the darkness.
			var fade_w := minf(185.0, dw)
			var strips := 36
			for i in strips:
				var k0 := float(i) / float(strips)
				var k1 := float(i + 1) / float(strips)
				var src_x0 := ts.x * (fade_w * k0) / dw
				var src_x1 := ts.x * (fade_w * k1) / dw
				u.ci.draw_texture_rect_region(
					tex,
					Rect2(dx + fade_w * k0, 0.0, fade_w * (k1 - k0) + 0.8, dh),
					Rect2(src_x0, 0.0, src_x1 - src_x0 + 0.2, ts.y),
					Color(1, 1, 1, k0 * k0 * 0.35 + k0 * 0.65)
				)
			var rest_w := dw - fade_w
			if rest_w > 0.0:
				var rest_sx := ts.x * fade_w / dw
				u.ci.draw_texture_rect_region(tex, Rect2(dx + fade_w, 0.0, rest_w, dh), Rect2(rest_sx, 0.0, ts.x - rest_sx, ts.y), Color.WHITE)
	var band_y := u.vp.y * 0.72
	u.ci.draw_rect(Rect2(0.0, band_y, u.vp.x, u.vp.y - band_y), Color(Style.INK.r, Style.INK.g, Style.INK.b, 0.82), true)
	var ft := Fonts.title()
	var fb := Fonts.body()
	u.rubric(ft, Vector2(28.0, band_y + 5.0), Loc.t(str(card.get("title", ""))), 31, Style.BONE)
	_write(u, fb, Vector2(30.0, band_y + 45.0), Loc.t(str(card.get("sub", ""))), 10, Style.DUST)
