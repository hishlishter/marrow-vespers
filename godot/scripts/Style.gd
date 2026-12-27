class_name Style
extends RefCounted
## Shared palette and small immediate-mode drawing helpers for the HUD,
## the title screen and every panel. All coordinates are virtual-screen pixels
## (base viewport 640x360).

const INK := Color("#0b0809")
const SOOT := Color("#1b1416")
const BONE := Color("#efe3c0")
const DUST := Color("#b3a188")
const RUBRIC := Color("#d3392f")
const FLAME := Color("#ffb14a")
const GOLD := Color("#dca645")
const ROT := Color("#a9c865")
const DIMTEXT := Color("#7d6f60")
const PANEL_BG := Color(0.075, 0.055, 0.06, 0.93)
const PANEL_BORDER := Color(0.86, 0.65, 0.27, 0.34)

static var _glow_tex: Texture2D = null


static func glow_tex() -> Texture2D:
	if _glow_tex != null:
		return _glow_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2((x + 0.5) / n * 2.0 - 1.0, (y + 0.5) / n * 2.0 - 1.0).length()
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a = pow(a, 1.6)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex


static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


static func mix(a: Color, b: Color, k: float) -> Color:
	return Color(lerpf(a.r, b.r, k), lerpf(a.g, b.g, k), lerpf(a.b, b.b, k), lerpf(a.a, b.a, k))


## Draws text with pos as the top-left of the text box (or centre/right when aligned).
## align: 0 left, 1 centre, 2 right. Returns the width drawn.
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col: Color, align: int = 0, outline: bool = true, outline_col: Color = INK) -> float:
	if s == "":
		return 0.0
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x
	if align == 1:
		x -= w * 0.5
	elif align == 2:
		x -= w
	var y := pos.y + font.get_ascent(size)
	if outline:
		var oc := Color(outline_col.r, outline_col.g, outline_col.b, 0.85)
		for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(0, 1), Vector2(1, 1)]:
			ci.draw_string(font, Vector2(round(x + off.x), round(y + off.y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, oc)
	ci.draw_string(font, Vector2(round(x), round(y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


static func text_w(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func line_h(font: Font, size: int, spacing: int = 3) -> int:
	return int(ceil(font.get_height(size))) + spacing


## Word-wraps text to max_w and draws it; returns the height used.
static func wrapped(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col: Color, max_w: float, spacing: int = 3, align: int = 0, outline: bool = false) -> float:
	var lines := wrap_lines(font, s, size, max_w)
	var lh := line_h(font, size, spacing)
	var y := pos.y
	for ln in lines:
		var x := pos.x
		if align == 1:
			x = pos.x + max_w * 0.5
		elif align == 2:
			x = pos.x + max_w
		text(ci, font, Vector2(x, y), ln, size, col, align, outline)
		y += lh
	return y - pos.y


static func wrap_lines(font: Font, s: String, size: int, max_w: float) -> Array:
	var out: Array = []
	for para in s.split("\n"):
		var words := para.split(" ")
		var cur := ""
		for word in words:
			var trial := word if cur == "" else cur + " " + word
			if text_w(font, trial, size) <= max_w or cur == "":
				cur = trial
			else:
				out.append(cur)
				cur = word
		out.append(cur)
	return out


## Height that wrapped() would use.
static func wrapped_h(font: Font, s: String, size: int, max_w: float, spacing: int = 3) -> float:
	var lines := wrap_lines(font, s, size, max_w)
	return lines.size() * line_h(font, size, spacing)


static func panel(ci: CanvasItem, rect: Rect2, bg: Color = PANEL_BG, border: Color = PANEL_BORDER, radius: int = 3) -> void:
	# Outer dark edge, panel body, then a hairline border with rivets.
	ci.draw_rect(rect.grow(2.0), Color(0, 0, 0, 0.55), true)
	draw_cut_rect(ci, rect, bg)
	draw_cut_rect(ci, rect, border, false, 1.0)
	# Corner studs.
	for c in [rect.position + Vector2(6, 6), Vector2(rect.end.x - 6, rect.position.y + 6), Vector2(rect.position.x + 6, rect.end.y - 6), rect.end - Vector2(6, 6)]:
		ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), with_alpha(border, 0.9), true)


## A rectangle with its four corners cut by 3 px — reads as carved stone.
static func draw_cut_rect(ci: CanvasItem, rect: Rect2, col: Color, filled: bool = true, width: float = 1.0) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var k := 3.0
	var pts := PackedVector2Array([
		Vector2(x0 + k, y0), Vector2(x1 - k, y0), Vector2(x1, y0 + k), Vector2(x1, y1 - k),
		Vector2(x1 - k, y1), Vector2(x0 + k, y1), Vector2(x0, y1 - k), Vector2(x0, y0 + k),
	])
	if filled:
		ci.draw_colored_polygon(pts, col)
	else:
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, col, width)


static func hline(ci: CanvasItem, x0: float, x1: float, y: float, col: Color, width: float = 1.0) -> void:
	ci.draw_rect(Rect2(x0, y, x1 - x0, width), col, true)


static func bar(ci: CanvasItem, rect: Rect2, frac: float, col: Color, bg: Color = Color(0.16, 0.11, 0.12, 0.95)) -> void:
	ci.draw_rect(rect.grow(1.0), INK, true)
	ci.draw_rect(rect, bg, true)
	var f := clampf(frac, 0.0, 1.0)
	if f > 0.0:
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, round(rect.size.x * f), rect.size.y), col, true)
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, round(rect.size.x * f), 1.0), with_alpha(Color.WHITE, 0.25), true)


static func scrim(ci: CanvasItem, size: Vector2, alpha: float = 0.72) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0.043, 0.031, 0.035, alpha), true)


static func sprite(ci: CanvasItem, name: String, pos: Vector2, flip: bool = false, mod: Color = Color.WHITE, scale_f: float = 1.0, rot: float = 0.0) -> bool:
	var inf := Atlas.info(name)
	if inf.is_empty():
		return false
	var tex: Texture2D = inf.tex
	var w: float = float(inf.w) * scale_f
	var h: float = float(inf.h) * scale_f
	var ax: float = float(inf.ax) * scale_f
	var ay: float = float(inf.ay) * scale_f
	# Pivot at 'pos'; flip mirrors around the pivot.
	var rect := Rect2(0, 0, w, h)
	if flip:
		rect = Rect2(-w, 0, w, h)
	if rot != 0.0:
		ci.draw_set_transform(pos, rot, Vector2.ONE)
		ci.draw_texture_rect_region(tex, Rect2(-ax, -ay, w, h), inf.rect, mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		ci.draw_texture_rect_region(tex, Rect2(pos.x - ax, pos.y - ay, w, h), inf.rect, mod)
	return true


## Plain (unflipped) draw with sub-rect offset — used by the world renderer.
static func draw_atlas(ci: CanvasItem, name: String, pivot_screen: Vector2, flip: bool = false, mod: Color = Color.WHITE, tint_flash: float = 0.0, clip_h: float = 0.0) -> bool:
	var inf := Atlas.info(name)
	if inf.is_empty():
		return false
	var tex: Texture2D = inf.tex
	var w := float(inf.w)
	var h := float(inf.h)
	var ax := float(inf.ax)
	var ay := float(inf.ay)
	var src: Rect2 = inf.rect
	var dst := Rect2(pivot_screen.x - ax, pivot_screen.y - ay, w, h)
	if flip:
		# Mirror around the pivot: the drawn rectangle keeps its place relative to the pivot.
		dst = Rect2(pivot_screen.x - (w - ax), pivot_screen.y - ay, w, h)
	if clip_h > 0.0 and clip_h < h:
		# Reveal only the lower part (rising from the floor): crop top of sprite.
		var cut := h - clip_h
		dst = Rect2(dst.position.x, dst.position.y + cut, w, clip_h)
		src = Rect2(src.position.x, src.position.y + cut, src.size.x, clip_h)
	var col := mod
	if tint_flash > 0.0:
		col = Color(lerpf(mod.r, 1.6, tint_flash), lerpf(mod.g, 1.5, tint_flash), lerpf(mod.b, 1.5, tint_flash), mod.a)
	ci.draw_texture_rect_region(tex, dst, src, col)
	return true
