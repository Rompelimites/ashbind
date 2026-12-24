class_name MapSystem
extends RefCounted
## Gestión territorial dinámica de Zora: regiones, puertos/muelles, clanes
## registrables en tiempo de ejecución, fronteras dinámicas, límites adaptables del mapa,
## caminos comerciales ponderados por riesgo, tregua de asedio y presión rival.

var regions: Array[Dictionary] = []
var macro_regions: Array[Dictionary] = []
var custom_clans: Dictionary = {}
var in_transit_reinforcements: Array[Dictionary] = []
var frontier_truces: Dictionary = {} # "source_id->target_id" -> cycles_remaining
var discovered_regions_by_clan: Dictionary = {} # clan_id -> Array[String]
var fog_visual_enabled: bool = true
var anchored_regions: Dictionary = {} # region_id -> { "clan_id", "anchored_cycle", "incursions_launched" }
var _next_reinforcement_id: int = 1
var _buffered_events: Array[Dictionary] = []
var _subzone_adj_cache_sig: String = ""
var _subzone_adj_cache: Dictionary = {} # "mr_id|subzone_key" -> {"regions": Array[String], "siblings": Array[String]}


static func hash_unit(key: String) -> float:
	var h := int(key.hash()) & 0x7FFFFFFF
	return float(h % 10000) / 10000.0


static func get_subzone_base_angle(region_id: String) -> float:
	return (hash_unit(region_id + "_sub_ang") - 0.5) * 0.55 - PI * 0.5


func reset_defaults() -> void:
	custom_clans.clear()
	regions.clear()
	macro_regions.clear()
	in_transit_reinforcements.clear()
	frontier_truces.clear()
	discovered_regions_by_clan.clear()
	fog_visual_enabled = true
	anchored_regions.clear()
	_next_reinforcement_id = 1
	_buffered_events.clear()
	for raw in GameData.create_initial_regions():
		regions.append(_normalize_region(raw))
	ensure_all_six_biomes_present()
	for mr_raw in GameData.create_initial_macro_regions():
		macro_regions.append(_normalize_macro_region(mr_raw))
	_sync_regions_macro_metadata()
	init_fog_for_clan("clan_circulo_ceniza", GameData.INITIAL_CLAN_BASE_REGION_ID)


func init_fog_for_clan(clan_id: String, base_region_id: String) -> void:
	## Niebla inicial: Isla Santuario siempre visible + la Base del Clan y su entorno inmediato.
	var list: Array[String] = []
	if not get_region(GameData.SANCTUARY_REGION_ID).is_empty():
		list.append(GameData.SANCTUARY_REGION_ID)
	var base_r := get_region(base_region_id)
	if not base_r.is_empty():
		if not list.has(base_region_id):
			list.append(base_region_id)
		for nb in base_r.get("neighbors", []):
			var nid := str(nb)
			if nid != "" and not list.has(nid):
				list.append(nid)
	discovered_regions_by_clan[clan_id] = list


func is_sanctuary_region(region: Dictionary) -> bool:
	if region.is_empty():
		return false
	return bool(region.get("is_sanctuary", false)) or str(region.get("id", "")) == GameData.SANCTUARY_REGION_ID


func is_coastal_region(region: Dictionary) -> bool:
	## Único terreno habilitado para puertos y desembarco naval: Costa (`coast`).
	if region.is_empty() or is_sanctuary_region(region) or is_sea_region(region):
		return false
	var b := GameData.normalize_biome_id(str(region.get("biome", "")))
	return b == "coast"


func is_region_discovered(region_id: String, clan_id: String = "clan_circulo_ceniza", respect_fog_toggle: bool = true) -> bool:
	if respect_fog_toggle and not fog_visual_enabled:
		return true
	if region_id == GameData.SANCTUARY_REGION_ID:
		return true
	var reg := get_region(region_id)
	if is_sanctuary_region(reg):
		return true
	if not discovered_regions_by_clan.has(clan_id):
		return true
	var arr: Array = discovered_regions_by_clan[clan_id]
	return arr.has(region_id)


func get_discovered_regions(clan_id: String = "clan_circulo_ceniza") -> Array[String]:
	var out: Array[String] = []
	if not discovered_regions_by_clan.has(clan_id):
		return out
	for rid in discovered_regions_by_clan[clan_id]:
		out.append(str(rid))
	return out


func reveal_all_for_clan(clan_id: String = "clan_circulo_ceniza") -> int:
	var list: Array[String] = []
	for r in regions:
		list.append(str(r["id"]))
	discovered_regions_by_clan[clan_id] = list
	return list.size()


func is_sea_region(region: Dictionary) -> bool:
	if region.is_empty():
		return false
	if bool(region.get("is_sea", false)):
		return true
	return str(region.get("terrain_type", "")).to_lower() == "sea"


func get_region_crystal_yield(region: Dictionary) -> int:
	if region.is_empty():
		return 0
	var y: Dictionary = region.get("yields", {})
	if y.has("crystal"):
		return int(y["crystal"])
	return GameData.get_biome_crystal_yield(str(region.get("biome", "plains")))


func has_any_clan_base(region_id: String, player_base_id: String = "") -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"has_base": false, "clan_id": "", "clan_name": "", "is_rival": false}
	if player_base_id != "" and region_id == player_base_id:
		return {"has_base": true, "clan_id": "clan_circulo_ceniza", "clan_name": "Tu Clan", "is_rival": false}
	if bool(r.get("is_rival_base", false)) or str(r.get("clan_base_id", "")) != "":
		var r_cid := str(r.get("clan_base_id", get_region_clan_id(r)))
		var vis := get_clan_visual(r_cid, GameData.OWNER_RIVAL)
		return {"has_base": true, "clan_id": r_cid, "clan_name": str(vis["name"]), "short_tag": str(vis["short_tag"]), "is_rival": true}
	return {"has_base": false, "clan_id": "", "clan_name": "", "is_rival": false}


func discover_region(region_id: String, clan_id: String = "clan_circulo_ceniza", player_base_id: String = "") -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	if not discovered_regions_by_clan.has(clan_id):
		discovered_regions_by_clan[clan_id] = []
	var arr: Array = discovered_regions_by_clan[clan_id]
	var newly_discovered := not arr.has(region_id)
	if newly_discovered:
		arr.append(region_id)
	discovered_regions_by_clan[clan_id] = arr

	var biome_id := GameData.normalize_biome_id(str(r.get("biome", "plains")))
	var base_info := has_any_clan_base(region_id, player_base_id)
	var owner_str := str(r.get("owner", GameData.OWNER_NEUTRAL))
	var owner_cid := get_region_clan_id(r)
	var owner_vis := get_clan_visual(owner_cid, owner_str)
	var g: Dictionary = r.get("garrison", {})
	var g_total := int(g.get("front", 0)) + int(g.get("ranged", 0)) + int(g.get("flank", 0)) + int(g.get("legendary", 0))

	return {
		"ok": true,
		"newly_discovered": newly_discovered,
		"region_id": region_id,
		"region_name": str(r.get("name", region_id)),
		"biome": biome_id,
		"biome_name": GameData.get_biome_display_name(biome_id),
		"is_sea": is_sea_region(r),
		"crystal_yield": get_region_crystal_yield(r),
		"yields": (r.get("yields", {}) as Dictionary).duplicate(true),
		"owner": owner_str,
		"owner_clan_id": owner_cid,
		"owner_clan_name": str(owner_vis["name"]),
		"owner_clan_tag": str(owner_vis["short_tag"]),
		"is_occupied": owner_str != GameData.OWNER_NEUTRAL,
		"has_rival_base": bool(base_info.get("is_rival", false)),
		"base_info": base_info,
		"fortification": int(r.get("fortification", 0)),
		"garrison_total": g_total,
	}


func get_region_hop_distance(from_id: String, to_id: String) -> int:
	if from_id == "" or to_id == "":
		return -1
	if from_id == to_id:
		return 0
	var visited: Dictionary = {from_id: 0}
	var queue: Array[String] = [from_id]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var cur_d := int(visited[cur])
		var cr := get_region(cur)
		for nb in cr.get("neighbors", []):
			var nid := str(nb)
			if visited.has(nid):
				continue
			if nid == to_id:
				return cur_d + 1
			visited[nid] = cur_d + 1
			queue.append(nid)
	return -1


func is_region_anchored(region_id: String, clan_id: String = "clan_circulo_ceniza", base_id: String = "", base_radius: int = 1) -> bool:
	if anchored_regions.has(region_id):
		var a: Dictionary = anchored_regions[region_id]
		if str(a.get("clan_id", "")) == clan_id:
			return true
	var r := get_region(region_id)
	if r.is_empty() or get_region_clan_id(r) != clan_id:
		return false
	if base_id == "" or base_radius <= 0:
		return false
	var hops := get_region_hop_distance(base_id, region_id)
	return hops > base_radius


func anchor_region(region_id: String, clan_id: String, current_cycle: int) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	if not is_region_discovered(region_id, clan_id):
		return {"ok": false, "reason": "Debes descubrir la región antes de anclarla."}
	if is_sea_region(r):
		return {"ok": false, "reason": "No se puede anclar una región de mar."}
	anchored_regions[region_id] = {
		"clan_id": clan_id,
		"anchored_cycle": current_cycle,
		"incursions_launched": int((anchored_regions.get(region_id, {}) as Dictionary).get("incursions_launched", 0)),
	}
	return {"ok": true, "region_id": region_id, "message": "%s anclada: habilitada para incursiones de materiales (sin construcción principal)." % str(r.get("name", region_id))}


func can_build_in_region(region_id: String, clan_id: String, base_id: String, base_radius: int) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "code": "NOT_FOUND", "reason": "Región no encontrada."}
	if is_sanctuary_region(r):
		return {"ok": false, "code": "SANCTUARY_NO_BUILD", "reason": "Isla Santuario es un refugio común: no se pueden construir Relés ni Extractores en ella."}
	if not is_region_discovered(region_id, clan_id):
		return {"ok": false, "code": "FOG_UNDISCOVERED", "reason": "Región en niebla: envíale una marcha de exploración primero."}
	if is_sea_region(r):
		return {"ok": false, "code": "SEA_BLOCKED", "reason": "Bloqueo total: no se puede construir en regiones de mar."}
	if get_region_clan_id(r) != clan_id:
		return {"ok": false, "code": "NOT_OWNED", "reason": "Solo puedes construir en regiones controladas por tu clan."}
	if anchored_regions.has(region_id):
		return {"ok": false, "code": "ANCHORED_NO_BUILD", "reason": "Región anclada: sin construcción principal (útil para incursiones y paso de rutas)."}
	var hops := get_region_hop_distance(base_id, region_id)
	if base_radius <= 0 or hops < 0 or hops > base_radius:
		return {
			"ok": false,
			"code": "OUTSIDE_BASE_RADIUS",
			"hops": hops,
			"radius": base_radius,
			"reason": "Fuera del radio de construcción de tu Base (%d/%d saltos). Sube el nivel de Base o ánclala para incursiones." % [hops, base_radius],
		}
	return {"ok": true, "hops": hops, "radius": base_radius}


func register_clan(
	clan_id: String,
	display_name: String,
	relation: String = GameData.OWNER_RIVAL,
	color: Color = Color(0, 0, 0, 0),
	short_tag: String = ""
) -> Dictionary:
	## Permite registrar nuevos clanes (socios o rivales) dinámicamente sin tocar la UI.
	var resolved_col := color
	if resolved_col.a <= 0.01:
		var fallback := GameData.resolve_clan_visual(clan_id, relation)
		resolved_col = fallback["color"]
	var tag := short_tag
	if tag == "":
		tag = str(GameData.resolve_clan_visual(clan_id, relation)["short_tag"])

	var entry := {
		"id": clan_id,
		"name": display_name,
		"short_tag": tag,
		"relation": relation,
		"color": resolved_col,
	}
	custom_clans[clan_id] = entry
	return entry


func add_region(region_data: Dictionary) -> Dictionary:
	## Añade dinámicamente un nuevo territorio al mapa y sincroniza sus vecinos de forma bidireccional.
	var r := _normalize_region(region_data)
	var rid := str(r["id"])
	if rid == "" or not get_region(rid).is_empty():
		return {}
	regions.append(r)
	for n_raw in r.get("neighbors", []):
		var nb := get_region(str(n_raw))
		if not nb.is_empty():
			var nb_list: Array = nb.get("neighbors", [])
			if not nb_list.has(rid):
				nb_list.append(rid)
				nb["neighbors"] = nb_list
	return r


func onboard_clan_enclave(spec: Dictionary) -> Dictionary:
	## Regla de incorporación dinámica durante la temporada:
	## Registra un nuevo clan/invocador y le asigna un enclave fronterizo conectado sin solapar nodos existentes.
	var clan_id := str(spec.get("clan_id", "")).strip_edges()
	var clan_name := str(spec.get("clan_name", "")).strip_edges()
	if clan_id == "" or clan_name == "":
		return {"ok": false, "reason": "Se requiere clan_id y clan_name para incorporar un clan."}

	var relation := str(spec.get("relation", GameData.OWNER_ALLY))
	var short_tag := str(spec.get("short_tag", ""))
	var color: Color = spec.get("color", Color(0, 0, 0, 0))
	var clan_entry := register_clan(clan_id, clan_name, relation, color, short_tag)

	var anchor_id := str(spec.get("anchor_region_id", ""))
	var anchor := get_region(anchor_id)
	if anchor.is_empty():
		anchor = _pick_best_frontier_anchor()
		anchor_id = str(anchor.get("id", ""))
	if anchor.is_empty():
		return {"ok": false, "reason": "No se encontró región fronteriza de anclaje."}

	var region_id := str(spec.get("region_id", "enclave_" + clan_id))
	var suffix := 1
	while not get_region(region_id).is_empty():
		region_id = "enclave_%s_%d" % [clan_id, suffix]
		suffix += 1

	var region_name := str(spec.get("region_name", "Enclave de %s" % clan_name.split(" ")[0]))
	var prod_res := str(spec.get("produces_trade_resource", "food"))
	var is_port := bool(spec.get("is_port", false))
	var spawn_pos: Vector2 = spec["pos"] if spec.has("pos") and spec["pos"] is Vector2 else _compute_frontier_spawn_pos(anchor)

	var yields := {"food": 8, "stone": 8, "wood": 8, "essence": 6}
	if yields.has(prod_res):
		yields[prod_res] = 18

	var new_region := add_region({
		"id": region_id,
		"name": region_name,
		"macro_zone": str(spec.get("macro_zone", anchor.get("macro_zone", "cuenca_ceniza"))),
		"biome": str(spec.get("biome", anchor.get("biome", "ash_plains"))),
		"terrain": "Enclave Portuario" if is_port else "Enclave Fronterizo",
		"terrain_def_bonus": 0.10,
		"pos": spawn_pos,
		"neighbors": [anchor_id],
		"owner": relation,
		"clan_id": clan_id,
		"partner_clan_id": clan_id if relation == GameData.OWNER_ALLY else "",
		"original_partner_clan_id": clan_id if relation == GameData.OWNER_ALLY else "",
		"is_port": is_port,
		"produces_trade_resource": prod_res if relation == GameData.OWNER_ALLY else "",
		"contested": false,
		"under_attack": false,
		"fortification": 1,
		"truce_cycles": GameData.SIEGE_TRUCE_CYCLES, # Protección inicial al incorporarse en mitad de temporada
		"yields": yields,
		"garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
	})
	if new_region.is_empty():
		return {"ok": false, "reason": "No se pudo crear el enclave fronterizo."}

	return {
		"ok": true,
		"clan": clan_entry,
		"region": new_region,
		"anchor_region_id": anchor_id,
		"anchor_region_name": str(anchor["name"]),
	}


func _pick_best_frontier_anchor() -> Dictionary:
	var best: Dictionary = {}
	var best_score := -999.0
	for r in regions:
		var p: Vector2 = r["pos"]
		var nb_count := (r.get("neighbors", []) as Array).size()
		# Preferimos nodos exteriores (borde del mapa) con menos vecinos saturados
		var edge_dist := maxf(absf(p.x - 0.5), absf(p.y - 0.5))
		var score := edge_dist * 4.0 - float(nb_count) * 0.45
		if score > best_score:
			best_score = score
			best = r
	return best


func _compute_frontier_spawn_pos(anchor: Dictionary) -> Vector2:
	var ap: Vector2 = anchor["pos"]
	var center := Vector2(0.5, 0.5)
	var outward := (ap - center)
	if outward.length() < 0.05:
		outward = Vector2(1.0, 0.2)
	outward = outward.normalized()

	var angles: Array[float] = [0.0, 0.55, -0.55, 1.05, -1.05]
	var step_dist := 0.15
	var best_pos := ap + outward * step_dist
	var best_clearance := -1.0
	for ang in angles:
		var cand := ap + outward.rotated(ang) * step_dist
		var min_d := 999.0
		for r in regions:
			min_d = minf(min_d, cand.distance_to(r["pos"]))
		if min_d > best_clearance:
			best_clearance = min_d
			best_pos = cand
	return best_pos


func get_region_biome_config(region: Dictionary) -> Dictionary:
	var b_key := GameData.normalize_biome_id(str(region.get("biome", "plains")))
	if GameData.BIOME_CONFIGS.has(b_key):
		return GameData.BIOME_CONFIGS[b_key]
	return GameData.BIOME_CONFIGS["plains"]


func get_present_biomes() -> Array[String]:
	var seen: Dictionary = {}
	var out: Array[String] = []
	for r in regions:
		var bid := GameData.normalize_biome_id(str(r.get("biome", "plains")))
		if not seen.has(bid):
			seen[bid] = true
			out.append(bid)
	return out


func ensure_all_six_biomes_present() -> void:
	## Garantiza que todos los mapas (incluyendo snapshots JSON v4 antiguos) tengan los 10 biomas independientes
	## y que los picos de mayor altitud conserven Nieve fija (`snow`).
	for r in regions:
		var rid := str(r.get("id", ""))
		if GameData.FIXED_SNOW_PEAK_REGION_IDS.has(rid) or bool(r.get("fixed_snow", false)):
			r["biome"] = "snow"
			r["fixed_snow"] = true
			r["altitude"] = maxi(3, int(r.get("altitude", 3)))
		else:
			r["biome"] = GameData.normalize_biome_id(str(r.get("biome", "plains")))
		# Solo el bioma `coast` habilita puertos / desembarco naval (Isla Santuario es `coast` + `is_sanctuary`)
		if str(r["biome"]) != "coast" and not is_sanctuary_region(r):
			r["is_port"] = false

	var present := get_present_biomes()
	for req_b in GameData.CANONICAL_BIOME_ORDER:
		if present.has(req_b):
			continue
		# Si falta algún bioma en un mapa personalizado/antiguo, asignarlo a una región no fija disponible
		for r in regions:
			if bool(r.get("fixed_snow", false)) or is_sanctuary_region(r):
				continue
			var cur_b := str(r.get("biome", "plains"))
			var cur_cnt := 0
			for other in regions:
				if str(other.get("biome", "")) == cur_b:
					cur_cnt += 1
			if cur_cnt > 1:
				r["biome"] = req_b
				if req_b == "snow":
					r["fixed_snow"] = true
					r["altitude"] = 3
				elif req_b == "coast":
					r["is_port"] = true
				else:
					r["is_port"] = false
				present.append(req_b)
				break


func get_macro_zone_name(region: Dictionary) -> String:
	var mz_key := str(region.get("macro_zone", ""))
	if GameData.MACRO_ZONES.has(mz_key):
		return str((GameData.MACRO_ZONES[mz_key] as Dictionary)["name"])
	return str(get_region_biome_config(region).get("name", "Tierras de Ceniza"))


func get_macro_zone_centroids() -> Array[Dictionary]:
	## Calcula dinámicamente el centroide de cada macro-zona presente para rótulos continentales en vista general.
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for r in regions:
		var mz := str(r.get("macro_zone", ""))
		if mz == "" or not GameData.MACRO_ZONES.has(mz):
			continue
		var p: Vector2 = r["pos"]
		sums[mz] = (sums.get(mz, Vector2.ZERO) as Vector2) + p
		counts[mz] = int(counts.get(mz, 0)) + 1

	var out: Array[Dictionary] = []
	for mz_id in sums.keys():
		var cnt := maxi(1, int(counts[mz_id]))
		var cfg: Dictionary = GameData.MACRO_ZONES[mz_id]
		out.append({
			"id": str(mz_id),
			"name": str(cfg["name"]),
			"biome": str(cfg["biome"]),
			"pos": (sums[mz_id] as Vector2) / float(cnt),
			"count": cnt,
		})
	return out


func get_river_paths() -> Array[Dictionary]:
	return GameData.RIVER_PATHS


func get_region(region_id: String) -> Dictionary:
	for r in regions:
		if str(r["id"]) == region_id:
			return r
	return {}


func get_region_clan_id(region: Dictionary) -> String:
	var explicit := str(region.get("clan_id", "")).strip_edges()
	if explicit != "":
		return explicit
	var partner := str(region.get("partner_clan_id", "")).strip_edges()
	if partner != "":
		return partner
	match str(region.get("owner", GameData.OWNER_NEUTRAL)):
		GameData.OWNER_PLAYER:
			return "clan_circulo_ceniza"
		GameData.OWNER_RIVAL:
			return "legion_hollin"
		_:
			return "neutral"


func get_region_clan_visual(region: Dictionary) -> Dictionary:
	var owner := str(region.get("owner", GameData.OWNER_NEUTRAL))
	var cid := get_region_clan_id(region)
	return GameData.resolve_clan_visual(cid, owner, custom_clans)


func get_clan_visual(clan_id: String, fallback_relation: String = GameData.OWNER_RIVAL) -> Dictionary:
	return GameData.resolve_clan_visual(clan_id, fallback_relation, custom_clans)


func get_sorted_siege_banners(region: Dictionary) -> Array[Dictionary]:
	var banners_raw: Variant = region.get("siege_banners", {})
	if not (banners_raw is Dictionary):
		return []
	var out: Array[Dictionary] = []
	for cid in (banners_raw as Dictionary).keys():
		var b_raw: Variant = (banners_raw as Dictionary)[cid]
		if not (b_raw is Dictionary):
			continue
		var b: Dictionary = b_raw
		var prog := clampf(float(b.get("progress", 0.0)), 0.0, 100.0)
		if prog <= 0.0:
			continue
		var entry := b.duplicate(true)
		entry["clan_id"] = str(cid)
		entry["progress"] = prog
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := float(a.get("progress", 0.0))
		var pb := float(b.get("progress", 0.0))
		if absf(pa - pb) > 0.001:
			return pa > pb
		var la := int(a.get("last_attack_cycle", 0))
		var lb := int(b.get("last_attack_cycle", 0))
		if la != lb:
			return la < lb
		return str(a.get("clan_id", "")) < str(b.get("clan_id", ""))
	)
	return out


func find_valid_source_region_for_clan(target_region_id: String, clan_id: String, preferred_source_id: String = "") -> String:
	var target := get_region(target_region_id)
	if target.is_empty() or clan_id == "":
		return ""
	var neighbors: Array = target.get("neighbors", [])
	if preferred_source_id != "" and neighbors.has(preferred_source_id):
		var pref := get_region(preferred_source_id)
		if not pref.is_empty() and get_region_clan_id(pref) == clan_id:
			return preferred_source_id
	for n_raw in neighbors:
		var nid := str(n_raw)
		var nb := get_region(nid)
		if not nb.is_empty() and get_region_clan_id(nb) == clan_id:
			return nid
	return ""


func get_region_reinforcements(region_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in in_transit_reinforcements:
		if str(entry.get("target_region_id", "")) == region_id or str(entry.get("last_safe_region_id", "")) == region_id:
			out.append(entry)
	return out


func consume_buffered_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ev in _buffered_events:
		out.append(ev)
	_buffered_events.clear()
	return out


func get_map_bounds() -> Rect2:
	## Calcula dinámicamente el rectángulo de coordenadas del mapa para soportar expansiones más allá de 0..1.
	if regions.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ONE)
	var min_x := 0.0
	var min_y := 0.0
	var max_x := 1.0
	var max_y := 1.0
	var first := true
	for r in regions:
		var p: Vector2 = r["pos"]
		if first:
			min_x = minf(0.0, p.x)
			min_y = minf(0.0, p.y)
			max_x = maxf(1.0, p.x)
			max_y = maxf(1.0, p.y)
			first = false
		else:
			min_x = minf(min_x, p.x)
			min_y = minf(min_y, p.y)
			max_x = maxf(max_x, p.x)
			max_y = maxf(max_y, p.y)
	return Rect2(Vector2(min_x, min_y), Vector2(maxf(0.2, max_x - min_x), maxf(0.2, max_y - min_y)))


func get_frontier_edges() -> Array[Dictionary]:
	## Devuelve dinámicamente todas las conexiones fronterizas entre regiones de distintos clanes/facciones.
	var edges: Array[Dictionary] = []
	var seen: Dictionary = {}
	for r in regions:
		var a_id := str(r["id"])
		var a_clan := get_region_clan_id(r)
		var a_owner := str(r["owner"])
		for n_raw in r.get("neighbors", []):
			var b_id := str(n_raw)
			var key := (a_id + "|" + b_id) if a_id < b_id else (b_id + "|" + a_id)
			if seen.has(key):
				continue
			seen[key] = true
			var b := get_region(b_id)
			if b.is_empty():
				continue
			var b_clan := get_region_clan_id(b)
			var b_owner := str(b["owner"])
			if a_clan != b_clan or a_owner != b_owner:
				var hostile := (a_owner == GameData.OWNER_RIVAL or b_owner == GameData.OWNER_RIVAL) and (a_owner != b_owner)
				edges.append({
					"from_id": a_id,
					"to_id": b_id,
					"hostile": hostile,
				})
	return edges


func get_present_clans_summary() -> Array[Dictionary]:
	## Lista única de clanes/facciones actualmente presentes en el mapa (para leyenda dinámica).
	var seen: Dictionary = {}
	var out: Array[Dictionary] = []
	for r in regions:
		var vis := get_region_clan_visual(r)
		var cid := str(vis["id"])
		if not seen.has(cid):
			seen[cid] = true
			out.append(vis)
	return out


func get_player_regions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in regions:
		if str(r["owner"]) == GameData.OWNER_PLAYER:
			out.append(r)
	return out


func get_player_ports() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in regions:
		if str(r["owner"]) == GameData.OWNER_PLAYER and bool(r.get("is_port", false)):
			out.append(r)
	return out


func is_adjacent_to_player(region_id: String) -> bool:
	var target := get_region(region_id)
	if target.is_empty():
		return false
	var neighbors: Array = target.get("neighbors", [])
	for n_id in neighbors:
		var neighbor := get_region(str(n_id))
		if not neighbor.is_empty() and str(neighbor["owner"]) == GameData.OWNER_PLAYER:
			return true
	return false


func get_frontier_key(source_id: String, target_id: String) -> String:
	return "%s->%s" % [source_id, target_id]


func get_frontier_truce(source_id: String, target_id: String) -> int:
	if source_id == "" or target_id == "":
		return 0
	return maxi(0, int(frontier_truces.get(get_frontier_key(source_id, target_id), 0)))


func set_frontier_truce(source_id: String, target_id: String, cycles: int) -> void:
	if source_id == "" or target_id == "":
		return
	var k := get_frontier_key(source_id, target_id)
	if cycles <= 0:
		frontier_truces.erase(k)
	else:
		frontier_truces[k] = cycles


func get_attack_frontiers_info(target_region_id: String, clan_id: String = "clan_circulo_ceniza") -> Dictionary:
	## Devuelve qué fronteras adyacentes del clan hacia target_region_id están libres y cuáles en tiempo de protección.
	var available: Array[Dictionary] = []
	var protected: Array[Dictionary] = []
	var target := get_region(target_region_id)
	if target.is_empty():
		return {"available": available, "protected": protected, "min_remaining": 0}
	var min_rem := 999
	for nb_raw in target.get("neighbors", []):
		var sid := str(nb_raw)
		var nb := get_region(sid)
		if nb.is_empty() or get_region_clan_id(nb) != clan_id:
			continue
		var rem := get_frontier_truce(sid, target_region_id)
		var entry := {
			"source_id": sid,
			"source_name": str(nb["name"]),
			"cycles_remaining": rem,
		}
		if rem > 0:
			protected.append(entry)
			min_rem = mini(min_rem, rem)
		else:
			available.append(entry)
	return {
		"available": available,
		"protected": protected,
		"min_remaining": 0 if min_rem == 999 else min_rem,
	}


func can_attack_region(region_id: String, preferred_source_id: String = "") -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var owner := str(r["owner"])
	if owner == GameData.OWNER_PLAYER:
		return {"ok": false, "reason": "Esta región ya pertenece a tu clan."}
	if owner == GameData.OWNER_ALLY:
		return {"ok": false, "reason": "Pertenece a un Clan Socio comercial."}
	if int(r.get("truce_cycles", 0)) > 0:
		return {"ok": false, "reason": "Región en tregua de captura (%d ciclo(s) restantes)." % int(r["truce_cycles"])}

	var f_info := get_attack_frontiers_info(region_id, "clan_circulo_ceniza")
	var avail: Array = f_info["available"]
	var prot: Array = f_info["protected"]
	if avail.is_empty() and prot.is_empty():
		return {"ok": false, "reason": "Debe ser adyacente a una región controlada por tu clan."}

	if preferred_source_id != "":
		for a in avail:
			if str((a as Dictionary)["source_id"]) == preferred_source_id:
				return {"ok": true, "reason": "", "source_region_id": preferred_source_id}
		for p in prot:
			var pd: Dictionary = p
			if str(pd["source_id"]) == preferred_source_id:
				return {
					"ok": false,
					"reason": "Frontera %s -> %s en protección (%d ciclo(s) restantes)." % [
						str(pd["source_name"]), str(r["name"]), int(pd["cycles_remaining"])
					],
				}
		return {"ok": false, "reason": "La región de origen seleccionada no es una frontera válida."}

	if avail.is_empty():
		var first_p: Dictionary = prot[0]
		var min_c := int(f_info["min_remaining"])
		return {
			"ok": false,
			"reason": "Frontera %s -> %s en protección (%d ciclo(s) restantes). Ataca desde otra frontera o avanza el ciclo." % [
				str(first_p["source_name"]), str(r["name"]), min_c
			],
		}
	return {"ok": true, "reason": "", "source_region_id": str((avail[0] as Dictionary)["source_id"])}


func get_region_garrison_power(
	region: Dictionary,
	clan_bastion_level: int = 0,
	player_def_bonus: float = 0.0,
	enemy_def_penalty: float = 0.0,
	enemy_def_bonus: float = 0.0
) -> int:
	var garrison: Dictionary = region.get("garrison", {})
	var def_mult := 1.0 + float(region.get("terrain_def_bonus", 0.0)) + float(int(region.get("fortification", 0))) * 0.12
	def_mult += get_region_full_control_def_bonus(str(region.get("id", "")))
	var owner := str(region.get("owner", ""))
	if owner == GameData.OWNER_PLAYER:
		def_mult += float(clan_bastion_level) * 0.08 + player_def_bonus
	elif owner != GameData.OWNER_ALLY:
		def_mult *= maxf(0.5, 1.0 - enemy_def_penalty + enemy_def_bonus)

	var total := 0.0
	total += float(int(garrison.get("front", 0))) * float(GameData.CREATURE_ARCHETYPES["base"]["power"])
	total += float(int(garrison.get("ranged", 0))) * float(GameData.CREATURE_ARCHETYPES["ranged"]["power"])
	total += float(int(garrison.get("flank", 0))) * float(GameData.CREATURE_ARCHETYPES["flank"]["power"])
	if int(garrison.get("legendary", 0)) > 0:
		total += float(int(garrison.get("legendary", 0))) * float(GameData.CREATURE_ARCHETYPES["legendary"]["power"])
		total *= 1.12
	return int(round(total * def_mult))


func find_trade_path_to_region(target_region_id: String) -> Dictionary:
	## Busca el camino conectado de menor exposición desde cualquier región del jugador hasta target_region_id.
	var target := get_region(target_region_id)
	if target.is_empty():
		return {"ok": false, "path": []}

	var dist: Dictionary = {}
	var prev: Dictionary = {}
	var queue: Array[String] = []

	for r in regions:
		var rid := str(r["id"])
		if str(r["owner"]) == GameData.OWNER_PLAYER:
			dist[rid] = 0
			prev[rid] = ""
			queue.append(rid)

	while not queue.is_empty():
		var best_idx := 0
		var best_id := queue[0]
		var best_cost := int(dist[best_id])
		for i in range(1, queue.size()):
			var cid := queue[i]
			if int(dist[cid]) < best_cost:
				best_cost = int(dist[cid])
				best_id = cid
				best_idx = i
		queue.remove_at(best_idx)

		if best_id == target_region_id:
			break

		var cur_r := get_region(best_id)
		for n_raw in cur_r.get("neighbors", []):
			var n_id := str(n_raw)
			var n_r := get_region(n_id)
			if n_r.is_empty():
				continue
			var step_cost := _trade_traversal_cost(n_r, n_id == target_region_id)
			var next_cost := best_cost + step_cost
			if not dist.has(n_id) or next_cost < int(dist[n_id]):
				dist[n_id] = next_cost
				prev[n_id] = best_id
				if not queue.has(n_id):
					queue.append(n_id)

	if not dist.has(target_region_id):
		return {"ok": false, "path": []}

	var rev_path: Array[String] = []
	var cursor := target_region_id
	while cursor != "":
		rev_path.append(cursor)
		cursor = str(prev.get(cursor, ""))
	rev_path.reverse()
	return {"ok": true, "path": rev_path}


func _trade_traversal_cost(region: Dictionary, is_dest: bool) -> int:
	if is_dest:
		return 1
	var owner := str(region.get("owner", ""))
	if bool(region.get("under_attack", false)):
		return 7
	if owner == GameData.OWNER_RIVAL:
		return 6
	if bool(region.get("contested", false)):
		return 4
	if owner == GameData.OWNER_NEUTRAL:
		return 2
	return 1


func set_region_owner(region_id: String, new_owner: String, partner_clan_id: String = "", explicit_clan_id: String = "") -> bool:
	var r := get_region(region_id)
	if r.is_empty():
		return false
	var prev_clan_id := get_region_clan_id(r)
	r["owner"] = new_owner
	r["partner_clan_id"] = partner_clan_id if new_owner == GameData.OWNER_ALLY else ""
	if explicit_clan_id != "":
		r["clan_id"] = explicit_clan_id
	elif new_owner == GameData.OWNER_ALLY and partner_clan_id != "":
		r["clan_id"] = partner_clan_id
	elif new_owner == GameData.OWNER_PLAYER:
		r["clan_id"] = "clan_circulo_ceniza"
	elif new_owner == GameData.OWNER_RIVAL:
		r["clan_id"] = "legion_hollin"
	else:
		r["clan_id"] = "neutral"

	var new_clan_id := get_region_clan_id(r)
	if new_owner == GameData.OWNER_PLAYER:
		r["contested"] = false
	if new_clan_id != prev_clan_id:
		_sync_subzones_for_region_capture(region_id, new_clan_id)
		var cascade_evs := _handle_ownership_transfer_cascades(region_id, new_clan_id, -1)
		for cev in cascade_evs:
			_buffered_events.append(cev)
	return true


func has_exact_intel(region: Dictionary) -> bool:
	if region.is_empty():
		return false
	var owner := str(region.get("owner", ""))
	if owner == GameData.OWNER_PLAYER or owner == GameData.OWNER_ALLY:
		return true
	return int(region.get("intel_cycles", 0)) > 0


func can_scout_region(region_id: String) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var owner := str(r.get("owner", ""))
	if owner == GameData.OWNER_PLAYER or owner == GameData.OWNER_ALLY:
		return {"ok": false, "reason": "Ya conoces la guarnición exacta de territorios propios o socios."}
	var cur_intel := int(r.get("intel_cycles", 0))
	if cur_intel >= GameData.INTEL_DURATION_CYCLES:
		return {
			"ok": false,
			"reason": "Inteligencia reciente ya activa en %s (%d ciclos restantes)." % [str(r["name"]), cur_intel],
		}
	return {"ok": true, "reason": ""}


func reveal_region_intel(region_id: String, duration: int = GameData.INTEL_DURATION_CYCLES) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var new_cycles := maxi(int(r.get("intel_cycles", 0)), maxi(1, duration))
	r["intel_cycles"] = new_cycles
	return {
		"ok": true,
		"region_id": region_id,
		"region_name": str(r["name"]),
		"intel_cycles": new_cycles,
		"garrison": (r.get("garrison", {}) as Dictionary).duplicate(true),
		"fortification": int(r.get("fortification", 0)),
	}


func get_region_threat_estimate(region: Dictionary, actual_power: int) -> Dictionary:
	## Estimación determinista bajo niebla de guerra (rango aproximado y nivel de amenaza).
	var low := maxi(10, int(floor(float(actual_power) * 0.8 / 5.0)) * 5)
	var high := maxi(low + 10, int(ceil(float(actual_power) * 1.2 / 5.0)) * 5)
	var tier := "Baja"
	if actual_power >= 120:
		tier = "Extrema"
	elif actual_power >= 80:
		tier = "Alta"
	elif actual_power >= 45:
		tier = "Media"
	return {
		"min": low,
		"max": high,
		"tier": tier,
		"label": "~%d-%d (%s)" % [low, high, tier],
		"region_id": str(region.get("id", "")),
	}


func apply_siege_combat_outcome(
	target_region_id: String,
	attacker_clan_id: String,
	attacker_victory: bool,
	current_cycle: int,
	source_region_id: String = "",
	defender_damage_ratio: float = 0.35
) -> Dictionary:
	## Resuelve el impacto de un combate sobre las Banderas de Asedio (Carrera al 100%).
	## Victoria atacante: +25% (captura inmediata al >= 100% antes de cualquier decadencia).
	## Victoria defensora: -15% a la bandera del atacante (se elimina si <= 0%).
	var r := get_region(target_region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}

	var region_name := str(r["name"])
	var atk_vis := get_clan_visual(attacker_clan_id, GameData.OWNER_PLAYER if attacker_clan_id == "clan_circulo_ceniza" else GameData.OWNER_RIVAL)
	var atk_name := str(atk_vis["name"])

	r["under_attack"] = true
	r["intel_cycles"] = maxi(int(r.get("intel_cycles", 0)), GameData.INTEL_DURATION_CYCLES)
	if not (r.get("siege_banners", null) is Dictionary):
		r["siege_banners"] = {}
	var banners: Dictionary = r["siege_banners"]

	var existing: Dictionary = banners.get(attacker_clan_id, {})
	var prev_progress := clampf(float(existing.get("progress", 0.0)), 0.0, 100.0)
	var events: Array[Dictionary] = []
	var halted_reinforcements: Array[Dictionary] = []
	var cleared_rivals: Array[String] = []
	var captured := false
	var extinguished := false
	var reactivated := false
	var new_progress := prev_progress
	var resolved_source := str(existing.get("source_region_id", ""))
	var border_lost := bool(existing.get("border_lost", false))
	var truce_applied := 0

	if attacker_victory:
		var pref_src := source_region_id if source_region_id != "" else resolved_source
		resolved_source = find_valid_source_region_for_clan(target_region_id, attacker_clan_id, pref_src)
		if resolved_source == "" and source_region_id != "":
			var src_r := get_region(source_region_id)
			if not src_r.is_empty() and get_region_clan_id(src_r) == attacker_clan_id:
				resolved_source = source_region_id
		reactivated = border_lost and resolved_source != ""
		border_lost = (resolved_source == "")
		new_progress = clampf(prev_progress + GameData.SIEGE_BANNER_WIN_GAIN, 0.0, 100.0)

		banners[attacker_clan_id] = {
			"clan_id": attacker_clan_id,
			"progress": new_progress,
			"source_region_id": resolved_source,
			"border_lost": border_lost,
			"idle_cycles": 0,
			"last_attack_cycle": current_cycle,
		}
		r["contested"] = true

		# Comprobar captura inmediata al >= 100% antes de cualquier decadencia de cierre de ciclo
		if new_progress >= GameData.SIEGE_BANNER_CAPTURE_THRESHOLD:
			var cap_res := _capture_region_for_clan(r, attacker_clan_id, current_cycle)
			captured = true
			truce_applied = int(cap_res["truce_applied"])
			cleared_rivals = cap_res["cleared_rival_banners"]
			for ev in cap_res["events"]:
				events.append(ev)
				if str(ev.get("kind", "")) == "reinforcement_halted":
					halted_reinforcements.append(ev)
		else:
			# Desgaste moderado a la guarnición defensora tras victoria de asedio
			var g: Dictionary = r["garrison"]
			var total_g := int(g.get("front", 0)) + int(g.get("ranged", 0)) + int(g.get("flank", 0))
			if total_g > 1:
				for key in ["front", "ranged", "flank"]:
					if int(g.get(key, 0)) > 0:
						g[key] = int(g[key]) - 1
						break
			var react_txt := " (bandera reactivada desde nueva frontera)" if reactivated else ""
			events.append({
				"kind": "siege_progress",
				"severity": "success" if attacker_clan_id == "clan_circulo_ceniza" else "warning",
				"cycle": current_cycle,
				"region_id": target_region_id,
				"region_name": region_name,
				"clan_id": attacker_clan_id,
				"clan_name": atk_name,
				"prev_progress": prev_progress,
				"new_progress": new_progress,
				"delta": new_progress - prev_progress,
				"source_region_id": resolved_source,
				"reactivated": reactivated,
				"summary": "ASEDIO (+%d%%): %s avanza su bandera en %s (%d%% -> %d%%)%s." % [
					int(round(new_progress - prev_progress)),
					atk_name,
					region_name,
					int(round(prev_progress)),
					int(round(new_progress)),
					react_txt,
				],
			})
	else:
		# Defensor gana: -15% a la bandera del clan atacante (clamping >= 0; eliminar si <= 0)
		r["contested"] = true
		var g: Dictionary = r["garrison"]
		for key in ["front", "ranged", "flank"]:
			var cur := int(g.get(key, 0))
			if cur > 0 and defender_damage_ratio >= 0.35:
				g[key] = maxi(0, cur - 1)

		if banners.has(attacker_clan_id):
			new_progress = clampf(prev_progress - GameData.SIEGE_BANNER_DEFENSE_LOSS, 0.0, 100.0)
			if new_progress <= 0.0:
				banners.erase(attacker_clan_id)
				extinguished = true
			else:
				var b_entry: Dictionary = banners[attacker_clan_id]
				b_entry["progress"] = new_progress
				b_entry["idle_cycles"] = 0
				b_entry["last_attack_cycle"] = current_cycle
				banners[attacker_clan_id] = b_entry

		var delta_val := new_progress - prev_progress
		var loss_note := ""
		if prev_progress <= 0.0:
			loss_note = "Sin bandera previa que reducir (0%)."
		elif extinguished:
			loss_note = "Bandera de %s reducida en -%d%% y extinguida (0%%)." % [atk_name, int(round(GameData.SIEGE_BANNER_DEFENSE_LOSS))]
		else:
			loss_note = "Bandera de %s reducida en -%d%% (%d%% -> %d%%)." % [
				atk_name,
				int(round(GameData.SIEGE_BANNER_DEFENSE_LOSS)),
				int(round(prev_progress)),
				int(round(new_progress)),
			]
		events.append({
			"kind": "siege_defense_repelled",
			"severity": "danger" if attacker_clan_id == "clan_circulo_ceniza" else "success",
			"cycle": current_cycle,
			"region_id": target_region_id,
			"region_name": region_name,
			"clan_id": attacker_clan_id,
			"clan_name": atk_name,
			"prev_progress": prev_progress,
			"new_progress": new_progress,
			"delta": delta_val,
			"extinguished": extinguished,
			"summary": "DEFENSA EXITOSA en %s: %s" % [region_name, loss_note],
		})

	return {
		"ok": true,
		"region_id": target_region_id,
		"region_name": region_name,
		"attacker_clan_id": attacker_clan_id,
		"attacker_clan_name": atk_name,
		"victory": attacker_victory,
		"captured": captured,
		"prev_progress": prev_progress,
		"new_progress": new_progress,
		"delta": new_progress - prev_progress,
		"source_region_id": resolved_source,
		"border_lost": border_lost,
		"reactivated": reactivated,
		"extinguished": extinguished,
		"cleared_rival_banners": cleared_rivals,
		"truce_applied": truce_applied,
		"events": events,
		"halted_reinforcements": halted_reinforcements,
	}


func apply_assault_outcome(report: Dictionary) -> Dictionary:
	var rid := str(report.get("region_id", ""))
	var atk_clan := str(report.get("attacker_clan_id", "clan_circulo_ceniza"))
	var src_id := str(report.get("source_region_id", ""))
	var cur_cycle := int(report.get("cycle", 1))
	var dmg_ratio := float(report.get("defender_damage_ratio", 0.35))
	var siege_res := apply_siege_combat_outcome(
		rid,
		atk_clan,
		bool(report.get("victory", false)),
		cur_cycle,
		src_id,
		dmg_ratio
	)
	if bool(siege_res.get("ok", false)):
		report["captured"] = bool(siege_res["captured"])
		report["siege_banner_prev"] = float(siege_res["prev_progress"])
		report["siege_banner_progress"] = float(siege_res["new_progress"])
		report["siege_banner_delta"] = float(siege_res["delta"])
		report["siege_banner_extinguished"] = bool(siege_res["extinguished"])
		report["siege_banner_reactivated"] = bool(siege_res["reactivated"])
		report["truce_applied"] = int(siege_res["truce_applied"])
		if not bool(siege_res["captured"]) and src_id != "":
			set_frontier_truce(src_id, rid, GameData.FRONTIER_TRUCE_CYCLES)
			report["frontier_truce_applied"] = GameData.FRONTIER_TRUCE_CYCLES
	return siege_res


func _capture_region_for_clan(region: Dictionary, clan_id: String, current_cycle: int) -> Dictionary:
	var rid := str(region["id"])
	var region_name := str(region["name"])
	var prev_clan_id := get_region_clan_id(region)
	var vis := get_clan_visual(clan_id, GameData.OWNER_PLAYER if clan_id == "clan_circulo_ceniza" else GameData.OWNER_RIVAL)
	var rel := str(vis.get("relation", GameData.OWNER_RIVAL))
	if clan_id == "clan_circulo_ceniza":
		rel = GameData.OWNER_PLAYER

	var cleared_rivals: Array[String] = []
	var raw_banners: Variant = region.get("siege_banners", {})
	if raw_banners is Dictionary:
		for other_cid in (raw_banners as Dictionary).keys():
			if str(other_cid) != clan_id:
				cleared_rivals.append(str(other_cid))

	region["owner"] = rel
	region["clan_id"] = clan_id
	region["partner_clan_id"] = clan_id if rel == GameData.OWNER_ALLY else ""
	region["contested"] = false
	region["under_attack"] = false
	region["siege_banners"] = {}
	region["truce_cycles"] = GameData.SIEGE_TRUCE_CYCLES

	if rel == GameData.OWNER_PLAYER:
		region["garrison"] = {"front": 1, "ranged": 1, "flank": 0, "legendary": 0}
		region["max_garrison"] = {"front": 2, "ranged": 1, "flank": 1, "legendary": 0}
	else:
		region["garrison"] = {"front": 2, "ranged": 1, "flank": 0, "legendary": 0}
		region["max_garrison"] = {"front": 2, "ranged": 1, "flank": 1, "legendary": 0}

	var events: Array[Dictionary] = []
	var cleared_txt := (" · %d bandera(s) rival(es) despejada(s)" % cleared_rivals.size()) if not cleared_rivals.is_empty() else ""
	events.append({
		"kind": "siege_captured",
		"severity": "success" if rel == GameData.OWNER_PLAYER else "danger",
		"cycle": current_cycle,
		"region_id": rid,
		"region_name": region_name,
		"clan_id": clan_id,
		"clan_name": str(vis["name"]),
		"previous_clan_id": prev_clan_id,
		"cleared_rival_banners": cleared_rivals,
		"truce_applied": GameData.SIEGE_TRUCE_CYCLES,
		"summary": "¡CONQUISTA AL 100%%! %s captura %s%s · tregua corta de %d ciclos." % [
			str(vis["name"]),
			region_name,
			cleared_txt,
			GameData.SIEGE_TRUCE_CYCLES,
		],
	})

	var cascade_evs := _handle_ownership_transfer_cascades(rid, clan_id, current_cycle)
	for cev in cascade_evs:
		events.append(cev)

	_sync_subzones_for_region_capture(rid, clan_id)

	return {
		"captured": true,
		"cleared_rival_banners": cleared_rivals,
		"truce_applied": GameData.SIEGE_TRUCE_CYCLES,
		"events": events,
	}


func _handle_ownership_transfer_cascades(changed_region_id: String, new_clan_id: String, current_cycle: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var changed_r := get_region(changed_region_id)
	var changed_name := str(changed_r.get("name", changed_region_id))

	# 1. Eliminar bandera del propio nuevo dueño en la región capturada (si existiera)
	if not changed_r.is_empty() and changed_r.get("siege_banners", null) is Dictionary:
		(changed_r["siege_banners"] as Dictionary).erase(new_clan_id)

	# 2. Marcar border_lost = true en cualquier bandera cuya región origen (source_region_id) haya cambiado de manos
	for r in regions:
		if not (r.get("siege_banners", null) is Dictionary):
			continue
		var banners: Dictionary = r["siege_banners"]
		for cid_raw in banners.keys():
			var cid := str(cid_raw)
			if cid == new_clan_id:
				continue
			var b: Dictionary = banners[cid]
			if str(b.get("source_region_id", "")) == changed_region_id and not bool(b.get("border_lost", false)):
				b["border_lost"] = true
				banners[cid] = b
				var c_vis := get_clan_visual(cid)
				events.append({
					"kind": "siege_border_lost",
					"severity": "warning",
					"cycle": current_cycle,
					"region_id": str(r["id"]),
					"region_name": str(r["name"]),
					"source_region_id": changed_region_id,
					"clan_id": cid,
					"clan_name": str(c_vis["name"]),
					"progress": float(b.get("progress", 0.0)),
					"summary": "FRONTERA PERDIDA: %s perdió %s; su bandera en %s (%d%%) entra en decadencia (-%d%%/ciclo)." % [
						str(c_vis["name"]),
						changed_name,
						str(r["name"]),
						int(round(float(b.get("progress", 0.0)))),
						int(round(GameData.SIEGE_BANNER_LOST_BORDER_DECAY)),
					],
				})

	# 3. Detener refuerzos en tránsito cuyo destino (o próximo tramo) haya cambiado de manos
	var remaining: Array[Dictionary] = []
	for entry in in_transit_reinforcements:
		var r_clan := str(entry.get("clan_id", ""))
		var target_id := str(entry.get("target_region_id", ""))
		if target_id == changed_region_id and r_clan != new_clan_id:
			events.append(_anchor_reinforcement_safely(entry, current_cycle, "destino %s capturado por otro clan" % changed_name))
		else:
			remaining.append(entry)
	in_transit_reinforcements = remaining
	return events


func find_clan_path(clan_id: String, origin_region_id: String, target_region_id: String) -> Array[String]:
	if origin_region_id == target_region_id:
		return [origin_region_id]
	var origin := get_region(origin_region_id)
	var target := get_region(target_region_id)
	if origin.is_empty() or target.is_empty():
		return []
	var queue: Array[String] = [origin_region_id]
	var visited: Dictionary = {origin_region_id: true}
	var prev: Dictionary = {origin_region_id: ""}
	while not queue.is_empty():
		var cur_id: String = queue.pop_front()
		if cur_id == target_region_id:
			break
		var cur_r := get_region(cur_id)
		for n_raw in cur_r.get("neighbors", []):
			var nid := str(n_raw)
			if visited.has(nid):
				continue
			var nb := get_region(nid)
			if nb.is_empty():
				continue
			if get_region_clan_id(nb) != clan_id:
				continue
			visited[nid] = true
			prev[nid] = cur_id
			queue.append(nid)
	if not visited.has(target_region_id):
		return []
	var path: Array[String] = []
	var cursor := target_region_id
	while cursor != "":
		path.append(cursor)
		cursor = str(prev.get(cursor, ""))
	path.reverse()
	return path


func queue_reinforcement(
	clan_id: String,
	origin_region_id: String,
	target_region_id: String,
	garrison: Dictionary,
	deduct_from_origin: bool = true,
	cycles_override: int = -1
) -> Dictionary:
	## Encola un refuerzo en tránsito desde origin_region_id hacia target_region_id.
	## Si el destino cambia de manos antes de completarse, las tropas quedan ancladas en last_safe_region_id.
	var origin := get_region(origin_region_id)
	var target := get_region(target_region_id)
	if origin.is_empty() or target.is_empty():
		return {"ok": false, "reason": "Región de origen o destino no encontrada."}
	if origin_region_id == target_region_id:
		return {"ok": false, "reason": "El origen y destino del refuerzo deben ser distintos."}
	if get_region_clan_id(origin) != clan_id:
		return {"ok": false, "reason": "La región de origen no pertenece a este clan."}
	if get_region_clan_id(target) != clan_id:
		return {"ok": false, "reason": "La región destino no pertenece a este clan."}

	var payload_g: Dictionary = {
		"front": maxi(0, int(garrison.get("front", 0))),
		"ranged": maxi(0, int(garrison.get("ranged", 0))),
		"flank": maxi(0, int(garrison.get("flank", 0))),
		"legendary": maxi(0, int(garrison.get("legendary", 0))),
	}
	var total_units := int(payload_g["front"]) + int(payload_g["ranged"]) + int(payload_g["flank"]) + int(payload_g["legendary"])
	if total_units <= 0:
		return {"ok": false, "reason": "El refuerzo debe incluir al menos una unidad."}

	var path := find_clan_path(clan_id, origin_region_id, target_region_id)
	if path.is_empty():
		if (origin.get("neighbors", []) as Array).has(target_region_id):
			path = [origin_region_id, target_region_id]
		else:
			return {"ok": false, "reason": "No hay ruta controlada por el clan entre origen y destino."}

	if deduct_from_origin:
		var og: Dictionary = origin["garrison"]
		for key in ["front", "ranged", "flank", "legendary"]:
			if int(og.get(key, 0)) < int(payload_g[key]):
				return {"ok": false, "reason": "Guarnición insuficiente en %s para enviar ese refuerzo." % str(origin["name"])}
		for key in ["front", "ranged", "flank", "legendary"]:
			og[key] = int(og.get(key, 0)) - int(payload_g[key])

	var cycles_rem := cycles_override if cycles_override >= 1 else maxi(1, path.size() - 1)
	var entry := {
		"id": _next_reinforcement_id,
		"clan_id": clan_id,
		"origin_region_id": origin_region_id,
		"target_region_id": target_region_id,
		"last_safe_region_id": origin_region_id,
		"path": path,
		"step_index": 0,
		"cycles_remaining": cycles_rem,
		"garrison": payload_g,
		"status": "in_transit",
	}
	_next_reinforcement_id += 1
	in_transit_reinforcements.append(entry)
	return {
		"ok": true,
		"reinforcement": entry.duplicate(true),
		"origin_name": str(origin["name"]),
		"target_name": str(target["name"]),
	}


func _add_garrison_units(region: Dictionary, units: Dictionary) -> void:
	if region.is_empty():
		return
	var g: Dictionary = region.get("garrison", {"front": 0, "ranged": 0, "flank": 0, "legendary": 0})
	for key in ["front", "ranged", "flank", "legendary"]:
		g[key] = int(g.get(key, 0)) + maxi(0, int(units.get(key, 0)))
	region["garrison"] = g


func _format_garrison_short(units: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(units.get("front", 0)) > 0:
		parts.append("F:%d" % int(units["front"]))
	if int(units.get("ranged", 0)) > 0:
		parts.append("D:%d" % int(units["ranged"]))
	if int(units.get("flank", 0)) > 0:
		parts.append("Fl:%d" % int(units["flank"]))
	if int(units.get("legendary", 0)) > 0:
		parts.append("L:%d" % int(units["legendary"]))
	return " ".join(parts) if not parts.is_empty() else "0"


func _anchor_reinforcement_safely(entry: Dictionary, current_cycle: int, reason_txt: String) -> Dictionary:
	var clan_id := str(entry.get("clan_id", ""))
	var safe_id := str(entry.get("last_safe_region_id", entry.get("origin_region_id", "")))
	var safe_r := get_region(safe_id)
	# Si el último nodo seguro también cayó, buscar origen o cualquier región segura del clan (nunca borrar tropas)
	if safe_r.is_empty() or get_region_clan_id(safe_r) != clan_id:
		var orig_id := str(entry.get("origin_region_id", ""))
		var orig_r := get_region(orig_id)
		if not orig_r.is_empty() and get_region_clan_id(orig_r) == clan_id:
			safe_id = orig_id
			safe_r = orig_r
		else:
			for cand in regions:
				if get_region_clan_id(cand) == clan_id:
					safe_id = str(cand["id"])
					safe_r = cand
					break

	var units: Dictionary = entry.get("garrison", {})
	if not safe_r.is_empty():
		_add_garrison_units(safe_r, units)

	var target_id := str(entry.get("target_region_id", ""))
	var target_r := get_region(target_id)
	var target_name := str(target_r.get("name", target_id))
	var safe_name := str(safe_r.get("name", safe_id))
	var c_vis := get_clan_visual(clan_id)
	return {
		"kind": "reinforcement_halted",
		"severity": "warning",
		"cycle": current_cycle,
		"reinforcement_id": int(entry.get("id", 0)),
		"clan_id": clan_id,
		"clan_name": str(c_vis["name"]),
		"origin_region_id": str(entry.get("origin_region_id", "")),
		"target_region_id": target_id,
		"target_region_name": target_name,
		"last_safe_region_id": safe_id,
		"last_safe_region_name": safe_name,
		"garrison": units.duplicate(true),
		"summary": "REFUERZOS DETENIDOS (%s): destino %s cambió de manos (%s); tropas [%s] ancladas a salvo en %s." % [
			str(c_vis["name"]),
			target_name,
			reason_txt,
			_format_garrison_short(units),
			safe_name,
		],
	}


func advance_reinforcements(current_cycle: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var remaining: Array[Dictionary] = []

	for entry in in_transit_reinforcements:
		var clan_id := str(entry.get("clan_id", ""))
		var target_id := str(entry.get("target_region_id", ""))
		var target_r := get_region(target_id)

		if target_r.is_empty() or get_region_clan_id(target_r) != clan_id:
			events.append(_anchor_reinforcement_safely(entry, current_cycle, "destino ya no pertenece al clan"))
			continue

		var path_raw: Array = entry.get("path", [])
		var step_idx := int(entry.get("step_index", 0))
		var cycles_rem := int(entry.get("cycles_remaining", 1))
		var units: Dictionary = entry.get("garrison", {})

		if path_raw.size() > step_idx + 1:
			var next_id := str(path_raw[step_idx + 1])
			var next_r := get_region(next_id)
			if next_r.is_empty() or get_region_clan_id(next_r) != clan_id:
				events.append(_anchor_reinforcement_safely(entry, current_cycle, "paso intermedio %s cortado" % str(next_r.get("name", next_id))))
				continue
			step_idx += 1
			cycles_rem -= 1
			entry["step_index"] = step_idx
			entry["cycles_remaining"] = cycles_rem
			if next_id == target_id or cycles_rem <= 0:
				_add_garrison_units(target_r, units)
				var c_vis := get_clan_visual(clan_id)
				events.append({
					"kind": "reinforcement_delivered",
					"severity": "success" if clan_id == "clan_circulo_ceniza" else "info",
					"cycle": current_cycle,
					"reinforcement_id": int(entry.get("id", 0)),
					"clan_id": clan_id,
					"clan_name": str(c_vis["name"]),
					"target_region_id": target_id,
					"target_region_name": str(target_r["name"]),
					"garrison": units.duplicate(true),
					"summary": "REFUERZOS CONSOLIDADOS (%s): tropas [%s] llegaron a %s." % [
						str(c_vis["name"]),
						_format_garrison_short(units),
						str(target_r["name"]),
					],
				})
			else:
				entry["last_safe_region_id"] = next_id
				remaining.append(entry)
		else:
			cycles_rem -= 1
			entry["cycles_remaining"] = cycles_rem
			if cycles_rem <= 0:
				_add_garrison_units(target_r, units)
				var c_vis := get_clan_visual(clan_id)
				events.append({
					"kind": "reinforcement_delivered",
					"severity": "success" if clan_id == "clan_circulo_ceniza" else "info",
					"cycle": current_cycle,
					"reinforcement_id": int(entry.get("id", 0)),
					"clan_id": clan_id,
					"clan_name": str(c_vis["name"]),
					"target_region_id": target_id,
					"target_region_name": str(target_r["name"]),
					"garrison": units.duplicate(true),
					"summary": "REFUERZOS CONSOLIDADOS (%s): tropas [%s] llegaron a %s." % [
						str(c_vis["name"]),
						_format_garrison_short(units),
						str(target_r["name"]),
					],
				})
			else:
				remaining.append(entry)

	in_transit_reinforcements = remaining
	return events


func _resolve_ready_banner_captures(current_cycle: int) -> Array[Dictionary]:
	## Resuelve cualquier bandera que haya alcanzado >= 100.0 ANTES de aplicar la decadencia de cierre de ciclo.
	var events: Array[Dictionary] = []
	for r in regions:
		var sorted := get_sorted_siege_banners(r)
		if sorted.is_empty():
			continue
		var top: Dictionary = sorted[0]
		if float(top.get("progress", 0.0)) >= GameData.SIEGE_BANNER_CAPTURE_THRESHOLD:
			var cap_res := _capture_region_for_clan(r, str(top["clan_id"]), current_cycle)
			for ev in cap_res["events"]:
				events.append(ev)
	return events


func _tick_siege_banners_decay(current_cycle: int) -> Array[Dictionary]:
	## Aplica pérdida por frontera perdida (-10%/ciclo) o decadencia lenta por inactividad (-5%/ciclo).
	## Elimina automáticamente cualquier bandera que caiga a <= 0.0.
	var events: Array[Dictionary] = []
	for r in regions:
		if not (r.get("siege_banners", null) is Dictionary):
			r["siege_banners"] = {}
			continue
		var banners: Dictionary = r["siege_banners"]
		if banners.is_empty():
			continue
		var rid := str(r["id"])
		var region_name := str(r["name"])
		var keys: Array = banners.keys().duplicate()
		for cid_raw in keys:
			var cid := str(cid_raw)
			var b: Dictionary = banners[cid]
			var prev_prog := clampf(float(b.get("progress", 0.0)), 0.0, 100.0)
			var src_id := str(b.get("source_region_id", ""))
			var border_lost := bool(b.get("border_lost", false))

			# Verificar si la región origen sigue perteneciendo al clan atacante y sigue conectada
			if not border_lost:
				var src_r := get_region(src_id)
				var src_valid := (
					src_id != ""
					and not src_r.is_empty()
					and get_region_clan_id(src_r) == cid
					and (r.get("neighbors", []) as Array).has(src_id)
				)
				if not src_valid:
					border_lost = true
					b["border_lost"] = true

			var decay := 0.0
			var kind := ""
			if border_lost:
				decay = GameData.SIEGE_BANNER_LOST_BORDER_DECAY
				kind = "siege_border_decay"
			else:
				var last_atk := int(b.get("last_attack_cycle", -1))
				if last_atk == current_cycle:
					b["idle_cycles"] = 0
					banners[cid] = b
					continue
				b["idle_cycles"] = int(b.get("idle_cycles", 0)) + 1
				decay = GameData.SIEGE_BANNER_IDLE_DECAY
				kind = "siege_idle_decay"

			var new_prog := clampf(prev_prog - decay, 0.0, 100.0)
			var extinguished := new_prog <= 0.0
			if extinguished:
				banners.erase(cid)
			else:
				b["progress"] = new_prog
				banners[cid] = b

			var c_vis := get_clan_visual(cid)
			var reason_lbl := "frontera perdida" if border_lost else "inactividad"
			var end_lbl := " y se extingue (0%)" if extinguished else (" (%d%% -> %d%%)" % [int(round(prev_prog)), int(round(new_prog))])
			events.append({
				"kind": kind,
				"severity": "warning" if border_lost else "info",
				"cycle": current_cycle,
				"region_id": rid,
				"region_name": region_name,
				"clan_id": cid,
				"clan_name": str(c_vis["name"]),
				"border_lost": border_lost,
				"prev_progress": prev_prog,
				"new_progress": new_prog,
				"delta": new_prog - prev_prog,
				"extinguished": extinguished,
				"summary": "DECADENCIA DE BANDERA (%s): %s en %s pierde -%d%%%s." % [
					reason_lbl,
					str(c_vis["name"]),
					region_name,
					int(round(decay)),
					end_lbl,
				],
			})
	return events


func fortify_region(region_id: String) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	if str(r["owner"]) != GameData.OWNER_PLAYER:
		return {"ok": false, "reason": "Solo puedes fortificar regiones propias."}
	var cur := int(r.get("fortification", 0))
	if cur >= 4:
		return {"ok": false, "reason": "Fortificación al máximo (Nv. 4)."}
	r["fortification"] = cur + 1
	return {"ok": true, "new_level": cur + 1, "region_name": str(r["name"])}


func liberate_to_partner(region_id: String) -> Dictionary:
	var r := get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var orig_partner := str(r.get("original_partner_clan_id", ""))
	if orig_partner == "":
		return {"ok": false, "reason": "Esta región no pertenece históricamente a ningún clan socio."}
	if str(r["owner"]) != GameData.OWNER_PLAYER:
		return {"ok": false, "reason": "Debes controlar la región primero para devolverla al clan socio."}
	r["owner"] = GameData.OWNER_ALLY
	r["partner_clan_id"] = orig_partner
	r["clan_id"] = orig_partner
	r["contested"] = false
	r["under_attack"] = false
	r["garrison"] = {"front": 2, "ranged": 1, "flank": 0, "legendary": 0}
	return {"ok": true, "partner_clan_id": orig_partner, "region_name": str(r["name"])}


func advance_cycle(cycle: int) -> Dictionary:
	## 1) Resuelve capturas >= 100% antes de decadencia, 2) aplica decadencia de banderas,
	## 3) avanza/consolida refuerzos en tránsito, 4) reduce treguas/intel, repone guarniciones y aplica presión rival.
	var ended_truces: Array[String] = []
	var replenished_count := 0
	var world_events: Array[String] = []
	var siege_events: Array[Dictionary] = []
	var reinforcement_events: Array[Dictionary] = []

	# Drenar eventos en cascada acumulados durante la ventana de acciones
	for bev in consume_buffered_events():
		if str(bev.get("kind", "")).begins_with("reinforcement_"):
			reinforcement_events.append(bev)
		else:
			siege_events.append(bev)

	# Fase A: Resolver cualquier bandera >= 100.0 ANTES de aplicar decadencia de cierre de ciclo
	var ready_cap_events := _resolve_ready_banner_captures(cycle)
	for ev in ready_cap_events:
		if str(ev.get("kind", "")).begins_with("reinforcement_"):
			reinforcement_events.append(ev)
		else:
			siege_events.append(ev)

	# Fase B: Aplicar decadencia de banderas por frontera perdida (-10%) o inactividad (-5%)
	var decay_events := _tick_siege_banners_decay(cycle)
	for ev in decay_events:
		siege_events.append(ev)
	var sub_decay_events := _tick_subzone_banners_cycle(cycle)
	for ev in sub_decay_events:
		siege_events.append(ev)

	# Fase C: Avanzar / consolidar / detener refuerzos en tránsito
	var reinf_tick := advance_reinforcements(cycle)
	for ev in reinf_tick:
		reinforcement_events.append(ev)

	# Fase D: Contadores de tregua (región y frontera), inteligencia y reposición de guarniciones
	var f_keys: Array = frontier_truces.keys().duplicate()
	for fk_raw in f_keys:
		var fk := str(fk_raw)
		var rem_f := int(frontier_truces.get(fk, 0)) - 1
		if rem_f <= 0:
			frontier_truces.erase(fk)
		else:
			frontier_truces[fk] = rem_f

	for r in regions:
		r["under_attack"] = false
		var truce := int(r.get("truce_cycles", 0))
		if truce > 0:
			r["truce_cycles"] = truce - 1
			if int(r["truce_cycles"]) == 0:
				ended_truces.append(str(r["name"]))
		var intel := int(r.get("intel_cycles", 0))
		if intel > 0:
			r["intel_cycles"] = intel - 1

		var g: Dictionary = r["garrison"]
		var mg: Dictionary = r["max_garrison"]
		for key in ["front", "ranged", "flank"]:
			if int(g.get(key, 0)) < int(mg.get(key, 0)):
				g[key] = int(g.get(key, 0)) + 1
				replenished_count += 1
				break

	for r in regions:
		var owner := str(r["owner"])
		var has_banners := not get_sorted_siege_banners(r).is_empty()
		var rival_neighbor := _find_neighbor_with_owner(r, GameData.OWNER_RIVAL)
		var has_rival_neighbor := not rival_neighbor.is_empty()

		if owner == GameData.OWNER_NEUTRAL:
			r["contested"] = has_banners or has_rival_neighbor or bool(r.get("is_trade_chokepoint", false))
		elif owner == GameData.OWNER_ALLY and has_rival_neighbor and int(r.get("truce_cycles", 0)) == 0:
			if cycle % 2 == 0:
				r["contested"] = true
				var g: Dictionary = r["garrison"]
				var total_units := int(g.get("front", 0)) + int(g.get("ranged", 0)) + int(g.get("flank", 0))
				if total_units > 1:
					if int(g.get("front", 0)) > 0:
						g["front"] = int(g["front"]) - 1
					elif int(g.get("ranged", 0)) > 0:
						g["ranged"] = int(g["ranged"]) - 1
					world_events.append("Incursión rival sobre %s (en disputa; guarnición aliada debilitada)." % str(r["name"]))
				else:
					var attacker_clan_id := get_region_clan_id(rival_neighbor)
					var attacker_vis := get_region_clan_visual(rival_neighbor)
					r["owner"] = GameData.OWNER_RIVAL
					r["clan_id"] = attacker_clan_id
					r["partner_clan_id"] = ""
					r["contested"] = true
					r["garrison"] = {"front": 2, "ranged": 1, "flank": 0, "legendary": 0}
					world_events.append("¡ALERTA TERRITORIAL! %s tomó %s a tu clan socio." % [str(attacker_vis["name"]), str(r["name"])])
					for cev in _handle_ownership_transfer_cascades(str(r["id"]), attacker_clan_id, cycle):
						if str(cev.get("kind", "")).begins_with("reinforcement_"):
							reinforcement_events.append(cev)
						else:
							siege_events.append(cev)
		elif owner == GameData.OWNER_ALLY and not has_rival_neighbor:
			r["contested"] = has_banners
		elif has_banners:
			r["contested"] = true

	# Fase E: IA de Clanes Rivales con Banderas de Asedio (Carrera al 100%)
	var ai_events := _run_rival_ai_siege_turn(cycle)
	for aev in ai_events:
		if str(aev.get("kind", "")).begins_with("reinforcement_"):
			reinforcement_events.append(aev)
		else:
			siege_events.append(aev)

	return {
		"ended_truces": ended_truces,
		"replenished_units": replenished_count,
		"world_events": world_events,
		"siege_events": siege_events,
		"reinforcement_events": reinforcement_events,
	}


func _run_rival_ai_siege_turn(current_cycle: int) -> Array[Dictionary]:
	## Cada clan rival activo en el mapa ejecuta 1 operación de asedio por ciclo sobre una frontera sin tregua,
	## compitiendo con Banderas de Asedio (+25% victoria / -15% si la guarnición defensora resiste).
	var events: Array[Dictionary] = []
	var rival_regions_by_clan: Dictionary = {}
	for r in regions:
		if str(r.get("owner", "")) == GameData.OWNER_RIVAL:
			var cid := get_region_clan_id(r)
			if not rival_regions_by_clan.has(cid):
				rival_regions_by_clan[cid] = []
			(rival_regions_by_clan[cid] as Array).append(r)

	var rival_clans: Array = rival_regions_by_clan.keys()
	rival_clans.sort()

	for cid_raw in rival_clans:
		var cid := str(cid_raw)
		var owned_list: Array = rival_regions_by_clan[cid]
		var best_target_id := ""
		var best_source_id := ""
		var best_score := -1

		for src_raw in owned_list:
			var src_r: Dictionary = src_raw
			var src_id := str(src_r["id"])
			for nb_raw in src_r.get("neighbors", []):
				var nb_id := str(nb_raw)
				var nb_r := get_region(nb_id)
				if nb_r.is_empty():
					continue
				if get_region_clan_id(nb_r) == cid:
					continue
				# Respetar siempre el tiempo de protección / tregua activa
				if int(nb_r.get("truce_cycles", 0)) > 0:
					continue
				# No atacar otro clan rival si hay neutrales/jugadores más relevantes, pero permitirlo con baja prioridad
				var nb_owner := str(nb_r.get("owner", GameData.OWNER_NEUTRAL))
				var banners: Dictionary = nb_r.get("siege_banners", {})
				var score := 10
				if banners.has(cid) and not bool((banners[cid] as Dictionary).get("border_lost", false)):
					score = 120 + int(round(float((banners[cid] as Dictionary).get("progress", 0.0))))
				elif nb_owner == GameData.OWNER_NEUTRAL:
					score = 75 if not banners.is_empty() else 60
				elif nb_owner == GameData.OWNER_PLAYER:
					score = 45
				elif nb_owner == GameData.OWNER_ALLY:
					score = 30
				else:
					score = 15

				# Pequeño desempate determinista por región y ciclo
				score += (int(nb_id.hash()) + current_cycle) % 7
				if score > best_score:
					best_score = score
					best_target_id = nb_id
					best_source_id = src_id

		if best_target_id == "":
			continue

		var target_r := get_region(best_target_id)
		var adj_rival_count := 0
		for n_raw in target_r.get("neighbors", []):
			var nr := get_region(str(n_raw))
			if not nr.is_empty() and get_region_clan_id(nr) == cid:
				adj_rival_count += 1

		var rival_atk_power := 64 + adj_rival_count * 6 + ((current_cycle * 7 + absi(int(best_target_id.hash()))) % 14)
		var def_power := get_region_garrison_power(
			target_r,
			1 if str(target_r.get("owner", "")) == GameData.OWNER_PLAYER else 0
		)
		var attacker_won := rival_atk_power > def_power
		var res := apply_siege_combat_outcome(best_target_id, cid, attacker_won, current_cycle, best_source_id)
		if bool(res.get("ok", false)):
			for ev in res.get("events", []):
				events.append(ev)

	return events


func is_region_threatened_by_rival(region_id: String) -> bool:
	var r := get_region(region_id)
	if r.is_empty():
		return false
	return not _find_neighbor_with_owner(r, GameData.OWNER_RIVAL).is_empty()


func spark_frontier_dispute() -> String:
	## Activa disputa en una región fronteriza neutral o expuesta (usado por eventos de era hostiles).
	for r in regions:
		if str(r.get("owner", "")) == GameData.OWNER_NEUTRAL and not bool(r.get("contested", false)):
			r["contested"] = true
			return str(r["name"])
	for r in regions:
		if str(r.get("owner", "")) == GameData.OWNER_NEUTRAL:
			r["contested"] = true
			return str(r["name"])
	return ""


func _find_neighbor_with_owner(region: Dictionary, target_owner: String) -> Dictionary:
	for n_raw in region.get("neighbors", []):
		var nb := get_region(str(n_raw))
		if not nb.is_empty() and str(nb.get("owner", "")) == target_owner:
			return nb
	return {}


func _normalize_region(raw: Dictionary) -> Dictionary:
	var copy := raw.duplicate(true)
	if not copy.has("owner"):
		copy["owner"] = GameData.OWNER_NEUTRAL
	if not copy.has("partner_clan_id"):
		copy["partner_clan_id"] = ""
	if not copy.has("original_partner_clan_id"):
		copy["original_partner_clan_id"] = str(copy["partner_clan_id"])
	if not copy.has("clan_id") or str(copy["clan_id"]) == "":
		copy["clan_id"] = get_region_clan_id(copy)
	if not copy.has("is_port"):
		copy["is_port"] = false
	if not copy.has("is_trade_chokepoint"):
		copy["is_trade_chokepoint"] = false
	if not copy.has("produces_trade_resource"):
		copy["produces_trade_resource"] = ""
	if not copy.has("contested"):
		copy["contested"] = false
	if not copy.has("under_attack"):
		copy["under_attack"] = false
	if not copy.has("fortification"):
		copy["fortification"] = 0
	if not copy.has("truce_cycles"):
		copy["truce_cycles"] = 0
	if not copy.has("intel_cycles"):
		copy["intel_cycles"] = 0
	copy["siege_banners"] = _normalize_siege_banners(copy.get("siege_banners", {}))
	if not copy.has("terrain_def_bonus"):
		copy["terrain_def_bonus"] = 0.0
	if not copy.has("yields"):
		copy["yields"] = {"food": 6, "stone": 6, "wood": 6, "essence": 4}
	if not copy.has("garrison"):
		copy["garrison"] = {"front": 1, "ranged": 1, "flank": 0, "legendary": 0}
	if not copy.has("max_garrison"):
		copy["max_garrison"] = (copy["garrison"] as Dictionary).duplicate(true)
	if not copy.has("biome") or str(copy["biome"]) == "":
		copy["biome"] = _infer_biome_from_terrain(str(copy.get("terrain", "")))
	else:
		copy["biome"] = GameData.normalize_biome_id(str(copy["biome"]))
	var cid_norm := str(copy.get("id", ""))
	if GameData.FIXED_SNOW_PEAK_REGION_IDS.has(cid_norm) or bool(copy.get("fixed_snow", false)):
		copy["biome"] = "snow"
		copy["fixed_snow"] = true
		copy["altitude"] = maxi(3, int(copy.get("altitude", 3)))
	else:
		if not copy.has("fixed_snow"):
			copy["fixed_snow"] = (str(copy["biome"]) == "snow")
		if not copy.has("altitude"):
			copy["altitude"] = 3 if str(copy["biome"]) == "snow" else (2 if str(copy["biome"]) in ["mountain", "volcano"] else 1)
	if str(copy["biome"]) != "coast" and not bool(copy.get("is_sanctuary", false)):
		copy["is_port"] = false
	if not copy.has("macro_zone") or str(copy["macro_zone"]) == "":
		copy["macro_zone"] = _infer_macro_zone_from_biome(str(copy["biome"]))
	if not copy.has("neighbors"):
		copy["neighbors"] = []
	return copy


func _infer_biome_from_terrain(terrain: String) -> String:
	var t := terrain.to_lower()
	if t.contains("tundra") or t.contains("estepa helada"):
		return "tundra"
	if t.contains("nieve") or t.contains("nevad") or t.contains("cumbre") or t.contains("glaciar") or t.contains("helad"):
		return "snow"
	if t.contains("marisma") or t.contains("ciénaga") or t.contains("pantano") or t.contains("estuario"):
		return "marsh"
	if t.contains("puerto") or t.contains("costa") or t.contains("golfo") or t.contains("isla"):
		return "coast"
	if t.contains("volc") or t.contains("magma") or t.contains("caldera") or t.contains("lava"):
		return "volcano"
	if t.contains("ceniza") or t.contains("escoria") or t.contains("cráter") or t.contains("obsidiana") or t.contains("ruin"):
		return "ash"
	if t.contains("desierto") or t.contains("dunas") or t.contains("cristal"):
		return "desert"
	if t.contains("bosque") or t.contains("espesura") or t.contains("brezo") or t.contains("zarza") or t.contains("aserradero") or t.contains("selva"):
		return "forest"
	if t.contains("risco") or t.contains("sierra") or t.contains("montaña") or t.contains("cantera") or t.contains("escarpa"):
		return "mountain"
	return "plains"


func _infer_macro_zone_from_biome(biome: String) -> String:
	match GameData.normalize_biome_id(biome):
		"forest": return "bosques_tinta"
		"coast": return "marismas_golfo"
		"marsh": return "cienagas_bruma"
		"mountain": return "sierra_agonia"
		"snow": return "cumbres_heladas"
		"tundra": return "estepa_tundra"
		"volcano": return "caldera_volcan"
		"ash": return "falla_vacio"
		"desert": return "paramos_caravana"
		_: return "cuenca_ceniza"


func _normalize_siege_banners(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	for cid_raw in (raw as Dictionary).keys():
		var cid := str(cid_raw).strip_edges()
		if cid == "":
			continue
		var entry_raw: Variant = (raw as Dictionary)[cid_raw]
		if not (entry_raw is Dictionary):
			continue
		var entry: Dictionary = entry_raw
		var prog := clampf(float(entry.get("progress", 0.0)), 0.0, 100.0)
		if prog <= 0.0:
			continue
		out[cid] = {
			"clan_id": cid,
			"progress": prog,
			"source_region_id": str(entry.get("source_region_id", "")),
			"border_lost": bool(entry.get("border_lost", false)),
			"idle_cycles": maxi(0, int(entry.get("idle_cycles", 0))),
			"last_attack_cycle": int(entry.get("last_attack_cycle", 0)),
		}
	return out


func _normalize_reinforcement(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	var origin_id := str(d.get("origin_region_id", ""))
	var target_id := str(d.get("target_region_id", ""))
	var clan_id := str(d.get("clan_id", ""))
	if origin_id == "" or target_id == "" or clan_id == "":
		return {}
	var g_raw: Variant = d.get("garrison", {})
	var g_dict: Dictionary = g_raw if g_raw is Dictionary else {}
	var norm_g: Dictionary = {
		"front": maxi(0, int(g_dict.get("front", 0))),
		"ranged": maxi(0, int(g_dict.get("ranged", 0))),
		"flank": maxi(0, int(g_dict.get("flank", 0))),
		"legendary": maxi(0, int(g_dict.get("legendary", 0))),
	}
	if int(norm_g["front"]) + int(norm_g["ranged"]) + int(norm_g["flank"]) + int(norm_g["legendary"]) <= 0:
		return {}
	var path_arr: Array[String] = []
	var raw_path: Variant = d.get("path", [])
	if raw_path is Array:
		for p in (raw_path as Array):
			path_arr.append(str(p))
	if path_arr.is_empty():
		path_arr = [origin_id, target_id]
	var rid := int(d.get("id", _next_reinforcement_id))
	if rid >= _next_reinforcement_id:
		_next_reinforcement_id = rid + 1
	return {
		"id": rid,
		"clan_id": clan_id,
		"origin_region_id": origin_id,
		"target_region_id": target_id,
		"last_safe_region_id": str(d.get("last_safe_region_id", origin_id)),
		"path": path_arr,
		"step_index": maxi(0, int(d.get("step_index", 0))),
		"cycles_remaining": maxi(1, int(d.get("cycles_remaining", 1))),
		"garrison": norm_g,
		"status": str(d.get("status", "in_transit")),
	}


func serialize_reinforcements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in in_transit_reinforcements:
		out.append(entry.duplicate(true))
	return out


func load_reinforcements(raw_list: Variant) -> void:
	in_transit_reinforcements.clear()
	if not (raw_list is Array):
		return
	for item in (raw_list as Array):
		var norm := _normalize_reinforcement(item)
		if not norm.is_empty():
			in_transit_reinforcements.append(norm)


func to_dict() -> Dictionary:
	var serialized: Array[Dictionary] = []
	for r in regions:
		var copy := r.duplicate(true)
		var p: Vector2 = r["pos"]
		copy["pos"] = [p.x, p.y]
		copy["siege_banners"] = _normalize_siege_banners(r.get("siege_banners", {}))
		serialized.append(copy)

	var serialized_clans: Dictionary = {}
	for cid in custom_clans.keys():
		var c: Dictionary = custom_clans[cid]
		var col: Color = c["color"]
		serialized_clans[cid] = {
			"id": str(c["id"]),
			"name": str(c["name"]),
			"short_tag": str(c["short_tag"]),
			"relation": str(c["relation"]),
			"color": col.to_html(false),
		}
	return {
		"regions": serialized,
		"macro_regions": _serialize_macro_regions(),
		"custom_clans": serialized_clans,
		"in_transit_reinforcements": serialize_reinforcements(),
		"frontier_truces": frontier_truces.duplicate(true),
		"discovered_regions_by_clan": discovered_regions_by_clan.duplicate(true),
		"anchored_regions": anchored_regions.duplicate(true),
		"next_reinforcement_id": _next_reinforcement_id,
	}


func from_dict(data: Dictionary) -> void:
	custom_clans.clear()
	macro_regions.clear()
	in_transit_reinforcements.clear()
	frontier_truces.clear()
	discovered_regions_by_clan.clear()
	fog_visual_enabled = true
	anchored_regions.clear()
	_buffered_events.clear()
	_next_reinforcement_id = maxi(1, int(data.get("next_reinforcement_id", 1)))
	var raw_disc: Variant = data.get("discovered_regions_by_clan", {})
	if raw_disc is Dictionary:
		for dcid in (raw_disc as Dictionary).keys():
			var lst: Array[String] = []
			var rv: Variant = (raw_disc as Dictionary)[dcid]
			if rv is Array:
				for item_id in rv:
					var sid := str(item_id)
					if sid != "" and not lst.has(sid):
						lst.append(sid)
			discovered_regions_by_clan[str(dcid)] = lst
	var raw_anc: Variant = data.get("anchored_regions", {})
	if raw_anc is Dictionary:
		for ak in (raw_anc as Dictionary).keys():
			var av: Variant = (raw_anc as Dictionary)[ak]
			if av is Dictionary:
				anchored_regions[str(ak)] = (av as Dictionary).duplicate(true)
	var raw_ft: Variant = data.get("frontier_truces", {})
	if raw_ft is Dictionary:
		for fk in (raw_ft as Dictionary).keys():
			var fv := int((raw_ft as Dictionary)[fk])
			if fv > 0:
				frontier_truces[str(fk)] = fv

	var raw_clans = data.get("custom_clans", {})
	if raw_clans is Dictionary:
		for cid in (raw_clans as Dictionary).keys():
			var c = (raw_clans as Dictionary)[cid]
			if c is Dictionary:
				var cd: Dictionary = c
				register_clan(
					str(cd.get("id", cid)),
					str(cd.get("name", cid)),
					str(cd.get("relation", GameData.OWNER_RIVAL)),
					Color("#" + str(cd.get("color", "63574C"))),
					str(cd.get("short_tag", ""))
				)

	regions.clear()
	var raw: Array = data.get("regions", [])
	for item in raw:
		if item is Dictionary:
			var item_dict: Dictionary = item
			var copy: Dictionary = item_dict.duplicate(true)
			var raw_pos = copy.get("pos", [0.5, 0.5])
			if raw_pos is Array and raw_pos.size() >= 2:
				copy["pos"] = Vector2(float(raw_pos[0]), float(raw_pos[1]))
			else:
				copy["pos"] = Vector2(0.5, 0.5)
			regions.append(_normalize_region(copy))

	if data.has("in_transit_reinforcements"):
		load_reinforcements(data.get("in_transit_reinforcements", []))
	elif data.has("pending_reinforcements"):
		load_reinforcements(data.get("pending_reinforcements", []))

	if regions.is_empty():
		reset_defaults()
		return

	ensure_all_six_biomes_present()

	var raw_mrs: Variant = data.get("macro_regions", [])
	if raw_mrs is Array and not (raw_mrs as Array).is_empty():
		for mr_item in (raw_mrs as Array):
			if mr_item is Dictionary:
				macro_regions.append(_normalize_macro_region(mr_item))
	else:
		# Retrocompatibilidad con snapshots JSON v4 anteriores sin macro_regions: reconstruir y alinear dueños con regiones
		for mr_raw in GameData.create_initial_macro_regions():
			var norm_mr := _normalize_macro_region(mr_raw)
			var subs: Dictionary = norm_mr["subzones"]
			for sk in subs.keys():
				var sub: Dictionary = subs[sk]
				var s_rid := str(sub.get("region_id", ""))
				var sr := get_region(s_rid)
				if not sr.is_empty():
					sub["owner"] = get_region_clan_id(sr)
					subs[sk] = sub
			norm_mr["subzones"] = subs
			macro_regions.append(norm_mr)

	_sync_regions_macro_metadata()


# ---------------------------------------------------------------------------
# Sistema de 16 Macro-Regiones y 48 Subzonas Tácticas (Control Parcial vs Completo)
# ---------------------------------------------------------------------------
func get_total_subzone_count() -> int:
	var total := 0
	for mr in macro_regions:
		var subs: Variant = mr.get("subzones", {})
		if subs is Dictionary:
			total += (subs as Dictionary).size()
	return total


func get_macro_region(mr_id: String) -> Dictionary:
	for mr in macro_regions:
		if str(mr.get("id", "")) == mr_id:
			return mr
	return {}


func get_macro_region_for_region(region_id: String) -> Dictionary:
	for mr in macro_regions:
		var rids: Variant = mr.get("region_ids", [])
		if rids is Array and (rids as Array).has(region_id):
			return mr
	return {}


func _recompute_macro_region_control(mr: Dictionary) -> void:
	var subs: Dictionary = mr.get("subzones", {})
	if subs.is_empty():
		mr["full_control"] = false
		mr["dominant_clan_id"] = "neutral"
		return
	var counts: Dictionary = {}
	var total := 0
	for sk in subs.keys():
		var sub: Dictionary = subs[sk]
		var ow := str(sub.get("owner", "neutral"))
		counts[ow] = int(counts.get(ow, 0)) + 1
		total += 1
	var best_clan := "neutral"
	var best_cnt := 0
	for cid in counts.keys():
		var c_str := str(cid)
		var c_n := int(counts[cid])
		if c_str != "neutral" and c_n > best_cnt:
			best_cnt = c_n
			best_clan = c_str
	if best_clan != "neutral" and best_cnt == total:
		mr["full_control"] = true
		mr["dominant_clan_id"] = best_clan
	else:
		mr["full_control"] = false
		mr["dominant_clan_id"] = best_clan


func _sync_regions_macro_metadata() -> void:
	for mr in macro_regions:
		_recompute_macro_region_control(mr)
		var mr_id := str(mr["id"])
		var mr_name := str(mr["name"])
		var is_full := bool(mr.get("full_control", false))
		var dom_clan := str(mr.get("dominant_clan_id", "neutral"))
		var subs: Dictionary = mr.get("subzones", {})
		for rid_raw in mr.get("region_ids", []):
			var r := get_region(str(rid_raw))
			if not r.is_empty():
				r["macro_region_id"] = mr_id
				r["macro_region_name"] = mr_name
				r["full_control"] = is_full
				r["macro_dominant_clan_id"] = dom_clan
				r["subzones"] = subs.duplicate(true)


func _sync_subzones_for_region_capture(region_id: String, new_clan_id: String) -> void:
	var mr := get_macro_region_for_region(region_id)
	if mr.is_empty():
		return
	var subs: Dictionary = mr.get("subzones", {})
	var touched := false
	for sk in subs.keys():
		var sub: Dictionary = subs[sk]
		if str(sub.get("region_id", "")) == region_id:
			sub["owner"] = new_clan_id
			sub["siege_banners"] = {}
			subs[sk] = sub
			touched = true
	if touched:
		mr["subzones"] = subs
		_sync_regions_macro_metadata()


func _format_basic_resource_es(res_id: String) -> String:
	match res_id:
		"wood":
			return "Madera"
		"stone":
			return "Piedra"
		"food":
			return "Alimento"
		_:
			return res_id.capitalize()


func get_macro_region_control_state(mr_id: String, clan_id: String = "clan_circulo_ceniza") -> Dictionary:
	var mr := get_macro_region(mr_id)
	if mr.is_empty():
		return {}
	_recompute_macro_region_control(mr)
	var subs: Dictionary = mr.get("subzones", {})
	var total := subs.size()
	var owned := 0
	var partial_res := {"food": 0, "stone": 0, "wood": 0}
	var sorted_keys: Array = subs.keys()
	sorted_keys.sort()
	var sub_list: Array[Dictionary] = []

	for sk_raw in sorted_keys:
		var sk := str(sk_raw)
		var sub: Dictionary = subs[sk]
		var s_copy := sub.duplicate(true)
		s_copy["key"] = sk
		sub_list.append(s_copy)
		if str(sub.get("owner", "neutral")) == clan_id:
			owned += 1
			var bres := str(sub.get("base_resource", "stone"))
			var amt := maxi(1, int(sub.get("amount", 1)))
			if partial_res.has(bres):
				partial_res[bres] = int(partial_res[bres]) + amt

	var full_for_clan := (total > 0 and owned == total)
	var bonus_cfg: Dictionary = mr.get("full_control_bonus", {})
	var mana_gain := int(bonus_cfg.get("mana", 3)) if full_for_clan else 0
	var essence_gain := int(bonus_cfg.get("essence", 10)) if full_for_clan else 0
	var extra_res := str(bonus_cfg.get("extra_resource", "stone"))
	var extra_amt := int(bonus_cfg.get("extra_amount", 2)) if full_for_clan else 0
	var def_bonus := float(bonus_cfg.get("defense_bonus", 0.25)) if full_for_clan else 0.0
	var prod_bonus := float(bonus_cfg.get("prod_bonus", 0.10)) if full_for_clan else 0.0

	var prod_parts := PackedStringArray()
	for rk in ["stone", "wood", "food"]:
		if int(partial_res[rk]) > 0:
			prod_parts.append("+%d %s" % [int(partial_res[rk]), _format_basic_resource_es(rk)])
	var partial_prod_str := ", ".join(prod_parts) if not prod_parts.is_empty() else "Sin producción directa"

	var status_line := ""
	if full_for_clan:
		status_line = "¡CONTROL COMPLETO! (%d/%d) · BONO DE REGIÓN (%s)" % [
			owned, total, str(bonus_cfg.get("label", "+3 Maná, +10 Esencia, +25% Def"))
		]
	elif owned > 0:
		status_line = "Control Regional: Parcial (%d/%d subzonas) · Producción: %s (sin Maná ni Esencia)" % [
			owned, total, partial_prod_str
		]
	else:
		var dom_id := str(mr.get("dominant_clan_id", "neutral"))
		var dom_vis := get_clan_visual(dom_id, GameData.OWNER_NEUTRAL if dom_id == "neutral" else GameData.OWNER_RIVAL)
		var dom_full_tag := "Control Completo" if bool(mr.get("full_control", false)) else "En disputa / Parcial"
		status_line = "Control Regional: %s (%s · 0/%d propias) · Bono al unificar: %s" % [
			dom_full_tag,
			str(dom_vis["name"]),
			total,
			str(bonus_cfg.get("label", "+3 Maná, +10 Esencia")),
		]

	return {
		"macro_region_id": mr_id,
		"name": str(mr["name"]),
		"biome": str(mr["biome"]),
		"region_ids": (mr.get("region_ids", []) as Array).duplicate(),
		"owned_count": owned,
		"total_count": total,
		"full_control": full_for_clan,
		"any_full_control": bool(mr.get("full_control", false)),
		"dominant_clan_id": str(mr.get("dominant_clan_id", "neutral")),
		"partial_resources": partial_res,
		"extra_resource": extra_res,
		"extra_amount": extra_amt,
		"mana_gain": mana_gain,
		"essence_gain": essence_gain,
		"defense_bonus": def_bonus,
		"prod_bonus": prod_bonus,
		"full_bonus_label": str(bonus_cfg.get("label", "")),
		"status_line": status_line,
		"subzones": sub_list,
	}


func get_subzone_production_totals(clan_id: String = "clan_circulo_ceniza") -> Dictionary:
	var totals := {
		"food": 0,
		"stone": 0,
		"wood": 0,
		"mana": 0,
		"essence": 0,
		"owned_subzones": 0,
		"total_subzones": 0,
		"full_control_regions": 0,
		"total_macro_regions": macro_regions.size(),
	}
	for mr in macro_regions:
		var st := get_macro_region_control_state(str(mr["id"]), clan_id)
		if st.is_empty():
			continue
		totals["total_subzones"] = int(totals["total_subzones"]) + int(st["total_count"])
		totals["owned_subzones"] = int(totals["owned_subzones"]) + int(st["owned_count"])
		var pres: Dictionary = st["partial_resources"]
		totals["food"] = int(totals["food"]) + int(pres.get("food", 0))
		totals["stone"] = int(totals["stone"]) + int(pres.get("stone", 0))
		totals["wood"] = int(totals["wood"]) + int(pres.get("wood", 0))
		if bool(st["full_control"]):
			totals["full_control_regions"] = int(totals["full_control_regions"]) + 1
			totals["mana"] = int(totals["mana"]) + int(st["mana_gain"])
			totals["essence"] = int(totals["essence"]) + int(st["essence_gain"])
			var ex_r := str(st["extra_resource"])
			var ex_a := int(st["extra_amount"])
			if totals.has(ex_r):
				totals[ex_r] = int(totals[ex_r]) + ex_a
	return totals


func get_region_full_control_def_bonus(region_id: String) -> float:
	if region_id == "":
		return 0.0
	var r := get_region(region_id)
	if r.is_empty():
		return 0.0
	var mr := get_macro_region_for_region(region_id)
	if mr.is_empty():
		return 0.0
	if bool(mr.get("full_control", false)) and str(mr.get("dominant_clan_id", "")) == get_region_clan_id(r):
		var bonus: Dictionary = mr.get("full_control_bonus", {})
		return float(bonus.get("defense_bonus", 0.0))
	return 0.0


func _clip_world_poly_halfplane(verts: Array[Vector2], owners: Array[String], plane_pt: Vector2, plane_normal: Vector2, clipper_id: String) -> Dictionary:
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
			var t := clampf(d0 / maxf(0.000001, d0 - d1), 0.0, 1.0)
			out_v.append(p0)
			out_o.append(e_own)
			out_v.append(p0.lerp(p1, t))
			out_o.append(clipper_id)
		elif not in0 and in1:
			var t := clampf(d0 / minf(-0.000001, d0 - d1), 0.0, 1.0)
			out_v.append(p0.lerp(p1, t))
			out_o.append(e_own)
	var clean_v: Array[Vector2] = []
	var clean_o: Array[String] = []
	var m := out_v.size()
	for i in range(m):
		if out_v[i].distance_to(out_v[(i + 1) % m]) > 0.0004:
			clean_v.append(out_v[i])
			clean_o.append(out_o[i])
	return {"verts": clean_v, "owners": clean_o}


func _ensure_subzone_adjacency_cache() -> void:
	## Calcula en espacio de mundo las aristas Voronoi exactas que comparte cada sector de subzona
	## con regiones vecinas y con subzonas hermanas contiguas dentro de la misma región.
	var sig := "%d|%d" % [regions.size(), macro_regions.size()]
	if sig == _subzone_adj_cache_sig and not _subzone_adj_cache.is_empty():
		return
	_subzone_adj_cache_sig = sig
	_subzone_adj_cache.clear()
	if regions.is_empty():
		return

	var nn_dists: Array[float] = []
	for i in range(regions.size()):
		var pi: Vector2 = regions[i]["pos"]
		var best := 999.0
		for j in range(regions.size()):
			if i != j:
				best = minf(best, pi.distance_to(regions[j]["pos"] as Vector2))
		if best < 900.0:
			nn_dists.append(best)
	nn_dists.sort()
	var med_d := nn_dists[nn_dists.size() / 2] if not nn_dists.is_empty() else 0.16
	var base_reach := clampf(med_d * 1.25, 0.135, 0.28)

	for i in range(regions.size()):
		var ra: Dictionary = regions[i]
		var a_id := str(ra["id"])
		var mr := get_macro_region_for_region(a_id)
		if mr.is_empty():
			continue
		var mr_id := str(mr["id"])
		var subs: Dictionary = mr.get("subzones", {})
		var sorted_keys: Array = subs.keys()
		sorted_keys.sort()
		var local_keys: Array[String] = []
		for sk_raw in sorted_keys:
			var sk := str(sk_raw)
			if str((subs[sk] as Dictionary).get("region_id", "")) == a_id:
				local_keys.append(sk)
		if local_keys.is_empty():
			continue

		if local_keys.size() == 1:
			var nbs: Array[String] = []
			for nb_raw in ra.get("neighbors", []):
				nbs.append(str(nb_raw))
			_subzone_adj_cache["%s|%s" % [mr_id, local_keys[0]]] = {"regions": nbs, "siblings": []}
			continue

		# Construir polígono Voronoi de la región exactamente igual que MapCanvas
		var pa: Vector2 = ra["pos"]
		var cell_reach := base_reach * (1.06 if bool(ra.get("is_port", false)) else 0.98)
		var verts: Array[Vector2] = []
		var owners: Array[String] = []
		for s in range(16):
			var ang := float(s) * (TAU / 16.0)
			var jag := 1.0 + (hash_unit(a_id + "_coast_" + str(s)) - 0.5) * 0.16
			verts.append(pa + Vector2(cos(ang), sin(ang)) * (cell_reach * jag))
			owners.append("")
		for j in range(regions.size()):
			if i == j:
				continue
			var rb: Dictionary = regions[j]
			var pb: Vector2 = rb["pos"]
			var dist := pa.distance_to(pb)
			if dist < 0.001 or dist > cell_reach * 3.0:
				continue
			var clipped := _clip_world_poly_halfplane(verts, owners, (pa + pb) * 0.5, (pa - pb) / dist, str(rb["id"]))
			verts = clipped["verts"]
			owners = clipped["owners"]
			if verts.size() < 3:
				break

		# Recortar en 2, 3 o 4 sectores exactos y medir la longitud real de frontera compartida con cada vecino
		var count := local_keys.size()
		var base_ang := get_subzone_base_angle(a_id)
		var per_sub_edge_lens: Array[Dictionary] = []
		var total_nb_len: Dictionary = {}

		for k in range(count):
			var sv: Array[Vector2] = verts.duplicate()
			var so: Array[String] = owners.duplicate()
			if count == 2:
				var n0 := Vector2(-sin(base_ang), cos(base_ang))
				var c2 := _clip_world_poly_halfplane(sv, so, pa, n0 if k == 0 else -n0, "__cut__")
				sv = c2["verts"]
				so = c2["owners"]
			else:
				var step := TAU / float(count)
				var a0 := base_ang + float(k) * step
				var a1 := a0 + step
				var c_a := _clip_world_poly_halfplane(sv, so, pa, Vector2(-sin(a0), cos(a0)), "__cut__")
				var c_b := _clip_world_poly_halfplane(c_a["verts"], c_a["owners"], pa, Vector2(sin(a1), -cos(a1)), "__cut__")
				sv = c_b["verts"]
				so = c_b["owners"]

			var lens: Dictionary = {}
			for e_i in range(sv.size()):
				var e_own := so[e_i]
				if e_own == "" or e_own == "__cut__":
					continue
				var seg_l := sv[e_i].distance_to(sv[(e_i + 1) % sv.size()])
				lens[e_own] = float(lens.get(e_own, 0.0)) + seg_l
				total_nb_len[e_own] = float(total_nb_len.get(e_own, 0.0)) + seg_l
			per_sub_edge_lens.append(lens)

		for k in range(count):
			var sk := local_keys[k]
			var lens: Dictionary = per_sub_edge_lens[k]
			var touching_regs: Array[String] = []
			for nb_raw in ra.get("neighbors", []):
				var nb_id := str(nb_raw)
				var sl := float(lens.get(nb_id, 0.0))
				var tot_l := maxf(0.0001, float(total_nb_len.get(nb_id, 0.0)))
				# Contacto directo real: la subzona debe poseer la frontera principal (>= 50% de la arista compartida)
				# para que un roce lateral nunca permita saltarse la mitad frontal de una región dividida
				if sl >= 0.020 and (sl / tot_l) >= 0.50:
					touching_regs.append(nb_id)

			# Subzonas hermanas contiguas dentro de la misma región (en 4 cuadrantes, solo los 2 adyacentes, no el opuesto diagonal)
			var sibs: Array[String] = []
			if count == 2:
				sibs.append(local_keys[1 - k])
			else:
				var prev_k := (k - 1 + count) % count
				var next_k := (k + 1) % count
				if not sibs.has(local_keys[prev_k]):
					sibs.append(local_keys[prev_k])
				if not sibs.has(local_keys[next_k]):
					sibs.append(local_keys[next_k])

			_subzone_adj_cache["%s|%s" % [mr_id, sk]] = {
				"regions": touching_regs,
				"siblings": sibs,
			}


func get_subzone_adjacency(mr_id: String, subzone_key: String) -> Dictionary:
	_ensure_subzone_adjacency_cache()
	var k := "%s|%s" % [mr_id, subzone_key]
	if _subzone_adj_cache.has(k):
		return _subzone_adj_cache[k]
	return {"regions": [], "siblings": []}


func get_subzone_attack_frontiers_info(region_id: String, subzone_key: String, clan_id: String = "clan_circulo_ceniza") -> Dictionary:
	## Devuelve únicamente las fronteras adyacentes en CONTACTO DIRECTO con el sector geométrico de esta subzona.
	var mr := get_macro_region_for_region(region_id)
	if mr.is_empty():
		return {"available": [], "protected": [], "min_remaining": 0, "has_adjacent_sibling": false}
	var mr_id := str(mr["id"])
	var subs: Dictionary = mr.get("subzones", {})
	if not subs.has(subzone_key):
		return {"available": [], "protected": [], "min_remaining": 0, "has_adjacent_sibling": false}
	var sub: Dictionary = subs[subzone_key]
	var target_rid := str(sub.get("region_id", region_id))

	var adj := get_subzone_adjacency(mr_id, subzone_key)
	var touching_regs: Array = adj.get("regions", [])
	var touching_sibs: Array = adj.get("siblings", [])

	var available: Array[Dictionary] = []
	var protected: Array[Dictionary] = []
	var min_rem := 999
	for sid_raw in touching_regs:
		var sid := str(sid_raw)
		var nb := get_region(sid)
		if nb.is_empty():
			continue
		# Comprobar si el clan posee la región vecina completa O una subzona vecina en contacto directo dentro de esa región
		var owns_contact := (get_region_clan_id(nb) == clan_id)
		if not owns_contact:
			var nb_mr := get_macro_region_for_region(sid)
			if not nb_mr.is_empty():
				var nb_subs: Dictionary = nb_mr.get("subzones", {})
				for nb_sk in nb_subs.keys():
					var nb_sub: Dictionary = nb_subs[nb_sk]
					if str(nb_sub.get("region_id", "")) == sid and str(nb_sub.get("owner", "")) == clan_id:
						var nb_adj := get_subzone_adjacency(str(nb_mr["id"]), str(nb_sk))
						if (nb_adj.get("regions", []) as Array).has(target_rid):
							owns_contact = true
							break
		if not owns_contact:
			continue
		var rem := get_frontier_truce(sid, target_rid)
		var entry := {
			"source_id": sid,
			"source_name": str(nb["name"]),
			"cycles_remaining": rem,
		}
		if rem > 0:
			protected.append(entry)
			min_rem = mini(min_rem, rem)
		else:
			available.append(entry)

	var has_adj_sibling := false
	for sib_k_raw in touching_sibs:
		var sib_k := str(sib_k_raw)
		if subs.has(sib_k) and str((subs[sib_k] as Dictionary).get("owner", "")) == clan_id:
			has_adj_sibling = true
			break

	return {
		"available": available,
		"protected": protected,
		"min_remaining": 0 if min_rem == 999 else min_rem,
		"has_adjacent_sibling": has_adj_sibling,
	}


func can_attack_subzone(region_id: String, subzone_key: String, preferred_source_id: String = "") -> Dictionary:
	var mr := get_macro_region_for_region(region_id)
	if mr.is_empty():
		return {"ok": false, "reason": "Macro-Región no encontrada."}
	var subs: Dictionary = mr.get("subzones", {})
	if not subs.has(subzone_key):
		return {"ok": false, "reason": "Subzona no encontrada."}
	var sub: Dictionary = subs[subzone_key]
	var sub_owner := str(sub.get("owner", "neutral"))
	if sub_owner == "clan_circulo_ceniza":
		return {"ok": false, "reason": "Esta subzona ya pertenece a tu clan."}
	var ow_vis := get_clan_visual(sub_owner, GameData.OWNER_NEUTRAL if sub_owner == "neutral" else GameData.OWNER_RIVAL)
	if str(ow_vis.get("relation", "")) == GameData.OWNER_ALLY:
		return {"ok": false, "reason": "Pertenece a un Clan Socio comercial."}

	var target_rid := str(sub.get("region_id", region_id))
	var target_r := get_region(target_rid)
	if target_r.is_empty():
		return {"ok": false, "reason": "Región anfitriona no encontrada."}
	if int(target_r.get("truce_cycles", 0)) > 0:
		return {"ok": false, "reason": "Región en tregua de captura (%d ciclo(s) restantes)." % int(target_r["truce_cycles"])}

	# Contacto geométrico directo: SOLO fronteras pegadas a ESTE sector de subzona o una subzona hermana contigua ya conquistada
	var f_info := get_subzone_attack_frontiers_info(target_rid, subzone_key, "clan_circulo_ceniza")
	var avail: Array = f_info["available"]
	var prot: Array = f_info["protected"]
	var has_adj_sibling := bool(f_info.get("has_adjacent_sibling", false))

	if preferred_source_id != "":
		for a in avail:
			if str((a as Dictionary)["source_id"]) == preferred_source_id:
				return {"ok": true, "reason": "", "source_region_id": preferred_source_id, "target_region_id": target_rid, "macro_region_id": str(mr["id"])}
		if has_adj_sibling and preferred_source_id == target_rid:
			return {"ok": true, "reason": "", "source_region_id": target_rid, "target_region_id": target_rid, "macro_region_id": str(mr["id"])}
		for p in prot:
			var pd: Dictionary = p
			if str(pd["source_id"]) == preferred_source_id:
				return {
					"ok": false,
					"reason": "Frontera %s -> %s en protección (%d ciclo(s) restantes)." % [
						str(pd["source_name"]), str(target_r["name"]), int(pd["cycles_remaining"])
					],
				}
		return {"ok": false, "reason": "La región seleccionada no está en contacto directo con %s." % str(sub["name"])}

	if not avail.is_empty():
		return {
			"ok": true,
			"reason": "",
			"source_region_id": str((avail[0] as Dictionary)["source_id"]),
			"target_region_id": target_rid,
			"macro_region_id": str(mr["id"]),
		}

	if has_adj_sibling:
		return {
			"ok": true,
			"reason": "",
			"source_region_id": target_rid,
			"target_region_id": target_rid,
			"macro_region_id": str(mr["id"]),
		}

	if not prot.is_empty():
		var first_p: Dictionary = prot[0]
		return {
			"ok": false,
			"reason": "Frontera %s -> %s en protección (%d ciclo(s) restantes)." % [
				str(first_p["source_name"]), str(target_r["name"]), int(f_info["min_remaining"])
			],
		}
	return {"ok": false, "reason": "Sin contacto directo con %s: conquista primero una subzona o región pegada a este sector." % str(sub["name"])}


func apply_subzone_siege_outcome(
	mr_id: String,
	subzone_key: String,
	attacker_clan_id: String,
	attacker_victory: bool,
	current_cycle: int,
	source_region_id: String = ""
) -> Dictionary:
	## Asedio por Banderas (+25% victoria / -15% defensa) a nivel de subzona táctica.
	## Si todas las subzonas de la Macro-Región caen bajo el mismo clan, unifica toda la región y activa full_control.
	var mr := get_macro_region(mr_id)
	if mr.is_empty():
		return {"ok": false, "reason": "Macro-Región no encontrada."}
	var subs: Dictionary = mr.get("subzones", {})
	if not subs.has(subzone_key):
		return {"ok": false, "reason": "Subzona no encontrada."}
	var sub: Dictionary = subs[subzone_key]
	var sub_name := str(sub.get("name", subzone_key))
	var target_rid := str(sub.get("region_id", ""))
	var atk_vis := get_clan_visual(attacker_clan_id, GameData.OWNER_PLAYER if attacker_clan_id == "clan_circulo_ceniza" else GameData.OWNER_RIVAL)
	var atk_name := str(atk_vis["name"])

	if not (sub.get("siege_banners", null) is Dictionary):
		sub["siege_banners"] = {}
	var banners: Dictionary = sub["siege_banners"]
	var existing: Dictionary = banners.get(attacker_clan_id, {})
	var prev_progress := clampf(float(existing.get("progress", 0.0)), 0.0, 100.0)
	var new_progress := prev_progress
	var captured_subzone := false
	var unified_macro := false
	var extinguished := false
	var events: Array[Dictionary] = []

	if attacker_victory:
		new_progress = clampf(prev_progress + GameData.SIEGE_BANNER_WIN_GAIN, 0.0, 100.0)
		banners[attacker_clan_id] = {
			"clan_id": attacker_clan_id,
			"progress": new_progress,
			"source_region_id": source_region_id,
			"border_lost": false,
			"idle_cycles": 0,
			"last_attack_cycle": current_cycle,
		}
		sub["siege_banners"] = banners
		if new_progress >= GameData.SIEGE_BANNER_CAPTURE_THRESHOLD:
			captured_subzone = true
			sub["owner"] = attacker_clan_id
			sub["siege_banners"] = {}
			subs[subzone_key] = sub
			mr["subzones"] = subs
			_recompute_macro_region_control(mr)

			if bool(mr.get("full_control", false)) and str(mr.get("dominant_clan_id", "")) == attacker_clan_id:
				unified_macro = true
				for rid_raw in mr.get("region_ids", []):
					var reg := get_region(str(rid_raw))
					if not reg.is_empty():
						var rel := GameData.OWNER_PLAYER if attacker_clan_id == "clan_circulo_ceniza" else str(atk_vis.get("relation", GameData.OWNER_RIVAL))
						reg["owner"] = rel
						reg["clan_id"] = attacker_clan_id
						reg["partner_clan_id"] = attacker_clan_id if rel == GameData.OWNER_ALLY else ""
						reg["contested"] = false
						reg["under_attack"] = false
						reg["siege_banners"] = {}
						reg["truce_cycles"] = GameData.SIEGE_TRUCE_CYCLES
				var bonus_lbl := str((mr.get("full_control_bonus", {}) as Dictionary).get("label", "+3 Maná, +10 Esencia"))
				events.append({
					"kind": "subzone_region_unified",
					"severity": "success" if attacker_clan_id == "clan_circulo_ceniza" else "danger",
					"cycle": current_cycle,
					"macro_region_id": mr_id,
					"region_id": target_rid,
					"region_name": str(mr["name"]),
					"subzone_key": subzone_key,
					"subzone_name": sub_name,
					"clan_id": attacker_clan_id,
					"clan_name": atk_name,
					"summary": "¡CONTROL COMPLETO! %s toma %s y unifica %s · BONO DE REGIÓN desbloqueado (%s)." % [
						atk_name, sub_name, str(mr["name"]), bonus_lbl
					],
				})
			else:
				var ctrl := get_macro_region_control_state(mr_id, attacker_clan_id)
				var bres_es := _format_basic_resource_es(str(sub.get("base_resource", "stone")))
				events.append({
					"kind": "subzone_captured",
					"severity": "success" if attacker_clan_id == "clan_circulo_ceniza" else "warning",
					"cycle": current_cycle,
					"macro_region_id": mr_id,
					"region_id": target_rid,
					"region_name": str(mr["name"]),
					"subzone_key": subzone_key,
					"subzone_name": sub_name,
					"clan_id": attacker_clan_id,
					"clan_name": atk_name,
					"summary": "SUBZONA CAPTURADA (100%%): %s controla %s en %s (%d/%d subzonas · +%d %s; falta unificar para Bono Regional)." % [
						atk_name, sub_name, str(mr["name"]), int(ctrl["owned_count"]), int(ctrl["total_count"]), int(sub.get("amount", 1)), bres_es
					],
				})
		else:
			subs[subzone_key] = sub
			mr["subzones"] = subs
			events.append({
				"kind": "subzone_siege_progress",
				"severity": "success" if attacker_clan_id == "clan_circulo_ceniza" else "warning",
				"cycle": current_cycle,
				"macro_region_id": mr_id,
				"region_id": target_rid,
				"region_name": str(mr["name"]),
				"subzone_key": subzone_key,
				"subzone_name": sub_name,
				"clan_id": attacker_clan_id,
				"clan_name": atk_name,
				"prev_progress": prev_progress,
				"new_progress": new_progress,
				"summary": "ASEDIO DE SUBZONA (+%d%%): %s avanza en %s (%s) (%d%% -> %d%%)." % [
					int(round(new_progress - prev_progress)), atk_name, sub_name, str(mr["name"]), int(round(prev_progress)), int(round(new_progress))
				],
			})
	else:
		if banners.has(attacker_clan_id):
			new_progress = clampf(prev_progress - GameData.SIEGE_BANNER_DEFENSE_LOSS, 0.0, 100.0)
			if new_progress <= 0.0:
				banners.erase(attacker_clan_id)
				extinguished = true
			else:
				var b_e: Dictionary = banners[attacker_clan_id]
				b_e["progress"] = new_progress
				b_e["idle_cycles"] = 0
				b_e["last_attack_cycle"] = current_cycle
				banners[attacker_clan_id] = b_e
			sub["siege_banners"] = banners
			subs[subzone_key] = sub
			mr["subzones"] = subs
		events.append({
			"kind": "subzone_defense_repelled",
			"severity": "danger" if attacker_clan_id == "clan_circulo_ceniza" else "success",
			"cycle": current_cycle,
			"macro_region_id": mr_id,
			"region_id": target_rid,
			"region_name": str(mr["name"]),
			"subzone_key": subzone_key,
			"subzone_name": sub_name,
			"clan_id": attacker_clan_id,
			"clan_name": atk_name,
			"prev_progress": prev_progress,
			"new_progress": new_progress,
			"extinguished": extinguished,
			"summary": "DEFENSA EN SUBZONA (%s): %s repelido (-%d%% · %d%% -> %d%%)." % [
				sub_name, atk_name, int(round(GameData.SIEGE_BANNER_DEFENSE_LOSS)), int(round(prev_progress)), int(round(new_progress))
			],
		})

	_sync_regions_macro_metadata()
	return {
		"ok": true,
		"macro_region_id": mr_id,
		"macro_region_name": str(mr["name"]),
		"region_id": target_rid,
		"subzone_key": subzone_key,
		"subzone_name": sub_name,
		"victory": attacker_victory,
		"captured_subzone": captured_subzone,
		"unified_macro_region": unified_macro,
		"full_control": bool(mr.get("full_control", false)),
		"prev_progress": prev_progress,
		"new_progress": new_progress,
		"delta": new_progress - prev_progress,
		"extinguished": extinguished,
		"events": events,
	}


func _tick_subzone_banners_cycle(current_cycle: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for mr in macro_regions:
		var subs: Dictionary = mr.get("subzones", {})
		var mr_dirty := false
		for sk in subs.keys():
			var sub: Dictionary = subs[sk]
			if not (sub.get("siege_banners", null) is Dictionary):
				continue
			var banners: Dictionary = sub["siege_banners"]
			if banners.is_empty():
				continue
			var keys: Array = banners.keys().duplicate()
			for cid_raw in keys:
				var cid := str(cid_raw)
				var b: Dictionary = banners[cid]
				if int(b.get("last_attack_cycle", -1)) == current_cycle:
					continue
				var prev_p := clampf(float(b.get("progress", 0.0)), 0.0, 100.0)
				var decay := GameData.SIEGE_BANNER_LOST_BORDER_DECAY if bool(b.get("border_lost", false)) else GameData.SIEGE_BANNER_IDLE_DECAY
				var next_p := clampf(prev_p - decay, 0.0, 100.0)
				if next_p <= 0.0:
					banners.erase(cid)
				else:
					b["progress"] = next_p
					b["idle_cycles"] = int(b.get("idle_cycles", 0)) + 1
					banners[cid] = b
				mr_dirty = true
				var c_vis := get_clan_visual(cid)
				events.append({
					"kind": "subzone_banner_decay",
					"severity": "info",
					"cycle": current_cycle,
					"macro_region_id": str(mr["id"]),
					"subzone_key": str(sk),
					"region_name": str(mr["name"]),
					"summary": "DECADENCIA EN SUBZONA (%s): %s pierde -%d%% (%d%% -> %d%%)." % [
						str(sub.get("name", sk)), str(c_vis["name"]), int(round(decay)), int(round(prev_p)), int(round(next_p))
					],
				})
			sub["siege_banners"] = banners
			subs[sk] = sub
		if mr_dirty:
			mr["subzones"] = subs
	if not events.is_empty():
		_sync_regions_macro_metadata()
	return events


func _normalize_macro_region(raw: Dictionary) -> Dictionary:
	var copy := raw.duplicate(true)
	var rids_clean: Array[String] = []
	for x in copy.get("region_ids", []):
		rids_clean.append(str(x))
	copy["region_ids"] = rids_clean
	copy["biome"] = GameData.normalize_biome_id(str(copy.get("biome", "plains")))
	var subs_clean: Dictionary = {}
	var raw_subs: Variant = copy.get("subzones", {})
	if raw_subs is Dictionary:
		for sk_raw in (raw_subs as Dictionary).keys():
			var sk := str(sk_raw)
			var sr: Variant = (raw_subs as Dictionary)[sk_raw]
			if sr is Dictionary:
				var sd: Dictionary = sr
				subs_clean[sk] = {
					"key": sk,
					"name": str(sd.get("name", sk)),
					"region_id": str(sd.get("region_id", rids_clean[0] if not rids_clean.is_empty() else "")),
					"owner": str(sd.get("owner", "neutral")),
					"base_resource": str(sd.get("base_resource", "stone")),
					"amount": maxi(1, int(sd.get("amount", 1))),
					"siege_banners": _normalize_siege_banners(sd.get("siege_banners", {})),
				}
	copy["subzones"] = subs_clean
	if not (copy.get("full_control_bonus", null) is Dictionary):
		copy["full_control_bonus"] = {"mana": 3, "essence": 10, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.25, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +10 Esencia, +25% Def"}
	_recompute_macro_region_control(copy)
	return copy


func _serialize_macro_regions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mr in macro_regions:
		var copy := mr.duplicate(true)
		var subs: Dictionary = copy.get("subzones", {})
		for sk in subs.keys():
			var sub: Dictionary = subs[sk]
			sub["siege_banners"] = _normalize_siege_banners(sub.get("siege_banners", {}))
			subs[sk] = sub
		copy["subzones"] = subs
		out.append(copy)
	return out
