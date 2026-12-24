class_name MapCanvas
extends Control
## Lienzo cartográfico continental de Zora (Estilo 2: cómic oscuro / grabado).
## - Celdas poligonales dinámicas (Voronoi recortado) con bordes compartidos y costa continental escalonada.
## - Biomas y macro-zonas con relieve xilográfico, tintado territorial por clan y fronteras de doble tinta.
## - Cauces fluviales con puentes, rutas comerciales expresivas y sellos octogonales grabados.
## - Cámara con pan/zoom (rueda, arrastre, gestos táctiles y controles UI) + LOD de etiquetas sin solapes.

signal region_clicked(region_id: String)
signal subzone_clicked(region_id: String, subzone_key: String)
signal camera_changed(zoom: float)
signal biome_focus_changed(biome_id: String, biome_name: String)

const ZORA_MAINLAND_HULL: Array[Vector2] = [
	Vector2(0.28, 0.04),   # Glaciar Noroeste
	Vector2(0.60, 0.04),   # Meseta Glacial Norte
	Vector2(0.80, 0.08),   # Cumbres Heladas Noreste
	Vector2(0.94, 0.19),   # Fiordo Noreste
	Vector2(0.955, 0.52),  # Cabo Boscoso Oriental
	Vector2(0.925, 0.86),  # Borde Sureste del Desierto
	Vector2(0.82, 0.998),  # Borde Sur-Este Desierto
	Vector2(0.39, 0.998),  # Borde Sur-Oeste Desierto
	Vector2(0.26, 0.75),   # Costa Suroeste / Estuario
	Vector2(0.255, 0.44),  # Costa de Desembarco Oeste
]

const MIN_ZOOM := 0.90
const MAX_ZOOM := 3.20
const DETAIL_LOD_ZOOM := 1.35

const MAX_NODE_RADIUS_PC := 17.5
const MAX_NODE_RADIUS_COMPACT := 14.5
const MIN_NODE_RADIUS := 10.5

var _hovered_id: String = ""
var _hovered_subzone_key: String = ""
var _selected_subzone_key: String = ""

# Cámara interactiva (pan en píxeles de pantalla alrededor del centro seguro, zoom >= 0.9)
var _cam_zoom: float = 1.0
var _cam_pan: Vector2 = Vector2.ZERO
var _focused_biome_id: String = ""
var _focused_biome_name: String = ""
var _is_pointer_down: bool = false
var _is_dragging: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_last_pos: Vector2 = Vector2.ZERO
var _touch_points: Dictionary = {}
var _pinch_last_dist: float = 0.0

# Caché geométrico de polígonos en espacio de mundo (solo se recalcula si cambian regiones/posiciones)
var _poly_cache_sig: String = ""
var _world_cells: Dictionary = {}
var _world_cell_edge_neighbors: Dictionary = {}

var _parchment_shader: Shader = preload("res://art/map/engraved_parchment.gdshader")
var _watercolor_shader: Shader = preload("res://art/map/territory_watercolor.gdshader")
var _fog_shader: Shader = preload("res://art/map/organic_fog.gdshader")
var _relief_tex: Texture2D = preload("res://art/map/zora_base_map.jpg")
var _backdrop_rect: ColorRect = null
var _backdrop_mat: ShaderMaterial = null
var _tint_layer: Control = null
var _tint_mat: ShaderMaterial = null
var _fog_layer: ColorRect = null
var _fog_mat: ShaderMaterial = null
var _fog_top_layer: Control = null

var _compass_tex: Texture2D = preload("res://art/map/compass_rose.svg")
var _icon_base: Texture2D = preload("res://art/ui/icon_base.svg")
var _icon_food: Texture2D = preload("res://art/ui/icon_food.svg")
var _icon_stone: Texture2D = preload("res://art/ui/icon_stone.svg")
var _icon_wood: Texture2D = preload("res://art/ui/icon_wood.svg")
var _icon_gold: Texture2D = preload("res://art/ui/icon_gold.svg")
var _icon_essence: Texture2D = preload("res://art/ui/icon_essence.svg")
var show_all_labels_mode: bool = false


func set_show_all_labels(enabled: bool) -> void:
	if show_all_labels_mode == enabled:
		return
	show_all_labels_mode = enabled
	_request_redraw_all()


func set_selected_subzone(region_id: String, subzone_key: String) -> void:
	if _selected_subzone_key == subzone_key and GameState.selected_region_id == region_id:
		return
	_selected_subzone_key = subzone_key
	_request_redraw_all()


func get_selected_subzone_key() -> String:
	return _selected_subzone_key


func get_hovered_subzone_key() -> String:
	return _hovered_subzone_key


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_update_dynamic_min_size()
	_setup_parchment_backdrop()
	resized.connect(_on_resized)


func _on_resized() -> void:
	var compact := _is_compact()
	var legend_info := _build_legend_layout(get_theme_default_font(), compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	_clamp_pan(safe_rect)
	_sync_backdrop_shader()
	_request_redraw_all()


func _update_dynamic_min_size() -> void:
	var target := Vector2(260.0, 300.0)
	if custom_minimum_size != target and custom_minimum_size.y < 260.0:
		custom_minimum_size = target


func _setup_parchment_backdrop() -> void:
	if _backdrop_rect != null:
		return
	_backdrop_rect = ColorRect.new()
	_backdrop_rect.name = "ParchmentBackdrop"
	_backdrop_rect.show_behind_parent = true
	_backdrop_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop_rect.color = Color("#141B1E")

	if _parchment_shader != null:
		_backdrop_mat = ShaderMaterial.new()
		_backdrop_mat.shader = _parchment_shader
		if _relief_tex != null:
			_backdrop_mat.set_shader_parameter("relief_tex", _relief_tex)
			_backdrop_mat.set_shader_parameter("relief_enabled", 1.0)
		else:
			_backdrop_mat.set_shader_parameter("relief_enabled", 0.0)
		_backdrop_rect.material = _backdrop_mat

	add_child(_backdrop_rect)

	# Segunda capa detrás del lienzo principal: fusión acuarela/Soft-Light sobre el relieve base
	_tint_layer = Control.new()
	_tint_layer.name = "TerritoryTintLayer"
	_tint_layer.show_behind_parent = true
	_tint_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _watercolor_shader != null:
		_tint_mat = ShaderMaterial.new()
		_tint_mat.shader = _watercolor_shader
		if _relief_tex != null:
			_tint_mat.set_shader_parameter("relief_tex", _relief_tex)
			_tint_mat.set_shader_parameter("relief_enabled", 1.0)
		else:
			_tint_mat.set_shader_parameter("relief_enabled", 0.0)
		_tint_layer.material = _tint_mat
	_tint_layer.draw.connect(_on_tint_layer_draw)
	add_child(_tint_layer)

	# Tercera capa POR ENCIMA del mapa: niebla orgánica procedural con borde difuminado (sin cortes poligonales duros)
	_fog_layer = ColorRect.new()
	_fog_layer.name = "OrganicFogLayer"
	_fog_layer.show_behind_parent = false
	_fog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fog_layer.color = Color(0, 0, 0, 0)
	if _fog_shader != null:
		_fog_mat = ShaderMaterial.new()
		_fog_mat.shader = _fog_shader
		_fog_layer.material = _fog_mat
	add_child(_fog_layer)

	# Cuarta capa POR ENCIMA de la niebla: marcadores '?' centrados, rótulos de bioma en vista general y barra hover
	_fog_top_layer = Control.new()
	_fog_top_layer.name = "FogTopOverlay"
	_fog_top_layer.show_behind_parent = false
	_fog_top_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_top_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fog_top_layer.draw.connect(_on_fog_top_draw)
	add_child(_fog_top_layer)

	_sync_backdrop_shader()


func _sync_backdrop_shader() -> void:
	if _backdrop_mat == null and _tint_mat == null:
		return
	if _backdrop_mat != null:
		_backdrop_mat.set_shader_parameter("canvas_size", size)
		_backdrop_mat.set_shader_parameter("cam_zoom", _cam_zoom)
		_backdrop_mat.set_shader_parameter("cam_pan", _cam_pan)
	if GameState != null and GameState.map != null:
		var mb: Rect2 = GameState.map.get_map_bounds()
		if _backdrop_mat != null:
			_backdrop_mat.set_shader_parameter("bounds_offset", mb.position)
			_backdrop_mat.set_shader_parameter("bounds_scale", mb.size)

		var compact := _is_compact()
		var legend_info := _build_legend_layout(get_theme_default_font(), compact)
		var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
		# Alinea zora_base_map.jpg (1344x756 · 16:9) 1:1 con las coordenadas [0..1] de Zora e Isla Santuario
		var tl := _world_to_screen(Vector2(0.0, 0.0), mb, safe_rect)
		var br := _world_to_screen(Vector2(1.0, 1.0), mb, safe_rect)
		var r_sz := br - tl
		var relief_rect_v4 := Vector4(tl.x, tl.y, maxf(16.0, r_sz.x), maxf(16.0, r_sz.y))
		if _backdrop_mat != null:
			_backdrop_mat.set_shader_parameter("relief_screen_rect", relief_rect_v4)
		if _tint_mat != null:
			_tint_mat.set_shader_parameter("relief_screen_rect", relief_rect_v4)
		_sync_fog_shader(safe_rect, mb)


func _sync_fog_shader(safe_rect: Rect2, mb: Rect2) -> void:
	if _fog_layer == null or _fog_mat == null or GameState == null or GameState.map == null:
		return
	var positions := _compute_screen_positions(safe_rect)
	var disc_arr: Array[Vector4] = []
	var undisc_arr: Array[Vector4] = []
	var base_r := maxf(24.0, minf(safe_rect.size.x, safe_rect.size.y) * 0.085 * _cam_zoom)

	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not positions.has(rid):
			continue
		var p: Vector2 = positions[rid]
		var is_sanct := GameState.map.is_sanctuary_region(r)
		var disc := GameState.map.is_region_discovered(rid, "clan_circulo_ceniza")
		# Radio adaptativo al polígono real de la región para que celdas amplias (glaciar norte / desierto sur)
		# queden cubiertas al 100% por la niebla orgánica sin filtrar bordes descubiertos.
		var poly_reach := base_r
		if _world_cells.has(rid):
			var wpoly: PackedVector2Array = _world_cells[rid]
			var max_d := 0.0
			for wp in wpoly:
				var sp := _world_to_screen(wp, mb, safe_rect)
				max_d = maxf(max_d, p.distance_to(sp))
			if max_d > 10.0:
				poly_reach = maxf(base_r, max_d * 0.92)
		if disc:
			if disc_arr.size() < 80:
				var rad := maxf(base_r * (1.28 if is_sanct else 0.96), poly_reach * (0.95 if is_sanct else 0.72))
				disc_arr.append(Vector4(p.x, p.y, rad, 1.0))
		else:
			if undisc_arr.size() < 80:
				var urad := maxf(base_r * 1.48, poly_reach * 1.12)
				undisc_arr.append(Vector4(p.x, p.y, urad, 1.0))

	_fog_layer.visible = not undisc_arr.is_empty()
	_fog_mat.set_shader_parameter("canvas_size", size)
	_fog_mat.set_shader_parameter("cam_zoom", _cam_zoom)
	_fog_mat.set_shader_parameter("cam_pan", _cam_pan)
	_fog_mat.set_shader_parameter("disc_count", disc_arr.size())
	_fog_mat.set_shader_parameter("undisc_count", undisc_arr.size())
	while disc_arr.size() < 80:
		disc_arr.append(Vector4.ZERO)
	while undisc_arr.size() < 80:
		undisc_arr.append(Vector4.ZERO)
	_fog_mat.set_shader_parameter("disc_nodes", disc_arr)
	_fog_mat.set_shader_parameter("undisc_nodes", undisc_arr)


func _request_redraw_all() -> void:
	if _tint_layer != null:
		_tint_layer.queue_redraw()
	if _fog_top_layer != null:
		_fog_top_layer.queue_redraw()
	queue_redraw()


# ---------------------------------------------------------------------------
# API pública de cámara (pan / zoom / encuadre / foco)
# ---------------------------------------------------------------------------
func get_zoom() -> float:
	return _cam_zoom


func get_pan() -> Vector2:
	return _cam_pan


func is_detail_lod() -> bool:
	return _cam_zoom >= DETAIL_LOD_ZOOM


func set_camera(zoom: float, pan: Vector2) -> void:
	var compact := _is_compact()
	var legend_info := _build_legend_layout(get_theme_default_font(), compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	_cam_zoom = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
	_cam_pan = pan
	_clamp_pan(safe_rect)
	var cleared_focus := false
	if _cam_zoom < DETAIL_LOD_ZOOM and _focused_biome_id != "":
		_focused_biome_id = ""
		_focused_biome_name = ""
		_selected_subzone_key = ""
		cleared_focus = true
	_sync_backdrop_shader()
	camera_changed.emit(_cam_zoom)
	if cleared_focus:
		biome_focus_changed.emit("", "")
	_request_redraw_all()


func zoom_by(factor: float, pivot: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var compact := _is_compact()
	var legend_info := _build_legend_layout(get_theme_default_font(), compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	var center := safe_rect.get_center()
	var anchor := center if pivot.x < 0.0 else pivot
	var old_zoom := _cam_zoom
	var new_zoom := clampf(old_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if absf(new_zoom - old_zoom) < 0.001:
		return
	var rel := anchor - center
	_cam_pan = rel - (rel - _cam_pan) * (new_zoom / old_zoom)
	_cam_zoom = new_zoom
	_clamp_pan(safe_rect)
	var cleared_focus := false
	if _cam_zoom < DETAIL_LOD_ZOOM and _focused_biome_id != "":
		_focused_biome_id = ""
		_focused_biome_name = ""
		_selected_subzone_key = ""
		cleared_focus = true
	_sync_backdrop_shader()
	camera_changed.emit(_cam_zoom)
	if cleared_focus:
		biome_focus_changed.emit("", "")
	_request_redraw_all()


func reset_view() -> void:
	_cam_zoom = 1.0
	_cam_pan = Vector2.ZERO
	_focused_biome_id = ""
	_focused_biome_name = ""
	_selected_subzone_key = ""
	_hovered_subzone_key = ""
	_hovered_id = ""
	_sync_backdrop_shader()
	camera_changed.emit(_cam_zoom)
	biome_focus_changed.emit("", "")
	_request_redraw_all()


func is_biome_focused() -> bool:
	return _focused_biome_id != ""


func is_biome_detail_view() -> bool:
	## Vista detallada activa solo al enfocar un bioma o ampliar por encima de DETAIL_LOD_ZOOM.
	return _focused_biome_id != "" or is_detail_lod()


func get_detail_visible_region_ids() -> Dictionary:
	## Devuelve las regiones visibles en detalle: todas las del bioma enfocado + las regiones fronterizas
	## de biomas adyacentes descubiertas (para planificar y lanzar ataques entre biomas).
	var visible_ids: Dictionary = {}
	if GameState == null or GameState.map == null:
		return visible_ids
	if _focused_biome_id == "":
		for r in GameState.map.regions:
			var rid := str(r["id"])
			if GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
				visible_ids[rid] = true
		return visible_ids

	visible_ids[GameData.SANCTUARY_REGION_ID] = true
	if not GameState.clan.is_exiled():
		visible_ids[GameState.clan.base_region_id] = true

	var core_ids: Array[String] = []
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var bid := GameData.normalize_biome_id(str(r.get("biome", "plains")))
		var is_sanct := GameState.map.is_sanctuary_region(r)
		if _focused_biome_id == bid or (_focused_biome_id == "sanctuary" and is_sanct):
			visible_ids[rid] = true
			core_ids.append(rid)

	# Incluir regiones fronterizas de biomas adyacentes (descubiertas) para ataques entre biomas
	for cid in core_ids:
		var cr := GameState.map.get_region(cid)
		for nb in cr.get("neighbors", []):
			var nid := str(nb)
			if GameState.map.is_region_discovered(nid, "clan_circulo_ceniza"):
				visible_ids[nid] = true
	return visible_ids


func get_focused_biome_info() -> Dictionary:
	return {"id": _focused_biome_id, "name": _focused_biome_name}


func return_to_overview() -> void:
	reset_view()


func focus_biome_for_region(region_id: String) -> bool:
	## Zoom semántico por bioma: centra y amplía una zona DESCUBIERTA mostrando sus subzonas y control.
	## Respeta estrictamente el bloqueo de detalle en regiones no descubiertas (en niebla).
	var r := GameState.map.get_region(region_id)
	if r.is_empty():
		return false
	if not GameState.map.is_region_discovered(region_id, "clan_circulo_ceniza"):
		return false
	var target_z := 1.65 if _is_compact() else 1.85
	if GameState.map.is_sanctuary_region(r):
		_focused_biome_id = "sanctuary"
		_focused_biome_name = "Isla Santuario"
	else:
		_focused_biome_id = GameData.normalize_biome_id(str(r.get("biome", "plains")))
		_focused_biome_name = GameData.get_biome_display_name(_focused_biome_id)
	focus_region(region_id, maxf(_cam_zoom, target_z))
	biome_focus_changed.emit(_focused_biome_id, _focused_biome_name)
	return true


func focus_region(region_id: String, target_zoom: float = 1.85) -> void:
	var r := GameState.map.get_region(region_id)
	if r.is_empty():
		return
	var compact := _is_compact()
	var legend_info := _build_legend_layout(get_theme_default_font(), compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	var mb: Rect2 = GameState.map.get_map_bounds()
	var base_pt := _world_to_base_screen(r["pos"] as Vector2, mb, safe_rect)
	var center := safe_rect.get_center()
	_cam_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	_cam_pan = -(base_pt - center) * _cam_zoom
	_clamp_pan(safe_rect)
	_sync_backdrop_shader()
	camera_changed.emit(_cam_zoom)
	_request_redraw_all()


func get_territory_polygon_count() -> int:
	_ensure_territory_cache()
	return _world_cells.size()


func refresh() -> void:
	_ensure_territory_cache()
	_sync_backdrop_shader()
	_request_redraw_all()


func _is_compact() -> bool:
	return size.x < 480.0


func _get_safe_bounds(compact: bool, legend_h: float, is_exiled: bool) -> Rect2:
	var pad_x := maxf(24.0 if compact else 42.0, size.x * 0.055)
	var pad_top := (48.0 if is_exiled else 30.0) + (4.0 if not compact else 2.0)
	var pad_bottom := legend_h + (12.0 if compact else 16.0)
	var avail_w := maxf(60.0, size.x - pad_x * 2.0)
	var avail_h := maxf(60.0, size.y - pad_top - pad_bottom)

	# Preservar relación de aspecto natural de zora_base_map.jpg (1344x756 = 1.778) para alineación exacta
	const MAP_ASPECT := 1.778
	var fit_w := avail_w
	var fit_h := avail_w / MAP_ASPECT
	if fit_h > avail_h:
		fit_h = avail_h
		fit_w = avail_h * MAP_ASPECT
	var ox := pad_x + (avail_w - fit_w) * 0.5
	var oy := pad_top + (avail_h - fit_h) * 0.5
	return Rect2(Vector2(ox, oy), Vector2(fit_w, fit_h))


func _clamp_pan(safe_rect: Rect2) -> void:
	if _cam_zoom <= 1.02:
		var max_small := safe_rect.size * 0.10
		_cam_pan = Vector2(clampf(_cam_pan.x, -max_small.x, max_small.x), clampf(_cam_pan.y, -max_small.y, max_small.y))
		return
	var max_pan := safe_rect.size * (0.56 * (_cam_zoom - 0.85))
	_cam_pan = Vector2(clampf(_cam_pan.x, -max_pan.x, max_pan.x), clampf(_cam_pan.y, -max_pan.y, max_pan.y))


func _world_to_base_screen(p: Vector2, map_bounds: Rect2, safe_rect: Rect2) -> Vector2:
	var nx := (p.x - map_bounds.position.x) / maxf(0.001, map_bounds.size.x)
	var ny := (p.y - map_bounds.position.y) / maxf(0.001, map_bounds.size.y)
	return Vector2(
		safe_rect.position.x + nx * safe_rect.size.x,
		safe_rect.position.y + ny * safe_rect.size.y
	)


func _world_to_screen(p: Vector2, map_bounds: Rect2, safe_rect: Rect2) -> Vector2:
	var base_pt := _world_to_base_screen(p, map_bounds, safe_rect)
	var center := safe_rect.get_center()
	return center + (base_pt - center) * _cam_zoom + _cam_pan


func _compute_screen_positions(safe_rect: Rect2) -> Dictionary:
	var map_bounds: Rect2 = GameState.map.get_map_bounds()
	var positions: Dictionary = {}
	for r in GameState.map.regions:
		positions[str(r["id"])] = _world_to_screen(r["pos"] as Vector2, map_bounds, safe_rect)
	return positions


func _compute_adaptive_radius(positions: Dictionary, compact: bool) -> float:
	var max_r := (MAX_NODE_RADIUS_COMPACT if compact else MAX_NODE_RADIUS_PC) * clampf(0.88 + (_cam_zoom - 1.0) * 0.35, 0.85, 1.38)
	var ids := positions.keys()
	if ids.size() < 2:
		return max_r
	var min_dist := 99999.0
	for i in range(ids.size()):
		var pi: Vector2 = positions[ids[i]]
		for j in range(i + 1, ids.size()):
			var pj: Vector2 = positions[ids[j]]
			min_dist = minf(min_dist, pi.distance_to(pj))
	return clampf(min_dist * 0.25, MIN_NODE_RADIUS, max_r)


# ---------------------------------------------------------------------------
# Caché dinámico de celdas poligonales (Voronoi recortado con bordes compartidos)
# ---------------------------------------------------------------------------
func _ensure_territory_cache() -> void:
	if GameState == null or GameState.map == null:
		return
	var sig_parts := PackedStringArray()
	for r in GameState.map.regions:
		var p: Vector2 = r["pos"]
		sig_parts.append("%s:%.3f,%.3f" % [str(r["id"]), p.x, p.y])
	var sig := ";".join(sig_parts)
	if sig == _poly_cache_sig and not _world_cells.is_empty():
		return

	_poly_cache_sig = sig
	_world_cells.clear()
	_world_cell_edge_neighbors.clear()

	var regs := GameState.map.regions
	if regs.is_empty():
		return

	# Distancia mediana al vecino más cercano (usada para Isla Santuario y regiones dinámicas fuera del continente base)
	var nn_dists: Array[float] = []
	for i in range(regs.size()):
		var pi: Vector2 = regs[i]["pos"]
		var best := 999.0
		for j in range(regs.size()):
			if i == j:
				continue
			best = minf(best, pi.distance_to(regs[j]["pos"] as Vector2))
		if best < 900.0:
			nn_dists.append(best)
	nn_dists.sort()
	var med_d := nn_dists[nn_dists.size() / 2] if not nn_dists.is_empty() else 0.16
	var base_reach := clampf(med_d * 1.25, 0.115, 0.24)
	var hull_packed := PackedVector2Array(ZORA_MAINLAND_HULL)

	for i in range(regs.size()):
		var ra: Dictionary = regs[i]
		var a_id := str(ra["id"])
		var pa: Vector2 = ra["pos"]
		var a_is_sanct := GameState.map.is_sanctuary_region(ra)
		var in_mainland_hull := (not a_is_sanct) and Geometry2D.is_point_in_polygon(pa, hull_packed)

		var verts: Array[Vector2] = []
		var owners: Array[String] = []

		if in_mainland_hull:
			# Partición Voronoi EXACTA del contorno continental de Zora:
			# cubre el 100% del territorio continental sin huecos muertos ni solapes entre regiones.
			for hv in ZORA_MAINLAND_HULL:
				verts.append(hv)
				owners.append("")
		else:
			# Isla Santuario o regiones dinámicas añadidas fuera del contorno base [0..1]
			var is_port := bool(ra.get("is_port", false))
			var cell_reach := (0.098 if a_is_sanct else base_reach * (1.08 if is_port else 1.0))
			var sides := 16
			for s in range(sides):
				var ang := float(s) * (TAU / float(sides))
				var jag := 1.0 + (_hash_float(a_id + "_coast_" + str(s)) - 0.5) * (0.10 if a_is_sanct else 0.16)
				var rx := cell_reach * (0.95 if a_is_sanct else 1.0)
				var ry := cell_reach * (1.38 if a_is_sanct else 1.0)
				verts.append(pa + Vector2(cos(ang) * rx, sin(ang) * ry) * jag)
				owners.append("")

		# Recorte Voronoi exacto contra todas las regiones del mismo dominio (continente vs continente)
		for j in range(regs.size()):
			if i == j:
				continue
			var rb: Dictionary = regs[j]
			var b_is_sanct := GameState.map.is_sanctuary_region(rb)
			if a_is_sanct != b_is_sanct:
				continue
			var pb: Vector2 = rb["pos"]
			var dist := pa.distance_to(pb)
			if dist < 0.001:
				continue
			if not in_mainland_hull and dist > base_reach * 3.0:
				continue
			var mid := (pa + pb) * 0.5
			var n_in := (pa - pb) / dist
			var clipped := _clip_polygon_halfplane(verts, owners, mid, n_in, str(rb["id"]))
			verts = clipped["verts"]
			owners = clipped["owners"]
			if verts.size() < 3:
				break

		if verts.size() < 3:
			verts.clear()
			owners.clear()
			for s in range(8):
				var ang := float(s) * (TAU / 8.0)
				verts.append(pa + Vector2(cos(ang), sin(ang)) * 0.045)
				owners.append("")

		var packed_v := PackedVector2Array()
		var packed_o := PackedStringArray()
		for k in range(verts.size()):
			packed_v.append(verts[k])
			packed_o.append(owners[k])
		_world_cells[a_id] = packed_v
		_world_cell_edge_neighbors[a_id] = packed_o


func _clip_polygon_halfplane(
	verts: Array[Vector2],
	owners: Array[String],
	plane_pt: Vector2,
	plane_normal: Vector2,
	clipper_id: String
) -> Dictionary:
	var n := verts.size()
	var out_v: Array[Vector2] = []
	var out_o: Array[String] = []
	if n < 3:
		return {"verts": out_v, "owners": out_o}

	for i in range(n):
		var p0: Vector2 = verts[i]
		var p1: Vector2 = verts[(i + 1) % n]
		var e_own: String = owners[i]
		var d0 := (p0 - plane_pt).dot(plane_normal)
		var d1 := (p1 - plane_pt).dot(plane_normal)
		var in0 := d0 >= -0.00001
		var in1 := d1 >= -0.00001

		if in0 and in1:
			out_v.append(p0)
			out_o.append(e_own)
		elif in0 and not in1:
			var t := d0 / maxf(0.000001, d0 - d1)
			var ix := p0.lerp(p1, clampf(t, 0.0, 1.0))
			out_v.append(p0)
			out_o.append(e_own)
			out_v.append(ix)
			out_o.append(clipper_id)
		elif not in0 and in1:
			var t := d0 / minf(-0.000001, d0 - d1)
			var ix := p0.lerp(p1, clampf(t, 0.0, 1.0))
			out_v.append(ix)
			out_o.append(e_own)

	# Limpiar vértices duplicados degenerados manteniendo el propietario del segmento real
	var clean_v: Array[Vector2] = []
	var clean_o: Array[String] = []
	var m := out_v.size()
	for i in range(m):
		var cur := out_v[i]
		var nxt := out_v[(i + 1) % m]
		if cur.distance_to(nxt) > 0.0004:
			clean_v.append(cur)
			clean_o.append(out_o[i])
	return {"verts": clean_v, "owners": clean_o}


# ---------------------------------------------------------------------------
# Entrada de usuario (pan/zoom PC + móvil y selección por polígono/sello)
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event
		zoom_by(mg.factor, mg.position)
		accept_event()
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_touch_points[st.index] = st.position
		else:
			_touch_points.erase(st.index)
		if _touch_points.size() == 2:
			var pts := _touch_points.values()
			_pinch_last_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
		else:
			_pinch_last_dist = 0.0
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_touch_points[sd.index] = sd.position
		if _touch_points.size() == 2:
			var pts := _touch_points.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var dist := p0.distance_to(p1)
			if _pinch_last_dist > 8.0 and dist > 8.0:
				zoom_by(dist / _pinch_last_dist, (p0 + p1) * 0.5)
			_pinch_last_dist = dist
			accept_event()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.18, mb.position)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.0 / 1.18, mb.position)
			accept_event()
			return

		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_is_pointer_down = true
				_is_dragging = false
				_drag_start_pos = mb.position
				_drag_last_pos = mb.position
				if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
					var dbl_info := hit_test_subzone(mb.position)
					var dbl_hit := str(dbl_info.get("region_id", ""))
					if dbl_hit != "":
						var dbl_sk := str(dbl_info.get("subzone_key", ""))
						_selected_subzone_key = dbl_sk
						subzone_clicked.emit(dbl_hit, dbl_sk)
						region_clicked.emit(dbl_hit)
						focus_biome_for_region(dbl_hit)
						_is_pointer_down = false
						accept_event()
			else:
				var was_dragging := _is_dragging
				_is_pointer_down = false
				_is_dragging = false
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered_id != "" else Control.CURSOR_ARROW
				if mb.button_index == MOUSE_BUTTON_LEFT and not was_dragging:
					var hit_info := hit_test_subzone(mb.position)
					var hit := str(hit_info.get("region_id", ""))
					if hit != "":
						var hit_sk := str(hit_info.get("subzone_key", ""))
						_selected_subzone_key = hit_sk
						subzone_clicked.emit(hit, hit_sk)
						region_clicked.emit(hit)
						if GameState.map.is_region_discovered(hit, "clan_circulo_ceniza"):
							focus_biome_for_region(hit)
						_request_redraw_all()
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _is_pointer_down:
			var delta := mm.position - _drag_last_pos
			_drag_last_pos = mm.position
			if not _is_dragging and mm.position.distance_to(_drag_start_pos) > 6.0:
				_is_dragging = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			if _is_dragging:
				var compact := _is_compact()
				var legend_info := _build_legend_layout(get_theme_default_font(), compact)
				var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
				_cam_pan += delta
				_clamp_pan(safe_rect)
				_sync_backdrop_shader()
				_request_redraw_all()
				accept_event()
				return

		var prev_id := _hovered_id
		var prev_sk := _hovered_subzone_key
		var h_info := hit_test_subzone(mm.position)
		_hovered_id = str(h_info.get("region_id", ""))
		_hovered_subzone_key = str(h_info.get("subzone_key", ""))
		if prev_id != _hovered_id or prev_sk != _hovered_subzone_key:
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered_id != "" else Control.CURSOR_ARROW
			_request_redraw_all()


func hit_test_subzone(point: Vector2) -> Dictionary:
	## Hit-test exacto por polígono/sector de subzona (devuelve region_id, subzone_key, macro_region_id y subzone).
	_ensure_territory_cache()
	var compact := _is_compact()
	var font := get_theme_default_font()
	var legend_info := _build_legend_layout(font, compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	var positions := _compute_screen_positions(safe_rect)
	var mb: Rect2 = GameState.map.get_map_bounds()
	var screen_cells := _build_screen_cells(mb, safe_rect)

	# 1) Probar cada polígono/sector real de subzona primero para detectar exactamente el trozo clicado/apuntado
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not screen_cells.has(rid) or not positions.has(rid):
			continue
		var poly: PackedVector2Array = screen_cells[rid]
		if poly.size() < 3 or not Geometry2D.is_point_in_polygon(point, poly):
			continue
		var sectors := _get_region_subzone_sectors(r, poly, positions[rid] as Vector2)
		for sec in sectors:
			var spoly: PackedVector2Array = sec["poly"]
			if spoly.size() >= 3 and Geometry2D.is_point_in_polygon(point, spoly):
				return {
					"region_id": rid,
					"macro_region_id": str(sec["macro_region_id"]),
					"subzone_key": str(sec["subzone_key"]),
					"subzone": sec["subzone"],
					"centroid": sec["centroid"],
				}
		if not sectors.is_empty():
			# Si el cursor cayó exactamente sobre una arista interna o el centro exacto del sello, elegir el sector más cercano
			var best_sec: Dictionary = sectors[0]
			var best_d := 999999.0
			for sec in sectors:
				var d := point.distance_to(sec["centroid"] as Vector2)
				if d < best_d:
					best_d = d
					best_sec = sec
			return {
				"region_id": rid,
				"macro_region_id": str(best_sec["macro_region_id"]),
				"subzone_key": str(best_sec["subzone_key"]),
				"subzone": best_sec["subzone"],
				"centroid": best_sec["centroid"],
			}
		return {"region_id": rid, "macro_region_id": str(r.get("macro_region_id", "")), "subzone_key": "", "subzone": {}, "centroid": positions[rid]}

	# 2) Respaldo si el clic roza el borde exterior de un sello de región
	var radius := _compute_adaptive_radius(positions, compact) + 6.0
	var best_id := ""
	var best_dist := radius
	for rid in positions.keys():
		var d := point.distance_to(positions[rid] as Vector2)
		if d <= best_dist:
			best_dist = d
			best_id = str(rid)
	if best_id != "":
		var r_hit := GameState.map.get_region(best_id)
		var fallback_sk := ""
		if not r_hit.is_empty() and screen_cells.has(best_id):
			var secs := _get_region_subzone_sectors(r_hit, screen_cells[best_id] as PackedVector2Array, positions[best_id] as Vector2)
			if not secs.is_empty():
				fallback_sk = str(secs[0]["subzone_key"])
		return {"region_id": best_id, "macro_region_id": str(r_hit.get("macro_region_id", "")), "subzone_key": fallback_sk, "subzone": {}, "centroid": positions[best_id]}

	return {"region_id": "", "macro_region_id": "", "subzone_key": "", "subzone": {}, "centroid": Vector2.ZERO}


func _hit_test(point: Vector2) -> String:
	return str(hit_test_subzone(point).get("region_id", ""))


func get_subzone_screen_sectors() -> Array[Dictionary]:
	## Expone todos los sectores poligonales de subzonas en coordenadas actuales de pantalla (útil para UI y tests).
	_ensure_territory_cache()
	var compact := _is_compact()
	var font := get_theme_default_font()
	var legend_info := _build_legend_layout(font, compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), GameState.clan.is_exiled())
	var positions := _compute_screen_positions(safe_rect)
	var mb: Rect2 = GameState.map.get_map_bounds()
	var screen_cells := _build_screen_cells(mb, safe_rect)
	var all_secs: Array[Dictionary] = []
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not screen_cells.has(rid) or not positions.has(rid):
			continue
		for sec in _get_region_subzone_sectors(r, screen_cells[rid] as PackedVector2Array, positions[rid] as Vector2):
			all_secs.append(sec)
	return all_secs


func _clip_convex_poly_halfplane(poly: PackedVector2Array, plane_pt: Vector2, plane_normal: Vector2) -> PackedVector2Array:
	var n := poly.size()
	if n < 3:
		return PackedVector2Array()
	var out := PackedVector2Array()
	for i in range(n):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		var d0 := (p0 - plane_pt).dot(plane_normal)
		var d1 := (p1 - plane_pt).dot(plane_normal)
		var in0 := d0 >= -0.001
		var in1 := d1 >= -0.001
		if in0 and in1:
			out.append(p0)
		elif in0 and not in1:
			var t := clampf(d0 / maxf(0.0001, d0 - d1), 0.0, 1.0)
			out.append(p0)
			out.append(p0.lerp(p1, t))
		elif not in0 and in1:
			var t := clampf(d0 / minf(-0.0001, d0 - d1), 0.0, 1.0)
			out.append(p0.lerp(p1, t))
	var clean := PackedVector2Array()
	for i in range(out.size()):
		var cur := out[i]
		var nxt := out[(i + 1) % out.size()]
		if cur.distance_to(nxt) > 0.4:
			clean.append(cur)
	return clean


func _get_region_subzone_sectors(r: Dictionary, poly: PackedVector2Array, center: Vector2) -> Array[Dictionary]:
	## Divide geométricamente el polígono convexo de la región en sectores reales (1, 2 o 3 sub-polígonos exactos)
	## correspondientes a cada subzona táctica de su Macro-Región.
	var rid := str(r["id"])
	var mr := GameState.map.get_macro_region_for_region(rid)
	if mr.is_empty() or poly.size() < 3:
		return []
	var mr_id := str(mr["id"])
	var subs: Dictionary = mr.get("subzones", {})
	var sorted_keys: Array = subs.keys()
	sorted_keys.sort()

	var local_subs: Array[Dictionary] = []
	for sk_raw in sorted_keys:
		var sk := str(sk_raw)
		var sub: Dictionary = subs[sk]
		if str(sub.get("region_id", "")) == rid:
			var sc := sub.duplicate(true)
			sc["key"] = sk
			local_subs.append(sc)

	# Si una región secundaria comparte la subzona de su Macro-Región (p.ej. bahia_salina -> subzone_a)
	if local_subs.is_empty() and not sorted_keys.is_empty():
		var first_k := str(sorted_keys[0])
		var first_sub: Dictionary = (subs[first_k] as Dictionary).duplicate(true)
		first_sub["key"] = first_k
		local_subs.append(first_sub)

	var out: Array[Dictionary] = []
	var count := local_subs.size()
	if count == 1:
		var sub0: Dictionary = local_subs[0]
		out.append({
			"region_id": rid,
			"macro_region_id": mr_id,
			"subzone_key": str(sub0["key"]),
			"subzone": sub0,
			"poly": poly,
			"centroid": _compute_polygon_centroid(poly),
			"is_split": false,
		})
		return out

	var base_ang := MapSystem.get_subzone_base_angle(rid)
	if count == 2:
		var n0 := Vector2(-sin(base_ang), cos(base_ang))
		var normals: Array[Vector2] = [n0, -n0]
		for k in range(2):
			var spoly := _clip_convex_poly_halfplane(poly, center, normals[k])
			if spoly.size() >= 3:
				out.append({
					"region_id": rid,
					"macro_region_id": mr_id,
					"subzone_key": str(local_subs[k]["key"]),
					"subzone": local_subs[k],
					"poly": spoly,
					"centroid": _compute_polygon_centroid(spoly),
					"is_split": true,
				})
	else:
		var step := TAU / float(count)
		for k in range(count):
			var a0 := base_ang + float(k) * step
			var a1 := a0 + step
			var n1 := Vector2(-sin(a0), cos(a0))
			var n2 := Vector2(sin(a1), -cos(a1))
			var spoly := _clip_convex_poly_halfplane(poly, center, n1)
			spoly = _clip_convex_poly_halfplane(spoly, center, n2)
			if spoly.size() >= 3:
				out.append({
					"region_id": rid,
					"macro_region_id": mr_id,
					"subzone_key": str(local_subs[k]["key"]),
					"subzone": local_subs[k],
					"poly": spoly,
					"centroid": _compute_polygon_centroid(spoly),
					"is_split": true,
				})
	return out


func _transform_polygon(wpoly: PackedVector2Array, mb: Rect2, safe_rect: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(wpoly.size())
	for i in range(wpoly.size()):
		out[i] = _world_to_screen(wpoly[i], mb, safe_rect)
	return out


func _get_dominant_specialty(region: Dictionary) -> String:
	var prod := str(region.get("produces_trade_resource", ""))
	if prod != "":
		return prod
	var terrain := str(region.get("terrain", "")).to_lower()
	if terrain.contains("comercial") or terrain.contains("fluvial") or terrain.contains("caravana"):
		return "trade"
	var y: Dictionary = region.get("yields", {})
	var best_key := "food"
	var best_val := -1
	var keys: Array[String] = ["food", "stone", "wood", "essence"]
	for k in keys:
		var v := int(y.get(k, 0))
		if v > best_val:
			best_val = v
			best_key = k
	return best_key


func _get_specialty_icon(spec: String) -> Texture2D:
	match spec:
		"food": return _icon_food
		"stone": return _icon_stone
		"wood": return _icon_wood
		"trade": return _icon_gold
		"essence": return _icon_essence
		_: return _icon_food


func _get_specialty_color(spec: String) -> Color:
	match spec:
		"food": return GameData.COLOR_FOOD
		"stone": return GameData.COLOR_STONE
		"wood": return GameData.COLOR_WOOD
		"trade": return GameData.COLOR_AMBER
		"essence": return GameData.COLOR_VOID
		_: return GameData.COLOR_MUTED


func _build_region_label_lines(region: Dictionary, is_clan_base: bool, font: Font, font_px: int, max_w: float) -> PackedStringArray:
	var name_str := str(region["name"]).strip_edges()
	var truce := int(region.get("truce_cycles", 0))
	var fort := int(region.get("fortification", 0))
	var contested := bool(region.get("contested", false)) or bool(region.get("under_attack", false))

	var tag := ""
	if is_clan_base:
		tag = "[B·%d%%]" % GameState.clan.base_integrity if not GameState.clan.is_settling() else "[ASENT.%d]" % GameState.clan.settlement_cycles_remaining
	elif truce > 0:
		tag = "[T:%d]" % truce
	elif contested:
		tag = "[!]"
	elif fort > 0:
		tag = "[F%d]" % fort

	var full := (name_str + " " + tag).strip_edges() if tag != "" else name_str
	if font == null or font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x <= max_w:
		return PackedStringArray([full])

	var tokens := full.split(" ", false)
	if tokens.size() <= 1:
		return PackedStringArray([full])

	var best_split := 1
	var best_max_line := 99999.0
	for i in range(1, tokens.size()):
		var l1 := " ".join(tokens.slice(0, i))
		var l2 := " ".join(tokens.slice(i, tokens.size()))
		var w1 := font.get_string_size(l1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var w2 := font.get_string_size(l2, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var worst := maxf(w1, w2)
		if worst < best_max_line:
			best_max_line = worst
			best_split = i

	return PackedStringArray([
		" ".join(tokens.slice(0, best_split)),
		" ".join(tokens.slice(best_split, tokens.size())),
	])


func _get_label_priority(r: Dictionary, is_exiled: bool) -> int:
	var rid := str(r["id"])
	if rid == GameState.selected_region_id:
		return 1000
	if rid == _hovered_id:
		return 950
	if not is_exiled and rid == GameState.clan.base_region_id:
		return 900
	if bool(r.get("under_attack", false)):
		return 820
	if bool(r.get("contested", false)):
		return 760
	if str(r.get("produces_trade_resource", "")) != "":
		return 640
	if str(r.get("owner", "")) == GameData.OWNER_PLAYER:
		return 580
	if bool(r.get("is_port", false)):
		return 500
	if int(r.get("fortification", 0)) >= 2:
		return 460
	return 200


func compute_label_layouts(font: Font = null, force_all: bool = false) -> Array[Dictionary]:
	## Solver determinista con LOD de etiquetas sin solapes ni recortes:
	## - Vista general (_cam_zoom < DETAIL_LOD_ZOOM): prioriza región seleccionada, Base, disputas y nodos clave.
	## - Vista detallada (_cam_zoom >= DETAIL_LOD_ZOOM o force_all): muestra todas las regiones visibles con nombres completos.
	var use_font := font if font != null else get_theme_default_font()
	var compact := _is_compact()
	var is_exiled := GameState.clan.is_exiled()
	var legend_info := _build_legend_layout(use_font, compact)
	var legend_h := float(legend_info["strip_h"])
	var safe_rect := _get_safe_bounds(compact, legend_h, is_exiled)
	var positions := _compute_screen_positions(safe_rect)
	var radius := _compute_adaptive_radius(positions, compact)

	var label_area := Rect2(
		Vector2(10.0, 52.0 if is_exiled else 30.0),
		Vector2(maxf(40.0, size.x - 20.0), maxf(40.0, size.y - (52.0 if is_exiled else 30.0) - legend_h - 8.0))
	)
	var reserved_rects: Array[Rect2] = []
	if size.x > 250.0:
		var c_size := 34.0 if compact else 44.0
		reserved_rects.append(Rect2(Vector2(size.x - c_size - 16.0, 6.0), Vector2(c_size + 10.0, c_size + 10.0)))

	var detail_mode := force_all or is_detail_lod()
	var visible_margin := label_area.grow(6.0)
	var candidates_regs: Array[Dictionary] = []

	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not positions.has(rid):
			continue
		# Ocultación estricta bajo niebla: no etiquetar regiones no descubiertas
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var p: Vector2 = positions[rid]
		# En zoom detallado, mostrar solo regiones visibles dentro del encuadre (más la seleccionada)
		if not force_all and not visible_margin.has_point(p) and rid != GameState.selected_region_id:
			continue
		candidates_regs.append(r)

	candidates_regs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := _get_label_priority(a, is_exiled)
		var pb := _get_label_priority(b, is_exiled)
		if pa != pb:
			return pa > pb
		var pos_a: Vector2 = positions[str(a["id"])]
		var pos_b: Vector2 = positions[str(b["id"])]
		var edge_a := minf(minf(pos_a.x, size.x - pos_a.x), minf(pos_a.y, size.y - pos_a.y))
		var edge_b := minf(minf(pos_b.x, size.x - pos_b.x), minf(pos_b.y, size.y - pos_b.y))
		if absf(edge_a - edge_b) > 2.0:
			return edge_a < edge_b
		return str(a["id"]) < str(b["id"])
	)

	# LOD en vista general: prioriza selección, Base, disputas y nodos clave sin cubrir sellos
	var ordered: Array[Dictionary] = candidates_regs
	if not detail_mode and candidates_regs.size() > 10:
		var cap := 5 if compact else (10 if size.x >= 880.0 else 8)
		ordered = []
		for r in candidates_regs:
			var prio := _get_label_priority(r, is_exiled)
			if ordered.size() < cap or prio >= 900:
				ordered.append(r)

	var placed_rects: Array[Rect2] = []
	var layouts: Array[Dictionary] = []
	var font_px := 11 if compact else 12
	var max_label_w := 98.0 if compact else 144.0
	var line_h := float(font_px) + 3.0
	var clearance := radius + (6.5 if compact else 8.0)
	var node_obs_r := radius + (4.5 if compact else 5.5)

	for r in ordered:
		var rid := str(r["id"])
		var center: Vector2 = positions[rid]
		var is_base := (not is_exiled and rid == GameState.clan.base_region_id)
		var lines := _build_region_label_lines(r, is_base, use_font, font_px, max_label_w)

		var box_w := 44.0
		if use_font != null:
			var max_lw := 0.0
			for ln in lines:
				max_lw = maxf(max_lw, use_font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x)
			box_w = max_lw + 10.0
		var box_h := float(lines.size()) * line_h + 6.0

		var candidates: Array[Dictionary] = [
			{"pos": Vector2(center.x - box_w * 0.5, center.y + clearance), "bias": 0.0, "leader": false},
			{"pos": Vector2(center.x - box_w * 0.5, center.y - clearance - box_h), "bias": 2.0, "leader": false},
			{"pos": Vector2(center.x + clearance + 3.0, center.y - box_h * 0.5), "bias": 5.0, "leader": true},
			{"pos": Vector2(center.x - clearance - 3.0 - box_w, center.y - box_h * 0.5), "bias": 5.0, "leader": true},
			{"pos": Vector2(center.x + clearance * 0.55, center.y + clearance * 0.72), "bias": 9.0, "leader": true},
			{"pos": Vector2(center.x - clearance * 0.55 - box_w, center.y + clearance * 0.72), "bias": 9.0, "leader": true},
			{"pos": Vector2(center.x + clearance * 0.55, center.y - clearance * 0.72 - box_h), "bias": 10.0, "leader": true},
			{"pos": Vector2(center.x - clearance * 0.55 - box_w, center.y - clearance * 0.72 - box_h), "bias": 10.0, "leader": true},
			{"pos": Vector2(center.x - box_w * 0.5, center.y + clearance + box_h + 5.0), "bias": 18.0, "leader": true},
			{"pos": Vector2(center.x - box_w * 0.5, center.y - clearance - box_h * 2.0 - 5.0), "bias": 18.0, "leader": true},
		]

		var best_rect := Rect2(candidates[0]["pos"], Vector2(box_w, box_h))
		var best_score := 9999999.0
		var best_leader := false

		for cand in candidates:
			var raw_pos: Vector2 = cand["pos"]
			var clamped_x := clampf(raw_pos.x, label_area.position.x, maxf(label_area.position.x, label_area.end.x - box_w))
			var clamped_y := clampf(raw_pos.y, label_area.position.y, maxf(label_area.position.y, label_area.end.y - box_h))
			var cr := Rect2(Vector2(clamped_x, clamped_y), Vector2(box_w, box_h))
			var shift_pen := raw_pos.distance_to(cr.position) * 0.65
			var score := float(cand["bias"]) + shift_pen + _score_label_rect(cr, placed_rects, reserved_rects, positions, node_obs_r)
			if score < best_score:
				best_score = score
				best_rect = cr
				best_leader = bool(cand["leader"]) or shift_pen > 8.0

		if _has_rect_overlap(best_rect, placed_rects) or (not detail_mode and _has_node_overlap(best_rect, positions, node_obs_r)):
			var extra_positions: Array[Vector2] = []
			for o in placed_rects:
				if best_rect.intersection(o).size.x > 0.5 and best_rect.intersection(o).size.y > 0.5:
					extra_positions.append(Vector2(best_rect.position.x, o.position.y - box_h - 3.0))
					extra_positions.append(Vector2(best_rect.position.x, o.end.y + 3.0))
					extra_positions.append(Vector2(o.end.x + 3.0, best_rect.position.y))
					extra_positions.append(Vector2(o.position.x - box_w - 3.0, best_rect.position.y))
			var step_xs: Array[float] = [-box_w, -box_w * 0.55, 0.0, box_w * 0.55, box_w]
			var step_ys: Array[float] = [-(box_h + 5.0) * 2.0, -(box_h + 5.0), 0.0, box_h + 5.0, (box_h + 5.0) * 2.0]
			for sx in step_xs:
				for sy in step_ys:
					if sx == 0.0 and sy == 0.0:
						continue
					extra_positions.append(Vector2(best_rect.position.x + sx, best_rect.position.y + sy))

			for raw_np in extra_positions:
				var np := Vector2(
					clampf(raw_np.x, label_area.position.x, maxf(label_area.position.x, label_area.end.x - box_w)),
					clampf(raw_np.y, label_area.position.y, maxf(label_area.position.y, label_area.end.y - box_h))
				)
				var nr := Rect2(np, best_rect.size)
				var dist_pen := center.distance_to(nr.get_center()) * 0.25
				var ns := 22.0 + dist_pen + _score_label_rect(nr, placed_rects, reserved_rects, positions, node_obs_r)
				if ns < best_score:
					best_score = ns
					best_rect = nr
					best_leader = true

		if _has_rect_overlap(best_rect, placed_rects) or (not detail_mode and _has_node_overlap(best_rect, positions, node_obs_r)):
			var gx_max := maxf(label_area.position.x, label_area.end.x - box_w)
			var gy_max := maxf(label_area.position.y, label_area.end.y - box_h)
			var gy := label_area.position.y
			while gy <= gy_max + 0.1:
				var gx := label_area.position.x
				while gx <= gx_max + 0.1:
					var nr := Rect2(Vector2(minf(gx, gx_max), minf(gy, gy_max)), best_rect.size)
					var dist_pen := center.distance_to(nr.get_center()) * 0.45
					var ns := 40.0 + dist_pen + _score_label_rect(nr, placed_rects, reserved_rects, positions, node_obs_r)
					if ns < best_score:
						best_score = ns
						best_rect = nr
						best_leader = true
					gx += 16.0
				gy += 11.0

		# En vista general (Zoom 100%), nunca permitimos que una etiqueta tape un sello de región u otra etiqueta
		if _has_rect_overlap(best_rect, placed_rects):
			continue
		if not detail_mode and _has_node_overlap(best_rect, positions, node_obs_r):
			continue

		placed_rects.append(best_rect)
		layouts.append({
			"region_id": rid,
			"center": center,
			"rect": best_rect,
			"lines": lines,
			"font_px": font_px,
			"line_h": line_h,
			"leader": best_leader,
		})

	return layouts


func _score_label_rect(
	cr: Rect2,
	placed_rects: Array[Rect2],
	reserved_rects: Array[Rect2],
	positions: Dictionary,
	node_obs_r: float
) -> float:
	var penalty := 0.0
	var padded := cr.grow(2.5)

	for pr in placed_rects:
		var inter := padded.intersection(pr.grow(1.0))
		if inter.size.x > 0.0 and inter.size.y > 0.0:
			penalty += 28000.0 + inter.get_area() * 14.0

	for rr in reserved_rects:
		var inter := padded.intersection(rr)
		if inter.size.x > 0.0 and inter.size.y > 0.0:
			penalty += 20000.0 + inter.get_area() * 8.0

	for rid in positions.keys():
		var c: Vector2 = positions[rid]
		var closest := Vector2(clampf(c.x, cr.position.x, cr.end.x), clampf(c.y, cr.position.y, cr.end.y))
		var dist := c.distance_to(closest)
		if dist < node_obs_r:
			penalty += 16000.0 + (node_obs_r - dist) * 140.0

	return penalty


func _has_node_overlap(r: Rect2, positions: Dictionary, node_obs_r: float) -> bool:
	for rid in positions.keys():
		var c: Vector2 = positions[rid]
		var closest := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
		if c.distance_to(closest) < node_obs_r:
			return true
	return false


func _has_rect_overlap(r: Rect2, others: Array[Rect2]) -> bool:
	for o in others:
		var inter := r.intersection(o)
		if inter.size.x > 0.5 and inter.size.y > 0.5:
			return true
	return false


# ---------------------------------------------------------------------------
# Renderizado por capas (Estilo 2 — Cartografía Continental Grabada)
# ---------------------------------------------------------------------------
func _draw() -> void:
	_ensure_territory_cache()
	_sync_backdrop_shader()

	var rect := Rect2(Vector2.ZERO, size)
	var compact := _is_compact()
	var font := get_theme_default_font()
	var is_exiled := GameState.clan.is_exiled()

	var legend_info := _build_legend_layout(font, compact)
	var legend_h := float(legend_info["strip_h"])
	var safe_rect := _get_safe_bounds(compact, legend_h, is_exiled)
	var map_bounds: Rect2 = GameState.map.get_map_bounds()
	var positions := _compute_screen_positions(safe_rect)
	var radius := _compute_adaptive_radius(positions, compact)

	# 1. Fondo oceánico/pergamino grabado (ShaderMaterial detrás; fallback si no existe)
	if _backdrop_mat == null:
		draw_rect(rect, Color("#141B1E"), true)

	# 1b. Retícula náutica tenue sobre el mar
	_draw_cartographic_grid(rect, legend_h)

	# 2. Bordes orgánicos de tinta, cordillera nevada esculpida, fronteras de Macro-Regiones y cortes de subzonas
	var screen_cells := _build_screen_cells(map_bounds, safe_rect)
	_draw_continental_borders_and_frontiers(screen_cells, positions, radius)

	# 3. Cauces fluviales: zora_base_map.jpg ya incluye cauces y rutas navales pintados a mano (no duplicar líneas)

	# 4. Caminos discretos entre vecinos, rutas comerciales, guías de movimiento y treguas (solo en vista de detalle de bioma)
	var detail_active := is_biome_detail_view()
	if detail_active:
		_draw_base_roads(positions)
		_draw_expressive_routes(positions, safe_rect, map_bounds, legend_h)
		_draw_selected_movement_guides(positions, radius)
		_draw_frontier_truces(positions, font, compact)
		_draw_in_transit_reinforcements(positions)

	# 4b. Tinte ligero de biomas descubiertos y borde destacado al enfocar un bioma (la niebla orgánica corre en _fog_layer)
	_draw_fog_and_biome_focus_overlay(screen_cells)

	# 5. Sellos octogonales grabados (en vista limpia solo Isla Santuario y Base; en detalle muestra bioma + fronteras y banderas)
	_draw_engraved_region_seals(positions, radius, compact, is_exiled, font)
	if detail_active:
		_draw_siege_banners(positions, radius, compact, font)
	# 5b. Capa atmosférica del ciclo actual (nevada activa, lluvia, noche; nunca muestra pronóstico futuro)
	_draw_current_weather_layer(rect)

	# 6. Rótulo superior de la Cordillera Nevada (solo en vista detalle o si el usuario activa todas las etiquetas)
	if font != null and detail_active:
		_draw_snow_cordillera_label(screen_cells, positions, font, compact)

	# 7. Etiquetas selectivas (en vista general solo Isla Santuario y Base; en zoom bioma muestra las del bioma y fronteras)
	if font != null:
		var layouts := compute_label_layouts(font)
		var clean_overview := (not show_all_labels_mode) and (not detail_active)
		var detail_ids := get_detail_visible_region_ids() if detail_active else {}
		for lay in layouts:
			var rid := str(lay["region_id"])
			var is_selected := (rid == GameState.selected_region_id)
			var is_base_lbl := (not is_exiled and rid == GameState.clan.base_region_id)
			var is_sanct_lbl := (rid == GameData.SANCTUARY_REGION_ID)
			if clean_overview and not is_base_lbl and not is_sanct_lbl:
				continue
			if not clean_overview and _focused_biome_id != "" and not detail_ids.has(rid) and not is_selected:
				continue
			var box: Rect2 = lay["rect"]
			var center: Vector2 = lay["center"]
			var lines: PackedStringArray = lay["lines"]
			var f_px := int(lay["font_px"])
			var lh := float(lay["line_h"])

			if bool(lay["leader"]):
				var box_anchor := Vector2(
					clampf(center.x, box.position.x + 4.0, box.end.x - 4.0),
					clampf(center.y, box.position.y + 2.0, box.end.y - 2.0)
				)
				var dir := (box_anchor - center).normalized()
				var edge_pt := center + dir * (radius + 2.5)
				if edge_pt.distance_to(box_anchor) > 4.0:
					draw_line(edge_pt, box_anchor, ThemeFactory.INK_HARD, 2.6, true)
					draw_line(edge_pt, box_anchor, GameData.COLOR_AMBER if is_selected else Color("#9E907C"), 1.2, true)

			draw_rect(Rect2(box.position + Vector2(2.0, 2.0), box.size), ThemeFactory.INK_SHADOW, true)
			draw_rect(box, Color("#171310"), true)
			draw_rect(box, GameData.COLOR_AMBER if is_selected else ThemeFactory.INK_HARD, false, 1.7)
			if not is_selected:
				draw_rect(box.grow(-1.3), Color(0.81, 0.63, 0.27, 0.22), false, 1.0)

			for li in range(lines.size()):
				var ln := lines[li]
				var lw := font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px).x
				var tx := box.position.x + (box.size.x - lw) * 0.5
				var ty := box.position.y + 3.0 + float(li + 1) * lh - 3.0
				draw_string(font, Vector2(tx, ty), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px, ThemeFactory.PARCHMENT_TEXT)

	# 8. Marco exterior de tinta pesada, ornamentos, rosa de los vientos, cabecera y leyenda dinámica
	draw_rect(rect.grow(-1.5), ThemeFactory.INK_HARD, false, 3.0)
	draw_rect(rect.grow(-6.5), Color(0.81, 0.63, 0.27, 0.34), false, 1.0)
	_draw_corner_ornaments(rect.grow(-7.0), 14.0, Color(0.81, 0.63, 0.27, 0.68))

	if _compass_tex != null and size.x > 250.0:
		var c_size := 30.0 if compact else 42.0
		draw_texture_rect(_compass_tex, Rect2(Vector2(size.x - c_size - 12.0, 10.0), Vector2(c_size, c_size)), false, Color(1, 1, 1, 0.78))

	if font != null:
		var env := GameState.get_current_environment()
		var env_txt := "%s · %s" % [str(env["weather_name"]).to_upper(), str(env["time_of_day_name"]).to_upper()]
		var title_txt := (
			"ZORA · %d SUBZONAS · %s" % [GameState.map.get_total_subzone_count(), env_txt]
			if compact
			else "ZORA · %d SUBZONAS (%d REGIONES) · %s · %d%%" % [
				GameState.map.get_total_subzone_count(), GameState.map.macro_regions.size(), env_txt, int(round(_cam_zoom * 100.0))
			]
		)
		draw_string(font, Vector2(15.0, 24.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11 if compact else 13, ThemeFactory.INK_HARD)
		draw_string(font, Vector2(14.0, 23.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11 if compact else 13, GameData.COLOR_AMBER)

		if is_exiled:
			var ex_txt := "EXILIO · ELIGE REGIÓN PARA REFUNDAR BASE" if not compact else "EXILIO · REFUNDAR BASE"
			var ex_sz := font.get_string_size(ex_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var ex_rect := Rect2(Vector2(14.0, 28.0), Vector2(ex_sz.x + 12.0, ex_sz.y + 5.0))
			draw_rect(Rect2(ex_rect.position + Vector2(2, 2), ex_rect.size), ThemeFactory.INK_SHADOW, true)
			draw_rect(ex_rect, Color("#3B1918"), true)
			draw_rect(ex_rect, GameData.COLOR_BLOOD.lightened(0.18), false, 1.8)
			draw_string(font, ex_rect.position + Vector2(6.0, ex_rect.size.y - 4.0), ex_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ThemeFactory.PARCHMENT_TEXT)

		_draw_legend(font, legend_info)

		# 9. Franja compacta anclada al borde inferior (nunca tapa el continente ni regiones al pasar el ratón)
		if _hovered_id != "" and positions.has(_hovered_id):
			_draw_hover_status_bar(_hovered_id, legend_h, font, compact)


func _build_screen_cells(map_bounds: Rect2, safe_rect: Rect2) -> Dictionary:
	var cells: Dictionary = {}
	for rid in _world_cells.keys():
		cells[rid] = _transform_polygon(_world_cells[rid] as PackedVector2Array, map_bounds, safe_rect)
	return cells


func _is_region_attackable(r: Dictionary) -> bool:
	var owner := str(r.get("owner", GameData.OWNER_NEUTRAL))
	if owner == GameData.OWNER_PLAYER or owner == GameData.OWNER_ALLY:
		return false
	var check := GameState.map.can_attack_region(str(r["id"]))
	return bool(check.get("ok", false))


func _compute_polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var n := poly.size()
	if n == 0:
		return Vector2.ZERO
	var acc := Vector2.ZERO
	for p in poly:
		acc += p
	return acc / float(n)


func _on_tint_layer_draw() -> void:
	## Pasada de fusión acuarela / Soft-Light sobre mundus_cinerum_relief.jpg:
	## - Interior despejado (deja respirar montañas, bosques y ríos sin lavar el contraste).
	## - Peso cromático concentrado en un gradiente interior pegado a las fronteras del clan.
	## - Iluminación reactiva desde dentro SOLO si la parcela está seleccionada, en hover, atacable o en disputa.
	if _tint_layer == null or GameState == null or GameState.map == null:
		return
	_ensure_territory_cache()
	_sync_backdrop_shader()

	var compact := _is_compact()
	var font := get_theme_default_font()
	var is_exiled := GameState.clan.is_exiled()
	var legend_info := _build_legend_layout(font, compact)
	var legend_h := float(legend_info["strip_h"])
	var safe_rect := _get_safe_bounds(compact, legend_h, is_exiled)
	var map_bounds: Rect2 = GameState.map.get_map_bounds()
	var screen_cells := _build_screen_cells(map_bounds, safe_rect)
	var positions := _compute_screen_positions(safe_rect)

	var region_by_id: Dictionary = {}
	for r in GameState.map.regions:
		region_by_id[str(r["id"])] = r

	var has_relief := (_relief_tex != null and _tint_mat != null)
	var uv_tint := Vector2(0.0, 0.0)
	var uv_glow := Vector2(1.0, 0.0)
	var uv_solid := Vector2(0.0, 1.0)

	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not screen_cells.has(rid) or not positions.has(rid):
			continue
		var poly: PackedVector2Array = screen_cells[rid]
		var n := poly.size()
		if n < 3:
			continue

		# Las regiones no descubiertas se cubren con niebla orgánica difuminada en _fog_layer (no relleno negro plano)
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue

		var centroid := _compute_polygon_centroid(poly)
		var edge_owners: PackedStringArray = _world_cell_edge_neighbors.get(rid, PackedStringArray())
		var owner := str(r.get("owner", GameData.OWNER_NEUTRAL))
		var a_clan := GameState.map.get_region_clan_id(r)
		var clan_vis := GameState.map.get_region_clan_visual(r)
		var clan_col: Color = clan_vis["color"]
		var wpos: Vector2 = r["pos"]
		var inside_relief := has_relief and wpos.x >= 0.0 and wpos.x <= 1.0 and wpos.y >= 0.0 and wpos.y <= 1.0

		# 1) Territorios añadidos dinámicamente fuera de [0..1]: masa continental sólida grabada
		if not inside_relief:
			var biome_cfg := GameState.map.get_region_biome_config(r)
			var biome_fill: Color = biome_cfg.get("fill", Color("#342E26"))
			var land_col := biome_fill.lerp(clan_col.darkened(0.24), 0.30 if owner != GameData.OWNER_NEUTRAL else 0.06)
			var solid_uvs := PackedVector2Array()
			var solid_cols := PackedColorArray()
			solid_uvs.resize(n)
			solid_cols.resize(n)
			for i in range(n):
				solid_uvs[i] = uv_solid
				solid_cols[i] = Color(land_col.r, land_col.g, land_col.b, 0.94)
			_tint_layer.draw_polygon(poly, solid_cols, solid_uvs)

		# 1b) Cumbres nevadas fijas (Paso de los Huesos, Pico de Ceniza, Montes del Dolor):
		#     Textura base intacta con neblina/tinte frío muy sutil y bordes difuminados (nunca picos de cristal ni parches blancos).
		var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
		var biome_tint := _get_discovered_biome_tint(biome_id)
		var is_focused_b := (_focused_biome_id != "" and (_focused_biome_id == biome_id or (_focused_biome_id == "sanctuary" and GameState.map.is_sanctuary_region(r))))
		var b_alpha := biome_tint.a * (1.35 if is_focused_b else 1.0)
		var bt_uvs := PackedVector2Array()
		var bt_cols := PackedColorArray()
		bt_uvs.resize(n)
		bt_cols.resize(n)
		for i in range(n):
			bt_uvs[i] = uv_tint
			bt_cols[i] = Color(biome_tint.r, biome_tint.g, biome_tint.b, clampf(b_alpha, 0.0, 0.65))
		_tint_layer.draw_polygon(poly, bt_cols, bt_uvs)

		var is_snow_peak := (biome_id == "snow")
		if is_snow_peak:
			var mist_center := Color(0.74, 0.85, 0.94, 0.24)
			var mist_edge := Color(0.74, 0.85, 0.94, 0.0)
			var mist_uvs := PackedVector2Array([uv_glow, uv_glow, uv_glow])
			for i in range(n):
				var v0 := poly[i]
				var v1 := poly[(i + 1) % n]
				_tint_layer.draw_polygon(
					PackedVector2Array([centroid, v0, v1]),
					PackedColorArray([mist_center, mist_edge, mist_edge]),
					mist_uvs
				)

		# 2) Coloreado real POR SUBZONA según su 'owner' actual (SOLO en vista detalle de bioma, nunca en vista general limpia)
		var tint_detail := is_biome_detail_view()
		var tint_detail_ids := get_detail_visible_region_ids() if (tint_detail and _focused_biome_id != "") else {}
		if tint_detail and (_focused_biome_id == "" or tint_detail_ids.has(rid)):
			var sectors := _get_region_subzone_sectors(r, poly, positions[rid] as Vector2)
			for sec in sectors:
				var spoly: PackedVector2Array = sec["poly"]
				var sn := spoly.size()
				if sn < 3:
					continue
				var scenter: Vector2 = sec["centroid"]
				var sub: Dictionary = sec["subzone"]
				var sk := str(sec["subzone_key"])
				var s_owner := str(sub.get("owner", "neutral"))
				var s_rel := GameData.OWNER_PLAYER if s_owner == "clan_circulo_ceniza" else (GameData.OWNER_NEUTRAL if s_owner == "neutral" else GameData.OWNER_RIVAL)
				var s_vis := GameState.map.get_clan_visual(s_owner, s_rel)
				var s_col: Color = s_vis["color"]

				if s_owner != "neutral":
					var sub_fill_a := 0.26 if s_owner == "clan_circulo_ceniza" else 0.18
					if is_snow_peak:
						sub_fill_a *= 0.62
					var sub_c := Color(s_col.r, s_col.g, s_col.b, sub_fill_a)
					var sub_edge_c := Color(s_col.r, s_col.g, s_col.b, minf(0.46, sub_fill_a * 1.55))
					var s_uvs := PackedVector2Array([uv_tint, uv_tint, uv_tint])
					for i in range(sn):
						var sv0 := spoly[i]
						var sv1 := spoly[(i + 1) % sn]
						_tint_layer.draw_polygon(
							PackedVector2Array([scenter, sv0, sv1]),
							PackedColorArray([sub_c, sub_edge_c, sub_edge_c]),
							s_uvs
						)

				# Resaltado reactivo sobre LA SUBZONA exacta bajo el cursor o seleccionada
				var is_sub_sel := (rid == GameState.selected_region_id and sk != "" and sk == _selected_subzone_key)
				var is_sub_hov := (rid == _hovered_id and sk != "" and sk == _hovered_subzone_key)
				if is_sub_sel or is_sub_hov:
					var sg_col := GameData.COLOR_AMBER.lightened(0.20) if is_sub_sel else ThemeFactory.PARCHMENT_TEXT
					var sg_in := Color(sg_col.r, sg_col.g, sg_col.b, 0.36 if is_sub_sel else 0.24)
					var sg_out := Color(sg_col.r, sg_col.g, sg_col.b, 0.64 if is_sub_sel else 0.44)
					var sg_uvs := PackedVector2Array([uv_glow, uv_glow, uv_glow])
					for i in range(sn):
						var sv0 := spoly[i]
						var sv1 := spoly[(i + 1) % sn]
						_tint_layer.draw_polygon(
							PackedVector2Array([scenter, sv0, sv1]),
							PackedColorArray([sg_in, sg_out, sg_out]),
							sg_uvs
						)

		# 2b) Franja perimetral sutil en fronteras exteriores de Macro-Región (refuerza lectura continental)
		if owner != GameData.OWNER_NEUTRAL:
			var a_mr_id := str(r.get("macro_region_id", ""))
			var quad_uvs := PackedVector2Array([uv_tint, uv_tint, uv_tint, uv_tint])
			for i in range(n):
				var v0 := poly[i]
				var v1 := poly[(i + 1) % n]
				var b_id := edge_owners[i] if i < edge_owners.size() else ""
				var is_coast := (b_id == "")
				var is_frontier := false
				var same_macro := false
				if not is_coast:
					var rb: Dictionary = region_by_id.get(b_id, {})
					if not rb.is_empty():
						var b_clan := GameState.map.get_region_clan_id(rb)
						var b_owner := str(rb.get("owner", GameData.OWNER_NEUTRAL))
						var b_mr_id := str(rb.get("macro_region_id", ""))
						same_macro = (a_mr_id != "" and a_mr_id == b_mr_id)
						is_frontier = (a_clan != b_clan or owner != b_owner)

				if same_macro and not is_frontier:
					continue

				var inset := (0.14 if is_snow_peak else 0.22) if is_frontier else ((0.12 if is_snow_peak else 0.18) if is_coast else 0.08)
				var outer_a := (0.42 if is_snow_peak else 0.66) if is_frontier else ((0.34 if is_snow_peak else 0.48) if is_coast else 0.12)
				var in0 := v0.lerp(centroid, inset)
				var in1 := v1.lerp(centroid, inset)
				var col_out := Color(clan_col.r, clan_col.g, clan_col.b, outer_a)
				var col_in := Color(clan_col.r, clan_col.g, clan_col.b, 0.0)
				_tint_layer.draw_polygon(
					PackedVector2Array([v0, v1, in1, in0]),
					PackedColorArray([col_out, col_out, col_in, col_in]),
					quad_uvs
				)

		# 3) Resaltado reactivo de región si está en disputa/atacable (sin tapar la subzona activa)
		var is_contested := bool(r.get("contested", false)) or bool(r.get("under_attack", false))
		var is_attackable := _is_region_attackable(r)
		if is_contested or is_attackable:
			var glow_col := GameData.COLOR_BLOOD.lightened(0.18) if is_contested else GameData.COLOR_BLOOD.lerp(GameData.COLOR_AMBER, 0.45)
			var gc := Color(glow_col.r, glow_col.g, glow_col.b, 0.16 if is_contested else 0.10)
			var ge := Color(glow_col.r, glow_col.g, glow_col.b, 0.40 if is_contested else 0.26)
			var g_uvs := PackedVector2Array([uv_glow, uv_glow, uv_glow])
			for i in range(n):
				var v0 := poly[i]
				var v1 := poly[(i + 1) % n]
				_tint_layer.draw_polygon(
					PackedVector2Array([centroid, v0, v1]),
					PackedColorArray([gc, ge, ge]),
					g_uvs
				)


func _make_organic_edge(v0: Vector2, v1: Vector2, edge_key: String, amp: float) -> PackedVector2Array:
	## Genera un trazo orgánico de tinta entre dos vértices Voronoi manteniendo los extremos exactos.
	var dist := v0.distance_to(v1)
	if dist < 14.0 or amp <= 0.1:
		return PackedVector2Array([v0, v1])
	var segs := clampi(int(dist / 16.0), 3, 6)
	var dir := (v1 - v0) / dist
	var perp := dir.orthogonal()
	var pts := PackedVector2Array()
	pts.append(v0)
	for k in range(1, segs):
		var t := float(k) / float(segs)
		var env := sin(t * PI)
		var jitter := (_hash_float(edge_key + "_org_" + str(k)) - 0.5) * 2.0 * amp * env
		pts.append(v0.lerp(v1, t) + perp * jitter)
	pts.append(v1)
	return pts


func _draw_continental_borders_and_frontiers(screen_cells: Dictionary, positions: Dictionary, radius: float) -> void:
	var region_by_id: Dictionary = {}
	for r in GameState.map.regions:
		region_by_id[str(r["id"])] = r

	var has_relief := (_relief_tex != null and _backdrop_mat != null)
	var dynamic_coast_edges: Array[Array] = []

	# A) Sombra y batimetría costera SOLO para territorios dinámicos añadidos fuera de [0..1]
	#    (dentro de [0..1] ya brilla la costa grabada de mundus_cinerum_relief.jpg sin líneas azules sobrantes)
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not screen_cells.has(rid):
			continue
		var poly: PackedVector2Array = screen_cells[rid]
		var n := poly.size()
		if n < 3:
			continue
		var wpos: Vector2 = r["pos"]
		var inside_relief := has_relief and wpos.x >= 0.0 and wpos.x <= 1.0 and wpos.y >= 0.0 and wpos.y <= 1.0
		if not inside_relief:
			var shadow_poly := PackedVector2Array()
			shadow_poly.resize(n)
			for i in range(n):
				shadow_poly[i] = poly[i] + Vector2(4.0, 5.0)
			draw_colored_polygon(shadow_poly, Color(0.02, 0.03, 0.035, 0.54))

			var edge_owners: PackedStringArray = _world_cell_edge_neighbors.get(rid, PackedStringArray())
			var center: Vector2 = positions[rid]
			for i in range(n):
				var e_own := edge_owners[i] if i < edge_owners.size() else ""
				if e_own == "":
					var v0 := poly[i]
					var v1 := poly[(i + 1) % n]
					var mid := (v0 + v1) * 0.5
					var out_n := (v1 - v0).normalized().orthogonal()
					if out_n.dot(mid - center) < 0.0:
						out_n = -out_n
					dynamic_coast_edges.append([v0, v1, out_n])

			var biome_cfg := GameState.map.get_region_biome_config(r)
			_draw_biome_relief_in_cell(r, positions[rid] as Vector2, radius, str(biome_cfg.get("relief", "plains")))

	if not dynamic_coast_edges.is_empty():
		var bathy_offsets: Array[float] = [4.5, 10.0, 16.0]
		var bathy_alphas: Array[float] = [0.32, 0.18, 0.10]
		for b_idx in range(bathy_offsets.size()):
			var off := bathy_offsets[b_idx] * clampf(_cam_zoom, 0.9, 1.8)
			var col := Color(0.36, 0.54, 0.58, bathy_alphas[b_idx])
			for ce in dynamic_coast_edges:
				var v0: Vector2 = ce[0]
				var v1: Vector2 = ce[1]
				var on: Vector2 = ce[2]
				draw_line(v0 + on * off, v1 + on * off, col, 1.2 if b_idx == 0 else 1.0, true)

	# B) Fronteras de Macro-Regiones (trazo continuo grueso, con resalte extra en full_control)
	#    + divisiones internas discontinuas visibles entre subzonas de una misma Macro-Región
	#    (sin picos de cristal ni triángulos facetados; las cumbres usan el relieve base + neblina fría sutil)
	var frontier_pairs: Dictionary = {}
	for fe in GameState.map.get_frontier_edges():
		var fa := str(fe["from_id"])
		var fb := str(fe["to_id"])
		var fkey := (fa + "|" + fb) if fa < fb else (fb + "|" + fa)
		frontier_pairs[fkey] = bool(fe["hostile"])

	var drawn_shared: Dictionary = {}
	var org_amp := clampf(2.4 * _cam_zoom, 1.8, 4.2)
	var detail_view := is_biome_detail_view()
	var detail_ids := get_detail_visible_region_ids() if detail_view else {}

	for r in GameState.map.regions:
		var a_id := str(r["id"])
		if not screen_cells.has(a_id):
			continue
		if not GameState.map.is_region_discovered(a_id, "clan_circulo_ceniza"):
			continue
		var poly: PackedVector2Array = screen_cells[a_id]
		var edge_owners: PackedStringArray = _world_cell_edge_neighbors.get(a_id, PackedStringArray())
		var n := poly.size()
		var a_clan := GameState.map.get_region_clan_id(r)
		var a_owner := str(r.get("owner", GameData.OWNER_NEUTRAL))
		var a_mr_id := str(r.get("macro_region_id", ""))
		var a_full := bool(r.get("full_control", false))
		var a_biome := GameData.normalize_biome_id(str(r.get("biome", "plains")))
		var wpos: Vector2 = r["pos"]
		var inside_relief := has_relief and wpos.x >= 0.0 and wpos.x <= 1.0 and wpos.y >= 0.0 and wpos.y <= 1.0

		# LOD por bioma: ocultar entramado fino de subzonas en vista general; revelarlo al ampliar bioma (+ fronteras adyacentes)
		if detail_view and (_focused_biome_id == "" or detail_ids.has(a_id)):
			_draw_internal_subzone_divisions(r, poly, positions[a_id] as Vector2, radius)

		for i in range(n):
			var v0 := poly[i]
			var v1 := poly[(i + 1) % n]
			var b_id := edge_owners[i] if i < edge_owners.size() else ""

			if b_id == "":
				var c_pts := _make_organic_edge(v0, v1, a_id + "_c_" + str(i), org_amp * 0.75)
				if inside_relief:
					if a_owner != GameData.OWNER_NEUTRAL:
						var cvis := GameState.map.get_region_clan_visual(r)
						var ccol: Color = cvis["color"]
						if a_full:
							draw_polyline(c_pts, ThemeFactory.INK_HARD * Color(1, 1, 1, 0.90), 5.0, true)
							draw_polyline(c_pts, ccol.lightened(0.24) * Color(1, 1, 1, 0.92), 2.3, true)
							draw_polyline(c_pts, GameData.COLOR_AMBER.lightened(0.25) * Color(1, 1, 1, 0.55), 0.95, true)
						else:
							draw_polyline(c_pts, ThemeFactory.INK_HARD * Color(1, 1, 1, 0.72), 3.0, true)
							draw_polyline(c_pts, ccol.lightened(0.12) * Color(1, 1, 1, 0.62), 1.3, true)
				else:
					draw_polyline(c_pts, ThemeFactory.INK_HARD, 3.6, true)
					draw_polyline(c_pts, Color(0.84, 0.78, 0.66, 0.44), 1.1, true)
				continue

			var key := (a_id + "|" + b_id) if a_id < b_id else (b_id + "|" + a_id)
			if drawn_shared.has(key):
				continue
			drawn_shared[key] = true

			var rb: Dictionary = region_by_id.get(b_id, {})
			var b_clan := GameState.map.get_region_clan_id(rb) if not rb.is_empty() else ""
			var b_owner := str(rb.get("owner", GameData.OWNER_NEUTRAL)) if not rb.is_empty() else ""
			var b_mr_id := str(rb.get("macro_region_id", "")) if not rb.is_empty() else ""
			var b_full := bool(rb.get("full_control", false)) if not rb.is_empty() else false
			var b_biome := GameData.normalize_biome_id(str(rb.get("biome", "plains"))) if not rb.is_empty() else ""
			var same_macro := (a_mr_id != "" and a_mr_id == b_mr_id)
			var is_frontier := frontier_pairs.has(key) or (a_clan != b_clan or a_owner != b_owner)

			# En vista general, mostrar solo límites entre biomas distintos (sin entramado interno de subzonas)
			if not detail_view and a_biome == b_biome and not (a_owner == GameData.OWNER_PLAYER or b_owner == GameData.OWNER_PLAYER):
				continue

			var p_start := v0 if a_id < b_id else v1
			var p_end := v1 if a_id < b_id else v0
			var org_pts := _make_organic_edge(p_start, p_end, key, org_amp)

			if same_macro:
				if not detail_view:
					continue
				# División interna REAL entre subzonas vecinas de la MISMA Macro-Región (trazo discontinuo 1.6-2px)
				var sub_col := Color(0.93, 0.88, 0.76, 0.72)
				if is_frontier:
					var is_hostile_sub := (a_owner == GameData.OWNER_RIVAL or b_owner == GameData.OWNER_RIVAL) and (a_owner != b_owner)
					sub_col = GameData.COLOR_BLOOD.lightened(0.34) if is_hostile_sub else GameData.COLOR_AMBER.lightened(0.22)
				_draw_dotted_polyline(org_pts, Color(0.05, 0.04, 0.035, 0.76), 2.8, 6.0, 4.5)
				_draw_dotted_polyline(org_pts, sub_col, 1.65, 6.0, 4.5)
			else:
				# Frontera exterior continua de Macro-Región (mayor grosor + resalte extra cuando full_control == true)
				var is_hostile := bool(frontier_pairs.get(key, false)) or ((a_owner == GameData.OWNER_RIVAL or b_owner == GameData.OWNER_RIVAL) and (a_owner != b_owner))
				var is_player_edge := (a_owner == GameData.OWNER_PLAYER or b_owner == GameData.OWNER_PLAYER)
				var any_full := a_full or b_full
				var fcol := Color("#C9B796")
				if is_hostile:
					fcol = GameData.COLOR_BLOOD.lightened(0.24)
				elif is_player_edge:
					fcol = GameData.COLOR_AMBER.lightened(0.16) if any_full else GameData.COLOR_SPECTRAL.lightened(0.28)
				elif a_owner != GameData.OWNER_NEUTRAL:
					fcol = (GameState.map.get_region_clan_visual(r)["color"] as Color).lightened(0.24)
				elif b_owner != GameData.OWNER_NEUTRAL and not rb.is_empty():
					fcol = (GameState.map.get_region_clan_visual(rb)["color"] as Color).lightened(0.24)

				var outer_w := 5.8 if any_full else (4.4 if is_frontier else 3.4)
				var inner_w := 2.7 if any_full else (1.9 if is_frontier else 1.4)
				draw_polyline(org_pts, ThemeFactory.INK_HARD, outer_w, true)
				draw_polyline(org_pts, fcol, inner_w, true)
				if any_full:
					# Filo interior brillante que distingue al instante una Macro-Región unificada (full_control)
					draw_polyline(org_pts, Color(0.98, 0.94, 0.84, 0.42), 0.95, true)
				if (is_hostile or is_player_edge) and p_start.distance_to(p_end) >= 18.0:
					for seg_i in range(org_pts.size() - 1):
						var s0 := org_pts[seg_i]
						var s1 := org_pts[seg_i + 1]
						if s0.distance_to(s1) < 8.0:
							continue
						var smid := (s0 + s1) * 0.5
						var sperp := (s1 - s0).normalized().orthogonal() * 2.8
						draw_line(smid - sperp, smid + sperp, fcol.darkened(0.10), 1.0, true)

	# C) Contorno reactivo exacto de la SUBZONA en hover y seleccionada (SOLO en vista detalle de bioma)
	if detail_view:
		if _hovered_id != "" and screen_cells.has(_hovered_id) and positions.has(_hovered_id):
			var hr := GameState.map.get_region(_hovered_id)
			var h_drawn := false
			if not hr.is_empty() and _hovered_subzone_key != "":
				for sec in _get_region_subzone_sectors(hr, screen_cells[_hovered_id] as PackedVector2Array, positions[_hovered_id] as Vector2):
					if str(sec["subzone_key"]) == _hovered_subzone_key:
						_draw_polygon_outline(sec["poly"] as PackedVector2Array, Color(0.95, 0.90, 0.80, 0.85), 2.1)
						h_drawn = true
						break
			if not h_drawn and _hovered_id != GameState.selected_region_id:
				_draw_organic_polygon_outline(screen_cells[_hovered_id] as PackedVector2Array, _hovered_id, org_amp * 0.5, Color(0.94, 0.89, 0.78, 0.68), 1.9)

		if GameState.selected_region_id != "" and screen_cells.has(GameState.selected_region_id) and positions.has(GameState.selected_region_id):
			var sr := GameState.map.get_region(GameState.selected_region_id)
			var s_drawn := false
			if not sr.is_empty() and _selected_subzone_key != "":
				for sec in _get_region_subzone_sectors(sr, screen_cells[GameState.selected_region_id] as PackedVector2Array, positions[GameState.selected_region_id] as Vector2):
					if str(sec["subzone_key"]) == _selected_subzone_key:
						var sp: PackedVector2Array = sec["poly"]
						_draw_polygon_outline(sp, ThemeFactory.INK_HARD, 4.4)
						_draw_polygon_outline(sp, GameData.COLOR_AMBER.lightened(0.18), 2.2)
						s_drawn = true
						break
			if not s_drawn:
				var sel_poly: PackedVector2Array = screen_cells[GameState.selected_region_id]
				_draw_organic_polygon_outline(sel_poly, GameState.selected_region_id, org_amp * 0.5, ThemeFactory.INK_HARD, 4.6)
				_draw_organic_polygon_outline(sel_poly, GameState.selected_region_id, org_amp * 0.5, GameData.COLOR_AMBER.lightened(0.16), 2.3)


func _draw_dotted_polyline(pts: PackedVector2Array, col: Color, width: float, dash_len: float, gap_len: float) -> void:
	if pts.size() < 2:
		return
	var step := maxf(2.0, dash_len + gap_len)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 1.0:
			continue
		var dir := (b - a) / seg_len
		var d := 0.0
		while d < seg_len:
			var d_end := minf(seg_len, d + dash_len)
			draw_line(a + dir * d, a + dir * d_end, col, width, true)
			d += step


func _ray_polygon_boundary(origin: Vector2, dir: Vector2, poly: PackedVector2Array) -> Vector2:
	## Intersección exacta de un rayo (origin + t * dir, t > 0) contra el contorno del polígono Voronoi.
	var best_t := 999999.0
	var found := false
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := b - a
		var denom := dir.x * e.y - dir.y * e.x
		if absf(denom) < 0.0001:
			continue
		var diff := a - origin
		var t := (diff.x * e.y - diff.y * e.x) / denom
		var u := (diff.x * dir.y - diff.y * dir.x) / denom
		if t > 0.5 and u >= -0.001 and u <= 1.001 and t < best_t:
			best_t = t
			found = true
	return (origin + dir * best_t) if found else origin


func _draw_internal_subzone_divisions(r: Dictionary, poly: PackedVector2Array, center: Vector2, radius: float) -> void:
	## Calcula los centroides de cada subzona dentro de la celda y traza cortes internos claros (1.6-2px discontinuos)
	## desde el perímetro del sello hasta el borde exacto del polígono para separar las 2-3 subzonas tácticas.
	var rid := str(r["id"])
	var mr := GameState.map.get_macro_region_for_region(rid)
	if mr.is_empty():
		return
	var subs: Dictionary = mr.get("subzones", {})
	var local_subs: Array[Dictionary] = []
	var sorted_keys: Array = subs.keys()
	sorted_keys.sort()
	for sk_raw in sorted_keys:
		var sub: Dictionary = subs[sk_raw]
		if str(sub.get("region_id", "")) == rid:
			local_subs.append(sub)
	if local_subs.size() < 2 or poly.size() < 3:
		return

	var is_full := bool(mr.get("full_control", false))
	var is_snow := (GameData.normalize_biome_id(str(r.get("biome", "plains"))) in ["snow", "tundra"])
	var ink_col := Color(0.05, 0.04, 0.035, 0.72)
	var dash_col := (
		Color(0.84, 0.92, 0.98, 0.76)
		if is_snow
		else Color(0.94, 0.89, 0.78, 0.66 if is_full else 0.80)
	)

	var sector_count := local_subs.size()
	var base_ang := MapSystem.get_subzone_base_angle(rid)
	var cut_angles: Array[float] = []
	var sub_centroids: Array[Vector2] = []

	if sector_count == 2:
		# Corte limpio diametral que biseca la celda en 2 subzonas vecinas
		cut_angles = [base_ang, base_ang + PI]
		for k in range(2):
			var mid_a := base_ang + PI * 0.5 + float(k) * PI
			var bpt := _ray_polygon_boundary(center, Vector2(cos(mid_a), sin(mid_a)), poly)
			sub_centroids.append(center.lerp(bpt, 0.56))
	else:
		# Cortes en Y (120°) que dividen la celda en 3 subzonas tácticas con centroides claros
		for k in range(sector_count):
			var a_cut := base_ang + float(k) * (TAU / float(sector_count))
			cut_angles.append(a_cut)
			var mid_a := a_cut + (PI / float(sector_count))
			var bpt := _ray_polygon_boundary(center, Vector2(cos(mid_a), sin(mid_a)), poly)
			sub_centroids.append(center.lerp(bpt, 0.56))

	for cut_a in cut_angles:
		var dir := Vector2(cos(cut_a), sin(cut_a))
		var edge_pt := _ray_polygon_boundary(center, dir, poly)
		var total_d := center.distance_to(edge_pt)
		if total_d <= radius + 4.0:
			continue
		var p_start := center + dir * (radius + 2.5)
		var seg := PackedVector2Array([p_start, edge_pt])
		_draw_dotted_polyline(seg, ink_col, 2.7, 5.5, 4.0)
		_draw_dotted_polyline(seg, dash_col, 1.6, 5.5, 4.0)

	# Pequeño marcador en cada centroide de subzona cuando la Macro-Región está dividida (Control Parcial) o en Detalle
	if not is_full or is_detail_lod():
		for k in range(mini(local_subs.size(), sub_centroids.size())):
			var pip_pos := sub_centroids[k]
			if pip_pos.distance_to(center) > radius + 5.0:
				var s_owner := str(local_subs[k].get("owner", "neutral"))
				var s_vis := GameState.map.get_clan_visual(s_owner, GameData.OWNER_NEUTRAL if s_owner == "neutral" else GameData.OWNER_RIVAL)
				var s_col: Color = s_vis["color"]
				draw_circle(pip_pos, 3.6, ThemeFactory.INK_HARD)
				draw_circle(pip_pos, 2.2, s_col.lightened(0.24))


func _draw_snow_cordillera_label(screen_cells: Dictionary, positions: Dictionary, font: Font, compact: bool) -> void:
	## Dibuja el rótulo "CUMBRES HELADAS · PICOS DEL NORTE" siempre POR ENCIMA de polígonos, picos y clima.
	var min_x := 99999.0
	var max_x := -99999.0
	var min_y := 99999.0
	var any_snow := false
	for r in GameState.map.regions:
		if not (GameData.normalize_biome_id(str(r.get("biome", "plains"))) in ["snow", "tundra"]):
			continue
		var rid := str(r["id"])
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		if not screen_cells.has(rid) or not positions.has(rid):
			continue
		any_snow = true
		var c: Vector2 = positions[rid]
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		for vp in (screen_cells[rid] as PackedVector2Array):
			min_y = minf(min_y, vp.y)
	if not any_snow:
		return

	var banner_txt := "CUMBRES HELADAS · PICOS DEL NORTE" if not compact else "PICOS DEL NORTE"
	var b_px := 9 if compact else 11
	var b_sz := font.get_string_size(banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, b_px)
	var pad_x := 8.0
	var pad_y := 3.0
	var box_w := b_sz.x + pad_x * 2.0
	var box_h := float(b_px) + pad_y * 2.0 + 2.0
	var bx := clampf((min_x + max_x) * 0.5 - box_w * 0.5, 16.0, maxf(16.0, size.x - box_w - 58.0))
	var by := clampf(min_y - box_h + 6.0, 28.0, maxf(28.0, size.y * 0.28))
	var pill := Rect2(Vector2(bx, by), Vector2(box_w, box_h))
	draw_rect(Rect2(pill.position + Vector2(1.8, 1.8), pill.size), ThemeFactory.INK_SHADOW, true)
	draw_rect(pill, Color(0.08, 0.11, 0.14, 0.88), true)
	draw_rect(pill, Color(0.72, 0.84, 0.92, 0.72), false, 1.2)
	draw_string(font, Vector2(pill.position.x + pad_x, pill.position.y + box_h - pad_y - 2.0), banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, b_px, Color("#EEF6FC"))


func _draw_organic_polygon_outline(poly: PackedVector2Array, poly_id: String, amp: float, col: Color, width: float) -> void:
	var n := poly.size()
	if n < 3:
		return
	var edge_owners: PackedStringArray = _world_cell_edge_neighbors.get(poly_id, PackedStringArray())
	for i in range(n):
		var v0 := poly[i]
		var v1 := poly[(i + 1) % n]
		var b_id := edge_owners[i] if i < edge_owners.size() else ""
		var key := (poly_id + "|" + b_id) if (b_id != "" and poly_id < b_id) else ((b_id + "|" + poly_id) if b_id != "" else (poly_id + "_c_" + str(i)))
		var p_start := v0 if (b_id == "" or poly_id < b_id) else v1
		var p_end := v1 if (b_id == "" or poly_id < b_id) else v0
		var org_pts := _make_organic_edge(p_start, p_end, key, amp)
		draw_polyline(org_pts, col, width, true)


func _draw_biome_relief_in_cell(r: Dictionary, center: Vector2, radius: float, relief_kind: String) -> void:
	var rid := str(r["id"])
	var ink_light := Color(0.90, 0.84, 0.74, 0.14)
	var ink_dark := Color(0.03, 0.025, 0.02, 0.45)
	var sc := clampf(radius * 0.52, 5.5, 10.0)

	# Dos pequeñas marcas de relieve desplazadas a lados opuestos del sello para no tapar el centro
	var side_a := Vector2(radius * 1.18, -radius * 0.72)
	var side_b := Vector2(-radius * 1.15, radius * 0.68)
	if _hash_float(rid + "_flip") > 0.5:
		side_a.x = -side_a.x
		side_b.x = -side_b.x

	match relief_kind:
		"mountain":
			_draw_mountain_glyph(center + side_a, sc, ink_light, ink_dark)
			if _cam_zoom >= 1.15:
				_draw_mountain_glyph(center + side_b, sc * 0.82, ink_light, ink_dark)
		"forest":
			_draw_forest_glyph(center + side_a, sc * 0.95, Color(0.68, 0.78, 0.58, 0.18), ink_dark)
			if _cam_zoom >= 1.15:
				_draw_forest_glyph(center + side_b, sc * 0.82, Color(0.68, 0.78, 0.58, 0.15), ink_dark)
		"marsh":
			_draw_marsh_glyph(center + side_a, sc, Color(0.55, 0.74, 0.72, 0.18))
		"rift":
			_draw_rift_glyph(center + side_a, sc, Color(0.76, 0.56, 0.96, 0.24), ink_dark)
		"badlands":
			_draw_mesa_glyph(center + side_a, sc, Color(0.88, 0.72, 0.52, 0.16), ink_dark)
		_:
			_draw_hill_glyph(center + side_a, sc, ink_light)


func _draw_rivers_and_bridges(map_bounds: Rect2, safe_rect: Rect2, positions: Dictionary) -> void:
	var has_relief := (_relief_tex != null and _backdrop_mat != null)
	var rivers := GameState.map.get_river_paths()
	for rv in rivers:
		var raw_pts: Array = rv.get("points", [])
		if raw_pts.size() < 2:
			continue
		var spts := PackedVector2Array()
		for p_raw in raw_pts:
			spts.append(_world_to_screen(p_raw as Vector2, map_bounds, safe_rect))

		var smooth := _subdivide_catmull(spts, 4)
		var base_w := float(rv.get("width", 4.5)) * clampf(_cam_zoom * 0.65, 0.65, 1.35)
		if not has_relief:
			# Sin placa ilustrada, dibujamos el cauce completo en tinta pizarra
			draw_polyline(smooth, ThemeFactory.INK_HARD * Color(1, 1, 1, 0.78), base_w + 2.6, true)
			draw_polyline(smooth, Color(0.10, 0.18, 0.22, 0.85), base_w, true)
		elif _cam_zoom >= 1.35:
			# Con placa ilustrada, solo reforzamos un hilo fluvial sutil al hacer zoom de detalle
			draw_polyline(smooth, Color(0.14, 0.25, 0.30, 0.34), base_w * 0.75, true)

		# Marcas de puente grabado en las regiones de cruce fluvial
		for cross_raw in rv.get("crossings", []):
			var cid := str(cross_raw)
			if not positions.has(cid):
				continue
			var cp: Vector2 = positions[cid]
			var nearest := _nearest_point_on_polyline(cp, smooth)
			if nearest.distance_to(cp) < 42.0 * _cam_zoom:
				var bridge_dir := (cp - nearest).normalized()
				if bridge_dir.length() < 0.1:
					bridge_dir = Vector2(1.0, 0.0)
				var perp := bridge_dir.orthogonal() * 3.2
				var p_a := nearest - bridge_dir * 5.0
				var p_b := nearest + bridge_dir * 5.0
				draw_line(p_a, p_b, ThemeFactory.INK_HARD, 5.8, true)
				draw_line(p_a, p_b, Color("#B9A483"), 2.2, true)
				draw_line(p_a - perp, p_b - perp, ThemeFactory.INK_HARD, 1.2, true)
				draw_line(p_a + perp, p_b + perp, ThemeFactory.INK_HARD, 1.2, true)


func _draw_base_roads(positions: Dictionary) -> void:
	var drawn_edges: Dictionary = {}
	for r in GameState.map.regions:
		var a_id := str(r["id"])
		if not positions.has(a_id):
			continue
		var a_pos: Vector2 = positions[a_id]
		for n_raw in r.get("neighbors", []):
			var b_id := str(n_raw)
			if not positions.has(b_id):
				continue
			var key := (a_id + "|" + b_id) if a_id < b_id else (b_id + "|" + a_id)
			if drawn_edges.has(key):
				continue
			drawn_edges[key] = true
			var b_pos: Vector2 = positions[b_id]
			draw_line(a_pos, b_pos, Color(0.05, 0.04, 0.035, 0.65), 2.4, true)
			draw_line(a_pos, b_pos, Color(0.76, 0.70, 0.58, 0.34), 1.0, true)


func _draw_expressive_routes(positions: Dictionary, safe_rect: Rect2, map_bounds: Rect2, legend_h: float) -> void:
	var proj := GameState.get_cycle_projection()
	var player_ports := GameState.map.get_player_ports()
	var player_regions := GameState.map.get_player_regions()
	var max_sea_y := size.y - legend_h - 14.0

	for ev in proj.get("routes", []):
		var st := str(ev["status"])
		var mode := str(ev["mode"])
		var path_ids: Array = ev.get("path_ids", [])
		var is_operating := (st == "operating")
		var is_cut := (st == "cut_producer_lost")
		var prod_id := str(ev.get("producer_region_id", ""))

		if mode == "sea":
			var hub_id := str(ev.get("hub_id", ""))
			if hub_id == "" and not player_ports.is_empty():
				hub_id = str(player_ports[0]["id"])
			elif hub_id == "" and not player_regions.is_empty():
				hub_id = str(player_regions[0]["id"])
			if positions.has(hub_id) and positions.has(prod_id):
				var p_hub: Vector2 = positions[hub_id]
				var p_prod: Vector2 = positions[prod_id]
				var sea_col := GameData.COLOR_SEA.lightened(0.26) if is_operating else (GameData.COLOR_BLOOD.lightened(0.24) if is_cut else Color("#857A6D"))
				# Ruta marítima trazada por el océano exterior (bordeando la costa sur/oeste, nunca cruzando tierra firme en diagonal)
				var south_world_y := map_bounds.end.y + 0.03
				var south_screen_y := minf(max_sea_y, _world_to_screen(Vector2(0.5, south_world_y), map_bounds, safe_rect).y)
				var sea_pts := PackedVector2Array()
				sea_pts.append(p_prod)
				sea_pts.append(_clamp_vec(Vector2(p_prod.x, maxf(p_prod.y + 22.0, south_screen_y)), Vector2(18.0, 34.0), Vector2(size.x - 18.0, max_sea_y)))
				sea_pts.append(_clamp_vec(Vector2(lerpf(p_prod.x, p_hub.x, 0.52), south_screen_y), Vector2(18.0, 34.0), Vector2(size.x - 18.0, max_sea_y)))
				if p_hub.x < safe_rect.get_center().x - safe_rect.size.x * 0.22 and p_hub.y < south_screen_y - 36.0:
					var west_x := maxf(16.0, minf(p_hub.x - 18.0, safe_rect.position.x - 4.0))
					sea_pts.append(_clamp_vec(Vector2(west_x + 16.0, south_screen_y - 6.0), Vector2(16.0, 34.0), Vector2(size.x - 18.0, max_sea_y)))
					sea_pts.append(_clamp_vec(Vector2(west_x, lerpf(p_hub.y, south_screen_y, 0.52)), Vector2(16.0, 34.0), Vector2(size.x - 18.0, max_sea_y)))
				else:
					sea_pts.append(_clamp_vec(Vector2(p_hub.x, maxf(p_hub.y + 22.0, south_screen_y)), Vector2(18.0, 34.0), Vector2(size.x - 18.0, max_sea_y)))
				sea_pts.append(p_hub)
				_draw_coastal_sea_lane(sea_pts, sea_col, is_operating, is_cut)
		else:
			var draw_path: Array = path_ids
			if draw_path.size() < 2 and is_cut and prod_id != "":
				var fallback := GameState.map.find_trade_path_to_region(prod_id)
				if bool(fallback.get("ok", false)):
					draw_path = fallback.get("path", [])
			if draw_path.size() < 2:
				continue

			var col := GameData.COLOR_AMBER.lightened(0.18) if is_operating else (GameData.COLOR_BLOOD.lightened(0.24) if is_cut else Color("#857A6D"))
			var is_long := bool(ev.get("is_long_route", false))
			var width := 3.2 if is_long else 2.4

			for i in range(draw_path.size() - 1):
				var aid := str(draw_path[i])
				var bid := str(draw_path[i + 1])
				if not positions.has(aid) or not positions.has(bid):
					continue
				var pa: Vector2 = positions[aid]
				var pb: Vector2 = positions[bid]
				var flow_dir := (pa - pb).normalized()
				var mid := (pa + pb) * 0.5

				if is_cut:
					_draw_dashed_line(pa, pb, ThemeFactory.INK_HARD, 5.4, 8.0)
					_draw_dashed_line(pa, pb, col, 2.5, 8.0)
					if i == draw_path.size() - 2:
						_draw_cut_seal(mid, 7.8, col)
				elif not is_operating:
					_draw_dashed_line(pa, pb, ThemeFactory.INK_HARD, 3.8, 5.0)
					_draw_dashed_line(pa, pb, col, 1.6, 5.0)
				else:
					draw_line(pa, pb, ThemeFactory.INK_HARD, width + 3.6, true)
					draw_line(pa, pb, col, width, true)
					if is_long:
						draw_line(pa, pb, ThemeFactory.PARCHMENT_TEXT * Color(1, 1, 1, 0.40), 1.0, true)
					var seg_len := pa.distance_to(pb)
					if seg_len >= 48.0:
						_draw_directional_chevron(pb.lerp(pa, 0.42), flow_dir, 4.8, col)
					_draw_diamond(mid, 3.8, col)


func _get_discovered_biome_tint(biome_id: String) -> Color:
	match biome_id:
		"desert":
			return Color(0.88, 0.66, 0.32, 0.42) # Ocre cálido (Desierto de Cristal)
		"volcano":
			return Color(0.84, 0.25, 0.14, 0.40) # Brasa viva (Volcán)
		"ash":
			return Color(0.48, 0.40, 0.44, 0.34) # Ceniza volcánica (Anillo +MIT)
		"snow":
			return Color(0.70, 0.84, 0.94, 0.36) # Hielo alpino (Cumbres de Nieve)
		"tundra":
			return Color(0.54, 0.66, 0.72, 0.30) # Tundra fría de transición
		"forest":
			return Color(0.31, 0.54, 0.29, 0.30) # Bosque esmeralda oscuro
		"coast":
			return Color(0.24, 0.58, 0.62, 0.30) # Costa naval / puertos
		"marsh":
			return Color(0.25, 0.48, 0.38, 0.32) # Pantano de emboscada
		"mountain":
			return Color(0.56, 0.50, 0.45, 0.28) # Pizarra de sierra
		_:
			return Color(0.71, 0.62, 0.42, 0.22) # Llanura abierta


func _get_biome_accent_border(biome_id: String) -> Color:
	match biome_id:
		"desert":
			return Color("#E8B95C")
		"volcano":
			return Color("#E84E28")
		"ash":
			return Color("#A8929E")
		"snow":
			return Color("#C2E6FA")
		"tundra":
			return Color("#8CB0C4")
		"forest":
			return Color("#68A860")
		"coast":
			return Color("#4DB8C4")
		"marsh":
			return Color("#5AA882")
		"mountain":
			return Color("#B09E8E")
		"sanctuary":
			return GameData.COLOR_AMBER
		_:
			return GameData.COLOR_AMBER.lightened(0.12)


func _draw_fog_and_biome_focus_overlay(screen_cells: Dictionary) -> void:
	## En regiones DESCUBIERTAS: tinte suave por bioma y borde destacado al hacer zoom semántico.
	## (La niebla de regiones no descubiertas se renderiza suavizada en _fog_layer con organic_fog.gdshader).
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not screen_cells.has(rid):
			continue
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var poly: PackedVector2Array = screen_cells[rid]
		if poly.size() < 3:
			continue

		var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
		var is_sanct := GameState.map.is_sanctuary_region(r)
		var tint_col := _get_discovered_biome_tint(biome_id)
		if not is_sanct:
			draw_colored_polygon(poly, Color(tint_col.r, tint_col.g, tint_col.b, tint_col.a * 0.14))

		if _focused_biome_id != "":
			var matches_focus := (_focused_biome_id == biome_id) or (_focused_biome_id == "sanctuary" and is_sanct)
			if matches_focus:
				var acc := _get_biome_accent_border("sanctuary" if is_sanct else biome_id)
				_draw_polygon_outline(poly, ThemeFactory.INK_HARD, 4.4)
				_draw_polygon_outline(poly, acc, 2.4)


func _on_fog_top_draw() -> void:
	## Capa superior POR ENCIMA de la niebla orgánica:
	## 1) Dibuja el '?' discreto centrado sobre regiones no descubiertas (solo tras aplicar la niebla).
	## 2) En vista general (sin bioma enfocado), muestra rótulos limpios de los biomas descubiertos e Isla Santuario.
	if _fog_top_layer == null or GameState == null or GameState.map == null:
		return
	var font := get_theme_default_font()
	if font == null:
		return
	var compact := _is_compact()
	var is_exiled := GameState.clan.is_exiled()
	var legend_info := _build_legend_layout(font, compact)
	var safe_rect := _get_safe_bounds(compact, float(legend_info["strip_h"]), is_exiled)
	var positions := _compute_screen_positions(safe_rect)
	var radius := _compute_adaptive_radius(positions, compact)

	# 1) Marcadores '?' centrados sobre regiones no descubiertas (encima de la niebla difuminada)
	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not positions.has(rid):
			continue
		if GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var center: Vector2 = positions[rid]
		if center.x < 8.0 or center.x > size.x - 8.0 or center.y < 24.0 or center.y > size.y - 24.0:
			continue
		var is_sel := (rid == GameState.selected_region_id)
		var is_hov := (rid == _hovered_id)
		var fog_r := clampf(radius * 0.72, 8.5, 13.0)
		if is_sel:
			_fog_top_layer.draw_arc(center, fog_r + 2.6, 0.0, TAU, 20, GameData.COLOR_AMBER, 1.8, true)
		elif is_hov:
			_fog_top_layer.draw_arc(center, fog_r + 2.0, 0.0, TAU, 20, GameData.COLOR_MUTED, 1.3, true)
		_fog_top_layer.draw_circle(center, fog_r, Color(0.06, 0.065, 0.08, 0.72))
		var q_px := 11 if compact else 13
		var q_sz := font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, q_px)
		_fog_top_layer.draw_string(font, center + Vector2(-q_sz.x * 0.5, 4.2), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, q_px, GameData.COLOR_PARCHMENT.darkened(0.28))

	# 2) En vista general (sin bioma enfocado), mostrar etiquetas limpias de biomas descubiertos
	if not is_biome_detail_view():
		var biome_groups: Dictionary = {} # biome_id -> Array[Vector2]
		for r in GameState.map.regions:
			var rid := str(r["id"])
			if not positions.has(rid) or GameState.map.is_sanctuary_region(r):
				continue
			if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
				continue
			var bid := GameData.normalize_biome_id(str(r.get("biome", "plains")))
			if not biome_groups.has(bid):
				biome_groups[bid] = []
			(biome_groups[bid] as Array).append(positions[rid])

		var b_px := 9 if compact else 11
		var placed_pills: Array[Rect2] = []
		var max_y_lim := maxf(28.0, size.y - float(legend_info["strip_h"]) - 10.0)
		for bid in biome_groups.keys():
			var pts: Array = biome_groups[bid]
			if pts.is_empty():
				continue
			var avg := Vector2.ZERO
			for pt in pts:
				avg += pt as Vector2
			avg /= float(pts.size())
			var b_label := GameData.get_biome_display_name(str(bid)).to_upper()
			var b_col := _get_biome_accent_border(str(bid))
			var tw := font.get_string_size(b_label, HORIZONTAL_ALIGNMENT_LEFT, -1, b_px).x
			var pw := tw + 14.0
			var ph := float(b_px) + 8.0
			var bx := clampf(avg.x - pw * 0.5, 10.0, maxf(10.0, size.x - pw - 10.0))
			var by := clampf(avg.y - ph * 0.5 - (14.0 if not compact else 10.0), 28.0, maxf(28.0, max_y_lim - ph))
			var box := Rect2(Vector2(bx, by), Vector2(pw, ph))
			# Evitar solape entre píldoras de biomas vecinos (p. ej. Bosque / Costa en móvil)
			for _pass in range(6):
				var collided := false
				for prev_r in placed_pills:
					if box.grow(2.0).intersects(prev_r):
						var dy := ph + 4.0
						if box.position.y >= prev_r.position.y:
							box.position.y = clampf(prev_r.end.y + 4.0, 28.0, maxf(28.0, max_y_lim - ph))
						else:
							box.position.y = clampf(prev_r.position.y - dy, 28.0, maxf(28.0, max_y_lim - ph))
						collided = true
						break
				if not collided:
					break
			placed_pills.append(box)
			_fog_top_layer.draw_rect(Rect2(box.position + Vector2(1.5, 1.5), box.size), ThemeFactory.INK_SHADOW, true)
			_fog_top_layer.draw_rect(box, Color(0.08, 0.075, 0.07, 0.88), true)
			_fog_top_layer.draw_rect(box, b_col, false, 1.4)
			_fog_top_layer.draw_string(font, Vector2(box.position.x + 7.0, box.position.y + ph - 5.0), b_label, HORIZONTAL_ALIGNMENT_LEFT, -1, b_px, ThemeFactory.PARCHMENT_TEXT)


func _draw_engraved_region_seals(positions: Dictionary, radius: float, compact: bool, is_exiled: bool, font: Font) -> void:
	var has_player_regs := not GameState.map.get_player_regions().is_empty()
	var show_all_badges := is_biome_detail_view()
	var detail_ids := get_detail_visible_region_ids() if show_all_badges else {}

	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not positions.has(rid):
			continue
		# Las regiones no descubiertas ya muestran su '?' limpio en _fog_top_layer tras la niebla orgánica
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var is_sanct_seal := GameState.map.is_sanctuary_region(r)
		var is_clan_base_chk := (not is_exiled and rid == GameState.clan.base_region_id)
		var is_selected_chk := (rid == GameState.selected_region_id)
		# LOD por bioma: en vista general limpia mostrar SOLO Isla Santuario y Base (sin dejar nodos residuales seleccionados)
		if not show_all_badges:
			if not is_sanct_seal and not is_clan_base_chk:
				continue
		elif _focused_biome_id != "" and not detail_ids.has(rid) and not is_selected_chk:
			continue
		var center: Vector2 = positions[rid]
		if center.x < -36.0 or center.x > size.x + 36.0 or center.y < -36.0 or center.y > size.y + 36.0:
			continue

		var owner := str(r["owner"])
		var clan_vis := GameState.map.get_region_clan_visual(r)
		var clan_col: Color = clan_vis["color"]
		var fill_col: Color = clan_col.darkened(0.24)

		var is_selected := (rid == GameState.selected_region_id)
		var is_hovered := (rid == _hovered_id)
		var is_port := bool(r.get("is_port", false))

		# Ocultación estricta bajo niebla: solo marcador '?' discreto, sin bioma, fuerza ni marcadores de control
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			var fog_r := clampf(radius * 0.78, 9.0, 14.0)
			if is_selected:
				_draw_polygon_outline(_make_octagon_points(center, fog_r + 2.8), GameData.COLOR_AMBER, 1.8)
			elif is_hovered:
				_draw_polygon_outline(_make_octagon_points(center, fog_r + 2.2), GameData.COLOR_MUTED, 1.4)
			draw_colored_polygon(_make_octagon_points(center, fog_r), Color(0.08, 0.075, 0.075, 0.92))
			_draw_polygon_outline(_make_octagon_points(center, fog_r), Color(0.28, 0.25, 0.22, 0.65), 1.0)
			if font != null:
				var q_px := 11 if compact else 13
				var q_sz := font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, q_px)
				draw_string(font, center + Vector2(-q_sz.x * 0.5, 4.2), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, q_px, GameData.COLOR_MUTED.lightened(0.20))
			continue

		var contested := bool(r.get("contested", false)) or bool(r.get("under_attack", false))
		var is_clan_base := (not is_exiled and rid == GameState.clan.base_region_id)
		var is_refound_candidate := is_exiled and ((has_player_regs and owner == GameData.OWNER_PLAYER) or (not has_player_regs and owner == GameData.OWNER_NEUTRAL))
		var specialty := _get_dominant_specialty(r)
		var power := GameState.get_region_power(r)

		# Isla Santuario: aro dorado de refugio inconquistable (zora_base_map.jpg ya pinta la isla y rutas de desembarco)
		if GameState.map.is_sanctuary_region(r):
			draw_arc(center, radius + 9.0, 0.0, TAU, 28, GameData.COLOR_AMBER, 2.0, true)

		# Sombra sólida desplazada (una sola sombra limpia, sin marcos duplicados en Zoom 90%-100%)
		draw_colored_polygon(_make_octagon_points(center + Vector2(2.4, 2.4), radius + 0.2), ThemeFactory.INK_SHADOW)

		# Indicador exterior ÚNICO por prioridad (evita apilar marcos/aros duplicados alrededor del sello)
		if is_selected:
			_draw_polygon_outline(_make_octagon_points(center, radius + 3.2), GameData.COLOR_AMBER.lightened(0.14), 2.4)
		elif is_hovered:
			_draw_polygon_outline(_make_octagon_points(center, radius + 2.6), ThemeFactory.PARCHMENT_TEXT, 1.8)
		elif is_clan_base:
			var ratio := clampf(float(GameState.clan.base_integrity) / float(maxi(1, GameState.clan.base_max_integrity)), 0.0, 1.0)
			var arc_col := GameData.COLOR_BLOOD.lightened(0.22) if ratio < 0.5 else (GameData.COLOR_SPECTRAL if GameState.clan.is_settling() else GameData.COLOR_AMBER)
			draw_arc(center, radius + 3.2, 0.0, TAU, 24, Color("#181310"), 3.4, true)
			draw_arc(center, radius + 3.2, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, arc_col, 2.4, true)
		elif contested:
			_draw_siege_frame(center, radius + 5.2, GameData.COLOR_BLOOD.lightened(0.24))
		elif is_refound_candidate:
			_draw_dashed_ring(center, radius + 4.8, GameData.COLOR_AMBER, 1.9, 8)

		# Sello octogonal limpio de 3 capas (tinta -> aro del clan -> centro oscuro legible)
		var rim_col := (
			GameData.COLOR_SPECTRAL.lightened(0.32)
			if owner == GameData.OWNER_PLAYER
			else (ThemeFactory.PARCHMENT_TEXT if is_selected else clan_col.lightened(0.28))
		)
		draw_colored_polygon(_make_octagon_points(center, radius), ThemeFactory.INK_HARD)
		draw_colored_polygon(_make_octagon_points(center, radius - 1.6), rim_col)
		draw_colored_polygon(_make_octagon_points(center, radius - 3.1), fill_col)

		# Número de unidades de guarnición centrado (estilo Risk: cuenta clara de tropas; '?' bajo niebla)
		var has_intel := GameState.map.has_exact_intel(r)
		var intel_cycles := int(r.get("intel_cycles", 0))
		var g_dict: Dictionary = r.get("garrison", {})
		var unit_total := int(g_dict.get("front", 0)) + int(g_dict.get("ranged", 0)) + int(g_dict.get("flank", 0)) + int(g_dict.get("legendary", 0))
		if font != null:
			var pwr_text := str(unit_total) if has_intel else "?"
			var pwr_px := 11 if radius < 13.5 else (12 if compact else 13)
			var pwr_size := font.get_string_size(pwr_text, HORIZONTAL_ALIGNMENT_CENTER, -1, pwr_px)
			var pwr_col := (GameData.COLOR_PARCHMENT if owner != GameData.OWNER_PLAYER else Color("#F5F1E3")) if has_intel else GameData.COLOR_AMBER.lightened(0.15)
			draw_string(font, center + Vector2(-pwr_size.x * 0.5 + 1.0, 4.8), pwr_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pwr_px, ThemeFactory.INK_HARD)
			draw_string(font, center + Vector2(-pwr_size.x * 0.5, 4.0), pwr_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pwr_px, pwr_col)

		# Indicador sutil de inteligencia activa en regiones exploradas/asaltadas
		if intel_cycles > 0 and owner != GameData.OWNER_PLAYER and owner != GameData.OWNER_ALLY:
			var eye_pos := center + Vector2(0.0, -radius * 0.92)
			draw_circle(eye_pos, 3.4, ThemeFactory.INK_HARD)
			draw_circle(eye_pos, 2.2, GameData.COLOR_SPECTRAL.lightened(0.18))

		# Sello periférico de recurso: solo selectivo (al hacer hover, seleccionar o acercar zoom) para evitar caos visual
		var is_key_res := show_all_badges or show_all_labels_mode or is_selected or is_hovered
		if is_key_res:
			var res_pos := center + Vector2(radius * 0.78, radius * 0.68)
			var res_r := clampf(radius * 0.43, 5.8, 8.8)
			var spec_col := _get_specialty_color(specialty)
			draw_colored_polygon(_make_octagon_points(res_pos + Vector2(1.2, 1.2), res_r), ThemeFactory.INK_SHADOW)
			draw_colored_polygon(_make_octagon_points(res_pos, res_r), ThemeFactory.INK_HARD)
			draw_colored_polygon(_make_octagon_points(res_pos, res_r - 1.3), Color("#1C1714"))
			_draw_polygon_outline(_make_octagon_points(res_pos, res_r - 1.3), spec_col, 1.1)
			var icon_sz := res_r * 1.30
			draw_texture_rect(_get_specialty_icon(specialty), Rect2(res_pos - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz)), false)

		# Blasón de Base del Clan (arriba-izquierda)
		if is_clan_base:
			var ratio := clampf(float(GameState.clan.base_integrity) / float(maxi(1, GameState.clan.base_max_integrity)), 0.0, 1.0)
			var arc_col := GameData.COLOR_BLOOD.lightened(0.22) if ratio < 0.5 else (GameData.COLOR_SPECTRAL if GameState.clan.is_settling() else GameData.COLOR_AMBER)
			var b_pos := center + Vector2(-radius * 0.80, -radius * 0.78)
			var b_r := clampf(radius * 0.48, 6.8, 9.8)
			draw_colored_polygon(_make_octagon_points(b_pos + Vector2(1.3, 1.3), b_r), ThemeFactory.INK_SHADOW)
			draw_colored_polygon(_make_octagon_points(b_pos, b_r), ThemeFactory.INK_HARD)
			draw_colored_polygon(_make_octagon_points(b_pos, b_r - 1.4), arc_col.darkened(0.26))
			_draw_polygon_outline(_make_octagon_points(b_pos, b_r - 1.4), arc_col.lightened(0.18), 1.0)
			var bi := b_r * 1.30
			draw_texture_rect(_icon_base, Rect2(b_pos - Vector2(bi * 0.5, bi * 0.5), Vector2(bi, bi)), false)

		# Sello de Protección / Tregua (abajo-izquierda): indica de un vistazo cuántos ciclos faltan para poder atacar
		var truce_c := int(r.get("truce_cycles", 0))
		if truce_c > 0 and font != null:
			var t_txt := "P%dc" % truce_c
			var t_px := 8 if compact else 9
			var t_sz := font.get_string_size(t_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px)
			var t_w := t_sz.x + 7.0
			var t_h := 13.0 if compact else 14.0
			var t_pos := center + Vector2(-radius - t_w * 0.45, radius * 0.35)
			var t_box := Rect2(t_pos, Vector2(t_w, t_h))
			draw_rect(Rect2(t_box.position + Vector2(1.2, 1.2), t_box.size), ThemeFactory.INK_SHADOW, true)
			draw_rect(t_box, Color("#222B33"), true)
			draw_rect(t_box, GameData.COLOR_SEA.lightened(0.35), false, 1.3)
			draw_string(font, Vector2(t_box.position.x + 3.5, t_box.position.y + t_h - 3.5), t_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px, ThemeFactory.PARCHMENT_TEXT)

		# Sello de Puerto / Muelle (selectivo en vista limpia: hover/selección/zoom)
		if is_port and (show_all_badges or show_all_labels_mode or is_selected or is_hovered):
			var p_pos := center + Vector2(radius * 0.78, -radius * 0.76)
			var p_r := clampf(radius * 0.42, 5.8, 8.6)
			draw_colored_polygon(_make_octagon_points(p_pos + Vector2(1.2, 1.2), p_r), ThemeFactory.INK_SHADOW)
			draw_colored_polygon(_make_octagon_points(p_pos, p_r), ThemeFactory.INK_HARD)
			draw_colored_polygon(_make_octagon_points(p_pos, p_r - 1.3), GameData.COLOR_SEA.darkened(0.16))
			_draw_polygon_outline(_make_octagon_points(p_pos, p_r - 1.3), GameData.COLOR_SEA.lightened(0.30), 1.0)
			_draw_anchor_glyph(p_pos, p_r * 0.54, ThemeFactory.PARCHMENT_TEXT)


func _draw_selected_movement_guides(positions: Dictionary, radius: float) -> void:
	## Cuando seleccionas una región propia, muestra visualmente de dónde a dónde puedes pasar tropas (refuerzos)
	## y qué fronteras adyacentes puedes atacar.
	var sel_id := GameState.selected_region_id
	if sel_id == "" or not positions.has(sel_id):
		return
	var sel_r := GameState.map.get_region(sel_id)
	if sel_r.is_empty() or str(sel_r.get("owner", "")) != GameData.OWNER_PLAYER:
		return
	var p_from: Vector2 = positions[sel_id]

	# 1. Destinos propios conectados (refuerzos en tránsito)
	for cand in GameState.map.get_player_regions():
		var cid := str(cand["id"])
		if cid == sel_id or not positions.has(cid):
			continue
		var path := GameState.map.find_clan_path("clan_circulo_ceniza", sel_id, cid)
		if path.is_empty():
			continue
		for i in range(path.size() - 1):
			var a_id := path[i]
			var b_id := path[i + 1]
			if positions.has(a_id) and positions.has(b_id):
				var pa: Vector2 = positions[a_id]
				var pb: Vector2 = positions[b_id]
				_draw_dashed_line(pa, pb, GameData.COLOR_SPECTRAL.lightened(0.28) * Color(1, 1, 1, 0.72), 2.4, 8.0)

	# 2. Fronteras adyacentes atacables desde la región seleccionada
	for nb_raw in sel_r.get("neighbors", []):
		var nid := str(nb_raw)
		if not positions.has(nid):
			continue
		var nb := GameState.map.get_region(nid)
		if nb.is_empty():
			continue
		var nb_owner := str(nb.get("owner", ""))
		if nb_owner != GameData.OWNER_PLAYER and nb_owner != GameData.OWNER_ALLY and int(nb.get("truce_cycles", 0)) == 0 and GameState.map.get_frontier_truce(sel_id, nid) == 0:
			var p_to: Vector2 = positions[nid]
			draw_line(p_from, p_to, GameData.COLOR_BLOOD.lightened(0.20) * Color(1, 1, 1, 0.45), 2.0, true)
			_draw_dashed_ring(p_to, radius + 5.2, GameData.COLOR_BLOOD.lightened(0.28), 1.8, 10)


func _draw_frontier_truces(positions: Dictionary, font: Font, compact: bool) -> void:
	## Dibuja un sello azul-acero 'P2c' sobre cada frontera específica que esté en tiempo de protección.
	if font == null:
		return
	var f_px := 8 if compact else 9
	for fk_raw in GameState.map.frontier_truces.keys():
		var cycles := int(GameState.map.frontier_truces[fk_raw])
		if cycles <= 0:
			continue
		var parts := str(fk_raw).split("->")
		if parts.size() != 2:
			continue
		var sid := parts[0]
		var tid := parts[1]
		if not positions.has(sid) or not positions.has(tid):
			continue
		var pa: Vector2 = positions[sid]
		var pb: Vector2 = positions[tid]
		_draw_dashed_line(pa, pb, GameData.COLOR_SEA.lightened(0.32), 2.4, 6.0)
		var mid := pa.lerp(pb, 0.5)
		var txt := "P%dc" % cycles
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px).x
		var bw := tw + 8.0
		var bh := 13.0 if compact else 14.0
		var box := Rect2(mid - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
		draw_rect(Rect2(box.position + Vector2(1.2, 1.2), box.size), ThemeFactory.INK_SHADOW, true)
		draw_rect(box, Color("#1D2A34"), true)
		draw_rect(box, GameData.COLOR_SEA.lightened(0.42), false, 1.4)
		draw_string(font, Vector2(box.position.x + 4.0, box.position.y + bh - 3.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px, ThemeFactory.PARCHMENT_TEXT)


func _draw_hover_status_bar(region_id: String, legend_h: float, font: Font, compact: bool) -> void:
	## Franja discreta de 1 sola línea anclada en el borde inferior (sobre la leyenda) para identificar
	## la subzona/región bajo el cursor SIN tapar jamás el mapa. Los detalles completos se muestran al clicar en el Inspector.
	var r := GameState.map.get_region(region_id)
	if r.is_empty():
		return
	if not GameState.map.is_region_discovered(region_id, "clan_circulo_ceniza"):
		var fog_line := "TERRITORIO EN NIEBLA (?) · Envía exploración o desembarco naval para descubrir"
		var f_px_fog := 10 if compact else 11
		var f_sz := font.get_string_size(fog_line, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px_fog)
		var f_w := minf(size.x - 16.0, f_sz.x + 20.0)
		var f_h := 22.0
		var f_box := Rect2(Vector2((size.x - f_w) * 0.5, size.y - legend_h - f_h - 6.0), Vector2(f_w, f_h))
		draw_rect(f_box, Color(0.07, 0.065, 0.065, 0.94), true)
		draw_rect(f_box, GameData.COLOR_MUTED.darkened(0.25), false, 1.2)
		draw_string(font, Vector2(f_box.position.x + 10.0, f_box.position.y + 15.0), fog_line, HORIZONTAL_ALIGNMENT_LEFT, f_w - 16.0, f_px_fog, GameData.COLOR_MUTED.lightened(0.22))
		return
	var owner := str(r.get("owner", GameData.OWNER_NEUTRAL))
	var vis := GameState.map.get_region_clan_visual(r)
	var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
	var biome_name := GameData.get_biome_display_name(biome_id)
	var border_col: Color = GameData.COLOR_SPECTRAL.lightened(0.18) if owner == GameData.OWNER_PLAYER else (vis["color"] as Color).lightened(0.16)

	var text_line := ""
	var mr_h := GameState.map.get_macro_region_for_region(region_id)
	if not mr_h.is_empty():
		var subs_h: Dictionary = mr_h.get("subzones", {})
		var ctrl_h := GameState.map.get_macro_region_control_state(str(mr_h["id"]), "clan_circulo_ceniza")
		if _hovered_subzone_key != "" and subs_h.has(_hovered_subzone_key):
			var hsub: Dictionary = subs_h[_hovered_subzone_key]
			var s_owner := str(hsub.get("owner", "neutral"))
			var s_rel := GameData.OWNER_PLAYER if s_owner == "clan_circulo_ceniza" else (GameData.OWNER_NEUTRAL if s_owner == "neutral" else GameData.OWNER_RIVAL)
			var s_vis := GameState.map.get_clan_visual(s_owner, s_rel)
			var s_owner_lbl := "Tu Clan" if s_owner == "clan_circulo_ceniza" else str(s_vis["name"])
			var s_res := str(hsub.get("base_resource", "stone"))
			var s_res_es := "Madera" if s_res == "wood" else ("Alimento" if s_res == "food" else "Piedra")
			border_col = GameData.COLOR_SPECTRAL.lightened(0.20) if s_owner == "clan_circulo_ceniza" else (s_vis["color"] as Color).lightened(0.18)

			var atk_tag := ""
			if s_owner == "clan_circulo_ceniza":
				atk_tag = "✓ Tuya"
			elif str(s_vis.get("relation", "")) == GameData.OWNER_ALLY:
				atk_tag = "Socio"
			else:
				var s_chk := GameState.map.can_attack_subzone(str(hsub.get("region_id", region_id)), _hovered_subzone_key)
				atk_tag = "✓ Atacable" if bool(s_chk["ok"]) else "✗ Sin frontera"

			if compact:
				text_line = "%s · %s · %s · %s" % [str(hsub["name"]), s_owner_lbl, biome_name, atk_tag]
			else:
				text_line = "%s (%s %d/%d) · %s · %s · +%d %s · %s" % [
					str(hsub["name"]).to_upper(),
					str(mr_h["name"]),
					int(ctrl_h["owned_count"]),
					int(ctrl_h["total_count"]),
					s_owner_lbl,
					biome_name,
					int(hsub.get("amount", 1)),
					s_res_es,
					atk_tag,
				]
		else:
			text_line = "%s · %s · %s (%d/%d)" % [
				str(r["name"]).to_upper(),
				"Tu Clan" if owner == GameData.OWNER_PLAYER else str(vis["name"]),
				biome_name,
				int(ctrl_h["owned_count"]),
				int(ctrl_h["total_count"]),
			]
	else:
		text_line = "%s · %s · %s" % [str(r["name"]).to_upper(), str(vis["name"]), biome_name]

	var f_px := 10 if compact else 11
	var max_bar_w := maxf(80.0, size.x - 24.0)
	var text_w := font.get_string_size(text_line, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px).x
	var bar_w := minf(max_bar_w, text_w + 18.0)
	var bar_h := 20.0 if compact else 22.0
	var bx := (size.x - bar_w) * 0.5
	var by := maxf(28.0, size.y - legend_h - bar_h - 6.0)
	var box := Rect2(Vector2(bx, by), Vector2(bar_w, bar_h))

	draw_rect(Rect2(box.position + Vector2(2.0, 2.0), box.size), ThemeFactory.INK_SHADOW, true)
	draw_rect(box, Color(0.085, 0.07, 0.06, 0.92), true)
	draw_rect(box, border_col, false, 1.5)
	draw_string(
		font,
		Vector2(box.position.x + 9.0, box.position.y + bar_h - 6.0),
		text_line,
		HORIZONTAL_ALIGNMENT_LEFT,
		bar_w - 16.0,
		f_px,
		ThemeFactory.PARCHMENT_TEXT
	)


func _draw_current_weather_layer(rect: Rect2) -> void:
	## Dibuja la atmósfera del ciclo ACTUAL (nevada activa, lluvia, noche) sin mostrar pronósticos futuros.
	var env := GameState.get_current_environment()
	var w_id := str(env["weather_id"])
	var tod := str(env["time_of_day"])

	if tod == "night":
		draw_rect(rect, Color(0.03, 0.05, 0.11, 0.14), true)
	elif w_id == "sun":
		draw_rect(rect, Color(0.95, 0.78, 0.42, 0.045), true)

	if w_id == "snow":
		# Nevada activa sobre el mapa: copos y finas ráfagas grabadas deterministas
		var count := 68
		for i in range(count):
			var hx := _hash_float("snow_x_%d_%d" % [i, GameState.cycle])
			var hy := _hash_float("snow_y_%d_%d" % [i, GameState.cycle])
			var hs := _hash_float("snow_s_%d" % i)
			var pt := Vector2(rect.position.x + 12.0 + hx * maxf(10.0, rect.size.x - 24.0), rect.position.y + 28.0 + hy * maxf(10.0, rect.size.y - 56.0))
			var rad := 1.2 + hs * 1.6
			draw_circle(pt, rad, Color(0.92, 0.96, 1.0, 0.38 + hs * 0.28))
			if i % 4 == 0:
				draw_line(pt, pt + Vector2(-4.0, 5.5), Color(0.88, 0.94, 0.99, 0.22), 1.0, true)
	elif w_id == "rain":
		var r_count := 46
		for i in range(r_count):
			var hx := _hash_float("rain_x_%d_%d" % [i, GameState.cycle])
			var hy := _hash_float("rain_y_%d_%d" % [i, GameState.cycle])
			var pt := Vector2(rect.position.x + 12.0 + hx * maxf(10.0, rect.size.x - 24.0), rect.position.y + 28.0 + hy * maxf(10.0, rect.size.y - 56.0))
			draw_line(pt, pt + Vector2(-4.5, 11.0), Color(0.62, 0.76, 0.85, 0.22), 1.0, true)


func _draw_in_transit_reinforcements(positions: Dictionary) -> void:
	for entry in GameState.map.in_transit_reinforcements:
		var from_id := str(entry.get("last_safe_region_id", entry.get("origin_region_id", "")))
		var to_id := str(entry.get("target_region_id", ""))
		if not positions.has(from_id) or not positions.has(to_id):
			continue
		var a: Vector2 = positions[from_id]
		var b: Vector2 = positions[to_id]
		var vis := GameState.map.get_clan_visual(str(entry.get("clan_id", "")))
		var col: Color = (vis.get("color", GameData.COLOR_SPECTRAL) as Color).lightened(0.22)
		_draw_dashed_line(a, b, ThemeFactory.INK_HARD, 3.8, 7.0)
		_draw_dashed_line(a, b, col, 2.0, 7.0)
		var mid := a.lerp(b, 0.52)
		var dir := (b - a).normalized()
		if dir.length() > 0.01:
			var perp := Vector2(-dir.y, dir.x)
			var tri := PackedVector2Array([mid + dir * 6.0, mid - dir * 4.0 + perp * 4.5, mid - dir * 4.0 - perp * 4.5])
			draw_colored_polygon(tri, ThemeFactory.INK_HARD)
			var inner_tri := PackedVector2Array([mid + dir * 4.4, mid - dir * 2.8 + perp * 3.0, mid - dir * 2.8 - perp * 3.0])
			draw_colored_polygon(inner_tri, col)


func _draw_siege_banners(positions: Dictionary, radius: float, compact: bool, font: Font) -> void:
	## Dibuja sobre cada región disputada las Banderas de Asedio activas (color del clan + % 0..100 + alerta frontera perdida).
	if font == null:
		return
	var f_px := 9 if compact else 10
	var pill_h := 14.0 if compact else 16.0
	var gap := 2.5

	for r in GameState.map.regions:
		var rid := str(r["id"])
		if not positions.has(rid):
			continue
		if not GameState.map.is_region_discovered(rid, "clan_circulo_ceniza"):
			continue
		var banners := GameState.map.get_sorted_siege_banners(r)
		if banners.is_empty():
			continue
		var center: Vector2 = positions[rid]
		var max_show := mini(banners.size(), 3)
		var base_y := center.y - radius - 8.0

		for idx in range(max_show):
			var b: Dictionary = banners[idx]
			var cid := str(b.get("clan_id", ""))
			var prog := clampf(float(b.get("progress", 0.0)), 0.0, 100.0)
			var border_lost := bool(b.get("border_lost", false))
			var vis := GameState.map.get_clan_visual(cid)
			var tag := str(vis.get("short_tag", "CL"))
			var col: Color = vis.get("color", GameData.COLOR_AMBER)
			var txt := "%s %d%%%s" % [tag, int(round(prog)), " !" if border_lost else ""]
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px).x
			var pill_w := maxf(44.0, tw + 14.0)
			var py := base_y - float(idx + 1) * (pill_h + gap)
			var px := clampf(center.x - pill_w * 0.5, 8.0, maxf(8.0, size.x - pill_w - 8.0))
			py = clampf(py, 26.0, maxf(26.0, size.y - pill_h - 26.0))
			var box := Rect2(Vector2(px, py), Vector2(pill_w, pill_h))

			# Sombra sólida y cuerpo de estandarte grabado
			draw_rect(Rect2(box.position + Vector2(1.5, 1.5), box.size), ThemeFactory.INK_SHADOW, true)
			draw_rect(box, Color("#171310"), true)
			# Barra de progreso interior (0..100%) con color del clan
			var fill_w := (box.size.x - 4.0) * (prog / 100.0)
			var fill_rect := Rect2(Vector2(box.position.x + 2.0, box.end.y - 4.0), Vector2(fill_w, 2.5))
			draw_rect(fill_rect, col.lightened(0.18), true)
			# Mástil cromático lateral
			draw_rect(Rect2(box.position + Vector2(1.5, 1.5), Vector2(3.0, box.size.y - 3.0)), col, true)
			# Borde de tinta (rojo/ámbar si perdió frontera)
			var border_col := GameData.COLOR_BLOOD.lightened(0.22) if border_lost else col.lightened(0.10)
			draw_rect(box, border_col, false, 1.4 if border_lost else 1.2)
			var text_col := GameData.COLOR_AMBER.lightened(0.15) if border_lost else ThemeFactory.PARCHMENT_TEXT
			draw_string(font, Vector2(box.position.x + 7.5, box.position.y + pill_h - 4.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px, text_col)


func _draw_macro_zone_watermarks(font: Font, map_bounds: Rect2, safe_rect: Rect2, compact: bool) -> void:
	var zones := GameState.map.get_macro_zone_centroids()
	var px := 9 if compact else 11
	for z in zones:
		var pt := _world_to_screen(z["pos"] as Vector2, map_bounds, safe_rect)
		var txt := str(z["name"]).to_upper()
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var tx := clampf(pt.x - tw * 0.5, 16.0, maxf(16.0, size.x - tw - 16.0))
		var ty := clampf(pt.y - 20.0, 42.0, size.y - 46.0)
		draw_string(font, Vector2(tx + 1.0, ty + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.03, 0.025, 0.02, 0.65))
		draw_string(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.90, 0.84, 0.72, 0.34))


func _draw_cartographic_grid(rect: Rect2, legend_h: float) -> void:
	var grid_col := Color(0.86, 0.84, 0.76, 0.026)
	var tick_col := Color(0.81, 0.63, 0.27, 0.22)
	var bottom_limit := size.y - legend_h - 6.0
	var gx := 64.0
	while gx < size.x - 8.0:
		draw_line(Vector2(gx, 8.0), Vector2(gx, bottom_limit), grid_col, 1.0)
		draw_line(Vector2(gx, 6.5), Vector2(gx, 11.5), tick_col, 1.0)
		gx += 64.0
	var gy := 64.0
	while gy < bottom_limit:
		draw_line(Vector2(8.0, gy), Vector2(size.x - 8.0, gy), grid_col, 1.0)
		draw_line(Vector2(6.5, gy), Vector2(11.5, gy), tick_col, 1.0)
		draw_line(Vector2(rect.end.x - 11.5, gy), Vector2(rect.end.x - 6.5, gy), tick_col, 1.0)
		gy += 64.0


# ---------------------------------------------------------------------------
# Primitivas de relieve, curvas, sellos y leyenda
# ---------------------------------------------------------------------------
func _draw_mountain_glyph(p: Vector2, s: float, col: Color, shadow_col: Color) -> void:
	var peak := PackedVector2Array([p + Vector2(-s, s * 0.65), p + Vector2(0, -s * 0.55), p + Vector2(s, s * 0.65)])
	draw_polyline(peak, shadow_col, 2.1, true)
	draw_polyline(peak, col, 1.2, true)
	draw_line(p + Vector2(0.0, -s * 0.45), p + Vector2(s * 0.35, s * 0.55), col, 1.0, true)


func _draw_forest_glyph(p: Vector2, s: float, col: Color, shadow_col: Color) -> void:
	var offsets: Array[Vector2] = [Vector2(-s * 0.55, 2.0), Vector2(0.0, -1.5), Vector2(s * 0.55, 2.0)]
	for o in offsets:
		var t := p + o
		draw_line(t + Vector2(0, -s * 0.50), t + Vector2(0, s * 0.40), shadow_col, 1.8, true)
		draw_line(t + Vector2(0, -s * 0.50), t + Vector2(0, s * 0.40), col, 1.1, true)
		draw_polyline(PackedVector2Array([t + Vector2(-s * 0.34, 0.0), t + Vector2(0, -s * 0.52), t + Vector2(s * 0.34, 0.0)]), col, 1.0, true)


func _draw_marsh_glyph(p: Vector2, s: float, col: Color) -> void:
	draw_line(p + Vector2(-s * 0.7, 2.0), p + Vector2(s * 0.7, 2.0), col, 1.1, true)
	draw_line(p + Vector2(-s * 0.4, 5.0), p + Vector2(s * 0.45, 5.0), col, 1.0, true)
	draw_line(p + Vector2(-s * 0.25, 2.0), p + Vector2(-s * 0.35, -s * 0.45), col, 1.0, true)
	draw_line(p + Vector2(s * 0.20, 2.0), p + Vector2(s * 0.30, -s * 0.40), col, 1.0, true)


func _draw_rift_glyph(p: Vector2, s: float, col: Color, shadow_col: Color) -> void:
	var shard := PackedVector2Array([p + Vector2(-s * 0.38, s * 0.5), p + Vector2(0, -s * 0.75), p + Vector2(s * 0.38, s * 0.5)])
	draw_polyline(shard, shadow_col, 2.1, true)
	draw_polyline(shard, col, 1.2, true)
	draw_line(p + Vector2(0, -s * 0.55), p + Vector2(0, s * 0.45), col, 1.0, true)


func _draw_mesa_glyph(p: Vector2, s: float, col: Color, shadow_col: Color) -> void:
	var mesa := PackedVector2Array([p + Vector2(-s * 0.85, s * 0.45), p + Vector2(-s * 0.42, -s * 0.32), p + Vector2(s * 0.42, -s * 0.32), p + Vector2(s * 0.85, s * 0.45)])
	draw_polyline(mesa, shadow_col, 2.0, true)
	draw_polyline(mesa, col, 1.1, true)


func _draw_hill_glyph(p: Vector2, s: float, col: Color) -> void:
	draw_arc(p + Vector2(0, s * 0.45), s * 0.82, -PI * 0.82, -PI * 0.18, 7, col, 1.2, true)


func _subdivide_catmull(pts: PackedVector2Array, segs_per_span: int) -> PackedVector2Array:
	var n := pts.size()
	if n < 3:
		return pts
	var out := PackedVector2Array()
	for i in range(n - 1):
		var p0 := pts[maxi(0, i - 1)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(n - 1, i + 2)]
		for s in range(segs_per_span):
			var t := float(s) / float(segs_per_span)
			var t2 := t * t
			var t3 := t2 * t
			var pt := 0.5 * (
				(2.0 * p1)
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(pt)
	out.append(pts[n - 1])
	return out


func _nearest_point_on_polyline(target: Vector2, poly: PackedVector2Array) -> Vector2:
	var best := target
	var best_d := 999999.0
	for i in range(poly.size() - 1):
		var cand := Geometry2D.get_closest_point_to_segment(target, poly[i], poly[i + 1])
		var d := target.distance_to(cand)
		if d < best_d:
			best_d = d
			best = cand
	return best


func _draw_siege_frame(center: Vector2, half: float, col: Color) -> void:
	_draw_dashed_ring(center, half - 1.6, col, 1.6, 10)
	var arm := clampf(half * 0.38, 5.2, 9.5)
	var corners: Array[Array] = [
		[Vector2(-half, -half), Vector2(arm, 0), Vector2(0, arm)],
		[Vector2(half, -half), Vector2(-arm, 0), Vector2(0, arm)],
		[Vector2(-half, half), Vector2(arm, 0), Vector2(0, -arm)],
		[Vector2(half, half), Vector2(-arm, 0), Vector2(0, -arm)],
	]
	for c in corners:
		var v: Vector2 = center + (c[0] as Vector2)
		var pts := PackedVector2Array([v + (c[1] as Vector2), v, v + (c[2] as Vector2)])
		draw_polyline(pts, ThemeFactory.INK_HARD, 4.0, true)
		draw_polyline(pts, col, 1.8, true)


func _make_octagon_points(center: Vector2, r: float, angle_offset: float = PI * 0.125) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(8):
		var a := angle_offset + float(i) * (TAU / 8.0)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


func _draw_polygon_outline(pts: PackedVector2Array, col: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var closed := PackedVector2Array()
	for p in pts:
		closed.append(p)
	closed.append(pts[0])
	draw_polyline(closed, col, width, true)


func _draw_directional_chevron(pos: Vector2, dir: Vector2, sz: float, col: Color) -> void:
	var d := dir.normalized()
	var perp := d.orthogonal()
	var tip := pos + d * (sz * 0.72)
	var back_l := pos - d * (sz * 0.55) + perp * (sz * 0.65)
	var back_r := pos - d * (sz * 0.55) - perp * (sz * 0.65)
	var chev := PackedVector2Array([back_l, tip, back_r])
	draw_polyline(chev, ThemeFactory.INK_HARD, 4.0, true)
	draw_polyline(chev, col.lightened(0.22), 1.8, true)


func _build_legend_layout(font: Font, compact: bool) -> Dictionary:
	var items: Array[Array] = []
	var clans := GameState.map.get_present_clans_summary()
	var shown_clans := 0
	for c in clans:
		if str(c["relation"]) == GameData.OWNER_NEUTRAL:
			continue
		if shown_clans >= (3 if compact else 5):
			break
		var lbl := str(c["short_tag"]) if compact else str(c["name"]).split(" ")[0]
		if str(c["relation"]) == GameData.OWNER_PLAYER:
			lbl = "Tu Clan"
		items.append([c["color"], lbl])
		shown_clans += 1

	items.append([GameData.COLOR_AMBER, "Ruta/Base"])
	items.append([GameData.COLOR_SEA, "Mar/Río"])
	items.append([GameData.COLOR_BLOOD, "Asedio/Corte"])

	var font_px := 10 if compact else 11
	var row_h := 15.0 if compact else 16.0
	var max_x := maxf(120.0, size.x - 14.0)
	var rows: Array[Array] = [[]]
	var cur_x := 14.0

	for it in items:
		var txt := str(it[1])
		var w := (font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x if font != null else float(txt.length() * 6)) + 20.0
		if cur_x + w > max_x and not (rows[rows.size() - 1] as Array).is_empty():
			rows.append([])
			cur_x = 14.0
		(rows[rows.size() - 1] as Array).append([it[0], txt, w])
		cur_x += w

	var strip_h := float(rows.size()) * row_h + 8.0
	return {"rows": rows, "strip_h": strip_h, "row_h": row_h, "font_px": font_px}


func _draw_legend(font: Font, info: Dictionary) -> void:
	var rows: Array = info["rows"]
	var strip_h := float(info["strip_h"])
	var row_h := float(info["row_h"])
	var font_px := int(info["font_px"])

	var strip_rect := Rect2(Vector2(6.0, size.y - strip_h - 4.0), Vector2(size.x - 12.0, strip_h))
	draw_rect(strip_rect, Color(0.065, 0.055, 0.048, 0.94), true)
	draw_line(strip_rect.position, Vector2(strip_rect.end.x, strip_rect.position.y), Color(0.81, 0.63, 0.27, 0.34), 1.0)

	var start_y := strip_rect.position.y + 13.0
	for r_idx in range(rows.size()):
		var y := start_y + float(r_idx) * row_h
		var cx := 14.0
		for entry in rows[r_idx]:
			var swatch_c := Vector2(cx + 4.0, y - 3.5)
			draw_colored_polygon(_make_octagon_points(swatch_c, 3.8), entry[0])
			draw_string(font, Vector2(cx + 11.0, y), str(entry[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, GameData.COLOR_MUTED)
			cx += float(entry[2]) + (0.0 if _is_compact() else 4.0)


func _draw_anchor_glyph(c: Vector2, s: float, col: Color) -> void:
	draw_line(c + Vector2(0, -s * 0.75), c + Vector2(0, s * 0.85), col, 1.4, true)
	draw_line(c + Vector2(-s * 0.55, -s * 0.25), c + Vector2(s * 0.55, -s * 0.25), col, 1.3, true)
	draw_arc(c + Vector2(0, s * 0.15), s * 0.72, 0.2, PI - 0.2, 8, col, 1.4, true)


func _draw_corner_ornaments(r: Rect2, arm: float, col: Color) -> void:
	var tl := r.position
	var tr := Vector2(r.end.x, r.position.y)
	var bl := Vector2(r.position.x, r.end.y)
	var br := r.end
	draw_line(tl, tl + Vector2(arm, 0), col, 2.0)
	draw_line(tl, tl + Vector2(0, arm), col, 2.0)
	draw_line(tr, tr + Vector2(-arm, 0), col, 2.0)
	draw_line(tr, tr + Vector2(0, arm), col, 2.0)
	draw_line(bl, bl + Vector2(arm, 0), col, 2.0)
	draw_line(bl, bl + Vector2(0, -arm), col, 2.0)
	draw_line(br, br + Vector2(-arm, 0), col, 2.0)
	draw_line(br, br + Vector2(0, -arm), col, 2.0)


func _draw_dashed_line(a: Vector2, b: Vector2, col: Color, width: float, dash: float) -> void:
	var dist := a.distance_to(b)
	if dist < 1.0:
		return
	var dir := (b - a) / dist
	var pos := 0.0
	while pos < dist:
		var seg_end := minf(pos + dash, dist)
		draw_line(a + dir * pos, a + dir * seg_end, col, width, true)
		pos += dash * 1.8


func _draw_dashed_ring(center: Vector2, r: float, col: Color, width: float, segments: int) -> void:
	var step := TAU / float(segments)
	for i in range(segments):
		var a0 := float(i) * step
		draw_arc(center, r, a0, a0 + step * 0.55, 6, col, width, true)


func _draw_cut_seal(center: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(_make_octagon_points(center + Vector2(1.5, 1.5), r), ThemeFactory.INK_SHADOW)
	draw_colored_polygon(_make_octagon_points(center, r), ThemeFactory.INK_HARD)
	draw_colored_polygon(_make_octagon_points(center, r - 1.4), Color("#2F1312"))
	_draw_polygon_outline(_make_octagon_points(center, r - 1.4), col, 1.1)
	var h := r * 0.45
	draw_line(center + Vector2(-h, -h), center + Vector2(h, h), col, 2.0, true)
	draw_line(center + Vector2(h, -h), center + Vector2(-h, h), col, 2.0, true)


func _draw_diamond(center: Vector2, half: float, col: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -half),
		center + Vector2(half, 0),
		center + Vector2(0, half),
		center + Vector2(-half, 0),
	])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), ThemeFactory.INK_HARD, 1.5, true)


func _draw_coastal_sea_lane(ctrl_pts: PackedVector2Array, col: Color, operating: bool, is_cut: bool) -> void:
	## Travesía marítima discontinua estilo carta náutica grabada que rodea la costa por mar abierto.
	var smooth := _subdivide_catmull(ctrl_pts, 8)
	var n := smooth.size()
	if n < 2:
		return
	for i in range(n - 1):
		if i % 2 == 0:
			draw_line(smooth[i], smooth[i + 1], ThemeFactory.INK_HARD * Color(1, 1, 1, 0.85), 4.4 if operating else 4.0, true)
			draw_line(smooth[i], smooth[i + 1], col, 2.0 if operating else 1.8, true)

	var mid_idx := n / 2
	var mid_pt := smooth[mid_idx]
	if operating:
		var idx_a := clampi(n / 3, 1, n - 2)
		var idx_b := clampi((n * 2) / 3, 1, n - 2)
		var chevron_idxs: Array[int] = [idx_a, idx_b]
		for idx in chevron_idxs:
			var tang := smooth[idx + 1] - smooth[idx - 1]
			if tang.length() > 0.1:
				_draw_directional_chevron(smooth[idx], tang, 4.8, col)
		_draw_diamond(mid_pt, 4.6, col)
	elif is_cut:
		_draw_cut_seal(mid_pt, 7.8, GameData.COLOR_BLOOD.lightened(0.24))


func _draw_quadratic_arc(p0: Vector2, p1: Vector2, p2: Vector2, col: Color, operating: bool, is_cut: bool) -> void:
	var steps := 20
	var prev := p0
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var inv := 1.0 - t
		var pt := inv * inv * p0 + 2.0 * inv * t * p1 + t * t * p2
		if i % 2 == 1 or (operating and not is_cut):
			draw_line(prev, pt, ThemeFactory.INK_HARD, 5.8 if operating else 4.8, true)
			draw_line(prev, pt, col, 2.6 if operating else 2.0, true)
			if operating and i % 2 == 1:
				draw_line(prev, pt, ThemeFactory.PARCHMENT_TEXT * Color(1, 1, 1, 0.36), 1.0, true)
		prev = pt

	if operating:
		var arrow_ts: Array[float] = [0.30, 0.70]
		for t_arrow in arrow_ts:
			var inv_a := 1.0 - t_arrow
			var pt_a := inv_a * inv_a * p0 + 2.0 * inv_a * t_arrow * p1 + t_arrow * t_arrow * p2
			var tang := 2.0 * inv_a * (p1 - p0) + 2.0 * t_arrow * (p2 - p1)
			if tang.length() > 0.1:
				_draw_directional_chevron(pt_a, tang, 5.2, col)
		var mid := 0.25 * p0 + 0.5 * p1 + 0.25 * p2
		_draw_diamond(mid, 4.8, col)
	elif is_cut:
		var mid := 0.25 * p0 + 0.5 * p1 + 0.25 * p2
		_draw_cut_seal(mid, 7.8, GameData.COLOR_BLOOD.lightened(0.24))


func _clamp_vec(v: Vector2, min_v: Vector2, max_v: Vector2) -> Vector2:
	return Vector2(clampf(v.x, min_v.x, max_v.x), clampf(v.y, min_v.y, max_v.y))


func _hash_float(key: String) -> float:
	var h := int(key.hash()) & 0x7FFFFFFF
	return float(h % 10000) / 10000.0
