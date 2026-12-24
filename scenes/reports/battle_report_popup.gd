class_name BattleReportPopup
extends Control
## Popup dedicado de Parte de Batalla por Rondas (estilo Empire Strike).
## Muestra claramente Ronda 1, Ronda 2 y Ronda 3 (orden atacante vs defensor, contras tácticas),
## estado de Bandera de Asedio, Tiempo de Protección, bajas y botín sin sacarte del Mapa.

const BANNER_PREVIEW_SCRIPT: Script = preload("res://scenes/clan/clan_banner_preview.gd")

signal history_requested

var _report: Dictionary = {}
var _panel: PanelContainer
var _banner_preview: Control
var _title_lbl: Label
var _sub_lbl: Label
var _truce_panel: PanelContainer
var _truce_lbl: Label
var _rounds_box: VBoxContainer
var _summary_lbl: Label
var _feedback_lbl: Label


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
	_panel.custom_minimum_size = Vector2(340, 0)
	_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#1A1512"), GameData.COLOR_AMBER, 2, 5, 5))
	center.add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_banner_preview = BANNER_PREVIEW_SCRIPT.new() as Control
	_banner_preview.custom_minimum_size = Vector2(34, 34)
	top_row.add_child(_banner_preview)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(_title_lbl)

	var close_x := Button.new()
	close_x.text = "×"
	close_x.custom_minimum_size = Vector2(36, 36)
	ThemeFactory.style_accent_button(close_x, ThemeFactory.CARD_BG, GameData.COLOR_BLOOD)
	close_x.pressed.connect(hide_popup)
	top_row.add_child(close_x)

	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_sub_lbl)

	_truce_panel = PanelContainer.new()
	_truce_lbl = Label.new()
	_truce_lbl.add_theme_font_size_override("font_size", 13)
	_truce_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_truce_panel.add_child(_truce_lbl)
	vbox.add_child(_truce_panel)

	var rounds_hdr := Label.new()
	rounds_hdr.text = "DESGLOSE POR RONDAS (TU ORDEN vs DEFENSA ENEMIGA)"
	rounds_hdr.add_theme_font_size_override("font_size", 14)
	rounds_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	rounds_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(rounds_hdr)

	_rounds_box = VBoxContainer.new()
	_rounds_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_rounds_box)

	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 14)
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_summary_lbl)

	_feedback_lbl = Label.new()
	_feedback_lbl.add_theme_font_size_override("font_size", 13)
	_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL)
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_feedback_lbl)

	var btn_row := HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 6)
	vbox.add_child(btn_row)

	var copy_btn := Button.new()
	copy_btn.text = "Copiar Alerta"
	copy_btn.custom_minimum_size = Vector2(126, 38)
	ThemeFactory.style_accent_button(copy_btn, GameData.COLOR_AMBER.darkened(0.32))
	copy_btn.pressed.connect(_on_copy_pressed)
	btn_row.add_child(copy_btn)

	var forum_btn := Button.new()
	forum_btn.text = "Publicar en Foro"
	forum_btn.custom_minimum_size = Vector2(138, 38)
	ThemeFactory.style_accent_button(forum_btn, GameData.COLOR_SPECTRAL.darkened(0.32))
	forum_btn.pressed.connect(_on_publish_pressed)
	btn_row.add_child(forum_btn)

	var hist_btn := Button.new()
	hist_btn.text = "Ver Historial"
	hist_btn.custom_minimum_size = Vector2(120, 38)
	ThemeFactory.style_accent_button(hist_btn, ThemeFactory.CARD_BG, GameData.COLOR_AMBER)
	hist_btn.pressed.connect(func() -> void:
		hide_popup()
		history_requested.emit()
	)
	btn_row.add_child(hist_btn)

	var ok_btn := Button.new()
	ok_btn.text = "Volver al Mapa"
	ok_btn.custom_minimum_size = Vector2(132, 38)
	ThemeFactory.style_accent_button(ok_btn, GameData.COLOR_BLOOD.darkened(0.22), GameData.COLOR_AMBER)
	ok_btn.pressed.connect(hide_popup)
	btn_row.add_child(ok_btn)


func show_report(report: Dictionary) -> void:
	_report = report
	_feedback_lbl.text = ""
	var vp := get_viewport_rect().size
	var box_w := clampf(vp.x * 0.62, 340.0, 720.0)
	var box_h := clampf(vp.y * 0.76, 360.0, 620.0)
	_panel.custom_minimum_size = Vector2(box_w, box_h)
	var sc: ScrollContainer = _panel.get_child(0) as ScrollContainer
	if sc != null:
		sc.custom_minimum_size = Vector2(box_w - 20.0, box_h - 20.0)

	var won := bool(report.get("victory", false))
	var captured := bool(report.get("captured", false))
	var b_prog := int(round(float(report.get("siege_banner_progress", 0.0))))
	var b_delta := int(round(float(report.get("siege_banner_delta", 0.0))))

	var headline := "¡CONQUISTA AL 100%!" if captured else ("VICTORIA DE ASEDIO (+%d%%)" % absi(b_delta) if won else "ASALTO RECHAZADO (%+d%%)" % b_delta)
	_title_lbl.text = "%s — %s" % [headline, str(report.get("region_name", "")).to_upper()]
	_title_lbl.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.20) if won else GameData.COLOR_BLOOD.lightened(0.32))
	_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#1A1512"), GameData.COLOR_FOOD if won else GameData.COLOR_BLOOD, 2, 5, 5))

	var def_name := str(report.get("defender_clan_name", "Guarnición"))
	var b_name := str(report.get("biome_name", GameData.get_biome_display_name(str(report.get("biome_id", "plains")))))
	var w_name := str(report.get("weather_name", GameData.WEATHER_NAMES.get(str(report.get("weather_id", "cloudy")), "Nublado")))
	var tod_name := str(report.get("time_of_day_name", GameData.TIME_OF_DAY_NAMES.get(str(report.get("time_of_day", "day")), "Día")))
	var t_pct := int(round(float(report.get("terrain_mod", 0.0)) * 100.0))
	var w_pct := int(round(float(report.get("weather_mod", 0.0)) * 100.0))
	var seed_val := int(report.get("rng_seed", -1))
	var seed_txt := (" · Dado suave 2d6 (±12%%) · Semilla #%d" % seed_val) if seed_val >= 0 else ""
	var atk_player_name := str(report.get("attacker_player_name", ""))
	var atk_clan_name := str(report.get("attacker_clan_name", GameState.clan.clan_name))
	var atk_clan_tag := str(report.get("attacker_clan_tag", GameState.clan.clan_tag))
	var atk_clan_banner: Dictionary = GameData.normalize_banner_config(report.get("attacker_clan_banner", GameState.clan.banner_config))
	if _banner_preview != null:
		_banner_preview.call("set_banner_config", atk_clan_banner)
	var atk_clan_disp := "[%s] %s" % [atk_clan_tag, atk_clan_name]
	var atk_plan_v: Variant = report.get("attacker_plan_meta", {})
	var atk_posture := str((atk_plan_v as Dictionary).get("posture", "Plan Humano")) if atk_plan_v is Dictionary else "Plan Humano"
	var atk_tag := ("Atacante: %s · %s [%s] · " % [atk_player_name, atk_clan_disp, atk_posture]) if atk_player_name != "" else ("Clan: %s · " % atk_clan_disp)
	var ai_txt := ""
	var ai_plan_v: Variant = report.get("defender_ai_plan", {})
	if ai_plan_v is Dictionary and not (ai_plan_v as Dictionary).is_empty():
		var ai_d: Dictionary = ai_plan_v
		ai_txt = "\nIA Rival: %s [%s · Esen %d/%d · Cupo %d/%d]" % [
			str(ai_d.get("profile_name", ai_d.get("profile_id", "Rival"))),
			str(ai_d.get("posture", "Equilibrado")),
			int(ai_d.get("essence_used", 0)),
			int(ai_d.get("essence_budget", 0)),
			int(ai_d.get("food_used", 0)),
			int(ai_d.get("food_cap", 0)),
		]
	var round_total := maxi(3, (report.get("tactical_4_rounds", []) as Array).size())
	_sub_lbl.text = "Ciclo %d · %sDefensor: %s · %d ATK vs %d DEF (%d/%d rondas)%s\nEntorno del choque: %s (%+d%%) · %s (%+d%%) · %s%s" % [
		int(report.get("cycle", 1)),
		atk_tag,
		def_name,
		int(report.get("total_atk", 0)),
		int(report.get("total_def", 0)),
		int(report.get("lines_won", 0)),
		round_total,
		seed_txt,
		b_name,
		t_pct,
		w_name,
		w_pct,
		tod_name,
		ai_txt,
	]

	var truce_n := int(report.get("truce_applied", 0))
	var f_truce := int(report.get("frontier_truce_applied", 0))
	var src_id := str(report.get("source_region_id", ""))
	var src_r := GameState.map.get_region(src_id)
	var src_name := str(src_r.get("name", src_id)) if src_id != "" else ""
	var live_r := GameState.map.get_region(str(report.get("region_id", "")))
	if not live_r.is_empty():
		truce_n = maxi(truce_n, int(live_r.get("truce_cycles", 0)))
	if truce_n > 0:
		_truce_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SEA.lightened(0.22)))
		_truce_lbl.text = "PROTECCIÓN DE CAPTURA ACTIVA: %d ciclo(s) restantes · Atacable de nuevo en Ciclo %d." % [truce_n, GameState.cycle + truce_n]
		_truce_lbl.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.42))
	elif f_truce > 0 and src_name != "":
		_truce_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SEA.lightened(0.22)))
		_truce_lbl.text = "FRONTERA %s -> %s EN PROTECCIÓN (%d ciclos · Ciclo %d). Bandera al %d%%/100%% (puedes atacar desde otra frontera libre)." % [
			src_name.to_upper(), str(report.get("region_name", "")).to_upper(), f_truce, GameState.cycle + f_truce, b_prog
		]
		_truce_lbl.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.42))
	else:
		_truce_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
		_truce_lbl.text = "CARRERA AL 100%% ABIERTA: Bandera al %d%%/100%% · Sin tregua de captura todavía." % b_prog
		_truce_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)

	for child in _rounds_box.get_children():
		child.queue_free()

	var t4: Array = report.get("tactical_4_rounds", [])
	var rounds: Array = t4 if t4.size() == 4 else report.get("round_results", report.get("line_results", []))
	for i in range(rounds.size()):
		var lr: Dictionary = rounds[i]
		var r_won := bool(lr.get("won", false))
		var r_accent := GameData.COLOR_FOOD if r_won else GameData.COLOR_BLOOD
		var r_card := PanelContainer.new()
		r_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(r_accent))
		var r_vb := VBoxContainer.new()
		r_vb.add_theme_constant_override("separation", 2)
		r_card.add_child(r_vb)

		var r_num := int(lr.get("round", i + 1))
		var atk_n := str(lr.get("atk_troop_name", lr.get("atk_line_name", lr.get("line_name", "Línea"))))
		var def_n := str(lr.get("def_troop_name", lr.get("def_line_name", atk_n)))
		var r_top := Label.new()
		r_top.text = "%s RONDA %d: %s (%d ATK) vs %s (%d DEF)" % [
			"✓" if r_won else "✗",
			r_num,
			atk_n,
			int(lr.get("atk_power", 0)),
			def_n,
			int(lr.get("def_power", 0)),
		]
		r_top.add_theme_font_size_override("font_size", 14)
		r_top.add_theme_color_override("font_color", r_accent.lightened(0.28))
		r_top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r_vb.add_child(r_top)

		var r_note := Label.new()
		var cum_note := ""
		if lr.has("atk_cum_casualties") and lr.has("def_cum_casualties"):
			cum_note = " · Bajas acum.: ATK %d%% / DEF %d%%" % [
				int(round(float(lr["atk_cum_casualties"]) * 100.0)),
				int(round(float(lr["def_cum_casualties"]) * 100.0)),
			]
		r_note.text = str(lr.get("counter_note", "")) + cum_note
		r_note.add_theme_font_size_override("font_size", 13)
		r_note.add_theme_color_override("font_color", ThemeFactory.PARCHMENT_TEXT)
		r_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r_vb.add_child(r_note)
		_rounds_box.add_child(r_card)

	var sum_lines := PackedStringArray()
	if report.has("atk_cum_casualties") and report.has("def_cum_casualties"):
		sum_lines.append("Bajas acumuladas (R1→R4, sin resurrección): Atacante %d%% · Defensor %d%%." % [
			int(round(float(report["atk_cum_casualties"]) * 100.0)),
			int(round(float(report["def_cum_casualties"]) * 100.0)),
		])
	var fallen: Array = report.get("fallen_creatures", [])
	sum_lines.append("Bajas propias: %s." % ("Ninguna criatura perdida (solo desgaste)" if fallen.is_empty() else ", ".join(fallen)))
	if captured:
		var sp: Dictionary = report.get("spoils", {})
		sum_lines.append("Botín de conquista: +%d Alim · +%d Piedra · +%d Madera · +%d Esencia · +1 Vínculo." % [
			int(sp.get("food", 0)), int(sp.get("stone", 0)), int(sp.get("wood", 0)), int(sp.get("essence", 0))
		])
	elif won:
		sum_lines.append("Botín de asedio: +4 Esencia · Bandera avanzada al %d%%/100%%." % b_prog)
	_summary_lbl.text = "\n".join(sum_lines)

	visible = true


func hide_popup() -> void:
	visible = false


func _on_copy_pressed() -> void:
	var txt := str(_report.get("clan_alert_text", ""))
	if txt != "":
		DisplayServer.clipboard_set(txt)
		_feedback_lbl.text = "Alerta copiada al portapapeles."


func _on_publish_pressed() -> void:
	var title := "Alerta táctica · %s (Ciclo %d)" % [str(_report.get("region_name", "")), int(_report.get("cycle", 1))]
	var res := GameState.post_forum_thread("combat", title, str(_report.get("clan_alert_text", "")), false, ["Alerta", "Combate"])
	if bool(res.get("ok", false)):
		_feedback_lbl.text = "Publicado en el Foro del Clan."
