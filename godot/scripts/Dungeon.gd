class_name Dungeon
extends RefCounted
## Floor graph for one hour of the night, ported from src/game/dungeon.ts.
## Nodes are rooms on a small grid; links connect them by compass direction.

const OPPOSITE := {"n": "s", "s": "n", "e": "w", "w": "e"}
const STEP := {"n": [0, -1], "s": [0, 1], "e": [1, 0], "w": [-1, 0]}


static func _add(nodes: Array, taken: Dictionary, gx: int, gy: int, kind: String, step: int) -> Dictionary:
	var n := {
		"id": nodes.size(), "gx": gx, "gy": gy, "kind": kind, "links": {},
		"seen": false, "visited": false, "step": step, "relic": false,
		"cleared": kind == "start" or kind == "relic" or kind == "chapel" or kind == "basement",
	}
	nodes.append(n)
	taken["%d,%d" % [gx, gy]] = true
	return n


static func _branch(nodes: Array, taken: Dictionary, from: Dictionary, kind: String, dirs: Array, rng: Iso.Rng) -> Dictionary:
	var order: Array = rng.shuffle(dirs.duplicate())
	for d in order:
		var gx: int = int(from.gx) + int(STEP[d][0])
		var gy: int = int(from.gy) + int(STEP[d][1])
		if taken.has("%d,%d" % [gx, gy]):
			continue
		var n := _add(nodes, taken, gx, gy, kind, int(from.step) + 1)
		from.links[d] = n.id
		n.links[OPPOSITE[d]] = from.id
		return n
	return {}


static func _side(nodes: Array, taken: Dictionary, from: Array, kind: String, rng: Iso.Rng) -> void:
	for n in rng.shuffle(from.duplicate()):
		var got := _branch(nodes, taken, n, kind, ["w", "e", "s", "n"], rng)
		if not got.is_empty():
			return


static func gen_floor(rng: Iso.Rng, hour: int, loop: int) -> Array:
	var nodes: Array = []
	var taken: Dictionary = {}
	var start := _add(nodes, taken, 0, 0, "start", 0)
	if hour >= 4:
		var boss := _branch(nodes, taken, start, "boss", ["n"], rng)
		_branch(nodes, taken, start, "chapel", ["e", "w"], rng)
		# The bishop's hall opens onto a separate basement. It is deliberately
		# north of the boss so the descent does not reuse the entrance corridor.
		if not boss.is_empty():
			var bx := int(boss.gx)
			var by := int(boss.gy) - 1
			# Keep the graph invariant even if the boss branch is changed later:
			# never overwrite a room already occupying the basement coordinate.
			if not taken.has("%d,%d" % [bx, by]):
				var basement := _add(nodes, taken, bx, by, "basement", int(boss.step) + 1)
				boss.links["n"] = basement.id
				basement.links["s"] = boss.id
		return nodes
	# The way runs away from the camera: north and west, so exits stay in sight.
	var counts := [3, 3, 4, 4]
	var count: int = int(counts[clampi(hour, 0, 3)]) + (1 if loop > 0 else 0)
	var path: Array = [start]
	for i in count:
		var dirs: Array = ["n"] if i == 0 else ["n", "w"]
		var nx := _branch(nodes, taken, path[i], "combat", dirs, rng)
		if nx.is_empty():
			nx = _branch(nodes, taken, path[i], "combat", ["n", "w", "e", "s"], rng)
		path.append(nx)
	_branch(nodes, taken, path[count], "warden", ["n", "w"], rng)
	if hour == 0 and loop == 0:
		path[1].relic = true
		path[1].cleared = true
		path[1].kind = "relic"
	_side(nodes, taken, path.slice(1, count), "relic", rng)
	_side(nodes, taken, path.slice(2, count + 1), "chapel", rng)
	return nodes
