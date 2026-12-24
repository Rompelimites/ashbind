extends VBoxContainer
## Panel de Mapa Regional e Inspector de Región.
## Muestra estado de la Base del Clan (activa/asediada/exilio/asentamiento), puertos,
## dependencia de regiones productoras, disputas y acciones tácticas contextuales.

signal attack_prep_requested(region_id: String)
signal subzone_attack_prep_requested(region_id: String, subzone_key: String)

@onready var map_body_box: BoxContainer = %MapBodyBox
@onready var map_frame: PanelContainer = %MapFrame
@onready var map_canvas: MapCanvas = %MapCanvas
@onready var inspector_scroll: ScrollContainer = %InspectorScroll
@onready var base_banner: Label = %BaseBanner
@onready var zoom_out_btn: Button = %ZoomOutBtn
@onready var zoom_label: Label = %ZoomLabel
@onready var zoom_in_btn: Button = %ZoomInBtn
@onready var fit_view_btn: Button = %FitViewBtn
@onready var focus_btn: Button = %FocusBtn
@onready var labels_mode_btn: Button = %LabelsModeBtn
var _overview_return_btn: Button = null
@onready var region_title: Label = %RegionTitle
@onready var region_meta: Label = %RegionMeta
@onready var truce_banner: PanelContainer = %TruceBanner
@onready var truce_label: Label = %TruceLabel
@onready var yields_label: Label = %YieldsLabel
@onready var subzones_card: PanelContainer = %SubzonesCard
@onready var subzones_title: Label = %SubzonesTitle
@onready var subzones_box: VBoxContainer = %SubzonesBox
@onready var trade_info_label: Label = %TradeInfoLabel
@onready var garrison_label: Label = %GarrisonLabel
@onready var siege_banners_label: Label = %SiegeBannersLabel
@onready var status_label: Label = %StatusLabel
@onready var scout_button: Button = %ScoutButton
@onready var attack_order_box: VBoxContainer = %AttackOrderBox
@onready var attack_order_option: OptionButton = %AttackOrderOption
@onready var action_button: Button = %ActionButton
@onready var secondary_action_btn: Button = %SecondaryActionBtn
@onready var reinforce_card: PanelContainer = %ReinforceCard
@onready var reinforce_title: Label = %ReinforceTitle
@onready var reinforce_target_option: OptionButton = %ReinforceTargetOption
@onready var reinforce_send_btn: Button = %ReinforceSendBtn
@onready var direct_manage_card: PanelContainer = %DirectManageCard
@onready var direct_manage_title: Label = %DirectManageTitle
@onready var direct_manage_box: VBoxContainer = %DirectManageBox

var _secondary_mode: String = "" # "" | "liberate" | "reinforce_base" | "refound_base" | "open_route"
var _selected_subzone_key: String = ""
var _compact_mode: bool = false
var _expanded_mode: bool = false
var _reinforce_target_ids: Array[String] = []
var _round_order_presets: Array[Array] = [
	["front", "ranged", "flank"],
	["front", "flank", "ranged"],
	["ranged", "front", "flank"],
	["ranged", "flank", "front"],
	["flank", "front", "ranged"],
	["flank", "ranged", "front"],
]
var _updating_attack_order := false


func set_expanded_mode(expanded: bool) -> void:
	_expanded_mode = expanded
	if not is_node_ready():
		return
	# En modo Mapa-Primero con panel lateral, expanded oculta temporalmente el panel lateral si se pide
	inspector_scroll.visible = _compact_mode or not expanded
	map_canvas.refresh()


func set_compact_mode(compact: bool) -> void:
	_compact_mode = compact
	if not is_node_ready():
		return
	_apply_compact_layout()


func _apply_compact_layout() -> void:
	var compact := _compact_mode
	map_body_box.vertical = compact
	if compact:
		# En móvil el panel entero hace scroll: mapa arriba e inspector completo debajo
		map_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		inspector_scroll.custom_minimum_size = Vector2(0, 0)
		inspector_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		inspector_scroll.visible = true
		map_canvas.custom_minimum_size = Vector2(260, 340)
		zoom_out_btn.custom_minimum_size = Vector2(40, 38)
		zoom_in_btn.custom_minimum_size = Vector2(40, 38)
		fit_view_btn.custom_minimum_size = Vector2(72, 38)
		focus_btn.custom_minimum_size = Vector2(62, 38)
		scout_button.custom_minimum_size = Vector2(0, 44)
		action_button.custom_minimum_size = Vector2(0, 46)
		secondary_action_btn.custom_minimum_size = Vector2(0, 44)
	else:
		# En PC: mapa a altura completa a la izquierda (~73%) + panel lateral de gestión a la derecha (~27%)
		map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		map_frame.size_flags_stretch_ratio = 2.65
		inspector_scroll.custom_minimum_size = Vector2(300, 0)
		inspector_scroll.size_flags_stretch_ratio = 1.0
		inspector_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		inspector_scroll.visible = not _expanded_mode
		map_canvas.custom_minimum_size = Vector2(360, 360)
		zoom_out_btn.custom_minimum_size = Vector2(36, 32)
		zoom_in_btn.custom_minimum_size = Vector2(36, 32)
		fit_view_btn.custom_minimum_size = Vector2(78, 32)
		focus_btn.custom_minimum_size = Vector2(68, 32)
		scout_button.custom_minimum_size = Vector2(0, 38)
		action_button.custom_minimum_size = Vector2(0, 42)
		secondary_action_btn.custom_minimum_size = Vector2(0, 38)
	_update_zoom_label()
	map_canvas.refresh()


func _ready() -> void:
	map_canvas.region_clicked.connect(_on_region_clicked)
	map_canvas.subzone_clicked.connect(_on_subzone_clicked)
	map_canvas.camera_changed.connect(_on_camera_changed)
	map_canvas.biome_focus_changed.connect(_on_biome_focus_changed)
	zoom_out_btn.pressed.connect(func() -> void: map_canvas.zoom_by(1.0 / 1.25))
	zoom_in_btn.pressed.connect(func() -> void: map_canvas.zoom_by(1.25))
	fit_view_btn.pressed.connect(_on_return_to_overview_pressed)
	focus_btn.pressed.connect(_on_focus_pressed)
	labels_mode_btn.pressed.connect(_on_toggle_labels_mode)

	# Botón explícito de "Volver a Vista General" (compatible con 390x780)
	_overview_return_btn = Button.new()
	_overview_return_btn.name = "OverviewReturnBtn"
	_overview_return_btn.text = "← Vista General"
	_overview_return_btn.custom_minimum_size = Vector2(118, 34)
	_overview_return_btn.visible = false
	ThemeFactory.style_accent_button(_overview_return_btn, GameData.COLOR_AMBER.darkened(0.28), GameData.COLOR_AMBER)
	_overview_return_btn.pressed.connect(_on_return_to_overview_pressed)
	if fit_view_btn.get_parent() != null:
		fit_view_btn.get_parent().add_child(_overview_return_btn)
	scout_button.pressed.connect(_on_scout_pressed)
	attack_order_option.clear()
	for ord in _round_order_presets:
		attack_order_option.add_item("R1 %s -> R2 %s -> R3 %s" % [
			str(GameData.LINE_SHORT_NAMES[str(ord[0])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[1])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[2])]),
		])
	attack_order_option.item_selected.connect(_on_attack_order_selected)
	action_button.pressed.connect(_on_action_pressed)
	secondary_action_btn.pressed.connect(_on_secondary_action_pressed)
	reinforce_send_btn.pressed.connect(_on_reinforce_send_pressed)
	truce_banner.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SEA.lightened(0.20)))
	subzones_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
	reinforce_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SPECTRAL))
	direct_manage_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
	ThemeFactory.style_accent_button(reinforce_send_btn, GameData.COLOR_SPECTRAL.darkened(0.30), GameData.COLOR_SPECTRAL)
	GameState.state_changed.connect(refresh_view)
	_apply_compact_layout()
	_update_zoom_label()
	refresh_view()


func _on_camera_changed(_zoom: float) -> void:
	_update_zoom_label()


func _on_return_to_overview_pressed() -> void:
	_selected_subzone_key = ""
	map_canvas.return_to_overview()
	_update_zoom_label()
	refresh_view()


func _on_biome_focus_changed(_biome_id: String, _biome_name: String) -> void:
	_update_zoom_label()


func _update_zoom_label() -> void:
	if not is_node_ready():
		return
	var pct := int(round(map_canvas.get_zoom() * 100.0))
	var lod := "Detalle" if map_canvas.is_biome_detail_view() else "General"
	var b_info := map_canvas.get_focused_biome_info()
	var b_name := str(b_info.get("name", ""))
	if b_name != "":
		zoom_label.text = ("%s · %d%%" % [b_name, pct]) if _compact_mode else ("Bioma: %s · Zoom %d%% (Subzonas y control)" % [b_name, pct])
	else:
		zoom_label.text = ("%d%% · %s" % [pct, lod]) if _compact_mode else ("Zoom %d%% · LOD %s (Arrastra / Rueda)" % [pct, lod])
	if _overview_return_btn != null:
		_overview_return_btn.visible = map_canvas.is_biome_focused() or map_canvas.get_zoom() > 1.05
		_overview_return_btn.text = "← General" if _compact_mode else "← Volver a Vista General"


func _on_focus_pressed() -> void:
	var target_id := GameState.selected_region_id
	if target_id == "" and not GameState.clan.is_exiled():
		target_id = GameState.clan.base_region_id
	if target_id != "":
		map_canvas.focus_biome_for_region(target_id)


func _on_toggle_labels_mode() -> void:
	map_canvas.set_show_all_labels(not map_canvas.show_all_labels_mode)
	labels_mode_btn.text = "Mapa: Nombres" if map_canvas.show_all_labels_mode else "Mapa: Limpio"
	labels_mode_btn.tooltip_text = "Alternar entre vista limpia estilo Risk (info al pasar ratón) y etiquetas fijas"


func _on_region_clicked(region_id: String) -> void:
	GameState.select_region(region_id)


func _on_subzone_clicked(region_id: String, subzone_key: String) -> void:
	_selected_subzone_key = subzone_key
	map_canvas.set_selected_subzone(region_id, subzone_key)
	if GameState.selected_region_id != region_id:
		GameState.select_region(region_id)
	else:
		refresh_view()


func get_selected_subzone_key() -> String:
	return _selected_subzone_key


func _on_scout_pressed() -> void:
	var r := GameState.map.get_region(GameState.selected_region_id)
	if r.is_empty():
		return
	GameState.scout_region(str(r["id"]))


func _on_attack_order_selected(index: int) -> void:
	if _updating_attack_order:
		return
	if index >= 0 and index < _round_order_presets.size():
		GameState.set_attack_round_order(_round_order_presets[index])


func _on_action_pressed() -> void:
	var r := GameState.map.get_region(GameState.selected_region_id)
	if r.is_empty():
		return
	var rid := str(r["id"])
	if GameState.map.is_sanctuary_region(r):
		GameState.enqueue_landing_ship_construction()
		return
	if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
		if GameState.clan.landing_ships > 0 and GameState.map.is_coastal_region(r):
			GameState.dispatch_naval_landing(rid, {"front": 1}, "clan_circulo_ceniza")
		else:
			GameState.dispatch_exploration_march(GameState.get_operational_origin_region_id(), rid, {"front": 1}, "clan_circulo_ceniza")
		return
	if str(r["owner"]) == GameData.OWNER_PLAYER:
		GameState.fortify_region(rid)
	else:
		if attack_prep_requested.get_connections().size() > 0:
			attack_prep_requested.emit(rid)
		else:
			GameState.attack_region(rid)


func _on_secondary_action_pressed() -> void:
	match _secondary_mode:
		"liberate":
			GameState.liberate_region_to_partner(GameState.selected_region_id)
		"reinforce_base":
			GameState.reinforce_clan_base()
		"refound_base":
			GameState.refound_clan_base(GameState.selected_region_id)
		"open_route":
			GameState.open_partner_trade_route(GameState.selected_region_id)


func _pick_dispatch_unit_payload(region: Dictionary) -> Dictionary:
	var g: Dictionary = region.get("garrison", {})
	var total := int(g.get("front", 0)) + int(g.get("ranged", 0)) + int(g.get("flank", 0))
	if total <= 1:
		return {}
	if int(g.get("front", 0)) > 1:
		return {"front": 1, "label": "1 Frente"}
	if int(g.get("ranged", 0)) > 0:
		return {"ranged": 1, "label": "1 Dist."}
	if int(g.get("flank", 0)) > 0:
		return {"flank": 1, "label": "1 Flanco"}
	if int(g.get("front", 0)) > 0:
		return {"front": 1, "label": "1 Frente"}
	return {}


func _on_reinforce_send_pressed() -> void:
	var origin_id := GameState.selected_region_id
	var idx := reinforce_target_option.selected
	if idx < 0 or idx >= _reinforce_target_ids.size():
		return
	var target_id := _reinforce_target_ids[idx]
	var origin_r := GameState.map.get_region(origin_id)
	var payload := _pick_dispatch_unit_payload(origin_r)
	if payload.is_empty():
		return
	var g_send := {
		"front": int(payload.get("front", 0)),
		"ranged": int(payload.get("ranged", 0)),
		"flank": int(payload.get("flank", 0)),
		"legendary": 0,
	}
	GameState.dispatch_troop_march(origin_id, target_id, g_send, "clan_circulo_ceniza")


func refresh_view() -> void:
	if not is_node_ready():
		return
	map_canvas.refresh()

	# Banner superior de estado de la Base del Clan / Reagrupación
	var clan := GameState.clan
	var env := GameState.get_current_environment()
	var w_pct := int(round(float(env["invocator_weather_mod"]) * 100.0))
	var l_pct := int(round(float(env.get("invocator_lunar_mod", 0.0)) * 100.0))
	var env_banner_suffix := " · Clima: %s (%+d%%) · %s (%+d%%)" % [
		str(env["weather_name"]), w_pct, str(env.get("lunar_name", env["time_of_day_name"])), l_pct
	]
	if clan.is_exiled():
		var rcost := clan.get_refound_cost(GameState.map)
		base_banner.text = "EXILIO / REAGRUPACIÓN: Base perdida. Selecciona una región válida (-%d Piedra, -%d Madera)%s" % [
			int(rcost["stone"]), int(rcost["wood"]), env_banner_suffix
		]
		base_banner.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
	else:
		var br := GameState.map.get_region(clan.base_region_id)
		var b_name := str(br.get("name", clan.base_region_id))
		var siege_red := GameState.rituals.get_base_siege_reduction() + float(GameState.invocator.get_profile().get("base_siege_reduction", 0.0))
		var mit_pct := int(round(clan.get_base_siege_mitigation(br, siege_red) * 100.0))
		var active_rits := GameState.rituals.get_active_names()
		var rit_suffix := (" · Rituales: %s" % ", ".join(active_rits)) if not active_rits.is_empty() else ""
		base_banner.text = "BASE DEL CLAN: %s · %s · Mitigación: -%d%%%s%s" % [
			b_name, clan.get_base_status_label(), mit_pct, rit_suffix, env_banner_suffix
		]
		base_banner.add_theme_color_override(
			"font_color",
			GameData.COLOR_AMBER if (clan.is_settling() or clan.base_integrity < clan.base_max_integrity) else GameData.COLOR_SPECTRAL
		)

	var r := GameState.map.get_region(GameState.selected_region_id)
	if r.is_empty():
		return

	var rid := str(r["id"])
	var owner := str(r["owner"])
	var is_base := (not clan.is_exiled() and rid == clan.base_region_id)
	var clan_vis := GameState.map.get_region_clan_visual(r)
	var owner_name := str(clan_vis["name"])
	if owner == GameData.OWNER_PLAYER:
		owner_name = "Tu Clan (%s)" % clan.clan_name
	elif owner == GameData.OWNER_ALLY:
		owner_name = "Clan Socio (%s)" % str(clan_vis["name"])
	elif owner == GameData.OWNER_RIVAL:
		owner_name = "Clan Rival (%s)" % str(clan_vis["name"])

	var terrain := str(r.get("terrain", "Terreno"))
	var def_pct := int(round(float(r.get("terrain_def_bonus", 0.0)) * 100.0))
	var fort := int(r.get("fortification", 0))
	var truce := int(r.get("truce_cycles", 0))
	var is_port := bool(r.get("is_port", false))
	var contested := bool(r.get("contested", false))

	var badges := PackedStringArray()
	if is_base:
		badges.append("BASE DEL CLAN")
	if is_port:
		badges.append("PUERTO/MUELLE")
	region_title.text = str(r["name"]).to_upper() + ((" · " + " · ".join(badges)) if not badges.is_empty() else "")

	var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
	var biome_name := GameData.get_biome_display_name(biome_id)
	var t_aff_pct := int(round(GameData.get_terrain_affinity_mod(GameState.invocator.profile_id, biome_id) * 100.0))
	var fixed_snow_tag := " [Cumbre Nevada Fija]" if bool(r.get("fixed_snow", false)) else ""
	if GameState.map.is_sanctuary_region(r):
		var scost := clan.get_landing_ship_cost()
		region_meta.text = "REFUGIO INCONQUISTABLE · PUERTO DE LOS INVOCADORES · Barcos de Desembarco listos: %d" % clan.landing_ships
		region_meta.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		yields_label.text = "Zona común protegida (ataques, conquistas y Relés/Extractores bloqueados)."
		garrison_label.text = "Desde aquí zarpan los Barcos de Desembarco y las incursiones si tu clan pierde sus regiones en Zora."
		garrison_label.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20))
		truce_banner.visible = false
		siege_banners_label.visible = false
		attack_order_box.visible = false
		reinforce_card.visible = false
		direct_manage_card.visible = false
		action_button.text = "Construir Barco de Desembarco (-%d Mad, -%d Oro)" % [int(scost["wood"]), int(scost["gold"])]
		action_button.disabled = clan.wood < int(scost["wood"]) or clan.gold < int(scost["gold"])
		ThemeFactory.style_accent_button(action_button, GameData.COLOR_AMBER.darkened(0.28), GameData.COLOR_AMBER)
		status_label.text = "Con un Barco listo, selecciona una región costera de Zora para lanzar un desembarco naval."
		status_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		return

	var is_discovered := GameState.map.is_region_discovered(rid, "clan_circulo_ceniza")
	if not is_discovered:
		region_meta.text = "REGIÓN EN NIEBLA (SIN DESCUBRIR) · Envía una marcha de exploración para revelar bioma, recursos y ocupación."
		region_meta.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		yields_label.text = "Producción: ??? (Explora para descubrir)"
		garrison_label.text = "Guarnición y estructuras: ??? (En niebla)"
		garrison_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		truce_banner.visible = false
		siege_banners_label.visible = false
		attack_order_box.visible = false
		reinforce_card.visible = false
		direct_manage_card.visible = false
		var exp_eta := GameState.preview_troop_march(clan.base_region_id, rid, {"front": 1})
		action_button.text = "Explorar desde Base (ETA %s)" % str(exp_eta.get("eta_short", "—"))
		action_button.disabled = false
		ThemeFactory.style_accent_button(action_button, GameData.COLOR_SPECTRAL.darkened(0.28), GameData.COLOR_SPECTRAL)
		status_label.text = "Fundación de Clan bloqueada en regiones no descubiertas."
		status_label.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		return

	var base_occ := GameState.map.has_any_clan_base(rid, clan.base_region_id)
	var rival_base_tag := (" · [BASE RIVAL: %s · Fundación bloqueada]" % str(base_occ.get("clan_name", "Rival"))) if bool(base_occ.get("is_rival", false)) else ""
	var anchor_tag := " · [ANCLADA]" if GameState.map.is_region_anchored(rid, "clan_circulo_ceniza", clan.base_region_id, clan.get_base_build_radius()) else ""
	region_meta.text = "%s · Terreno: %s (%+d%%)%s · %s (+%d%% def) · Fortif. Nv.%d%s%s%s%s" % [
		owner_name,
		biome_name,
		t_aff_pct,
		fixed_snow_tag,
		terrain,
		def_pct,
		fort,
		" · EN DISPUTA" if contested else "",
		(" · TREGUA: %d ciclos" % truce) if truce > 0 else "",
		rival_base_tag,
		anchor_tag,
	]
	if owner == GameData.OWNER_PLAYER:
		region_meta.add_theme_color_override("font_color", GameData.COLOR_AMBER if is_base else (clan_vis["color"] as Color).lightened(0.10))
	elif owner == GameData.OWNER_ALLY or owner == GameData.OWNER_RIVAL:
		region_meta.add_theme_color_override("font_color", (clan_vis["color"] as Color).lightened(0.22))
	else:
		region_meta.add_theme_color_override("font_color", GameData.COLOR_AMBER if contested else GameData.COLOR_MUTED)

	# Banner explícito de Tiempo de Protección / Tregua (global de región y por frontera individual)
	var f_info := GameState.map.get_attack_frontiers_info(rid, "clan_circulo_ceniza") if (owner != GameData.OWNER_PLAYER and owner != GameData.OWNER_ALLY) else {"available": [], "protected": [], "min_remaining": 0}
	var prot_frontiers: Array = f_info["protected"]
	var avail_frontiers: Array = f_info["available"]
	var truce_lines := PackedStringArray()
	if truce > 0:
		var unlock_cycle := GameState.cycle + truce
		var verb := "Atacable de nuevo" if owner != GameData.OWNER_PLAYER else "Protegida frente a asaltos"
		truce_lines.append("PROTECCIÓN GLOBAL ACTIVA: %d ciclo(s) restantes · %s en el Ciclo %d." % [truce, verb, unlock_cycle])
	if not prot_frontiers.is_empty():
		for pf in prot_frontiers:
			var pfd: Dictionary = pf
			var c_rem := int(pfd["cycles_remaining"])
			truce_lines.append("Frontera %s -> %s en protección: %d ciclo(s) restantes (Ciclo %d)." % [
				str(pfd["source_name"]), str(r["name"]), c_rem, GameState.cycle + c_rem
			])
		if not avail_frontiers.is_empty():
			var free_names := PackedStringArray()
			for af in avail_frontiers:
				free_names.append(str((af as Dictionary)["source_name"]))
			truce_lines.append("Otras fronteras libres para atacar ahora: %s." % ", ".join(free_names))

	if not truce_lines.is_empty():
		truce_banner.visible = true
		truce_label.text = "\n".join(truce_lines)
		truce_label.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.42))
	else:
		truce_banner.visible = false

	var y: Dictionary = r.get("yields", {})
	var extra_y := PackedStringArray()
	var y_gold := int(y.get("gold", 0))
	var y_crys := GameState.map.get_region_crystal_yield(r)
	if y_gold > 0:
		extra_y.append("+%d Oro" % y_gold)
	if y_crys > 0:
		extra_y.append("+%d Cristal" % y_crys)
	var b_cfg := GameState.map.get_region_biome_config(r)
	var b_role := str(b_cfg.get("primary_resources", ""))
	yields_label.text = "Producción/ciclo: +%d Alim · +%d Piedra · +%d Madera · +%d Esen%s%s" % [
		int(y.get("food", 0)),
		int(y.get("stone", 0)),
		int(y.get("wood", 0)),
		int(y.get("essence", 0)),
		(" · " + " · ".join(extra_y)) if not extra_y.is_empty() else "",
		("  [%s]" % b_role) if b_role != "" else "",
	]

	_rebuild_subzones_card(rid)

	var trade_notes := PackedStringArray()
	if is_base:
		trade_notes.append("Sede del Clan (%s)." % clan.get_base_status_label())
		if GameState.map.is_region_threatened_by_rival(rid):
			trade_notes.append("¡Frontera rival adyacente: riesgo de asedio por etapas!")
	var prod_res := str(r.get("produces_trade_resource", ""))
	if prod_res != "":
		var res_label := str(GameData.RESOURCE_NAMES.get(prod_res, prod_res))
		var orig_partner := GameState.trade.get_partner_name(str(r.get("original_partner_clan_id", "")))
		if owner == GameData.OWNER_ALLY:
			trade_notes.append("Productora ACTIVA de %s (%s): comercio espejo sin restar al socio." % [res_label, orig_partner])
		else:
			trade_notes.append("Productora de %s PERDIDA por %s: envío espejo cortado." % [res_label, orig_partner])
	if is_port:
		trade_notes.append("Puerto habilitado para Barcos.")
	if contested:
		trade_notes.append("Tramo en disputa: riesgo de interceptación de Carretas/Barcos.")
	if trade_notes.is_empty():
		trade_info_label.visible = false
	else:
		trade_info_label.visible = not _expanded_mode
		trade_info_label.text = " · ".join(trade_notes)
		trade_info_label.add_theme_color_override("font_color", GameData.COLOR_AMBER if contested or is_base else GameData.COLOR_SEA.lightened(0.25))

	var g: Dictionary = r.get("garrison", {})
	var g_power := GameState.get_region_power(r)
	var has_intel := GameState.map.has_exact_intel(r)
	var intel_cycles := int(r.get("intel_cycles", 0))
	var threat_est := GameState.map.get_region_threat_estimate(r, g_power)

	if has_intel:
		var leg_txt := (" · Legendaria %d" % int(g.get("legendary", 0))) if int(g.get("legendary", 0)) > 0 else ""
		var intel_tag := (" · Intel %dc" % intel_cycles) if (intel_cycles > 0 and owner != GameData.OWNER_PLAYER and owner != GameData.OWNER_ALLY) else ""
		garrison_label.text = "Guarnición (Poder %d%s): Frente %d · Distancia %d · Flanco %d%s" % [
			g_power,
			intel_tag,
			int(g.get("front", 0)),
			int(g.get("ranged", 0)),
			int(g.get("flank", 0)),
			leg_txt,
		]
		garrison_label.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
	else:
		garrison_label.text = "Guarnición (Niebla): Amenaza estimada %s · Explora (-%d AP) o asalta para revelar líneas." % [
			str(threat_est["label"]),
			GameData.AP_COST_SCOUT,
		]
		garrison_label.add_theme_color_override("font_color", GameData.COLOR_AMBER)

	# Banderas de Asedio activas (Carrera al 100%) y Refuerzos en tránsito ligados a esta región
	var active_banners := GameState.map.get_sorted_siege_banners(r)
	var reinf_list := GameState.map.get_region_reinforcements(rid)
	var banner_lines := PackedStringArray()
	var any_border_lost := false
	for b in active_banners:
		var cid := str(b.get("clan_id", ""))
		var b_vis := GameState.map.get_clan_visual(cid)
		var prog_i := int(round(float(b.get("progress", 0.0))))
		var src_id := str(b.get("source_region_id", ""))
		var src_r := GameState.map.get_region(src_id)
		var src_name := str(src_r.get("name", src_id)) if src_id != "" else "Sin frontera"
		var b_lost := bool(b.get("border_lost", false))
		var decay_tag := ""
		if b_lost:
			any_border_lost = true
			decay_tag = " · [⚠ FRONTERA PERDIDA: -%d%%/ciclo]" % int(round(GameData.SIEGE_BANNER_LOST_BORDER_DECAY))
		elif int(b.get("idle_cycles", 0)) > 0:
			decay_tag = " · [Inactividad: -%d%%/ciclo]" % int(round(GameData.SIEGE_BANNER_IDLE_DECAY))
		banner_lines.append("⚑ Bandera %s: %d%%/100%% (desde %s)%s" % [str(b_vis["name"]), prog_i, src_name, decay_tag])

	for rf in reinf_list:
		var rf_vis := GameState.map.get_clan_visual(str(rf.get("clan_id", "")))
		var tgt_r := GameState.map.get_region(str(rf.get("target_region_id", "")))
		var safe_r := GameState.map.get_region(str(rf.get("last_safe_region_id", "")))
		banner_lines.append("➜ Refuerzos (%s) hacia %s · %d ciclo(s) · nodo seguro: %s" % [
			str(rf_vis["name"]),
			str(tgt_r.get("name", rf.get("target_region_id", ""))),
			int(rf.get("cycles_remaining", 1)),
			str(safe_r.get("name", rf.get("last_safe_region_id", ""))),
		])

	for m in GameState.marches.get_marches_for_region(rid):
		var rem_m := GameState.marches.get_remaining_seconds(m)
		banner_lines.append("⏱ Marcha en curso: %s -> %s · %d ud(s) · %s" % [
			str(m.get("origin_name", "")),
			str(m.get("target_name", "")),
			int(m.get("total_units", 0)),
			MarchSystem.format_eta_clock(rem_m),
		])

	if banner_lines.is_empty():
		siege_banners_label.visible = false
	else:
		siege_banners_label.visible = true
		siege_banners_label.text = "\n".join(banner_lines)
		siege_banners_label.add_theme_color_override(
			"font_color",
			GameData.COLOR_BLOOD.lightened(0.28) if any_border_lost else GameData.COLOR_AMBER
		)

	# Botón de exploración táctica (visible en regiones neutrales y rivales)
	if owner != GameData.OWNER_PLAYER and owner != GameData.OWNER_ALLY:
		var scout_check := GameState.map.can_scout_region(rid)
		var has_scout_ap := GameState.invocator.has_ap(GameData.AP_COST_SCOUT)
		scout_button.visible = true
		if not bool(scout_check["ok"]) and intel_cycles >= GameData.INTEL_DURATION_CYCLES:
			scout_button.text = "Inteligencia Reciente Activa (%d ciclos)" % intel_cycles
			scout_button.disabled = true
			ThemeFactory.style_accent_button(scout_button, GameData.COLOR_SPECTRAL.darkened(0.42), GameData.COLOR_SPECTRAL)
		else:
			var refresh_verb := "Renovar Inteligencia" if has_intel else "Explorar Formación"
			scout_button.text = "%s (-%d AP)" % [refresh_verb, GameData.AP_COST_SCOUT]
			scout_button.disabled = (not bool(scout_check["ok"])) or (not has_scout_ap)
			ThemeFactory.style_accent_button(scout_button, GameData.COLOR_SPECTRAL.darkened(0.28), GameData.COLOR_SPECTRAL)
	else:
		scout_button.visible = false

	# Botón secundario contextual: Refundar Base (exilio) > Reforzar Base (dañada) > Devolver al Socio
	_secondary_mode = ""
	secondary_action_btn.visible = false
	secondary_action_btn.disabled = false

	if clan.is_exiled():
		var ref_check := clan.can_refound_in_region(r, GameState.map)
		var rcost := clan.get_refound_cost(GameState.map)
		var can_target := (owner == GameData.OWNER_PLAYER) or (GameState.map.get_player_regions().is_empty() and owner == GameData.OWNER_NEUTRAL)
		if can_target:
			_secondary_mode = "refound_base"
			secondary_action_btn.visible = true
			secondary_action_btn.text = "Refundar Base del Clan aquí (-%d Piedra, -%d Madera · %d ciclos)" % [
				int(rcost["stone"]), int(rcost["wood"]), GameData.BASE_SETTLEMENT_CYCLES
			]
			secondary_action_btn.disabled = not bool(ref_check["ok"])
			ThemeFactory.style_accent_button(secondary_action_btn, GameData.COLOR_AMBER.darkened(0.28))
	elif is_base and clan.base_integrity < clan.base_max_integrity:
		_secondary_mode = "reinforce_base"
		secondary_action_btn.visible = true
		secondary_action_btn.text = "Reforzar Integridad de la Base (-%d Piedra · +%d%%)" % [
			GameData.BASE_REINFORCE_STONE_COST, GameData.BASE_REINFORCE_INTEGRITY_GAIN
		]
		secondary_action_btn.disabled = clan.stone < GameData.BASE_REINFORCE_STONE_COST
		ThemeFactory.style_accent_button(secondary_action_btn, GameData.COLOR_STONE.darkened(0.20))
	elif owner == GameData.OWNER_PLAYER and str(r.get("original_partner_clan_id", "")) != "":
		var orig_p_id := str(r.get("original_partner_clan_id", ""))
		_secondary_mode = "liberate"
		secondary_action_btn.visible = true
		secondary_action_btn.text = "Devolver a %s (Reactivar ruta espejo)" % GameState.trade.get_partner_name(orig_p_id)
		ThemeFactory.style_accent_button(secondary_action_btn, GameData.COLOR_ALLY.darkened(0.28))
	elif owner == GameData.OWNER_ALLY:
		var has_route := false
		for rt in GameState.trade.routes:
			if str(rt["producer_region_id"]) == rid:
				has_route = true
				break
		if not has_route:
			_secondary_mode = "open_route"
			secondary_action_btn.visible = true
			secondary_action_btn.text = (
				"Abrir Ruta Comercial Espejo"
				if GameState.governance.can_execute_high_impact_directly()
				else "Proponer Ruta Comercial (Consenso)"
			)
			ThemeFactory.style_accent_button(secondary_action_btn, GameData.COLOR_AMBER.darkened(0.28))

	if owner == GameData.OWNER_PLAYER:
		attack_order_box.visible = false
		var stone_cost := clan.get_fortify_stone_cost(fort)
		action_button.text = "Fortificar Defensas (-%d Piedra)" % stone_cost if fort < 4 else "Fortificación al Máximo (Nv.4)"
		action_button.disabled = fort >= 4 or clan.stone < stone_cost
		ThemeFactory.style_accent_button(action_button, GameData.COLOR_STONE.darkened(0.28))
		status_label.text = (
			"La Piedra en fortificaciones y Bastión reduce el daño de asedio a la Base y protege el territorio."
			if is_base
			else "Región controlada: su Alimento sostiene invocaciones y asegura corredores comerciales."
		)
		status_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)

		# Bloque de despacho de Refuerzos en Tránsito hacia otras regiones propias conectadas
		_reinforce_target_ids.clear()
		var prev_sel_id := ""
		if reinforce_target_option.selected >= 0 and reinforce_target_option.selected < reinforce_target_option.item_count:
			prev_sel_id = str(reinforce_target_option.get_item_metadata(reinforce_target_option.selected))
		reinforce_target_option.clear()
		for cand in GameState.map.get_player_regions():
			var cid := str(cand["id"])
			if cid == rid:
				continue
			var cpath := GameState.map.find_clan_path("clan_circulo_ceniza", rid, cid)
			if cpath.is_empty():
				continue
			var hops := maxi(1, cpath.size() - 1)
			var under_siege := not GameState.map.get_sorted_siege_banners(cand).is_empty()
			var lbl := "%s (%dc%s)" % [str(cand["name"]), hops, " · ¡ASEDIADA!" if under_siege else ""]
			var idx_new := reinforce_target_option.item_count
			reinforce_target_option.add_item(lbl)
			reinforce_target_option.set_item_metadata(idx_new, cid)
			_reinforce_target_ids.append(cid)
			if cid == prev_sel_id:
				reinforce_target_option.select(idx_new)

		if _reinforce_target_ids.is_empty():
			reinforce_card.visible = false
		else:
			reinforce_card.visible = true
			if reinforce_target_option.selected < 0:
				reinforce_target_option.select(0)
			var unit_payload := _pick_dispatch_unit_payload(r)
			if unit_payload.is_empty():
				reinforce_title.text = "TRASLADO DE TROPAS · Guarnición mínima (deja al menos 1 unidad en origen)"
				reinforce_send_btn.text = "Sin excedente"
				reinforce_send_btn.disabled = true
			else:
				var sel_idx := clampi(reinforce_target_option.selected, 0, _reinforce_target_ids.size() - 1)
				var sel_tid := _reinforce_target_ids[sel_idx]
				var eta_prev := GameState.preview_troop_march(rid, sel_tid, {
					"front": int(unit_payload.get("front", 0)),
					"ranged": int(unit_payload.get("ranged", 0)),
					"flank": int(unit_payload.get("flank", 0)),
				})
				var eta_txt := str(eta_prev.get("eta_short", ""))
				reinforce_title.text = "TRASLADO DE TROPAS · Marcha en tiempo real (%.0f km · ETA %s)" % [
					float(eta_prev.get("distance_km", 0.0)),
					eta_txt,
				]
				reinforce_send_btn.text = "Enviar (%s · %s)" % [str(unit_payload["label"]), eta_txt]
				reinforce_send_btn.disabled = false

		_rebuild_direct_region_management(r, is_base, is_port)
	elif owner == GameData.OWNER_ALLY:
		attack_order_box.visible = false
		reinforce_card.visible = false
		direct_manage_card.visible = false
		action_button.text = "Región de Clan Socio (Pacto Comercial Activo)"
		action_button.disabled = true
		ThemeFactory.style_accent_button(action_button, GameData.COLOR_ALLY.darkened(0.35))
		status_label.text = "Protege sus fronteras y despeja corredores intermedios para evitar cortes o emboscadas."
		status_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	else:
		reinforce_card.visible = false
		direct_manage_card.visible = false
		attack_order_box.visible = true
		_updating_attack_order = true
		var cur_ord: Array[String] = GameState.invocator.attack_round_order
		for i in range(_round_order_presets.size()):
			var p: Array = _round_order_presets[i]
			if cur_ord.size() == 3 and str(p[0]) == cur_ord[0] and str(p[1]) == cur_ord[1] and str(p[2]) == cur_ord[2]:
				attack_order_option.select(i)
				break
		_updating_attack_order = false
		var atk_check := GameState.map.can_attack_region(rid)
		var has_atk_ap := GameState.invocator.has_ap(GameData.AP_COST_ASSAULT)
		var my_power := GameState.get_total_formation_power()
		var foe_txt := str(g_power) if has_intel else str(threat_est["label"])
		var my_banner: Dictionary = (r.get("siege_banners", {}) as Dictionary).get("clan_circulo_ceniza", {})
		var banner_suffix := (" · Bandera %d%%" % int(round(float(my_banner.get("progress", 0.0))))) if not my_banner.is_empty() else ""
		var all_frontiers_protected := (truce == 0 and avail_frontiers.is_empty() and not prot_frontiers.is_empty())
		if truce > 0:
			action_button.text = "En Protección (%d ciclo(s) · Atacable Ciclo %d)" % [truce, GameState.cycle + truce]
		elif all_frontiers_protected:
			var min_f := int(f_info["min_remaining"])
			action_button.text = "Frontera en Protección (%dc · Ciclo %d)" % [min_f, GameState.cycle + min_f]
		else:
			action_button.text = "Preparar Asalto (-%d AP · Poder %d vs %s%s)" % [GameData.AP_COST_ASSAULT, my_power, foe_txt, banner_suffix]
		action_button.disabled = (not bool(atk_check["ok"])) or GameState.invocator.summons.is_empty() or (not has_atk_ap)
		ThemeFactory.style_accent_button(action_button, GameData.COLOR_SEA.darkened(0.28) if (truce > 0 or all_frontiers_protected) else GameData.COLOR_BLOOD.darkened(0.15))

		if not bool(atk_check["ok"]):
			status_label.text = "No atacable: %s" % str(atk_check["reason"])
			status_label.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		elif GameState.invocator.summons.is_empty():
			status_label.text = "Invoca al menos una criatura antes de atacar."
			status_label.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		elif not has_atk_ap:
			status_label.text = "Sin Turnos (AP) disponibles en este ciclo. Pulsa 'Avanzar Ciclo »' para recargar."
			status_label.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
		else:
			status_label.text = "Conquistar regiones de Alimento amplía tu límite de invocaciones; despejar tramos protege tu flota."
			status_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)


func _rebuild_direct_region_management(_region: Dictionary, is_base: bool, is_port: bool) -> void:
	for child in direct_manage_box.get_children():
		child.queue_free()

	if not is_base and not is_port:
		direct_manage_card.visible = false
		return

	direct_manage_card.visible = true
	var clan := GameState.clan
	var titles := PackedStringArray()
	if is_base:
		titles.append("CONSTRUCCIONES DEL CLAN")
	if is_port:
		titles.append("FLOTA COMERCIAL")
	direct_manage_title.text = " · ".join(titles)
	direct_manage_title.add_theme_color_override("font_color", GameData.COLOR_AMBER)

	# 1. Construcciones directas del clan cuando seleccionas tu Base
	if is_base:
		for bid in GameData.BUILDING_ORDER:
			var cfg: Dictionary = GameData.CLAN_BUILDINGS.get(bid, {})
			if cfg.is_empty():
				continue
			var lv := int(clan.buildings.get(bid, 1))
			var max_lv := int(cfg.get("max_level", 5))
			var cost: Dictionary = GameData.get_building_cost(bid, lv + 1)
			var can_pay := (not clan.is_exiled()) and clan.can_afford(cost) and lv < max_lv
			var cost_parts := PackedStringArray()
			if int(cost.get("food", 0)) > 0: cost_parts.append("%d Alim" % int(cost["food"]))
			if int(cost.get("stone", 0)) > 0: cost_parts.append("%d Piedra" % int(cost["stone"]))
			if int(cost.get("wood", 0)) > 0: cost_parts.append("%d Mad" % int(cost["wood"]))
			if int(cost.get("gold", 0)) > 0: cost_parts.append("%d Oro" % int(cost["gold"]))

			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 36)
			btn.clip_text = true
			if lv >= max_lv:
				btn.text = "%s (Nv.%d MÁX)" % [str(cfg["name"]), lv]
				btn.disabled = true
			else:
				btn.text = "Mejorar %s Nv.%d->%d (%s)" % [str(cfg["name"]), lv, lv + 1, ", ".join(cost_parts)]
				btn.disabled = not can_pay
			btn.tooltip_text = str(cfg.get("effect_summary", ""))
			if can_pay:
				ThemeFactory.style_accent_button(btn, GameData.COLOR_AMBER.darkened(0.35), GameData.COLOR_AMBER)
			var captured_bid := str(bid)
			btn.pressed.connect(func() -> void: GameState.upgrade_building(captured_bid))
			direct_manage_box.add_child(btn)

	# 2. Construcción directa de Carretas y Barcos cuando seleccionas un Puerto propio
	if is_port:
		var fleet_row := HFlowContainer.new()
		fleet_row.add_theme_constant_override("h_separation", 6)
		fleet_row.add_theme_constant_override("v_separation", 5)
		direct_manage_box.add_child(fleet_row)

		var cart_wood := int((GameData.VEHICLE_CONFIGS["cart"] as Dictionary)["build_wood"])
		var cart_btn := Button.new()
		cart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cart_btn.custom_minimum_size = Vector2(120, 36)
		cart_btn.clip_text = true
		cart_btn.text = "+ Carreta (-%d Mad)" % cart_wood
		cart_btn.disabled = clan.wood < cart_wood
		if clan.wood >= cart_wood:
			ThemeFactory.style_accent_button(cart_btn, GameData.COLOR_WOOD.darkened(0.28), GameData.COLOR_AMBER)
		cart_btn.pressed.connect(func() -> void: GameState.build_vehicle("cart"))
		fleet_row.add_child(cart_btn)

		var ship_wood := int((GameData.VEHICLE_CONFIGS["ship"] as Dictionary)["build_wood"])
		var ship_btn := Button.new()
		ship_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ship_btn.custom_minimum_size = Vector2(120, 36)
		ship_btn.clip_text = true
		ship_btn.text = "+ Barco (-%d Mad)" % ship_wood
		ship_btn.disabled = clan.wood < ship_wood
		if clan.wood >= ship_wood:
			ThemeFactory.style_accent_button(ship_btn, GameData.COLOR_SEA.darkened(0.22), GameData.COLOR_SEA.lightened(0.20))
		ship_btn.pressed.connect(func() -> void: GameState.build_vehicle("ship"))
		fleet_row.add_child(ship_btn)


func _rebuild_subzones_card(region_id: String) -> void:
	for child in subzones_box.get_children():
		child.queue_free()

	var mr := GameState.map.get_macro_region_for_region(region_id)
	if mr.is_empty():
		subzones_card.visible = false
		return

	subzones_card.visible = true
	var ctrl := GameState.map.get_macro_region_control_state(str(mr["id"]), "clan_circulo_ceniza")
	var is_full := bool(ctrl.get("full_control", false))
	var owned_n := int(ctrl.get("owned_count", 0))
	subzones_title.text = "MACRO-REGIÓN: %s\n%s" % [str(ctrl["name"]).to_upper(), str(ctrl["status_line"])]
	if is_full:
		subzones_title.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		subzones_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
	elif owned_n > 0:
		subzones_title.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.22))
		subzones_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_SPECTRAL))
	else:
		subzones_title.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
		subzones_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(ThemeFactory.INK_HARD))

	var sub_list: Array = ctrl.get("subzones", [])
	# Asegurar que _selected_subzone_key pertenezca a esta Macro-Región (priorizando la región actual)
	var valid_key := false
	for sub_raw in sub_list:
		var sd: Dictionary = sub_raw
		if str(sd["key"]) == _selected_subzone_key:
			valid_key = true
			break
	if not valid_key and not sub_list.is_empty():
		var fallback_k := str((sub_list[0] as Dictionary)["key"])
		for sub_raw in sub_list:
			var sd: Dictionary = sub_raw
			if str(sd.get("region_id", "")) == region_id:
				fallback_k = str(sd["key"])
				break
		_selected_subzone_key = fallback_k
	map_canvas.set_selected_subzone(region_id, _selected_subzone_key)

	var has_ap := GameState.invocator.has_ap(GameData.AP_COST_ASSAULT)
	var has_units := not GameState.invocator.summons.is_empty()
	for sub_raw in sub_list:
		var sub: Dictionary = sub_raw
		var sk := str(sub["key"])
		var s_name := str(sub["name"])
		var s_owner := str(sub.get("owner", "neutral"))
		var s_rid := str(sub.get("region_id", region_id))
		var s_res := str(sub.get("base_resource", "stone"))
		var s_amt := int(sub.get("amount", 1))
		var res_es := "Madera" if s_res == "wood" else ("Alimento" if s_res == "food" else "Piedra")
		var is_sel_sub := (sk == _selected_subzone_key)

		var s_rel := GameData.OWNER_PLAYER if s_owner == "clan_circulo_ceniza" else (GameData.OWNER_NEUTRAL if s_owner == "neutral" else GameData.OWNER_RIVAL)
		var s_vis := GameState.map.get_clan_visual(s_owner, s_rel)
		var owner_tag := "Tu Clan" if s_owner == "clan_circulo_ceniza" else str(s_vis["name"])

		var banners: Dictionary = sub.get("siege_banners", {})
		var my_b: Dictionary = banners.get("clan_circulo_ceniza", {})
		var b_tag := (" · ⚑%d%%" % int(round(float(my_b.get("progress", 0.0))))) if not my_b.is_empty() else ""

		var item_panel := PanelContainer.new()
		item_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_sel_sub:
			item_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#231C16"), GameData.COLOR_AMBER, 2, 3, 3))
		else:
			item_panel.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#171310"), ThemeFactory.INK_HARD, 1, 2, 2))
		subzones_box.add_child(item_panel)

		var item_vbox := VBoxContainer.new()
		item_vbox.add_theme_constant_override("separation", 4)
		item_panel.add_child(item_vbox)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		item_vbox.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		var prefix := "▶ " if is_sel_sub else "• "
		lbl.text = "%s%s [%s] · +%d %s%s" % [prefix, s_name, owner_tag, s_amt, res_es, b_tag]
		if is_sel_sub:
			lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER.lightened(0.12))
		elif s_owner == "clan_circulo_ceniza":
			lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.24))
		elif str(s_vis.get("relation", "")) == GameData.OWNER_ALLY:
			lbl.add_theme_color_override("font_color", GameData.COLOR_ALLY.lightened(0.18))
		else:
			lbl.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
		row.add_child(lbl)

		var cap_rid := s_rid
		var cap_sk := sk
		if s_owner != "clan_circulo_ceniza" and str(s_vis.get("relation", "")) != GameData.OWNER_ALLY:
			var chk := GameState.map.can_attack_subzone(s_rid, sk)
			var can_atk := bool(chk["ok"]) and has_ap and has_units

			if is_sel_sub:
				var st_lbl := Label.new()
				st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				st_lbl.add_theme_font_size_override("font_size", 11)
				if bool(chk["ok"]):
					var src_id := str(chk.get("source_region_id", ""))
					var src_r := GameState.map.get_region(src_id)
					var from_txt := (
						"subzona contigua en %s" % str(src_r.get("name", src_id))
						if src_id == s_rid
						else str(src_r.get("name", "frontera adyacente"))
					)
					st_lbl.text = "✓ Atacable desde %s · Victoria suma +25%% bandera." % from_txt
					st_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.24))
				else:
					st_lbl.text = "✗ No atacable aún: %s" % str(chk["reason"])
					st_lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.32))
				item_vbox.add_child(st_lbl)

			var atk_btn := Button.new()
			atk_btn.custom_minimum_size = Vector2(0, 34) if is_sel_sub else Vector2(96, 28)
			atk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			atk_btn.clip_text = true
			atk_btn.text = (
				("Asaltar %s (-%d AP)" % [s_name, GameData.AP_COST_ASSAULT]) if (is_sel_sub and bool(chk["ok"]))
				else (("Asaltar (-%d AP)" % GameData.AP_COST_ASSAULT) if bool(chk["ok"]) else "Sin frontera")
			)
			atk_btn.disabled = not can_atk
			atk_btn.tooltip_text = str(chk["reason"]) if not bool(chk["ok"]) else ("Atacar subzona %s (+25%% bandera)" % s_name)
			if can_atk:
				ThemeFactory.style_accent_button(atk_btn, GameData.COLOR_BLOOD.darkened(0.16), GameData.COLOR_AMBER)
			atk_btn.pressed.connect(func() -> void:
				if subzone_attack_prep_requested.get_connections().size() > 0:
					subzone_attack_prep_requested.emit(cap_rid, cap_sk)
				else:
					GameState.attack_subzone(cap_rid, cap_sk)
			)
			if is_sel_sub:
				item_vbox.add_child(atk_btn)
			else:
				var btn_row := HBoxContainer.new()
				btn_row.add_theme_constant_override("separation", 6)
				var pick_btn := Button.new()
				pick_btn.custom_minimum_size = Vector2(56, 28)
				pick_btn.clip_text = true
				pick_btn.text = "Ver"
				pick_btn.tooltip_text = "Seleccionar subzona %s en el mapa" % s_name
				ThemeFactory.style_accent_button(pick_btn, ThemeFactory.INSET_BG, ThemeFactory.INK_HARD)
				pick_btn.pressed.connect(func() -> void: _on_subzone_clicked(cap_rid, cap_sk))
				btn_row.add_child(pick_btn)
				btn_row.add_child(atk_btn)
				item_vbox.add_child(btn_row)
		elif is_sel_sub:
			var own_lbl := Label.new()
			own_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			own_lbl.add_theme_font_size_override("font_size", 11)
			own_lbl.text = (
				"✓ Subzona controlada por tu clan (+%d %s/ciclo)." % [s_amt, res_es]
				if s_owner == "clan_circulo_ceniza"
				else "Pacto comercial activo con %s." % owner_tag
			)
			own_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.24))
			item_vbox.add_child(own_lbl)
		else:
			var pick_btn := Button.new()
			pick_btn.custom_minimum_size = Vector2(54, 28)
			pick_btn.clip_text = true
			pick_btn.text = "Ver"
			pick_btn.tooltip_text = "Seleccionar subzona %s en el mapa" % s_name
			ThemeFactory.style_accent_button(pick_btn, ThemeFactory.INSET_BG, ThemeFactory.INK_HARD)
			pick_btn.pressed.connect(func() -> void: _on_subzone_clicked(cap_rid, cap_sk))
			row.add_child(pick_btn)
