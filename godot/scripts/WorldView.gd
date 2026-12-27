class_name WorldView
extends Node2D
## Draws the isometric world (floor, walls, stone, candles, monk, foes, shots,
## hazards and effects) and the additive light layer on top of it.
## The node itself is the camera stage: its position is -cam (+ shake).

const VIEW := Vector2(640.0, 360.0)
const RISE := 6.0
const TREAD := 10.0
const DOOR_HINTS := {"relic": "rosary_s", "chapel": "marrow_s", "warden": "clapper_s", "boss": "mitre", "basement": "rosary_s"}
const BEYOND_COL := {
	"relic": Color(1.0, 0.74, 0.30), "chapel": Color(0.8, 0.88, 1.0),
	"warden": Color(1.0, 0.20, 0.14), "boss": Color(1.0, 0.20, 0.14),
	"basement": Color(0.82, 0.72, 0.52),
}

var main = null
var scene_kind := "title"

var _canvas: Node2D
var _lights: Node2D
var _floor_room: RoomData = null
var _tiles: Array = []
var _tile_map: Dictionary = {}
var _motes: Array = []


func setup(main_ref) -> void:
	main = main_ref
	_canvas = Node2D.new()
	_canvas.name = "Canvas"
	_canvas.modulate = Color(0.9, 0.86, 0.94)
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)
	_lights = Node2D.new()
	_lights.name = "Lights"
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lights.material = mat
	_lights.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_lights.draw.connect(_draw_lights)
	add_child(_lights)
	var mr := Iso.Rng.new(0x5EED)
	for i in 46:
		_motes.append({
			"x": mr.next(), "y": mr.next(), "z": mr.range_f(0.0, 96.0),
			"s": mr.range_f(3.0, 9.0), "p": mr.range_f(0.0, 9.0),
		})


func refresh() -> void:
	if _canvas != null:
		_canvas.queue_redraw()
		_lights.queue_redraw()


# ------------------------------------------------------------------- helpers

func _p(x: float, y: float, z: float = 0.0) -> Vector2:
	return Vector2((x - y) * Iso.C, (x + y) * Iso.C * 0.5 - z)


func _hp(room: RoomData) -> float:
	return room.h


func _theme(room: RoomData) -> Dictionary:
	return Content.theme_for(main.game.hour if scene_kind == "run" else 0, scene_kind == "hub")


func _hash01(i: int, j: int, salt: int = 0) -> float:
	var n := (i * 374761393 + j * 668265263 + salt * 1274126177) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177 & 0x7FFFFFFF
	return float(n & 0xFFFF) / 65535.0


func _ellipse_pts(c: Vector2, rx: float, ry: float, n: int = 26, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var closed := absf(a1 - a0) >= TAU - 0.001
	var count := n if closed else n + 1
	for i in count:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _ring(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, width: float = 2.0, n: int = 26) -> void:
	if rx <= 0.5:
		return
	var pts := _ellipse_pts(c, rx, ry, n)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, width)


func _soft(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	ci.draw_texture_rect(Style.glow_tex(), Rect2(c.x - rx, c.y - ry, rx * 2.0, ry * 2.0), false, col)


func _flick(c: Dictionary, t: float) -> float:
	var sd: float = float(c.seed)
	var f := 0.86 + 0.10 * sin(t * 11.0 + sd) + 0.05 * sin(t * 23.7 + sd * 1.7)
	if float(c.get("delay", 0.0)) > 0.0:
		f *= 1.0
	return clampf(f, 0.6, 1.1)


## Picks the live scene state for drawing.
func _state() -> Dictionary:
	if scene_kind == "hub":
		return {"room": main.hub.room, "player": main.hub.player, "cam": main.hub.cam, "game": null, "hub": main.hub}
	return {"room": main.game.room, "player": main.game.player, "cam": main.game.cam, "game": main.game, "hub": null}


# ------------------------------------------------------------- floor and walls

func _build_tiles(room: RoomData, amb: Color) -> void:
	_tiles.clear()
	_tile_map.clear()
	var step := 36.0
	var nx := int(ceil(room.w / step))
	var ny := int(ceil(room.h / step))
	for j in ny:
		for i in nx:
			var x0 := i * step
			var y0 := j * step
			var x1 := minf(room.w, x0 + step)
			var y1 := minf(room.h, y0 + step)
			if room.is_cave:
				var inside := room.cave_contains((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0)
				if not inside:
					for corner in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]:
						if room.cave_contains(corner.x, corner.y, 0.0):
							inside = true
							break
				if not inside:
					continue
			var h := _hash01(i, j, 3)
			var shade := (h - 0.5) * 0.035
			if (i + j) % 2 == 0:
				shade += 0.012
			var c := Color(0.185 + shade, 0.155 + shade, 0.175 + shade * 0.9).lerp(amb, 0.26)
			if room.is_cave:
				c = c.lerp(Color(0.12, 0.105, 0.14), 0.22)
			var poly := PackedVector2Array([_p(x0, y0), _p(x1, y0), _p(x1, y1), _p(x0, y1)])
			_tiles.append([poly, c, i, j])
			_tile_map["%d,%d" % [i, j]] = true


func _draw_floor(ci: CanvasItem, room: RoomData, amb: Color, th: Dictionary, t: float) -> void:
	if _floor_room != room or _tiles.is_empty():
		_floor_room = room
		_build_tiles(room, amb)
	var w := room.w
	var h := room.h
	# The void under the slab: a soft dark pool and the slab's thickness.
	_soft(ci, _p(w * 0.5, h * 0.5, -30.0), w * 0.95, h * 0.62, Color(0, 0, 0, 0.5))
	# Tiles. Cave tiles are omitted outside the tunnel/chamber union.
	for tile in _tiles:
		ci.draw_colored_polygon(tile[0], tile[1])
	var deep := 30.0
	var dark := Color(0.075, 0.06, 0.07, 0.98)
	var edge_col := Color(0.42, 0.36, 0.36, 0.5).lerp(amb, 0.3)
	if room.is_cave:
		_draw_cave_floor_edges(ci, room, deep, dark, edge_col)
	else:
		# Slab edges (south-east faces): give the floor weight.
		ci.draw_colored_polygon(PackedVector2Array([_p(w, 0.0), _p(w, h), _p(w, h, -deep), _p(w, 0.0, -deep)]), dark)
		ci.draw_colored_polygon(PackedVector2Array([_p(0.0, h), _p(w, h), _p(w, h, -deep), _p(0.0, h, -deep)]), dark.darkened(0.12))
		ci.draw_line(_p(w, 0.0), _p(w, h), edge_col, 1.5)
		ci.draw_line(_p(0.0, h), _p(w, h), edge_col.lightened(0.15), 1.5)
	# Tile seams (iso grid every 36 world units).
	var seam := Color(0.05, 0.04, 0.05, 0.28)
	if room.is_cave:
		for tile in _tiles:
			var poly: PackedVector2Array = tile[0]
			var loop := poly.duplicate()
			loop.append(poly[0])
			ci.draw_polyline(loop, seam, 1.0)
	else:
		var step := 36.0
		var nx := int(ceil(w / step))
		var ny := int(ceil(h / step))
		for i in range(1, nx):
			ci.draw_line(_p(i * step, 0.0), _p(i * step, h), seam, 1.0)
		for j in range(1, ny):
			ci.draw_line(_p(0.0, j * step), _p(w, j * step), seam, 1.0)
		# Vignette-ish inner shade along the far walls (keeps the middle readable).
		ci.draw_colored_polygon(PackedVector2Array([_p(0.0, 0.0), _p(w, 0.0), _p(w, 14.0), _p(0.0, 14.0)]), Color(0, 0, 0, 0.22))
		ci.draw_colored_polygon(PackedVector2Array([_p(0.0, 0.0), _p(14.0, 0.0), _p(14.0, h), _p(0.0, h)]), Color(0, 0, 0, 0.22))


func _has_tile(i: int, j: int) -> bool:
	return _tile_map.has("%d,%d" % [i, j])


func _draw_cave_floor_edges(ci: CanvasItem, room: RoomData, deep: float, dark: Color, edge_col: Color) -> void:
	var step := 36.0
	for tile in _tiles:
		var i := int(tile[2])
		var j := int(tile[3])
		var x0 := i * step
		var y0 := j * step
		var x1 := minf(room.w, x0 + step)
		var y1 := minf(room.h, y0 + step)
		if not _has_tile(i + 1, j):
			ci.draw_colored_polygon(PackedVector2Array([_p(x1, y0), _p(x1, y1), _p(x1, y1, -deep), _p(x1, y0, -deep)]), dark)
			ci.draw_line(_p(x1, y0), _p(x1, y1), edge_col, 1.3)
		if not _has_tile(i, j + 1):
			ci.draw_colored_polygon(PackedVector2Array([_p(x0, y1), _p(x1, y1), _p(x1, y1, -deep), _p(x0, y1, -deep)]), dark.darkened(0.12))
			ci.draw_line(_p(x0, y1), _p(x1, y1), edge_col.lightened(0.12), 1.3)
		if not _has_tile(i - 1, j):
			ci.draw_line(_p(x0, y0), _p(x0, y1), edge_col.darkened(0.15), 1.2)
		if not _has_tile(i, j - 1):
			ci.draw_line(_p(x0, y0), _p(x1, y0), edge_col.darkened(0.15), 1.2)


func _draw_dais(ci: CanvasItem, room: RoomData, amb: Color) -> void:
	for d in room.dais:
		var steps: int = int(d.steps)
		for k in range(steps - 1, -1, -1):
			var inset: float = float(k) * TREAD + 14.0
			var x0: float = float(d.u0) * Iso.AX + inset
			var y0: float = float(d.v0) * Iso.AX + inset
			var x1: float = float(d.u1) * Iso.AX - inset
			var y1: float = float(d.v1) * Iso.AX - inset
			if x1 - x0 < 20.0 or y1 - y0 < 20.0:
				continue
			var z := float(k + 1) * RISE
			var top := Color(0.25, 0.21, 0.23).lerp(amb, 0.3).lightened(0.04 + 0.03 * k)
			var side_a := Color(0.10, 0.08, 0.10, 0.95)
			var side_b := Color(0.085, 0.07, 0.09, 0.95)
			# Skirt: visible south (y=y1) and east (x=x1) faces.
			ci.draw_colored_polygon(PackedVector2Array([_p(x1, y0, z), _p(x1, y1, z), _p(x1, y1, 0.0), _p(x1, y0, 0.0)]), side_a)
			ci.draw_colored_polygon(PackedVector2Array([_p(x0, y1, z), _p(x1, y1, z), _p(x1, y1, 0.0), _p(x0, y1, 0.0)]), side_b)
			ci.draw_colored_polygon(PackedVector2Array([_p(x0, y0, z), _p(x1, y0, z), _p(x1, y1, z), _p(x0, y1, z)]), top)
			# Rim light on the top edge.
			ci.draw_line(_p(x0, y1, z), _p(x1, y1, z), Color(0.7, 0.6, 0.58, 0.25), 1.0)
			ci.draw_line(_p(x1, y0, z), _p(x1, y1, z), Color(0.6, 0.52, 0.55, 0.18), 1.0)


func _draw_pools(ci: CanvasItem, room: RoomData, t: float) -> void:
	for q in room.pools:
		var c := _p(float(q.x), float(q.y))
		var r: float = float(q.r)
		var sd: float = float(q.seed)
		var pulse := 0.5 + 0.5 * sin(t * 1.7 + sd)
		ci.draw_colored_polygon(_ellipse_pts(c, r + 4.0, (r + 4.0) * 0.5, 22), Color(0.05, 0.06, 0.05, 0.85))
		ci.draw_colored_polygon(_ellipse_pts(c, r, r * 0.5, 22), Color(0.16, 0.24, 0.12, 0.88).lerp(Color(0.3, 0.42, 0.16, 0.9), pulse * 0.35))
		ci.draw_colored_polygon(_ellipse_pts(c + Vector2(-r * 0.2, -r * 0.06), r * 0.45, r * 0.2, 16), Color(0.5, 0.7, 0.3, 0.14 + 0.1 * pulse))
		for k in 3:
			var ph := fmod(t * 0.7 + sd + k * 0.37, 1.0)
			ci.draw_circle(c + Vector2(sin(sd + k * 2.1 + t) * r * 0.45, -6.0 - ph * 10.0), 1.6, Color(0.7, 0.86, 0.45, 0.5 * (1.0 - ph)))


func _wall_poly(along_north: bool, a0: float, a1: float, z0: float, z1: float) -> PackedVector2Array:
	# A vertical quad on the north wall (y=0, varying x) or west wall (x=0, varying y).
	if along_north:
		return PackedVector2Array([_p(a0, 0.0, z0), _p(a1, 0.0, z0), _p(a1, 0.0, z1), _p(a0, 0.0, z1)])
	return PackedVector2Array([_p(0.0, a0, z0), _p(0.0, a1, z0), _p(0.0, a1, z1), _p(0.0, a0, z1)])


func _draw_cave_walls(ci: CanvasItem, room: RoomData, amb: Color, th: Dictionary, t: float) -> void:
	var step := 36.0
	var rock := Color(0.16, 0.125, 0.15).lerp(amb, 0.24)
	var rock_dark := Color(0.065, 0.05, 0.065, 0.98)
	var rim := Color(0.38, 0.30, 0.31, 0.65).lerp(amb, 0.25)
	# Each missing neighbour is a cave wall. North/west faces are tall enough
	# to read as a cavern; south/east faces stay low so the room remains legible.
	for tile in _tiles:
		var i := int(tile[2])
		var j := int(tile[3])
		var x0 := i * step
		var y0 := j * step
		var x1 := minf(room.w, x0 + step)
		var y1 := minf(room.h, y0 + step)
		var edges: Array = [
			{"a": _p(x0, y0), "b": _p(x1, y0), "missing": not _has_tile(i, j - 1), "tall": true},
			{"a": _p(x0, y0), "b": _p(x0, y1), "missing": not _has_tile(i - 1, j), "tall": true},
			{"a": _p(x0, y1), "b": _p(x1, y1), "missing": not _has_tile(i, j + 1), "tall": false},
			{"a": _p(x1, y0), "b": _p(x1, y1), "missing": not _has_tile(i + 1, j), "tall": false},
		]
		for edge in edges:
			if not bool(edge.missing):
				continue
			var a: Vector2 = edge.a
			var b: Vector2 = edge.b
			var tall := bool(edge.tall)
			for k in 2:
				var p0 := a.lerp(b, float(k) * 0.5)
				var p1 := a.lerp(b, float(k + 1) * 0.5)
				var variation := _hash01(i * 7 + k, j * 11 + k, 17)
				var wall_h := (room.wall * (0.82 + variation * 0.25)) if tall else (24.0 + variation * 15.0)
				var face := rock if tall else rock_dark
				ci.draw_colored_polygon(PackedVector2Array([
					p0, p1, p1 - Vector2(0.0, wall_h), p0 - Vector2(0.0, wall_h),
				]), face)
				ci.draw_line(p0 - Vector2(0.0, wall_h), p1 - Vector2(0.0, wall_h), rim, 1.2)
			ci.draw_line(a, b, rock_dark, 2.0)
	# Loose stone along the rim, kept decorative and non-blocking.
	for r in room.cave_rocks:
		var p := _p(float(r.x), float(r.y))
		var rr := float(r.r)
		ci.draw_colored_polygon(PackedVector2Array([
			p + Vector2(-rr, 2), p + Vector2(-rr * 0.5, -rr * 0.8),
			p + Vector2(rr * 0.4, -rr), p + Vector2(rr, 2),
		]), rock_dark)
		ci.draw_line(p + Vector2(-rr * 0.5, -rr * 0.8), p + Vector2(rr * 0.4, -rr), rim, 1.0)
	for d in room.doors:
		if bool(d.get("hidden", false)):
			continue
		_draw_door(ci, room, d, room.wall, th, t, false)


func _draw_walls(ci: CanvasItem, room: RoomData, amb: Color, th: Dictionary, t: float) -> void:
	if room.is_cave:
		_draw_cave_walls(ci, room, amb, th, t)
		return
	var w := room.w
	var h := room.h
	var wall := room.wall
	var is_hub := room.kind == "hub"
	var face_n := Color(0.20, 0.165, 0.185).lerp(amb, 0.36)
	var face_w := Color(0.15, 0.125, 0.145).lerp(amb, 0.34)
	# North wall (y = 0).
	ci.draw_colored_polygon(_wall_poly(true, 0.0, w, 0.0, wall), face_n)
	# West wall (x = 0).
	ci.draw_colored_polygon(_wall_poly(false, 0.0, h, 0.0, wall), face_w)
	# Corner shading.
	ci.draw_colored_polygon(_wall_poly(false, 0.0, 30.0, 0.0, wall), Color(0, 0, 0, 0.22))

	# Courses of masonry.
	var line_n := Color(0, 0, 0, 0.22)
	var z := 22.0
	while z < wall:
		ci.draw_line(_p(0.0, 0.0, z), _p(w, 0.0, z), line_n, 1.0)
		ci.draw_line(_p(0.0, 0.0, z), _p(0.0, h, z), Color(0, 0, 0, 0.26), 1.0)
		z += 22.0
	# Vertical joints, staggered per course.
	var row := 0
	z = 0.0
	while z < wall - 22.0:
		var xoff := 24.0 if row % 2 == 0 else 40.0
		var x := xoff
		while x < w:
			ci.draw_line(_p(x, 0.0, z), _p(x, 0.0, z + 22.0), Color(0, 0, 0, 0.18), 1.0)
			x += 46.0
		var y := xoff + 10.0
		while y < h:
			ci.draw_line(_p(0.0, y, z), _p(0.0, y, z + 22.0), Color(0, 0, 0, 0.2), 1.0)
			y += 46.0
		z += 22.0
		row += 1
	# Pilasters.
	var high := Color(0.26, 0.215, 0.24).lerp(amb, 0.36)
	var cap := Color(0.33, 0.27, 0.28).lerp(amb, 0.3)
	var px := 0.0
	while px <= w + 0.1:
		var x0 := maxf(0.0, px - 7.0)
		var x1 := minf(w, px + 7.0)
		ci.draw_colored_polygon(_wall_poly(true, x0, x1, 0.0, wall - 10.0), high)
		ci.draw_colored_polygon(_wall_poly(true, maxf(0.0, x0 - 3.0), minf(w, x1 + 3.0), wall - 14.0, wall - 4.0), cap)
		ci.draw_colored_polygon(_wall_poly(true, maxf(0.0, x0 - 3.0), minf(w, x1 + 3.0), 0.0, 12.0), cap.darkened(0.15))
		px += 74.0
	var py := 0.0
	while py <= h + 0.1:
		var y0 := maxf(0.0, py - 7.0)
		var y1 := minf(h, py + 7.0)
		ci.draw_colored_polygon(_wall_poly(false, y0, y1, 0.0, wall - 10.0), high.darkened(0.12))
		ci.draw_colored_polygon(_wall_poly(false, maxf(0.0, y0 - 3.0), minf(h, y1 + 3.0), wall - 14.0, wall - 4.0), cap.darkened(0.1))
		ci.draw_colored_polygon(_wall_poly(false, maxf(0.0, y0 - 3.0), minf(h, y1 + 3.0), 0.0, 12.0), cap.darkened(0.22))
		py += 74.0

	# Wall caps: a lit parapet strip.
	_draw_panes(ci, room, amb, th, t)

	# Wall caps: a lit parapet strip.
	var cap_top := Color(0.30, 0.25, 0.27).lerp(amb, 0.4)
	var thick := 16.0
	ci.draw_colored_polygon(PackedVector2Array([_p(0.0, 0.0, wall), _p(w, 0.0, wall), _p(w, -thick, wall), _p(0.0, -thick, wall)]), cap_top)
	ci.draw_colored_polygon(PackedVector2Array([_p(0.0, 0.0, wall), _p(0.0, h, wall), _p(-thick, h, wall), _p(-thick, 0.0, wall)]), cap_top.darkened(0.12))
	ci.draw_line(_p(0.0, -thick, wall), _p(w, -thick, wall), Color(0, 0, 0, 0.5), 2.0)
	ci.draw_line(_p(-thick, 0.0, wall), _p(-thick, h, wall), Color(0, 0, 0, 0.5), 2.0)
	ci.draw_line(_p(0.0, 0.0, wall), _p(w, 0.0, wall), Color(0.85, 0.72, 0.6, 0.22), 1.5)
	ci.draw_line(_p(0.0, 0.0, wall), _p(0.0, h, wall), Color(0.8, 0.68, 0.6, 0.16), 1.5)

	# Gothic stained window in the bishop's hall.
	if room.kind == "boss":
		_draw_window(ci, room, wall, t, th)

	# Trails of old damp down the walls.
	for i in 9:
		var hx := _hash01(i, 4, 11) * w
		var hgt := 30.0 + _hash01(i, 9, 5) * 70.0
		ci.draw_colored_polygon(PackedVector2Array([_p(hx, 0.0, wall - 6.0), _p(hx + 8.0, 0.0, wall - 6.0), _p(hx + 5.0, 0.0, wall - 6.0 - hgt), _p(hx + 1.0, 0.0, wall - 6.0 - hgt)]), Color(0, 0, 0, 0.14))
	# Doorways. The boss-to-basement arch is hidden until the boss dies.
	for d in room.doors:
		if bool(d.get("hidden", false)):
			continue
		_draw_door(ci, room, d, wall, th, t, is_hub)


func _pane_pt(face: String, along: float, z: float) -> Vector2:
	if face == "n":
		return _p(along, 0.0, z)
	return _p(0.0, along, z)


func _pane_poly(face: String, c: float, half: float, z0: float, z1: float, pointed: bool) -> PackedVector2Array:
	if pointed:
		var sh := minf(15.0, (z1 - z0) * 0.28)
		return PackedVector2Array([
			_pane_pt(face, c - half, z0), _pane_pt(face, c + half, z0),
			_pane_pt(face, c + half, z1 - sh), _pane_pt(face, c, z1),
			_pane_pt(face, c - half, z1 - sh),
		])
	return PackedVector2Array([
		_pane_pt(face, c - half, z0), _pane_pt(face, c + half, z0),
		_pane_pt(face, c + half, z1), _pane_pt(face, c - half, z1),
	])


## Stained glass bathes the wall in the hour's moon colour; wooden cells and
## gold-edged banners alternate with it in the later hours.
func _draw_panes(ci: CanvasItem, room: RoomData, amb: Color, th: Dictionary, t: float) -> void:
	if room.panes.is_empty():
		return
	var moon: Color = th.get("moon", Color(0.4, 0.5, 0.86))
	var frame := Color(0.25, 0.21, 0.24).lerp(amb, 0.3)
	for pane in room.panes:
		var face := str(pane.get("face", "n"))
		var c := float(pane.c)
		var z := float(pane.z)
		var hi := float(pane.high)
		var half := float(pane.half)
		var kind := str(pane.get("kind", "glass"))
		if kind == "glass":
			var outer := _pane_poly(face, c, half + 5.0, z - 5.0, z + hi + 5.0, true)
			ci.draw_colored_polygon(outer, frame)
			var inner := _pane_poly(face, c, half, z, z + hi, true)
			var pulse := 0.5 + 0.5 * sin(t * 1.1 + float(pane.get("seed", 0)) * 1.7)
			var glass := Color(moon.r * 0.5 + 0.08 * pulse, moon.g * 0.5 + 0.075 * pulse, moon.b * 0.5 + 0.07 * pulse, 0.96)
			ci.draw_colored_polygon(inner, glass)
			# A brighter centre panel, leaded mullions and diagonal lattice.
			var lead := Color(0.065, 0.05, 0.065, 0.78)
			ci.draw_line(_pane_pt(face, c, z + 2.0), _pane_pt(face, c, z + hi - 9.0), lead, 1.8, true)
			for k in [0.3, 0.58, 0.8]:
				var lz := z + hi * float(k)
				ci.draw_line(_pane_pt(face, c - half, lz), _pane_pt(face, c + half, lz), Color(lead.r, lead.g, lead.b, 0.62), 1.2, true)
			for side in [-1.0, 1.0]:
				for k in 2:
					var za := z + 4.0 + k * 15.0 - (0.0 if side < 0.0 else 5.0)
					ci.draw_line(
						_pane_pt(face, c + side * half, za),
						_pane_pt(face, c + side * 1.5, za + 13.0),
						Color(lead.r, lead.g, lead.b, 0.45), 1.0, true
					)
			# Warm inner glow so the glass reads as lit from behind.
			var mid := _pane_pt(face, c, z + hi * 0.48)
			ci.draw_texture_rect(Style.glow_tex(), Rect2(mid.x - half * 1.5, mid.y - hi * 0.4, half * 3.0, hi * 0.8), false, Color(moon.r, moon.g, moon.b, 0.18 + 0.06 * pulse))
		elif kind == "banner":
			var border := _pane_poly(face, c, half + 2.0, z - 3.0, z + hi + 2.0, false)
			ci.draw_colored_polygon(border, Color(0.11, 0.075, 0.08, 0.95))
			var cloth := PackedVector2Array([
				_pane_pt(face, c - half, z), _pane_pt(face, c + half, z),
				_pane_pt(face, c + half, z + hi - 9.0), _pane_pt(face, c, z + hi),
				_pane_pt(face, c - half, z + hi - 9.0),
			])
			ci.draw_colored_polygon(cloth, Color("#55131d"))
			# Folds, gold edge and the chapter cross.
			for side in [-1.0, 1.0]:
				ci.draw_line(_pane_pt(face, c + side * (half - 2.0), z + 1.0), _pane_pt(face, c + side * (half - 2.0), z + hi - 11.0), Style.GOLD, 1.4, true)
				ci.draw_line(_pane_pt(face, c + side * half * 0.45, z + 4.0), _pane_pt(face, c + side * half * 0.45, z + hi - 13.0), Color(0.15, 0.04, 0.06, 0.45), 1.2, true)
			ci.draw_line(_pane_pt(face, c, z + 12.0), _pane_pt(face, c, z + 43.0), Style.GOLD, 2.4, true)
			ci.draw_line(_pane_pt(face, c - 6.0, z + 21.0), _pane_pt(face, c + 6.0, z + 21.0), Style.GOLD, 2.4, true)
		elif kind == "cell":
			var cell_frame := _pane_poly(face, c, half + 3.0, z - 2.0, z + hi + 2.0, true)
			ci.draw_colored_polygon(cell_frame, frame.darkened(0.12))
			var wood := _pane_poly(face, c, half, z, z + hi, true)
			ci.draw_colored_polygon(wood, Color(0.17, 0.12, 0.105))
			var cy := z + 6.0
			while cy < z + hi - 5.0:
				ci.draw_line(_pane_pt(face, c - half, cy), _pane_pt(face, c + half, cy), Color(0.045, 0.03, 0.035, 0.62), 1.0, true)
				cy += 6.5
			ci.draw_line(_pane_pt(face, c, z + 2.0), _pane_pt(face, c, z + hi - 3.0), Color(0.045, 0.03, 0.035, 0.72), 1.4, true)
			# The narrow viewing slit; sometimes two pale eyes look back.
			var slit := _pane_poly(face, c, 6.5, z + 40.0, z + 47.0, false)
			ci.draw_colored_polygon(slit, Color(0.022, 0.016, 0.022, 0.97))
			if int(pane.get("seed", 0)) % 2 == 0:
				for side in [-1.0, 1.0]:
					var ep := _pane_pt(face, c + side * 2.6, z + 43.7)
					ci.draw_rect(Rect2(ep.x - 1.0, ep.y - 1.0, 2.0, 2.0), Color(0.70, 0.78, 0.58, 0.85), true)


func _draw_window(ci: CanvasItem, room: RoomData, wall: float, t: float, th: Dictionary) -> void:
	var cx := room.w * 0.5
	var half_w := 62.0
	var base_z := 44.0
	var top_z := wall - 8.0
	var spring := top_z - 64.0
	# Stone frame.
	var outer := PackedVector2Array([
		_p(cx - half_w - 10.0, 0.0, base_z - 8.0), _p(cx + half_w + 10.0, 0.0, base_z - 8.0),
		_p(cx + half_w + 10.0, 0.0, spring + 10.0), _p(cx + 26.0, 0.0, spring + 44.0), _p(cx, 0.0, top_z + 10.0),
		_p(cx - 26.0, 0.0, spring + 44.0), _p(cx - half_w - 10.0, 0.0, spring + 10.0),
	])
	ci.draw_colored_polygon(outer, Color(0.32, 0.27, 0.3).lerp(th.amb, 0.3))
	var glass := PackedVector2Array([
		_p(cx - half_w, 0.0, base_z), _p(cx + half_w, 0.0, base_z),
		_p(cx + half_w, 0.0, spring), _p(cx + 18.0, 0.0, spring + 34.0), _p(cx, 0.0, top_z - 4.0),
		_p(cx - 18.0, 0.0, spring + 34.0), _p(cx - half_w, 0.0, spring),
	])
	var pulse := 0.5 + 0.5 * sin(t * 1.3)
	var c_lo := Color(0.42, 0.1, 0.16).lerp(Color(0.86, 0.25, 0.2), pulse * 0.4)
	ci.draw_colored_polygon(glass, c_lo)
	# Three lancets + a rose.
	var cols := [Color(0.95, 0.62, 0.3, 0.5), Color(0.72, 0.32, 0.62, 0.45), Color(0.4, 0.55, 0.9, 0.45)]
	for i in 3:
		var lx0 := cx - 44.0 + i * 30.0
		var lx1 := lx0 + 26.0
		var ltop := spring - 8.0 + absf(float(i) - 1.0) * 14.0
		ci.draw_colored_polygon(PackedVector2Array([_p(lx0, 0.0, base_z + 8.0), _p(lx1, 0.0, base_z + 8.0), _p(lx1, 0.0, ltop - 14.0), _p((lx0 + lx1) * 0.5, 0.0, ltop), _p(lx0, 0.0, ltop - 14.0)]), cols[i])
		ci.draw_line(_p(lx0, 0.0, base_z + 8.0), _p(lx0, 0.0, ltop - 14.0), Color(0.08, 0.06, 0.07, 0.9), 2.0)
		ci.draw_line(_p(lx1, 0.0, base_z + 8.0), _p(lx1, 0.0, ltop - 14.0), Color(0.08, 0.06, 0.07, 0.9), 2.0)
	var rose := _p(cx, 0.0, top_z - 36.0)
	ci.draw_colored_polygon(_ellipse_pts(rose, 15.0, 15.0, 18), Color(0.95, 0.75, 0.4, 0.6))
	ci.draw_colored_polygon(_ellipse_pts(rose, 8.0, 8.0, 14), Color(0.5, 0.12, 0.18, 0.9))
	_ring(ci, rose, 15.0, 15.0, Color(0.08, 0.06, 0.07, 0.95), 2.5, 18)
	# Mullions.
	ci.draw_line(_p(cx - 15.0, 0.0, base_z), _p(cx - 15.0, 0.0, spring + 10.0), Color(0.08, 0.06, 0.07, 0.9), 3.0)
	ci.draw_line(_p(cx + 15.0, 0.0, base_z), _p(cx + 15.0, 0.0, spring + 10.0), Color(0.08, 0.06, 0.07, 0.9), 3.0)
	ci.draw_line(_p(cx - half_w, 0.0, base_z), _p(cx + half_w, 0.0, base_z), Color(0.08, 0.06, 0.07, 0.9), 3.0)
	# Sill and arch outline.
	ci.draw_line(_p(cx - half_w, 0.0, spring), _p(cx + half_w, 0.0, spring), Color(0.08, 0.06, 0.07, 0.8), 2.0)
	var edge := glass.duplicate()
	edge.append(glass[0])
	ci.draw_polyline(edge, Color(0.08, 0.06, 0.07, 0.95), 3.0)


func _draw_door(ci: CanvasItem, room: RoomData, d: Dictionary, wall: float, th: Dictionary, t: float, is_hub: bool) -> void:
	var dir := str(d.dir)
	var open: bool = bool(d.open)
	var cx := float(d.x)
	var cy := float(d.y)
	var hw := 30.0
	var dh := 88.0
	var glow_col := Color(1.0, 0.72, 0.36) if open else Color(0.85, 0.18, 0.14)
	if is_hub and open:
		glow_col = Color(1.0, 0.8, 0.45)
	# Rectangular rooms only have visible north/west walls. Cave rooms have
	# low south/east walls too, so those doorways need an opening as well.
	var along_n := dir == "n" or dir == "s"
	var wall_x := 0.0
	var wall_y := 0.0
	if dir == "s":
		wall_y = room.h
	elif dir == "e":
		wall_x = room.w
	if dir == "n" or dir == "w" or room.is_cave:
		var mid := cx if along_n else cy
		var base_z := 6.0
		var arch_h := dh if dir == "n" or dir == "w" else 28.0
		# Dark arch inset on the wall face.
		var pts: PackedVector2Array
		if along_n:
			pts = PackedVector2Array([
				_p(mid - hw, wall_y, base_z), _p(mid + hw, wall_y, base_z), _p(mid + hw, wall_y, arch_h),
				_p(mid + 16.0, wall_y, arch_h + 16.0), _p(mid, wall_y, arch_h + 30.0), _p(mid - 16.0, wall_y, arch_h + 16.0), _p(mid - hw, wall_y, arch_h),
			])
		else:
			pts = PackedVector2Array([
				_p(wall_x, mid - hw, base_z), _p(wall_x, mid + hw, base_z), _p(wall_x, mid + hw, arch_h),
				_p(wall_x, mid + 16.0, arch_h + 16.0), _p(wall_x, mid, arch_h + 30.0), _p(wall_x, mid - 16.0, arch_h + 16.0), _p(wall_x, mid - hw, arch_h),
			])
		ci.draw_colored_polygon(pts, Color(0.035, 0.028, 0.032, 1.0))
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, Color(0.42, 0.35, 0.34, 0.9), 3.0)
		# Light spilling from the arch when open; portcullis when shut.
		var c := _p(mid, wall_y, arch_h * 0.5) if along_n else _p(wall_x, mid, arch_h * 0.5)
		if open:
			ci.draw_colored_polygon(_ellipse_pts(c, 22.0, 34.0, 16), Color(glow_col.r, glow_col.g, glow_col.b, 0.16 + 0.04 * sin(t * 4.0)))
		else:
			for i in 5:
				var off := -hw + 8.0 + i * 11.0
				if along_n:
					ci.draw_line(_p(mid + off, wall_y, base_z), _p(mid + off, wall_y, arch_h + 6.0), Color(0.3, 0.26, 0.28, 0.95), 3.0)
				else:
					ci.draw_line(_p(wall_x, mid + off, base_z), _p(wall_x, mid + off, arch_h + 6.0), Color(0.3, 0.26, 0.28, 0.95), 3.0)
			if along_n:
				ci.draw_line(_p(mid - hw, wall_y, minf(40.0, arch_h)), _p(mid + hw, wall_y, minf(40.0, arch_h)), Color(0.3, 0.26, 0.28, 0.95), 4.0)
			else:
				ci.draw_line(_p(wall_x, mid - hw, minf(40.0, arch_h)), _p(wall_x, mid + hw, minf(40.0, arch_h)), Color(0.3, 0.26, 0.28, 0.95), 4.0)
	# Threshold mat inside the room for every door.
	var mat_col := Color(0.34, 0.27, 0.26, 0.55) if open else Color(0.2, 0.16, 0.17, 0.5)
	match dir:
		"n":
			ci.draw_colored_polygon(PackedVector2Array([_p(cx - hw, 0.0), _p(cx + hw, 0.0), _p(cx + hw, 46.0), _p(cx - hw, 46.0)]), Color(glow_col.r, glow_col.g, glow_col.b, 0.10))
			ci.draw_polyline(PackedVector2Array([_p(cx - hw, 46.0), _p(cx + hw, 46.0)]), mat_col, 2.0)
		"w":
			ci.draw_colored_polygon(PackedVector2Array([_p(0.0, cy - hw), _p(46.0, cy - hw), _p(46.0, cy + hw), _p(0.0, cy + hw)]), Color(glow_col.r, glow_col.g, glow_col.b, 0.10))
			ci.draw_polyline(PackedVector2Array([_p(46.0, cy - hw), _p(46.0, cy + hw)]), mat_col, 2.0)
		"s":
			ci.draw_colored_polygon(PackedVector2Array([_p(cx - hw, room.h - 46.0), _p(cx + hw, room.h - 46.0), _p(cx + hw, room.h), _p(cx - hw, room.h)]), Color(glow_col.r, glow_col.g, glow_col.b, 0.12))
			ci.draw_polyline(PackedVector2Array([_p(cx - hw, room.h - 46.0), _p(cx + hw, room.h - 46.0)]), mat_col, 2.5)
		"e":
			ci.draw_colored_polygon(PackedVector2Array([_p(room.w - 46.0, cy - hw), _p(room.w, cy - hw), _p(room.w, cy + hw), _p(room.w - 46.0, cy + hw)]), Color(glow_col.r, glow_col.g, glow_col.b, 0.12))
			ci.draw_polyline(PackedVector2Array([_p(room.w - 46.0, cy - hw), _p(room.w - 46.0, cy + hw)]), mat_col, 2.5)


# ------------------------------------------------------------- world render

const HUB_ICONS := {
	"melee": {"flail": "censer_s", "hammer": "hammer_s", "cleaver": "hatchet", "maul": "maul"},
	"ranged": {"xbow": "xbow", "pistol": "pistol", "gonne": "gonne", "caster": "caster"},
	"vow": {"silence": "skull", "candle": "votive", "flesh": "reliquary", "ash": "urn"},
}
const HUB_DEFAULT := {"melee": "censer_s", "ranged": "xbow", "vow": "votive"}


func _draw_canvas() -> void:
	var st := _state()
	var room: RoomData = st.get("room", null)
	if room == null:
		return
	var ci: CanvasItem = _canvas
	var game = st.get("game", null)
	var hub = st.get("hub", null)
	var pl: Player = st.player
	var t: float = float(hub.time) if hub != null else float(game.time)
	var th := _theme(room)
	var amb: Color = th.get("amb", Color(0.3, 0.3, 0.4))
	_draw_floor(ci, room, amb, th, t)
	_draw_dais(ci, room, amb)
	_draw_pools(ci, room, t)
	_draw_walls(ci, room, amb, th, t)
	if room.kind == "hub":
		# The north gate into the night (the armoury has no floor-graph links, so draw its arch here).
		_draw_door(ci, room, {"dir": "n", "x": room.w * 0.5, "y": 0.0, "open": true}, room.wall, th, t, true)
	if game != null:
		_draw_ground_fx(ci, game, t)
	# Depth-sorted cast.
	var items: Array = []
	for p in room.props:
		if not bool(p.get("dead", false)):
			items.append({"sy": float(p.y), "k": "prop", "d": p})
	for c in room.candles:
		items.append({"sy": float(c.y), "k": "candle", "d": c})
	if hub != null and room.hub.has("spots"):
		for sp in room.hub.spots:
			items.append({"sy": float(sp.y) + 0.1, "k": "spot", "d": sp})
	if game != null:
		for d in game.drops:
			items.append({"sy": float(d.y), "k": "drop", "d": d})
		for e in game.foes:
			if not e.gone:
				items.append({"sy": float(e.y), "k": "foe", "d": e})
		if not room.exit.is_empty():
			items.append({"sy": float(room.exit.y), "k": "gate", "d": room.exit})
	items.append({"sy": float(pl.y), "k": "player", "d": pl})
	items.sort_custom(func(a, b): return float(a.sy) < float(b.sy))
	for it in items:
		match str(it.k):
			"prop":
				_draw_prop(ci, it.d, t, _occluder_alpha(pl, it.d, false))
			"candle":
				_draw_candle(ci, it.d, t, _occluder_alpha(pl, it.d, true))
			"spot":
				_draw_spot_icon(ci, hub, it.d, t)
			"drop":
				_draw_drop(ci, it.d, t)
			"foe":
				_draw_foe(ci, it.d, t)
			"gate":
				_draw_gate_marker(ci, it.d, t)
			"player":
				_draw_player(ci, game, hub, pl, t)
	if hub != null:
		_draw_hub_exit(ci, room, hub, t)
	if game != null:
		_draw_door_hints(ci, game, t)
		_draw_motes(ci, room, t)
		_draw_shafts(ci, room, game, t)
		_draw_air_fx(ci, game)
		_draw_foe_bars(ci, game)


# ------------------------------------------------------------------- the cast

func _occluder_alpha(pl: Player, d: Dictionary, candle: bool) -> float:
	# Tall stone and candle stands standing between the camera and the monk
	# thin out, the same way the web renderer veils them.
	var ox := float(d.get("x", 0.0))
	var oy := float(d.get("y", 0.0))
	if pl.x + pl.y >= ox + oy:
		return 1.0
	var dx := Iso.iso_x(pl.x, pl.y) - Iso.iso_x(ox, oy)
	var dy := Iso.iso_y(pl.x, pl.y) - Iso.iso_y(ox, oy)
	if candle:
		return 0.5 if absf(dx) < 20.0 and dy < 0.0 and dy > -62.0 else 1.0
	var spr := str(d.get("spr", "pillar"))
	if spr != "pillar" and spr != "statue":
		return 1.0
	var inf := Atlas.info(spr)
	var h: float = float(inf.get("h", 80.0)) if not inf.is_empty() else 80.0
	return 0.46 if absf(dx) < 27.0 and dy > -h - 6.0 else 1.0


func _draw_pedestal(ci: CanvasItem, p: Dictionary, alpha: float) -> void:
	var base := _p(float(p.x), float(p.y))
	var top := base + Vector2(0.0, -48.0)
	var stone := Color(0.29, 0.24, 0.25, alpha)
	var dark := Color(0.12, 0.095, 0.11, alpha)
	var light := Color(0.46, 0.38, 0.35, alpha)
	_soft(ci, base + Vector2(3.0, 2.0), 25.0, 10.0, Color(0, 0, 0, 0.48 * alpha))
	# Broad foot, a carved shaft and a separate top slab make the weapon read
	# as standing on a pedestal rather than floating over an altar.
	ci.draw_colored_polygon(_ellipse_pts(base, 22.0, 9.0, 18), dark)
	ci.draw_colored_polygon(PackedVector2Array([
		base + Vector2(-17, -3), base + Vector2(17, -3),
		top + Vector2(13, 5), top + Vector2(-13, 5),
	]), stone)
	ci.draw_colored_polygon(PackedVector2Array([
		base + Vector2(17, -3), base + Vector2(22, 2),
		top + Vector2(17, 9), top + Vector2(13, 5),
	]), dark.lightened(0.08))
	ci.draw_line(base + Vector2(-13, -5), top + Vector2(-10, 4), light, 2.0)
	ci.draw_colored_polygon(_ellipse_pts(top + Vector2(0, 3), 18.0, 7.0, 18), light)
	ci.draw_colored_polygon(_ellipse_pts(top + Vector2(0, 1), 14.0, 5.0, 18), stone.lightened(0.12))
	# A tiny skull relief is consistent with the ossuary's pedestal language.
	Style.sprite(ci, "skull", base + Vector2(0, -23), false, Color(0.72, 0.65, 0.55, alpha), 0.55)


func _draw_prop(ci: CanvasItem, p: Dictionary, t: float, alpha: float = 1.0) -> void:
	var spr := str(p.get("spr", "pillar"))
	if spr == "pedestal":
		_draw_pedestal(ci, p, alpha)
		return
	var x := float(p.x)
	var y := float(p.y)
	var base := _p(x, y)
	var big: bool = spr == "altar" or spr == "throne" or spr == "sarcophagus" or spr == "statue" or spr == "pillar"
	if big:
		var wide: float = 54.0 if (spr == "sarcophagus" or spr == "altar" or spr == "throne") else (26.0 if spr == "pillar" else 30.0)
		_soft(ci, base + Vector2(4.0, 1.0), wide, wide * 0.42, Color(0, 0, 0, 0.46))
	if spr == "pillar" or spr == "statue":
		_soft(ci, base + Vector2(0.0, -48.0), 20.0, 40.0, Color(0, 0, 0, 0.3))
	var sh := float(p.get("shake", 0.0))
	if sh > 0.0:
		base += Vector2(sin(t * 85.0 + x) * sh * 16.0, 0.0)
	var can_flip: bool = spr == "urn" or spr == "heap" or spr == "statue"
	Style.draw_atlas(ci, spr, base, bool(p.get("flip", false)) and can_flip, Color(1, 1, 1, alpha))


func _draw_candle(ci: CanvasItem, c: Dictionary, t: float, alpha: float = 1.0) -> void:
	var foot := _p(float(c.x), float(c.y))
	var sd := float(c.get("seed", 0.0))
	var lit := bool(c.lit)
	var flick := _flick(c, t)
	_soft(ci, foot, 11.0, 5.0, Color(0, 0, 0, 0.5 * alpha))
	# Iron stand.
	ci.draw_line(foot + Vector2(0, -1), foot + Vector2(0, -22), Color(0.12, 0.1, 0.12, alpha), 3.0)
	ci.draw_line(foot + Vector2(0, -1), foot + Vector2(0, -22), Color(0.4, 0.34, 0.33, 0.55 * alpha), 1.0)
	ci.draw_line(foot + Vector2(-5, -1), foot + Vector2(5, -1), Color(0.12, 0.1, 0.12, alpha), 2.0)
	var pan := foot + Vector2(0, -23)
	ci.draw_colored_polygon(PackedVector2Array([pan + Vector2(-8, 0), pan + Vector2(8, 0), pan + Vector2(5, 3), pan + Vector2(-5, 3)]), Color(0.2, 0.16, 0.19, alpha))
	# Wax column.
	var wcol := Color(0.86, 0.8, 0.68) if lit else Color(0.48, 0.45, 0.43)
	wcol.a = alpha
	ci.draw_rect(Rect2(pan.x - 2.5, pan.y - 9.0, 5.0, 9.0), wcol, true)
	ci.draw_rect(Rect2(pan.x - 2.5, pan.y - 9.0, 1.5, 9.0), Color(1, 1, 1, 0.25 * alpha), true)
	if lit:
		var spr := "flame%d" % (int(t * 9.0 + sd) % 3)
		Style.sprite(ci, spr, pan + Vector2(0, -8.0), false, Color(1, 1, 1, alpha), 1.0 + (flick - 0.86) * 0.7)


func _spot_icon(hub, sp: Dictionary) -> String:
	# Each pedestal displays its own weapon, not just the currently selected
	# weapon for that slot.
	if sp.has("id"):
		var weapon_id := str(sp.id)
		var wd: Dictionary = Content.WEAPONS.get(weapon_id, {})
		if not wd.is_empty() and wd.has("icon"):
			return str(wd.icon)
	var kind := str(sp.k)
	var id := ""
	if kind == "melee":
		id = str(hub.sel_melee)
	elif kind == "ranged":
		id = str(hub.sel_ranged)
	else:
		id = str(hub.sel_vow)
	var table: Dictionary = HUB_ICONS.get(kind, {})
	if id != "" and table.has(id):
		return str(table[id])
	return str(HUB_DEFAULT.get(kind, "votive"))


func _draw_spot_icon(ci: CanvasItem, hub, sp: Dictionary, t: float) -> void:
	if hub == null:
		return
	var fx := float(sp.x)
	var fy := float(sp.y)
	var base := _p(fx, fy)
	var pedestal := sp.has("id")
	var selected := false
	if pedestal:
		var wid := str(sp.id)
		selected = (str(sp.k) == "melee" and str(hub.sel_melee) == wid) or (str(sp.k) == "ranged" and str(hub.sel_ranged) == wid)
	# A small halo rising from the altar cloth or the pedestal top.
	_soft(ci, base + Vector2(0, -8.0), 46.0, 22.0, Color(1.0, 0.76, 0.42, 0.22))
	if selected:
		_ring(ci, base + Vector2(0, -3.0), 25.0, 10.0, Color(1.0, 0.84, 0.42, 0.9), 2.0, 20)
	var lift := -66.0 if pedestal else -74.0
	var pos := base + Vector2(0.0, lift + sin(t * 2.0 + fx * 0.05) * 3.0)
	var ico := _spot_icon(hub, sp)
	var pulse := 0.5 + 0.5 * sin(t * 2.4 + fx * 0.03)
	_soft(ci, pos, 30.0, 30.0, Color(1.0, 0.82, 0.5, 0.16 + 0.08 * pulse))
	var sc := 1.25
	var inf := Atlas.info(ico)
	var icon_pos := pos
	if not inf.is_empty():
		sc = clampf(30.0 / maxf(8.0, maxf(float(inf.w), float(inf.h))), 0.9, 1.7)
		# FOOT is a hand pivot for held weapons; floating pedestal icons are centered.
		icon_pos += Vector2((float(inf.ax) - float(inf.w) * 0.5) * sc, (float(inf.ay) - float(inf.h) * 0.5) * sc)
	Style.sprite(ci, ico, icon_pos, false, Color(1.0, 0.97, 0.9, 1.0), sc)
	# Little pointer bobbing under the icon.
	var tip := pos + Vector2(0, 22.0 + sin(t * 3.0) * 1.5)
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-4, 0), tip + Vector2(4, 0), tip + Vector2(0, 5)]), Style.GOLD)


func _draw_hub_exit(ci: CanvasItem, room: RoomData, hub, t: float) -> void:
	if hub == null or not room.hub.has("exit"):
		return
	var ex: Dictionary = room.hub.exit
	var c := _p(float(ex.x), float(ex.y))
	var ok: bool = hub.ready()
	var col := Color(1.0, 0.82, 0.48) if ok else Color(0.82, 0.3, 0.24)
	var pulse := 0.5 + 0.5 * sin(t * 2.6)
	# Light pool on the threshold.
	ci.draw_colored_polygon(_ellipse_pts(c + Vector2(0, 22), 34.0, 16.0, 20), Color(col.r, col.g, col.b, 0.12 + 0.07 * pulse))
	# Hanging chain and lantern.
	var lamp := c + Vector2(0, -66)
	ci.draw_line(c + Vector2(0, -106), lamp + Vector2(0, -9), Color(0.16, 0.13, 0.15), 2.0)
	ci.draw_colored_polygon(PackedVector2Array([lamp + Vector2(-9, -9), lamp + Vector2(9, -9), lamp + Vector2(11, 5), lamp + Vector2(-11, 5)]), Color(0.14, 0.11, 0.13))
	ci.draw_colored_polygon(PackedVector2Array([lamp + Vector2(-6, -6), lamp + Vector2(6, -6), lamp + Vector2(8, 3), lamp + Vector2(-8, 3)]), Color(col.r, col.g, col.b, 0.72 + 0.25 * pulse))
	ci.draw_line(lamp + Vector2(-11, 5), lamp + Vector2(11, 5), Color(0.3, 0.25, 0.25), 2.0)
	# A thin beam toward the threshold when the night is open.
	if ok:
		ci.draw_colored_polygon(PackedVector2Array([lamp + Vector2(-7, 4), lamp + Vector2(7, 4), c + Vector2(22, 30), c + Vector2(-22, 30)]), Color(col.r, col.g, col.b, 0.07 + 0.04 * pulse))


func _draw_gate_marker(ci: CanvasItem, g: Dictionary, t: float) -> void:
	if str(g.get("kind", "")) == "stairs" or str(g.get("kind", "")) == "victory":
		_draw_staircase(ci, g, t)
		return
	# The opening that appears in the north when a warden falls.
	var c := _p(float(g.x), float(g.y) + 14.0)
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	ci.draw_colored_polygon(_ellipse_pts(c, 40.0, 18.0, 22), Color(1.0, 0.82, 0.45, 0.14 + 0.08 * pulse))
	_ring(ci, c, 40.0, 18.0, Color(1.0, 0.85, 0.5, 0.55 + 0.25 * pulse), 2.0, 22)
	_ring(ci, c, 22.0 + 6.0 * pulse, 10.0 + 3.0 * pulse, Color(1.0, 0.9, 0.62, 0.7), 2.0, 18)


## A short flight of isometric steps leading into a dark doorway. `dir` is the
## door direction in the current room, so the stairs recede toward that arch.
func _draw_staircase(ci: CanvasItem, g: Dictionary, t: float) -> void:
	var c := _p(float(g.x), float(g.y))
	var dir := str(g.get("dir", "n"))
	var dv := Vector2(0.0, -1.0)
	match dir:
		"s":
			dv = Vector2(0.0, 1.0)
		"e":
			dv = Vector2(1.0, 0.0)
		"w":
			dv = Vector2(-1.0, 0.0)
	var recede := (_p(dv.x * 24.0, dv.y * 24.0) - _p(0.0, 0.0)).normalized()
	var side := Vector2(-recede.y, recede.x)
	var victory := str(g.get("kind", "")) == "victory"
	var glow := Color(1.0, 0.88, 0.58) if victory else Color(1.0, 0.68, 0.34)
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	_soft(ci, c + recede * 24.0 - Vector2(0, 12), 48.0, 30.0, Color(glow.r, glow.g, glow.b, 0.18 + 0.08 * pulse))
	ci.draw_colored_polygon(_ellipse_pts(c + recede * 28.0 - Vector2(0, 16), 28.0, 17.0, 20), Color(0.025, 0.018, 0.025, 0.96))
	# Draw from the far step towards the viewer so the treads overlap cleanly.
	for i in range(5, -1, -1):
		var k := float(i) / 5.0
		var center := c + recede * (i * 5.0) - Vector2(0.0, float(i) * 3.0)
		var half_w := 20.0 - k * 4.0
		var depth := 5.0
		var top := PackedVector2Array([
			center - side * half_w, center + side * half_w,
			center + side * half_w + recede * depth, center - side * half_w + recede * depth,
		])
		var tread := Color(0.28, 0.23, 0.24).lerp(glow, 0.10 + 0.05 * (1.0 - k))
		ci.draw_colored_polygon(top, tread)
		ci.draw_polyline(PackedVector2Array([top[0], top[1]]), Color(glow.r, glow.g, glow.b, 0.52), 1.4)
		ci.draw_colored_polygon(PackedVector2Array([
			top[0], top[1], top[1] + Vector2(0, 4), top[0] + Vector2(0, 4),
		]), Color(0.09, 0.07, 0.08, 0.98))
	_ring(ci, c, 30.0 + pulse * 3.0, 13.0 + pulse * 2.0, Color(glow.r, glow.g, glow.b, 0.55 + 0.25 * pulse), 2.0, 22)


func _draw_drop(ci: CanvasItem, d: Dictionary, t: float) -> void:
	var kind := str(d.get("kind", "shard"))
	var pos := _p(float(d.x), float(d.y), float(d.get("z", 7.0)) + sin(t * 5.0 + float(d.x)) * 1.5)
	_soft(ci, _p(float(d.x), float(d.y), 0.0), 9.0, 4.0, Color(0, 0, 0, 0.45))
	_soft(ci, pos, 18.0, 18.0, Color(1.0, 0.78, 0.42, 0.3))
	Style.sprite(ci, "votive" if kind == "candle" else "shard", pos, false, Color(1, 1, 1, 1), 1.0)


func _draw_foe(ci: CanvasItem, e: Enemy, t: float) -> void:
	if e.dead and not e.is_boss:
		return
	var spr: String = e.sprite_name()
	var inf: Dictionary = Atlas.info(spr)
	if inf.is_empty():
		return
	var foot := _p(e.x, e.y)
	var lift: float = float(e.z)
	if e.fly and e.spawn <= 0.0:
		lift += sin(t * 3.0 + e.seed_f) * 2.0
	var pos := _p(e.x, e.y, lift)
	_soft(ci, foot + Vector2(0, 2), maxf(10.0, float(e.r) * 1.9), maxf(5.0, float(e.r) * 0.85), Color(0, 0, 0, 0.5))
	if e.spawn > 0.0:
		var k: float = 1.0 - clampf(e.spawn / maxf(0.01, e.spawn_t), 0.0, 1.0)
		if k <= 0.02:
			return
		# Rising out of the floor: reveal only the lower part.
		Style.draw_atlas(ci, spr, pos, e.flip, Color(0.8, 0.5, 0.52, 0.9), 0.0, float(inf.h) * k)
		return
	var mod := Color(1, 1, 1, 1)
	if e.dead:
		mod = Color(0.8, 0.72, 0.76, 0.5)
	elif e.hurt_t > 0.0:
		mod = Color(1.0, 0.78, 0.74, 1.0)
	if e.elite or e.warden:
		var nim := pos + Vector2(0.0, -(float(inf.ay) - 6.0))
		Style.sprite(ci, "nimbus", nim, false, Color(1.0, 0.86, 0.5, 0.85), 1.3 if not e.is_boss else 2.2)
	var flash := 0.0
	if e.flash > 0.0:
		flash = clampf(e.flash / 0.14, 0.0, 1.0) * 0.7
	Style.draw_atlas(ci, spr, pos, e.flip, mod, flash)


func _player_pose(pl: Player, t: float) -> Dictionary:
	# Mirrors player.ts pose(): a bobbing two-step stride, a lean into the
	# direction of travel, robe ripple and alternating lifted feet.
	var walking := pl.moving > 0.08 and pl.dash_t <= 0.0
	var step := sin(pl.walk * PI)
	var dir := cos(float(pl.look) * PI * 0.25)
	var tilt := step * 1.4 + dir * 1.8 if walking else 0.0
	if pl.dash_t > 0.0:
		tilt = (pl.dash_dx - pl.dash_dy) * 5.0
	elif pl.act == "wind":
		tilt = -cos(Iso.seen(pl.face)) * 3.0
	elif pl.act == "recover" and pl.slam_t >= 0.0 and pl.slam_t < 0.12:
		tilt = cos(Iso.seen(pl.slam_aim)) * 6.0
	elif pl.act == "sweep" or pl.act == "whirl":
		tilt = ((pl.cx - pl.x) - (pl.cy - pl.y)) / float(Content.REACH) * 2.2
	return {
		"tilt": tilt,
		"wave": int(floor(pl.walk * 2.0 if walking else t * 2.4)) & 3,
		"amp": 2 if walking or pl.dash_t > 0.0 else 1,
		"step": step * 3.4 if walking else 0.0,
		"bob": roundf(absf(step) * 2.2) if walking else (1.0 if sin(t * 2.4) > 0.4 else 0.0),
	}


## Weapon turn and offset in screen pixels, and whether it is held in front
## of the body. The wind-up, release and recovery match player.ts hammerPose().
func _hammer_pose(pl: Player, t: float) -> Dictionary:
	var target := Iso.seen(pl.face)
	if pl.act == "wind" or (pl.act == "recover" and pl.slam_t >= 0.0):
		var side := -1.0 if cos(target) < -0.05 else 1.0
		var back := target - side * 2.55
		var down := target + side * 0.12
		var a := down
		if pl.act == "wind":
			a = lerpf(target - side * 1.6, back, Iso.ease_out(clampf(pl.act_t / 0.13, 0.0, 1.0)))
			if pl.charge >= 1.0:
				a += sin(t * 50.0) * 0.04
		elif pl.slam_t < 0.07:
			a = lerpf(back, down, clampf(pl.slam_t / 0.07, 0.0, 1.0))
		else:
			a = down - side * maxf(0.0, pl.act_t - 0.12) * 5.0
		var away := sin(target) < -0.2
		return {
			"a": a + PI * 0.5, "dx": cos(target) * 7.0, "dy": -21.0,
			"front": (sin(target) < 0.3) if pl.act == "wind" else (not away),
		}
	match pl.look:
		6, 7:
			return {"a": 0.74, "dx": -7.0, "dy": -11.0, "front": true}
		5:
			return {"a": -0.74, "dx": 7.0, "dy": -11.0, "front": true}
		2:
			return {"a": 0.62, "dx": -3.0, "dy": -18.0, "front": false}
		3, 4:
			return {"a": 0.6, "dx": 3.0, "dy": -17.0, "front": false}
	return {"a": -0.6, "dx": -3.0, "dy": -17.0, "front": false}


## While steel sweeps, the weapon sprite leans into the cut.
func _swing_pose(pl: Player, h: Dictionary) -> Dictionary:
	var sx := Iso.iso_x(pl.cx, pl.cy) - Iso.iso_x(pl.x, pl.y)
	var sy := Iso.iso_y(pl.cx, pl.cy, pl.cz) - Iso.iso_y(pl.x, pl.y, pl.z)
	return {
		"a": pl.ca + PI * 0.5,
		"dx": roundf(float(h.dx) * 0.25 + sx * 0.42),
		"dy": roundf(float(h.dy) * 0.25 + sy * 0.36),
		"front": true if sy > -8.0 else bool(h.front),
	}


## The censer chain: a sagging line of alternating links from hand to head.
func _draw_chain(ci: CanvasItem, pl: Player) -> void:
	var hs := _p(pl.x, pl.y, pl.z) + pl.hand
	var end := _p(pl.cx, pl.cy, pl.cz) - Vector2(cos(pl.ca), sin(pl.ca)) * 11.0
	var d := hs.distance_to(end)
	var n := maxi(2, int(round(d / 4.0)))
	var sag := maxf(0.0, 14.0 - d) * 0.4
	for i in n + 1:
		var k := float(i) / float(n)
		var bp := hs.lerp(end, k) + Vector2(0.0, sin(k * PI) * sag)
		ci.draw_rect(Rect2(bp.x - 2.0, bp.y - 2.0, 3.0, 3.0), Color("#17110f"), true)
		var link := Color("#6d5b47") if i % 2 == 0 else Color("#c4ad86")
		ci.draw_rect(Rect2(bp.x - 1.0, bp.y - 1.0, 2.0, 2.0), link, true)


## The ribbon of light left behind by the weapon head, oldest pixels first.
func _draw_weapon_trail(ci: CanvasItem, pl: Player, mkind: String) -> void:
	if pl.trail.size() < 2:
		return
	var trail_ramp := [Color("#fff2b8"), Color("#ff9f3d"), Color("#d84a1b"), Color("#7b2010")]
	var sick_ramp := [Color("#e2f09a"), Color("#9ac05c"), Color("#7da057"), Color("#3c5c47")]
	var steel_ramp := [Color("#f4f8ff"), Color("#c8d8ea"), Color("#8a9cb8"), Color("#44506a")]
	var golden_ramp := [Color("#fff2b8"), Color("#ffd08a"), Color("#dca645"), Color("#8a6a2a")]
	var ramp: Array = golden_ramp
	if mkind == "censer":
		ramp = sick_ramp if pl.rot >= float(Content.ROT_TAINT) else trail_ramp
	elif mkind == "hatchet":
		ramp = steel_ramp
	var wide := 5.0 if mkind == "maul" else (4.0 if mkind == "censer" else 3.0)
	for i in range(1, pl.trail.size()):
		var a: Dictionary = pl.trail[i - 1]
		var b: Dictionary = pl.trail[i]
		var k := 1.0 - float(b.t) / 0.15
		if k <= 0.0:
			continue
		var idx := 0 if k > 0.75 else (1 if k > 0.5 else (2 if k > 0.25 else 3))
		var col: Color = ramp[idx]
		ci.draw_line(Vector2(float(a.x), float(a.y)), Vector2(float(b.x), float(b.y)), Color(col.r, col.g, col.b, 0.35 + k * 0.65), maxf(0.6, k * wide), true)


## Ranged sprites point right and are pivoted at their grip. The grip is the
## monk's right-hand anchor in every facing, not a back/off-hand rest pose.
## Recoil and reload only offset that permanent hand-held pose.
func _ranged_pose(pl: Player, rspr: String, bobf: float, foot3: Vector2) -> Dictionary:
	var inf := Atlas.info(rspr)
	var aim := pl.ranged_aim if pl.ranged_t < 0.6 else pl.face
	var screen_a := Iso.seen(aim)
	var pos := foot3 + pl.hand + Vector2(0.0, bobf)
	var rot := screen_a
	var dir := Vector2(cos(screen_a), sin(screen_a))
	var kick := clampf(pl.kick_flash / 0.11, 0.0, 1.0)
	# Recoil is opposite the shot, with a small rotational kick.
	pos -= dir * (3.5 * kick)
	rot -= 0.09 * kick
	# The last part of the cooldown is a visible reload dip.
	if pl.shoot_cd > 0.0 and pl.ranged_cd > 0.0:
		var reload := clampf(1.0 - pl.shoot_cd / pl.ranged_cd, 0.0, 1.0)
		pos.y += 2.2 * pow(reload, 3.0)
		rot += 0.12 * sin(reload * PI)
	var muzzle_dist := maxf(8.0, float(inf.get("w", 16.0)) - float(inf.get("ax", 8.0)) - 1.0)
	return {
		"pos": pos, "rot": rot, "dir": dir, "muzzle": pos + dir * muzzle_dist,
		"front": sin(screen_a) > -0.35, "raise": 1.0,
	}


func _draw_ranged_flash(ci: CanvasItem, pl: Player, ranged_id: String, rp: Dictionary) -> void:
	if pl.kick_flash <= 0.0 or rp.is_empty():
		return
	var k := clampf(pl.kick_flash / 0.11, 0.0, 1.0)
	var m: Vector2 = rp.muzzle
	var d: Vector2 = rp.dir
	var side := Vector2(-d.y, d.x)
	var col := Color("#dce8ff")
	match ranged_id:
		"pistol":
			col = Color("#ffd08a")
		"gonne":
			col = Color("#ff9f3d")
		"caster":
			col = Color("#e2f09a")
	_soft(ci, m, 18.0, 18.0, Color(col.r, col.g, col.b, 0.55 * k))
	var star := PackedVector2Array([
		m + d * (8.0 * k), m + side * 2.2, m - d * 2.0, m - side * 2.2,
	])
	ci.draw_colored_polygon(star, Color(col.r, col.g, col.b, 0.9 * k))
	ci.draw_line(m - d * 4.0, m + d * 10.0 * k, Color(1.0, 0.95, 0.75, 0.8 * k), 1.0, true)
	ci.draw_line(m - side * 4.0 * k, m + side * 4.0 * k, Color(col.r, col.g, col.b, 0.75 * k), 1.0, true)


func _draw_player(ci: CanvasItem, game, hub, pl: Player, t: float) -> void:
	var foot3 := _p(pl.x, pl.y, pl.z)
	var melee_id := "flail"
	var ranged_id := "xbow"
	if game != null:
		melee_id = str(game.melee_id)
		ranged_id = str(game.ranged_id)
	elif hub != null:
		if str(hub.sel_melee) != "":
			melee_id = str(hub.sel_melee)
		if str(hub.sel_ranged) != "":
			ranged_id = str(hub.sel_ranged)
	var mst: Dictionary = WeaponData.melee(melee_id)
	var mkind := str(mst.kind)
	var weapon_spr := ""
	if mkind == "hatchet":
		weapon_spr = "hatchet"
	elif mkind == "maul":
		weapon_spr = "maul"
	elif mkind == "hammer":
		weapon_spr = "hammer"

	if pl.dead:
		if pl.dead_t >= 0.8:
			return
		var dk := clampf(pl.dead_t / 0.8, 0.0, 1.0)
		_soft(ci, _p(pl.x, pl.y), 20.0, 8.0, Color(0.48, 0.29, 0.16, 0.7))
		var pinf := Atlas.info("p_down")
		var ph := float(pinf.get("h", 44.0)) if not pinf.is_empty() else 44.0
		Style.draw_atlas(ci, "p_down", foot3, false, Color.WHITE, 0.0, ph * (1.0 - dk * 0.78))
		Style.sprite(ci, weapon_spr if weapon_spr != "" else "censer", foot3 + Vector2(16.0 * dk, -16.0 + 12.0 * dk), false, Color.WHITE, 1.0, 0.6 + dk * 1.1)
		return

	var pose := _player_pose(pl, t)
	var bobf := float(pose.bob)
	var look_i := clampi(pl.look, 0, Player.LOOKS.size() - 1)
	var spr := str(Player.LOOKS[look_i][0])
	var flipv := bool(pl.flip)
	var mod := Color(1, 1, 1, 1)
	var blink := pl.inv > 0.0 and pl.dash_t <= 0.0 and pl.flash <= 0.0 and int(t * 22.0) % 2 == 0
	if blink:
		mod.a = 0.5
	var flash := 0.0
	if pl.flash > 0.0:
		flash = 0.6 * clampf(pl.flash / 0.3, 0.0, 1.0)
	var hot := pl.charge >= 1.0 and pl.act == "wind" and int(t * 16.0) % 2 == 0
	var swinging := pl.act == "sweep" or pl.act == "whirl" or pl.act == "hurl"

	_soft(ci, _p(pl.x, pl.y), 15.0, 6.0, Color(0, 0, 0, 0.55))

	# Steel hangs from the hand in eight directional poses and leans into a
	# blow; hammer and maul are drawn behind or in front of the body by pose.
	var melee_front := false
	var melee_pivot := Vector2.ZERO
	var melee_rot := 0.0
	var melee_mod := Color.WHITE
	if weapon_spr != "":
		var h := _hammer_pose(pl, t)
		var wp: Dictionary = h
		if swinging and pl.act != "hurl":
			wp = _swing_pose(pl, h)
		elif mkind == "maul":
			wp = {"a": float(h.a) * 1.05, "dx": float(h.dx) * 1.2, "dy": float(h.dy) - 5.0, "front": h.front}
		elif mkind == "hatchet":
			wp = {"a": float(h.a) + 0.5, "dx": float(h.dx) + 2.0, "dy": float(h.dy) - 4.0, "front": h.front}
		# A barely visible idle sway keeps the held weapons alive between blows.
		if not swinging and pl.act != "wind" and pl.slam_t < 0.0:
			wp["a"] = float(wp.a) + sin(t * 2.4 + float(pl.look)) * 0.025
			wp["dy"] = float(wp.dy) + sin(t * 2.4) * 0.45
		melee_pivot = foot3 + Vector2(float(wp.dx), float(wp.dy) - bobf)
		melee_rot = float(wp.a)
		melee_mod = Color(1, 1, 1, 1)
		if mkind == "hammer":
			melee_mod = Color(1.0, 0.7, 0.36, 1.0)
		if hot:
			melee_mod = Color(1.45, 1.32, 1.08, 1.0)
		melee_front = bool(wp.front)
		if not melee_front:
			Style.sprite(ci, weapon_spr, melee_pivot, false, melee_mod, 1.0, melee_rot)

	var rspr := ""
	var rp: Dictionary = {}
	if ranged_id != "":
		rspr = str(WeaponData.sprite_for("ranged", WeaponData.ranged_kind(ranged_id)))
		if rspr != "":
			rp = _ranged_pose(pl, rspr, bobf, foot3)
			if not bool(rp.front):
				var ralpha := lerpf(0.9, 1.0, float(rp.raise))
				Style.sprite(ci, rspr, rp.pos, false, Color(1, 1, 1, ralpha), 1.0, float(rp.rot))

	# The robed body with the web shader's lean, rippling hem and alternating feet.
	Style.draw_atlas_posed(ci, spr, foot3 + Vector2(0.0, bobf), flipv, mod, flash, float(pose.tilt), int(pose.wave), int(pose.amp), float(pose.step))

	# Weapons aimed toward the camera are drawn over the robe; weapons aimed
	# away remain behind it, just like the melee weapon's front flag.
	if weapon_spr != "" and melee_front:
		Style.sprite(ci, weapon_spr, melee_pivot, false, melee_mod, 1.0, melee_rot)
	if not rp.is_empty() and bool(rp.front):
		Style.sprite(ci, rspr, rp.pos, false, Color.WHITE, 1.0, float(rp.rot))

	if mkind == "censer":
		_draw_chain(ci, pl)
		Style.sprite(ci, "censer_s", _p(pl.cx, pl.cy, pl.cz) + Vector2(0.0, 11.0), false, Color.WHITE, 1.0, float(pl.ca) - PI * 0.5)

	# Dash afterimages, oldest first.
	for gh in pl.ghosts:
		var gl := clampi(int(gh.look), 0, Player.LOOKS.size() - 1)
		var gp := _p(float(gh.x), float(gh.y), float(gh.get("z", pl.z)))
		Style.draw_atlas(ci, str(Player.LOOKS[gl][0]), gp, bool(gh.get("flip", Player.LOOKS[gl][1])), Color(0.82, 0.34, 0.12, 0.34 * (1.0 - float(gh.t) / 0.26)))

	_draw_weapon_trail(ci, pl, mkind)

	var gcol := Color(0.82, 0.88, 0.98)
	if mkind == "censer":
		gcol = Color(0.5, 0.68, 0.28) if pl.rot >= float(Content.ROT_TAINT) else Color(1.0, 0.58, 0.22)
	elif mkind == "hammer" or mkind == "maul":
		gcol = Color(1.0, 0.72, 0.36)
	var gr := 30.0 if swinging else 16.0
	_soft(ci, _p(pl.cx, pl.cy, pl.cz), gr, gr, Color(gcol.r, gcol.g, gcol.b, 0.5 if swinging else 0.26))

	# Muzzle flash of a shot just fired, at the barrel tip rather than the hand.
	if rspr != "":
		_draw_ranged_flash(ci, pl, ranged_id, rp)



func _draw_arc_trail(ci: CanvasItem, x: float, y: float, r: float, a0: float, a1: float, z: float, col: Color) -> void:
	if a1 - a0 < 0.03:
		return
	var n := 18
	var outer: Array = []
	var inner: Array = []
	for i in n + 1:
		var ang: float = lerpf(a0, a1, float(i) / float(n))
		outer.append(_p(x + cos(ang) * r, y + sin(ang) * r, z))
		inner.append(_p(x + cos(ang) * r * 0.36, y + sin(ang) * r * 0.36, z))
	for i in n:
		var fade: float = float(i) / float(n)
		ci.draw_colored_polygon(PackedVector2Array([inner[i], outer[i], outer[i + 1], inner[i + 1]]), Color(col.r, col.g, col.b, col.a * 0.5 * fade))
	ci.draw_polyline(PackedVector2Array(outer), Color(col.r, col.g, col.b, col.a), 2.5)


func _draw_foe_bars(ci: CanvasItem, game) -> void:
	for e in game.foes:
		if e.dead or e.gone or e.spawn > 0.0 or e.is_boss:
			continue
		var inf: Dictionary = Atlas.info(e.sprite_name())
		var up: float = float(inf.get("ay", 44.0)) if not inf.is_empty() else 44.0
		var top := _p(e.x, e.y, e.z).y - up - 6.0
		var cx := _p(e.x, e.y).x
		var w := 30.0 if not e.warden else 64.0
		var bar_y := top - 6.0
		if e.warden or e.elite or e.hp < e.max_hp - 0.01:
			Style.bar(ci, Rect2(cx - w * 0.5, bar_y, w, 3.0), float(e.hp) / maxf(1.0, float(e.max_hp)), Style.RUBRIC if not e.elite else Style.GOLD)
		# Ash marks still clinging to the foe.
		if e.ash > 0:
			for i in e.ash:
				var px := cx - float(e.ash - 1) * 4.5 + float(i) * 9.0
				ci.draw_rect(Rect2(px - 2.0, bar_y - 7.0, 4.0, 4.0), Style.GOLD, true)
				ci.draw_rect(Rect2(px - 2.0, bar_y - 7.0, 4.0, 1.0), Color(1, 0.95, 0.75, 0.8), true)
		if e.warden and e.name_ru != "" or (e.warden and e.name_en != ""):
			Style.text(ci, Fonts.head(), Vector2(cx, bar_y - 22.0), e.display_name(), 15, Style.BONE, 1, true)


func _draw_shots(ci: CanvasItem, game, t: float) -> void:
	for s in game.shots:
		var k := str(s.get("k", "bone"))
		var sx := float(s.x)
		var sy := float(s.y)
		var pos := _p(sx, sy, float(s.get("z", 16.0)))
		_soft(ci, _p(sx, sy, 0.0), 8.0, 4.0, Color(0, 0, 0, 0.4))
		var col := Color(1.0, 0.72, 0.34) if bool(s.friendly) else (Color(0.5, 0.72, 0.3) if k == "skull" else Color(0.95, 0.28, 0.18))
		_soft(ci, pos, 13.0, 13.0, Color(col.r, col.g, col.b, 0.55))
		var spr := "shard"
		var rot := 0.0
		var sc := 1.0
		match k:
			"bone":
				spr = "shard"
				rot = float(s.get("dist", 0.0)) * 0.09 + t * 6.0
				sc = 1.2
			"skull":
				spr = "skull"
				sc = 1.2
			"votive":
				spr = "votive"
				rot = sin(t * 8.0 + sx) * 0.3
				sc = 1.0
			_:
				spr = "bead"
				sc = 1.2
		Style.sprite(ci, spr, pos, false, Color(1, 1, 1, 1), sc, rot)


# ------------------------------------------------------------ ground hazards

func _draw_cone_warn(ci: CanvasItem, game, h: Dictionary) -> void:
	var o: Vector3 = game._haz_origin(h)
	var reach := float(h.r)
	var half := float(h.half)
	var wk: float = clampf(float(h.t) / maxf(0.01, float(h.warn)), 0.0, 1.0)
	var origin := _p(o.x, o.y, 4.0)
	var pts := PackedVector2Array()
	pts.append(origin)
	var n := 14
	for i in n + 1:
		var ang: float = o.z - half + (2.0 * half) * float(i) / float(n)
		pts.append(_p(o.x + cos(ang) * reach, o.y + sin(ang) * reach, 4.0))
	var col := Color(1.0, 0.42, 0.3)
	ci.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.06 + 0.14 * wk))
	var loop := pts.duplicate()
	loop.append(origin)
	ci.draw_polyline(loop, Color(col.r, col.g, col.b, 0.5 + 0.3 * wk), 1.5)
	# Inner timing wedge.
	var inner_pts := PackedVector2Array()
	inner_pts.append(origin)
	for i in n + 1:
		var ang2: float = o.z - half * wk + (2.0 * half * wk) * float(i) / float(n)
		inner_pts.append(_p(o.x + cos(ang2) * reach * 0.96, o.y + sin(ang2) * reach * 0.96, 4.0))
	if wk > 0.03:
		ci.draw_colored_polygon(inner_pts, Color(col.r, col.g, col.b, 0.1 + 0.12 * wk))


func _draw_line_warn(ci: CanvasItem, game, h: Dictionary) -> void:
	var o: Vector3 = game._haz_origin(h)
	var length := float(h.len)
	var halfw := float(h.halfw)
	var wk: float = clampf(float(h.t) / maxf(0.01, float(h.warn)), 0.0, 1.0)
	var ex := o.x + cos(o.z) * length
	var ey := o.y + sin(o.z) * length
	var sx := o.x
	var sy := o.y
	if bool(h.get("both", false)):
		sx = o.x - cos(o.z) * length
		sy = o.y - sin(o.z) * length
	var dx := -sin(o.z) * halfw
	var dy := cos(o.z) * halfw
	var poly := PackedVector2Array([_p(sx + dx, sy + dy, 4.0), _p(ex + dx, ey + dy, 4.0), _p(ex - dx, ey - dy, 4.0), _p(sx - dx, sy - dy, 4.0)])
	var col := Color(1.0, 0.46, 0.3)
	ci.draw_colored_polygon(poly, Color(col.r, col.g, col.b, 0.07 + 0.15 * wk))
	var loop := poly.duplicate()
	loop.append(poly[0])
	ci.draw_polyline(loop, Color(col.r, col.g, col.b, 0.5 + 0.3 * wk), 1.5)


func _draw_ground_fx(ci: CanvasItem, game, t: float) -> void:
	# Expanding floor rings and shock waves.
	for f in game.fx:
		var kind := str(f.get("kind", ""))
		if kind != "ring" and kind != "shock":
			continue
		var k: float = clampf(float(f.t) / maxf(0.01, float(f.dur)), 0.0, 1.0)
		var e: float = Iso.ease_out(k)
		var col: Color = f.get("color", Style.GOLD)
		var c := _p(float(f.x), float(f.y), float(f.get("z", 4.0)))
		var r: float = lerpf(float(f.get("r", 6.0)), float(f.get("r1", 40.0)), e)
		var a: float = (1.0 - k) * (0.85 if kind == "ring" else 0.55)
		if kind == "shock" and r > 2.0:
			ci.draw_colored_polygon(_ellipse_pts(c, r, r * 0.5, 28), Color(col.r, col.g, col.b, a * 0.18))
		_ring(ci, c, r, r * 0.5, Color(col.r, col.g, col.b, a), 3.0 if kind == "shock" else 2.0, 28)
	# Hazards lying on the floor.
	for h in game.hazards:
		match str(h.kind):
			"rot":
				var c1 := _p(float(h.x), float(h.y))
				var r1 := float(h.r)
				var fade: float = clampf(float(h.life) / 0.5, 0.0, 1.0)
				ci.draw_colored_polygon(_ellipse_pts(c1, r1, r1 * 0.5, 24), Color(0.1, 0.16, 0.07, 0.82 * fade))
				var pulse := 0.5 + 0.5 * sin(t * 3.0 + float(h.x))
				ci.draw_colored_polygon(_ellipse_pts(c1, r1 * 0.72, r1 * 0.36, 20), Color(0.32, 0.46, 0.16, (0.5 + 0.25 * pulse) * fade))
				_ring(ci, c1, r1, r1 * 0.5, Color(0.55, 0.7, 0.3, 0.35 * fade), 1.5, 24)
			"fire":
				var c2 := _p(float(h.x), float(h.y), 2.0)
				var r2 := float(h.r)
				var lf: float = clampf(float(h.life) / maxf(0.01, float(h.get("max_life", 2.2))), 0.0, 1.0)
				var fl: float = 0.85 + 0.15 * sin(t * 14.0 + float(h.x))
				_soft(ci, c2, r2 * 1.5, r2 * 0.8, Color(1.0, 0.55, 0.22, 0.3 * lf))
				ci.draw_colored_polygon(_ellipse_pts(c2, r2 * fl, r2 * 0.5 * fl, 22), Color(0.95, 0.46, 0.18, 0.42 * lf))
				ci.draw_colored_polygon(_ellipse_pts(c2, r2 * 0.6 * fl, r2 * 0.3 * fl, 18), Color(1.0, 0.8, 0.4, 0.45 * lf))
				for i in 5:
					var ang := float(i) * 1.3 + float(h.x)
					var fp := c2 + Vector2(cos(ang) * r2 * 0.5, sin(ang) * r2 * 0.22 - absf(sin(t * 9.0 + float(i))) * 10.0 * lf)
					Style.sprite(ci, "flame%d" % ((i + int(t * 10.0)) % 3), fp, false, Color(1, 1, 1, 0.85 * lf), 1.25)
			"circle":
				var c3 := _p(float(h.x), float(h.y), 4.0)
				var r3 := float(h.r)
				if not bool(h.get("resolved", false)):
					var wk: float = clampf(float(h.t) / maxf(0.01, float(h.warn)), 0.0, 1.0)
					var col := Color(1.0, 0.5, 0.32) if str(h.get("tone", "slam")) != "hand" else Color(1.0, 0.34, 0.26)
					ci.draw_colored_polygon(_ellipse_pts(c3, r3, r3 * 0.5, 26), Color(col.r, col.g, col.b, 0.07 + 0.12 * wk))
					_ring(ci, c3, r3, r3 * 0.5, Color(col.r, col.g, col.b, 0.55 + 0.35 * wk), 2.0, 26)
					_ring(ci, c3, r3 * (1.0 - 0.72 * wk), r3 * 0.5 * (1.0 - 0.72 * wk), Color(col.r, col.g, col.b, 0.8), 2.0, 22)
			"cone":
				_draw_cone_warn(ci, game, h)
			"line":
				_draw_line_warn(ci, game, h)
			"ring":
				var c4 := _p(float(h.x), float(h.y), 6.0)
				var r4 := float(h.r)
				_ring(ci, c4, r4, r4 * 0.5, Color(1.0, 0.45, 0.3, 0.75), 4.0, 32)


# ------------------------------------------------------------- air fx / labels

func _draw_slash(ci: CanvasItem, f: Dictionary, k: float) -> void:
	var col: Color = f.get("color", Color(1, 0.5, 0.3))
	var a := float(f.get("a", 0.0))
	var half := float(f.get("half", 0.8))
	var r := float(f.get("r", 60.0))
	var z := float(f.get("z", 16.0))
	var fx := float(f.x)
	var fy := float(f.y)
	var cur: float = a - half + (2.0 * half) * Iso.ease_out(minf(1.0, k * 1.5))
	var a0 := a - half
	var alpha: float = clampf(1.0 - k, 0.0, 1.0)
	var n := 16
	var outer: Array = []
	var inner: Array = []
	for i in n + 1:
		var ang: float = lerpf(a0, cur, float(i) / float(n))
		outer.append(_p(fx + cos(ang) * r, fy + sin(ang) * r, z))
		inner.append(_p(fx + cos(ang) * r * 0.42, fy + sin(ang) * r * 0.42, z))
	if cur - a0 > 0.03:
		for i in n:
			var fade: float = float(i) / float(n)
			ci.draw_colored_polygon(PackedVector2Array([inner[i], outer[i], outer[i + 1], inner[i + 1]]), Color(col.r, col.g, col.b, alpha * 0.42 * (0.35 + 0.65 * fade)))
		ci.draw_polyline(PackedVector2Array(outer), Color(col.r, col.g, col.b, alpha * 0.9), 2.5)


# ------------------------------------------------------------- atmosphere fx

## A small glowing icon above every open door leading somewhere unvisited.
func _draw_door_hints(ci: CanvasItem, game, t: float) -> void:
	if bool(game.locked):
		return
	for d in game.room.doors:
		if bool(d.get("hidden", false)) or bool(d.get("stairs_only", false)):
			continue
		var nid := int(d.get("to", -1))
		if nid < 0 or nid >= game.nodes.size():
			continue
		var target: Dictionary = game.nodes[nid]
		if bool(target.get("visited", false)):
			continue
		var kind := str(target.get("kind", ""))
		if not DOOR_HINTS.has(kind):
			continue
		var dir := str(d.get("dir", "n"))
		var z := (48.0 if dir == "n" or dir == "w" else 40.0) + sin(t * 2.6) * 2.0
		var p := _p(float(d.x), float(d.y), z)
		var col: Color = BEYOND_COL[kind]
		_soft(ci, p, 27.0, 27.0, Color(col.r, col.g, col.b, 0.42))
		_soft(ci, p, 12.0, 12.0, Color(1.0, 1.0, 1.0, 0.22))
		Style.sprite(ci, str(DOOR_HINTS[kind]), p, false, Color(1, 1, 1, 0.96), 1.0)


## Dust motes drift as real points in the room, catching the light as they rise.
func _draw_motes(ci: CanvasItem, room: RoomData, t: float) -> void:
	for m in _motes:
		var z := 8.0 + fposmod(float(m.z) + t * float(m.s), 96.0)
		var x := float(m.x) * room.w + sin(t * 0.4 + float(m.p)) * 16.0
		var y := float(m.y) * room.h + cos(t * 0.3 + float(m.p)) * 16.0
		var p := _p(x, y, z)
		if p.x < -8.0 or p.y < -8.0 or p.x > room.lu + 120.0 or p.y > room.lv * 0.5 + 160.0:
			continue
		var twinkle := 0.26 + 0.16 * (0.5 + 0.5 * sin(t * 1.7 + float(m.p) * 1.3))
		ci.draw_rect(Rect2(roundf(p.x), roundf(p.y), 1.5, 1.5), Color(1.0, 0.9, 0.72, twinkle), true)


## Moonlight falls through stained glass as widening, dusty shafts. The rose
## window of the bishop's hall gets a warmer beam of its own.
func _draw_shafts(ci: CanvasItem, room: RoomData, game, t: float) -> void:
	if room.shafts.is_empty():
		return
	var dawn := float(game.dawn) if game != null else 0.0
	var strength := 0.2 + dawn * 0.34
	for s in room.shafts:
		var p0 := Vector2(float(s.x0), float(s.y0))
		var p1 := Vector2(float(s.x1), float(s.y1))
		var axis := p1 - p0
		if axis.length() < 0.5:
			continue
		var nrm := Vector2(-axis.y, axis.x).normalized()
		var w0 := float(s.w0)
		var w1 := float(s.w1)
		var col: Color = s.get("c", Color(1.0, 0.72, 0.5))
		# Chunks along the beam let it fade with distance from the window.
		var chunks := 5
		for j in chunks:
			var k0 := float(j) / float(chunks)
			var k1 := float(j + 1) / float(chunks)
			var q0 := p0 + axis * k0
			var q1 := p0 + axis * k1
			var ww0 := lerpf(w0, w1, k0)
			var ww1 := lerpf(w0, w1, k1)
			var fade := (1.0 - 0.35 * (k0 + k1) * 0.5) * strength
			var layers := [[1.0, 0.30], [0.62, 0.25], [0.28, 0.20]]
			for layer in layers:
				var f := float(layer[0])
				var a := float(layer[1]) * fade
				var quad := PackedVector2Array([
					q0 + nrm * ww0 * f * 0.5, q0 - nrm * ww0 * f * 0.5,
					q1 - nrm * ww1 * f * 0.5, q1 + nrm * ww1 * f * 0.5,
				])
				ci.draw_colored_polygon(quad, Color(col.r, col.g, col.b, a))


func _draw_air_fx(ci: CanvasItem, game) -> void:
	for f in game.fx:
		var kind := str(f.get("kind", ""))
		if kind == "ring" or kind == "shock":
			continue
		var k: float = clampf(float(f.t) / maxf(0.01, float(f.dur)), 0.0, 1.0)
		var col: Color = f.get("color", Color(1, 1, 1))
		match kind:
			"burst":
				var n: int = maxi(1, int(f.get("n", 8)))
				var c := _p(float(f.x), float(f.y), float(f.get("z", 12.0)))
				var r: float = float(f.get("r", 20.0)) * Iso.ease_out(k)
				var sd: float = float(f.get("seed", 0.0))
				for i in n:
					var ang: float = sd + float(i) * TAU / float(n) + 0.3
					var sp := Vector2(cos(ang), sin(ang) * 0.62 - 0.22) * r
					var sz: float = maxf(1.0, 3.2 * (1.0 - k * 0.7))
					ci.draw_rect(Rect2(c.x + sp.x - sz * 0.5, c.y + sp.y - sz * 0.5 + k * k * 10.0, sz, sz), Color(col.r, col.g, col.b, 1.0 - k * 0.85), true)
			"puff":
				var c2 := _p(float(f.x), float(f.y), float(f.get("z", 8.0)))
				var r2: float = float(f.get("r", 12.0)) * (0.5 + 0.7 * Iso.ease_out(k))
				_soft(ci, c2 + Vector2(0, -k * 8.0), r2, r2 * 0.8, Color(col.r, col.g, col.b, (1.0 - k) * 0.6))
			"slash":
				_draw_slash(ci, f, k)
			"say":
				var c3 := _p(float(f.x), float(f.y), float(f.get("z", 30.0)) + 20.0 * Iso.ease_out(k))
				var a3: float = 1.0 - k * k
				Style.text(ci, Fonts.body(), c3 + Vector2(0, -9), str(f.get("text", "")), 17, Color(col.r, col.g, col.b, a3), 1, true)
	_draw_shots(ci, game, float(game.time))


# --------------------------------------------------------------------- lights

func _draw_lights() -> void:
	var st := _state()
	var room: RoomData = st.get("room", null)
	if room == null or _lights == null:
		return
	var ci: CanvasItem = _lights
	var game = st.get("game", null)
	var hub = st.get("hub", null)
	var pl: Player = st.player
	var t: float = float(hub.time) if hub != null else float(game.time)
	var th := _theme(room)
	var flame: Color = th.get("flame", Color(1.0, 0.7, 0.4))
	var lr := 1.0
	if game != null:
		lr = float(game.mods.get("lightRadius", 1.0))
	# The vessel's own ember.
	var ppos := _p(pl.x, pl.y, pl.z + 22.0 + (float(pl.bob) if not pl.dead else 0.0))
	var r0: float = (118.0 if game == null else 104.0) * lr
	if not pl.dead:
		_soft(ci, ppos, r0, r0 * 0.74, Color(1.0, 0.62, 0.34, 0.22))
		_soft(ci, ppos, r0 * 0.46, r0 * 0.36, Color(1.0, 0.78, 0.5, 0.2))
	if pl.flash > 0.0:
		_soft(ci, ppos, 74.0, 58.0, Color(1.0, 0.3, 0.2, 0.4 * clampf(pl.flash / 0.3, 0.0, 1.0)))
	# Candles.
	for c in room.candles:
		if not bool(c.lit):
			continue
		var f := _flick(c, t)
		var cp := _p(float(c.x), float(c.y), 34.0)
		var cr: float = (74.0 if game == null else 66.0) * lr
		_soft(ci, cp, cr * f, cr * 0.8 * f, Color(flame.r, flame.g, flame.b, 0.25))
		_soft(ci, cp, cr * 0.42 * f, cr * 0.34 * f, Color(1.0, 0.86, 0.6, 0.22))
	# Hub altars and gate.
	if hub != null and room.hub.has("spots"):
		for sp in room.hub.spots:
			var c2 := _p(float(sp.x), float(sp.y), 46.0)
			var pulse := 0.86 + 0.14 * sin(t * 2.2 + float(sp.x) * 0.04)
			_soft(ci, c2, 94.0 * pulse, 66.0 * pulse, Color(1.0, 0.8, 0.5, 0.22))
		if room.hub.has("exit"):
			var ex: Dictionary = room.hub.exit
			var ec := _p(float(ex.x), float(ex.y), 62.0)
			var ecol := Color(1.0, 0.84, 0.5, 0.36) if hub.ready() else Color(0.9, 0.3, 0.22, 0.2)
			_soft(ci, ec, 76.0, 88.0, ecol)
	if game != null:
		for h in game.hazards:
			var hk := str(h.kind)
			if hk == "fire":
				var fc := _p(float(h.x), float(h.y), 18.0)
				var fr: float = float(h.r) * (1.6 + 0.2 * sin(t * 12.0 + float(h.x)))
				_soft(ci, fc, fr, fr * 0.8, Color(1.0, 0.6, 0.28, 0.3))
			elif hk == "circle" and not bool(h.get("resolved", false)):
				var wc := _p(float(h.x), float(h.y), 14.0)
				var wr: float = float(h.r) * 1.3
				_soft(ci, wc, wr, wr * 0.8, Color(1.0, 0.45, 0.3, 0.1))
		for s in game.shots:
			var sc := _p(float(s.x), float(s.y), float(s.get("z", 16.0)))
			if bool(s.friendly):
				_soft(ci, sc, 26.0, 26.0, Color(1.0, 0.7, 0.3, 0.42))
			else:
				_soft(ci, sc, 22.0, 22.0, Color(0.92, 0.24, 0.16, 0.4))
		if game.boss != null and not game.boss.gone:
			var bc := _p(game.boss.x, game.boss.y, game.boss.z + 64.0)
			_soft(ci, bc, 150.0, 130.0, Color(0.85, 0.5, 0.9, 0.16))
		# A pool of gold where the warden's gate opens.
		if not room.exit.is_empty() and game.room != null:
			var gc := _p(float(room.exit.x), float(room.exit.y), 24.0)
			_soft(ci, gc, 80.0, 80.0, Color(1.0, 0.82, 0.46, 0.4))
		# Dawn breaks warm across the hall.
		if game.dawn > 0.0:
			var dk: float = clampf(game.dawn, 0.0, 1.0)
			_soft(ci, Vector2(80.0, -60.0), 620.0, 420.0, Color(1.0, 0.82, 0.6, 0.42 * dk))
