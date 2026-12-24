class_name AttackPrepPopup
extends Control
## Popup de Preparación de Asalto (3 Rondas estilo Empire Strike + Selección de Frontera).
## Se abre justo antes de lanzar un combate para elegir en qué orden entran tus líneas (R1 -> R2 -> R3)
## y desde qué frontera libre atacas, mostrando si hay historial previo contra ese objetivo.

var _target_region_id: String = ""
var _target_subzone_key: String = ""
var _available_source_ids: Array[String] = []
var _round_order_presets: Array[Array] = [
	["front", "ranged", "flank"],
	["front", "flank", "ranged"],
	["ranged", "front", "flank"],
	["ranged", "flank", "front"],
	["flank", "front", "ranged"],
	["flank", "ranged", "front"],
]
var _selected_order: Array[String] = ["front", "ranged", "flank"]
var _selected_troop_plan: Array[String] = ["osario_de_hueso", "espirales_de_umbria", "espectros_de_paso", "senor_del_sudario"]
var _troop_order_ids: Array[String] = []
var _round_troop_options: Array[OptionButton] = []
var _round_troop_icons: Array[TextureRect] = []
var _round_troop_stats_lbls: Array[Label] = []
var _icon_cache: Dictionary = {}

var _panel: PanelContainer
var _scroll: ScrollContainer
var _title_lbl: Label
var _info_lbl: Label
var _history_hint_lbl: Label
var _frontier_option: OptionButton
var _frontier_note_lbl: Label
var _r1_front_btn: Button
var _r1_ranged_btn: Button
var _r1_flank_btn: Button
var _order_option: OptionButton
var _launch_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.03, 0.03, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(360, 0)
	_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#1A1512"), GameData.COLOR_BLOOD, 2, 5, 5))
	center.add_child(_panel)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(340, 440)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(_title_lbl)

	var close_x := Button.new()
	close_x.text = "×"
	close_x.custom_minimum_size = Vector2(36, 36)
	ThemeFactory.style_accent_button(close_x, ThemeFactory.CARD_BG, GameData.COLOR_BLOOD)
	close_x.pressed.connect(hide_popup)
	top_row.add_child(close_x)

	_info_lbl = Label.new()
	_info_lbl.add_theme_font_size_override("font_size", 14)
	_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_info_lbl)

	_history_hint_lbl = Label.new()
	_history_hint_lbl.add_theme_font_size_override("font_size", 13)
	_history_hint_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.22))
	_history_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_history_hint_lbl)

	# 1. Selector de frontera de ataque
	var f_hdr := Label.new()
	f_hdr.text = "1. FRONTERA DESDE LA QUE ATACAS"
	f_hdr.add_theme_font_size_override("font_size", 13)
	f_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	vbox.add_child(f_hdr)

	_frontier_option = OptionButton.new()
	_frontier_option.custom_minimum_size = Vector2(0, 36)
	_frontier_option.clip_text = true
	vbox.add_child(_frontier_option)

	_frontier_note_lbl = Label.new()
	_frontier_note_lbl.add_theme_font_size_override("font_size", 12)
	_frontier_note_lbl.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.35))
	_frontier_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_frontier_note_lbl)

	# 2. Orden de rondas (R1 -> R2 -> R3)
	var r_hdr := Label.new()
	r_hdr.text = "2. ELIGE QUÉ LÍNEA ABRE LA RONDA 1 (Y EL ORDEN R1 -> R2 -> R3)"
	r_hdr.add_theme_font_size_override("font_size", 13)
	r_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	r_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(r_hdr)

	var r1_row := HBoxContainer.new()
	r1_row.add_theme_constant_override("separation", 6)
	vbox.add_child(r1_row)

	_r1_front_btn = Button.new()
	_r1_front_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_r1_front_btn.custom_minimum_size = Vector2(0, 42)
	_r1_front_btn.text = "R1: Frente\n(+35% vs Flanco)"
	_r1_front_btn.pressed.connect(func() -> void: _pick_r1("front"))
	r1_row.add_child(_r1_front_btn)

	_r1_ranged_btn = Button.new()
	_r1_ranged_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_r1_ranged_btn.custom_minimum_size = Vector2(0, 42)
	_r1_ranged_btn.text = "R1: Distancia\n(+35% vs Frente)"
	_r1_ranged_btn.pressed.connect(func() -> void: _pick_r1("ranged"))
	r1_row.add_child(_r1_ranged_btn)

	_r1_flank_btn = Button.new()
	_r1_flank_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_r1_flank_btn.custom_minimum_size = Vector2(0, 42)
	_r1_flank_btn.text = "R1: Flanco\n(+40% vs Dist.)"
	_r1_flank_btn.pressed.connect(func() -> void: _pick_r1("flank"))
	r1_row.add_child(_r1_flank_btn)

	_order_option = OptionButton.new()
	_order_option.custom_minimum_size = Vector2(0, 36)
	_order_option.clip_text = true
	for ord in _round_order_presets:
		_order_option.add_item("Orden completo: R1 %s -> R2 %s -> R3 %s" % [
			str(GameData.LINE_SHORT_NAMES[str(ord[0])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[1])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[2])]),
		])
	_order_option.item_selected.connect(_on_order_option_selected)
	vbox.add_child(_order_option)

	# 3. Selector táctico de 4 Rondas (R1-R4) con avatar, rol, ventana predilecta y stats
	var r4_hdr := Label.new()
	r4_hdr.text = "3. SELECTOR DE 4 RONDAS (R1–R4 · JUGABLES EN CUALQUIER RONDA)"
	r4_hdr.add_theme_font_size_override("font_size", 13)
	r4_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	r4_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(r4_hdr)

	var r4_box := VBoxContainer.new()
	r4_box.add_theme_constant_override("separation", 5)
	vbox.add_child(r4_box)

	_round_troop_options.clear()
	_round_troop_icons.clear()
	_round_troop_stats_lbls.clear()
	for r_idx in range(4):
		var slot_card := PanelContainer.new()
		slot_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SPECTRAL if r_idx < 3 else GameData.COLOR_VOID))
		var slot_vb := VBoxContainer.new()
		slot_vb.add_theme_constant_override("separation", 3)
		slot_card.add_child(slot_vb)

		var slot_row := HBoxContainer.new()
		slot_row.add_theme_constant_override("separation", 8)
		slot_vb.add_child(slot_row)

		var r_badge := Label.new()
		r_badge.text = "R%d" % (r_idx + 1)
		r_badge.custom_minimum_size = Vector2(28, 0)
		r_badge.add_theme_font_size_override("font_size", 14)
		r_badge.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		slot_row.add_child(r_badge)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_row.add_child(icon)
		_round_troop_icons.append(icon)

		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.custom_minimum_size = Vector2(0, 34)
		opt.clip_text = true
		var captured_idx := r_idx
		opt.item_selected.connect(func(sel: int) -> void: _on_round_troop_selected(captured_idx, sel))
		slot_row.add_child(opt)
		_round_troop_options.append(opt)

		var stats_l := Label.new()
		stats_l.add_theme_font_size_override("font_size", 11)
		stats_l.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		stats_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot_vb.add_child(stats_l)
		_round_troop_stats_lbls.append(stats_l)

		r4_box.add_child(slot_card)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	vbox.add_child(action_row)

	var cancel_btn := Button.new()
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0, 42)
	cancel_btn.text = "Cancelar"
	ThemeFactory.style_accent_button(cancel_btn, ThemeFactory.CARD_BG, ThemeFactory.INK_HARD)
	cancel_btn.pressed.connect(hide_popup)
	action_row.add_child(cancel_btn)

	_launch_btn = Button.new()
	_launch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_launch_btn.custom_minimum_size = Vector2(0, 42)
	_launch_btn.text = "Lanzar Asalto (-1 AP)"
	ThemeFactory.style_accent_button(_launch_btn, GameData.COLOR_BLOOD.darkened(0.12), GameData.COLOR_AMBER)
	_launch_btn.pressed.connect(_on_launch_pressed)
	action_row.add_child(_launch_btn)


func open_for_region(region_id: String) -> void:
	_target_subzone_key = ""
	_open_prep(region_id, "")


func open_for_subzone(region_id: String, subzone_key: String) -> void:
	_target_subzone_key = subzone_key
	_open_prep(region_id, subzone_key)


func _open_prep(region_id: String, subzone_key: String) -> void:
	var r := GameState.map.get_region(region_id)
	if r.is_empty():
		return
	_target_region_id = region_id
	_target_subzone_key = subzone_key
	var vp := get_viewport_rect().size
	var box_w := clampf(vp.x * 0.60, 350.0, 660.0)
	var box_h := clampf(vp.y * 0.84, 420.0, 700.0)
	_panel.custom_minimum_size = Vector2(box_w, box_h)
	if _scroll != null:
		_scroll.custom_minimum_size = Vector2(box_w - 20.0, box_h - 20.0)

	if subzone_key != "":
		var mr := GameState.map.get_macro_region_for_region(region_id)
		var subs: Dictionary = mr.get("subzones", {})
		var sub: Dictionary = subs.get(subzone_key, {})
		_title_lbl.text = "ASALTO DE SUBZONA — %s (%s)" % [str(sub.get("name", subzone_key)).to_upper(), str(mr.get("name", r["name"])).to_upper()]
	else:
		_title_lbl.text = "PREPARAR ASALTO — %s" % str(r["name"]).to_upper()
	var my_pwr := GameState.get_total_formation_power()
	var has_intel := GameState.map.has_exact_intel(r)
	var foe_pwr := GameState.get_region_power(r)
	var foe_txt := ("Poder %d" % foe_pwr) if has_intel else ("Amenaza %s" % str(GameState.map.get_region_threat_estimate(r, foe_pwr)["label"]))
	var env := GameState.get_current_environment()
	var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
	var biome_name := GameData.get_biome_display_name(biome_id)
	var t_pct := int(round(GameData.get_terrain_affinity_mod(GameState.invocator.profile_id, biome_id) * 100.0))
	var w_pct := int(round(float(env["invocator_weather_mod"]) * 100.0))
	_info_lbl.text = "Tu ejército: Poder %d · Defensor: %s · Coste: -%d AP\nEntorno actual: Terreno %s (%+d%%) · Clima %s (%+d%%) · %s" % [
		my_pwr, foe_txt, GameData.AP_COST_ASSAULT, biome_name, t_pct, str(env["weather_name"]), w_pct, str(env["time_of_day_name"])
	]

	# Buscar si ya combatimos antes en esta región para chivar cómo defendió
	var last_hist: Dictionary = {}
	for rep in GameState.reports:
		if str(rep.get("region_id", "")) == region_id:
			last_hist = rep
			break
	if not last_hist.is_empty() and not (last_hist.get("defense_order", []) as Array).is_empty():
		var d_ord: Array = last_hist["defense_order"]
		var parts := PackedStringArray()
		for i in range(d_ord.size()):
			parts.append("R%d %s" % [i + 1, str(GameData.LINE_SHORT_NAMES.get(str(d_ord[i]), str(d_ord[i])))])
		_history_hint_lbl.visible = true
		_history_hint_lbl.text = "Historial previo (Ciclo %d): esta región defendió %s." % [int(last_hist.get("cycle", 1)), " -> ".join(parts)]
	else:
		_history_hint_lbl.visible = false

	# Poblar fronteras libres vs protegidas (para subzonas, SOLO fronteras en contacto directo con ese sector)
	_available_source_ids.clear()
	_frontier_option.clear()
	var f_info := (
		GameState.map.get_subzone_attack_frontiers_info(region_id, subzone_key, "clan_circulo_ceniza")
		if subzone_key != ""
		else GameState.map.get_attack_frontiers_info(region_id, "clan_circulo_ceniza")
	)
	for a in f_info["available"]:
		var ad: Dictionary = a
		_available_source_ids.append(str(ad["source_id"]))
		_frontier_option.add_item("Desde %s (Frontera directa abierta)" % str(ad["source_name"]))
	if subzone_key != "" and bool(f_info.get("has_adjacent_sibling", false)):
		_available_source_ids.append(region_id)
		_frontier_option.add_item("Avance desde subzona contigua en %s" % str(r["name"]))
	if not _available_source_ids.is_empty():
		_frontier_option.select(0)

	var prot: Array = f_info["protected"]
	if prot.is_empty():
		_frontier_note_lbl.visible = false
	else:
		var p_notes := PackedStringArray()
		for p in prot:
			var pd: Dictionary = p
			p_notes.append("%s (%dc restantes · Ciclo %d)" % [str(pd["source_name"]), int(pd["cycles_remaining"]), GameState.cycle + int(pd["cycles_remaining"])])
		_frontier_note_lbl.visible = true
		_frontier_note_lbl.text = "Fronteras en protección hacia este objetivo: " + ", ".join(p_notes)

	_selected_order = GameState.invocator.attack_round_order.duplicate()
	if _selected_order.size() != 3:
		_selected_order = ["front", "ranged", "flank"]
	_sync_order_ui()
	_populate_4_round_troop_selectors()

	_launch_btn.disabled = _available_source_ids.is_empty() or not GameState.invocator.has_ap(GameData.AP_COST_ASSAULT)
	visible = true


func hide_popup() -> void:
	visible = false


func _pick_r1(line_id: String) -> void:
	var next_ord: Array[String] = [line_id]
	for ln in _selected_order:
		if ln != line_id:
			next_ord.append(ln)
	for ln in GameData.LINES:
		if not next_ord.has(ln):
			next_ord.append(ln)
	_selected_order = next_ord
	_sync_order_ui()


func _on_order_option_selected(index: int) -> void:
	if index >= 0 and index < _round_order_presets.size():
		var p: Array = _round_order_presets[index]
		_selected_order = [str(p[0]), str(p[1]), str(p[2])]
		_sync_order_ui()


func _sync_order_ui() -> void:
	var r1 := _selected_order[0]
	var btns := {"front": _r1_front_btn, "ranged": _r1_ranged_btn, "flank": _r1_flank_btn}
	for k in btns.keys():
		var b: Button = btns[k]
		if k == r1:
			ThemeFactory.style_accent_button(b, GameData.COLOR_AMBER.darkened(0.30), GameData.COLOR_AMBER)
		else:
			ThemeFactory.style_accent_button(b, ThemeFactory.INSET_BG, ThemeFactory.INK_HARD)
	for i in range(_round_order_presets.size()):
		var p: Array = _round_order_presets[i]
		if str(p[0]) == _selected_order[0] and str(p[1]) == _selected_order[1] and str(p[2]) == _selected_order[2]:
			_order_option.select(i)
			break


func _load_troop_icon(path: String) -> Texture2D:
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		_icon_cache[path] = tex
		return tex
	return null


func _populate_4_round_troop_selectors() -> void:
	_troop_order_ids = GameData.get_profile_troop_order(GameState.invocator.profile_id).duplicate()
	_selected_troop_plan = GameState.invocator.round_troop_plan.duplicate()
	while _selected_troop_plan.size() < 4:
		_selected_troop_plan.append(_troop_order_ids[mini(_selected_troop_plan.size(), _troop_order_ids.size() - 1)])
	for r_idx in range(4):
		var opt: OptionButton = _round_troop_options[r_idx]
		opt.clear()
		var sel_i := 0
		for i in range(_troop_order_ids.size()):
			var tid: String = _troop_order_ids[i]
			var td: Dictionary = GameData.get_unit_def(tid)
			opt.add_item("%s [%s · %s]" % [str(td.get("name", tid)), str(td.get("role_label", "")), str(td.get("preferred_window", "R1-R4"))])
			if tid == _selected_troop_plan[r_idx]:
				sel_i = i
		opt.select(sel_i)
		_selected_troop_plan[r_idx] = _troop_order_ids[sel_i]
		_refresh_round_troop_row(r_idx)


func _on_round_troop_selected(round_idx: int, item_idx: int) -> void:
	if round_idx < 0 or round_idx >= 4 or item_idx < 0 or item_idx >= _troop_order_ids.size():
		return
	_selected_troop_plan[round_idx] = _troop_order_ids[item_idx]
	_refresh_round_troop_row(round_idx)


func _refresh_round_troop_row(round_idx: int) -> void:
	var tid: String = _selected_troop_plan[round_idx]
	var td: Dictionary = GameData.get_unit_def(tid)
	_round_troop_icons[round_idx].texture = _load_troop_icon(str(td.get("avatar_path", td.get("portrait", ""))))
	var pref_rounds: Array = td.get("preferred_rounds", [1, 2, 3, 4])
	var in_window := pref_rounds.has(round_idx + 1)
	var win_note := "Ventana óptima %s" % str(td.get("preferred_window", "R1-R4")) if in_window else "Fuera de ventana orientativa (%s)" % str(td.get("preferred_window", "R1-R4"))
	_round_troop_stats_lbls[round_idx].text = "SPD %d · DEF %d · PWR %d · EVA %d · MIT %d%% · INI %d · Esen %d · %s" % [
		int(td.get("speed", 4)),
		int(td.get("defense", 5)),
		int(td.get("power", 5)),
		int(td.get("evasion", 3)),
		int(round(float(td.get("mitigation", 0.0)) * 100.0)),
		int(td.get("initiative", 3)),
		int(td.get("essence_cost", 0)),
		win_note,
	]
	_round_troop_stats_lbls[round_idx].add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20) if in_window else GameData.COLOR_AMBER)


func _on_launch_pressed() -> void:
	if _available_source_ids.is_empty():
		return
	var f_idx := clampi(_frontier_option.selected, 0, _available_source_ids.size() - 1)
	var source_id := _available_source_ids[f_idx]
	GameState.set_attack_round_order(_selected_order)
	GameState.set_round_troop_plan(_selected_troop_plan)
	hide_popup()
	if _target_subzone_key != "":
		GameState.attack_subzone(_target_region_id, _target_subzone_key, source_id)
	else:
		GameState.attack_region(_target_region_id, source_id)
