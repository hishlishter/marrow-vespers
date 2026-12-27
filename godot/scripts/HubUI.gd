class_name HubUI
extends RefCounted
## The Armoury interface: individual pedestal cards, racks from the loadout
## bar, the vow panel and the standing bottom bar.


static func _weapon_icon(id: String, slot: String) -> String:
	var w: Dictionary = Content.WEAPONS.get(id, {})
	if not w.is_empty() and w.has("icon"):
		return str(w.icon)
	if slot == "melee":
		return str({"flail": "censer", "hammer": "hammer", "cleaver": "hatchet", "maul": "maul"}.get(id, "censer"))
	return str({"xbow": "xbow", "pistol": "pistol", "gonne": "gonne", "caster": "caster"}.get(id, "xbow"))


static func _stat(u: UIKit, x: float, y: float, label: String, n: int) -> void:
	var fb := Fonts.body()
	Style.text(u.ci, fb, Vector2(x, y), label, 9, Style.DUST, 0, false)
	var px := x + 54.0
	for i in 5:
		var r := Rect2(px + i * 8.0, y + 1.0, 6.0, 7.0)
		u.ci.draw_rect(r, Style.FLAME if i < n else Style.SOOT, true)
		Style.draw_cut_rect(u.ci, r, Color("#4a3b36"), false, 1.0)


static func _card_base(u: UIKit, rect: Rect2, on: bool, hov: bool) -> void:
	u.card_box(rect, on, hov)


static func _chosen_mark(u: UIKit, rect: Rect2, footer: bool = false) -> void:
	var fh := Fonts.head()
	var label := Loc.t("hubChosen")
	var lw := Style.text_w(fh, label, 11)
	var ty := rect.end.y - 16.0 if footer else rect.position.y + 9.0
	u.flame_c(Vector2(rect.end.x - lw - 14.0, ty + 7.0), 0.85)
	Style.text(u.ci, fh, Vector2(rect.end.x - 8.0, ty), label, 11, Style.FLAME, 2, true)


static func draw_altar(u: UIKit, hub: Hub, kind: String, focus_id: String, weapon_id: String = "") -> void:
	u.scrim(0.82)
	var fb := Fonts.body()
	var fh := Fonts.head()
	var w := minf(612.0, u.vp.x - 24.0)
	var x := roundf((u.vp.x - w) * 0.5)
	var heading := Loc.t("hubPickMelee") if kind == "melee" else (Loc.t("hubPickRanged") if kind == "ranged" else Loc.t("hubPickVow"))
	var place := Loc.t("hubAltarMelee") if kind == "melee" else (Loc.t("hubAltarRanged") if kind == "ranged" else Loc.t("hubAltarVow"))
	var single_weapon := kind != "vow" and weapon_id != "" and Content.WEAPONS.has(weapon_id) and str(Content.WEAPONS[weapon_id].slot) == kind
	if single_weapon:
		heading = Loc.s(Content.WEAPONS[weapon_id].name)
	Style.text(u.ci, fb, Vector2(x + 2.0, 9.0), place, 9, Style.DUST, 0, false)
	u.rubric(fh, Vector2(x, 23.0), heading, 23, Style.BONE)
	u.bone_rule(x, x + w, 53.0)
	var top := 63.0
	var bottom := u.vp.y - 32.0
	var gap := 7.0
	var cols := 5 if kind == "vow" else (1 if single_weapon else 4)
	var cw := (w - gap * float(cols - 1)) / float(cols)
	var card_x := x
	if single_weapon:
		cw = minf(300.0, w)
		card_x = x + (w - cw) * 0.5
	var ch := bottom - top
	if kind == "vow":
		var vals := []
		for v in Content.VOWS:
			vals.append({"id": str(v.id), "v": v})
		vals.append({"id": "", "v": {}})
		for i in vals.size():
			var id := str(vals[i].id)
			var v: Dictionary = vals[i].v
			var rect := Rect2(card_x + float(i) * (cw + gap), top, cw, ch)
			var cid := "altar_vow_" + (id if id != "" else "none")
			var hov := u.hit(cid, rect)
			var selected: bool = hub.sel_vow == id
			_card_base(u, rect, selected or hov or focus_id == cid, hov)
			var icx := rect.position.x + cw * 0.5
			var icon_name := str(v.get("icon", Content.VOW_NONE_ICON))
			u.icon_fit(icon_name, Vector2(icx, top + 37.0), 48.0)
			if selected:
				_chosen_mark(u, rect, true)
			var ty := top + 67.0
			var nm := Loc.s(v.get("name")) if not v.is_empty() else Loc.t("hubVowNone")
			var nh := Style.wrapped_h(fh, nm, 13, cw - 14.0, 1)
			Style.wrapped(u.ci, fh, Vector2(rect.position.x + 7.0, ty), nm, 13, Style.BONE, cw - 14.0, 1, 0)
			ty += nh + 5.0
			if not v.is_empty():
				ty += u.wrapped_inline(fb, Vector2(rect.position.x + 7.0, ty), Loc.t("vowBuff"), Style.GOLD, Loc.s(v.buff), Style.BONE, 9, cw - 14.0, 1) + 4.0
				ty += u.wrapped_inline(fb, Vector2(rect.position.x + 7.0, ty), Loc.t("vowDebuff"), Style.DUST, Loc.s(v.debuff), Style.RUBRIC, 9, cw - 14.0, 1) + 2.0
			else:
				Style.wrapped(u.ci, fb, Vector2(rect.position.x + 7.0, ty), Loc.t("hubVowNoneText"), 9, Style.DUST, cw - 14.0, 1, 0, false)
	else:
		var ids: Array = Content.MELEE if kind == "melee" else Content.RANGED
		if single_weapon:
			ids = [weapon_id]
		var chosen := hub.sel_melee if kind == "melee" else hub.sel_ranged
		for i in ids.size():
			var id := str(ids[i])
			var wd: Dictionary = Content.WEAPONS[id]
			var rect := Rect2(card_x + float(i) * (cw + gap), top, cw, ch)
			var cid := "altar_%s_%s" % [kind, id]
			var hov := u.hit(cid, rect)
			var selected := chosen == id
			_card_base(u, rect, selected or hov or focus_id == cid, hov)
			var icx := rect.position.x + cw * 0.5
			var icon_name := _weapon_icon(id, kind)
			u.icon_fit(icon_name, Vector2(icx, top + 38.0), 54.0)
			if selected:
				_chosen_mark(u, rect)
			var ty := top + 71.0
			var nm := Loc.s(wd.name)
			var nh := Style.wrapped_h(fh, nm, 13, cw - 14.0, 1)
			Style.wrapped(u.ci, fh, Vector2(rect.position.x + 7.0, ty), nm, 13, Style.BONE, cw - 14.0, 1, 0)
			ty += nh + 4.0
			Style.wrapped(u.ci, fb, Vector2(rect.position.x + 7.0, ty), Loc.s(wd.text), 9, Style.DUST, cw - 14.0, 1, 0, false)
			# Weapon traits, pinned to the foot of the card.
			var fy := rect.end.y - 48.0
			u.ci.draw_rect(Rect2(rect.position.x + 7.0, fy - 4.0, cw - 14.0, 1.0), Color("#3a2d2c"), true)
			var st: Dictionary = wd.stats
			_stat(u, rect.position.x + 7.0, fy, Loc.t("statDmg"), int(st.dmg))
			_stat(u, rect.position.x + 7.0, fy + 12.0, Loc.t("statSpeed"), int(st.speed))
			_stat(u, rect.position.x + 7.0, fy + 24.0, Loc.t("statReach"), int(st.reach))
	u.choice("altar_back", Vector2(x + 14.0, u.vp.y - 28.0), Loc.t("hubBack"), fh, 17, true, focus_id == "altar_back", Style.BONE, 1.0)


static func _hub_toast(u: UIKit, hub: Hub) -> void:
	if hub.toasts.is_empty():
		return
	var e: Dictionary = hub.toasts[hub.toasts.size() - 1]
	var t := float(e.get("t", 0.0))
	var dur := float(e.get("dur", 3.4))
	var alpha := clampf(minf(t / 0.16, (dur - t) / 0.3), 0.0, 1.0)
	if alpha <= 0.0:
		return
	var title := Loc.t(str(e.get("title", "")))
	var sub := Loc.t(str(e.get("sub", ""))) if str(e.get("sub", "")) != "" else ""
	var tone := str(e.get("tone", "bone"))
	var col := Style.BONE
	if tone == "rot":
		col = Style.ROT
	elif tone == "rubric" or tone == "red":
		col = Style.RUBRIC
	elif tone == "gold" or tone == "flame":
		col = Style.FLAME
	col.a = alpha
	var cx := u.vp.x * 0.5
	var fb := Fonts.body()
	var fh := Fonts.head()
	Style.text(u.ci, fh, Vector2(cx, u.vp.y * 0.19), title, 20, col, 1, true)
	if sub != "":
		Style.wrapped(u.ci, fb, Vector2(cx - 210.0, u.vp.y * 0.19 + 25.0), sub, 10, Color(Style.BONE.r, Style.BONE.g, Style.BONE.b, alpha), 420.0, 1, 1, true)


static func draw_bar(u: UIKit, hub: Hub, focus_id: String) -> void:
	var fb := Fonts.body()
	var fh := Fonts.head()
	# Heading at the top left.
	u.rubric(fh, Vector2(14.0, 8.0), Loc.t("hub"), 22, Style.BONE)
	var sub := Loc.t("hubArmoury")
	if hub.from_hour > 0:
		sub += " · " + Loc.fmt_t("hubStartHour", {"hour": Loc.s(Content.HOURS[clampi(hub.from_hour, 0, 4)].name)})
	Style.text(u.ci, fb, Vector2(15.0, 34.0), sub, 9, Style.DUST, 0, true)

	# Pause button.
	var right := u.vp.x - 12.0
	var brect := Rect2(right - 34.0, 9.0, 34.0, 32.0)
	var pause_hov := u.hit("hub_pause", brect)
	u.ci.draw_rect(brect, Color(Style.INK.r, Style.INK.g, Style.INK.b, 0.7), true)
	if focus_id == "hub_pause" or pause_hov:
		Style.draw_cut_rect(u.ci, brect, Style.FLAME, false, 1.5)
	u.ci.draw_rect(Rect2(brect.position.x + 11.0, brect.position.y + 9.0, 3.0, 14.0), Style.BONE if pause_hov else Style.DUST, true)
	u.ci.draw_rect(Rect2(brect.position.x + 20.0, brect.position.y + 9.0, 3.0, 14.0), Style.BONE if pause_hov else Style.DUST, true)

	_hub_toast(u, hub)

	# Which altar (or gate) is the monk standing beside?
	var near_kind := ""
	if hub.near_spot >= 0 and hub.near_spot < hub.room.hub.spots.size():
		near_kind = str(hub.room.hub.spots[hub.near_spot].k)
	var exit: Dictionary = hub.room.hub.exit
	if Vector2(hub.player.x, hub.player.y).distance_to(Vector2(float(exit.x), float(exit.y))) < 72.0:
		near_kind = "exit"
	var ready := hub.ready()
	var hint := Loc.t("hubHint")
	if near_kind == "exit":
		hint = Loc.t("hubEnterKeyHint") if ready else Loc.t("hubNeed")
	elif near_kind == "melee" or near_kind == "ranged":
		if hub.near_spot >= 0 and hub.near_spot < hub.room.hub.spots.size():
			var sp: Dictionary = hub.room.hub.spots[hub.near_spot]
			var wid := str(sp.get("id", ""))
			if Content.WEAPONS.has(wid):
				hint = Loc.fmt_t("hubPedestalHint", {"name": Loc.s(Content.WEAPONS[wid].name)})
			else:
				hint = Loc.t("hubInteract")
	elif near_kind == "vow":
		hint = Loc.t("hubAltarVow")
	var hint_w := minf(460.0, u.vp.x - 40.0)
	Style.wrapped(u.ci, fb, Vector2((u.vp.x - hint_w) * 0.5, u.vp.y - 79.0), hint, 10, Style.BONE, hint_w, 2, 1, true)

	# Bottom bar: three loadout slots and the gate button.
	var bh := 37.0
	var by := u.vp.y - bh - 9.0
	var slot_w := 126.0
	var enter_w := 132.0
	var gap := 6.0
	var total := slot_w * 3.0 + gap * 3.0 + enter_w
	var sx := roundf((u.vp.x - total) * 0.5)
	var vow: Variant = Content.vow_by_id(hub.sel_vow)
	var slots := [
		{"k": "melee", "label": Loc.t("hubBeltMelee"), "id": hub.sel_melee, "icon": _weapon_icon(hub.sel_melee if hub.sel_melee != "" else "flail", "melee"), "empty": hub.sel_melee == "", "name": Loc.s(Content.WEAPONS[hub.sel_melee].name) if hub.sel_melee != "" else Loc.t("hubPick")},
		{"k": "ranged", "label": Loc.t("hubBeltRanged"), "id": hub.sel_ranged, "icon": _weapon_icon(hub.sel_ranged if hub.sel_ranged != "" else "xbow", "ranged"), "empty": hub.sel_ranged == "", "name": Loc.s(Content.WEAPONS[hub.sel_ranged].name) if hub.sel_ranged != "" else Loc.t("hubPick")},
		{"k": "vow", "label": Loc.t("hubBeltVow"), "id": hub.sel_vow, "icon": str(vow.icon) if vow != null else Content.VOW_NONE_ICON, "empty": false, "name": Loc.s(vow.name) if vow != null else Loc.t("hubNoVow")},
	]
	for s in slots:
		var kind := str(s.k)
		var sid := "hub_slot_" + kind
		var rect := Rect2(sx, by, slot_w, bh)
		var hov := u.hit(sid, rect)
		var on := focus_id == sid or hov or near_kind == kind
		var bg := Color(Style.INK.r, Style.INK.g, Style.INK.b, 0.85)
		u.ci.draw_rect(rect, bg, true)
		var border := Style.FLAME if on else (Style.with_alpha(Style.RUBRIC, 0.7) if bool(s.empty) else Style.BORDER)
		Style.draw_cut_rect(u.ci, rect, border, false, 2.0 if on else 1.5)
		var mod := Color(1, 1, 1, 0.4) if bool(s.empty) else Color.WHITE
		u.icon_fit(str(s.icon), Vector2(sx + 19.0, by + bh * 0.5), 28.0, mod)
		Style.text(u.ci, fb, Vector2(sx + 36.0, by + 3.0), str(s.label), 7, Style.DUST, 0, false)
		Style.text(u.ci, fb, Vector2(sx + 36.0, by + 15.0), str(s.name), 10, Style.RUBRIC if bool(s.empty) else Style.BONE, 0, true)
		sx += slot_w + gap
	# Enter the night.
	var erect := Rect2(sx, by, enter_w, bh)
	var ehov := u.hit("hub_enter", erect)
	var eon := focus_id == "hub_enter" or ehov
	u.ci.draw_rect(erect, Color("#2a1d1a") if ready else Color(Style.INK.r, Style.INK.g, Style.INK.b, 0.85), true)
	var eb := Style.FLAME if ready or eon else Style.BORDER
	Style.draw_cut_rect(u.ci, erect, eb, false, 2.0 if eon else 1.5)
	u.flame_c(Vector2(erect.position.x + 16.0, by + bh * 0.5), 1.05)
	Style.text(u.ci, fh, Vector2(erect.position.x + 28.0, by + 8.0), Loc.t("hubEnter"), 15, Style.BONE if ready else Style.DUST, 0, true)
