class_name RoomData
extends RefCounted
## One room: footprint, standing stone, candle stands, doors, waves, pools.
## Ported and simplified from src/game/dungeon.ts (buildRoom / makeWaves).

const NAV := 16

## Footprint in world units, blows to break, and the atlas sprite used to draw it.
const BODY := {
	"pillar": {"w": 24.0, "h": 24.0, "hp": 0, "spr": "pillar"},
	"statue": {"w": 32.0, "h": 32.0, "hp": 0, "spr": "statue"},
	"sarcophagus": {"w": 93.0, "h": 40.0, "hp": 0, "spr": "sarcophagus"},
	"altar": {"w": 90.0, "h": 40.0, "hp": 0, "spr": "altar"},
	"throne": {"w": 58.0, "h": 40.0, "hp": 0, "spr": "throne"},
	"urn": {"w": 15.0, "h": 15.0, "hp": 1, "spr": "urn"},
	"heap": {"w": 38.0, "h": 32.0, "hp": 2, "spr": "heap"},
	"pedestal": {"w": 38.0, "h": 30.0, "hp": 0, "spr": "pedestal"},
}

## Lengths of the northern and western wall, in columns.
const SIZES := {
	# The armoury is the one deliberate rectangular room. Every dungeon room
	# below is larger and uses the cave/tunnel footprint built in _make_cave().
	"hub": [[512.0, 448.0]],
	"start": [[448.0, 352.0]],
	"combat": [[576.0, 352.0], [640.0, 352.0], [512.0, 416.0], [576.0, 416.0], [704.0, 352.0], [512.0, 480.0]],
	"relic": [[448.0, 352.0]],
	"chapel": [[448.0, 352.0]],
	"warden": [[640.0, 416.0], [576.0, 480.0]],
	"boss": [[640.0, 480.0]],
	"basement": [[576.0, 416.0], [640.0, 416.0]],
}

const POOLS_LIST := [
	[["ossicle", 5.0], ["penitent", 4.0]],
	[["ossicle", 4.0], ["penitent", 4.0], ["snuffer", 3.0], ["chandler", 4.0]],
	[["ossicle", 3.0], ["penitent", 3.0], ["snuffer", 3.0], ["chandler", 3.0], ["chorister", 4.0]],
	[["ossicle", 3.0], ["penitent", 4.0], ["snuffer", 2.0], ["chandler", 3.0], ["chorister", 3.0], ["sexton", 3.0]],
]
const COST := {"ossicle": 1.0, "penitent": 2.0, "snuffer": 2.0, "chandler": 3.0, "chorister": 4.0, "sexton": 6.0, "bishop": 99.0}
const LIMIT := {"sexton": 1, "snuffer": 2, "chandler": 2, "chorister": 2}

var kind := "combat"
var id := 0
var links: Dictionary = {}
var w := 400.0
var h := 400.0
var lu := 300.0
var lv := 300.0
var wall := 128.0
var hour := 0
var loop := 0
var depth := 0
var props: Array = []
var solids: Array = []
var dais: Array = []
var candles: Array = []
var doors: Array = []
var pools: Array = []
## Stained-glass windows, banners and shutters on the north and west walls.
## `c` is the distance along the wall in world pixels.
var panes: Array = []
## Light shafts in room-screen pixels: {x0, y0, x1, y1, w0, w1, c}.
var shafts: Array = []
var waves: Array = []
var altar: Dictionary = {}
var exit: Dictionary = {}
var hub: Dictionary = {}
## A cave room is the union of overlapping rectangular tunnels and chambers.
## Keeping the footprint as data lets collision and rendering agree on the same
## irregular, non-square walkable area.
var is_cave := false
var cave_sections: Array = []
var cave_rocks: Array = []
var _lanes: Array = []
var _rng: Iso.Rng = null


static func build(node: Dictionary, p_hour: int, p_loop: int, rng: Iso.Rng) -> RoomData:
	var r := RoomData.new()
	r.id = int(node.get("id", 0))
	r.kind = str(node.get("kind", "combat"))
	r.links = node.get("links", {}).duplicate()
	r.hour = p_hour
	r.loop = p_loop
	r.depth = p_hour + p_loop * 5
	r._rng = rng
	var sizes: Array = SIZES.get(r.kind, SIZES["combat"])
	var lu_lv: Array = rng.pick(sizes)
	r.lu = float(lu_lv[0])
	r.lv = float(lu_lv[1])
	r.w = r.lu * Iso.AX
	r.h = r.lv * Iso.AX
	var cx := r.w * 0.5
	var cy := r.h * 0.5
	r.wall = 160.0 if r.kind == "boss" else (112.0 if r.kind != "hub" else 128.0)
	r.is_cave = r.kind != "hub"
	var spots := {"n": [cx, 0.0], "s": [cx, r.h], "w": [0.0, cy], "e": [r.w, cy]}
	for d in r.links:
		var to := int(r.links[d])
		var sp: Array = spots[d]
		r.doors.append({"dir": d, "to": to, "x": float(sp[0]), "y": float(sp[1]), "open": true, "hidden": false})
	r._lanes = [
		Rect2(cx - 48.0, -10.0, 96.0, 96.0), Rect2(cx - 48.0, r.h - 86.0, 96.0, 96.0),
		Rect2(-10.0, cy - 48.0, 96.0, 96.0), Rect2(r.w - 86.0, cy - 48.0, 96.0, 96.0),
	]
	if r.is_cave:
		r._make_cave(rng)
	r._layout(node, rng)
	r._place_candles(node, rng)
	r._build_wall_panes()
	if r.kind == "combat" and r.hour > 0:
		var n := rng.int_range(0, mini(3, 1 + r.hour))
		for i in n:
			var px := rng.range_f(r.w * 0.18, r.w * 0.82)
			var py := rng.range_f(r.h * 0.2, r.h * 0.82)
			var ok := true
			for q in r.pools:
				if Vector2(q.x, q.y).distance_to(Vector2(px, py)) < 120.0:
					ok = false
			if ok:
				r.pools.append({"x": px, "y": py, "r": rng.range_f(26.0, 42.0), "seed": rng.range_f(0.0, 99.0)})
	r.waves = r._make_waves(node, p_hour, p_loop, rng)
	return r


## Builds a cross-like cave: a broad chamber with narrower tunnels leading to
## the doors, plus offset alcoves so no dungeon room is a plain rectangle.
func _make_cave(rng: Iso.Rng) -> void:
	var cx := w * 0.5
	var cy := h * 0.5
	var arm_w := clampf(w * 0.20, 92.0, 150.0)
	var arm_h := clampf(h * 0.20, 92.0, 150.0)
	cave_sections = [
		Rect2(w * 0.14, h * 0.14, w * 0.72, h * 0.72),
		Rect2(0.0, cy - arm_h * 0.5, w, arm_h),
		Rect2(cx - arm_w * 0.5, 0.0, arm_w, h),
	]
	# The alcoves overlap the main tunnels; they widen the silhouette without
	# creating isolated pockets that the player could not reach.
	if rng.chance(0.5):
		cave_sections.append(Rect2(w * 0.055, h * 0.22, w * 0.25, h * 0.25))
		cave_sections.append(Rect2(w * 0.70, h * 0.53, w * 0.25, h * 0.25))
	else:
		cave_sections.append(Rect2(w * 0.70, h * 0.20, w * 0.25, h * 0.25))
		cave_sections.append(Rect2(w * 0.055, h * 0.53, w * 0.25, h * 0.25))
	# Small non-colliding rock accents are rendered along the cave rim. They
	# make the outline read as stone rather than as a tiled rectangular slab.
	for i in 18:
		var sr: Rect2 = cave_sections[i % cave_sections.size()]
		var side := rng.int_range(0, 3)
		var x := rng.range_f(sr.position.x + 8.0, sr.end.x - 8.0)
		var y := rng.range_f(sr.position.y + 8.0, sr.end.y - 8.0)
		if side == 0:
			y = sr.position.y + 5.0
		elif side == 1:
			y = sr.end.y - 5.0
		elif side == 2:
			x = sr.position.x + 5.0
		else:
			x = sr.end.x - 5.0
		cave_rocks.append({"x": x, "y": y, "r": rng.range_f(5.0, 13.0), "seed": rng.range_f(0.0, 99.0)})


## Wall decoration and the shafts that fall from every stained-glass lancet.
## Mirrors paint.ts: bays sit between pilasters, avoid doors and follow the
## hour's theme (cells at Compline, banners at Matins, glass otherwise).
func _build_wall_panes() -> void:
	panes.clear()
	shafts.clear()
	# Cave walls are rough stone, not rectangular stained-glass halls.
	if is_cave:
		return
	if kind == "boss":
		# One great rose window above the bishop's throne.
		var cs := w * 0.5 * Iso.C
		var zc := wall - 44.0
		shafts.append({
			"x0": cs, "y0": cs * 0.5 - zc,
			"x1": cs + 14.0 - 218.0, "y1": (cs + 14.0 + 218.0) * 0.5,
			"w0": 32.0 * 0.8, "w1": 32.0 * 2.1, "c": Color(1.0, 0.72, 0.5),
		})
		return
	var free: Array = []
	for face in ["n", "w"]:
		var length: float = lu if face == "n" else lv
		var mid: float = length * 0.5
		var has_door := links.has(face)
		var first: float = mid - 38.0 - ceilf((mid - 38.0) / 64.0) * 64.0
		var c: float = first
		while c < length:
			if c >= 4.0 and c + 12.0 <= length:
				var bay: float = c + 38.0
				if bay > 26.0 and bay < length - 26.0 and not (has_door and absf(bay - mid) < 40.0):
					free.append({"face": face, "screen": bay, "c": bay * Iso.AX})
			c += 64.0
	# Shuffle into a stable per-room order so glass, cells and banners spread
	# over both visible walls without changing the floor's gameplay RNG.
	var decor_rng := Iso.Rng.new((int(lu) * 73856093) ^ (int(lv) * 19349663) ^ (hour + 1) * 83492791 ^ hash(kind))
	(decor_rng as Iso.Rng).shuffle(free)
	for i in free.size():
		var f: Dictionary = free[i]
		var pane := {}
		if kind == "warden" or kind == "chapel":
			if i % 2 == 1:
				pane = {"z": 46.0, "half": 11.0, "high": 58.0, "kind": "glass"}
			else:
				pane = {"z": wall - 92.0, "half": 13.0, "high": 66.0, "kind": "banner"}
		elif hour == 1:
			if i < 4:
				pane = {"z": 0.0, "half": 19.0, "high": 72.0, "kind": "cell"}
		elif hour == 3:
			if i < 3:
				pane = {"z": wall - 92.0, "half": 13.0, "high": 66.0, "kind": "banner"}
		elif i < 3:
			pane = {"z": 44.0, "half": 11.0, "high": 60.0, "kind": "glass"}
		if pane.is_empty():
			continue
		pane["face"] = str(f.face)
		pane["c"] = float(f.c)
		pane["screen"] = float(f.screen)
		pane["seed"] = i
		panes.append(pane)
		if str(pane.kind) == "glass":
			# Where a lancet's moonlight lands on the floor (paint.ts).
			var z := float(pane.z)
			var hi := float(pane.high)
			var half := float(pane.half)
			var out := (z + hi * 0.42 - 8.0) / 0.6
			var sc := float(pane.screen) + 0.2 * out
			var s := 1.0 if str(pane.face) == "n" else -1.0
			shafts.append({
				"x0": float(pane.screen) * s,
				"y0": float(pane.screen) * 0.5 - z - hi * 0.5,
				"x1": (sc - out) * s,
				"y1": (sc + out) * 0.5,
				"w0": half + 3.0,
				"w1": half * 2.0 + 9.0,
				"c": Content.theme_for(hour, kind == "hub").moon,
			})


func _hits(a: Rect2, b: Rect2, gap: float) -> bool:
	return a.position.x < b.position.x + b.size.x + gap and a.position.x + a.size.x + gap > b.position.x \
		and a.position.y < b.position.y + b.size.y + gap and a.position.y + a.size.y + gap > b.position.y


func _put(k: String, x: float, y: float, gap: float = 40.0, force: bool = false, along: bool = true) -> bool:
	var f: Dictionary = BODY[k]
	var fw := float(f.w) if along else float(f.h)
	var fh := float(f.h) if along else float(f.w)
	var s := Rect2(x - fw * 0.5, y - fh * 0.5, fw, fh)
	if is_cave and not cave_rect_free(s, 3.0):
		return false
	if not force:
		if s.position.x < 14.0 or s.position.x + s.size.x > w - 5.0 or s.position.y < 14.0 or s.position.y + s.size.y > h - 5.0:
			return false
		for l in _lanes:
			if _hits(s, l, 2.0):
				return false
		for o in solids:
			if _hits(s, o, gap):
				return false
	props.append({"k": k, "x": x, "y": y, "along": along, "flip": _rng.chance(0.5), "hp": int(f.hp), "solid": s, "dead": false, "shake": 0.0, "spr": str(f.spr)})
	solids.append(s)
	return true


func _raise(x: float, y: float, hu: float, hv: float, steps: int) -> void:
	dais.append({"u0": x / Iso.AX - hu, "v0": y / Iso.AX - hv, "u1": x / Iso.AX + hu, "v1": y / Iso.AX + hv, "steps": steps})


func _layout(node: Dictionary, rng: Iso.Rng) -> void:
	var cx := w * 0.5
	var cy := h * 0.5
	if kind == "hub":
		# One armoury hall, with a physical pedestal for every weapon. The vow
		# remains in the loadout bar, rather than taking a third altar's place.
		var ids: Array = []
		for weapon_id in Content.MELEE:
			ids.append(str(weapon_id))
		for weapon_id in Content.RANGED:
			ids.append(str(weapon_id))
		var spots: Array = []
		for i in ids.size():
			var col := i % 4
			var row := i / 4
			var x := w * (0.16 + float(col) * 0.226)
			var y := h * (0.30 + float(row) * 0.34)
			_put("pedestal", x, y, 0.0, true)
			spots.append({"k": "melee" if i < 4 else "ranged", "id": str(ids[i]), "x": x, "y": y, "z": 0.0})
		for ab in [[0.07, 0.12], [0.93, 0.12], [0.07, 0.82], [0.93, 0.82]]:
			_put("pillar", w * ab[0], h * ab[1])
		for ab in [[0.12, 0.90], [0.88, 0.90]]:
			_put("urn", w * ab[0], h * ab[1], 12.0)
		hub = {"spots": spots, "exit": {"x": cx, "y": 0.0}}
	elif kind == "start":
		_raise(cx, cy, 62.0, 46.0, 2)
		_put("sarcophagus", cx, cy, 0.0, true)
		_put("statue", w * 0.2, h * 0.2)
		_put("statue", w * 0.82, h * 0.2)
		_put("statue", w * 0.2, h * 0.82)
		_put("urn", w * 0.72, h * 0.76, 10.0)
		_put("urn", w * 0.78, h * 0.7, 6.0)
		_put("heap", w * 0.88, h * 0.88, 10.0)
	elif kind == "relic":
		_raise(cx, cy, 60.0, 44.0, 2)
		_put("altar", cx, cy, 0.0, true)
		for ab in [[0.18, 0.2], [0.82, 0.2], [0.18, 0.82]]:
			_put("pillar", w * ab[0], h * ab[1])
		_put("heap", w * 0.86, h * 0.86, 10.0)
		altar = {"x": cx, "y": cy, "z": 0.0, "kind": "relic", "used": bool(node.get("relic_used", false)), "touched": false}
	elif kind == "chapel":
		_raise(cx, cy, 48.0, 44.0, 2)
		# The central table is the interaction point for the chapel blessings.
		_put("altar", cx, cy, 0.0, true)
		for ab in [[0.2, 0.2], [0.8, 0.2], [0.2, 0.8], [0.8, 0.8]]:
			_put("pillar", w * ab[0], h * ab[1])
		altar = {"x": cx, "y": cy, "z": 0.0, "kind": "chapel", "used": bool(node.get("chapel_used", false)), "armed": true, "touched": false}
	elif kind == "basement":
		_raise(cx, cy, 68.0, 48.0, 1)
		_put("sarcophagus", cx, cy, 0.0, true)
		for ab in [[0.22, 0.30], [0.78, 0.30], [0.22, 0.76], [0.78, 0.76]]:
			_put("pillar", w * ab[0], h * ab[1])
	elif kind == "boss":
		dais.append({"u0": lu * 0.5 - 56.0, "v0": -60.0, "u1": lu * 0.5 + 56.0, "v1": 66.0, "steps": 2})
		# A north link is the descent to the basement. Keep its approach clear
		# instead of leaving the decorative throne across the doorway.
		var throne_x := cx
		var throne_y := 30.0
		if node.links.has("n"):
			throne_x = cx - 150.0
			throne_y = 120.0
		_put("throne", throne_x, throne_y, 0.0, true)
		for ab in [[0.16, 0.36], [0.84, 0.36], [0.16, 0.84], [0.84, 0.84]]:
			_put("pillar", w * ab[0], h * ab[1])
	elif kind == "warden":
		for ab in [[0.2, 0.24], [0.8, 0.24], [0.2, 0.78], [0.8, 0.78]]:
			_put("pillar", w * ab[0], h * ab[1])
		_put("statue", w * 0.32, 34.0)
		_put("statue", w * 0.68, 34.0)
	else:
		var layout := rng.int_range(0, 6)
		if layout == 0:
			var n := int(round(lu / 150.0))
			for i in n:
				for b in [0.28, 0.72]:
					_put("pillar", w * ((i + 0.75) / (n + 0.5)), h * b)
		elif layout == 1:
			_raise(cx, cy, 58.0, 40.0, 1)
			_put("sarcophagus", cx, cy, 0.0, true)
			for ab in [[0.22, 0.24], [0.78, 0.24], [0.22, 0.78], [0.78, 0.78]]:
				_put("pillar", w * ab[0], h * ab[1])
		elif layout == 2:
			for a in [0.2, 0.42, 0.62, 0.84]:
				for b in [0.27, 0.74]:
					_put("sarcophagus", w * a, h * b, 34.0, false, false)
		elif layout == 3:
			for i in 6:
				_put("pillar", cx + cos(i / 6.0 * TAU + 0.4) * w * 0.27, cy + sin(i / 6.0 * TAU + 0.4) * h * 0.29)
		elif layout == 4:
			_put("statue", w * 0.28, h * 0.3)
			_put("statue", w * 0.72, h * 0.3)
			_put("heap", cx, cy)
			_put("sarcophagus", w * 0.26, h * 0.78)
			_put("sarcophagus", w * 0.76, h * 0.72, 34.0, false, false)
		elif layout == 5:
			_raise(cx, cy, 74.0, 60.0, 2)
			for ab in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
				_put("pillar", cx + ab[0] * 62.0, cy + ab[1] * 44.0, 20.0, true)
		else:
			var tries := 0
			while tries < 26 and solids.size() < 7:
				tries += 1
				var kk: String = rng.pick(["pillar", "pillar", "heap", "sarcophagus"])
				_put(kk, rng.range_f(w * 0.1, w * 0.9), rng.range_f(h * 0.12, h * 0.9), 52.0, false, rng.chance(0.5))
	if kind == "combat" or kind == "warden":
		for i in 3:
			_put("heap", rng.pick([36.0, w - 26.0, rng.range_f(w * 0.1, w * 0.9)]), 34.0 if rng.chance(0.5) else h - 24.0, 14.0)
		var urns := rng.int_range(4, 7)
		var guard := 0
		while guard < 40 and _count_props("urn") < urns:
			guard += 1
			var on_wall := rng.chance(0.5)
			if on_wall:
				_put("urn", rng.pick([24.0, w - 16.0]), rng.range_f(24.0, h - 16.0), 5.0)
			else:
				_put("urn", rng.range_f(w * 0.05, w * 0.95), rng.pick([24.0, h - 16.0]), 5.0)


func _count_props(k: String) -> int:
	var n := 0
	for p in props:
		if p.k == k:
			n += 1
	return n


func _place_candles(node: Dictionary, rng: Iso.Rng) -> void:
	var cx := w * 0.5
	var share := 1.0
	if kind == "boss" or kind == "hub" or kind == "warden":
		share = 1.0
	elif kind == "start" or node.get("cleared", false):
		share = 0.55 if kind == "start" else 1.0
	else:
		share = [0.58, 0.5, 0.42, 0.36, 1.0][clampi(hour, 0, 4)]
	var options: Array = [
		[w * 0.14, 27.0], [w * 0.34, 27.0], [w * 0.66, 27.0], [w * 0.86, 27.0],
		[27.0, h * 0.16], [27.0, h * 0.34], [27.0, h * 0.68], [27.0, h * 0.88],
		[w * 0.26, h - 20.0], [w * 0.74, h - 20.0], [w - 20.0, h * 0.24], [w - 20.0, h * 0.76],
	]
	for p in props:
		if p.k == "pillar" or p.k == "sarcophagus" or p.k == "statue":
			var s := -1.0 if rng.chance(0.5) else 1.0
			var sr: Rect2 = p.solid
			if rng.chance(0.5):
				options.append([p.x + s * (sr.size.x * 0.5 + 17.0), p.y + 6.0])
			else:
				options.append([p.x + 6.0, p.y + s * (sr.size.y * 0.5 + 17.0)])
	var stands: Array = []
	var want := 10 if kind == "hub" else 9 if kind == "boss" else rng.int_range(7, 9) if (kind == "combat" or kind == "warden") else 6
	var shuffled: Array = rng.shuffle(options)
	for opt in shuffled:
		if stands.size() >= want:
			break
		var x := float(opt[0])
		var y := float(opt[1])
		if x < 20.0 or x > w - 14.0 or y < 20.0 or y > h - 14.0:
			continue
		if is_cave and not cave_contains(x, y, 12.0):
			continue
		var me := Rect2(x - 7.0, y - 7.0, 14.0, 14.0)
		var ok := true
		for l in _lanes:
			if _hits(me, l, -10.0):
				ok = false
		for o in solids:
			if _hits(me, o, 1.0):
				ok = false
		for st in stands:
			if Vector2(st[0], st[1]).distance_to(Vector2(x, y)) < 110.0:
				ok = false
		if not ok:
			continue
		stands.append([round(x), round(y)])
	for i in stands.size():
		var lit: bool = float(i) / float(maxi(1, stands.size())) < share
		candles.append({"x": float(stands[i][0]), "y": float(stands[i][1]), "lit": lit, "seed": rng.range_f(0.0, 99.0), "flick": 1.0, "delay": 0.0})
	# Keep all stands lit in the hub, so the armoury glows.
	if kind == "hub":
		for c in candles:
			c.lit = true
	# If the regular stands did not fit, use a verified free position rather
	# than dropping a candle into a wall or outside a cave tunnel.
	if candles.is_empty():
		var fallback := Vector2(-1.0, -1.0)
		var candidates: Array = [
			Vector2(cx, h * 0.25), Vector2(cx, h * 0.75), Vector2(cx, h * 0.5),
			Vector2(cx * 0.5, 40.0), Vector2(w * 0.5, 40.0),
		]
		for candidate in candidates:
			if point_free(float(candidate.x), float(candidate.y), 8.0):
				fallback = candidate
				break
		if fallback.x < 0.0:
			for iy in range(1, 8):
				for ix in range(1, 8):
					var candidate := Vector2(w * float(ix) / 8.0, h * float(iy) / 8.0)
					if point_free(candidate.x, candidate.y, 8.0):
						fallback = candidate
						break
				if fallback.x >= 0.0:
					break
		if fallback.x >= 0.0:
			candles.append({"x": fallback.x, "y": fallback.y, "lit": true, "seed": 3.0, "flick": 1.0, "delay": 0.0})


func _make_waves(node: Dictionary, p_hour: int, p_loop: int, rng: Iso.Rng) -> Array:
	var d := p_hour + p_loop * 5
	if kind == "warden":
		var wd: Dictionary = Content.HOURS[clampi(p_hour, 0, 4)].warden
		var wave: Array = [{"kind": str(wd.kind), "elite": true, "warden": true}]
		for i in 2 + mini(3, int(floor(d / 2.0))):
			wave.append({"kind": "ossicle", "elite": false, "warden": false})
		return [wave]
	if kind != "combat":
		return []
	if d == 0 and int(node.get("step", 0)) == 1:
		return [
			[{"kind": "ossicle", "elite": false, "warden": false}, {"kind": "ossicle", "elite": false, "warden": false}, {"kind": "ossicle", "elite": false, "warden": false}],
			[{"kind": "penitent", "elite": false, "warden": false}, {"kind": "penitent", "elite": false, "warden": false}],
		]
	var budget := 5.5 + d * 2.3 + int(node.get("step", 1)) * 1.2
	var count := 3 if budget > 11.0 else 2
	var pool: Array = POOLS_LIST[clampi(p_hour, 0, 3)]
	var out: Array = []
	for wi in count:
		var b: float = (budget / float(count)) * (0.85 + wi * 0.2)
		var wave: Array = []
		while b >= 1.0 and wave.size() < 8:
			var fit: Array = []
			for entry in pool:
				var kk: String = entry[0]
				if float(COST[kk]) <= b + 0.6 and _count_in(wave, kk) < int(LIMIT.get(kk, 9)):
					fit.append(entry)
			if fit.is_empty():
				break
			var total := 0.0
			for f in fit:
				total += float(f[1])
			var roll := rng.next() * total
			var chosen: String = str(fit[0][0])
			for f in fit:
				roll -= float(f[1])
				if roll <= 0.0:
					chosen = str(f[0])
					break
			var elite: bool = d > 0 and rng.chance(0.05 + d * 0.03)
			wave.append({"kind": chosen, "elite": elite, "warden": false})
			b -= float(COST[chosen]) + (1.5 if elite else 0.0)
		out.append(wave)
	return out


func _count_in(wave: Array, k: String) -> int:
	var n := 0
	for e in wave:
		if e.kind == k:
			n += 1
	return n


# ------------------------------------------------------------------ geometry

## True when a point belongs to the union of cave tunnels. The margin is used
## by bodies and props to keep their complete footprint inside the stone.
func cave_contains(x: float, y: float, margin: float = 0.0) -> bool:
	if not is_cave:
		return true
	for section in cave_sections:
		var sr: Rect2 = section
		if x >= sr.position.x + margin and x <= sr.end.x - margin \
			and y >= sr.position.y + margin and y <= sr.end.y - margin:
			return true
	return false


func cave_rect_free(rc: Rect2, margin: float = 0.0) -> bool:
	if not is_cave:
		return true
	# Sampling the centre, edges and corners is enough for the rectangular
	# props used here and also handles overlapping tunnel sections.
	for ix in 3:
		for iy in 3:
			var x := lerpf(rc.position.x, rc.end.x, float(ix) * 0.5)
			var y := lerpf(rc.position.y, rc.end.y, float(iy) * 0.5)
			if not cave_contains(x, y, margin):
				return false
	return true


func cave_circle_free(x: float, y: float, r: float) -> bool:
	if not is_cave:
		return true
	if not cave_contains(x, y, r):
		return false
	for i in 8:
		var a := float(i) * TAU / 8.0
		if not cave_contains(x + cos(a) * r, y + sin(a) * r, 0.0):
			return false
	return true


func _nearest_free_point(p: Vector2, r: float) -> Vector2:
	if point_free(p.x, p.y, r):
		return p
	var best := Vector2(-1.0, -1.0)
	var best_d := 1.0e20
	if is_cave:
		# Project onto each tunnel section first; this preserves the nearest
		# natural doorway/corridor position instead of jumping to a grid cell.
		for section in cave_sections:
			var sr: Rect2 = section
			var pad := minf(r + 5.0, minf(sr.size.x, sr.size.y) * 0.45)
			var q := Vector2(
				clampf(p.x, sr.position.x + pad, sr.end.x - pad),
				clampf(p.y, sr.position.y + pad, sr.end.y - pad)
			)
			if not point_free(q.x, q.y, r):
				continue
			var d := q.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = q
	# Overlapping solids can defeat a single projection. A geometry-aware grid
	# fallback handles those cases for both rectangular and cave rooms.
	for iy in range(1, 9):
		for ix in range(1, 9):
			var q := Vector2(w * float(ix) / 9.0, h * float(iy) / 9.0)
			if not point_free(q.x, q.y, r):
				continue
			var d := q.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = q
	return best if best.x >= 0.0 else p


func _nearest_cave_point(p: Vector2, r: float) -> Vector2:
	return _nearest_free_point(p, r)


func rect_blocked(rc: Rect2) -> bool:
	if is_cave and not cave_rect_free(rc, 0.0):
		return true
	if rc.position.x < 0.0 or rc.position.y < 0.0 or rc.position.x + rc.size.x > w or rc.position.y + rc.size.y > h:
		return true
	for s in _all_solids():
		if rc.intersects(s):
			return true
	return false


func _all_solids() -> Array:
	var out: Array = []
	for s in solids:
		out.append(s)
	for p in props:
		if not p.dead and int(p.hp) > 0:
			out.append(p.solid)
	return out


func point_free(x: float, y: float, r: float) -> bool:
	if is_cave:
		if not cave_circle_free(x, y, r):
			return false
	elif x < r + 4.0 or y < r + 4.0 or x > w - r - 4.0 or y > h - r - 4.0:
		return false
	for s in _all_solids():
		var sr: Rect2 = s
		var nx := clampf(x, sr.position.x, sr.position.x + sr.size.x)
		var ny := clampf(y, sr.position.y, sr.position.y + sr.size.y)
		if (nx - x) * (nx - x) + (ny - y) * (ny - y) < r * r:
			return false
	return true


## Pushes a circle out of walls and stone, keeping it inside the room.
func resolve(pos: Vector2, r: float) -> Vector2:
	var p := pos
	if is_cave:
		p = _nearest_cave_point(p, r)
	else:
		var mx := 26.0
		var my_top := 34.0
		var my_bot := 18.0
		p.x = clampf(p.x, mx + r, w - mx - r)
		p.y = clampf(p.y, my_top + r, h - my_bot - r)
	for pass_i in 2:
		for s in _all_solids():
			var sr: Rect2 = s
			var nx := clampf(p.x, sr.position.x, sr.position.x + sr.size.x)
			var ny := clampf(p.y, sr.position.y, sr.position.y + sr.size.y)
			var dx := p.x - nx
			var dy := p.y - ny
			var d2 := dx * dx + dy * dy
			if d2 >= r * r:
				continue
			if d2 > 0.0001:
				var d := sqrt(d2)
				p.x = nx + dx / d * r
				p.y = ny + dy / d * r
			else:
				# Centre is inside the rectangle: leave by the nearest face.
				var l := p.x - sr.position.x
				var rr := sr.position.x + sr.size.x - p.x
				var t := p.y - sr.position.y
				var b := sr.position.y + sr.size.y - p.y
				var m := minf(minf(l, rr), minf(t, b))
				if m == l:
					p.x = sr.position.x - r
				elif m == rr:
					p.x = sr.position.x + sr.size.x + r
				elif m == t:
					p.y = sr.position.y - r
				else:
					p.y = sr.position.y + sr.size.y + r
	if not point_free(p.x, p.y, r):
		p = _nearest_free_point(p, r)
	return p


## Moves a body with collision; returns the resolved position.
func move_circle(pos: Vector2, dx: float, dy: float, r: float) -> Vector2:
	var p := pos
	if dx != 0.0:
		p.x += dx
		p = resolve(p, r)
	if dy != 0.0:
		p.y += dy
		p = resolve(p, r)
	return p


## True when the segment (x0,y0)-(x1,y1) crosses standing stone or leaves the room.
func segment_blocked(x0: float, y0: float, x1: float, y1: float) -> bool:
	if is_cave:
		for i in 9:
			var t := float(i) / 8.0
			var px := lerpf(x0, x1, t)
			var py := lerpf(y0, y1, t)
			if not cave_contains(px, py, 2.0):
				return true
	elif x1 < 10.0 or y1 < 10.0 or x1 > w - 6.0 or y1 > h - 6.0:
		return true
	for s in _all_solids():
		var sr: Rect2 = s
		for i in 5:
			var t := float(i) / 4.0
			var px := lerpf(x0, x1, t)
			var py := lerpf(y0, y1, t)
			if sr.has_point(Vector2(px, py)) or sr.grow(3.0).has_point(Vector2(px, py)):
				return true
	return false


func door_in(dir: String) -> Dictionary:
	for d in doors:
		if d.dir == dir:
			return d
	return {}


func nearest_door(pos: Vector2, radius: float) -> Dictionary:
	for d in doors:
		if bool(d.get("hidden", false)):
			continue
		var dp: Vector2 = _door_point(d)
		# Doors sit on the room edge; allow a band just inside the wall.
		if Vector2(pos.x, pos.y).distance_to(dp) < radius:
			return d
	return {}


func _door_point(d: Dictionary) -> Vector2:
	return Vector2(float(d.x), float(d.y))


## Door trigger check: near the door AND moving/pressing outward (or simply very close).
func touched_door(pos: Vector2, radius: float = 34.0) -> Dictionary:
	for d in doors:
		if bool(d.get("hidden", false)) or bool(d.get("stairs_only", false)):
			continue
		var dp := _door_point(d)
		var dist := Vector2(pos.x, pos.y).distance_to(dp)
		if dist < radius:
			return d
	return {}


func inward_point_of(dir: String, inset: float = 52.0) -> Vector2:
	match dir:
		"n":
			return Vector2(w * 0.5, 34.0 + inset)
		"s":
			return Vector2(w * 0.5, h - 18.0 - inset)
		"w":
			return Vector2(26.0 + inset, h * 0.5)
		"e":
			return Vector2(w - 26.0 - inset, h * 0.5)
	return Vector2(w * 0.5, h * 0.5)


## A free spot for spawning: away from the player and outside standing stone.
func free_spot(rng: Iso.Rng, px: float, py: float, r: float, min_dist: float = 120.0, tries: int = 60, cx: float = -1.0, cy: float = -1.0, spread: float = -1.0) -> Vector2:
	for i in tries:
		var x := rng.range_f(70.0, w - 70.0)
		var y := rng.range_f(80.0, h - 70.0)
		if cx >= 0.0:
			x = clampf(cx + rng.range_f(-spread, spread), 70.0, w - 70.0)
			y = clampf(cy + rng.range_f(-spread, spread), 80.0, h - 70.0)
		if Vector2(x, y).distance_to(Vector2(px, py)) < min_dist:
			continue
		if point_free(x, y, r + 6.0):
			return Vector2(x, y)
	# Random attempts can be exhausted in a cluttered room. Search the actual
	# collision geometry before falling back to the centre, which may be an
	# altar, sarcophagus, or a point outside a cave tunnel.
	for pass_i in 2:
		for iy in range(1, 8):
			for ix in range(1, 8):
				var x := w * float(ix) / 8.0
				var y := h * float(iy) / 8.0
				if pass_i == 0 and Vector2(x, y).distance_to(Vector2(px, py)) < min_dist:
					continue
				if point_free(x, y, r + 6.0):
					return Vector2(x, y)
	return Vector2(w * 0.5, h * 0.5)
