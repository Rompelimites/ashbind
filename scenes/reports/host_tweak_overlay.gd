class_name HostTweakOverlay
extends Control
## Panel rápido de ajustes en caliente (restringido a Host / Debug).
## Permite ajustar costes de Esencia, modificadores climáticos o recargar tablas base
## sin perder el estado de la partida. Atajo: F9.

var _panel: PanelContainer
var _scroll: ScrollContainer
var _status_lbl: Label
var _troop_opt: OptionButton
var _ess_spin: SpinBox
var _profile_opt: OptionButton
var _weather_opt: OptionButton
var _weather_spin: SpinBox
var _cmd_input: LineEdit
var _feedback_lbl: Label
var _march_status_lbl: Label
var _march_speed_spin: SpinBox
var _queue_status_lbl: Label
var _queue_speed_spin: SpinBox
var _lunar_status_lbl: Label
var _lunar_opt: OptionButton
var _all_troop_ids: Array[String] = []
var _weather_ids: Array[String] = ["sun", "rain", "cloudy", "snow"]
var _lunar_states: Array[String] = ["auto", "day", "night", "convergence", "eclipse"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.02, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(340, 0)
	_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#1A1512"), GameData.COLOR_AMBER, 2, 5, 5))
	center.add_child(_panel)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(330, 420)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	_scroll.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vb.add_child(top_row)

	var title := Label.new()
	title.text = "AJUSTES EN CALIENTE (HOST / DEBUG)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(36, 36)
	ThemeFactory.style_accent_button(close_btn, ThemeFactory.CARD_BG, GameData.COLOR_BLOOD)
	close_btn.pressed.connect(hide_overlay)
	top_row.add_child(close_btn)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_lbl)

	# 1. Ajuste de Esencia por tropa
	var ess_hdr := Label.new()
	ess_hdr.text = "1. COSTE DE ESENCIA POR TROPA"
	ess_hdr.add_theme_font_size_override("font_size", 13)
	ess_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.18))
	vb.add_child(ess_hdr)

	_troop_opt = OptionButton.new()
	_troop_opt.custom_minimum_size = Vector2(0, 34)
	_troop_opt.clip_text = true
	_all_troop_ids.clear()
	for pid in GameData.INVOCATOR_PROFILE_ORDER:
		for tid in GameData.get_profile_troop_order(pid):
			var td := GameData.get_unit_def(tid)
			_all_troop_ids.append(tid)
			_troop_opt.add_item("%s [%s]" % [str(td.get("name", tid)), str(td.get("role_label", ""))])
	vb.add_child(_troop_opt)

	var ess_row := HBoxContainer.new()
	ess_row.add_theme_constant_override("separation", 6)
	vb.add_child(ess_row)

	_ess_spin = SpinBox.new()
	_ess_spin.min_value = 0
	_ess_spin.max_value = 100
	_ess_spin.step = 1
	_ess_spin.value = 12
	_ess_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ess_row.add_child(_ess_spin)

	var ess_btn := Button.new()
	ess_btn.text = "Aplicar Esencia"
	ess_btn.custom_minimum_size = Vector2(128, 36)
	ThemeFactory.style_accent_button(ess_btn, GameData.COLOR_SPECTRAL.darkened(0.32), GameData.COLOR_SPECTRAL)
	ess_btn.pressed.connect(_on_apply_essence)
	ess_row.add_child(ess_btn)

	# 2. Ajuste de modificador climático por clase
	var w_hdr := Label.new()
	w_hdr.text = "2. MODIFICADOR CLIMÁTICO POR CLASE (%)"
	w_hdr.add_theme_font_size_override("font_size", 13)
	w_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.18))
	vb.add_child(w_hdr)

	_profile_opt = OptionButton.new()
	_profile_opt.custom_minimum_size = Vector2(0, 34)
	_profile_opt.clip_text = true
	for pid in GameData.INVOCATOR_PROFILE_ORDER:
		_profile_opt.add_item(str(GameData.INVOCATOR_PROFILES[pid]["name"]))
	vb.add_child(_profile_opt)

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	vb.add_child(w_row)

	_weather_opt = OptionButton.new()
	_weather_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_opt.custom_minimum_size = Vector2(0, 34)
	for wid in _weather_ids:
		_weather_opt.add_item(str(GameData.WEATHER_NAMES[wid]))
	w_row.add_child(_weather_opt)

	_weather_spin = SpinBox.new()
	_weather_spin.min_value = -25
	_weather_spin.max_value = 25
	_weather_spin.step = 1
	_weather_spin.value = 5
	_weather_spin.suffix = "%"
	w_row.add_child(_weather_spin)

	var w_btn := Button.new()
	w_btn.text = "Aplicar Clima"
	w_btn.custom_minimum_size = Vector2(0, 36)
	ThemeFactory.style_accent_button(w_btn, GameData.COLOR_AMBER.darkened(0.32), GameData.COLOR_AMBER)
	w_btn.pressed.connect(_on_apply_weather)
	vb.add_child(w_btn)

	# 3. Consola rápida de comandos
	var c_hdr := Label.new()
	c_hdr.text = "3. CONSOLA RÁPIDA (essence / weather / stat / reload)"
	c_hdr.add_theme_font_size_override("font_size", 13)
	c_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	c_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(c_hdr)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 6)
	vb.add_child(c_row)

	_cmd_input = LineEdit.new()
	_cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd_input.placeholder_text = "Ej: essence liche_portador 12"
	c_row.add_child(_cmd_input)

	var run_btn := Button.new()
	run_btn.text = "Ejecutar"
	run_btn.custom_minimum_size = Vector2(88, 36)
	ThemeFactory.style_accent_button(run_btn, ThemeFactory.CARD_BG, GameData.COLOR_AMBER)
	run_btn.pressed.connect(_on_run_cmd)
	c_row.add_child(run_btn)

	var reload_btn := Button.new()
	reload_btn.text = "Recargar Tablas Base (Sin Perder Partida)"
	reload_btn.custom_minimum_size = Vector2(0, 38)
	ThemeFactory.style_accent_button(reload_btn, GameData.COLOR_BLOOD.darkened(0.24), GameData.COLOR_AMBER)
	reload_btn.pressed.connect(_on_reload_tables)
	vb.add_child(reload_btn)

	# 4. Control de Marchas en Tiempo Real (Host Test)
	var m_hdr := Label.new()
	m_hdr.text = "4. MARCHAS EN TIEMPO REAL (HOST TEST)"
	m_hdr.add_theme_font_size_override("font_size", 13)
	m_hdr.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.18))
	m_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(m_hdr)

	_march_status_lbl = Label.new()
	_march_status_lbl.add_theme_font_size_override("font_size", 12)
	_march_status_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_march_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_march_status_lbl)

	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 6)
	vb.add_child(m_row)

	_march_speed_spin = SpinBox.new()
	_march_speed_spin.min_value = 1.0
	_march_speed_spin.max_value = 3600.0
	_march_speed_spin.step = 1.0
	_march_speed_spin.value = 1.0
	_march_speed_spin.suffix = "x"
	_march_speed_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_row.add_child(_march_speed_spin)

	var m_spd_btn := Button.new()
	m_spd_btn.text = "Velocidad"
	m_spd_btn.custom_minimum_size = Vector2(104, 36)
	ThemeFactory.style_accent_button(m_spd_btn, GameData.COLOR_SPECTRAL.darkened(0.32), GameData.COLOR_SPECTRAL)
	m_spd_btn.pressed.connect(_on_apply_march_speed)
	m_row.add_child(m_spd_btn)

	var m_fin_btn := Button.new()
	m_fin_btn.text = "Completar Marchas Ahora (Test)"
	m_fin_btn.custom_minimum_size = Vector2(0, 36)
	ThemeFactory.style_accent_button(m_fin_btn, GameData.COLOR_AMBER.darkened(0.30), GameData.COLOR_AMBER)
	m_fin_btn.pressed.connect(_on_finish_marches)
	vb.add_child(m_fin_btn)

	# 5. Cola de Generación y Niebla (Host Test)
	var q_hdr := Label.new()
	q_hdr.text = "5. COLA DE GENERACIÓN Y NIEBLA (HOST TEST)"
	q_hdr.add_theme_font_size_override("font_size", 13)
	q_hdr.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.20))
	q_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(q_hdr)

	_queue_status_lbl = Label.new()
	_queue_status_lbl.add_theme_font_size_override("font_size", 12)
	_queue_status_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_queue_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_queue_status_lbl)

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 6)
	vb.add_child(q_row)

	_queue_speed_spin = SpinBox.new()
	_queue_speed_spin.min_value = 1.0
	_queue_speed_spin.max_value = 3600.0
	_queue_speed_spin.step = 1.0
	_queue_speed_spin.value = 1.0
	_queue_speed_spin.suffix = "x"
	_queue_speed_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_row.add_child(_queue_speed_spin)

	var q_spd_btn := Button.new()
	q_spd_btn.text = "Vel. Cola"
	q_spd_btn.custom_minimum_size = Vector2(104, 36)
	ThemeFactory.style_accent_button(q_spd_btn, GameData.COLOR_FOOD.darkened(0.32), GameData.COLOR_FOOD)
	q_spd_btn.pressed.connect(_on_apply_queue_speed)
	q_row.add_child(q_spd_btn)

	var q_fin_btn := Button.new()
	q_fin_btn.text = "Completar Cola Ahora (Test)"
	q_fin_btn.custom_minimum_size = Vector2(0, 36)
	ThemeFactory.style_accent_button(q_fin_btn, GameData.COLOR_SPECTRAL.darkened(0.28), GameData.COLOR_SPECTRAL)
	q_fin_btn.pressed.connect(_on_finish_queue)
	vb.add_child(q_fin_btn)

	var rev_btn := Button.new()
	rev_btn.text = "Revelar Niebla del Mapa (Test)"
	rev_btn.custom_minimum_size = Vector2(0, 34)
	ThemeFactory.style_accent_button(rev_btn, ThemeFactory.CARD_BG, GameData.COLOR_AMBER)
	rev_btn.pressed.connect(_on_reveal_all)
	vb.add_child(rev_btn)

	# 6. Reloj Multi-Luna y Eclipses Erráticos (HOST ONLY)
	var l_hdr := Label.new()
	l_hdr.text = "6. RELOJ MULTI-LUNA Y ECLIPSE (HOST ONLY)"
	l_hdr.add_theme_font_size_override("font_size", 13)
	l_hdr.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	l_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(l_hdr)

	_lunar_status_lbl = Label.new()
	_lunar_status_lbl.add_theme_font_size_override("font_size", 12)
	_lunar_status_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_lunar_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lunar_status_lbl)

	var l_row := HBoxContainer.new()
	l_row.add_theme_constant_override("separation", 6)
	vb.add_child(l_row)

	_lunar_opt = OptionButton.new()
	_lunar_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lunar_opt.custom_minimum_size = Vector2(0, 34)
	_lunar_opt.add_item("Automático (Reloj)")
	_lunar_opt.add_item("Día Solar")
	_lunar_opt.add_item("Noche Multi-Luna")
	_lunar_opt.add_item("Convergencia Lunar")
	_lunar_opt.add_item("Eclipse Errático")
	l_row.add_child(_lunar_opt)

	var l_btn := Button.new()
	l_btn.text = "Aplicar Luna"
	l_btn.custom_minimum_size = Vector2(108, 36)
	ThemeFactory.style_accent_button(l_btn, GameData.COLOR_AMBER.darkened(0.32), GameData.COLOR_AMBER)
	l_btn.pressed.connect(_on_apply_lunar)
	l_row.add_child(l_btn)

	var ecl_btn := Button.new()
	ecl_btn.text = "Alternar Eclipse Errático (HOST)"
	ecl_btn.custom_minimum_size = Vector2(0, 34)
	ThemeFactory.style_accent_button(ecl_btn, GameData.COLOR_BLOOD.darkened(0.28), GameData.COLOR_AMBER)
	ecl_btn.pressed.connect(_on_toggle_eclipse)
	vb.add_child(ecl_btn)

	_feedback_lbl = Label.new()
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL)
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_feedback_lbl)


func open_for_host(requester_id: String = "") -> bool:
	if not GameState.is_host_authorized(requester_id):
		return false
	var vp := get_viewport_rect().size
	var box_w := minf(vp.x - 16.0, clampf(vp.x * 0.62, 340.0, 580.0))
	var box_h := clampf(vp.y * 0.82, 380.0, 640.0)
	_panel.custom_minimum_size = Vector2(box_w, box_h)
	_scroll.custom_minimum_size = Vector2(box_w - 20.0, box_h - 20.0)
	_status_lbl.text = "Host autorizado: %s · Ciclo %d · Jugadores humanos: %d · Autoguardados: %d" % [
		GameState.host_player_id, GameState.cycle, maxi(1, GameState.human_sessions.size()), GameState.autosave_count
	]
	_refresh_march_status()
	_feedback_lbl.text = ""
	visible = true
	return true


func hide_overlay() -> void:
	visible = false


func _on_apply_essence() -> void:
	if _all_troop_ids.is_empty():
		return
	var idx := clampi(_troop_opt.selected, 0, _all_troop_ids.size() - 1)
	var cmd := "essence %s %d" % [_all_troop_ids[idx], int(_ess_spin.value)]
	_show_res(GameState.apply_hot_tweak(cmd))


func _on_apply_weather() -> void:
	var p_idx := clampi(_profile_opt.selected, 0, GameData.INVOCATOR_PROFILE_ORDER.size() - 1)
	var w_idx := clampi(_weather_opt.selected, 0, _weather_ids.size() - 1)
	var cmd := "weather %s %s %.2f" % [GameData.INVOCATOR_PROFILE_ORDER[p_idx], _weather_ids[w_idx], float(_weather_spin.value) / 100.0]
	_show_res(GameState.apply_hot_tweak(cmd))


func _on_run_cmd() -> void:
	_show_res(GameState.apply_hot_tweak(_cmd_input.text))


func _on_reload_tables() -> void:
	_show_res(GameState.apply_hot_tweak("reload"))


func _on_apply_march_speed() -> void:
	_show_res(GameState.apply_hot_tweak("march_speed %.1f" % float(_march_speed_spin.value)))
	_refresh_march_status()


func _on_finish_marches() -> void:
	_show_res(GameState.apply_hot_tweak("march_finish"))
	_refresh_march_status()


func _on_apply_queue_speed() -> void:
	_show_res(GameState.apply_hot_tweak("queue_speed %.1f" % float(_queue_speed_spin.value)))
	_refresh_march_status()


func _on_finish_queue() -> void:
	_show_res(GameState.apply_hot_tweak("queue_finish"))
	_refresh_march_status()


func _on_reveal_all() -> void:
	_show_res(GameState.apply_hot_tweak("reveal_all"))
	_refresh_march_status()


func _on_apply_lunar() -> void:
	var idx := clampi(_lunar_opt.selected, 0, _lunar_states.size() - 1)
	_show_res(GameState.apply_hot_tweak("lunar %s" % _lunar_states[idx]))
	_refresh_march_status()


func _on_toggle_eclipse() -> void:
	var cmd := "eclipse off" if GameState.lunar.is_eclipse_active() else "eclipse on"
	_show_res(GameState.apply_hot_tweak(cmd))
	_refresh_march_status()


func _refresh_march_status() -> void:
	if _march_status_lbl != null:
		var active := GameState.get_active_marches()
		_march_speed_spin.value = clampf(GameState.marches.march_time_scale, 1.0, 3600.0)
		if active.is_empty():
			_march_status_lbl.text = "Marchas activas: 0 · Multiplicador actual: %.1fx" % GameState.marches.march_time_scale
		else:
			var nearest := GameState.marches.get_nearest_march()
			var rem := GameState.marches.get_remaining_seconds(nearest)
			_march_status_lbl.text = "Marchas activas: %d · Próxima llegada: %s · Multiplicador: %.1fx" % [
				active.size(),
				MarchSystem.format_eta_clock(rem),
				GameState.marches.march_time_scale,
			]
	if _queue_status_lbl != null:
		var jobs := GameState.production_queue.get_active_jobs()
		_queue_speed_spin.value = clampf(GameState.production_queue.queue_time_scale, 1.0, 3600.0)
		var disc_cnt := GameState.map.get_discovered_regions("clan_circulo_ceniza").size()
		_queue_status_lbl.text = "Cola: %d/%d · Vel: %.1fx · Descubiertas: %d/%d" % [
			jobs.size(),
			GameState.clan.get_total_production_slots(),
			GameState.production_queue.queue_time_scale,
			disc_cnt,
			GameState.map.regions.size(),
		]
	if _lunar_status_lbl != null:
		var ls := GameState.get_lunar_status()
		var ov_txt := ("Override: %s" % str(ls["host_override"])) if bool(ls["host_overridden"]) else "Automático"
		_lunar_status_lbl.text = "Estado lunar: %s (%s) · Mod clase: %+d%% · Amp: x%.2f" % [
			str(ls["state_name"]),
			ov_txt,
			int(round(float(ls["invocator_lunar_mod"]) * 100.0)),
			float(ls["env_amplification"]),
		]


func _show_res(res: Dictionary) -> void:
	var ok := bool(res.get("ok", false))
	_feedback_lbl.text = str(res.get("reason", "OK" if ok else "Error"))
	_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.20) if ok else GameData.COLOR_BLOOD.lightened(0.28))
