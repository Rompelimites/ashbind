extends ScrollContainer
## Panel de la Reserva del Clan:
## - Estado de la Base del Clan (activa / asediada / exilio-reagrupación / asentamiento) y refundación
## - Reserva común (Alimento -> límite de invocaciones + alerta de sobrecarga, Piedra -> defensas, Madera -> flota, Oro)
## - Flota automática, limitada y destruible (Carretas, Barcos y Muelles con Madera)
## - Rutas comerciales espejo vinculadas a regiones productoras de clanes socios
## - Construcciones de la Base del Clan

const ICON_CART: Texture2D = preload("res://art/ui/icon_cart.svg")
const ICON_SHIP: Texture2D = preload("res://art/ui/icon_ship.svg")
const BANNER_PREVIEW_SCRIPT: Script = preload("res://scenes/clan/clan_banner_preview.gd")

@onready var base_card: PanelContainer = %BaseCard
@onready var base_status_label: Label = %BaseStatusLabel
@onready var base_detail_label: Label = %BaseDetailLabel
@onready var base_action_btn: Button = %BaseActionBtn
@onready var food_summary: Label = %FoodSummary
@onready var stone_summary: Label = %StoneSummary
@onready var wood_summary: Label = %WoodSummary
@onready var gold_summary: Label = %GoldSummary
@onready var fleet_summary: Label = %FleetSummary
@onready var build_cart_btn: Button = %BuildCartBtn
@onready var build_ship_btn: Button = %BuildShipBtn
@onready var fleet_list: VBoxContainer = %FleetList
@onready var routes_summary: Label = %RoutesSummary
@onready var routes_list: VBoxContainer = %RoutesList
@onready var buildings_box: VBoxContainer = %BuildingsBox
@onready var member_option: OptionButton = %MemberOption
@onready var gov_hint_label: Label = %GovHintLabel
@onready var proposals_list: VBoxContainer = %ProposalsList
@onready var onboard_clan_btn: Button = %OnboardClanBtn

var _base_btn_mode: String = "" # "" | "reinforce" | "refound"
var _refound_target_id: String = ""
var _compact_mode: bool = false
var _member_ids: Array[String] = []
var _updating_members := false
var _demo_arrival_idx: int = 0

# Creador / Editor de Clan in-game (con generador de estandarte personalizable)
var _founder_card: PanelContainer = null
var _founder_status_lbl: Label = null
var _founder_preview: Control = null
var _founder_name_in: LineEdit = null
var _founder_tag_in: LineEdit = null
var _founder_shape_opt: OptionButton = null
var _founder_sym_opt: OptionButton = null
var _founder_pcol_opt: OptionButton = null
var _founder_scol_opt: OptionButton = null
var _founder_feedback_lbl: Label = null
var _founder_save_btn: Button = null
var _founder_dirty: bool = false


func set_compact_mode(compact: bool) -> void:
	if _compact_mode == compact:
		return
	_compact_mode = compact
	if is_node_ready():
		refresh_view()


func _ready() -> void:
	base_action_btn.pressed.connect(_on_base_action_pressed)
	build_cart_btn.pressed.connect(func() -> void: GameState.build_vehicle("cart"))
	build_ship_btn.pressed.connect(func() -> void: GameState.build_vehicle("ship"))
	member_option.item_selected.connect(_on_member_selected)
	onboard_clan_btn.pressed.connect(_on_demo_onboard_pressed)
	ThemeFactory.style_accent_button(onboard_clan_btn, GameData.COLOR_ALLY.darkened(0.30))
	_build_clan_founder_card()
	GameState.state_changed.connect(refresh_view)
	refresh_view()


func _build_clan_founder_card() -> void:
	var content_box := base_card.get_parent() as VBoxContainer
	if content_box == null:
		return

	_founder_card = PanelContainer.new()
	_founder_card.name = "ClanFounderCard"
	_founder_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_AMBER, 2, 3, 3))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_founder_card.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	_founder_preview = BANNER_PREVIEW_SCRIPT.new() as Control
	_founder_preview.custom_minimum_size = Vector2(62, 62)
	top_row.add_child(_founder_preview)

	var hdr_vb := VBoxContainer.new()
	hdr_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_vb.add_theme_constant_override("separation", 2)
	top_row.add_child(hdr_vb)

	var title := Label.new()
	title.text = "FUNDACIÓN Y ESTANDARTE DE CLAN"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_vb.add_child(title)

	_founder_status_lbl = Label.new()
	_founder_status_lbl.add_theme_font_size_override("font_size", 12)
	_founder_status_lbl.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.20))
	_founder_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_vb.add_child(_founder_status_lbl)

	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 6)
	vb.add_child(id_row)

	_founder_name_in = LineEdit.new()
	_founder_name_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_name_in.placeholder_text = "Nombre del Clan (3–28 car.)"
	_founder_name_in.custom_minimum_size = Vector2(0, 36)
	_founder_name_in.text_changed.connect(func(_t: String) -> void: _founder_dirty = true)
	id_row.add_child(_founder_name_in)

	_founder_tag_in = LineEdit.new()
	_founder_tag_in.custom_minimum_size = Vector2(76, 36)
	_founder_tag_in.max_length = 3
	_founder_tag_in.placeholder_text = "2-3 A-Z"
	_founder_tag_in.text_changed.connect(func(_t: String) -> void: _founder_dirty = true)
	id_row.add_child(_founder_tag_in)

	var shape_sym_row := HBoxContainer.new()
	shape_sym_row.add_theme_constant_override("separation", 6)
	vb.add_child(shape_sym_row)

	_founder_shape_opt = OptionButton.new()
	_founder_shape_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_shape_opt.custom_minimum_size = Vector2(0, 34)
	_founder_shape_opt.clip_text = true
	for sh_id in GameData.BANNER_SHAPE_ORDER:
		_founder_shape_opt.add_item("Forma: %s" % str(GameData.BANNER_SHAPES[sh_id]))
	_founder_shape_opt.item_selected.connect(func(_i: int) -> void: _on_banner_editor_changed())
	shape_sym_row.add_child(_founder_shape_opt)

	_founder_sym_opt = OptionButton.new()
	_founder_sym_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_sym_opt.custom_minimum_size = Vector2(0, 34)
	_founder_sym_opt.clip_text = true
	for bid in GameData.CLAN_BANNER_ORDER:
		_founder_sym_opt.add_item("Símbolo: %s" % str(GameData.CLAN_BANNERS[bid]["name"]))
	_founder_sym_opt.item_selected.connect(func(_i: int) -> void: _on_banner_editor_changed())
	shape_sym_row.add_child(_founder_sym_opt)

	var col_row := HBoxContainer.new()
	col_row.add_theme_constant_override("separation", 6)
	vb.add_child(col_row)

	_founder_pcol_opt = OptionButton.new()
	_founder_pcol_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_pcol_opt.custom_minimum_size = Vector2(0, 34)
	_founder_pcol_opt.clip_text = true
	for cp in GameData.BANNER_COLOR_PRESETS:
		_founder_pcol_opt.add_item("Fondo: %s" % str(cp["name"]))
	_founder_pcol_opt.item_selected.connect(func(_i: int) -> void: _on_banner_editor_changed())
	col_row.add_child(_founder_pcol_opt)

	_founder_scol_opt = OptionButton.new()
	_founder_scol_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_founder_scol_opt.custom_minimum_size = Vector2(0, 34)
	_founder_scol_opt.clip_text = true
	for cp in GameData.BANNER_COLOR_PRESETS:
		_founder_scol_opt.add_item("Borde: %s" % str(cp["name"]))
	_founder_scol_opt.item_selected.connect(func(_i: int) -> void: _on_banner_editor_changed())
	col_row.add_child(_founder_scol_opt)

	_founder_feedback_lbl = Label.new()
	_founder_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_founder_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_founder_feedback_lbl)

	_founder_save_btn = Button.new()
	_founder_save_btn.text = "Fundar / Guardar Clan"
	_founder_save_btn.custom_minimum_size = Vector2(0, 40)
	ThemeFactory.style_accent_button(_founder_save_btn, GameData.COLOR_AMBER.darkened(0.28), GameData.COLOR_AMBER)
	_founder_save_btn.pressed.connect(_on_founder_save_pressed)
	vb.add_child(_founder_save_btn)

	content_box.add_child(_founder_card)
	content_box.move_child(_founder_card, 0)


func _current_editor_banner_config() -> Dictionary:
	var sh_i := clampi(_founder_shape_opt.selected, 0, GameData.BANNER_SHAPE_ORDER.size() - 1)
	var sy_i := clampi(_founder_sym_opt.selected, 0, GameData.CLAN_BANNER_ORDER.size() - 1)
	var pc_i := clampi(_founder_pcol_opt.selected, 0, GameData.BANNER_COLOR_PRESETS.size() - 1)
	var sc_i := clampi(_founder_scol_opt.selected, 0, GameData.BANNER_COLOR_PRESETS.size() - 1)
	return {
		"banner_shape": GameData.BANNER_SHAPE_ORDER[sh_i],
		"banner_symbol": GameData.CLAN_BANNER_ORDER[sy_i],
		"primary_color": str(GameData.BANNER_COLOR_PRESETS[pc_i]["hex"]),
		"secondary_color": str(GameData.BANNER_COLOR_PRESETS[sc_i]["hex"]),
	}


func _on_banner_editor_changed() -> void:
	_founder_dirty = true
	if _founder_preview != null:
		_founder_preview.call("set_banner_config", _current_editor_banner_config())


func _on_founder_save_pressed() -> void:
	submit_clan_founder()


func submit_clan_founder() -> Dictionary:
	var res := GameState.found_or_update_clan(
		_founder_name_in.text,
		_founder_tag_in.text,
		_current_editor_banner_config()
	)
	if bool(res.get("ok", false)):
		_founder_dirty = false
		_founder_feedback_lbl.text = "Clan guardado: %s" % str(res.get("display", ""))
		_founder_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_FOOD.lightened(0.20))
	else:
		_founder_feedback_lbl.text = str(res.get("reason", "Datos de clan inválidos."))
		_founder_feedback_lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
	return res


func _refresh_clan_founder_card() -> void:
	if _founder_card == null:
		return
	var clan := GameState.clan
	var chk := GameState.can_found_clan()
	var unlocked := bool(chk["ok"])
	_founder_status_lbl.text = (
		"%s · Fundación desbloqueada (2–3 siglas A-Z + estandarte)" % clan.get_clan_display_label()
		if unlocked
		else str(chk["reason"])
	)
	_founder_status_lbl.add_theme_color_override(
		"font_color",
		GameData.COLOR_SPECTRAL.lightened(0.22) if unlocked else GameData.COLOR_BLOOD.lightened(0.28)
	)
	_founder_save_btn.disabled = not unlocked
	_founder_save_btn.tooltip_text = "" if unlocked else str(chk["reason"])

	if not _founder_dirty:
		_founder_name_in.text = clan.clan_name
		_founder_tag_in.text = clan.clan_tag
		var cfg := GameData.normalize_banner_config(clan.banner_config)
		_founder_shape_opt.select(maxi(0, GameData.BANNER_SHAPE_ORDER.find(str(cfg["banner_shape"]))))
		_founder_sym_opt.select(maxi(0, GameData.CLAN_BANNER_ORDER.find(str(cfg["banner_symbol"]))))
		var p_idx := 2
		var s_idx := 6
		for i in range(GameData.BANNER_COLOR_PRESETS.size()):
			var hx := str(GameData.BANNER_COLOR_PRESETS[i]["hex"]).to_upper()
			if hx == str(cfg["primary_color"]).to_upper():
				p_idx = i
			if hx == str(cfg["secondary_color"]).to_upper():
				s_idx = i
		_founder_pcol_opt.select(p_idx)
		_founder_scol_opt.select(s_idx)
		_founder_preview.call("set_banner_config", cfg)


func _on_member_selected(index: int) -> void:
	if _updating_members:
		return
	if index >= 0 and index < _member_ids.size():
		GameState.set_active_clan_member(_member_ids[index])


func _on_demo_onboard_pressed() -> void:
	_demo_arrival_idx += 1
	var names := ["Orden del Ámbar", "Cofradía de Sal", "Vigías del Ocaso"]
	var res_keys := ["food", "stone", "wood"]
	var idx := (_demo_arrival_idx - 1) % names.size()
	var cid := "clan_frontera_%d" % _demo_arrival_idx
	GameState.simulate_mid_season_clan_arrival({
		"clan_id": cid,
		"clan_name": names[idx],
		"relation": GameData.OWNER_ALLY,
		"produces_trade_resource": res_keys[idx],
		"is_port": idx == 1,
	})


func _on_base_action_pressed() -> void:
	if _base_btn_mode == "reinforce":
		GameState.reinforce_clan_base()
	elif _base_btn_mode == "refound" and _refound_target_id != "":
		GameState.refound_clan_base(_refound_target_id)


func refresh_view() -> void:
	if not is_node_ready():
		return

	var clan := GameState.clan
	var proj := GameState.get_cycle_projection()
	var net: Dictionary = proj["net"]
	var trade_tot: Dictionary = proj["trade"]
	var fleet: Dictionary = proj["fleet"]
	var used_slots := GameState.invocator.get_used_food_slots()
	var limit_info: Dictionary = proj["summon_limit_breakdown"]
	var max_slots := int(proj["summon_limit"])
	var overload := int(proj["food_overload"])
	var bastion_bonus := int(clan.buildings.get("bastion", 1)) * 8

	_refresh_clan_founder_card()
	_refresh_base_card()

	var food_txt := (
		"ALIMENTO: %d (%+d/ciclo · +%d comercio espejo)\n"
		+ "Invocaciones sostenidas: %d / %d plazas (Base/Granero %d + Regiones %d + Reserva %d · sustento -%d/ciclo)."
	) % [
		clan.food, int(net["food"]), int(trade_tot["food"]),
		used_slots, max_slots,
		int(limit_info["base_slots"]), int(limit_info["region_slots"]), int(limit_info["reserve_slots"]),
		int(proj["food_upkeep"]),
	]
	if overload > 0:
		food_txt += "\n⚠ SOBRECARGA (+%d sobre el límite): nuevas invocaciones bloqueadas · desgaste gradual por ciclo." % overload
		food_summary.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
	else:
		food_summary.add_theme_color_override("font_color", GameData.COLOR_PARCHMENT)
	food_summary.text = food_txt

	stone_summary.text = "PIEDRA: %d (%+d/ciclo · +%d comercio espejo)\nPotencia fortificaciones regionales, Bastión (+%d%% def) y reparación/refundación de la Base." % [
		clan.stone, int(net["stone"]), int(trade_tot["stone"]), bastion_bonus
	]
	wood_summary.text = "MADERA: %d (%+d/ciclo · +%d comercio · -%d mant. flota)\nSostiene Muelles, Barcos y Carretas comerciales (y refundación de base)." % [
		clan.wood, int(net["wood"]), int(trade_tot["wood"]), int(proj["wood_upkeep"])
	]
	gold_summary.text = "ORO DEL CLAN: %d (%+d/ciclo · +%d comercio espejo)\nTesorería común obtenida principalmente de rutas largas y marítimas." % [
		clan.gold, int(net["gold"]), int(trade_tot["gold"])
	]

	_rebuild_fleet(fleet)
	_rebuild_routes(proj)
	_rebuild_buildings()
	_rebuild_governance()


func _refresh_base_card() -> void:
	var clan := GameState.clan
	_base_btn_mode = ""
	_refound_target_id = ""

	if clan.is_exiled():
		base_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#261918"), GameData.COLOR_BLOOD, 2, 4, 3))
		base_status_label.text = "BASE DEL CLAN: EXILIO / REAGRUPACIÓN"
		base_status_label.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))

		var rcost := clan.get_refound_cost(GameState.map)
		var candidates := GameState.map.get_player_regions()
		if candidates.is_empty():
			for r in GameState.map.regions:
				if str(r["owner"]) == GameData.OWNER_NEUTRAL:
					candidates.append(r)

		base_detail_label.text = (
			"%s conserva su identidad, foro y crónicas pese a perder la base.\n"
			+ "Refunda la base en otra región válida (-%d Piedra, -%d Madera · asentamiento %d ciclos)."
		) % [clan.clan_name, int(rcost["stone"]), int(rcost["wood"]), GameData.BASE_SETTLEMENT_CYCLES]

		if not candidates.is_empty():
			var target: Dictionary = candidates[0]
			_refound_target_id = str(target["id"])
			_base_btn_mode = "refound"
			var check := clan.can_refound_in_region(target, GameState.map)
			base_action_btn.visible = true
			base_action_btn.text = "Refundar Base en %s (-%d Piedra, -%d Madera)" % [
				str(target["name"]), int(rcost["stone"]), int(rcost["wood"])
			]
			base_action_btn.disabled = not bool(check["ok"])
			ThemeFactory.style_accent_button(base_action_btn, GameData.COLOR_AMBER.darkened(0.28))
		else:
			base_action_btn.visible = false
	else:
		var br := GameState.map.get_region(clan.base_region_id)
		var b_name := str(br.get("name", clan.base_region_id))
		var mit_pct := int(round(clan.get_base_siege_mitigation(br) * 100.0))
		var damaged := clan.base_integrity < clan.base_max_integrity
		var border := GameData.COLOR_AMBER if (damaged or clan.is_settling()) else GameData.COLOR_SPECTRAL
		base_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(GameData.COLOR_SURFACE, border, 2, 4, 2))

		base_status_label.text = "BASE DEL CLAN: %s — %s" % [b_name.to_upper(), clan.get_base_status_label()]
		base_status_label.add_theme_color_override("font_color", border.lightened(0.15))

		var threat := "⚠ Frontera rival adyacente (puede sufrir asedio por etapas)." if GameState.map.is_region_threatened_by_rival(clan.base_region_id) else "Sin presión rival directa en frontera."
		base_detail_label.text = "Integridad %d/%d · Fortif. regional Nv.%d · Mitigación de asedio por Piedra: -%d%%\n%s" % [
			clan.base_integrity, clan.base_max_integrity, int(br.get("fortification", 0)), mit_pct, threat
		]

		if damaged:
			_base_btn_mode = "reinforce"
			base_action_btn.visible = true
			base_action_btn.text = "Reforzar Integridad (-%d Piedra · +%d%%)" % [
				GameData.BASE_REINFORCE_STONE_COST, GameData.BASE_REINFORCE_INTEGRITY_GAIN
			]
			base_action_btn.disabled = clan.stone < GameData.BASE_REINFORCE_STONE_COST
			ThemeFactory.style_accent_button(base_action_btn, GameData.COLOR_STONE.darkened(0.20))
		else:
			base_action_btn.visible = false


func _rebuild_fleet(fleet: Dictionary) -> void:
	var c_op := int(fleet["cart_operational"])
	var c_dmg := int(fleet["cart_damaged"])
	var c_des := int(fleet["cart_destroyed"])
	var c_max := int(fleet["cart_max"])
	var s_op := int(fleet["ship_operational"])
	var s_dmg := int(fleet["ship_damaged"])
	var s_des := int(fleet["ship_destroyed"])
	var s_max := int(fleet["ship_max"])

	fleet_summary.text = (
		"Carretas: %d operativas, %d dañadas, %d destruidas (máx %d) · "
		+ "Barcos: %d operativos, %d dañados, %d destruidos (máx %d) · "
		+ "Mantenimiento: -%d Madera/ciclo"
	) % [c_op, c_dmg, c_des, c_max, s_op, s_dmg, s_des, s_max, int(fleet["wood_upkeep"])]

	var cart_cost := int(GameData.VEHICLE_CONFIGS["cart"]["build_wood"])
	var ship_cost := int(GameData.VEHICLE_CONFIGS["ship"]["build_wood"])
	var cart_active := c_op + c_dmg
	var ship_active := s_op + s_dmg

	build_cart_btn.text = ("Reponer Carreta (-%d Mad)" if c_des > 0 else "Construir Carreta (-%d Mad)") % cart_cost
	build_cart_btn.custom_minimum_size = Vector2(0, 44 if _compact_mode else 40)
	build_cart_btn.disabled = cart_active >= c_max or GameState.clan.wood < cart_cost
	ThemeFactory.style_accent_button(build_cart_btn, GameData.COLOR_WOOD.darkened(0.20))

	build_ship_btn.text = ("Reponer Barco (-%d Mad)" if s_des > 0 else "Construir Barco (-%d Mad)") % ship_cost
	build_ship_btn.custom_minimum_size = Vector2(0, 44 if _compact_mode else 40)
	build_ship_btn.disabled = ship_active >= s_max or s_max <= 0 or GameState.clan.wood < ship_cost
	ThemeFactory.style_accent_button(build_ship_btn, GameData.COLOR_SEA.darkened(0.20))

	for child in fleet_list.get_children():
		child.queue_free()

	for v in GameState.trade.vehicles:
		var vid := int(v["id"])
		var vtype := str(v["type"])
		var st := str(v["status"])
		var hp := int(v["hp"])
		var max_hp := int(v["max_hp"])
		var cfg: Dictionary = GameData.VEHICLE_CONFIGS[vtype]

		var row_card := PanelContainer.new()
		var border := GameData.COLOR_BLOOD if st == "destroyed" else (GameData.COLOR_AMBER if st == "damaged" else GameData.COLOR_STONE)
		row_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(border))

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 6)
		row_card.add_child(outer)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		outer.add_child(row)

		var icon := TextureRect.new()
		icon.texture = ICON_SHIP if vtype == "ship" else ICON_CART
		icon.custom_minimum_size = Vector2(26, 26)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)

		var status_txt := "OPERATIVO"
		var status_col := GameData.COLOR_FOOD.lightened(0.15)
		if st == "damaged":
			status_txt = "DAÑADO (%d/%d HP · 65%% carga)" % [hp, max_hp]
			status_col = GameData.COLOR_AMBER
		elif st == "destroyed":
			status_txt = "DESTRUIDO (requiere reposición)"
			status_col = GameData.COLOR_BLOOD.lightened(0.25)

		var assigned_txt := "En espera"
		var rid := str(v.get("assigned_route_id", ""))
		if rid != "":
			assigned_txt = "Ruta asignada: %s" % _find_route_name(rid)
		elif st == "destroyed":
			assigned_txt = "Fuera de servicio"

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s · %s\n%s" % [str(v["name"]), status_txt, assigned_txt]
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", status_col)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)

		if st == "damaged":
			var rep_cost := int(cfg["repair_wood"])
			var rep_btn := Button.new()
			rep_btn.text = "Reparar (-%d Mad)" % rep_cost
			rep_btn.custom_minimum_size = Vector2(0, 42) if _compact_mode else Vector2(126, 38)
			rep_btn.disabled = GameState.clan.wood < rep_cost
			ThemeFactory.style_accent_button(rep_btn, GameData.COLOR_AMBER.darkened(0.35))
			rep_btn.pressed.connect(func() -> void: GameState.repair_vehicle(vid))
			if _compact_mode:
				outer.add_child(rep_btn)
			else:
				row.add_child(rep_btn)
		elif st == "destroyed":
			var bld_cost := int(cfg["build_wood"])
			var rep_btn := Button.new()
			rep_btn.text = "Reponer (-%d Mad)" % bld_cost
			rep_btn.custom_minimum_size = Vector2(0, 42) if _compact_mode else Vector2(126, 38)
			rep_btn.disabled = GameState.clan.wood < bld_cost
			ThemeFactory.style_accent_button(rep_btn, GameData.COLOR_BLOOD.darkened(0.22))
			rep_btn.pressed.connect(func() -> void: GameState.repair_vehicle(vid))
			if _compact_mode:
				outer.add_child(rep_btn)
			else:
				row.add_child(rep_btn)

		fleet_list.add_child(row_card)


func _rebuild_routes(proj: Dictionary) -> void:
	for child in routes_list.get_children():
		child.queue_free()

	var trade_tot: Dictionary = proj["trade"]
	routes_summary.text = (
		"Rutas espejo operando: %d · Cortadas: %d -> +%d Alim, +%d Piedra, +%d Madera, +%d Oro/ciclo.\n"
		+ "Prioridad automática a rutas largas y marítimas. Comercio espejo: no resta recursos al clan socio."
	) % [
		int(proj["operating_routes"]),
		int(proj["cut_routes"]),
		int(trade_tot["food"]),
		int(trade_tot["stone"]),
		int(trade_tot["wood"]),
		int(trade_tot["gold"]),
	]

	var routes: Array = proj["routes"]
	for ev in routes:
		var r_id := str(ev["id"])
		var st := str(ev["status"])
		var mode := str(ev["mode"])
		var is_long := bool(ev["is_long_route"])
		var producer_ok := bool(ev["producer_active"])
		var risk_pct := int(round(float(ev["risk_chance"]) * 100.0))

		var border := GameData.COLOR_INK
		if st == "cut_producer_lost":
			border = GameData.COLOR_BLOOD
		elif st == "no_vehicle" or st == "no_dock":
			border = GameData.COLOR_AMBER
		elif st == "operating":
			border = GameData.COLOR_SEA if mode == "sea" else GameData.COLOR_AMBER

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(GameData.COLOR_SURFACE, border, 2, 4, 2))
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		vbox.add_child(top_row)

		var mode_tag := "MARÍTIMA · BARCO" if mode == "sea" else ("LARGA %d TRAMOS · CARRETA" % int(ev["hops"]) if is_long else "CORTA ADYACENTE · CARRETA")
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "%s [%s · ×%.2f]" % [str(ev["name"]), mode_tag, float(ev["distance_mult"])]
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", GameData.COLOR_SEA.lightened(0.25) if mode == "sea" else GameData.COLOR_AMBER)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top_row.add_child(title)

		var toggle_btn := Button.new()
		toggle_btn.text = "Pausar" if bool(ev["enabled"]) else "Activar"
		toggle_btn.custom_minimum_size = Vector2(76, 32)
		toggle_btn.pressed.connect(func() -> void: GameState.toggle_trade_route(r_id))
		top_row.add_child(toggle_btn)

		var prod_lbl := Label.new()
		var prod_state := "ACTIVA (comercio espejo)" if producer_ok else "PERDIDA -> ENVÍO CORTADO"
		prod_lbl.text = "Socio: %s · Región productora: %s [%s] · Aporta: +%d %s, +%d Oro" % [
			str(ev["partner_name"]),
			str(ev["producer_name"]),
			prod_state,
			int(ev["projected_amount"]),
			str(ev["resource_label"]),
			int(ev["projected_gold"]),
		]
		prod_lbl.add_theme_font_size_override("font_size", 14)
		prod_lbl.add_theme_color_override(
			"font_color",
			GameData.COLOR_PARCHMENT if producer_ok else GameData.COLOR_BLOOD.lightened(0.28)
		)
		prod_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(prod_lbl)

		var risk_parts := PackedStringArray()
		for exp_r in ev.get("exposed_regions", []):
			risk_parts.append("%s (%s)" % [str(exp_r["name"]), str(exp_r["reason"])])
		var risk_txt := "Ruta segura (0%% riesgo)" if risk_pct <= 0 else "Riesgo %d%%: %s" % [risk_pct, ", ".join(risk_parts)]

		var veh_txt := str(ev["assigned_vehicle_name"]) if str(ev["assigned_vehicle_name"]) != "" else "Sin transporte asignado"
		var detail := Label.new()
		detail.text = "Estado: %s · Transporte: %s · %s" % [str(ev["status_reason"]), veh_txt, risk_txt]
		detail.add_theme_font_size_override("font_size", 13)
		detail.add_theme_color_override(
			"font_color",
			GameData.COLOR_BLOOD.lightened(0.25) if (st == "cut_producer_lost" or risk_pct >= 65) else GameData.COLOR_MUTED
		)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(detail)

		routes_list.add_child(card)


func _rebuild_buildings() -> void:
	for child in buildings_box.get_children():
		child.queue_free()

	var exiled := GameState.clan.is_exiled()
	for b_id in GameData.BUILDING_ORDER:
		var cfg: Dictionary = GameData.CLAN_BUILDINGS[b_id]
		var cur_lv := int(GameState.clan.buildings.get(b_id, 1))
		var max_lv := int(cfg["max_level"])
		var at_max := cur_lv >= max_lv
		var cost := GameData.get_building_cost(b_id, cur_lv + 1)
		var affordable := (not exiled) and (not at_max) and GameState.clan.can_afford(cost)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, ThemeFactory.INK_HARD, 2, 3, 3))
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 6)
		card.add_child(outer)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		outer.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var title := Label.new()
		title.text = "%s — Nivel %d/%d%s" % [str(cfg["name"]), cur_lv, max_lv, " (pausada en exilio)" if exiled else ""]
		title.add_theme_font_size_override("font_size", 14 if _compact_mode else 16)
		title.add_theme_color_override("font_color", GameData.COLOR_MUTED if exiled else GameData.COLOR_AMBER)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)

		var desc := Label.new()
		desc.text = str(cfg["effect_summary"])
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc)

		if not at_max:
			var cost_lbl := Label.new()
			cost_lbl.text = "Mejora: %d Alim · %d Piedra · %d Madera" % [
				int(cost["food"]), int(cost["stone"]), int(cost["wood"])
			]
			cost_lbl.add_theme_font_size_override("font_size", 14)
			cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(cost_lbl)

		var btn := Button.new()
		btn.text = "Exilio" if exiled else ("Máximo" if at_max else "Mejorar")
		btn.custom_minimum_size = Vector2(0, 42) if _compact_mode else Vector2(92, 42)
		btn.disabled = not affordable
		if affordable:
			ThemeFactory.style_accent_button(btn, GameData.COLOR_AMBER.darkened(0.35))
		btn.pressed.connect(func() -> void: GameState.upgrade_building(b_id))
		if _compact_mode:
			outer.add_child(btn)
		else:
			row.add_child(btn)

		buildings_box.add_child(card)


func _find_route_name(route_id: String) -> String:
	for r in GameState.trade.routes:
		if str(r["id"]) == route_id:
			return str(r["name"])
	return route_id


func _rebuild_governance() -> void:
	var gov := GameState.governance
	_updating_members = true
	member_option.clear()
	_member_ids.clear()
	var selected_idx := 0
	for pid in gov.members.keys():
		var m: Dictionary = gov.members[pid]
		_member_ids.append(str(pid))
		member_option.add_item("%s [%s]" % [str(m["name"]), gov.get_role_label(str(m["role"]))])
		if str(pid) == gov.active_player_id:
			selected_idx = _member_ids.size() - 1
	if not _member_ids.is_empty():
		member_option.select(selected_idx)
	_updating_members = false

	var role := gov.get_role()
	if role == ClanGovernanceSystem.ROLE_LEADER:
		gov_hint_label.text = "Líder: ejecución directa de construcciones/rutas/base, aprobación decisiva y fijado en foro."
		gov_hint_label.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	elif role == ClanGovernanceSystem.ROLE_OFFICER:
		gov_hint_label.text = "Oficial: puede fijar hilos del foro, proponer acciones de alto impacto y votar consenso (2 votos)."
		gov_hint_label.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL)
	else:
		gov_hint_label.text = "Miembro: las acciones de alto impacto (construcciones, base, rutas) crean propuestas para votación."
		gov_hint_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)

	for child in proposals_list.get_children():
		child.queue_free()

	var open_props := gov.get_open_proposals()
	if open_props.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Sin propuestas pendientes. Cambia a Oficial o Miembro y pulsa Mejorar/Refundar/Abrir ruta para proponer."
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		proposals_list.add_child(empty_lbl)
		return

	for p in open_props:
		var prop_id := str(p["id"])
		var approvals: Array = p.get("approvals", [])
		var rejections: Array = p.get("rejections", [])
		var quorum := int(p.get("quorum", 2))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var title := Label.new()
		title.text = "%s · Votos %d/%d (%d en contra)" % [str(p["title"]), approvals.size(), quorum, rejections.size()]
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", ThemeFactory.PARCHMENT_TEXT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(title)

		var sub := Label.new()
		sub.text = "Propuesta por %s [%s] · Ciclo %d" % [
			str(p["proposer_name"]), gov.get_role_label(str(p["proposer_role"])), int(p["cycle"])
		]
		sub.add_theme_font_size_override("font_size", 13)
		sub.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(sub)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 6)
		vbox.add_child(btn_row)

		var ok_btn := Button.new()
		ok_btn.text = "Aprobar"
		ok_btn.custom_minimum_size = Vector2(0, 38)
		ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ok_btn.disabled = approvals.has(gov.active_player_id)
		ThemeFactory.style_accent_button(ok_btn, GameData.COLOR_FOOD.darkened(0.28))
		ok_btn.pressed.connect(func() -> void: GameState.vote_clan_proposal(prop_id, true))
		btn_row.add_child(ok_btn)

		var no_btn := Button.new()
		no_btn.text = "Rechazar"
		no_btn.custom_minimum_size = Vector2(0, 38)
		no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		no_btn.disabled = rejections.has(gov.active_player_id)
		ThemeFactory.style_accent_button(no_btn, GameData.COLOR_BLOOD.darkened(0.25))
		no_btn.pressed.connect(func() -> void: GameState.vote_clan_proposal(prop_id, false))
		btn_row.add_child(no_btn)

		proposals_list.add_child(card)
