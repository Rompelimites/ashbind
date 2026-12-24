class_name TradeSystem
extends RefCounted
## Motor de comercio a nivel de clan (Reserva Común):
## - Rutas comerciales con bonificación y prioridad por distancia (largas/no adyacentes > pegadas)
## - Comercio "espejo" vinculado a la región productora del clan socio (NO resta de la reserva del socio)
## - Corte automático si el clan socio pierde el control de la región productora
## - Flota automática, limitada y destruible de Carretas (terrestre) y Barcos (marítima) sostenida con Madera

var partner_clans: Dictionary = {}
var routes: Array[Dictionary] = []
var vehicles: Array[Dictionary] = []
var trade_reports: Array[Dictionary] = []
var _next_vehicle_id: int = 1


func reset_defaults() -> void:
	partner_clans = GameData.create_initial_partner_clans()
	routes = GameData.create_initial_trade_routes()
	vehicles.clear()
	trade_reports.clear()
	_next_vehicle_id = 1

	# Flota inicial del clan (2 Carretas para tierra + 1 Barco para Muelle Nv.1)
	_create_vehicle("cart")
	_create_vehicle("cart")
	_create_vehicle("ship")


func _create_vehicle(v_type: String) -> Dictionary:
	var cfg: Dictionary = GameData.VEHICLE_CONFIGS[v_type]
	var max_hp := int(cfg["max_hp"])
	var v := {
		"id": _next_vehicle_id,
		"type": v_type,
		"name": "%s #%d" % [str(cfg["label"]), _next_vehicle_id],
		"hp": max_hp,
		"max_hp": max_hp,
		"status": "operational", # "operational" | "damaged" | "destroyed"
		"assigned_route_id": "",
	}
	_next_vehicle_id += 1
	vehicles.append(v)
	return v


func get_max_carts(clan_buildings: Dictionary) -> int:
	return 1 + int(clan_buildings.get("caravan", 1))


func get_max_ships(clan_buildings: Dictionary) -> int:
	return int(clan_buildings.get("dock", 1))


func get_vehicles_by_type(v_type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in vehicles:
		if str(v["type"]) == v_type:
			out.append(v)
	return out


func get_active_vehicle_count(v_type: String) -> int:
	var count := 0
	for v in vehicles:
		if str(v["type"]) == v_type and str(v["status"]) != "destroyed":
			count += 1
	return count


func get_fleet_summary(clan_buildings: Dictionary) -> Dictionary:
	var summary := {
		"cart_operational": 0,
		"cart_damaged": 0,
		"cart_destroyed": 0,
		"cart_max": get_max_carts(clan_buildings),
		"ship_operational": 0,
		"ship_damaged": 0,
		"ship_destroyed": 0,
		"ship_max": get_max_ships(clan_buildings),
		"wood_upkeep": 0,
	}
	for v in vehicles:
		var t := str(v["type"])
		var st := str(v["status"])
		summary[t + "_" + st] = int(summary[t + "_" + st]) + 1
		if st != "destroyed":
			var cfg: Dictionary = GameData.VEHICLE_CONFIGS[t]
			summary["wood_upkeep"] = int(summary["wood_upkeep"]) + int(cfg["upkeep_wood"])
	return summary


func can_route_traverse_region(region: Dictionary, map_sys: MapSystem) -> bool:
	## Las rutas comerciales pueden atravesar regiones no descubiertas (niebla) o ancladas sin construcciones.
	if region.is_empty():
		return false
	return true


func resolve_caravan_ambush(
	route_id: String,
	attacker_clan_id: String,
	rng_seed: int,
	map_sys: MapSystem,
	clan_sys: ClanSystem,
	current_cycle: int = 1
) -> Dictionary:
	## Asalto/emboscada rival determinista sobre una caravana en tránsito.
	var target_route: Dictionary = {}
	for r in routes:
		if str(r.get("id", "")) == route_id:
			target_route = r
			break
	if target_route.is_empty():
		return {"ok": false, "reason": "Ruta comercial no encontrada: %s" % route_id}

	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed > 0 else int(abs(hash("%s:%s:%d" % [route_id, attacker_clan_id, current_cycle])) % 999999) + 1
	var roll := rng.randf()
	var transport_type := str(target_route.get("transport_type", "cart"))
	var target_vehicle: Dictionary = {}
	for v in vehicles:
		if str(v.get("type", "")) == transport_type and str(v.get("status", "")) != "destroyed":
			target_vehicle = v
			break

	var ambush_success := roll < 0.65
	var dmg := 0
	var stolen_gold := 0
	var vehicle_status := "none"
	var vehicle_name := "Caravana sin escolta"
	if not target_vehicle.is_empty():
		vehicle_name = str(target_vehicle.get("name", "Transporte"))
		if ambush_success:
			dmg = 1 + (rng.randi() % 2)
			target_vehicle["hp"] = maxi(0, int(target_vehicle.get("hp", 2)) - dmg)
			if int(target_vehicle["hp"]) <= 0:
				target_vehicle["status"] = "destroyed"
			else:
				target_vehicle["status"] = "damaged"
		vehicle_status = str(target_vehicle["status"])

	if ambush_success:
		stolen_gold = mini(clan_sys.gold, 4 + (rng.randi() % 5))
		clan_sys.gold = maxi(0, clan_sys.gold - stolen_gold)

	var atk_vis := map_sys.get_clan_visual(attacker_clan_id, GameData.OWNER_RIVAL)
	var summary := (
		"EMBOSCADA EN RUTA (%s): %s asaltó %s (-%d HP -> %s, -%d Oro)." % [
			str(target_route.get("name", route_id)),
			str(atk_vis["name"]),
			vehicle_name,
			dmg,
			vehicle_status,
			stolen_gold,
		]
		if ambush_success
		else "EMBOSCADA REPELIDA (%s): %s fracasó al interceptar %s." % [
			str(target_route.get("name", route_id)),
			str(atk_vis["name"]),
			vehicle_name,
		]
	)
	var report := {
		"ok": true,
		"kind": "caravan_ambush",
		"severity": "danger" if ambush_success else "info",
		"cycle": current_cycle,
		"route_id": route_id,
		"route_name": str(target_route.get("name", route_id)),
		"attacker_clan_id": attacker_clan_id,
		"attacker_clan_name": str(atk_vis["name"]),
		"ambush_success": ambush_success,
		"damage": dmg,
		"stolen_gold": stolen_gold,
		"vehicle_name": vehicle_name,
		"vehicle_status": vehicle_status,
		"rng_seed": rng.seed,
		"summary": summary,
	}
	trade_reports.push_front(report)
	while trade_reports.size() > 30:
		trade_reports.pop_back()
	return report


func build_vehicle(v_type: String, clan_system: ClanSystem) -> Dictionary:
	if not GameData.VEHICLE_CONFIGS.has(v_type):
		return {"ok": false, "reason": "Tipo de transporte desconocido."}
	var cfg: Dictionary = GameData.VEHICLE_CONFIGS[v_type]
	var max_cap := get_max_carts(clan_system.buildings) if v_type == "cart" else get_max_ships(clan_system.buildings)
	if v_type == "ship" and max_cap <= 0:
		return {"ok": false, "reason": "Construye o mejora el Muelle de Ceniza para operar Barcos."}

	var active_count := get_active_vehicle_count(v_type)
	if active_count >= max_cap:
		var b_name := "Caravana de Brezo" if v_type == "cart" else "Muelle de Ceniza"
		return {"ok": false, "reason": "Límite de %ss alcanzado (%d/%d). Mejora %s." % [str(cfg["label"]), active_count, max_cap, b_name]}

	var wood_cost := int(cfg["build_wood"])
	if clan_system.wood < wood_cost:
		return {"ok": false, "reason": "Madera insuficiente en la reserva del clan (%d/%d)." % [clan_system.wood, wood_cost]}

	# Si existe un resto destruido del mismo tipo, lo reemplazamos limpiamente para no acumular chatarra
	var replaced_name := ""
	for i in range(vehicles.size()):
		if str(vehicles[i]["type"]) == v_type and str(vehicles[i]["status"]) == "destroyed":
			replaced_name = str(vehicles[i]["name"])
			vehicles.remove_at(i)
			break

	clan_system.wood -= wood_cost
	var created := _create_vehicle(v_type)
	var msg := (
		"Repuesto %s -> %s (-%d Madera)." % [replaced_name, str(created["name"]), wood_cost]
		if replaced_name != ""
		else "Construido %s (-%d Madera)." % [str(created["name"]), wood_cost]
	)
	return {"ok": true, "vehicle": created, "wood_spent": wood_cost, "reason": msg}


func repair_vehicle(vehicle_id: int, clan_system: ClanSystem) -> Dictionary:
	for v in vehicles:
		if int(v["id"]) == vehicle_id:
			var cfg: Dictionary = GameData.VEHICLE_CONFIGS[str(v["type"])]
			if str(v["status"]) == "destroyed":
				return build_vehicle(str(v["type"]), clan_system)
			if str(v["status"]) == "operational" and int(v["hp"]) >= int(v["max_hp"]):
				return {"ok": false, "reason": "%s ya está en perfecto estado." % str(v["name"])}
			var wood_cost := int(cfg["repair_wood"])
			if clan_system.wood < wood_cost:
				return {"ok": false, "reason": "Madera insuficiente para reparar (%d/%d)." % [clan_system.wood, wood_cost]}
			clan_system.wood -= wood_cost
			v["hp"] = int(v["max_hp"])
			v["status"] = "operational"
			return {"ok": true, "wood_spent": wood_cost, "reason": "%s reparado al 100%% (-%d Madera)." % [str(v["name"]), wood_cost]}
	return {"ok": false, "reason": "Transporte no encontrado."}


func toggle_route(route_id: String) -> Dictionary:
	for route in routes:
		if str(route["id"]) == route_id:
			route["enabled"] = not bool(route.get("enabled", true))
			return {"ok": true, "enabled": bool(route["enabled"]), "name": str(route["name"])}
	return {"ok": false, "reason": "Ruta no encontrada."}


func register_partner_clan(partner_id: String, partner_name: String) -> void:
	if partner_clans.has(partner_id):
		return
	partner_clans[partner_id] = {
		"id": partner_id,
		"name": partner_name,
		"reserve": {"food": 90, "stone": 90, "wood": 90, "gold": 80},
		"mirrored_sent": {"food": 0, "stone": 0, "wood": 0, "gold": 0},
	}


func open_partner_route(
	partner_id: String,
	partner_name: String,
	producer_region_id: String,
	producer_region_name: String,
	resource_key: String,
	mode: String = "land"
) -> Dictionary:
	## Abre una nueva ruta comercial espejo del clan hacia una región productora de un clan socio.
	register_partner_clan(partner_id, partner_name)
	for existing in routes:
		if str(existing["producer_region_id"]) == producer_region_id and str(existing["partner_clan_id"]) == partner_id:
			existing["enabled"] = true
			return {"ok": false, "reason": "Ya existe una ruta comercial hacia %s." % producer_region_name}

	var route_id := "route_%s_%d" % [producer_region_id, routes.size() + 1]
	var route_mode := "sea" if mode == "sea" else "land"
	var new_route := {
		"id": route_id,
		"name": "Ruta a %s (%s)" % [producer_region_name, "Marítima" if route_mode == "sea" else "Fronteriza"],
		"partner_clan_id": partner_id,
		"producer_region_id": producer_region_id,
		"player_hub_id": GameData.INITIAL_CLAN_BASE_REGION_ID,
		"mode": route_mode,
		"resource": resource_key if GameData.RESOURCE_NAMES.has(resource_key) else "food",
		"base_amount": 9,
		"base_gold": 9,
		"sea_exposure_regions": ["puente_caravana"] if route_mode == "sea" else [],
		"enabled": true,
		"last_producer_active": true,
	}
	routes.append(new_route)
	return {"ok": true, "route": new_route, "reason": "Nueva ruta comercial espejo abierta hacia %s." % producer_region_name}


func get_partner_name(partner_id: String) -> String:
	var p: Dictionary = partner_clans.get(partner_id, {})
	return str(p.get("name", partner_id))


func evaluate_routes(map_system: MapSystem, clan_system: ClanSystem, risk_multiplier: float = 1.0, era_mods: Dictionary = {}) -> Dictionary:
	## Evalúa todas las rutas comerciales del clan:
	## 1) Valida control de región productora por el clan socio (comercio espejo)
	## 2) Calcula tramos, distancia, prioridad (largas > adyacentes) y exposición/riesgo
	## 3) Asigna automáticamente Carretas y Barcos disponibles priorizando rutas más largas
	var evaluated: Array[Dictionary] = []
	var player_ports := map_system.get_player_ports()
	var player_regions := map_system.get_player_regions()
	var caravan_lv := int(clan_system.buildings.get("caravan", 1))
	var dock_lv := int(clan_system.buildings.get("dock", 1))

	# Limpiar asignaciones previas antes de reasignar automáticamente por prioridad
	for v in vehicles:
		v["assigned_route_id"] = ""

	for route in routes:
		var r_id := str(route["id"])
		var mode := str(route["mode"])
		var partner_id := str(route["partner_clan_id"])
		var producer_id := str(route["producer_region_id"])
		var producer := map_system.get_region(producer_id)
		var res_key := str(route["resource"])
		var enabled := bool(route.get("enabled", true))

		var producer_active := (
			not producer.is_empty()
			and str(producer.get("owner", "")) == GameData.OWNER_ALLY
			and str(producer.get("partner_clan_id", "")) == partner_id
		)

		var path_ids: Array[String] = []
		var hops := 0
		var exposed_regions: Array[Dictionary] = []
		var hub_id := ""
		var status := "ready"
		var status_reason := ""
		var risk_chance := 0.0

		if not enabled:
			status = "paused"
			status_reason = "Pausada por el clan."
		elif not producer_active:
			status = "cut_producer_lost"
			status_reason = "CORTADA: %s perdió el control de %s." % [
				get_partner_name(partner_id),
				str(producer.get("name", producer_id)),
			]
		elif mode == "sea":
			if dock_lv <= 0 or player_ports.is_empty():
				status = "no_dock"
				status_reason = "Requiere un Muelle operativo y un puerto controlado."
			else:
				hub_id = str(player_ports[0]["id"])
				path_ids = [hub_id, producer_id]
				hops = 3
				for exp_raw in route.get("sea_exposure_regions", []):
					var exp_r := map_system.get_region(str(exp_raw))
					if not exp_r.is_empty():
						var r_risk := _region_risk(exp_r)
						if r_risk > 0.0:
							exposed_regions.append({
								"id": str(exp_r["id"]),
								"name": str(exp_r["name"]),
								"risk": r_risk,
								"reason": _region_risk_label(exp_r),
							})
							risk_chance = maxf(risk_chance, r_risk)
				# Reducción por nivel de Muelle
				risk_chance = maxf(0.0, risk_chance - float(maxi(0, dock_lv - 1)) * 0.08)
		else:
			if player_regions.is_empty():
				status = "no_path"
				status_reason = "Sin regiones propias conectadas."
			else:
				var path_info := map_system.find_trade_path_to_region(producer_id)
				if not bool(path_info["ok"]):
					status = "no_path"
					status_reason = "Sin camino conectado hasta la región productora."
				else:
					path_ids = path_info["path"]
					hub_id = path_ids[0]
					hops = maxi(1, path_ids.size() - 1)
					# Evaluar exposición en regiones intermedias y en el destino si está atacado
					for i in range(1, path_ids.size()):
						var step_r := map_system.get_region(path_ids[i])
						if step_r.is_empty():
							continue
						# En el nodo productor aliado solo hay riesgo si está en disputa o atacado
						var is_dest := (i == path_ids.size() - 1)
						var r_risk := _region_risk(step_r, is_dest)
						if r_risk > 0.0:
							exposed_regions.append({
								"id": str(step_r["id"]),
								"name": str(step_r["name"]),
								"risk": r_risk,
								"reason": _region_risk_label(step_r),
							})
							risk_chance = minf(0.90, risk_chance + r_risk * 0.75)
					risk_chance = maxf(0.0, risk_chance - float(maxi(0, caravan_lv - 1)) * 0.06)

		var dist_mult := GameData.get_distance_multiplier(hops, mode)
		var b_mult := (1.0 + float(maxi(0, dock_lv - 1)) * 0.12) if mode == "sea" else (1.0 + float(maxi(0, caravan_lv - 1)) * 0.15)
		var sea_y_mult := float(era_mods.get("sea_yield_mult", 1.0)) if mode == "sea" else 1.0
		var gold_e_mult := float(era_mods.get("gold_trade_mult", 1.0))
		var projected_amount := int(round(float(route["base_amount"]) * dist_mult * b_mult * sea_y_mult))
		var projected_gold := int(round(float(route["base_gold"]) * dist_mult * b_mult * sea_y_mult * gold_e_mult))
		var priority := hops * 100 + (50 if mode == "sea" else 0) + projected_amount

		var era_risk_delta := float(era_mods.get("sea_risk_bonus", 0.0)) if mode == "sea" else float(era_mods.get("land_risk_delta", 0.0))
		var final_risk := clampf(risk_chance * risk_multiplier + era_risk_delta, 0.0, 0.90)

		evaluated.append({
			"id": r_id,
			"name": str(route["name"]),
			"partner_clan_id": partner_id,
			"partner_name": get_partner_name(partner_id),
			"producer_region_id": producer_id,
			"producer_name": str(producer.get("name", producer_id)),
			"producer_active": producer_active,
			"hub_id": hub_id,
			"mode": mode,
			"resource": res_key,
			"resource_label": str(GameData.RESOURCE_NAMES.get(res_key, res_key)),
			"path_ids": path_ids,
			"hops": hops,
			"distance_mult": dist_mult,
			"is_long_route": (mode == "sea" or hops >= 2),
			"priority": priority,
			"exposed_regions": exposed_regions,
			"risk_chance": final_risk,
			"status": status,
			"status_reason": status_reason,
			"assigned_vehicle_id": -1,
			"assigned_vehicle_name": "",
			"assigned_vehicle_status": "",
			"assigned_vehicle_hp": 0,
			"projected_amount": projected_amount,
			"projected_gold": projected_gold,
			"enabled": enabled,
		})

	# Ordenar por prioridad descendente: rutas largas / marítimas reciben Carretas y Barcos antes que rutas pegadas
	evaluated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) > int(b["priority"])
	)

	# Asignación automática de Carretas y Barcos (priorizando vehículos en mejor estado)
	var avail_carts: Array[Dictionary] = []
	var avail_ships: Array[Dictionary] = []
	for v in vehicles:
		if str(v["status"]) == "destroyed":
			continue
		if str(v["type"]) == "cart":
			avail_carts.append(v)
		else:
			avail_ships.append(v)
	avail_carts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["hp"]) > int(b["hp"]))
	avail_ships.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["hp"]) > int(b["hp"]))

	var trade_totals := {"food": 0, "stone": 0, "wood": 0, "gold": 0, "essence": 0}
	var operating_count := 0
	var cut_count := 0

	for ev in evaluated:
		if str(ev["status"]) == "cut_producer_lost":
			cut_count += 1
			ev["projected_amount"] = 0
			ev["projected_gold"] = 0
			continue
		if str(ev["status"]) != "ready":
			ev["projected_amount"] = 0
			ev["projected_gold"] = 0
			continue

		var pool := avail_ships if str(ev["mode"]) == "sea" else avail_carts
		if pool.is_empty():
			var need := "Barco" if str(ev["mode"]) == "sea" else "Carreta"
			ev["status"] = "no_vehicle"
			ev["status_reason"] = "Sin %s disponible (construye o repón con Madera)." % need
			ev["projected_amount"] = 0
			ev["projected_gold"] = 0
			continue

		var assigned: Dictionary = pool.pop_front()
		assigned["assigned_route_id"] = str(ev["id"])
		ev["assigned_vehicle_id"] = int(assigned["id"])
		ev["assigned_vehicle_name"] = str(assigned["name"])
		ev["assigned_vehicle_status"] = str(assigned["status"])
		ev["assigned_vehicle_hp"] = int(assigned["hp"])
		ev["status"] = "operating"

		# Un vehículo dañado opera al 65% hasta ser reparado con Madera
		if str(assigned["status"]) == "damaged":
			ev["projected_amount"] = maxi(1, int(round(float(ev["projected_amount"]) * 0.65)))
			ev["projected_gold"] = maxi(1, int(round(float(ev["projected_gold"]) * 0.65)))
			ev["status_reason"] = "Operando con %s dañado (65%% carga)." % str(assigned["name"])
		else:
			ev["status_reason"] = "Operando (%s espejo sin restar al socio)." % str(ev["resource_label"])

		operating_count += 1
		var rk := str(ev["resource"])
		trade_totals[rk] = int(trade_totals.get(rk, 0)) + int(ev["projected_amount"])
		trade_totals["gold"] = int(trade_totals["gold"]) + int(ev["projected_gold"])

	var fleet := get_fleet_summary(clan_system.buildings)
	return {
		"routes": evaluated,
		"operating_routes": operating_count,
		"cut_routes": cut_count,
		"totals": trade_totals,
		"fleet": fleet,
		"wood_upkeep": int(fleet["wood_upkeep"]),
	}


func resolve_cycle(
	cycle: int,
	map_system: MapSystem,
	clan_system: ClanSystem,
	forced_roll: float = -1.0,
	risk_multiplier: float = 1.0,
	era_mods: Dictionary = {}
) -> Dictionary:
	## Liquida el comercio espejo de ciclo, cobra mantenimiento en Madera de barcos/carretas,
	## detecta cortes por pérdida de región productora y resuelve interceptaciones en tramos expuestos.
	var eval_res := evaluate_routes(map_system, clan_system, risk_multiplier, era_mods)
	var evaluated: Array = eval_res["routes"]
	var delivered := {"food": 0, "stone": 0, "wood": 0, "gold": 0, "essence": 0}
	var events: Array[Dictionary] = []

	# 1. Detectar cortes o recuperaciones de región productora
	for ev in evaluated:
		var r_cfg := _get_route_config(str(ev["id"]))
		var was_active := bool(r_cfg.get("last_producer_active", true))
		var is_active := bool(ev["producer_active"])
		r_cfg["last_producer_active"] = is_active

		if not is_active and was_active:
			var cut_ev := {
				"cycle": cycle,
				"severity": "danger",
				"kind": "producer_lost",
				"route_name": str(ev["name"]),
				"region_name": str(ev["producer_name"]),
				"summary": "CORTE DE RUTA: %s perdió %s. Se corta el envío espejo de %s." % [
					str(ev["partner_name"]),
					str(ev["producer_name"]),
					str(ev["resource_label"]),
				],
			}
			events.append(cut_ev)
			_push_trade_report(cut_ev)
		elif is_active and not was_active:
			var res_ev := {
				"cycle": cycle,
				"severity": "success",
				"kind": "producer_restored",
				"route_name": str(ev["name"]),
				"region_name": str(ev["producer_name"]),
				"summary": "RUTA RESTAURADA: %s recuperó %s y reanuda el envío espejo de %s." % [
					str(ev["partner_name"]),
					str(ev["producer_name"]),
					str(ev["resource_label"]),
				],
			}
			events.append(res_ev)
			_push_trade_report(res_ev)

	# 2. Resolver tránsito de cada ruta operativa (comercio espejo + riesgo de interceptación)
	for ev in evaluated:
		if str(ev["status"]) != "operating":
			continue

		var v_id := int(ev["assigned_vehicle_id"])
		var vehicle := _get_vehicle(v_id)
		var amount := int(ev["projected_amount"])
		var gold := int(ev["projected_gold"])
		var risk := float(ev["risk_chance"])
		var exposed: Array = ev["exposed_regions"]

		if risk > 0.0 and not exposed.is_empty() and not vehicle.is_empty():
			var roll := forced_roll if forced_roll >= 0.0 else randf()
			if roll < risk:
				# Elegir el tramo más peligroso de la ruta como lugar de la interceptación
				var worst: Dictionary = exposed[0]
				for exp_item in exposed:
					if float(exp_item["risk"]) > float(worst["risk"]):
						worst = exp_item

				var severity_dmg := 80 if float(worst["risk"]) >= 0.70 else 52
				var incident := apply_vehicle_interception(
					cycle,
					vehicle,
					str(ev["name"]),
					str(worst["name"]),
					str(worst["reason"]),
					severity_dmg
				)
				events.append(incident)
				if str(vehicle["status"]) == "destroyed":
					amount = 0
					gold = 0
				else:
					amount = int(floor(float(amount) * 0.5))
					gold = int(floor(float(gold) * 0.5))

		# Aplicar comercio espejo: SUMA al clan receptor y NO RESTA de la reserva del clan socio
		if amount > 0 or gold > 0:
			var rk := str(ev["resource"])
			delivered[rk] = int(delivered.get(rk, 0)) + amount
			delivered["gold"] = int(delivered["gold"]) + gold

			var partner_id := str(ev["partner_clan_id"])
			if partner_clans.has(partner_id):
				var sent: Dictionary = partner_clans[partner_id]["mirrored_sent"]
				sent[rk] = int(sent.get(rk, 0)) + amount
				sent["gold"] = int(sent.get("gold", 0)) + gold

	# 3. Cobro de mantenimiento de flota en Madera
	var wood_upkeep := int(eval_res["wood_upkeep"])
	if wood_upkeep > 0:
		if clan_system.wood >= wood_upkeep:
			clan_system.wood -= wood_upkeep
		else:
			# Falta Madera para sostener la flota -> desgaste de un transporte activo
			clan_system.wood = 0
			for v in vehicles:
				if str(v["status"]) != "destroyed":
					v["hp"] = maxi(20, int(v["hp"]) - 25)
					v["status"] = "damaged"
					var wear_ev := {
						"cycle": cycle,
						"severity": "warning",
						"kind": "wood_shortage",
						"route_name": "Flota del Clan",
						"region_name": "Base del Clan",
						"summary": "SIN MADERA PARA MANTENIMIENTO: %s sufrió desgaste (%d/%d HP)." % [
							str(v["name"]), int(v["hp"]), int(v["max_hp"])
						],
					}
					events.append(wear_ev)
					_push_trade_report(wear_ev)
					break

	# Sumar las entregas espejo a la reserva común del clan
	clan_system.add_resources(delivered)

	return {
		"delivered": delivered,
		"wood_upkeep": wood_upkeep,
		"operating_routes": int(eval_res["operating_routes"]),
		"cut_routes": int(eval_res["cut_routes"]),
		"events": events,
	}


func on_region_attacked(cycle: int, region_id: String, map_system: MapSystem, clan_system: ClanSystem) -> Array[Dictionary]:
	## Si una región bajo ataque forma parte de una ruta activa, el transporte asignado puede ser interceptado inmediatamente.
	var eval_res := evaluate_routes(map_system, clan_system)
	var incidents: Array[Dictionary] = []
	var region := map_system.get_region(region_id)
	var r_name := str(region.get("name", region_id))

	for ev in eval_res["routes"]:
		if str(ev["status"]) != "operating":
			continue
		var path_ids: Array = ev["path_ids"]
		var sea_exp: Array = _get_route_config(str(ev["id"])).get("sea_exposure_regions", [])
		var affects_route := path_ids.has(region_id) or sea_exp.has(region_id)
		if not affects_route:
			continue

		var vehicle := _get_vehicle(int(ev["assigned_vehicle_id"]))
		if vehicle.is_empty() or str(vehicle["status"]) == "destroyed":
			continue

		var incident := apply_vehicle_interception(
			cycle,
			vehicle,
			str(ev["name"]),
			r_name,
			"Bajo ataque",
			55
		)
		incidents.append(incident)

	return incidents


func apply_vehicle_interception(
	cycle: int,
	vehicle: Dictionary,
	route_name: String,
	region_name: String,
	reason_label: String,
	damage: int
) -> Dictionary:
	var cfg: Dictionary = GameData.VEHICLE_CONFIGS[str(vehicle["type"])]
	vehicle["hp"] = maxi(0, int(vehicle["hp"]) - damage)
	var destroyed := int(vehicle["hp"]) <= 0
	vehicle["status"] = "destroyed" if destroyed else "damaged"
	if destroyed:
		vehicle["assigned_route_id"] = ""

	var summary := ""
	if destroyed:
		summary = "%s DESTRUIDO en %s (%s) cubriendo %s. Requiere %d Madera para reponer." % [
			str(vehicle["name"]).to_upper(),
			region_name,
			reason_label,
			route_name,
			int(cfg["build_wood"]),
		]
	else:
		summary = "%s interceptado y dañado en %s (%s) en %s (%d/%d HP). Reparar cuesta %d Madera." % [
			str(vehicle["name"]),
			region_name,
			reason_label,
			route_name,
			int(vehicle["hp"]),
			int(vehicle["max_hp"]),
			int(cfg["repair_wood"]),
		]

	var incident := {
		"cycle": cycle,
		"severity": "danger" if destroyed else "warning",
		"kind": "vehicle_destroyed" if destroyed else "vehicle_damaged",
		"vehicle_id": int(vehicle["id"]),
		"vehicle_name": str(vehicle["name"]),
		"route_name": route_name,
		"region_name": region_name,
		"summary": summary,
	}
	_push_trade_report(incident)
	return incident


func _region_risk(region: Dictionary, is_ally_dest: bool = false) -> float:
	if bool(region.get("under_attack", false)):
		return 0.80
	var owner := str(region.get("owner", ""))
	if owner == GameData.OWNER_RIVAL:
		return 0.75
	if bool(region.get("contested", false)) or int(region.get("truce_cycles", 0)) > 0:
		return 0.45
	if not is_ally_dest and owner == GameData.OWNER_NEUTRAL:
		return 0.18
	return 0.0


func _region_risk_label(region: Dictionary) -> String:
	if bool(region.get("under_attack", false)):
		return "Bajo ataque"
	var owner := str(region.get("owner", ""))
	if owner == GameData.OWNER_RIVAL:
		return "Territorio rival"
	if bool(region.get("contested", false)):
		return "Tramo en disputa"
	if int(region.get("truce_cycles", 0)) > 0:
		return "Tregua de asedio"
	if owner == GameData.OWNER_NEUTRAL:
		return "Corredor neutral expuesto"
	return "Seguro"


func _get_route_config(route_id: String) -> Dictionary:
	for r in routes:
		if str(r["id"]) == route_id:
			return r
	return {}


func _get_vehicle(vehicle_id: int) -> Dictionary:
	for v in vehicles:
		if int(v["id"]) == vehicle_id:
			return v
	return {}


func _push_trade_report(entry: Dictionary) -> void:
	trade_reports.push_front(entry)
	if trade_reports.size() > 30:
		trade_reports.resize(30)


func to_dict() -> Dictionary:
	return {
		"partner_clans": partner_clans.duplicate(true),
		"routes": routes.duplicate(true),
		"vehicles": vehicles.duplicate(true),
		"trade_reports": trade_reports.duplicate(true),
		"next_vehicle_id": _next_vehicle_id,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset_defaults()
		return
	var raw_partners = data.get("partner_clans", {})
	partner_clans = (raw_partners as Dictionary).duplicate(true) if raw_partners is Dictionary and not (raw_partners as Dictionary).is_empty() else GameData.create_initial_partner_clans()

	routes.clear()
	for r in data.get("routes", []):
		if r is Dictionary:
			routes.append((r as Dictionary).duplicate(true))
	if routes.is_empty():
		routes = GameData.create_initial_trade_routes()

	vehicles.clear()
	for v in data.get("vehicles", []):
		if v is Dictionary:
			vehicles.append((v as Dictionary).duplicate(true))
	_next_vehicle_id = int(data.get("next_vehicle_id", vehicles.size() + 1))
	if vehicles.is_empty():
		_create_vehicle("cart")
		_create_vehicle("cart")
		_create_vehicle("ship")

	trade_reports.clear()
	for tr in data.get("trade_reports", []):
		if tr is Dictionary:
			trade_reports.append((tr as Dictionary).duplicate(true))
