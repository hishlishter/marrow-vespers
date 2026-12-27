class_name TitleUI
extends RefCounted
## Title screen: key art with living candles, the title menu, and the
## How-to-play / High-scores panels that replace it.

const WIDE_FLAMES := [
	Vector2(193, 132), Vector2(185, 141), Vector2(198, 140), Vector2(191, 145), Vector2(176, 146),
	Vector2(187, 153), Vector2(165, 154), Vector2(146, 159), Vector2(157, 160), Vector2(174, 162), Vector2(140, 165),
	Vector2(284, 134), Vector2(277, 141), Vector2(292, 138), Vector2(287, 146), Vector2(270, 154),
	Vector2(297, 157), Vector2(279, 163), Vector2(290, 164), Vector2(306, 166), Vector2(259, 167),
]
const TALL_FLAMES := [
	Vector2(39, 238), Vector2(48, 237), Vector2(55, 236), Vector2(47, 241), Vector2(34, 246),
	Vector2(40, 249), Vector2(57, 247), Vector2(51, 252), Vector2(45, 258),
	Vector2(120, 235), Vector2(126, 235), Vector2(133, 236), Vector2(129, 239), Vector2(141, 240),
	Vector2(135, 242), Vector2(145, 242), Vector2(138, 247), Vector2(122, 249), Vector2(128, 253), Vector2(140, 260),
]

static var _texs: Dictionary = {}


static func _tex(path: String) -> Texture2D:
	if _texs.has(path):
		return _texs[path]
	var tx: Texture2D = null
	if ResourceLoader.exists(path):
		tx = load(path)
	_texs[path] = tx
	return tx


static func scene_for(aspect: float) -> Dictionary:
	if aspect < 0.85:
		return {"path": "res://assets/img/title-tall.png", "w": 180.0, "h": 320.0, "censer": Vector2(71, 222), "ember": Vector2(90, 204), "flames": TALL_FLAMES, "ox": 0.5, "oy": 0.62}
	return {"path": "res://assets/img/title-wide.png", "w": 320.0, "h": 180.0, "censer": Vector2(263, 118), "ember": Vector2(237, 88), "flames": WIDE_FLAMES, "ox": 0.82, "oy": 0.78}


## Cover-fits the key art and paints the smoke, candle halos, ember and sparks.
static func draw_art(u: UIKit, m) -> void:
	var sc := scene_for(u.vp.x / maxf(1.0, u.vp.y))
	var tex := _tex(str(sc.path))
	if tex == null:
		return
	var aw: float = float(sc.w)
	var ah: float = float(sc.h)
	var k := maxf(u.vp.x / aw, u.vp.y / ah)
	var dw := aw * k
	var dh := ah * k
	var pos := Vector2(-(dw - u.vp.x) * float(sc.ox), -(dh - u.vp.y) * float(sc.oy))
	u.ci.draw_texture_rect(tex, Rect2(pos, Vector2(dw, dh)), false, Color.WHITE)
	var t: float = m._title_t
	# Breathing dark wash over the whole plate.
	u.ci.draw_rect(Rect2(Vector2.ZERO, u.vp), Color(0.043, 0.031, 0.035, clampf(0.07 + 0.05 * sin(t * 2.1) + 0.03 * sin(t * 7.3), 0.0, 0.3)), true)
	var censer: Vector2 = sc.censer
	var ember: Vector2 = sc.ember
	# Incense smoke drifting up from the censer.
	for q in m._smoke:
		var kk: float = clampf(float(q.t) / 3.0, 0.0, 1.0)
		var a: float = 0.34 * (1.0 - kk)
		if a <= 0.004:
			continue
		var ax: float = censer.x + sin(t + float(q.t) * 3.0) * 3.0 * kk + float(q.d) * 5.0 * kk
		var ay: float = censer.y - kk * 54.0
		var c := pos + Vector2(ax, ay) * k
		var sz := 14.0 * k * (0.7 + 0.7 * kk)
		u.ci.draw_texture_rect(Style.glow_tex(), Rect2(c.x - sz, c.y - sz, sz * 2.0, sz * 2.0), false, Color(0.45, 0.40, 0.44, a * 0.8))
	# Warm halos over every candle.
	var flames: Array = sc.flames
	for i in flames.size():
		var fp: Vector2 = flames[i]
		var r: float = (15.0 if i % 3 != 0 else 11.0) * k
		var a2: float = 0.22 + 0.13 * sin(t * 8.0 + i * 2.7) + 0.07 * sin(t * 19.0 + i)
		var c2 := pos + fp * k
		u.ci.draw_texture_rect(Style.glow_tex(), Rect2(c2.x - r, c2.y - r, r * 2.0, r * 2.0), false, Color(1.0, 0.59, 0.24, clampf(a2, 0.0, 0.55)))
	# The red ember of the censer.
	var er := 18.0 * k
	var ec := pos + ember * k
	u.ci.draw_texture_rect(Style.glow_tex(), Rect2(ec.x - er, ec.y - er, er * 2.0, er * 2.0), false, Color(1.0, 0.43, 0.16, clampf(0.28 + 0.14 * sin(t * 1.7), 0.0, 0.6)))
	# Rising sparks.
	var px := maxf(1.0, round(k * 0.6))
	for e in m._embers:
		if not bool(e.get("on", false)):
			continue
		var ke: float = float(e.t) / float(e.life)
		if ke >= 1.0:
			continue
		var ax2: float = float(e.x) + float(e.d) * ke + sin(t * 2.0 + float(e.d)) * 2.0
		var ay2: float = float(e.y) - ke * 46.0
		var c3 := pos + Vector2(ax2, ay2) * k
		var col := Color("#ffd08a") if ke < 0.4 else Color("#d84a1b")
		col.a = clampf(1.0 - ke, 0.0, 1.0)
		u.ci.draw_rect(Rect2(round(c3.x), round(c3.y), px, px), col, true)


static func _option(u: UIKit, m, id: String, x: float, y: float, label: String) -> float:
	var fb := Fonts.body()
	u.choice(id, Vector2(x + 14.0, y), label, fb, 10, true, str(m.focus_id) == id, Style.DUST)
	return 14.0 + Style.text_w(fb, label, 10) + 4.0


static func draw_title(u: UIKit, m) -> void:
	if str(m.title_panel) == "how":
		PanelUI.draw_how(u, "panel_back", str(m.focus_id))
		return
	if str(m.title_panel) == "scores":
		PanelUI.draw_scores(u, "panel_back", str(m.focus_id))
		return
	draw_art(u, m)
	var fb := Fonts.body()
	var fh := Fonts.head()
	var ft := Fonts.title()
	var x := maxf(30.0, round(u.vp.x * 0.055))
	var y := maxf(18.0, round((u.vp.y - 300.0) * 0.5))
	# The name, rubricated like a chapter opening.
	u.rubric(ft, Vector2(x, y), "Marrow", 42, Style.BONE)
	u.rubric(ft, Vector2(x, y + 35.0), "Vespers", 42, Style.BONE)
	# Tagline.
	Style.wrapped(u.ci, fb, Vector2(x + 2.0, y + 88.0), Loc.t("tagline"), 9, Style.DUST, 300.0, 2, 0, true)
	# Begin: the first and brightest choice.
	u.choice("title_begin", Vector2(x + 16.0, y + 136.0), Loc.t("begin"), fh, 24, true, str(m.focus_id) == "title_begin", Style.BONE, 1.5)
	var cy := y + 180.0
	if Save.unlocked > 0:
		var lab := Loc.t("startFrom")
		Style.text(u.ci, fb, Vector2(x + 2.0, cy), lab, 9, Style.DUST)
		var hx := x + 2.0 + Style.text_w(fb, lab, 9) + 16.0
		for i in mini(Save.unlocked + 1, Content.HOURS.size()):
			var nm := Loc.s(Content.HOURS[i].name)
			var w := Style.text_w(fb, nm, 10)
			var id := "title_hour_%d" % i
			var rect := Rect2(hx - 5.0, cy - 4.0, w + 10.0, 20.0)
			var hov := u.hit(id, rect, true)
			var sel: bool = int(m.title_from) == i
			var col := Style.FLAME if sel else (Style.BONE if hov else Style.DUST)
			Style.text(u.ci, fb, Vector2(hx, cy), nm, 10, col)
			hx += w + 16.0
		cy += 26.0
	# Secondary options.
	var ox := x + 2.0
	ox += _option(u, m, "title_how", ox, cy, Loc.t("how")) + 10.0
	if Save.scores.size() > 0:
		ox += _option(u, m, "title_scores", ox, cy, Loc.t("scores")) + 10.0
	ox += _option(u, m, "title_mute", ox, cy, Loc.t("soundOff") if Save.muted else Loc.t("soundOn")) + 10.0
	_option(u, m, "title_lang", ox, cy, "%s: %s" % [Loc.t("lang"), "English" if Loc.lang == "ru" else "Русский"])
