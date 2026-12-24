extends Control
## Shell principal responsivo de Ashbind (PC panorámico / Móvil apilado).
## Mantiene toda la lógica de juego delegada en GameState, actualiza el tema Estilo 2
## y adapta márgenes, controles táctiles y contenedores al pasar entre PC y Móvil.

const MOBILE_BREAKPOINT := 960.0

const MAP_SCENE: PackedScene = preload("res://scenes/map/map_panel.tscn")
const INVOCATOR_SCENE: PackedScene = preload("res://scenes/invocator/invocator_panel.tscn")
const CLAN_SCENE: PackedScene = preload("res://scenes/clan/clan_panel.tscn")
const REPORTS_SCENE: PackedScene = preload("res://scenes/reports/reports_panel.tscn")
const BATTLE_POPUP_SCRIPT: Script = preload("res://scenes/reports/battle_report_popup.gd")
const ATTACK_PREP_SCRIPT: Script = preload("res://scenes/reports/attack_prep_popup.gd")
const HOST_TWEAK_SCRIPT: Script = preload("res://scenes/reports/host_tweak_overlay.gd")
const LOGIN_OVERLAY_SCRIPT: Script = preload("res://scenes/reports/login_clan_overlay.gd")
const MARCHES_OVERLAY_SCRIPT: Script = preload("res://scenes/reports/active_marches_overlay.gd")

@onready var outer_margin: MarginContainer = %OuterMargin
@onready var shell_frame: Control = %ShellFrame
@onready var top_row: BoxContainer = %TopRow
@onready var controls_row: HBoxContainer = %ControlsRow
@onready var logo_tex: TextureRect = %Logo
@onready var class_emblem_tex: TextureRect = %ClassEmblem
@onready var season_label: Label = %SeasonLabel
@onready var resources_row: HFlowContainer = %ResourcesRow
@onready var ap_pill: PanelContainer = %ApPill
@onready var ap_lbl: Label = %ApLbl
@onready var mana_lbl: Label = %ManaLbl
@onready var essence_lbl: Label = %EssenceLbl
@onready var bond_lbl: Label = %BondLbl
@onready var food_lbl: Label = %FoodLbl
@onready var stone_lbl: Label = %StoneLbl
@onready var wood_lbl: Label = %WoodLbl
@onready var gold_lbl: Label = %GoldLbl
@onready var sync_pill: PanelContainer = %SyncPill
@onready var sync_lbl: Label = %SyncLbl
@onready var era_pill: PanelContainer = %EraPill
@onready var era_lbl: Label = %EraLbl
@onready var ui_scale_btn: Button = %UiScaleBtn
@onready var expanded_map_btn: Button = %ExpandedMapBtn
@onready var fullscreen_btn: Button = %FullscreenBtn
@onready var layout_mode_btn: Button = %LayoutModeBtn
@onready var reset_btn: Button = %ResetBtn
@onready var advance_cycle_btn: Button = %AdvanceCycleBtn
@onready var notice_panel: PanelContainer = %NoticePanel
@onready var notice_label: Label = %NoticeLabel

@onready var pc_nav_bar: HBoxContainer = %PcNavBar
@onready var pc_nav_map_btn: Button = %PcNavMapBtn
@onready var pc_nav_inv_btn: Button = %PcNavInvBtn
@onready var pc_nav_clan_btn: Button = %PcNavClanBtn
@onready var pc_nav_rep_btn: Button = %PcNavRepBtn
@onready var pc_workspace: HBoxContainer = %PCWorkspace
@onready var pc_left_slot: Control = %PCLeftSlot
@onready var pc_tabs: TabContainer = %PCTabs
@onready var mobile_slot: Control = %MobileSlot
@onready var mobile_map_scroll: ScrollContainer = %MobileMapScroll
@onready var mobile_nav_bar: PanelContainer = %MobileNavBar
@onready var nav_map_btn: Button = %NavMapBtn
@onready var nav_invocator_btn: Button = %NavInvocatorBtn
@onready var nav_clan_btn: Button = %NavClanBtn
@onready var nav_reports_btn: Button = %NavReportsBtn

var _map_panel: Control
var _invocator_panel: Control
var _clan_panel: Control
var _reports_panel: Control
var _battle_popup: Control = null
var _attack_prep_popup: Control = null
var _host_tweak_overlay: Control = null
var _login_overlay: Control = null
var _marches_overlay: Control = null
var _marches_pill: PanelContainer = null
var _marches_btn: Button = null
var _crystal_pill: PanelContainer = null
var _crystal_lbl: Label = null
var _lunar_pill: PanelContainer = null
var _lunar_lbl: Label = null
var _queue_pill: PanelContainer = null
var _queue_lbl: Label = null
var _hud_march_tick: float = 0.0

# "auto" | "pc" | "mobile"
var _forced_layout_mode: String = "auto"
var _is_mobile_layout: bool = false
var _expanded_map_mode: bool = false
var _pc_active_view: String = "map" # "map" | "invocator" | "clan" | "reports"
var _ui_scale_mode: String = "auto" # "auto" | "130" | "150" | "170" | "115" | "100"
var _applying_ui_scale: bool = false
var _last_phys_win_size: Vector2i = Vector2i.ZERO
var _mobile_active_tab: String = "map"
var _hud_avatar_cache: Dictionary = {}


func _ready() -> void:
	theme = ThemeFactory.create_engraved_theme(false)
	_style_hud_pills()

	# Instanciar paneles modulares una sola vez y reparentarlos según PC/Móvil
	_map_panel = MAP_SCENE.instantiate()
	_map_panel.name = "Mapa"
	_invocator_panel = INVOCATOR_SCENE.instantiate()
	_invocator_panel.name = "Invocador"
	_clan_panel = CLAN_SCENE.instantiate()
	_clan_panel.name = "Clan"
	_reports_panel = REPORTS_SCENE.instantiate()
	_reports_panel.name = "Reportes"

	_battle_popup = BATTLE_POPUP_SCRIPT.new() as Control
	_battle_popup.name = "BattleReportPopup"
	add_child(_battle_popup)
	_battle_popup.connect("history_requested", func() -> void:
		if _is_mobile_layout:
			_set_mobile_tab("reports")
		else:
			set_pc_view("reports")
	)
	if _reports_panel.has_signal("popup_report_requested"):
		_reports_panel.connect("popup_report_requested", Callable(_battle_popup, "show_report"))

	_attack_prep_popup = ATTACK_PREP_SCRIPT.new() as Control
	_attack_prep_popup.name = "AttackPrepPopup"
	add_child(_attack_prep_popup)
	if _map_panel.has_signal("attack_prep_requested"):
		_map_panel.connect("attack_prep_requested", Callable(_attack_prep_popup, "open_for_region"))
	if _map_panel.has_signal("subzone_attack_prep_requested"):
		_map_panel.connect("subzone_attack_prep_requested", Callable(_attack_prep_popup, "open_for_subzone"))

	_host_tweak_overlay = HOST_TWEAK_SCRIPT.new() as Control
	_host_tweak_overlay.name = "HostTweakOverlay"
	add_child(_host_tweak_overlay)

	_login_overlay = LOGIN_OVERLAY_SCRIPT.new() as Control
	_login_overlay.name = "LoginClanOverlay"
	add_child(_login_overlay)

	_marches_overlay = MARCHES_OVERLAY_SCRIPT.new() as Control
	_marches_overlay.name = "ActiveMarchesOverlay"
	add_child(_marches_overlay)

	_build_marches_hud_pill()

	ThemeFactory.style_accent_button(advance_cycle_btn, GameData.COLOR_AMBER.darkened(0.28), ThemeFactory.INK_HARD)
	advance_cycle_btn.pressed.connect(_on_advance_cycle_pressed)
	ui_scale_btn.pressed.connect(_on_cycle_ui_scale)
	expanded_map_btn.pressed.connect(_on_toggle_expanded_map)
	fullscreen_btn.pressed.connect(_on_toggle_fullscreen)
	layout_mode_btn.pressed.connect(_on_toggle_layout_mode)
	reset_btn.pressed.connect(_on_reset_pressed)

	nav_map_btn.pressed.connect(func() -> void: _set_mobile_tab("map"))
	nav_invocator_btn.pressed.connect(func() -> void: _set_mobile_tab("invocator"))
	nav_clan_btn.pressed.connect(func() -> void: _set_mobile_tab("clan"))
	nav_reports_btn.pressed.connect(func() -> void: _set_mobile_tab("reports"))
	pc_nav_map_btn.pressed.connect(func() -> void: set_pc_view("map"))
	pc_nav_inv_btn.pressed.connect(func() -> void: set_pc_view("invocator"))
	pc_nav_clan_btn.pressed.connect(func() -> void: set_pc_view("clan"))
	pc_nav_rep_btn.pressed.connect(func() -> void: set_pc_view("reports"))
	expanded_map_btn.visible = false

	GameState.state_changed.connect(_refresh_hud)
	GameState.marches_updated.connect(_refresh_hud)
	GameState.production_queue_updated.connect(_refresh_hud)
	GameState.notification_posted.connect(_on_notification_posted)
	GameState.combat_resolved.connect(_on_combat_resolved)

	resized.connect(_update_responsive_layout)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_update_responsive_layout)
	_apply_ui_scale()
	_apply_layout(size.x < MOBILE_BREAKPOINT)
	_update_fullscreen_button_label()
	_refresh_hud()
	if DisplayServer.get_name() != "headless":
		_login_overlay.call("open_login")


func _on_cycle_ui_scale() -> void:
	match _ui_scale_mode:
		"auto": _ui_scale_mode = "130"
		"130": _ui_scale_mode = "150"
		"150": _ui_scale_mode = "170"
		"170": _ui_scale_mode = "115"
		"115": _ui_scale_mode = "100"
		_: _ui_scale_mode = "auto"
	_apply_ui_scale()
	call_deferred("_update_responsive_layout")


func _apply_ui_scale() -> void:
	if not is_node_ready() or _applying_ui_scale:
		return
	_applying_ui_scale = true

	var win := get_window()
	var is_headless := (DisplayServer.get_name() == "headless")
	var applied_scale := 1.0

	if not is_headless and win != null:
		var phys_w := float(win.size.x)
		_last_phys_win_size = win.size
		match _ui_scale_mode:
			"100": applied_scale = 1.0
			"115": applied_scale = 1.15
			"130": applied_scale = 1.30
			"150": applied_scale = 1.50
			"170": applied_scale = 1.70
			_:
				# Escala automática proporcional a la resolución física (1080p -> ~142%, 1440p/4K -> ~175%)
				var os_scale := DisplayServer.screen_get_scale()
				var res_scale := clampf(phys_w / 1320.0, 1.18, 1.85) if phys_w >= 1100.0 else 1.0
				applied_scale = maxf(res_scale, os_scale if phys_w >= 1100.0 else 1.0)
		# Garantiza que en escritorio PC nunca se reduzca el ancho lógico por debajo del umbral PC
		if phys_w >= 1080.0 and _forced_layout_mode != "mobile":
			applied_scale = minf(applied_scale, phys_w / 1060.0)
		applied_scale = clampf(applied_scale, 1.0, 1.85)
		if absf(win.content_scale_factor - applied_scale) > 0.02:
			win.content_scale_factor = applied_scale

	match _ui_scale_mode:
		"auto":
			var pct := int(round(applied_scale * 100.0))
			ui_scale_btn.text = ("Texto: %d%%" % pct) if not is_headless else "Texto: Auto"
		_:
			ui_scale_btn.text = "Texto: %s%%" % _ui_scale_mode
	ui_scale_btn.tooltip_text = "Cambiar escala de lectura de interfaz y fuentes (Auto / 130% / 150% / 170% / 115% / 100%)"
	_applying_ui_scale = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and ke.keycode == KEY_F11:
			_on_toggle_fullscreen()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif ke.pressed and not ke.echo and ke.keycode == KEY_F8:
			if _login_overlay != null:
				if _login_overlay.visible:
					_login_overlay.call("hide_login")
				else:
					_login_overlay.call("open_login")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
		elif ke.pressed and not ke.echo and ke.keycode == KEY_F9:
			if _host_tweak_overlay != null:
				if _host_tweak_overlay.visible:
					_host_tweak_overlay.call("hide_overlay")
				else:
					_host_tweak_overlay.call("open_for_host")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
		elif ke.pressed and not ke.echo and (ke.physical_keycode == KEY_QUOTELEFT or ke.keycode == KEY_QUOTELEFT or ke.unicode == 0x00BA or ke.unicode == 0x00AA):
			GameState.toggle_fog_of_war()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _host_tweak_overlay != null and _host_tweak_overlay.visible:
				_host_tweak_overlay.call("hide_overlay")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			elif _attack_prep_popup != null and _attack_prep_popup.visible:
				_attack_prep_popup.call("hide_popup")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			elif _battle_popup != null and _battle_popup.visible:
				_battle_popup.call("hide_popup")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			elif not _is_mobile_layout and _pc_active_view != "map":
				set_pc_view("map")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


func _on_toggle_fullscreen() -> void:
	var cur := DisplayServer.window_get_mode()
	if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_update_fullscreen_button_label()
	call_deferred("_update_responsive_layout")


func _update_fullscreen_button_label() -> void:
	if not is_node_ready():
		return
	var cur := DisplayServer.window_get_mode()
	var is_fs := (cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	fullscreen_btn.text = "Ventana" if is_fs else "Pantalla"
	fullscreen_btn.tooltip_text = "Alternar pantalla completa (F11)"


func _on_toggle_expanded_map() -> void:
	set_expanded_map_mode(not _expanded_map_mode)


func set_expanded_map_mode(expanded: bool) -> void:
	_expanded_map_mode = expanded and (not _is_mobile_layout)
	_apply_pc_workspace_split()
	_update_expanded_map_button_style()
	if _map_panel != null and _map_panel.has_method("set_expanded_mode"):
		_map_panel.call("set_expanded_mode", _expanded_map_mode)


func set_pc_view(view_id: String) -> void:
	_pc_active_view = view_id
	if not is_node_ready() or _is_mobile_layout:
		return
	var show_map := (view_id == "map")
	pc_left_slot.visible = show_map
	pc_tabs.visible = not show_map
	if not show_map:
		var target_ctrl: Control = _invocator_panel
		if view_id == "clan":
			target_ctrl = _clan_panel
		elif view_id == "reports":
			target_ctrl = _reports_panel
		var idx := pc_tabs.get_tab_idx_from_control(target_ctrl)
		if idx >= 0:
			pc_tabs.current_tab = idx
	_style_pc_nav_buttons()


func _style_pc_nav_buttons() -> void:
	var mapping := {
		"map": pc_nav_map_btn,
		"invocator": pc_nav_inv_btn,
		"clan": pc_nav_clan_btn,
		"reports": pc_nav_rep_btn,
	}
	for key in mapping.keys():
		var btn: Button = mapping[key]
		if key == _pc_active_view:
			ThemeFactory.style_accent_button(btn, GameData.COLOR_AMBER.darkened(0.32), GameData.COLOR_AMBER)
		else:
			ThemeFactory.style_accent_button(btn, ThemeFactory.CARD_BG, ThemeFactory.INK_HARD)


func _apply_pc_workspace_split() -> void:
	if not is_node_ready():
		return
	if _is_mobile_layout:
		return
	# En modo Mapa-Primero, el mapa siempre usa el 100% del workspace cuando 'map' está activo
	pc_left_slot.size_flags_stretch_ratio = 1.0
	pc_tabs.size_flags_stretch_ratio = 1.0
	set_pc_view("map" if _expanded_map_mode else _pc_active_view)


func _update_expanded_map_button_style() -> void:
	if not is_node_ready():
		return
	expanded_map_btn.visible = false


func _style_hud_pills() -> void:
	var pill_borders := {
		"ApPill": GameData.COLOR_AMBER.darkened(0.15),
		"ManaPill": GameData.COLOR_SPECTRAL.darkened(0.25),
		"EssencePill": GameData.COLOR_VOID.darkened(0.20),
		"BondPill": GameData.COLOR_SPECTRAL.darkened(0.35),
		"FoodPill": GameData.COLOR_FOOD.darkened(0.25),
		"StonePill": GameData.COLOR_STONE.darkened(0.25),
		"WoodPill": GameData.COLOR_WOOD.darkened(0.20),
		"GoldPill": GameData.COLOR_AMBER.darkened(0.25),
	}
	for pill_name in pill_borders.keys():
		var pill := resources_row.get_node_or_null(pill_name)
		if pill is PanelContainer:
			(pill as PanelContainer).add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(pill_borders[pill_name]))


func _on_advance_cycle_pressed() -> void:
	GameState.advance_cycle()


func _on_reset_pressed() -> void:
	GameState.reset_game(true)


func _on_toggle_layout_mode() -> void:
	match _forced_layout_mode:
		"auto":
			_forced_layout_mode = "mobile"
		"mobile":
			_forced_layout_mode = "pc"
		_:
			_forced_layout_mode = "auto"
	_update_layout_button_label()
	_update_responsive_layout()


func _update_layout_button_label() -> void:
	match _forced_layout_mode:
		"mobile":
			layout_mode_btn.text = "Vista: Móvil"
		"pc":
			layout_mode_btn.text = "Vista: PC"
		_:
			layout_mode_btn.text = "Vista: Auto"


func _update_responsive_layout() -> void:
	var win := get_window()
	if win != null and DisplayServer.get_name() != "headless" and win.size != _last_phys_win_size:
		_apply_ui_scale()

	var want_mobile := false
	if _forced_layout_mode == "mobile":
		want_mobile = true
	elif _forced_layout_mode == "pc":
		want_mobile = false
	else:
		want_mobile = size.x < MOBILE_BREAKPOINT

	# Previsualización centrada en formato móvil (430px) cuando se fuerza Móvil en escritorio ancho
	if _forced_layout_mode == "mobile" and size.x > 470.0:
		shell_frame.custom_minimum_size = Vector2(430, 0)
		shell_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		shell_frame.custom_minimum_size = Vector2.ZERO
		shell_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if want_mobile != _is_mobile_layout or _map_panel.get_parent() == null:
		_apply_layout(want_mobile)
	elif not _is_mobile_layout:
		_apply_pc_workspace_split()
		if _map_panel != null and _map_panel.has_method("refresh_view"):
			_map_panel.call("refresh_view")
	_update_fullscreen_button_label()


func _apply_layout(mobile: bool) -> void:
	_is_mobile_layout = mobile
	if mobile:
		_expanded_map_mode = false
	theme = ThemeFactory.create_engraved_theme(mobile)

	var m := 6 if mobile else 10
	outer_margin.add_theme_constant_override("margin_left", m)
	outer_margin.add_theme_constant_override("margin_right", m)
	outer_margin.add_theme_constant_override("margin_top", m)
	outer_margin.add_theme_constant_override("margin_bottom", m)

	# Cabecera sin recortes: horizontal en PC con controles alineados a la derecha, apilada en móvil
	top_row.vertical = mobile
	controls_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL if mobile else Control.SIZE_SHRINK_END
	ui_scale_btn.visible = not mobile
	expanded_map_btn.visible = not mobile
	fullscreen_btn.visible = not mobile
	if mobile:
		layout_mode_btn.custom_minimum_size = Vector2(88, 38)
		reset_btn.custom_minimum_size = Vector2(72, 38)
		advance_cycle_btn.custom_minimum_size = Vector2(128, 38)
		advance_cycle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		layout_mode_btn.custom_minimum_size = Vector2(96, 38)
		reset_btn.custom_minimum_size = Vector2(78, 38)
		advance_cycle_btn.custom_minimum_size = Vector2(138, 38)
		advance_cycle_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	resources_row.add_theme_constant_override("h_separation", 6 if mobile else 8)
	resources_row.add_theme_constant_override("v_separation", 5)

	pc_nav_bar.visible = not mobile
	pc_workspace.visible = not mobile
	mobile_slot.visible = mobile
	mobile_nav_bar.visible = mobile

	for p in [_map_panel, _invocator_panel, _clan_panel, _reports_panel]:
		if p != null and p.has_method("set_compact_mode"):
			p.call("set_compact_mode", mobile)
	if _map_panel != null and _map_panel.has_method("set_expanded_mode"):
		_map_panel.call("set_expanded_mode", _expanded_map_mode)

	if mobile:
		# En móvil el mapa vive dentro de MobileMapScroll para garantizar lienzo amplio + inspector sin recortes
		_mount(_map_panel, mobile_map_scroll)
		_mount(_invocator_panel, mobile_slot)
		_mount(_clan_panel, mobile_slot)
		_mount(_reports_panel, mobile_slot)
		_set_mobile_tab(_mobile_active_tab)
	else:
		_mount(_map_panel, pc_left_slot)
		_mount(_invocator_panel, pc_tabs)
		_mount(_clan_panel, pc_tabs)
		_mount(_reports_panel, pc_tabs)
		mobile_map_scroll.visible = false
		_map_panel.visible = true
		_invocator_panel.visible = true
		_clan_panel.visible = true
		_reports_panel.visible = true
		_apply_pc_workspace_split()

	_update_expanded_map_button_style()
	_refresh_hud()


func _mount(panel: Control, target_parent: Node) -> void:
	if panel.get_parent() == target_parent:
		return
	if panel.get_parent() != null:
		panel.reparent(target_parent, false)
	else:
		target_parent.add_child(panel)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _set_mobile_tab(tab_id: String) -> void:
	_mobile_active_tab = tab_id
	if not _is_mobile_layout:
		return
	mobile_map_scroll.visible = (tab_id == "map")
	_map_panel.visible = (tab_id == "map")
	_invocator_panel.visible = (tab_id == "invocator")
	_clan_panel.visible = (tab_id == "clan")
	_reports_panel.visible = (tab_id == "reports")
	_style_mobile_nav_buttons()


func _style_mobile_nav_buttons() -> void:
	var mapping := {
		"map": nav_map_btn,
		"invocator": nav_invocator_btn,
		"clan": nav_clan_btn,
		"reports": nav_reports_btn,
	}
	for key in mapping.keys():
		var btn: Button = mapping[key]
		if key == _mobile_active_tab:
			ThemeFactory.style_accent_button(btn, GameData.COLOR_AMBER.darkened(0.32), GameData.COLOR_AMBER)
		else:
			ThemeFactory.style_accent_button(btn, ThemeFactory.CARD_BG, ThemeFactory.INK_HARD)


func _on_combat_resolved(report: Dictionary) -> void:
	if _battle_popup != null:
		_battle_popup.call("show_report", report)


func _on_notification_posted(message: String, severity: String) -> void:
	notice_label.text = message
	var border := GameData.COLOR_AMBER
	match severity:
		"success":
			border = GameData.COLOR_FOOD
		"danger":
			border = GameData.COLOR_BLOOD
		"warning":
			border = GameData.COLOR_AMBER
		_:
			border = GameData.COLOR_SPECTRAL
	notice_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(border))
	notice_label.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)


func _refresh_hud() -> void:
	if not is_node_ready():
		return
	var inv := GameState.invocator
	var clan := GameState.clan
	var cap := GameState.get_summon_limit()
	var used := inv.get_used_food_slots()

	var base_tag := ""
	if clan.is_exiled():
		base_tag = " · [EXILIO]"
	elif clan.is_settling():
		base_tag = " · [ASENT.%d]" % clan.settlement_cycles_remaining
	elif clan.base_integrity < clan.base_max_integrity:
		base_tag = " · [BASE %d%%]" % clan.base_integrity

	if _is_mobile_layout:
		season_label.text = "ASHBIND · T%d C%d/%d%s" % [
			GameState.season, GameState.cycle, GameData.SEASON_LENGTH_CYCLES, base_tag
		]
	else:
		season_label.text = "ASHBIND · T%d · CICLO %d/%d%s" % [
			GameState.season, GameState.cycle, GameData.SEASON_LENGTH_CYCLES, base_tag
		]

	# Mostrar el medallón 1:1 y el emblema de clase del Invocador activo en la cabecera superior
	var prof := inv.get_profile()
	var av_path := str(prof.get("avatar_portrait", ""))
	if av_path != "" and ResourceLoader.exists(av_path):
		if not _hud_avatar_cache.has(av_path):
			_hud_avatar_cache[av_path] = load(av_path)
		var av_tex: Texture2D = _hud_avatar_cache[av_path] as Texture2D
		if av_tex != null:
			logo_tex.texture = av_tex

	var emb_path := str(prof.get("emblem_path", ""))
	if emb_path != "" and ResourceLoader.exists(emb_path):
		if not _hud_avatar_cache.has(emb_path):
			_hud_avatar_cache[emb_path] = load(emb_path)
		var emb_tex: Texture2D = _hud_avatar_cache[emb_path] as Texture2D
		if emb_tex != null:
			class_emblem_tex.texture = emb_tex
			class_emblem_tex.visible = true
			class_emblem_tex.tooltip_text = "%s · %s" % [str(prof.get("name", "")), str(prof.get("trait_name", ""))]
		else:
			class_emblem_tex.visible = false
	else:
		class_emblem_tex.visible = false
	var badge_sz := 32 if _is_mobile_layout else 36
	class_emblem_tex.custom_minimum_size = Vector2(badge_sz, badge_sz)

	ap_lbl.text = "Turnos %d/%d" % [inv.action_points, inv.max_action_points]
	var ap_empty := inv.action_points <= 0
	ap_pill.add_theme_stylebox_override(
		"panel",
		ThemeFactory.make_pill_style(GameData.COLOR_BLOOD.darkened(0.12) if ap_empty else GameData.COLOR_AMBER.darkened(0.15))
	)
	ap_lbl.add_theme_color_override(
		"font_color",
		GameData.COLOR_BLOOD.lightened(0.28) if ap_empty else GameData.COLOR_AMBER.lightened(0.12)
	)
	mana_lbl.text = "Maná %d/%d" % [inv.mana, inv.max_mana]
	essence_lbl.text = "Esencia %d" % inv.essence
	bond_lbl.text = "Vínculo %d/%d" % [inv.bond, inv.max_bond]
	food_lbl.text = "Alim %d (%d/%d)%s" % [clan.food, used, cap, "!" if used > cap else ""]
	food_lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28) if used > cap else GameData.COLOR_PARCHMENT)
	stone_lbl.text = "Piedra %d" % clan.stone
	wood_lbl.text = "Madera %d" % clan.wood
	gold_lbl.text = "Oro %d" % clan.gold

	# Indicador mínimo de sincronización (offline/local, pendientes, revisión)
	var s_info := GameState.get_sync_status_info()
	var s_pending := int(s_info["pending_count"])
	var s_rev := int(s_info["revision"])
	var s_mode := str(s_info["mode_label"])
	var s_st := str(s_info["status"])
	var pend_txt := ("%d pend." % s_pending) if s_pending > 0 else "OK"
	sync_lbl.text = "%s · Rev.%d · %s" % [s_mode, s_rev, pend_txt]

	var s_border := GameData.COLOR_SPECTRAL.darkened(0.20)
	var s_col := GameData.COLOR_SPECTRAL.lightened(0.15)
	if s_st == SeasonSyncAdapter.STATUS_OFFLINE:
		s_border = GameData.COLOR_STONE.darkened(0.20)
		s_col = GameData.COLOR_MUTED
	elif s_pending > 0:
		s_border = GameData.COLOR_AMBER.darkened(0.15)
		s_col = GameData.COLOR_AMBER
	sync_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(s_border))
	sync_lbl.add_theme_color_override("font_color", s_col)

	# Píldora de Evento de Era (visible solo cuando hay un evento activo)
	var has_era := GameState.era_events.has_active_event()
	era_pill.visible = has_era
	if has_era:
		var ev_sev := str(GameState.era_events.active_event.get("severity", "warning"))
		var e_col := GameData.COLOR_AMBER
		if ev_sev == "danger":
			e_col = GameData.COLOR_BLOOD.lightened(0.24)
		elif ev_sev == "success":
			e_col = GameData.COLOR_FOOD.lightened(0.18)
		era_lbl.text = "Era: %s" % GameState.era_events.get_active_label()
		era_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(e_col.darkened(0.18)))
		era_lbl.add_theme_color_override("font_color", e_col)
	_refresh_marches_hud_pill()
	_update_layout_button_label()
	if _host_tweak_overlay != null and _host_tweak_overlay.visible and not GameState.is_host_authorized():
		_host_tweak_overlay.call("hide_overlay")


func _process(delta: float) -> void:
	var has_m := not GameState.get_active_marches().is_empty()
	var has_q := not GameState.production_queue.get_active_jobs().is_empty()
	if not has_m and not has_q:
		_hud_march_tick = 0.0
		return
	_hud_march_tick += delta
	if _hud_march_tick >= 1.0:
		_hud_march_tick = 0.0
		_refresh_marches_hud_pill()


func _build_marches_hud_pill() -> void:
	_crystal_pill = PanelContainer.new()
	_crystal_pill.name = "CrystalPill"
	_crystal_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(GameData.COLOR_SPECTRAL.darkened(0.18)))
	_crystal_lbl = Label.new()
	_crystal_lbl.name = "CrystalLbl"
	_crystal_lbl.text = "Cristal 18"
	_crystal_lbl.add_theme_font_size_override("font_size", 12)
	_crystal_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.24))
	_crystal_pill.add_child(_crystal_lbl)
	resources_row.add_child(_crystal_pill)

	_lunar_pill = PanelContainer.new()
	_lunar_pill.name = "LunarPill"
	_lunar_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(GameData.COLOR_AMBER.darkened(0.22)))
	_lunar_lbl = Label.new()
	_lunar_lbl.name = "LunarLbl"
	_lunar_lbl.text = "☀ Día"
	_lunar_lbl.add_theme_font_size_override("font_size", 12)
	_lunar_lbl.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
	_lunar_pill.add_child(_lunar_lbl)
	resources_row.add_child(_lunar_pill)

	_marches_pill = PanelContainer.new()
	_marches_pill.name = "MarchesPill"
	_marches_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(GameData.COLOR_AMBER.darkened(0.18)))

	_marches_btn = Button.new()
	_marches_btn.name = "MarchesBtn"
	_marches_btn.flat = true
	_marches_btn.text = "Marchas: 0"
	_marches_btn.add_theme_font_size_override("font_size", 12)
	_marches_btn.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	_marches_btn.pressed.connect(func() -> void:
		if _marches_overlay != null:
			_marches_overlay.call("open_marches")
	)
	_marches_pill.add_child(_marches_btn)
	resources_row.add_child(_marches_pill)

	_queue_pill = PanelContainer.new()
	_queue_pill.name = "QueuePill"
	_queue_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(GameData.COLOR_FOOD.darkened(0.18)))
	_queue_lbl = Label.new()
	_queue_lbl.name = "QueueLbl"
	_queue_lbl.text = "Cola: 0"
	_queue_lbl.add_theme_font_size_override("font_size", 12)
	_queue_lbl.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.24))
	_queue_pill.add_child(_queue_lbl)
	resources_row.add_child(_queue_pill)


func _refresh_marches_hud_pill() -> void:
	if _crystal_lbl != null:
		_crystal_lbl.text = "Cristal %d" % GameState.clan.crystal
	if _lunar_pill != null and _lunar_lbl != null:
		var ls := GameState.get_lunar_status()
		var l_st := str(ls.get("state", "day"))
		var l_mod := int(round(float(ls.get("invocator_lunar_mod", 0.0)) * 100.0))
		var base_txt := str(ls.get("hud_compact" if _is_mobile_layout else "hud_text", "☀ Día"))
		_lunar_lbl.text = "%s (%+d%%)" % [base_txt, l_mod] if l_mod != 0 else base_txt
		var l_border := GameData.COLOR_AMBER.darkened(0.18)
		var l_col := GameData.COLOR_PARCHMENT
		if l_st == LunarCycleSystem.STATE_ECLIPSE:
			l_border = GameData.COLOR_BLOOD.lightened(0.10)
			l_col = GameData.COLOR_AMBER.lightened(0.16)
		elif l_st == LunarCycleSystem.STATE_CONVERGENCE:
			l_border = GameData.COLOR_SPECTRAL.lightened(0.05)
			l_col = GameData.COLOR_SPECTRAL.lightened(0.24)
		elif l_st == LunarCycleSystem.STATE_NIGHT:
			l_border = Color("#4A5D7A")
			l_col = Color("#B8D2F2")
		_lunar_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(l_border))
		_lunar_lbl.add_theme_color_override("font_color", l_col)
	if _marches_pill != null and _marches_btn != null:
		var active := GameState.get_active_marches()
		if active.is_empty():
			_marches_pill.visible = false
			_marches_btn.text = "Marchas: 0"
		else:
			_marches_pill.visible = true
			var nearest := GameState.marches.get_nearest_march()
			var rem := GameState.marches.get_remaining_seconds(nearest)
			_marches_btn.text = "Marchas: %d · %s" % [active.size(), MarchSystem.format_eta_clock(rem)]
			_marches_pill.add_theme_stylebox_override("panel", ThemeFactory.make_pill_style(GameData.COLOR_AMBER.darkened(0.10)))
			_marches_btn.add_theme_color_override("font_color", GameData.COLOR_AMBER.lightened(0.10))
	if _queue_pill != null and _queue_lbl != null:
		var jobs := GameState.production_queue.get_active_jobs()
		if jobs.is_empty():
			_queue_pill.visible = false
			_queue_lbl.text = "Cola: 0"
		else:
			_queue_pill.visible = true
			var nj := GameState.production_queue.get_nearest_job()
			var qrem := GameState.production_queue.get_remaining_seconds(nj)
			_queue_lbl.text = "Cola: %d/%d · %s" % [jobs.size(), GameState.clan.get_total_production_slots(), MarchSystem.format_eta_clock(qrem)]
