class_name Atlas
extends RefCounted
## Sprite atlas (assets/img/atlas.png + atlas.json) plus a handful of small
## procedural sprites ported from src/game/art.ts (flames, weapons, votive...).
## Every sprite is described by {tex, rect, w, h, ax, ay}: (ax, ay) is the
## pivot inside the sprite (the pixel that stands on the floor position).

const PAL := {
	"k": "#0b0809", "1": "#1c1416", "2": "#33262a", "3": "#524347",
	"b": "#5f4b39", "c": "#937b58", "d": "#c8b288", "e": "#f0e4c0",
	"r": "#3f0d15", "s": "#73171f", "t": "#b32a2b", "u": "#e5573a",
	"g": "#5a3b17", "h": "#a26c25", "i": "#dca645", "j": "#fff2b8",
	"o": "#ff9f3d", "p": "#d84a1b", "q": "#7b2010",
	"w": "#f4f8ff", "y": "#c8d8ea", "z": "#8a9cb8", "v": "#44506a",
}
const INK := "#0b0809"

## Where each atlas sprite stands: [pivot_from_left or -1 for middle, up_from_bottom].
const FOOT := {
	"pillar": [-1, 8], "candelabrum": [-1, 5], "urn": [-1, 6], "heap": [-1, 11],
	"p_down": [-1, 3], "p_dr": [-1, 3], "p_side": [-1, 3], "p_ur": [-1, 3], "p_up": [-1, 3],
	"ossicle": [-1, 9], "ossicle_b": [-1, 8], "penitent": [26, 3], "penitent_b": [14, 3],
	"chandler": [-1, 4], "chandler_b": [-1, 4], "snuffer": [23, 0], "snuffer_b": [23, 0],
	"chorister": [-1, 0], "chorister_b": [-1, 0], "sexton": [36, 5], "sexton_b": [29, 4],
	"bishop1": [-1, 5], "bishop2": [-1, 13], "hammer": [15, 11], "censer_s": [9, 22],
	"hand": [-1, 6], "crozier": [10, 55], "staff": [10, 66], "saint": [-1, 3],
	"sarcophagus": [-1, 0], "altar": [-1, 0], "throne": [-1, 0], "statue": [-1, 0],
	"votive": [-1, 0], "fence": [-1, 1], "shard": [-1, 0], "bead": [-1, -1], "glob": [-1, -1],
	"flame0": [-1, 0], "flame1": [-1, 0], "flame2": [-1, 0],
	"mini0": [-1, 0], "mini1": [-1, 0],
	"chip0": [-1, 0], "chip1": [-1, 0], "chip2": [-1, 0], "chip3": [-1, 0],
	"reliquary": [-1, 2], "skull": [-1, -1], "mitre": [-1, -1],
	"hatchet": [12.5, 4], "maul": [6.5, 5], "xbow": [4, 6], "pistol": [6.5, 6], "gonne": [7.5, 6], "caster": [6, 6],
}

const FLAME := [
	["...p...", "...p...", "..pop..", "..poo..", ".pooop.", ".pojop.", ".ojjop.", ".ojjjo.", ".pjjjp.", "..pjp.."],
	["....p..", "...pp..", "...po..", "..poop.", "..pojp.", ".pojjo.", ".ojjjo.", ".ojjjp.", ".pjjjp.", "..pjp.."],
	["..p....", "..pp...", "...op..", "..poo..", ".poojp.", ".pojjp.", ".ojjjo.", ".pjjjo.", ".pjjjp.", "..pjp.."],
]
const MINI := [["p", "o", "jp", "oo", "pj"], [".p", "po", ".o", "oj", "pj"]]
const MINI2 := [[".p.", ".o.", "poo", "ojo", "pjp"], ["..p", ".po", ".oo", "ojp", "pjp"]]
const CHIPS := [["dd.", "cdd", ".cd"], ["ed", "dc"], ["eddc", ".ccb"], [".d.", "dec", ".c."]]
const CANDLE := [
	"....k....", "..cdedc..", ".cdeeedc.", ".deeeedc.", ".deedddc.", ".dedeedc.", ".deeeddc.",
	".ddeeddc.", ".deeeddb.", ".deeddcb.", ".cdeddcb.", "bcddddccb", ".bbbbbbb.",
]
const BONE := ["dd.......ed", "eeddddddeee", "ddccccccddd", "cc.......cc"]
const BEAD := ["..ttttt..", ".tssssst.", "tssuuusst", "tsuujuust", "tsujjjust", "tsuujuust", "tssuuusst", ".tssssst.", "..ttttt.."]
const GLOB := ["...ppp...", "..pooop..", ".pooooop.", "pooojooop", "poojjjoop", "poojjjoop", ".pojjjop.", "..poopp..", "...ppp..."]
const FENCE := [
	".dd.dd..", "deeeeec.", "deeeeec.", ".deeedb.", "..dedb..", "..dec...", "..dec...", "..dec...", "..dec...", "..dec...", "..dec...",
	"..dec...", "..ddc...", "..dec...", "..dec...", "..dec...", "..dec...", "..dec...", "..ddc...", "..dec...", "..dedb..", ".deeedb.",
	"deeeeec.", "cddcddb.",
]
const HATCHET := [
	".....vzyyyyzv..",
	"...vzyyyyyyyzv.",
	"..vzyyyyyyyyyvv",
	"wyzyyyyyyyyyyvv",
	"wyyyyyyyyyyyyvv",
	"wyyyyyygjgyvzv.",
	"wyzzzzzgigzvv..",
	"...vzzzgggzv...",
	"......vzzzv....",
	"...........dc..",
	"...........dc..",
	"..........bbbb.",
	"...........bd..",
	"...........dc..",
	"...........dc..",
	"...........dc..",
	"..........bbbb.",
	"...........bd..",
	"...........dc..",
	"...........dc..",
	"...........dc..",
	"..........bbbb.",
	"...........bd..",
	"...........bb..",
	"...........bb..",
]
const MAUL := [
	"vvvvvvvvvvvvvv",
	"vyywwwwwwwwyyv",
	"vyzzzzzzzzzzyv",
	"zyzjzzzzzzjzyz",
	"zyzgzzzzzzgzyz",
	"vyvvvvvvvvvvyv",
	"vvvvgiiiigvvvv",
	"....gdcggg....",
	".....dc.......",
	".....dc.......",
	"....bbbb......",
	".....bd.......",
	".....dc.......",
	".....dc.......",
	".....dc.......",
	"....bbbb......",
	".....bd.......",
	".....dc.......",
	".....dc.......",
	".....dc.......",
	"....bbbb......",
	".....bd.......",
	".....dc.......",
	".....dc.......",
	".....dc.......",
	"....bbbb......",
	".....bd.......",
	".....bb.......",
	".....bb.......",
]
const XBOW := [
	"...............eb.....",
	"...............bweb...",
	"...............wbbeb..",
	"..............w...eb..",
	".............w.....d..",
	"............w..ccccd..",
	"bdddyyyyyyyyyyyyyyyyyw",
	"bbcczzzzzzzzzzzzzzzzzw",
	"bbbbbbbbbbbwbbbcdddd..",
	"..bdd.c...c.w..ccccd..",
	"..bdd..i.c...w.....d..",
	"..bdd..c.c...w.....d..",
	"..bdd...c.....w...d...",
	"..bdd..........w..eb..",
	"..bdd...........webb..",
	"..bbb..........bbbb...",
	"..bbb..........bb.....",
]
const PISTOL := [
	".cdc..........vyy",
	"bccc...vyyyyyyvyy",
	"bbb....vvwwwwwvvw",
	"bbbjjjjvzzzzzzvvv",
	".gijwjjvvvvvvvvzz",
	".giiijiig.....vzz",
	".ghhhhhhg........",
	".ghhhhhhgi.......",
	".gggbdggg.ii.....",
	"....bd....j.i....",
	"....bbd..i..i....",
	".....bd...ii.....",
	".....bbd...i.....",
	".....bbd.........",
	"....bbcb.........",
	"....bbbb.........",
]
const GONNE := [
	"..................vyyyy.",
	"..................vywww.",
	"........gig.......vvwwvv",
	"....vzyygigyyyyyyzvvvvvw",
	"....vzzzgjgzzzzzzzvvvvvv",
	"..gijjiggigvvvvvvvvvvvvv",
	"bccbjjiggigzzzzzzzvvvvvz",
	"bccbiiiggjgzzzzzzzvvvvvv",
	"bbbbhhhggigvvvvvvvvzzzz.",
	"bbbbhhhggggi......vzzzz.",
	"..gggbdg....ii....vvvvv.",
	".....bd.....j.i.........",
	".....bbd...i..i.........",
	"......bd....ii..........",
	"......bbd....i..........",
	"......bbd...............",
	".....bbcb...............",
	".....bbbb...............",
]
const BONE_END := [
	"..dddd......", ".deeeed.....", "deeeeeed....", "deeeeeeedddd", "ceeeeeeeeeee", ".ceeeeee1111", ".deeeeee1111",
	"deeeeeed1111", "deeeeddd1111", "deeedddddddd", "cddddddccccc", ".cdddddb....", "..cdddb.....", "...bbb......",
]
const RULE_END := [".dd....", "deed...", "eeeedd.", "deeeeee", "cdddddd", "dedcccc", "dddc...", ".cc...."]
const CASTER := [
	".........o.......o",
	".........i.......i",
	"..........i......i",
	"...........iiiiii.",
	"...........hiiiih.",
	"...........hojjoh.",
	"...........hojwoh.",
	"giig.......hpjjoh.",
	"gjigdddddddhoooph.",
	"giigdddddddhiiiih.",
	"giigccccccciiiiii.",
	"ggggbddbibibb....i",
	"ggggbdd..ii......i",
	"....bdd..j.i......",
	"....bdd.i..i......",
	"....bdd..ii.......",
	"....bdd...i.......",
	"....bdd...........",
	"....bbcb..........",
	"....bbbb..........",
]

static var _atlas_tex: Texture2D = null
static var _rects: Dictionary = {}
static var _extras: Dictionary = {}
static var _info: Dictionary = {}
static var _ready: bool = false


static func _ensure() -> void:
	if _ready:
		return
	_ready = true
	_atlas_tex = load("res://assets/img/atlas.png")
	if _atlas_tex == null:
		push_error("Atlas: atlas.png missing")
		return
	var txt := FileAccess.get_file_as_string("res://assets/img/atlas.json")
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		for k in parsed:
			var r: Array = parsed[k]
			_rects[k] = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	_build_extras()
	for name in _rects:
		_register_atlas(name, _rects[name])
	for name in _extras:
		_info[name] = _extras[name]


static func _register_atlas(name: String, rect: Rect2) -> void:
	var f = FOOT.get(name, null)
	var w := int(rect.size.x)
	var h := int(rect.size.y)
	var ax := w / 2.0
	var ay := h / 2.0
	if f != null:
		ax = (float(f[0]) if f[0] >= 0 else w / 2.0)
		ay = h - float(f[1])
	_info[name] = {"tex": _atlas_tex, "rect": rect, "w": w, "h": h, "ax": ax, "ay": ay}


static func _col(hex: String) -> Color:
	return Color.html(hex)


static func _img_from_rows(rows: Array, swap: Dictionary = {}) -> Image:
	var w := 0
	for r in rows:
		w = maxi(w, str(r).length())
	var h := rows.size()
	var img := Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var row := str(rows[y])
		for x in row.length():
			var ch := row[x]
			if swap.has(ch):
				ch = swap[ch]
			if ch == ".":
				continue
			img.set_pixel(x, y, _col(PAL.get(ch, "#ff00ff")))
	return img


static func _img_from_image(src: Image, swap: Dictionary = {}) -> Image:
	# Applies a palette-character swap to an existing image.
	var img := src.duplicate()
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.01:
				continue
			for k in swap:
				if _col(PAL.get(k, "#000000")).is_equal_approx(c):
					img.set_pixel(x, y, _col(PAL.get(swap[k], "#000000")))
					break
	return img


static func _outlined(src: Image, color_hex: String = INK) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var out := Image.create(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var ink := _col(color_hex)
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.05:
				out.set_pixel(x, y + 1, ink)
				out.set_pixel(x + 2, y + 1, ink)
				out.set_pixel(x + 1, y, ink)
				out.set_pixel(x + 1, y + 2, ink)
	for y in h:
		for x in w:
			var c := src.get_pixel(x, y)
			if c.a > 0.05:
				out.set_pixel(x + 1, y + 1, c)
	return out


static func _add_extra(name: String, img: Image, ax: float = -1.0, ay: float = -1.0) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var tex := ImageTexture.create_from_image(img)
	var f = FOOT.get(name, null)
	if ax < 0.0:
		ax = w / 2.0
	if ay < 0.0:
		ay = h / 2.0
	if f != null:
		ax = (float(f[0]) if f[0] >= 0 else w / 2.0)
		ay = h - float(f[1])
	# Flame / mini / chip sprites have their own fudged pivot, matching the web.
	_extras[name] = {"tex": tex, "rect": Rect2(0, 0, w, h), "w": w, "h": h, "ax": ax, "ay": ay}


static func _add_atlas_crop(name: String, src_name: String, sub: Rect2, ax: float = -1.0, ay: float = -1.0) -> void:
	# A sprite that reuses part of the atlas, positioned relative to the parent rect.
	var r: Rect2 = _rects[src_name]
	_register_atlas(name, Rect2(r.position + sub.position, sub.size))
	if ax >= 0.0 or ay >= 0.0:
		var inf: Dictionary = _info[name]
		if ax >= 0.0:
			inf.ax = ax
		if ay >= 0.0:
			inf.ay = ay


static func _build_extras() -> void:
	for i in FLAME.size():
		_add_extra("flame%d" % i, _img_from_rows(FLAME[i]), -1, 10.0)
	for i in 2:
		_add_extra("mini%d" % i, _img_from_rows(MINI2[i]), -1, 5.0)
	for i in CHIPS.size():
		_add_extra("chip%d" % i, _img_from_rows(CHIPS[i]), -1, 3.0)
	_add_extra("votive", _outlined(_img_from_rows(CANDLE)), -1, 13.0)
	_add_extra("shard", _outlined(_img_from_rows(BONE), "#7d1a1d"), -1, 3.0)
	_add_extra("bead", _img_from_rows(BEAD), -1, 4.5)
	_add_extra("glob", _img_from_rows(GLOB), -1, 4.5)
	_add_extra("fence", _outlined(_img_from_rows(FENCE)), -1, 1.0)
	_add_extra("hatchet", _outlined(_img_from_rows(HATCHET)))
	_add_extra("maul", _outlined(_img_from_rows(MAUL)))
	_add_extra("xbow", _outlined(_img_from_rows(XBOW)))
	_add_extra("pistol", _outlined(_img_from_rows(PISTOL)))
	_add_extra("gonne", _outlined(_img_from_rows(GONNE)))
	_add_extra("caster", _outlined(_img_from_rows(CASTER)))

	# Interface pieces shared with the web build: votive candles, the marrow
	# rule ends and the corruption gauge (the prior's spine, laid on its side).
	_add_extra("candle", _outlined(_img_from_rows(CANDLE)), -1, 0)
	_add_extra("candle_out", _outlined(_img_from_rows(CANDLE, {"e": "3", "d": "3", "c": "2", "b": "1"})), -1, 0)
	_add_extra("bone_end", _img_from_rows(BONE_END), -1, 0)
	_add_extra("rule_end", _img_from_rows(RULE_END), -1, 0)
	if _rects.has("spine") and _atlas_tex != null:
		var atlas_img_ui := _atlas_tex.get_image()
		var sr_ui: Rect2 = _rects["spine"]
		if atlas_img_ui != null:
			var bar := Image.create(120, 16, false, Image.FORMAT_RGBA8)
			bar.fill(Color(0, 0, 0, 0))
			for i in 3:
				var sx0 := int(sr_ui.position.x) + 1
				# Repeat the same 40 px length three times, as the web build does.
				var sy0 := int(sr_ui.position.y) + 10
				var seg := atlas_img_ui.get_region(Rect2i(sx0, sy0, 16, 40))
				seg.rotate_90(ClockDirection.COUNTERCLOCKWISE)
				bar.blit_rect(seg, Rect2i(0, 0, seg.get_width(), seg.get_height()), Vector2i(i * 40, 0))
			_add_extra("spine_bar", bar, -1, 0)

	# Nimbus (golden halo behind elites).
	var nimbus := Image.create(28, 11, false, Image.FORMAT_RGBA8)
	nimbus.fill(Color(0, 0, 0, 0))
	for y in 11:
		for x in 28:
			var d := sqrt(pow((x - 13.5) / 14.0, 2.0) + pow((y - 5.0) / 5.5, 2.0))
			if d > 1.0 or d < 0.72:
				continue
			var c := _col(PAL["j"])
			if y < 4:
				c = _col(PAL["h"])
			elif d > 0.86:
				c = _col(PAL["i"])
			nimbus.set_pixel(x, y, c)
	_add_extra("nimbus", nimbus, -1, 5.5)

	# Saint: the statue without its plinth corners.
	if _rects.has("statue") and _atlas_tex != null:
		var atlas_img := _atlas_tex.get_image()
		if atlas_img != null:
			var sr: Rect2 = _rects["statue"]
			var saint := Image.create(int(sr.size.x), 65, false, Image.FORMAT_RGBA8)
			saint.fill(Color(0, 0, 0, 0))
			saint.blit_rect(atlas_img, Rect2i(int(sr.position.x), int(sr.position.y), int(sr.size.x), 65), Vector2i(0, 0))
			for yy in range(53, 65):
				for xx in range(0, 5):
					saint.set_pixel(xx, yy, Color(0, 0, 0, 0))
				for xx in range(27, int(sr.size.x)):
					saint.set_pixel(xx, yy, Color(0, 0, 0, 0))
			_add_extra("saint", saint, -1, 62.0)

			# Staff: crozier hook plus a long shaft below it.
			var cr: Rect2 = _rects["crozier"]
			var staff := Image.create(int(cr.size.x), 132, false, Image.FORMAT_RGBA8)
			staff.fill(Color(0, 0, 0, 0))
			var ink := _col(INK)
			for yy in range(int(cr.size.y) - 4, 132):
				for xx in range(7, 13):
					staff.set_pixel(xx, yy, ink)
			for yy in range(int(cr.size.y) - 4, 131):
				for xx in range(8, 12):
					staff.set_pixel(xx, yy, _col("#4b3d3a"))
				staff.set_pixel(8, yy, _col("#8a7468"))
			var hook := atlas_img.get_region(Rect2i(int(cr.position.x), int(cr.position.y), int(cr.size.x), int(cr.size.y)))
			staff.blend_rect(hook, Rect2i(0, 0, int(cr.size.x), int(cr.size.y)), Vector2i(0, 0))
			_add_extra("staff", staff, 10.0, 66.0)
			# Hand: atlas sprite.
			# (drawn straight from the atlas; nothing to build)

	# Sprites cut out of larger atlas pieces.
	if _rects.has("bishop1"):
		_add_atlas_crop("mitre", "bishop1", Rect2(19, 5, 29, 28))
	if _rects.has("altar"):
		_add_atlas_crop("reliquary", "altar", Rect2(25, 0, 15, 30), 7.5, 28.0)
	if _rects.has("wallraw"):
		_add_atlas_crop("skull", "wallraw", Rect2(22, 18, 11, 14))
	if _rects.has("doorraw"):
		_add_atlas_crop("arch", "doorraw", Rect2(0, 0, 56, 82), 28.0, 82.0)


## Returns {tex, rect, w, h, ax, ay} or an empty dict.
static func info(name: String) -> Dictionary:
	_ensure()
	return _info.get(name, {})
