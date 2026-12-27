class_name Iso
extends RefCounted
## Isometric maths, ported from src/game/core.ts.
## World: x east, y south, z up. Screen: north is up-right, west is up-left.

const C := 0.7071067811865476
const AX := 1.4142135623730951
const HALF_PI := PI * 0.5
const TAU_F := PI * 2.0


static func iso_x(x: float, y: float) -> float:
	return (x - y) * C


static func iso_y(x: float, y: float, z: float = 0.0) -> float:
	return (x + y) * C * 0.5 - z


static func un_iso(sx: float, sy: float) -> Vector2:
	return Vector2((sy + sx * 0.5) * AX, (sy - sx * 0.5) * AX)


## Screen direction (x right, y down) to floor direction.
static func to_floor(mx: float, my: float) -> Vector2:
	return Vector2((mx + my) * C, (my - mx) * C)


## The angle at which a floor direction appears on screen.
static func seen(a: float) -> float:
	return atan2((cos(a) + sin(a)) * 0.5, cos(a) - sin(a))


## Which way a body faces the camera: 0 right, 2 toward us, 4 left, 6 away.
static func octant(a: float) -> int:
	return int(posmod(round(a / (PI / 4.0) + 1.0), 8.0))


static func ang_delta(from: float, to: float) -> float:
	var d := fmod(to - from, TAU_F)
	if d > PI:
		d -= TAU_F
	if d < -PI:
		d += TAU_F
	return d


static func gdist(dx: float, dy: float) -> float:
	return sqrt(dx * dx + dy * dy)


static func seg_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
	var dx := bx - ax
	var dy := by - ay
	var l2 := dx * dx + dy * dy
	if l2 == 0.0:
		l2 = 1.0
	var t := clampf(((px - ax) * dx + (py - ay) * dy) / l2, 0.0, 1.0)
	return sqrt(pow(px - ax - dx * t, 2.0) + pow(py - ay - dy * t, 2.0))


static func ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


static func ease_in_out(t: float) -> float:
	if t < 0.5:
		return 4.0 * t * t * t
	return 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5


static func lerp_f(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


## Small deterministic generator (mulberry32), so a floor can be rebuilt from its seed.
class Rng:
	extends RefCounted
	var s: int = 1

	func _init(seed_value: int = 1) -> void:
		s = (seed_value & 0xFFFFFFFF)
		if s == 0:
			s = 1

	func next() -> float:
		s = (s + 0x6D2B79F5) & 0xFFFFFFFF
		var t: int = s
		t = _imul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + _imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0

	func _imul(a: int, b: int) -> int:
		return ((a & 0xFFFFFFFF) * (b & 0xFFFFFFFF)) & 0xFFFFFFFF

	func range_f(a: float, b: float) -> float:
		return a + next() * (b - a)

	func int_range(a: int, b: int) -> int:
		return int(floor(range_f(float(a), float(b + 1))))

	func chance(p: float) -> bool:
		return next() < p

	func pick(arr: Array):
		return arr[int(floor(next() * arr.size())) % arr.size()]

	func shuffle(arr: Array) -> Array:
		for i in range(arr.size() - 1, 0, -1):
			var j := int_range(0, i)
			var tmp = arr[i]
			arr[i] = arr[j]
			arr[j] = tmp
		return arr
