extends ScrollContainer
## Panel de Reportes de Combate, Alerta de Patrón copiable, Incidentes de Comercio/Base/Magia,
## Foro y Coordinación Táctica del Clan (con metadatos de temporada listos para multijugador) y Crónicas.

signal popup_report_requested(report: Dictionary)

@onready var report_card: PanelContainer = %ReportCard
@onready var battle_section_title: Label = %BattleSectionTitle
@onready var battle_enemy_filter: OptionButton = %BattleEnemyFilter
@onready var battle_outcome_filter: OptionButton = %BattleOutcomeFilter
@onready var battle_search_input: LineEdit = %BattleSearchInput
@onready var report_selector: OptionButton = %ReportSelector
@onready var open_popup_btn: Button = %OpenPopupBtn
@onready var report_header: Label = %ReportHeader
@onready var report_truce_banner: PanelContainer = %ReportTruceBanner
@onready var report_truce_label: Label = %ReportTruceLabel
@onready var report_details: Label = %ReportDetails
@onready var alert_text_edit: TextEdit = %AlertTextEdit
@onready var copy_alert_button: Button = %CopyAlertButton
@onready var publish_alert_btn: Button = %PublishAlertBtn
@onready var copy_feedback: Label = %CopyFeedback
@onready var trade_incidents_card: PanelContainer = %TradeIncidentsCard
@onready var incident_filter_row: HFlowContainer = %IncidentFilterRow
@onready var trade_incidents_box: VBoxContainer = %TradeIncidentsBox

@onready var sync_meta_label: Label = %SyncMetaLabel
@onready var sync_now_btn: Button = %SyncNowBtn
@onready var sync_mode_btn: Button = %SyncModeBtn
@onready var forum_filter_option: OptionButton = %ForumFilterOption
@onready var forum_cat_option: OptionButton = %ForumCatOption
@onready var forum_title_input: LineEdit = %ForumTitleInput
@onready var forum_body_input: TextEdit = %ForumBodyInput
@onready var forum_post_btn: Button = %ForumPostBtn
@onready var forum_threads_box: VBoxContainer = %ForumThreadsBox

@onready var chronicles_box: VBoxContainer = %ChroniclesBox

var _selected_index: int = 0
var _updating_selector := false
var _updating_battle_filters := false
var _filtered_reports: Array[Dictionary] = []
var _battle_enemy_filter_id: String = "all"
var _battle_outcome_filter_id: String = "all" # "all" | "victory" | "defeat"
var _battle_search_query: String = ""
var _compact_mode: bool = false
var _forum_filter_keys: Array[String] = ["all", "objective", "diplomacy", "combat", "trade"]
var _active_forum_filter: String = "all"
var _active_incident_filter: String = "all" # "all" | "battle" | "trade" | "logistics" | "magic"


func _ready() -> void:
	report_selector.item_selected.connect(_on_report_selected)
	open_popup_btn.pressed.connect(_on_open_popup_pressed)
	battle_outcome_filter.clear()
	battle_outcome_filter.add_item("Todos")
	battle_outcome_filter.add_item("Victorias")
	battle_outcome_filter.add_item("Derrotas")
	battle_outcome_filter.item_selected.connect(_on_battle_outcome_selected)
	battle_enemy_filter.item_selected.connect(_on_battle_enemy_selected)
	battle_search_input.text_changed.connect(_on_battle_search_changed)
	copy_alert_button.pressed.connect(_on_copy_alert_pressed)
	publish_alert_btn.pressed.connect(_on_publish_alert_pressed)
	report_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_BLOOD.darkened(0.15), 2, 3, 3))
	battle_section_title.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.32))
	ThemeFactory.style_accent_button(open_popup_btn, GameData.COLOR_AMBER.darkened(0.32))
	trade_incidents_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_AMBER.darkened(0.18), 2, 3, 3))
	ThemeFactory.style_accent_button(copy_alert_button, GameData.COLOR_AMBER.darkened(0.32))
	ThemeFactory.style_accent_button(publish_alert_btn, GameData.COLOR_SPECTRAL.darkened(0.32))
	ThemeFactory.style_accent_button(forum_post_btn, GameData.COLOR_AMBER.darkened(0.30))

	forum_filter_option.clear()
	forum_filter_option.add_item("Todas las categorías")
	for cat_id in GameData.FORUM_CATEGORY_ORDER:
		forum_filter_option.add_item(str(GameData.FORUM_CATEGORIES[cat_id]))
	forum_filter_option.item_selected.connect(_on_forum_filter_selected)

	forum_cat_option.clear()
	for cat_id in GameData.FORUM_CATEGORY_ORDER:
		forum_cat_option.add_item(str(GameData.FORUM_CATEGORIES[cat_id]))

	forum_post_btn.pressed.connect(_on_forum_post_pressed)
	sync_now_btn.pressed.connect(func() -> void: GameState.sync_with_server())
	sync_mode_btn.pressed.connect(func() -> void: GameState.cycle_sync_mode())
	ThemeFactory.style_accent_button(sync_now_btn, GameData.COLOR_SPECTRAL.darkened(0.32))

	GameState.state_changed.connect(refresh_view)
	GameState.combat_resolved.connect(_on_new_combat_report)
	refresh_view()


func set_compact_mode(compact: bool) -> void:
	_compact_mode = compact
	if not is_node_ready():
		return
	alert_text_edit.custom_minimum_size = Vector2(0, 150 if compact else 136)
	copy_alert_button.custom_minimum_size = Vector2(0, 46 if compact else 42)
	publish_alert_btn.custom_minimum_size = Vector2(0, 44 if compact else 42)
	forum_post_btn.custom_minimum_size = Vector2(0, 44 if compact else 40)


func _on_new_combat_report(_report: Dictionary) -> void:
	_selected_index = 0
	copy_feedback.text = ""
	refresh_view()


func _on_report_selected(index: int) -> void:
	if _updating_selector:
		return
	_selected_index = index
	copy_feedback.text = ""
	_render_selected_report()


func _on_open_popup_pressed() -> void:
	if _selected_index >= 0 and _selected_index < _filtered_reports.size():
		popup_report_requested.emit(_filtered_reports[_selected_index])


func _on_battle_enemy_selected(index: int) -> void:
	if _updating_battle_filters:
		return
	if index >= 0 and index < battle_enemy_filter.item_count:
		_battle_enemy_filter_id = str(battle_enemy_filter.get_item_metadata(index))
		_selected_index = 0
		_rebuild_battle_selector()
		_render_selected_report()


func _on_battle_outcome_selected(index: int) -> void:
	if _updating_battle_filters:
		return
	match index:
		1: _battle_outcome_filter_id = "victory"
		2: _battle_outcome_filter_id = "defeat"
		_: _battle_outcome_filter_id = "all"
	_selected_index = 0
	_rebuild_battle_selector()
	_render_selected_report()


func _on_battle_search_changed(new_text: String) -> void:
	_battle_search_query = new_text.strip_edges().to_lower()
	_selected_index = 0
	_rebuild_battle_selector()
	_render_selected_report()


func _rebuild_battle_selector() -> void:
	# Actualizar opciones de enemigo dinámicamente según el historial guardado
	_updating_battle_filters = true
	var enemy_map: Dictionary = {}
	for r in GameState.reports:
		var cid := str(r.get("defender_clan_id", "neutral"))
		var cname := str(r.get("defender_clan_name", cid))
		enemy_map[cid] = cname
	battle_enemy_filter.clear()
	battle_enemy_filter.add_item("Todos los enemigos")
	battle_enemy_filter.set_item_metadata(0, "all")
	var sel_idx := 0
	var cids: Array = enemy_map.keys()
	cids.sort()
	for cid_raw in cids:
		var cid := str(cid_raw)
		var idx := battle_enemy_filter.item_count
		battle_enemy_filter.add_item(str(enemy_map[cid]))
		battle_enemy_filter.set_item_metadata(idx, cid)
		if cid == _battle_enemy_filter_id:
			sel_idx = idx
	battle_enemy_filter.select(sel_idx)
	if sel_idx == 0:
		_battle_enemy_filter_id = "all"
	_updating_battle_filters = false

	_filtered_reports.clear()
	for r in GameState.reports:
		if _battle_enemy_filter_id != "all" and str(r.get("defender_clan_id", "neutral")) != _battle_enemy_filter_id:
			continue
		var won := bool(r.get("victory", false))
		if _battle_outcome_filter_id == "victory" and not won:
			continue
		if _battle_outcome_filter_id == "defeat" and won:
			continue
		if _battle_search_query != "":
			var hay := (str(r.get("region_name", "")) + " " + str(r.get("defender_clan_name", ""))).to_lower()
			if not hay.contains(_battle_search_query):
				continue
		_filtered_reports.append(r)

	_updating_selector = true
	report_selector.clear()
	if _filtered_reports.is_empty():
		report_selector.add_item("Sin combates con este filtro (%d guardados)" % GameState.reports.size())
		report_selector.disabled = true
		open_popup_btn.disabled = true
	else:
		report_selector.disabled = false
		open_popup_btn.disabled = false
		for r in _filtered_reports:
			var tag := "CONQUISTA" if bool(r.get("captured", false)) else ("VICTORIA" if bool(r["victory"]) else "DERROTA")
			var def_n := str(r.get("defender_clan_name", ""))
			var def_s := (" vs %s" % def_n) if def_n != "" else ""
			report_selector.add_item("C%d · %s%s (%s)" % [int(r["cycle"]), str(r["region_name"]), def_s, tag])
		_selected_index = clampi(_selected_index, 0, _filtered_reports.size() - 1)
		report_selector.select(_selected_index)
	_updating_selector = false


func _on_copy_alert_pressed() -> void:
	if alert_text_edit.text.strip_edges() == "":
		return
	DisplayServer.clipboard_set(alert_text_edit.text)
	copy_feedback.text = "¡Alerta copiada al portapapeles! Lista para pegar en el foro o chat externo."
	copy_feedback.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.15))


func _on_publish_alert_pressed() -> void:
	var res := GameState.publish_latest_combat_alert_to_forum()
	if bool(res.get("ok", false)):
		copy_feedback.text = "Alerta publicada como hilo táctico en el Foro del Clan."
		copy_feedback.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL)


func _on_forum_filter_selected(index: int) -> void:
	if index >= 0 and index < _forum_filter_keys.size():
		_active_forum_filter = _forum_filter_keys[index]
		_rebuild_forum_threads()


func _on_forum_post_pressed() -> void:
	var cat_idx := clampi(forum_cat_option.selected, 0, GameData.FORUM_CATEGORY_ORDER.size() - 1)
	var cat_id := GameData.FORUM_CATEGORY_ORDER[cat_idx]
	var res := GameState.post_forum_thread(cat_id, forum_title_input.text, forum_body_input.text, false)
	if bool(res.get("ok", false)):
		forum_title_input.text = ""
		forum_body_input.text = ""


func refresh_view() -> void:
	if not is_node_ready():
		return

	_rebuild_battle_selector()
	_render_selected_report()
	_rebuild_trade_incidents()
	_rebuild_forum_threads()
	_rebuild_chronicles()


func _render_selected_report() -> void:
	if _filtered_reports.is_empty():
		report_header.text = "NINGÚN ASALTO REGISTRADO" if GameState.reports.is_empty() else "NINGÚN COMBATE COINCIDE CON EL FILTRO"
		report_header.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		report_truce_banner.visible = false
		report_details.text = (
			"Selecciona una región adyacente en el mapa, elige el orden de tus 3 rondas y lanza un asalto para generar el parte de batalla."
			if GameState.reports.is_empty()
			else "Cambia el filtro de enemigo, resultado o texto para consultar combates anteriores."
		)
		alert_text_edit.text = ""
		copy_alert_button.disabled = true
		publish_alert_btn.disabled = true
		open_popup_btn.disabled = true
		return

	var r: Dictionary = _filtered_reports[_selected_index]
	var won := bool(r["victory"])
	var captured := bool(r.get("captured", false))
	var b_prog := int(round(float(r.get("siege_banner_progress", 0.0))))
	var b_delta := int(round(float(r.get("siege_banner_delta", 0.0))))
	var header_tag := "CONQUISTA (100%)" if captured else ("VICTORIA DE ASEDIO" if won else "ASALTO RECHAZADO")
	report_header.text = "%s — %s (Ciclo %d) · %d ATK vs %d DEF" % [
		header_tag,
		str(r["region_name"]).to_upper(),
		int(r["cycle"]),
		int(r["total_atk"]),
		int(r["total_def"]),
	]
	report_header.add_theme_color_override(
		"font_color",
		GameData.COLOR_FOOD.lightened(0.15) if won else GameData.COLOR_BLOOD.lightened(0.25)
	)

	# Estado vivo de Tiempo de Protección / Tregua en la región del reporte
	var live_r := GameState.map.get_region(str(r.get("region_id", "")))
	if not live_r.is_empty():
		var live_truce := int(live_r.get("truce_cycles", 0))
		var live_owner := str(live_r.get("owner", ""))
		report_truce_banner.visible = true
		if live_truce > 0:
			report_truce_banner.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SEA.lightened(0.22)))
			report_truce_label.text = "PROTECCIÓN ACTIVA EN %s: %d ciclo(s) restantes · Podrás volver a atacar en el Ciclo %d." % [
				str(live_r["name"]).to_upper(), live_truce, GameState.cycle + live_truce
			]
			report_truce_label.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.42))
		elif live_owner == GameData.OWNER_PLAYER:
			report_truce_banner.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SPECTRAL))
			report_truce_label.text = "REGIÓN BAJO TU CONTROL (%s) · Sin protección pendiente." % str(live_r["name"]).to_upper()
			report_truce_label.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.22))
		else:
			report_truce_banner.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
			report_truce_label.text = "FRONTERA ABIERTA (%s): sin protección activa · Atacable en la Carrera al 100%%." % str(live_r["name"]).to_upper()
			report_truce_label.add_theme_color_override("font_color", GameData.COLOR_AMBER.lightened(0.12))
	else:
		report_truce_banner.visible = false

	var lines := PackedStringArray()
	var rep_biome := str(r.get("biome_name", GameData.get_biome_display_name(str(r.get("biome_id", "plains")))))
	var rep_weather := str(r.get("weather_name", GameData.WEATHER_NAMES.get(str(r.get("weather_id", "cloudy")), "Nublado")))
	var rep_tod := str(r.get("time_of_day_name", GameData.TIME_OF_DAY_NAMES.get(str(r.get("time_of_day", "day")), "Día")))
	var rep_t_pct := int(round(float(r.get("terrain_mod", 0.0)) * 100.0))
	var rep_w_pct := int(round(float(r.get("weather_mod", 0.0)) * 100.0))
	lines.append("Entorno del choque: Terreno %s (%+d%%) · Clima %s (%+d%%) · %s" % [rep_biome, rep_t_pct, rep_weather, rep_w_pct, rep_tod])
	var def_ord: Array = r.get("defense_order", [])
	var atk_clan_tag := str(r.get("attacker_clan_tag", GameState.clan.clan_tag))
	var atk_clan_name := str(r.get("attacker_clan_name", GameState.clan.clan_name))
	var atk_banner := GameData.normalize_banner_config(r.get("attacker_clan_banner", GameState.clan.banner_config))
	lines.append("Clan atacante: [%s] %s · Estandarte: %s (%s / %s)" % [
		atk_clan_tag,
		atk_clan_name,
		str(GameData.BANNER_SHAPES.get(str(atk_banner["banner_shape"]), "Escudo")),
		str(atk_banner["primary_color"]),
		str(atk_banner["secondary_color"]),
	])
	if not def_ord.is_empty():
		var ord_s := PackedStringArray()
		for i in range(def_ord.size()):
			ord_s.append("R%d %s" % [i + 1, str(GameData.LINE_SHORT_NAMES.get(str(def_ord[i]), str(def_ord[i])))])
		lines.append("Cómo defendió %s: %s" % [str(r.get("defender_clan_name", "el enemigo")), " -> ".join(ord_s)])

	for lr in r.get("round_results", r.get("line_results", [])):
		var mark := "✓" if bool(lr.get("won", false)) else "✗"
		var lname := str(lr.get("line_name", "R%d: %s vs %s" % [
			int(lr.get("round", 1)),
			str(lr.get("atk_troop_name", "ATK")),
			str(lr.get("def_troop_name", "DEF")),
		]))
		lines.append("%s %s: %d ATK vs %d DEF — %s" % [
			mark,
			lname,
			int(lr.get("atk_power", 0)),
			int(lr.get("def_power", 0)),
			str(lr.get("counter_note", "")),
		])

	var fallen: Array = r.get("fallen_creatures", [])
	if fallen.is_empty():
		lines.append("Bajas propias: Ninguna criatura perdida (solo desgaste).")
	else:
		lines.append("Bajas propias: %s." % ", ".join(fallen))

	if captured:
		var sp: Dictionary = r.get("spoils", {})
		lines.append("Bandera de Asedio: ¡100% ALCANZADO! Región capturada y banderas rivales despejadas.")
		lines.append("Botín de conquista: +%d Alim, +%d Piedra, +%d Madera, +%d Esencia · +1 Vínculo." % [
			int(sp.get("food", 0)),
			int(sp.get("stone", 0)),
			int(sp.get("wood", 0)),
			int(sp.get("essence", 0)),
		])
	elif won:
		lines.append("Bandera de Asedio: +%d%% -> %d%%/100%% (+4 Esencia de incursión)." % [absi(b_delta), b_prog])
	else:
		var ext_txt := " (bandera extinguida)" if bool(r.get("siege_banner_extinguished", false)) else ""
		lines.append("Defensa rival exitosa: %+d%% a tu bandera -> %d%%/100%%%s." % [b_delta, b_prog, ext_txt])

	var truce_n := int(r.get("truce_applied", 0))
	if truce_n > 0:
		lines.append("Tregua corta de captura impuesta en la región: %d ciclos." % truce_n)
	else:
		lines.append("Carrera al 100% abierta: la región sigue disputable sin tregua hasta su captura.")

	report_details.text = "\n".join(lines)
	alert_text_edit.text = str(r.get("clan_alert_text", ""))
	copy_alert_button.disabled = false
	publish_alert_btn.disabled = false


func _classify_incident(tr: Dictionary) -> Dictionary:
	var kind := str(tr.get("kind", "")).to_lower()
	var route_name := str(tr.get("route_name", ""))
	if kind.begins_with("siege_") or kind.begins_with("base_"):
		var tag := "BASE DEL CLAN" if kind.begins_with("base_") else "BATALLA / ASEDIO"
		return {"cat": "battle", "tag": tag, "color": GameData.COLOR_BLOOD}
	if kind.begins_with("reinforcement_") or kind == "scout_intel" or kind == "food_attrition" or kind.begins_with("sync_"):
		var tag := "REFUERZOS" if kind.begins_with("reinforcement_") else ("INTELIGENCIA" if kind == "scout_intel" else ("SUSTENTO" if kind == "food_attrition" else "SINCRONIZACIÓN"))
		return {"cat": "logistics", "tag": tag, "color": GameData.COLOR_SPECTRAL}
	if kind.begins_with("ritual_") or kind.begins_with("incursion_") or kind == "era_event":
		var tag := "EVENTO DE ERA" if kind == "era_event" else ("ALTA MAGIA" if kind.begins_with("ritual_") else "INCURSIÓN")
		return {"cat": "magic", "tag": tag, "color": GameData.COLOR_VOID}
	if kind.begins_with("route_") or kind.begins_with("vehicle_") or kind.contains("trade") or route_name.contains("Ruta") or route_name.contains("Flota"):
		return {"cat": "trade", "tag": "COMERCIO / FLOTA", "color": GameData.COLOR_AMBER}
	return {"cat": "trade", "tag": "COMERCIO", "color": GameData.COLOR_AMBER}


func _rebuild_trade_incidents() -> void:
	for child in incident_filter_row.get_children():
		child.queue_free()
	for child in trade_incidents_box.get_children():
		child.queue_free()

	var counts := {"all": 0, "battle": 0, "trade": 0, "logistics": 0, "magic": 0}
	var classified: Array[Dictionary] = []
	for tr in GameState.trade.trade_reports:
		var info := _classify_incident(tr)
		var cat := str(info["cat"])
		counts["all"] = int(counts["all"]) + 1
		counts[cat] = int(counts.get(cat, 0)) + 1
		classified.append({"report": tr, "info": info})

	var filter_defs: Array[Dictionary] = [
		{"id": "all", "label": "Todos", "color": GameData.COLOR_PARCHMENT},
		{"id": "battle", "label": "Batalla", "color": GameData.COLOR_BLOOD},
		{"id": "trade", "label": "Comercio", "color": GameData.COLOR_AMBER},
		{"id": "logistics", "label": "Logística", "color": GameData.COLOR_SPECTRAL},
		{"id": "magic", "label": "Magia / Era", "color": GameData.COLOR_VOID},
	]
	for fd in filter_defs:
		var fid := str(fd["id"])
		var fcol: Color = fd["color"]
		var cnt := int(counts.get(fid, 0))
		var is_active := (_active_incident_filter == fid)
		var fbtn := Button.new()
		fbtn.text = "%s (%d)" % [str(fd["label"]), cnt]
		fbtn.custom_minimum_size = Vector2(0, 32)
		var bg := fcol.darkened(0.55) if is_active else ThemeFactory.INSET_BG
		var bd := fcol.lightened(0.10) if is_active else ThemeFactory.INK_HARD
		ThemeFactory.style_accent_button(fbtn, bg, bd)
		fbtn.pressed.connect(func() -> void:
			_active_incident_filter = fid
			_rebuild_trade_incidents()
		)
		incident_filter_row.add_child(fbtn)

	var shown := 0
	for item in classified:
		var tr: Dictionary = item["report"]
		var info: Dictionary = item["info"]
		var cat := str(info["cat"])
		if _active_incident_filter != "all" and cat != _active_incident_filter:
			continue
		shown += 1

		var cat_col: Color = info["color"]
		var cat_tag := str(info["tag"])
		var sev := str(tr.get("severity", "warning"))
		var text_col := ThemeFactory.PARCHMENT_TEXT
		if sev == "danger":
			text_col = GameData.COLOR_BLOOD.lightened(0.36)
		elif sev == "success":
			text_col = GameData.COLOR_FOOD.lightened(0.28)
		elif sev == "info":
			text_col = GameData.COLOR_SPECTRAL.lightened(0.26)

		var entry_card := PanelContainer.new()
		entry_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(cat_col))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		entry_card.add_child(vb)

		var header_row := HBoxContainer.new()
		header_row.add_theme_constant_override("separation", 6)
		vb.add_child(header_row)

		var badge_panel := PanelContainer.new()
		badge_panel.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(cat_col))
		var badge_lbl := Label.new()
		badge_lbl.text = cat_tag
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", cat_col.lightened(0.30))
		badge_panel.add_child(badge_lbl)
		header_row.add_child(badge_panel)

		var meta_lbl := Label.new()
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.text = "Ciclo %d · %s" % [int(tr.get("cycle", 1)), str(tr.get("region_name", tr.get("route_name", "Zora")))]
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		header_row.add_child(meta_lbl)

		var lbl := Label.new()
		lbl.text = str(tr.get("summary", ""))
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", text_col)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lbl)
		trade_incidents_box.add_child(entry_card)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = (
			"Sin sucesos registrados en esta categoría todavía."
			if _active_incident_filter != "all"
			else "Sin sucesos registrados. Banderas de Asedio, Comercio/Flota, Refuerzos, Inteligencia y Magia aparecerán aquí diferenciados por categoría."
		)
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		trade_incidents_box.add_child(empty_lbl)


func _rebuild_forum_threads() -> void:
	var meta := GameState.forum.get_sync_meta(GameState.season, GameState.cycle)
	var s_info := GameState.get_sync_status_info()
	var pend := int(s_info["pending_count"])
	sync_meta_label.text = "%s · Modo %s · Rev.%d (conf. %d) · %d pend.%s" % [
		str(meta["season_id"]),
		str(s_info["mode_label"]),
		int(s_info["revision"]),
		int(s_info["last_synced_revision"]),
		pend,
		(" · %d reconc." % int(s_info["reconciled_conflicts"])) if int(s_info["reconciled_conflicts"]) > 0 else "",
	]
	sync_meta_label.add_theme_color_override("font_color", GameData.COLOR_AMBER if pend > 0 else GameData.COLOR_MUTED)
	sync_mode_btn.text = "Modo: %s" % str(s_info["mode_label"])
	sync_now_btn.text = ("Sincronizar (%d)" % pend) if pend > 0 else "Sincronizar"
	sync_now_btn.disabled = (str(s_info["mode"]) == SeasonSyncAdapter.MODE_OFFLINE)

	for child in forum_threads_box.get_children():
		child.queue_free()

	var list := GameState.forum.get_filtered_threads(_active_forum_filter)
	if list.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Sin hilos en esta categoría. Publica una nota táctica para coordinar al clan."
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		forum_threads_box.add_child(empty_lbl)
		return

	var can_pin := GameState.governance.can_pin_forum()
	for t in list:
		var tid := str(t["id"])
		var cat := str(t.get("category", "objective"))
		var pinned := bool(t.get("pinned", false))
		var sync_st := str(t.get("sync_state", ForumSeasonSystem.THREAD_SYNC_SYNCED))
		var is_draft := (sync_st == ForumSeasonSystem.THREAD_SYNC_DRAFT)
		var cat_label := str(GameData.FORUM_CATEGORIES.get(cat, cat))
		var author_role := str(t.get("author_role", "member"))
		var role_label := GameState.governance.get_role_label(author_role)

		var accent := GameData.COLOR_AMBER if pinned else (GameData.COLOR_AMBER.darkened(0.15) if is_draft else GameData.COLOR_SPECTRAL)
		if cat == "combat":
			accent = GameData.COLOR_BLOOD
		elif cat == "diplomacy":
			accent = GameData.COLOR_ALLY
		elif cat == "trade":
			accent = GameData.COLOR_SEA

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(accent))
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 6)
		vbox.add_child(top_row)

		var sync_badge := "[BORRADOR LOCAL]" if is_draft else "[SERVIDOR]"
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "%s%s [%s] %s" % ["★ " if pinned else "", sync_badge, cat_label, str(t["title"])]
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", GameData.COLOR_AMBER if (pinned or is_draft) else ThemeFactory.PARCHMENT_TEXT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top_row.add_child(title)

		var pin_btn := Button.new()
		pin_btn.text = "Desfijar" if pinned else "Fijar"
		pin_btn.custom_minimum_size = Vector2(72, 32)
		pin_btn.disabled = not can_pin
		pin_btn.tooltip_text = "Fijar/desfijar hilo" if can_pin else "Solo Líder u Oficial pueden fijar hilos"
		pin_btn.pressed.connect(func() -> void: GameState.toggle_forum_pin(tid))
		top_row.add_child(pin_btn)

		var raw_tags: Array = t.get("tags", [])
		var tag_str := ""
		if not raw_tags.is_empty():
			var tp := PackedStringArray()
			for tg in raw_tags:
				tp.append("#" + str(tg))
			tag_str = " · " + " ".join(tp)

		var author_lbl := Label.new()
		author_lbl.text = "Por %s [%s] · Ciclo %d%s" % [str(t.get("author_name", "Miembro")), role_label, int(t.get("cycle", 1)), tag_str]
		author_lbl.add_theme_font_size_override("font_size", 13)
		author_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.15) if not is_draft else GameData.COLOR_AMBER)
		author_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(author_lbl)

		var body_lbl := Label.new()
		body_lbl.text = str(t.get("body", ""))
		body_lbl.add_theme_font_size_override("font_size", 14)
		body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(body_lbl)

		var replies: Array = t.get("replies", [])
		for rep in replies:
			var r_role := GameState.governance.get_role_label(str(rep.get("author_role", "member")))
			var r_lbl := Label.new()
			r_lbl.text = "  ↳ [C%d · %s (%s)]: %s" % [int(rep.get("cycle", 1)), str(rep.get("author_name", "")), r_role, str(rep.get("body", ""))]
			r_lbl.add_theme_font_size_override("font_size", 13)
			r_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.15))
			r_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vbox.add_child(r_lbl)

		forum_threads_box.add_child(card)


func _rebuild_chronicles() -> void:
	for child in chronicles_box.get_children():
		child.queue_free()

	for entry in GameState.chronicles:
		var lbl := Label.new()
		lbl.text = "• " + entry
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chronicles_box.add_child(lbl)
