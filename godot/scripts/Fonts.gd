class_name Fonts
extends RefCounted
## Font stacks: Latin pixel faces (Jersey 10 / Jacquard 24) with Cyrillic
## fallbacks (Pixelify Sans / Ruslan Display), all imported from the woff2 files.

static var _cache: Dictionary = {}


static func _stack(base_path: String, fallback_paths: Array) -> Font:
	var key := base_path + "|" + ",".join(fallback_paths)
	if _cache.has(key):
		return _cache[key]
	var fv := FontVariation.new()
	var base: Font = load(base_path)
	fv.base_font = base
	var fb: Array[Font] = []
	for p in fallback_paths:
		var f: Font = load(p)
		if f:
			fb.append(f)
	fv.fallbacks = fb
	_cache[key] = fv
	return fv


## Body text: Jersey 10 (Latin) + Pixelify Sans (Cyrillic).
static func body() -> Font:
	return _stack("res://assets/fonts/jersey-10.woff2", [
		"res://assets/fonts/pixelify-cyrillic.woff2",
		"res://assets/fonts/pixelify-latin.woff2",
	])


## Headings: Jacquard 12 (Latin) + Ruslan Display (Cyrillic).
static func head() -> Font:
	return _stack("res://assets/fonts/jacquard-12.woff2", [
		"res://assets/fonts/ruslan-cyrillic.woff2",
		"res://assets/fonts/ruslan-latin.woff2",
	])


## Big display title: Jacquard 24 (Latin) + Ruslan Display (Cyrillic).
static func title() -> Font:
	return _stack("res://assets/fonts/jacquard-24.woff2", [
		"res://assets/fonts/ruslan-cyrillic.woff2",
		"res://assets/fonts/ruslan-latin.woff2",
	])
