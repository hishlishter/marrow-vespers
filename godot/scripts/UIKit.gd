class_name UIKit
extends RefCounted
## Immediate-mode drawing helpers shared by the title screen, the hub and the
## run interface. One UIKit instance is built for every UI redraw; every button
## registers a hit rectangle under a string id that Main dispatches on click.

const C_BONE_RULE_D := Color("#c8b288")
const C_BONE_RULE_C := Color("#937b58")
const C_BONE_RULE_E := Color("#f0e4c0")
const C_BORDER := Color("#4a3b36")
const C_BORDER_HI := Color("#6a5752")
const C_CARD_BG := Color(0.09, 0.066, 0.075, 0.9)
const C_CARD_ON := Color("#271b1d")
const C_GOLD := Color("#dca645")

var ci: CanvasItem
var vp: Vector2
var t: float
var mouse: Vector2
var hits: Array = []


func _init(ci_: CanvasItem, vp_: Vector2, t_: float, mouse_: Vector2) -> void:
	ci = ci_
	vp = vp_
	t = t_
	mouse = mouse_


# ----------------------------------------------------------------- hit areas

## Registers a clickable rectangle; returns whether the pointer rests on it.
func hit(id: String, rect: Rect2, enabled: bool = true) -> bool:
	if enabled:
		hits.append({"id": id, "r": rect})
	return enabled and rect.has_point(mouse)


func is_hover(rect: Rect2) -> bool:
	return rect.has_point(mouse)


# ------------------------------------------------------------------- sprites

func icon_fit(name: String, center: Vector2, fit: float, mod: Color = Color.WHITE) -> Vector2:
	var inf: Dictionary = Atlas.info(name)
	if inf.is_empty():
		return Vector2.ZERO
	var w := float(inf.w)
	var h := float(inf.h)
	var k := fit / maxf(1.0, maxf(w, h))
	return icon(name, center, k, mod)


func icon(name: String, center: Vector2, k: float = 1.0, mod: Color = Color.WHITE) -> Vector2:
	var inf: Dictionary = Atlas.info(name)
	if inf.is_empty():
		return Vector2.ZERO
	var w := float(inf.w)
	var h := float(inf.h)
	return icon_tl(name, center - Vector2(w, h) * k * 0.5, k, mod)


func icon_tl(name: String, tl: Vector2, k: float = 1.0, mod: Color = Color.WHITE) -> Vector2:
	var inf: Dictionary = Atlas.info(name)
	if inf.is_empty():
		return Vector2.ZERO
	var tex: Texture2D = inf.tex
	var src: Rect2 = inf.rect
	var w := float(inf.w) * k
	var h := float(inf.h) * k
	ci.draw_texture_rect_region(tex, Rect2(tl.x, tl.y, w, h), src, mod)
	return Vector2(w, h)


## Draws the bottom `frac` of a sprite (used for the corruption spine gauge).
func icon_clip_v(name: String, tl: Vector2, k: float, frac: float, mod: Color = Color.WHITE) -> void:
	if frac <= 0.0:
		return
	var inf: Dictionary = Atlas.info(name)
	if inf.is_empty():
		return
	var tex: Texture2D = inf.tex
	var src: Rect2 = inf.rect
	var w := float(inf.w)
	var h := float(inf.h)
	var vis_h := h * clampf(frac, 0.0, 1.0)
	var sub := Rect2(src.position.x, src.position.y + h - vis_h, src.size.x, vis_h)
	ci.draw_texture_rect_region(tex, Rect2(tl.x, tl.y + (h - vis_h) * k, w * k, vis_h * k), sub, mod)


func flame_frame(delay: float = 0.0) -> int:
	# Three frames of 0.14 s each, matching the web strip animation.
	var ph := fposmod(t + delay, 0.42)
	return int(clampf(ph / 0.14, 0.0, 2.999))


func flame_tl(tl: Vector2, k: float = 1.0, delay: float = 0.0, mod: Color = Color.WHITE) -> void:
	icon_tl("flame%d" % flame_frame(delay), tl, k, mod)


func flame_c(center: Vector2, k: float = 1.0, delay: float = 0.0, mod: Color = Color.WHITE) -> void:
	flame_tl(center - Vector2(3.5, 5.0) * k, k, delay, mod)


# --------------------------------------------------------------------- text

## Draws a heading whose first letter is rubricated (painted red).
func rubric(font: Font, pos: Vector2, s: String, size: int, col: Color = Style.BONE, align: int = 0, first_col: Color = Style.RUBRIC, outline: bool = true) -> float:
	if s == "":
		return 0.0
	var w_all := Style.text_w(font, s, size)
	var x := pos.x
	if align == 1:
		x -= w_all * 0.5
	elif align == 2:
		x -= w_all
	var c0 := s.substr(0, 1)
	Style.text(ci, font, Vector2(x, pos.y), c0, size, first_col, 0, outline)
	if s.length() > 1:
		var w1 := Style.text_w(font, c0, size)
		Style.text(ci, font, Vector2(x + w1, pos.y), s.substr(1), size, col, 0, outline)
	return w_all


## Shrinks a font size until the string fits max_w.
func fit_size(font: Font, s: String, base_size: int, max_w: float, min_size: int = 14) -> int:
	if s == "":
		return base_size
	var w := Style.text_w(font, s, base_size)
	if w <= max_w:
		return base_size
	return maxi(min_size, int(floor(float(base_size) * max_w / w)))


## Wraps "Label: body" and paints the leading label in its own colour.
func wrapped_inline(font: Font, pos: Vector2, label: String, label_col: Color, body: String, body_col: Color, size: int, max_w: float, spacing: int = 1) -> float:
	var lead := label + ": "
	var full := lead + body
	var lines := Style.wrap_lines(font, full, size, max_w)
	var lh := Style.line_h(font, size, spacing)
	var y := pos.y
	for i in lines.size():
		var ln := str(lines[i])
		if i == 0 and ln.begins_with(lead):
			var lw := Style.text_w(font, lead, size)
			Style.text(ci, font, Vector2(pos.x, y), lead, size, label_col)
			Style.text(ci, font, Vector2(pos.x + lw, y), ln.substr(lead.length()), size, body_col)
		else:
			Style.text(ci, font, Vector2(pos.x, y), ln, size, body_col)
		y += lh
	return y - pos.y


func fmt_num(n: int) -> String:
	var neg := n < 0
	var digits := str(absi(n))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = (" " if Loc.lang == "ru" else ",") + out
	return ("-" if neg else "") + out


func numeral(i: int) -> String:
	if i >= 0 and i < Content.NUMERALS.size():
		return str(Content.NUMERALS[i])
	return str(i + 1)


# ------------------------------------------------------------- ornaments

func scrim(a: float) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(Style.INK.r, Style.INK.g, Style.INK.b, a), true)


func _cap_rect(x0: float, x1: float, y: float, flip: bool) -> void:
	if flip:
		ci.draw_rect(Rect2(x1 - x0, y, x0, 1.0), Color.WHITE, true)
	else:
		ci.draw_rect(Rect2(x0, y, x1 - x0, 1.0), Color.WHITE, true)


## A bone-coloured ornamental rule with carved end caps.
func bone_rule(x0: float, x1: float, y: float) -> void:
	var l := x0 + 8.0
	var r := x1 - 8.0
	if r > l:
		ci.draw_rect(Rect2(l, y + 3.0, r - l, 1.0), C_BONE_RULE_E, true)
		ci.draw_rect(Rect2(l, y + 4.0, r - l, 1.0), C_BONE_RULE_D, true)
		ci.draw_rect(Rect2(l, y + 5.0, r - l, 1.0), C_BONE_RULE_C, true)
	_bone_cap(x0, y, false)
	_bone_cap(x1 - 9.0, y, true)


func _bone_cap(x: float, y: float, flip: bool) -> void:
	# Rows: [dx0, dx1, dy, colour] for a left-hand cap; mirrored for the right.
	var rows := [
		[1.0, 6.0, 1.0, C_BONE_RULE_E], [0.0, 8.0, 2.0, C_BONE_RULE_E],
		[0.0, 9.0, 3.0, C_BONE_RULE_D], [0.0, 9.0, 4.0, C_BONE_RULE_D],
		[0.0, 8.0, 5.0, C_BONE_RULE_C], [1.0, 6.0, 6.0, C_BONE_RULE_C],
	]
	for r in rows:
		var a := float(r[0])
		var b := float(r[1])
		if flip:
			ci.draw_rect(Rect2(x + 9.0 - b, y + float(r[2]), b - a, 1.0), r[3], true)
		else:
			ci.draw_rect(Rect2(x + a, y + float(r[2]), b - a, 1.0), r[3], true)
	# Little highlight notch.
	if flip:
		ci.draw_rect(Rect2(x + 7.0, y + 3.0, 1.0, 2.0), C_BONE_RULE_E, true)
	else:
		ci.draw_rect(Rect2(x + 1.0, y + 3.0, 1.0, 2.0), C_BONE_RULE_E, true)


## Boss health: red marrow inside a long bone.
func bone_bar(x0: float, x1: float, y: float, frac: float) -> void:
	var l := x0 + 9.0
	var r := x1 - 9.0
	if r > l:
		ci.draw_rect(Rect2(l, y + 3.0, r - l, 1.0), C_BONE_RULE_D, true)
		ci.draw_rect(Rect2(l, y + 4.0, r - l, 1.0), C_BONE_RULE_E, true)
		ci.draw_rect(Rect2(l, y + 5.0, r - l, 4.0), Color("#1c1416"), true)
		ci.draw_rect(Rect2(l, y + 9.0, r - l, 1.0), C_BONE_RULE_D, true)
		ci.draw_rect(Rect2(l, y + 10.0, r - l, 1.0), C_BONE_RULE_C, true)
		var f := clampf(frac, 0.0, 1.0)
		var fw := roundf((r - l) * f)
		if fw > 0.0:
			ci.draw_rect(Rect2(l, y + 5.0, fw, 1.0), Color("#e5573a"), true)
			ci.draw_rect(Rect2(l, y + 6.0, fw, 2.0), Color("#b32a2b"), true)
			ci.draw_rect(Rect2(l, y + 8.0, fw, 1.0), Color("#73171f"), true)
	_bar_cap(x0, y, false)
	_bar_cap(x1 - 9.0, y, true)


func _bar_cap(x: float, y: float, flip: bool) -> void:
	# Two lobes (top and bottom) joined to the shaft, 9 px wide.
	var rows := [
		[2.0, 7.0, 1.0, C_BONE_RULE_D], [0.0, 9.0, 2.0, C_BONE_RULE_D],
		[1.0, 4.0, 2.0, C_BONE_RULE_E], [0.0, 9.0, 3.0, C_BONE_RULE_D],
		[1.0, 7.0, 4.0, C_BONE_RULE_C],
		[0.0, 9.0, 7.0, C_BONE_RULE_C], [0.0, 9.0, 8.0, C_BONE_RULE_D],
		[2.0, 7.0, 9.0, C_BONE_RULE_D], [1.0, 6.0, 10.0, C_BONE_RULE_C],
	]
	for r in rows:
		var a := float(r[0])
		var b := float(r[1])
		if flip:
			ci.draw_rect(Rect2(x + 9.0 - b, y + float(r[2]), b - a, 1.0), r[3], true)
		else:
			ci.draw_rect(Rect2(x + a, y + float(r[2]), b - a, 1.0), r[3], true)


# ----------------------------------------------------------------- buttons

## A "choice" line: hidden wick flame that appears on hover/focus.
## pos is the top-left of the text box (or anchored per align: 1 centre, 2 right).
func choice(id: String, pos: Vector2, label: String, font: Font, size: int, enabled: bool, focused: bool, base_col: Color = Style.DUST, wick_k: float = 1.0, align: int = 0, outline: bool = true) -> bool:
	var w := Style.text_w(font, label, size)
	var lh := Style.line_h(font, size, 0)
	var x0 := pos.x
	if align == 1:
		x0 -= w * 0.5
	elif align == 2:
		x0 -= w
	var rect := Rect2(x0 - 14.0, pos.y - 4.0, w + 18.0, float(lh) + 8.0)
	var hov := hit(id, rect, enabled)
	var on := enabled and (focused or hov)
	var col := base_col
	if not enabled:
		col = Style.with_alpha(base_col, 0.45)
	elif on:
		col = Style.BONE
	if on:
		flame_c(Vector2(x0 - 8.0, pos.y + float(lh) * 0.5), wick_k)
	Style.text(ci, font, Vector2(x0, pos.y), label, size, col, 0, outline)
	return hov


## Draws a keyboard key cap; returns its width.
func key_cap(tl: Vector2, label: String, font: Font, size: int, col: Color = Style.BONE) -> float:
	var tw := Style.text_w(font, label, size)
	var w := maxf(24.0, tw + 12.0)
	var h := 17.0
	ci.draw_rect(Rect2(tl.x, tl.y, w, h), Style.SOOT, true)
	ci.draw_rect(Rect2(tl.x, tl.y, w, 1.0), Color("#6f5d4c"), true)
	ci.draw_rect(Rect2(tl.x, tl.y, 1.0, h), Color("#6f5d4c"), true)
	ci.draw_rect(Rect2(tl.x + w - 1.0, tl.y, 1.0, h), Color("#6f5d4c"), true)
	ci.draw_rect(Rect2(tl.x, tl.y + h - 2.0, w, 2.0), Color("#4a3b36"), true)
	Style.text(ci, font, Vector2(tl.x + w * 0.5, tl.y + 2.0), label, size, col, 1, false)
	return w


## Centres the card body background and border; returns nothing.
func card_box(rect: Rect2, on: bool, hovered: bool, enabled: bool = true) -> void:
	var bg := C_CARD_ON if on else (Color(0.115, 0.085, 0.095, 0.94) if (hovered and enabled) else C_CARD_BG)
	ci.draw_rect(rect, bg, true)
	var border := Style.FLAME if on else (C_BORDER_HI if (hovered and enabled) else Color("#3d2e2d"))
	var w := 2.0 if on else 1.5
	Style.draw_cut_rect(ci, rect, border, false, w)
