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
}

## Lengths of the northern and western wall, in columns.
const SIZES := {
	"hub": [[368.0, 280.0]],
	"start": [[384.0, 320.0]],
	"combat": [[448.0, 320.0], [512.0, 320.0], [384.0, 384.0], [448.0, 384.0], [576.0, 320.0], [384.0, 448.0]],
	"relic": [[320.0, 320.0]],
	"chapel": [[320.0, 320.0]],
	"warden": [[512.0, 384.0], [448.0, 448.0]],
	"boss": [[512.0, 448.0]],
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
	r.wall = 160.0 if r.kind == "boss" else 128.0
	var spots := {"n": [cx, 0.0], "s": [cx, r.h], "w": [0.0, cy], "e": [r.w, cy]}
	for d in r.links:
		var to := int(r.links[d])
		var sp: Array = spots[d]
		r.doors.append({"dir": d, "to": to, "x": float(sp[0]), "y": float(sp[1]), "open": true})
	r._lanes = [
		Rect2(cx - 48.0, -10.0, 96.0, 96.0), Rect2(cx - 48.0, r.h - 86.0, 96.0, 96.0),
		Rect2(-10.0, cy - 48.0, 96.0, 96.0), Rect2(r.w - 86.0, cy - 48.0, 96.0, 96.0),
	]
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


## Wall decoration and the shafts that fall from every stained-glass lancet.
## Mirrors paint.ts: bays sit between pilasters, avoid doors and follow the
## hour's theme (cells at Compline, banners at Matins, glass otherwise).
func _build_wall_panes() -> void:
	panes.clear()
	shafts.clear()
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
		# The armoury: a raised dais with three altars (melee, ranged, vow) and a gate to the north.
		_raise(cx, cy - 34.0, 156.0, 66.0, 2)
		var ax := [w * 0.25, w * 0.5, w * 0.75]
		var ay := h * 0.335
		for x in ax:
			_put("altar", x, ay, 0.0, true)
		for ab in [[0.09, 0.16], [0.91, 0.16], [0.09, 0.66], [0.91, 0.66]]:
			_put("pillar", w * ab[0], h * ab[1])
		_put("statue", w * 0.3, h * 0.585)
		_put("statue", w * 0.7, h * 0.585)
		for ab in [[0.16, 0.88], [0.5, 0.9], [0.84, 0.88]]:
			_put("urn", w * ab[0], h * ab[1], 12.0)
		hub = {
			"spots": [
				{"k": "melee", "x": ax[0], "y": ay, "z": 0.0},
				{"k": "ranged", "x": ax[1], "y": ay, "z": 0.0},
				{"k": "vow", "x": ax[2], "y": ay, "z": 0.0},
			],
			"exit": {"x": cx, "y": 0.0},
		}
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
		altar = {"x": cx, "y": cy, "z": 0.0, "kind": "relic", "used": false}
	elif kind == "chapel":
		_raise(cx, cy, 40.0, 40.0, 2)
		_put("statue", cx, cy, 0.0, true)
		for ab in [[0.2, 0.2], [0.8, 0.2], [0.2, 0.8], [0.8, 0.8]]:
			_put("pillar", w * ab[0], h * ab[1])
		altar = {"x": cx, "y": cy, "z": 0.0, "kind": "chapel", "used": false}
	elif kind == "boss":
		dais.append({"u0": lu * 0.5 - 56.0, "v0": -60.0, "u1": lu * 0.5 + 56.0, "v1": 66.0, "steps": 2})
		_put("throne", cx, 30.0, 0.0, true)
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
	# Ensure the hub always has a candle even if the placement failed.
	if candles.is_empty():
		candles.append({"x": cx * 0.5, "y": 40.0, "lit": true, "seed": 3.0, "flick": 1.0, "delay": 0.0})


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

func rect_blocked(rc: Rect2) -> bool:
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
	if x < r + 4.0 or y < r + 4.0 or x > w - r - 4.0 or y > h - r - 4.0:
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
	if x1 < 10.0 or y1 < 10.0 or x1 > w - 6.0 or y1 > h - 6.0:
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
	return Vector2(w * 0.5, h * 0.5)
