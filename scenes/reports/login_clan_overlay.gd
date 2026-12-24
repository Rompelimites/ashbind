class_name LoginClanOverlay
extends Control
## Menú inicial de Acceso y Perfil de Invocador (Ashbind · Estilo 2, PC y móvil 390x780).
## - Barra superior: Nombre del Invocador, selector de los 6 arquetipos y botones Entrar / Continuar JSON v4.
## - Fila media asimétrica: Arte estrecho a la izquierda (estandarte + retrato) y tabla compacta de modificadores a la derecha.
## - Franja inferior a ancho completo: 8 tropas del arquetipo en rejilla 4x2 (PC) / 1x8 con scroll (390x780).

signal login_completed(result: Dictionary)

const WIDE_BREAKPOINT := 760.0
const BIOME_ORDER := ["forest", "plains", "mountain", "desert", "coast", "marsh", "snow", "tundra", "volcano", "ash"]
const WEATHER_ORDER := ["sun", "rain", "cloudy", "snow"]

var _panel: PanelContainer
var _scroll: ScrollContainer
var _top_inputs_box: BoxContainer
var _top_btns_box: BoxContainer
var _columns_box: BoxContainer
var _left_col: VBoxContainer
var _right_col: VBoxContainer
var _troops_section: VBoxContainer
var _legend_section: PanelContainer
var _legend_toggle_btn: Button
var _legend_body: GridContainer
var _legend_user_toggled: bool = false
var _alias_input: LineEdit
var _profile_opt: OptionButton
var _profile_icon: TextureRect
var _character_portrait: TextureRect
var _class_banner_lbl: Label
var _troops_grid: GridContainer
var _mods_box: VBoxContainer
var _feedback_lbl: Label
var _continue_btn: Button
var _confirm_btn: Button
var _icon_cache: Dictionary = {}
var _is_compact: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.02, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(332, 0)
	_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#1A1512"), GameData.COLOR_AMBER, 2, 5, 5))
	center.add_child(_panel)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(312, 440)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 8)
	_scroll.add_child(root_vb)

	# Cabecera principal
	var header := Label.new()
	header.text = "ASHBIND · ACCESO DEL INVOCADOR"
	header.add_theme_font_size_override("font_size", 17)
	header.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vb.add_child(header)

	# Bloque superior siempre accesible: Nombre + Selector de Arquetipo + Botones de entrada
	var top_card := PanelContainer.new()
	top_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER.darkened(0.25)))
	root_vb.add_child(top_card)

	var top_vb := VBoxContainer.new()
	top_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_vb.add_theme_constant_override("separation", 6)
	top_card.add_child(top_vb)

	_top_inputs_box = BoxContainer.new()
	_top_inputs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_inputs_box.add_theme_constant_override("separation", 10)
	top_vb.add_child(_top_inputs_box)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 3)
	_top_inputs_box.add_child(name_col)

	var name_hdr := Label.new()
	name_hdr.text = "NOMBRE DEL INVOCADOR"
	name_hdr.add_theme_font_size_override("font_size", 11)
	name_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20))
	name_col.add_child(name_hdr)

	_alias_input = LineEdit.new()
	_alias_input.placeholder_text = "Ej: Kaelen, Tejedor de Ceniza"
	_alias_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alias_input.custom_minimum_size = Vector2(0, 36)
	name_col.add_child(_alias_input)

	var arch_col := VBoxContainer.new()
	arch_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_col.add_theme_constant_override("separation", 3)
	_top_inputs_box.add_child(arch_col)

	var arch_hdr := Label.new()
	arch_hdr.text = "ARQUETIPO DE CLASE (6 CLASES)"
	arch_hdr.add_theme_font_size_override("font_size", 11)
	arch_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20))
	arch_col.add_child(arch_hdr)

	_profile_opt = OptionButton.new()
	_profile_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_opt.custom_minimum_size = Vector2(0, 36)
	_profile_opt.clip_text = true
	for pid in GameData.INVOCATOR_PROFILE_ORDER:
		var prof: Dictionary = GameData.INVOCATOR_PROFILES[pid]
		_profile_opt.add_item("%s (%s)" % [str(prof["name"]), str(prof["trait_name"])])
	_profile_opt.item_selected.connect(func(_idx: int) -> void: _refresh_preview())
	arch_col.add_child(_profile_opt)

	_top_btns_box = BoxContainer.new()
	_top_btns_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_btns_box.add_theme_constant_override("separation", 8)
	top_vb.add_child(_top_btns_box)

	_confirm_btn = Button.new()
	_confirm_btn.text = "Entrar a Zora"
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.custom_minimum_size = Vector2(0, 38)
	ThemeFactory.style_accent_button(_confirm_btn, GameData.COLOR_AMBER.darkened(0.28), GameData.COLOR_AMBER)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	_top_btns_box.add_child(_confirm_btn)

	_continue_btn = Button.new()
	_continue_btn.text = "Continuar Partida Guardada (JSON v4)"
	_continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_continue_btn.custom_minimum_size = Vector2(0, 38)
	_continue_btn.clip_text = true
	ThemeFactory.style_accent_button(_continue_btn, GameData.COLOR_SPECTRAL.darkened(0.32), GameData.COLOR_SPECTRAL)
	_continue_btn.pressed.connect(_on_continue_pressed)
	_top_btns_box.add_child(_continue_btn)

	_feedback_lbl = Label.new()
	_feedback_lbl.visible = false
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_vb.add_child(_feedback_lbl)

	# --- FILA MEDIA ASIMÉTRICA: Arte estrecho (izquierda) + Tabla de modificadores (derecha) ---
	_columns_box = BoxContainer.new()
	_columns_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns_box.add_theme_constant_override("separation", 10)
	root_vb.add_child(_columns_box)

	# Columna izquierda estrecha: Estandarte + Retrato (sin párrafo duplicado debajo)
	_left_col = VBoxContainer.new()
	_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_col.size_flags_stretch_ratio = 0.55
	_left_col.add_theme_constant_override("separation", 6)
	_columns_box.add_child(_left_col)

	var hero_card := PanelContainer.new()
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
	_left_col.add_child(hero_card)

	var hero_vb := VBoxContainer.new()
	hero_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_vb.add_theme_constant_override("separation", 6)
	hero_card.add_child(hero_vb)

	var art_row := HBoxContainer.new()
	art_row.alignment = BoxContainer.ALIGNMENT_CENTER
	art_row.add_theme_constant_override("separation", 10)
	hero_vb.add_child(art_row)

	var crest_box := VBoxContainer.new()
	crest_box.alignment = BoxContainer.ALIGNMENT_CENTER
	crest_box.add_theme_constant_override("separation", 3)
	art_row.add_child(crest_box)

	_profile_icon = TextureRect.new()
	_profile_icon.custom_minimum_size = Vector2(66, 66)
	_profile_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_profile_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_profile_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest_box.add_child(_profile_icon)

	var crest_tag := Label.new()
	crest_tag.text = "ESTANDARTE"
	crest_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest_tag.add_theme_font_size_override("font_size", 9)
	crest_tag.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	crest_box.add_child(crest_tag)

	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#120F0D"), GameData.COLOR_AMBER.darkened(0.20), 2, 2, 2, 3, 3))
	art_row.add_child(portrait_frame)

	_character_portrait = TextureRect.new()
	_character_portrait.custom_minimum_size = Vector2(116, 138)
	_character_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_character_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_frame.add_child(_character_portrait)

	_class_banner_lbl = Label.new()
	_class_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_class_banner_lbl.add_theme_font_size_override("font_size", 13)
	_class_banner_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	_class_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_vb.add_child(_class_banner_lbl)

	# Columna derecha ancha: Tabla compacta de bonificaciones y penalizaciones
	_right_col = VBoxContainer.new()
	_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_col.size_flags_stretch_ratio = 1.45
	_right_col.add_theme_constant_override("separation", 5)
	_columns_box.add_child(_right_col)

	var mods_hdr := Label.new()
	mods_hdr.text = "BONIFICACIONES Y PENALIZACIONES DE CLASE"
	mods_hdr.add_theme_font_size_override("font_size", 11)
	mods_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	mods_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_col.add_child(mods_hdr)

	var table_panel := PanelContainer.new()
	table_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.INSET_BG, ThemeFactory.INK_EDGE, 2, 2, 2, 6, 6))
	_right_col.add_child(table_panel)

	_mods_box = VBoxContainer.new()
	_mods_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mods_box.add_theme_constant_override("separation", 5)
	table_panel.add_child(_mods_box)

	# --- FRANJA INFERIOR A ANCHO COMPLETO: 8 unidades (4x2 en PC / 1x8 en móvil) ---
	_troops_section = VBoxContainer.new()
	_troops_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_troops_section.add_theme_constant_override("separation", 5)
	root_vb.add_child(_troops_section)

	var troops_hdr := Label.new()
	troops_hdr.text = "INVOCACIONES DE TROPA DEL ARQUETIPO (8 UNIDADES)"
	troops_hdr.add_theme_font_size_override("font_size", 11)
	troops_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20))
	troops_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_troops_section.add_child(troops_hdr)

	_troops_grid = GridContainer.new()
	_troops_grid.columns = 4
	_troops_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_troops_grid.add_theme_constant_override("h_separation", 6)
	_troops_grid.add_theme_constant_override("v_separation", 6)
	_troops_section.add_child(_troops_grid)

	# --- LEYENDA BREVE PARA NOVATOS (plegable en 390x780, expandida en escritorio) ---
	_build_novice_legend(root_vb)

	resized.connect(_apply_responsive_layout)


func open_login() -> void:
	_apply_responsive_layout()

	_alias_input.text = GameState.invocator.invocator_name
	var p_idx := GameData.INVOCATOR_PROFILE_ORDER.find(GameState.invocator.profile_id)
	_profile_opt.select(maxi(0, p_idx))

	_continue_btn.disabled = not GameState.has_saved_game()
	_feedback_lbl.text = ""
	_feedback_lbl.visible = false
	_refresh_preview()
	visible = true


func _apply_responsive_layout() -> void:
	if _panel == null or _scroll == null:
		return
	var vp := size if size.x > 10.0 else get_viewport_rect().size
	if vp.x <= 0.0:
		vp = Vector2(390, 780)
	_is_compact = vp.x < WIDE_BREAKPOINT

	var box_w := clampf(vp.x - 24.0, 324.0, 366.0) if _is_compact else clampf(vp.x - 48.0, 740.0, 1120.0)
	var box_h := clampf(vp.y - 36.0, 420.0, 720.0) if _is_compact else clampf(vp.y - 44.0, 540.0, 740.0)
	_panel.custom_minimum_size = Vector2(box_w, box_h)
	_scroll.custom_minimum_size = Vector2(box_w - 20.0, box_h - 20.0)

	_top_inputs_box.vertical = _is_compact
	_top_btns_box.vertical = _is_compact
	_columns_box.vertical = _is_compact
	_troops_grid.columns = 1 if _is_compact else 4
	_profile_icon.custom_minimum_size = Vector2(58, 58) if _is_compact else Vector2(68, 68)
	_character_portrait.custom_minimum_size = Vector2(96, 114) if _is_compact else Vector2(118, 140)
	if _legend_body != null:
		_legend_body.columns = 1 if _is_compact else 2
	if not _legend_user_toggled and _legend_body != null:
		_set_legend_expanded(not _is_compact)

	if visible and _profile_opt != null:
		var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
		var pid := GameData.INVOCATOR_PROFILE_ORDER[p_idx]
		_rebuild_modifiers_table(pid, GameData.INVOCATOR_PROFILES[pid])


func hide_login() -> void:
	visible = false


func _load_icon(path: String) -> Texture2D:
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path)
		_icon_cache[path] = t
		return t
	return null


func _resolve_character_portrait_path(prof: Dictionary) -> String:
	for key in ["full_portrait", "avatar_portrait", "emblem_path"]:
		var p := str(prof.get(key, ""))
		if p != "" and ResourceLoader.exists(p):
			return p
	return ""


func get_selected_character_portrait_path() -> String:
	var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
	var pid := GameData.INVOCATOR_PROFILE_ORDER[p_idx]
	return _resolve_character_portrait_path(GameData.INVOCATOR_PROFILES[pid])


func get_selected_class_emblem_path() -> String:
	var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
	var pid := GameData.INVOCATOR_PROFILE_ORDER[p_idx]
	var prof: Dictionary = GameData.INVOCATOR_PROFILES[pid]
	return str(prof.get("emblem_path", ""))


func _refresh_preview() -> void:
	var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
	var pid := GameData.INVOCATOR_PROFILE_ORDER[p_idx]
	var prof: Dictionary = GameData.INVOCATOR_PROFILES[pid]

	var emb_path := str(prof.get("emblem_path", prof.get("avatar_portrait", "")))
	_profile_icon.texture = _load_icon(emb_path)

	var char_path := _resolve_character_portrait_path(prof)
	_character_portrait.texture = _load_icon(char_path)

	_class_banner_lbl.text = "%s · %s" % [str(prof["name"]), str(prof.get("trait_name", ""))]

	_rebuild_troops_grid(pid)
	_rebuild_modifiers_table(pid, prof)


func _rebuild_troops_grid(profile_id: String) -> void:
	for child in _troops_grid.get_children():
		child.queue_free()

	var troop_ids := GameData.get_profile_troop_order(profile_id)
	for tid in troop_ids:
		var td := GameData.get_unit_def(tid)
		var tier := str(td.get("tier", "base"))
		var border_col := ThemeFactory.INK_EDGE
		if tier == "legendary":
			border_col = GameData.COLOR_AMBER
		elif tier == "special":
			border_col = GameData.COLOR_SPECTRAL

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, border_col, 2, 2, 2, 5, 4))
		_troops_grid.add_child(card)

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)

		var av := TextureRect.new()
		av.custom_minimum_size = Vector2(36, 36)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var av_path := str(td.get("avatar_path", ""))
		av.texture = _load_icon(av_path) if av_path != "" else _profile_icon.texture
		row.add_child(av)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)

		var tier_tag := " ★" if tier == "special" else (" ♛" if tier == "legendary" else "")
		var name_lbl := Label.new()
		name_lbl.text = "%s%s" % [str(td.get("name", tid)), tier_tag]
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER if tier == "legendary" else (GameData.COLOR_SPECTRAL.lightened(0.18) if tier == "special" else GameData.COLOR_PARCHMENT))
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(name_lbl)

		var eva_pct := int(round(GameData.compute_unit_evasion_pct(td) * 100.0))
		var mit_pct := int(round(float(td.get("mitigation", 0.0)) * 100.0))
		var stats_lbl := Label.new()
		stats_lbl.text = "%s · FUE %d · DEF %d · VEL %d · EVA %d%% · MIT %d%%" % [
			str(td.get("role_label", "")),
			int(td.get("power", 0)),
			int(td.get("defense", 0)),
			int(td.get("speed", 0)),
			eva_pct,
			mit_pct,
		]
		stats_lbl.add_theme_font_size_override("font_size", 10)
		stats_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(stats_lbl)


func _rebuild_modifiers_table(profile_id: String, prof: Dictionary) -> void:
	for child in _mods_box.get_children():
		child.queue_free()

	# 1. Economía
	var econ_items: Array[Dictionary] = []
	var mana_max := int(prof.get("max_mana_bonus", 0))
	if mana_max != 0:
		econ_items.append({"text": "Maná máx %+d" % mana_max, "sign": 1 if mana_max > 0 else -1})
	var mana_reg := int(prof.get("mana_regen_bonus", 0))
	if mana_reg != 0:
		econ_items.append({"text": "Maná/ciclo %+d" % mana_reg, "sign": 1 if mana_reg > 0 else -1})
	var ess_reg := int(prof.get("essence_regen_bonus", 0))
	if ess_reg != 0:
		econ_items.append({"text": "Esencia/ciclo %+d" % ess_reg, "sign": 1 if ess_reg > 0 else -1})
	var food_cap := int(prof.get("food_cap_bonus", 0))
	if food_cap != 0:
		econ_items.append({"text": "Cupo %+d" % food_cap, "sign": 1 if food_cap > 0 else -1})
	var ess_fallen := int(prof.get("essence_per_fallen", 0))
	if ess_fallen > 0:
		econ_items.append({"text": "+%d Esen/baja" % ess_fallen, "sign": 1})
	var m_costs: Dictionary = prof.get("mana_cost_mult_by_role", {})
	for rk in m_costs.keys():
		var pct := int(round((float(m_costs[rk]) - 1.0) * 100.0))
		if pct != 0:
			econ_items.append({"text": "Maná %s %+d%%" % [str(rk).capitalize(), pct], "sign": 1 if pct < 0 else -1})
	var e_costs: Dictionary = prof.get("essence_cost_mult_by_role", {})
	for rk in e_costs.keys():
		var pct := int(round((float(e_costs[rk]) - 1.0) * 100.0))
		if pct != 0:
			econ_items.append({"text": "Esen %s %+d%%" % [str(rk).capitalize(), pct], "sign": 1 if pct < 0 else -1})
	if econ_items.is_empty():
		econ_items.append({"text": "Base equilibrada (0%)", "sign": 0})
	_add_modifier_table_row("◈", "Economía", econ_items, GameData.COLOR_AMBER)

	# 2. Líneas / Defensa
	var line_items: Array[Dictionary] = []
	var lb: Dictionary = prof.get("line_bonuses", {})
	var role_labels := {"front": "Frente", "ranged": "Distancia", "flank": "Flanco"}
	for rk in ["front", "ranged", "flank"]:
		var pct := int(round(float(lb.get(rk, 0.0)) * 100.0))
		if pct != 0:
			line_items.append({"text": "%s %+d%%" % [role_labels[rk], pct], "sign": 1 if pct > 0 else -1})
	var p_def := int(round(float(prof.get("player_def_bonus", 0.0)) * 100.0))
	if p_def != 0:
		line_items.append({"text": "Defensa %+d%%" % p_def, "sign": 1 if p_def > 0 else -1})
	var base_red := int(round(float(prof.get("base_siege_reduction", 0.0)) * 100.0))
	if base_red != 0:
		line_items.append({"text": "Asedio Base -%d%%" % base_red, "sign": 1})
	var rel_mult := int(round((float(prof.get("relic_power_mult", 1.0)) - 1.0) * 100.0))
	if rel_mult != 0:
		line_items.append({"text": "Reliquias %+d%%" % rel_mult, "sign": 1 if rel_mult > 0 else -1})
	if line_items.is_empty():
		line_items.append({"text": "Líneas estándar (0%)", "sign": 0})
	_add_modifier_table_row("⚔", "Líneas / Def", line_items, GameData.COLOR_SPECTRAL)

	# 3. Clima / Eclipses y Ciclo Multi-Luna (2 Noche / 2 Día / 2 Neutros)
	var env_items: Array[Dictionary] = []
	var l_align := GameData.get_lunar_alignment_info(profile_id)
	var l_grp := str(l_align.get("group", "neutral"))
	var l_lbl := str(l_align.get("label", "Neutro"))
	var l_ecl := int(round(float(l_align.get("eclipse", 0.0)) * 100.0))
	if l_grp == "night":
		env_items.append({"text": "Lunas: %s (+%d%% Noche · %+d%% Eclipse)" % [l_lbl, int(round(float(l_align.get("night", 0.0)) * 100.0)), l_ecl], "sign": 1})
	elif l_grp == "day":
		env_items.append({"text": "Lunas: %s (+%d%% Día · %+d%% Eclipse)" % [l_lbl, int(round(float(l_align.get("day", 0.0)) * 100.0)), l_ecl], "sign": 1})
	else:
		env_items.append({"text": "Lunas: %s (0%% Día/Noche · %+d%% Eclipse)" % [l_lbl, l_ecl], "sign": 0})
	if GameState != null and GameState.has_method("get_lunar_status"):
		var ls: Dictionary = GameState.get_lunar_status(profile_id)
		var lmod := int(round(float(ls.get("invocator_lunar_mod", 0.0)) * 100.0))
		env_items.append({"text": "Cielo actual: %s (%+d%%)" % [str(ls.get("state_name", "Día Solar")), lmod], "sign": 1 if lmod > 0 else (-1 if lmod < 0 else 0)})
	for wid in WEATHER_ORDER:
		var wm := int(round(GameData.get_weather_affinity_mod(profile_id, wid) * 100.0))
		if wm != 0:
			env_items.append({"text": "%s %+d%%" % [str(GameData.WEATHER_NAMES.get(wid, wid)), wm], "sign": 1 if wm > 0 else -1})
	for bid in BIOME_ORDER:
		var bm := int(round(GameData.get_terrain_affinity_mod(profile_id, bid) * 100.0))
		if bm != 0:
			env_items.append({"text": "%s %+d%%" % [GameData.get_biome_display_name(bid), bm], "sign": 1 if bm > 0 else -1})
	var fav_rit := str(prof.get("favored_ritual", ""))
	if fav_rit != "":
		var rit_disc := int(round(float(prof.get("ritual_essence_discount", 0.0)) * 100.0))
		var rit_extra := int(prof.get("ritual_extra_cycles", 0))
		env_items.append({
			"text": "Eclipse %s (-%d%% Esen, +%dc)" % [fav_rit.replace("_", " ").capitalize(), rit_disc, rit_extra],
			"sign": 1,
		})
	_add_modifier_table_row("☀", "Clima / Eclipses", env_items, GameData.COLOR_FOOD)

	# 4. Desgaste
	var att_items: Array[Dictionary] = []
	var cas_red := int(round(float(prof.get("casualty_reduction", 0.0)) * 100.0))
	if cas_red != 0:
		att_items.append({"text": "Bajas combate -%d%%" % cas_red, "sign": 1 if cas_red > 0 else -1})
	var inc_att := int(round((float(prof.get("incursion_attrition_mult", 1.0)) - 1.0) * 100.0))
	if inc_att != 0:
		att_items.append({"text": "Desgaste incursión %+d%%" % inc_att, "sign": 1 if inc_att < 0 else -1})
	var loot_m: Dictionary = prof.get("incursion_loot_mult", {})
	for lk in loot_m.keys():
		var lp := int(round((float(loot_m[lk]) - 1.0) * 100.0))
		if lp != 0:
			att_items.append({"text": "Botín %s %+d%%" % [str(lk).capitalize(), lp], "sign": 1})
	if att_items.is_empty():
		att_items.append({"text": "Sin penalizaciones extra", "sign": 0})
	_add_modifier_table_row("✚", "Desgaste", att_items, GameData.COLOR_BLOOD.lightened(0.18))


func _add_modifier_table_row(glyph: String, category_name: String, items: Array[Dictionary], accent: Color) -> void:
	var row_panel := PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, accent.darkened(0.32), 1, 1, 1, 6, 4))
	_mods_box.add_child(row_panel)

	var row_box := BoxContainer.new()
	row_box.vertical = _is_compact
	row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_box.add_theme_constant_override("separation", 6)
	row_panel.add_child(row_box)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(0, 22) if _is_compact else Vector2(124, 24)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(accent.darkened(0.15)))
	row_box.add_child(badge)

	var badge_lbl := Label.new()
	badge_lbl.text = "%s %s" % [glyph, category_name]
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.add_theme_color_override("font_color", accent.lightened(0.22))
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	badge.add_child(badge_lbl)

	var vals_flow := HFlowContainer.new()
	vals_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vals_flow.add_theme_constant_override("h_separation", 8)
	vals_flow.add_theme_constant_override("v_separation", 3)
	row_box.add_child(vals_flow)

	for it in items:
		var sgn := int(it.get("sign", 0))
		var prefix := "▲ " if sgn > 0 else ("▼ " if sgn < 0 else "• ")
		var chip := Label.new()
		chip.text = prefix + str(it.get("text", ""))
		chip.add_theme_font_size_override("font_size", 11)
		var col := GameData.COLOR_PARCHMENT.darkened(0.08)
		if sgn > 0:
			col = GameData.COLOR_FOOD.lightened(0.24)
		elif sgn < 0:
			col = GameData.COLOR_BLOOD.lightened(0.32)
		chip.add_theme_color_override("font_color", col)
		vals_flow.add_child(chip)


func submit_form() -> Dictionary:
	var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
	var res := GameState.configure_login_profile(
		"",
		_alias_input.text,
		GameData.INVOCATOR_PROFILE_ORDER[p_idx]
	)
	if bool(res.get("ok", false)):
		_feedback_lbl.text = ""
		_feedback_lbl.visible = false
		visible = false
		login_completed.emit(res)
	else:
		_feedback_lbl.text = str(res.get("reason", "Datos inválidos."))
		_feedback_lbl.visible = true
	return res


func _on_confirm_pressed() -> void:
	submit_form()


func _on_continue_pressed() -> void:
	if GameState.load_game():
		visible = false
		login_completed.emit({"ok": true, "loaded_save": true})
	else:
		_feedback_lbl.text = "No se encontró una partida JSON v4 válida para continuar."
		_feedback_lbl.visible = true


func _build_novice_legend(parent_vb: VBoxContainer) -> void:
	_legend_section = PanelContainer.new()
	_legend_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend_section.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.INSET_BG, ThemeFactory.INK_EDGE, 1, 1, 1, 8, 5))
	parent_vb.add_child(_legend_section)

	var l_vb := VBoxContainer.new()
	l_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_vb.add_theme_constant_override("separation", 5)
	_legend_section.add_child(l_vb)

	_legend_toggle_btn = Button.new()
	_legend_toggle_btn.flat = true
	_legend_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_legend_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend_toggle_btn.add_theme_font_size_override("font_size", 11)
	_legend_toggle_btn.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	_legend_toggle_btn.pressed.connect(func() -> void:
		_legend_user_toggled = true
		_set_legend_expanded(not _legend_body.visible)
	)
	l_vb.add_child(_legend_toggle_btn)

	_legend_body = GridContainer.new()
	_legend_body.columns = 2
	_legend_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend_body.add_theme_constant_override("h_separation", 10)
	_legend_body.add_theme_constant_override("v_separation", 4)
	l_vb.add_child(_legend_body)

	var entries := [
		{"icon": "✦", "title": "Maná", "desc": "invocar tropas base, explorar niebla y acciones tácticas por ciclo.", "col": GameData.COLOR_SPECTRAL.lightened(0.20)},
		{"icon": "◈", "title": "Esencia", "desc": "reclutar tropas Especiales/Legendarias y lanzar Eclipses globales.", "col": GameData.COLOR_AMBER.lightened(0.15)},
		{"icon": "⛨", "title": "Cupo / Vínculo", "desc": "límite máximo de tropas activas que tu invocador y clan sostienen.", "col": GameData.COLOR_PARCHMENT},
		{"icon": "🌾", "title": "Alimento", "desc": "mantiene el Cupo del clan; si falta, bloquea invocaciones y desgasta.", "col": GameData.COLOR_FOOD.lightened(0.24)},
		{"icon": "🪵", "title": "Madera", "desc": "construye y repone muelles, barcos de desembarco y navíos de ruta.", "col": GameData.COLOR_AMBER},
		{"icon": "🪨", "title": "Piedra", "desc": "fortifica regiones y aumenta la resistencia de la Base del Clan.", "col": GameData.COLOR_PARCHMENT.darkened(0.10)},
		{"icon": "🪙", "title": "Oro", "desc": "compra recursos a otros clanes, financia acuerdos comerciales y costea edificaciones, mejoras y carretas/logística.", "col": GameData.COLOR_AMBER.lightened(0.12)},
		{"icon": "⚑", "title": "Regiones / Base", "desc": "cada subzona da recursos; unificar una macro-región activa su bono.", "col": GameData.COLOR_SPECTRAL.lightened(0.16)},
		{"icon": "✚", "title": "Desgaste", "desc": "bajas sufridas en batallas o incursiones (no se resucitan entre rondas).", "col": GameData.COLOR_BLOOD.lightened(0.32)},
		{"icon": "☀", "title": "Clima / Eclipses", "desc": "ciclo multi-luna (2 Noche / 2 Día / 2 Neutros), eclipses erráticos y clima.", "col": GameData.COLOR_FOOD.lightened(0.20)},
		{"icon": "⚔", "title": "EVA vs MIT", "desc": "EVA esquiva golpes (alta en rápidas/ligeras, 0-2% en pesadas); MIT amortigua daño de Especiales/Legendarias (alta en Acorazadas/Frente).", "col": GameData.COLOR_AMBER.lightened(0.10)},
	]
	for e in entries:
		var item_lbl := Label.new()
		item_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item_lbl.text = "%s %s: %s" % [str(e["icon"]), str(e["title"]), str(e["desc"])]
		item_lbl.add_theme_font_size_override("font_size", 10)
		item_lbl.add_theme_color_override("font_color", e["col"] as Color)
		_legend_body.add_child(item_lbl)

	_set_legend_expanded(true)


func _set_legend_expanded(expanded: bool) -> void:
	if _legend_body == null or _legend_toggle_btn == null:
		return
	_legend_body.visible = expanded
	_legend_toggle_btn.text = (
		"▾ GUÍA RÁPIDA DE RECURSOS Y STATS (NOVATO)"
		if expanded
		else "▸ GUÍA RÁPIDA DE RECURSOS Y STATS (pulsa para mostrar)"
	)
