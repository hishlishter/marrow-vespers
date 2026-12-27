class_name CorruptionVeil
extends RefCounted
## Corruption grows in from the edges of sight as dark thorned veins.
## Ported from the web `veil()` generator: the same seed, branch count and
## growth curve, cached by Main until corruption or the screen size changes.


static func build(vp: Vector2, rot: float) -> Dictionary:
	if rot < 25.0 or vp.x < 8.0 or vp.y < 8.0:
		return {"dark": [], "light": []}
	var step := int(ceil((rot - 25.0) / 3.0))
	var rng := Iso.Rng.new(77)
	var w := vp.x
	var h := vp.y
	var count := int(roundf((w + h) / 26.0))
	var dark: Array = []
	var light: Array = []
	for i in count:
		var side := rng.int_range(0, 3)
		var x := 0.0 if side == 0 else (w if side == 1 else rng.range_f(0.0, w))
		var y := 0.0 if side == 2 else (h if side == 3 else rng.range_f(0.0, h))
		var a := 0.0 if side == 0 else (PI if side == 1 else (PI * 0.5 if side == 2 else -PI * 0.5))
		var segs := int(roundf(rng.range_f(3.0, 13.0) * (float(step) / 25.0) * 1.5))
		for k in segs:
			a += rng.range_f(-0.62, 0.62)
			var nx := x + cos(a) * 6.0
			var ny := y + sin(a) * 6.0
			var t := float(k) / float(maxi(1, segs))
			dark.append([Vector2(x, y), Vector2(nx, ny), 5.0 if t < 0.4 else 3.0, Color("#121a16")])
			light.append([Vector2(x, y), Vector2(nx, ny), 2.0 if t < 0.4 else 1.0, Color("#3c5c47") if t < 0.4 else Color("#5d8050")])
			if rng.chance(0.22):
				var q := a + float(rng.pick([-1.0, 1.0])) * 0.9
				light.append([Vector2(nx, ny), Vector2(nx + cos(q) * 9.0, ny + sin(q) * 9.0), 1.0, Color("#5d8050")])
			x = nx
			y = ny
	return {"dark": dark, "light": light}


static func draw(ci: CanvasItem, veins: Dictionary) -> void:
	for seg in veins.get("dark", []):
		ci.draw_line(seg[0], seg[1], seg[3], float(seg[2]), true)
	for seg in veins.get("light", []):
		ci.draw_line(seg[0], seg[1], seg[3], float(seg[2]), true)
