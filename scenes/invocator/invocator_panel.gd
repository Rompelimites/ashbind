extends ScrollContainer
## Panel del Invocador: Maná, Esencia, Vínculo, Afinidad secundaria,
## Altar de Invocación y Formación táctica por líneas (Frente, Distancia, Flanco).

@onready var top_hero_split: BoxContainer = %TopHeroSplit
@onready var hero_left_col: VBoxContainer = %HeroLeftCol
@onready var lower_split: BoxContainer = %LowerSplit
@onready var avatar_portrait: TextureRect = %Portrait
@onready var class_emblem: TextureRect = %ClassEmblem
@onready var invocator_title: Label = %InvocatorTitle
@onready var toggle_full_body_btn: Button = %ToggleFullBodyBtn
@onready var stats_label: Label = %StatsLabel
@onready var archetype_option: OptionButton = %ArchetypeOption
@onready var archetype_summary: Label = %ArchetypeSummary
@onready var affinity_option: OptionButton = %AffinityOption
@onready var round_order_card: PanelContainer = %RoundOrderCard
@onready var round_order_option: OptionButton = %RoundOrderOption
@onready var round_hint_label: Label = %RoundHintLabel
@onready var troops_summary_card: PanelContainer = %TroopsSummaryCard
@onready var troops_cap_header: Label = %TroopsCapHeader
@onready var troops_type_grid: GridContainer = %TroopsTypeGrid
@onready var my_regions_card: PanelContainer = %MyRegionsCard
@onready var my_regions_header: Label = %MyRegionsHeader
@onready var my_regions_box: VBoxContainer = %MyRegionsBox
@onready var archetype_gallery_grid: GridContainer = %ArchetypeGalleryGrid
@onready var full_body_card: PanelContainer = %FullBodyCard
@onready var full_body_caption: Label = %FullBodyCaption
@onready var full_body_portrait: TextureRect = %FullBodyPortrait
@onready var summon_grid: VBoxContainer = %SummonList
@onready var formation_box: VBoxContainer = %FormationBox
@onready var incursion_status_label: Label = %IncursionStatusLabel
@onready var incursions_list: VBoxContainer = %IncursionsList
@onready var rituals_list: VBoxContainer = %RitualsList

var _affinity_ids: Array[String] = ["ash", "spectral", "void"]
var _round_order_presets: Array[Array] = [
	["front", "ranged", "flank"],
	["front", "flank", "ranged"],
	["ranged", "front", "flank"],
	["ranged", "flank", "front"],
	["flank", "front", "ranged"],
	["flank", "ranged", "front"],
]
var _updating_affinity := false
var _updating_profile := false
var _updating_round_order := false
var _compact_mode: bool = false
var _show_full_body: bool = true
var _portrait_cache: Dictionary = {}


func _ready() -> void:
	archetype_option.clear()
	for prof_id in GameData.INVOCATOR_PROFILE_ORDER:
		var prof: Dictionary = GameData.INVOCATOR_PROFILES[prof_id]
		archetype_option.add_item(str(prof["short_label"]))
	archetype_option.item_selected.connect(_on_archetype_selected)

	affinity_option.clear()
	for aff_id in _affinity_ids:
		var aff: Dictionary = GameData.AFFINITIES[aff_id]
		affinity_option.add_item(str(aff["name"]))
	affinity_option.item_selected.connect(_on_affinity_selected)

	round_order_option.clear()
	for ord in _round_order_presets:
		var lbl := "R1 %s -> R2 %s -> R3 %s" % [
			str(GameData.LINE_SHORT_NAMES[str(ord[0])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[1])]),
			str(GameData.LINE_SHORT_NAMES[str(ord[2])]),
		]
		round_order_option.add_item(lbl)
	round_order_option.item_selected.connect(_on_round_order_selected)

	toggle_full_body_btn.pressed.connect(_on_toggle_full_body)
	round_order_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_BLOOD))
	round_hint_label.add_theme_color_override("font_color", GameData.COLOR_MUTED)
	troops_summary_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_AMBER.darkened(0.18), 2, 3, 3))
	my_regions_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, GameData.COLOR_SPECTRAL.darkened(0.18), 2, 3, 3))
	GameState.state_changed.connect(refresh_view)
	refresh_view()


func _on_round_order_selected(index: int) -> void:
	if _updating_round_order:
		return
	if index >= 0 and index < _round_order_presets.size():
		GameState.set_attack_round_order(_round_order_presets[index])


func _on_toggle_full_body() -> void:
	_show_full_body = not _show_full_body
	_update_full_body_visibility()


func _update_full_body_visibility() -> void:
	if not is_node_ready():
		return
	top_hero_split.vertical = _compact_mode
	lower_split.vertical = _compact_mode
	if _compact_mode:
		hero_left_col.custom_minimum_size = Vector2(0, 0)
		hero_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		full_body_portrait.custom_minimum_size = Vector2(180, 260)
	else:
		hero_left_col.custom_minimum_size = Vector2(300, 0)
		hero_left_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		full_body_portrait.custom_minimum_size = Vector2(260, 390)
	full_body_card.visible = _show_full_body
	toggle_full_body_btn.text = "Ocultar Arte" if _show_full_body else "Ver Figura"


func _load_portrait(path: String) -> Texture2D:
	if path == "":
		return null
	if _portrait_cache.has(path):
		return _portrait_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		_portrait_cache[path] = tex
		return tex
	return null


func _on_archetype_selected(index: int) -> void:
	if _updating_profile:
		return
	if index >= 0 and index < GameData.INVOCATOR_PROFILE_ORDER.size():
		GameState.set_invocator_profile(GameData.INVOCATOR_PROFILE_ORDER[index])


func set_compact_mode(compact: bool) -> void:
	if _compact_mode == compact:
		return
	_compact_mode = compact
	if is_node_ready():
		refresh_view()


func _on_affinity_selected(index: int) -> void:
	if _updating_affinity:
		return
	if index >= 0 and index < _affinity_ids.size():
		GameState.set_affinity(_affinity_ids[index])


func refresh_view() -> void:
	if not is_node_ready():
		return

	var inv := GameState.invocator
	var food_used := inv.get_used_food_slots()
	var food_cap := GameState.get_summon_limit()
	var relic_bonus := GameState.incursions.get_total_relic_combat_bonus()
	var total_power := GameState.get_total_formation_power()

	invocator_title.text = inv.invocator_name.to_upper()
	var overload_txt := " [⚠ DÉFICIT ALIMENTO: DESGASTE]" if food_used > food_cap else ""
	var relic_txt := (" (+%d%% reliquia)" % int(round(relic_bonus * 100.0))) if relic_bonus > 0.0 else ""
	stats_label.text = "Turnos %d/%d · Maná %d/%d · Esencia %d · Vínculo %d/%d · Alimento %d/%d%s · Poder %d%s" % [
		inv.action_points, inv.max_action_points, inv.mana, inv.max_mana, inv.essence, inv.bond, inv.max_bond, food_used, food_cap, overload_txt, total_power, relic_txt
	]
	stats_label.add_theme_color_override(
		"font_color",
		GameData.COLOR_BLOOD.lightened(0.28) if food_used > food_cap else GameData.COLOR_PARCHMENT
	)

	var prof := inv.get_profile()
	_updating_profile = true
	var prof_idx := GameData.INVOCATOR_PROFILE_ORDER.find(inv.profile_id)
	if prof_idx >= 0:
		archetype_option.select(prof_idx)
	_updating_profile = false
	archetype_summary.text = "[%s] %s" % [str(prof["trait_name"]), str(prof["summary"])]
	archetype_summary.add_theme_color_override("font_color", GameData.COLOR_AMBER)

	# Actualizar avatar 1:1 en medallón, emblema de clase y lámina de cuerpo entero del arquetipo activo
	var av_tex := _load_portrait(str(prof.get("avatar_portrait", "res://art/portraits/invocator_portrait.svg")))
	if av_tex != null:
		avatar_portrait.texture = av_tex
	var emb_tex := _load_portrait(str(prof.get("emblem_path", "")))
	if emb_tex != null:
		class_emblem.texture = emb_tex
		class_emblem.visible = true
		class_emblem.tooltip_text = "%s · %s" % [str(prof["name"]), str(prof["trait_name"])]
	else:
		class_emblem.visible = false
	var emb_sz := 32 if _compact_mode else 38
	class_emblem.custom_minimum_size = Vector2(emb_sz, emb_sz)
	var full_tex := _load_portrait(str(prof.get("full_portrait", "")))
	if full_tex != null:
		full_body_portrait.texture = full_tex
	var accent_col: Color = prof.get("accent_color", GameData.COLOR_AMBER)
	full_body_caption.text = "%s · %s" % [str(prof["name"]).to_upper(), str(prof["trait_name"]).to_upper()]
	full_body_caption.add_theme_color_override("font_color", accent_col.lightened(0.15))
	full_body_card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(Color("#151210"), accent_col.darkened(0.15), 2, 3, 3))
	_update_full_body_visibility()

	_updating_affinity = true
	var aff_idx := _affinity_ids.find(inv.secondary_affinity)
	if aff_idx >= 0:
		affinity_option.select(aff_idx)
	_updating_affinity = false

	_updating_round_order = true
	for i in range(_round_order_presets.size()):
		var p: Array = _round_order_presets[i]
		if inv.attack_round_order.size() == 3 and str(p[0]) == inv.attack_round_order[0] and str(p[1]) == inv.attack_round_order[1] and str(p[2]) == inv.attack_round_order[2]:
			round_order_option.select(i)
			break
	_updating_round_order = false

	_rebuild_troops_summary(food_used, food_cap, total_power)
	_rebuild_my_regions_overview()
	_rebuild_archetype_gallery(inv.profile_id)
	_rebuild_summon_altar(food_cap)
	_rebuild_formation_lines()
	_rebuild_incursions()
	_rebuild_rituals()


func _rebuild_troops_summary(food_used: int, food_cap: int, total_power: int) -> void:
	var inv := GameState.invocator
	var unit_count := inv.summons.size()
	var over := food_used > food_cap
	troops_cap_header.text = "MIS TROPAS (EJÉRCITO DE ASALTO) · %d uds · Capacidad %d/%d Alimento · Poder %d%s" % [
		unit_count, food_used, food_cap, total_power, " [⚠ SOBRECAPACIDAD]" if over else ""
	]
	troops_cap_header.add_theme_color_override(
		"font_color",
		GameData.COLOR_BLOOD.lightened(0.28) if over else GameData.COLOR_AMBER
	)

	for child in troops_type_grid.get_children():
		child.queue_free()
	troops_type_grid.columns = 1 if _compact_mode else 2

	var counts_by_arch: Dictionary = {}
	var hp_sum_by_arch: Dictionary = {}
	for u in inv.summons:
		var aid := str(u.get("archetype_id", "base"))
		counts_by_arch[aid] = int(counts_by_arch.get(aid, 0)) + 1
		hp_sum_by_arch[aid] = float(hp_sum_by_arch.get(aid, 0.0)) + float(u.get("hp_ratio", 1.0))

	var display_ids: Array[String] = []
	for tid in GameData.get_profile_troop_order(inv.profile_id):
		display_ids.append(tid)
	for aid_k in counts_by_arch.keys():
		var aid_s := str(aid_k)
		if not display_ids.has(aid_s):
			display_ids.append(aid_s)

	for arch_id in display_ids:
		var arch: Dictionary = GameData.get_unit_def(arch_id)
		if arch.is_empty():
			continue
		var cnt := int(counts_by_arch.get(arch_id, 0))
		var avg_hp := int(round((float(hp_sum_by_arch.get(arch_id, 0.0)) / float(maxi(1, cnt))) * 100.0)) if cnt > 0 else 100
		var tier_s := str(arch.get("tier", "base"))
		var accent := GameData.COLOR_VOID if tier_s == "legendary" else (GameData.COLOR_AMBER if tier_s == "special" else (GameData.COLOR_SPECTRAL if cnt > 0 else ThemeFactory.INK_HARD))

		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(accent))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		tile.add_child(row)

		var icon := TextureRect.new()
		icon.texture = _load_portrait(str(arch.get("avatar_path", arch.get("portrait", ""))))
		icon.custom_minimum_size = Vector2(44, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)

		var top_lbl := Label.new()
		top_lbl.text = "%s ×%d · %s (%s)" % [str(arch["name"]), cnt, str(arch["role_label"]), str(arch.get("preferred_window", "R1-R4"))]
		top_lbl.add_theme_font_size_override("font_size", 13 if _compact_mode else 14)
		top_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER if cnt > 0 else GameData.COLOR_MUTED)
		top_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(top_lbl)

		var sub_lbl := Label.new()
		var stat_str := "SPD %d · DEF %d · PWR %d · EVA %d · MIT %d%% · INI %d" % [
			int(arch.get("speed", 4)),
			int(arch.get("defense", 5)),
			int(arch.get("power", 5)),
			int(arch.get("evasion", 3)),
			int(round(float(arch.get("mitigation", 0.0)) * 100.0)),
			int(arch.get("initiative", 3)),
		]
		sub_lbl.text = (
			"%s · Salud %d%%" % [stat_str, avg_hp]
			if cnt > 0
			else "%s · Alim %d · Esen %d" % [stat_str, int(arch.get("food_slots", 1)), int(arch.get("essence_cost", 0))]
		)
		sub_lbl.add_theme_font_size_override("font_size", 12)
		sub_lbl.add_theme_color_override("font_color", ThemeFactory.PARCHMENT_TEXT if cnt > 0 else GameData.COLOR_MUTED)
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(sub_lbl)

		troops_type_grid.add_child(tile)


func _rebuild_my_regions_overview() -> void:
	for child in my_regions_box.get_children():
		child.queue_free()

	var player_regs := GameState.map.get_player_regions()
	var total_garrison_units := 0
	for r in player_regs:
		var g: Dictionary = r.get("garrison", {})
		total_garrison_units += int(g.get("front", 0)) + int(g.get("ranged", 0)) + int(g.get("flank", 0)) + int(g.get("legendary", 0))

	my_regions_header.text = "MIS REGIONES Y GUARNICIONES (%d regiones · %d uds desplegadas)" % [player_regs.size(), total_garrison_units]
	my_regions_header.add_theme_color_override("font_color", GameData.COLOR_SPECTRAL.lightened(0.22))

	if player_regs.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No controlas ninguna región todavía. Selecciona una región neutral para refundar tu Base."
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		my_regions_box.add_child(empty_lbl)
		return

	for r in player_regs:
		var rid := str(r["id"])
		var is_base := (not GameState.clan.is_exiled() and rid == GameState.clan.base_region_id)
		var g: Dictionary = r.get("garrison", {})
		var uf := int(g.get("front", 0))
		var ur := int(g.get("ranged", 0))
		var ufl := int(g.get("flank", 0))
		var ul := int(g.get("legendary", 0))
		var utot := uf + ur + ufl + ul
		var pwr := GameState.get_region_power(r)
		var banners := GameState.map.get_sorted_siege_banners(r)
		var truce_c := int(r.get("truce_cycles", 0))
		var reinf_in := 0
		for rf in GameState.map.in_transit_reinforcements:
			if str(rf.get("target_region_id", "")) == rid and str(rf.get("clan_id", "")) == "clan_circulo_ceniza":
				var rfg: Dictionary = rf.get("garrison", {})
				reinf_in += int(rfg.get("front", 0)) + int(rfg.get("ranged", 0)) + int(rfg.get("flank", 0)) + int(rfg.get("legendary", 0))

		var card := PanelContainer.new()
		var accent := GameData.COLOR_BLOOD if not banners.is_empty() else (GameData.COLOR_AMBER if is_base else GameData.COLOR_SPECTRAL)
		card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(accent))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var tags := PackedStringArray()
		if is_base: tags.append("BASE")
		if truce_c > 0: tags.append("P%dc" % truce_c)
		if not banners.is_empty(): tags.append("¡ASEDIADA!")
		var title := Label.new()
		title.text = "%s%s — %d uds (Poder %d)" % [
			str(r["name"]),
			(" [" + " · ".join(tags) + "]") if not tags.is_empty() else "",
			utot,
			pwr,
		]
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.30) if not banners.is_empty() else (GameData.COLOR_AMBER if is_base else ThemeFactory.PARCHMENT_TEXT))
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)

		var detail := Label.new()
		var reinf_txt := (" · +%d en camino" % reinf_in) if reinf_in > 0 else ""
		detail.text = "Frente: %d · Dist.: %d · Flanco: %d%s · Fortif. Nv.%d%s" % [
			uf, ur, ufl, (" · Leg.: %d" % ul) if ul > 0 else "", int(r.get("fortification", 0)), reinf_txt
		]
		detail.add_theme_font_size_override("font_size", 12)
		detail.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(detail)

		var go_btn := Button.new()
		go_btn.text = "Ver"
		go_btn.custom_minimum_size = Vector2(56, 36)
		go_btn.tooltip_text = "Seleccionar %s en el mapa para ver sus rutas de refuerzo y ataque" % str(r["name"])
		ThemeFactory.style_accent_button(go_btn, ThemeFactory.CARD_BG, accent)
		go_btn.pressed.connect(func() -> void: GameState.select_region(rid))
		row.add_child(go_btn)

		my_regions_box.add_child(card)


func _rebuild_archetype_gallery(active_profile_id: String) -> void:
	for child in archetype_gallery_grid.get_children():
		child.queue_free()

	archetype_gallery_grid.columns = 3
	var thumb_sz := 52 if _compact_mode else 62

	for prof_id in GameData.INVOCATOR_PROFILE_ORDER:
		var prof: Dictionary = GameData.INVOCATOR_PROFILES[prof_id]
		var is_active := (prof_id == active_profile_id)
		var accent_col: Color = prof.get("accent_color", GameData.COLOR_AMBER)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 90 if _compact_mode else 102)
		btn.clip_text = true
		btn.tooltip_text = "%s (%s)\n%s" % [str(prof["name"]), str(prof["trait_name"]), str(prof["summary"])]
		var bg := accent_col.darkened(0.68) if is_active else ThemeFactory.INSET_BG
		var bd := accent_col.lightened(0.10) if is_active else ThemeFactory.INK_HARD
		ThemeFactory.style_accent_button(btn, bg, bd)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 3)
		btn.add_child(vb)

		var tex_r := TextureRect.new()
		var emblem_tex := _load_portrait(str(prof.get("emblem_path", "")))
		tex_r.texture = emblem_tex if emblem_tex != null else _load_portrait(str(prof.get("avatar_portrait", "")))
		tex_r.custom_minimum_size = Vector2(thumb_sz, thumb_sz)
		tex_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tex_r)

		var lbl := Label.new()
		var short_name := str(prof["short_label"]).split(" / ")[0]
		lbl.text = short_name
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 12 if _compact_mode else 14)
		lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER if is_active else ThemeFactory.PARCHMENT_TEXT)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lbl)

		var pid := str(prof_id)
		btn.pressed.connect(func() -> void: GameState.set_invocator_profile(pid))
		archetype_gallery_grid.add_child(btn)


func _rebuild_summon_altar(food_cap: int) -> void:
	for child in summon_grid.get_children():
		child.queue_free()

	var altar_ids := GameData.get_profile_troop_order(GameState.invocator.profile_id)
	for arch_id in altar_ids:
		var arch: Dictionary = GameData.get_unit_def(arch_id)
		var check := GameState.invocator.can_summon(arch_id, food_cap)
		var tier_s := str(arch.get("tier", "base"))

		var card := PanelContainer.new()
		var border_col := GameData.COLOR_VOID if tier_s == "legendary" else (GameData.COLOR_SPECTRAL if tier_s == "special" else ThemeFactory.INK_HARD)
		card.add_theme_stylebox_override("panel", ThemeFactory.make_card_style(ThemeFactory.CARD_BG, border_col, 2, 3, 3))

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 6)
		card.add_child(outer)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		outer.add_child(row)

		var tex_rect := TextureRect.new()
		tex_rect.texture = _load_portrait(str(arch.get("avatar_path", arch.get("portrait", ""))))
		tex_rect.custom_minimum_size = Vector2(48 if _compact_mode else 54, 48 if _compact_mode else 54)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tex_rect)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var title := Label.new()
		title.text = "%s (%s · Ventana %s)" % [str(arch["name"]), str(arch["role_label"]), str(arch.get("preferred_window", "R1-R4"))]
		title.add_theme_font_size_override("font_size", 14 if _compact_mode else 16)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)

		var stats_lbl := Label.new()
		stats_lbl.text = "SPD %d · DEF %d · PWR %d · EVA %d · MIT %d%% · INI %d" % [
			int(arch.get("speed", 4)),
			int(arch.get("defense", 5)),
			int(arch.get("power", 5)),
			int(arch.get("evasion", 3)),
			int(round(float(arch.get("mitigation", 0.0)) * 100.0)),
			int(arch.get("initiative", 3)),
		]
		stats_lbl.add_theme_font_size_override("font_size", 12 if _compact_mode else 13)
		stats_lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(stats_lbl)

		var costs := GameState.invocator.get_effective_summon_costs(arch_id)
		var cost := Label.new()
		cost.text = "Coste: %d Maná · %d Esencia · %d Alim · Vínculo %d+" % [
			int(costs["mana_cost"]), int(costs["essence_cost"]), int(costs["food_slots"]), int(costs["bond_req"])
		]
		cost.add_theme_font_size_override("font_size", 13)
		cost.add_theme_color_override("font_color", GameData.COLOR_VOID.lightened(0.25) if tier_s == "legendary" else GameData.COLOR_SPECTRAL)
		cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(cost)

		var hint := Label.new()
		hint.text = str(arch.get("description", arch.get("counter_hint", "")))
		hint.add_theme_font_size_override("font_size", 12)
		hint.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(hint)

		var btn := Button.new()
		btn.text = "Invocar (%s)" % str(arch["role_label"]) if _compact_mode else "Invocar"
		btn.custom_minimum_size = Vector2(0, 44) if _compact_mode else Vector2(92, 42)
		btn.disabled = not bool(check["ok"])
		btn.tooltip_text = str(check["reason"]) if not bool(check["ok"]) else "Invocar en su línea óptima"
		if bool(check["ok"]):
			var btn_col := GameData.COLOR_VOID.darkened(0.22) if tier_s == "legendary" else (GameData.COLOR_AMBER.darkened(0.28) if tier_s == "special" else GameData.COLOR_SPECTRAL.darkened(0.32))
			ThemeFactory.style_accent_button(btn, btn_col)
		var cid := str(arch_id)
		btn.pressed.connect(func() -> void: GameState.summon_creature(cid))

		# En móvil el botón va a ancho completo debajo para no aplastar el texto
		if _compact_mode:
			outer.add_child(btn)
		else:
			row.add_child(btn)

		summon_grid.add_child(card)


func _rebuild_formation_lines() -> void:
	for child in formation_box.get_children():
		child.queue_free()

	for line in GameData.LINES:
		var line_card := PanelContainer.new()
		line_card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(GameData.COLOR_AMBER))
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		line_card.add_child(vbox)

		var units := GameState.invocator.get_units_in_line(line)
		var pwr := int(round(GameState.invocator.get_line_base_power(line)))

		var header := Label.new()
		header.text = "%s — %d uds · Poder efectivo %d" % [str(GameData.LINE_NAMES[line]), units.size(), pwr]
		header.add_theme_font_size_override("font_size", 14 if _compact_mode else 16)
		header.add_theme_color_override("font_color", GameData.COLOR_AMBER)
		header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(header)

		if units.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "Sin criaturas asignadas en esta línea."
			empty_lbl.add_theme_font_size_override("font_size", 14)
			empty_lbl.add_theme_color_override("font_color", GameData.COLOR_MUTED)
			empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vbox.add_child(empty_lbl)
		else:
			for unit in units:
				vbox.add_child(_create_unit_row(unit, line))

		formation_box.add_child(line_card)


func _create_unit_row(unit: Dictionary, current_line: String) -> Control:
	var uid := int(unit["uid"])
	var arch: Dictionary = GameData.get_unit_def(str(unit["archetype_id"]))
	var hp_pct := int(round(float(unit.get("hp_ratio", 1.0)) * 100.0))
	var pref := str(arch.get("preferred_line", "any"))
	var off_line := (pref != "any" and pref != current_line)

	var avatar := TextureRect.new()
	avatar.texture = _load_portrait(str(arch.get("avatar_path", arch.get("portrait", ""))))
	avatar.custom_minimum_size = Vector2(32, 32)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = "%s (%d%%)%s" % [
		str(arch["name"]),
		hp_pct,
		" [Fuera de línea -20%]" if off_line else "",
	]
	lbl.add_theme_font_size_override("font_size", 14)
	if off_line:
		lbl.add_theme_color_override("font_color", GameData.COLOR_AMBER)
	elif hp_pct < 60:
		lbl.add_theme_color_override("font_color", GameData.COLOR_BLOOD.lightened(0.28))

	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 6)

	var btn_sz := Vector2(44, 42) if _compact_mode else Vector2(36, 36)
	var line_tags := {"front": "F", "ranged": "D", "flank": "Fl"}
	for target_line in GameData.LINES:
		var move_btn := Button.new()
		move_btn.text = str(line_tags[target_line])
		move_btn.custom_minimum_size = btn_sz
		move_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _compact_mode else Control.SIZE_SHRINK_END
		move_btn.disabled = (target_line == current_line)
		move_btn.tooltip_text = "Mover a %s" % str(GameData.LINE_SHORT_NAMES[target_line])
		move_btn.pressed.connect(func() -> void: GameState.assign_creature_line(uid, target_line))
		btn_box.add_child(move_btn)

	var dismiss_btn := Button.new()
	dismiss_btn.text = "×"
	dismiss_btn.custom_minimum_size = btn_sz
	dismiss_btn.tooltip_text = "Disolver criatura (recupera 40% Maná y libera Alimento)"
	dismiss_btn.pressed.connect(func() -> void: GameState.dismiss_creature(uid))
	btn_box.add_child(dismiss_btn)

	if _compact_mode:
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 4)
		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		top_r.add_child(avatar)
		top_r.add_child(lbl)
		stack.add_child(top_r)
		stack.add_child(btn_box)
		return stack

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(avatar)
	row.add_child(lbl)
	row.add_child(btn_box)
	return row


func _rebuild_incursions() -> void:
	for child in incursions_list.get_children():
		child.queue_free()

	var inc_sys := GameState.incursions
	var status_parts := PackedStringArray()
	if inc_sys.has_active_incursion():
		status_parts.append("En curso: %s (%d ciclo(s) restantes)." % [
			str(inc_sys.active_incursion["name"]), int(inc_sys.active_incursion["cycles_remaining"])
		])
	else:
		status_parts.append("Sin incursión activa. Envía a tu formación para obtener Esencia, recursos de clan y reliquias.")

	if not inc_sys.active_relics.is_empty():
		var rel_names := PackedStringArray()
		for rel in inc_sys.active_relics:
			rel_names.append("%s (+%d%% · %dc)" % [
				str(rel["name"]), int(round(float(rel["combat_bonus"]) * 100.0)), int(rel["cycles_remaining"])
			])
		status_parts.append("Reliquias activas: %s." % ", ".join(rel_names))

	incursion_status_label.text = "\n".join(status_parts)
	incursion_status_label.add_theme_color_override(
		"font_color",
		GameData.COLOR_AMBER if inc_sys.has_active_incursion() else GameData.COLOR_MUTED
	)

	for inc_id in GameData.INCURSION_ORDER:
		var cfg: Dictionary = GameData.INCURSIONS[inc_id]
		var check := inc_sys.can_launch(inc_id, GameState.invocator)
		var rew: Dictionary = cfg["rewards"]
		var rel: Dictionary = cfg["relic"]

		var card := PanelContainer.new()
		var accent := GameData.COLOR_BLOOD if inc_id == "abismo_nexo" else (GameData.COLOR_VOID if inc_id == "ruinas_velo" else GameData.COLOR_SPECTRAL)
		card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(accent))

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 6)
		card.add_child(outer)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		outer.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var title := Label.new()
		title.text = "%s [%s · %d ciclo(s)]" % [str(cfg["name"]), str(cfg["risk_label"]), int(cfg["cycles"])]
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", accent.lightened(0.22))
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)

		var cost := Label.new()
		cost.text = "Coste: %d AP · %d Maná · %d Esencia · Vínculo %d+ · Poder rec. %d" % [
			GameData.AP_COST_INCURSION, int(cfg["mana_cost"]), int(cfg["essence_cost"]), int(cfg["bond_req"]), int(cfg["recommended_power"])
		]
		cost.add_theme_font_size_override("font_size", 13)
		cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(cost)

		var loot := Label.new()
		loot.text = "Botín: +%d Esencia · Clan (+%d Alim, +%d Piedra, +%d Mad, +%d Oro) · %s" % [
			int(rew["essence"]), int(rew["food"]), int(rew["stone"]), int(rew["wood"]), int(rew["gold"]), str(rel["summary"])
		]
		loot.add_theme_font_size_override("font_size", 13)
		loot.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		loot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(loot)

		var has_ap := GameState.invocator.has_ap(GameData.AP_COST_INCURSION)
		var can_go := bool(check["ok"]) and has_ap
		var btn := Button.new()
		btn.text = ("Enviar Incursión (-%d AP)" % GameData.AP_COST_INCURSION) if _compact_mode else ("Enviar (-%d AP)" % GameData.AP_COST_INCURSION)
		btn.custom_minimum_size = Vector2(0, 42) if _compact_mode else Vector2(118, 40)
		btn.disabled = not can_go
		btn.tooltip_text = (
			str(check["reason"])
			if not bool(check["ok"])
			else ("Turnos (AP) insuficientes en este ciclo." if not has_ap else "Lanzar expedición de riesgo-recompensa")
		)
		if can_go:
			ThemeFactory.style_accent_button(btn, accent.darkened(0.28))
		btn.pressed.connect(func() -> void: GameState.launch_incursion(inc_id))

		if _compact_mode:
			outer.add_child(btn)
		else:
			row.add_child(btn)

		incursions_list.add_child(card)


func _rebuild_rituals() -> void:
	for child in rituals_list.get_children():
		child.queue_free()

	var rit_sys := GameState.rituals
	for rit_id in GameData.RITUAL_ORDER:
		var cfg: Dictionary = GameData.GLOBAL_RITUALS[rit_id]
		var active_rem := rit_sys.get_active_remaining(rit_id)
		var cd_rem := rit_sys.get_cooldown_remaining(rit_id)
		var check := rit_sys.can_activate(rit_id, GameState.invocator, GameState.clan)
		var c_cost: Dictionary = cfg["clan_cost"]

		var border := GameData.COLOR_VOID if active_rem > 0 else GameData.COLOR_STONE
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_inset_style(border))

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 6)
		card.add_child(outer)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		outer.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var state_tag := "ACTIVO (%dc)" % active_rem if active_rem > 0 else ("Recarga %dc" % cd_rem if cd_rem > 0 else "Disponible")
		var title := Label.new()
		title.text = "%s [%s · %s]" % [str(cfg["name"]), str(cfg["tag"]), state_tag]
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", GameData.COLOR_VOID.lightened(0.28) if active_rem > 0 else GameData.COLOR_AMBER)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)

		var eff_ess := rit_sys.get_effective_essence_cost(rit_id, GameState.invocator)
		var eff_dur := rit_sys.get_effective_duration(rit_id, GameState.invocator)
		var is_fav := str(GameState.invocator.get_profile().get("favored_ritual", "")) == rit_id
		var cost_parts := PackedStringArray(["%d Esencia%s" % [eff_ess, " (Afín)" if is_fav else ""]])
		if int(c_cost.get("stone", 0)) > 0:
			cost_parts.append("%d Piedra" % int(c_cost["stone"]))
		if int(c_cost.get("wood", 0)) > 0:
			cost_parts.append("%d Madera" % int(c_cost["wood"]))
		if int(c_cost.get("gold", 0)) > 0:
			cost_parts.append("%d Oro" % int(c_cost["gold"]))

		var cost := Label.new()
		cost.text = "Coste: %s · Duración %dc · Recarga %dc" % [" + ".join(cost_parts), eff_dur, int(cfg["cooldown"])]
		cost.add_theme_font_size_override("font_size", 13)
		cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(cost)

		var desc := Label.new()
		desc.text = str(cfg["effect_summary"])
		desc.add_theme_font_size_override("font_size", 13)
		desc.add_theme_color_override("font_color", GameData.COLOR_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc)

		var btn := Button.new()
		btn.text = "Activo" if active_rem > 0 else ("Recarga" if cd_rem > 0 else ("Activar Ritual" if _compact_mode else "Activar"))
		btn.custom_minimum_size = Vector2(0, 42) if _compact_mode else Vector2(88, 40)
		btn.disabled = not bool(check["ok"])
		btn.tooltip_text = str(check["reason"]) if not bool(check["ok"]) else "Activar ritual global"
		if bool(check["ok"]):
			ThemeFactory.style_accent_button(btn, GameData.COLOR_VOID.darkened(0.22))
		btn.pressed.connect(func() -> void: GameState.activate_ritual(rit_id))

		if _compact_mode:
			outer.add_child(btn)
		else:
			row.add_child(btn)

		rituals_list.add_child(card)
