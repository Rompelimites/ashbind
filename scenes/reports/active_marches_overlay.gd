class_name ActiveMarchesOverlay
extends Control
## Lista emergente compacta de marchas de tropas en tiempo real (PC y móvil 390x780).
## Muestra origen, destino, distancia, tropas y cuenta atrás en vivo (HH:MM:SS / Xh Ym).

var _panel: PanelContainer
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _summary_lbl: Label
var _tick_accum: float = 0.0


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

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 8)
	_panel.add_child(root_vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	root_vb.add_child(top_row)

	var title := Label.new()
	title.text = "TRASLADOS EN CURSO (TIEMPO REAL)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(36, 36)
	ThemeFactory.style_accent_button(close_btn, ThemeFactory.CARD_BG, GameData.COLOR_BLOOD)
	close_btn.pressed.connect(hide_overlay)
	top_row.add_child(close_btn)

	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 12)
	_summary_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vb.add_child(_summary_lbl)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(316, 280)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list_box)

	if GameState.has_signal("marches_updated"):
		GameState.marches_updated.connect(func() -> void:
			if visible:
				refresh_list()
		)


func _process(delta: float) -> void:
	if not visible:
		_tick_accum = 0.0
		return
	_tick_accum += delta
	if _tick_accum >= 1.0:
		_tick_accum = 0.0
		refresh_list()


func open_marches() -> void:
	var vp := get_viewport_rect().size
	var box_w := clampf(vp.x - 16.0, 320.0, 520.0)
	var box_h := clampf(vp.y * 0.72, 320.0, 520.0)
	_panel.custom_minimum_size = Vector2(box_w, box_h)
	_scroll.custom_minimum_size = Vector2(box_w - 28.0, box_h - 108.0)
	refresh_list()
	visible = true


func hide_overlay() -> void:
	visible = false


func refresh_list(custom_now_unix: int = -1) -> void:
	for child in _list_box.get_children():
		child.queue_free()

	var list := GameState.get_active_marches()
	var scale_val := GameState.marches.march_time_scale
	var scale_txt := (" · Velocidad Host: %.1fx" % scale_val) if absf(scale_val - 1.0) > 0.01 else ""
	_summary_lbl.text = "Marchas activas: %d · Clima: %s%s" % [
		list.size(),
		str(GameData.WEATHER_NAMES.get(GameState.current_weather, GameState.current_weather)),
		scale_txt,
	]

	if list.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No hay tropas en marcha ahora mismo. Selecciona una región propia en el mapa para despachar tropas hacia otra región."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		_list_box.add_child(empty_lbl)
		return

	for m in list:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_SPECTRAL.darkened(0.15), 2, 2, 2))
		_list_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var rem := GameState.marches.get_remaining_seconds(m, custom_now_unix)
		var route_lbl := Label.new()
		route_lbl.text = "%s -> %s" % [str(m.get("origin_name", m.get("origin_region_id", ""))), str(m.get("target_name", m.get("target_region_id", "")))]
		route_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		route_lbl.add_theme_font_size_override("font_size", 14)
		route_lbl.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
		cv.add_child(route_lbl)

		var eta_lbl := Label.new()
		eta_lbl.text = "ETA: %s (%s) · %.0f km · %d ud(s)" % [
			MarchSystem.format_eta_clock(rem),
			MarchSystem.format_eta_short(rem),
			float(m.get("distance_km", 0.0)),
			int(m.get("total_units", 0)),
		]
		eta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		eta_lbl.add_theme_font_size_override("font_size", 13)
		eta_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		cv.add_child(eta_lbl)

		var units_parts := PackedStringArray()
		var u_dict: Dictionary = m.get("units", {})
		for uk in u_dict.keys():
			var cnt := int(u_dict[uk])
			if cnt <= 0:
				continue
			var udef := GameData.get_unit_def(str(uk))
			var uname := str(udef.get("name", str(uk).capitalize()))
			units_parts.append("%dx %s" % [cnt, uname])
		var det_lbl := Label.new()
		det_lbl.text = "Destacamento: %s · Vel. media %.1f" % [", ".join(units_parts), float(m.get("avg_speed", 4.0))]
		det_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		det_lbl.add_theme_font_size_override("font_size", 11)
		det_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		cv.add_child(det_lbl)
