class_name WeaponData
extends RefCounted
## Tuning tables for the four melee and four ranged weapons, ported from
## src/game/player.ts (MELEE_STYLE / RANGED_STYLE).

## kind: which animation / special move the weapon uses.
## dmg/reach/speed are multipliers, ash: marks per blow, toll: does it ring the ash.
const MELEE := {
	"flail": {"kind": "censer", "dmg": 1.0, "reach": 1.0, "speed": 1.0, "ash": 1, "toll": false},
	"hammer": {"kind": "hammer", "dmg": 1.15, "reach": 0.92, "speed": 0.88, "ash": 1, "toll": true},
	"cleaver": {"kind": "hatchet", "dmg": 0.72, "reach": 0.78, "speed": 1.45, "ash": 1, "toll": false},
	"maul": {"kind": "maul", "dmg": 1.5, "reach": 1.08, "speed": 0.72, "ash": 1, "toll": true},
}

## n: pellets, spread: fan width, spd: bolt speed, dmg: per pellet, cd: reload,
## k: projectile kind, ash: marks, kb: knockback, fire: leaves a fire, ghost: lobbed.
const RANGED := {
	"xbow": {"kind": "xbow", "n": 1, "spread": 0.0, "spd": 560.0, "dmg": 16.0, "cd": 0.34, "k": "bone", "ash": 0, "kb": 60.0, "fire": 0, "ghost": false},
	"pistol": {"kind": "pistol", "n": 3, "spread": 0.24, "spd": 500.0, "dmg": 9.0, "cd": 0.52, "k": "bead", "ash": 0, "kb": 40.0, "fire": 0, "ghost": false},
	"gonne": {"kind": "gonne", "n": 1, "spread": 0.0, "spd": 420.0, "dmg": 30.0, "cd": 1.0, "k": "skull", "ash": 2, "kb": 260.0, "fire": 0, "ghost": false},
	"caster": {"kind": "caster", "n": 1, "spread": 0.0, "spd": 340.0, "dmg": 22.0, "cd": 0.8, "k": "votive", "ash": 1, "kb": 80.0, "fire": 1, "ghost": true},
}


static func melee(id: String) -> Dictionary:
	return MELEE.get(id, MELEE["flail"])


static func ranged(id: String) -> Dictionary:
	return RANGED.get(id, RANGED["xbow"])


static func melee_kind(id: String) -> String:
	return str(melee(id).kind)


static func ranged_kind(id: String) -> String:
	return str(ranged(id).kind)


## Sprite name of the weapon held in hand (censer is drawn as chain + censer).
static func sprite_for(slot: String, kind: String) -> String:
	if slot == "melee":
		if kind == "censer":
			return "censer"
		return kind
	match kind:
		"xbow":
			return "xbow"
		"pistol":
			return "pistol"
		"gonne":
			return "gonne"
		"caster":
			return "caster"
	return ""
