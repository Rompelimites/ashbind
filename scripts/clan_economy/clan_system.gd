class_name ClanSystem
extends RefCounted
## Economía del Clan como sociedad (Reserva Común) y ciclo de vida de la Base del Clan:
## - Base del Clan conquistable/destruible por asedio en etapas -> Exilio/Reagrupación -> Refundación
## - Alimento -> define el límite de invocaciones sostenidas (con desgaste gradual si hay déficit)
## - Piedra   -> defensas de regiones, Bastión de Basalto y resistencia/reparación de la Base del Clan
## - Madera   -> construcción, mantenimiento y reposición de Muelles, Barcos y Carretas
## - Oro      -> moneda común obtenida del comercio a nivel de clan

const BASE_ACTIVE := "active"
const BASE_EXILED := "exiled"
const BASE_SETTLING := "settling"

var clan_name: String = "Círculo de Ceniza"
var clan_tag: String = "CC"
var clan_banner_id: String = "banner_nexus"
var banner_config: Dictionary = GameData.normalize_banner_config({})
var clan_founded: bool = false
var food: int = 42
var stone: int = 34
var wood: int = 38
var gold: int = 25
var crystal: int = 18
var landing_ships: int = 0

# Estado de la Base del Clan en el mapa
var base_region_id: String = GameData.INITIAL_CLAN_BASE_REGION_ID
var base_level: int = 1 # Nv.1..4: expande el radio de construcción (saltos desde Base)
var base_status: String = BASE_ACTIVE # "active" | "exiled" | "settling"
var base_integrity: int = GameData.BASE_MAX_INTEGRITY
var base_max_integrity: int = GameData.BASE_MAX_INTEGRITY
var base_siege_stage: int = 0 # 0=segura, 1=asedio exterior, 2=brecha abierta
var settlement_cycles_remaining: int = 0
var times_refounded: int = 0
var summon_relays: Dictionary = {} # region_id -> { "level": int, "crystal_slot_penalty": int }

var buildings: Dictionary = {
	"granary": 1,
	"bastion": 1,
	"caravan": 1,
	"dock": 1,
}


func reset_defaults() -> void:
	clan_name = "Círculo de Ceniza"
	clan_tag = "CC"
	clan_banner_id = "banner_nexus"
	banner_config = GameData.normalize_banner_config({})
	clan_founded = false
	food = 42
	stone = 34
	wood = 38
	gold = 25
	crystal = 18
	landing_ships = 0
	base_region_id = GameData.INITIAL_CLAN_BASE_REGION_ID
	base_level = 1
	base_status = BASE_ACTIVE
	base_integrity = GameData.BASE_MAX_INTEGRITY
	base_max_integrity = GameData.BASE_MAX_INTEGRITY
	base_siege_stage = 0
	settlement_cycles_remaining = 0
	times_refounded = 0
	summon_relays.clear()
	buildings = {
		"granary": 1,
		"bastion": 1,
		"caravan": 1,
		"dock": 1,
	}


func set_clan_identity(new_name: String, new_tag: String, banner_input: Variant = {}) -> Dictionary:
	var n_chk := GameData.validate_clan_name(new_name)
	if not bool(n_chk["ok"]):
		return n_chk
	var t_chk := GameData.validate_clan_tag(new_tag)
	if not bool(t_chk["ok"]):
		return t_chk
	var cfg: Dictionary
	if banner_input is Dictionary:
		cfg = GameData.normalize_banner_config(banner_input as Dictionary)
	else:
		var bid := str(banner_input)
		cfg = GameData.normalize_banner_config({"banner_symbol": bid})
	clan_name = str(n_chk["value"])
	clan_tag = str(t_chk["value"])
	banner_config = cfg
	clan_banner_id = str(cfg["banner_symbol"])
	clan_founded = true
	return {
		"ok": true,
		"clan_name": clan_name,
		"clan_tag": clan_tag,
		"clan_banner_id": clan_banner_id,
		"banner_config": banner_config.duplicate(),
		"display": get_clan_display_label(),
	}


func get_clan_display_label() -> String:
	return "[%s] %s" % [clan_tag, clan_name]


func is_exiled() -> bool:
	return base_status == BASE_EXILED or base_region_id == ""


func is_settling() -> bool:
	return base_status == BASE_SETTLING and settlement_cycles_remaining > 0


func get_base_status_label() -> String:
	if is_exiled():
		return "EXILIO / REAGRUPACIÓN (sin base)"
	if is_settling():
		return "ASENTANDO BASE (%d ciclos restantes)" % settlement_cycles_remaining
	if base_siege_stage >= 2 or base_integrity < 50:
		return "BASE EN BRECHA (%d/%d)" % [base_integrity, base_max_integrity]
	if base_siege_stage == 1 or base_integrity < base_max_integrity:
		return "BASE ASEDIADA / DEBILITADA (%d/%d)" % [base_integrity, base_max_integrity]
	return "BASE ACTIVA (%d/%d)" % [base_integrity, base_max_integrity]


func get_summon_limit_breakdown(map_system: MapSystem = null, extra_food_slots: int = 0) -> Dictionary:
	## El límite máximo de invocaciones sostenidas depende del Granero, las regiones de Alimento, la reserva y arquetipo.
	var granary_lv := int(buildings.get("granary", 1))
	var base_slots := 2 if is_exiled() else (2 + granary_lv * 2)
	var food_yield_total := 0
	if map_system != null:
		for r in map_system.get_player_regions():
			var y: Dictionary = r.get("yields", {})
			food_yield_total += int(y.get("food", 0))
	var region_slots := int(floor(float(food_yield_total) / 8.0))
	var reserve_slots := int(floor(float(maxi(0, food)) / 25.0))
	var total := maxi(2, base_slots + region_slots + reserve_slots + extra_food_slots)
	return {
		"total": total,
		"base_slots": base_slots + extra_food_slots,
		"region_slots": region_slots,
		"reserve_slots": reserve_slots,
		"food_yield_total": food_yield_total,
	}


func get_summon_limit(map_system: MapSystem = null, extra_food_slots: int = 0) -> int:
	return int(get_summon_limit_breakdown(map_system, extra_food_slots)["total"])


func get_fortify_stone_cost(current_fort_level: int) -> int:
	return 14 + current_fort_level * 10


func get_base_siege_mitigation(base_region: Dictionary, ritual_siege_reduction: float = 0.0) -> float:
	## La Piedra invertida en Bastión de Basalto y fortificaciones regionales (+ rituales defensivos) mitiga el daño de asedio.
	var bastion_lv := int(buildings.get("bastion", 1))
	var fort_lv := int(base_region.get("fortification", 0))
	return clampf(float(bastion_lv) * 0.08 + float(fort_lv) * 0.10 + ritual_siege_reduction, 0.0, 0.72)


func reinforce_base() -> Dictionary:
	if is_exiled():
		return {"ok": false, "reason": "No tienes base activa. Refunda la Base del Clan primero."}
	if base_integrity >= base_max_integrity and base_siege_stage == 0:
		return {"ok": false, "reason": "La Base del Clan ya está al 100% de integridad."}
	var cost := GameData.BASE_REINFORCE_STONE_COST
	if stone < cost:
		return {"ok": false, "reason": "Piedra insuficiente para reforzar la base (%d/%d)." % [stone, cost]}
	stone -= cost
	var prev := base_integrity
	base_integrity = mini(base_max_integrity, base_integrity + GameData.BASE_REINFORCE_INTEGRITY_GAIN)
	if base_integrity >= 75:
		base_siege_stage = 0
	elif base_integrity >= 45:
		base_siege_stage = mini(base_siege_stage, 1)
	return {
		"ok": true,
		"stone_spent": cost,
		"gained": base_integrity - prev,
		"integrity": base_integrity,
	}


func apply_siege_hit_on_base(base_region: Dictionary, raw_siege_power: int = 58, ritual_siege_reduction: float = 0.0) -> Dictionary:
	## Asedio por etapas sobre la Base del Clan: nunca cae de un golpe trivial desde 100%.
	## Primero castiga fortificaciones e integridad (mitigado por Piedra y Alta Magia) y solo conquista/destruye
	## cuando la integridad llega a 0 tras debilitar la defensa.
	if is_exiled() or base_region.is_empty():
		return {"ok": false, "reason": "Sin base activa que asediar."}

	var fort_lv := int(base_region.get("fortification", 0))
	var mitigation := get_base_siege_mitigation(base_region, ritual_siege_reduction)
	# Tope por golpe: como máximo 48 de daño por asalto (45 si la base está fortificada), impidiendo caídas de 1 golpe
	var max_single_hit := 45 if (fort_lv > 0 or base_integrity >= 90) else 52
	var dmg := clampi(int(round(float(raw_siege_power) * (1.0 - mitigation))), 18, max_single_hit)

	var fort_broken := false
	if fort_lv > 0 and base_integrity > 45:
		base_region["fortification"] = fort_lv - 1
		fort_broken = true

	base_integrity = maxi(0, base_integrity - dmg)
	base_region["contested"] = true
	base_region["under_attack"] = true

	# Desgaste a la guarnición defensora de la base
	var g: Dictionary = base_region.get("garrison", {})
	for k in ["front", "ranged", "flank"]:
		if int(g.get(k, 0)) > 0:
			g[k] = int(g[k]) - 1
			break

	var fallen := (base_integrity <= 0)
	if fallen:
		# La Base cae: el clan NO queda eliminado, entra en Exilio / Reagrupación
		var lost_name := str(base_region.get("name", base_region_id))
		var lost_id := base_region_id
		base_region["owner"] = GameData.OWNER_RIVAL
		base_region["partner_clan_id"] = ""
		base_region["truce_cycles"] = GameData.SIEGE_TRUCE_CYCLES
		base_region["garrison"] = {"front": 2, "ranged": 1, "flank": 1, "legendary": 0}
		base_status = BASE_EXILED
		base_region_id = ""
		base_siege_stage = 0
		settlement_cycles_remaining = 0
		return {
			"ok": true,
			"fallen": true,
			"damage": dmg,
			"fort_broken": fort_broken,
			"lost_region_id": lost_id,
			"lost_region_name": lost_name,
			"integrity": 0,
			"stage": 3,
		}

	base_siege_stage = 2 if base_integrity < 50 else 1
	return {
		"ok": true,
		"fallen": false,
		"damage": dmg,
		"fort_broken": fort_broken,
		"region_name": str(base_region.get("name", base_region_id)),
		"integrity": base_integrity,
		"stage": base_siege_stage,
	}


func get_refound_cost(map_system: MapSystem) -> Dictionary:
	# Si el clan ha perdido todas sus regiones, el coste de emergencia de reagrupación es reducido para evitar bloqueos
	var emergency := map_system.get_player_regions().is_empty()
	return {
		"stone": 8 if emergency else GameData.BASE_REFOUND_STONE_COST,
		"wood": 8 if emergency else GameData.BASE_REFOUND_WOOD_COST,
		"emergency": emergency,
	}


func can_refound_in_region(region: Dictionary, map_system: MapSystem) -> Dictionary:
	if not is_exiled():
		return {"ok": false, "reason": "Tu clan ya dispone de una base activa o en asentamiento."}
	if region.is_empty():
		return {"ok": false, "reason": "Región no válida."}

	var owner := str(region.get("owner", ""))
	var has_player_regions := not map_system.get_player_regions().is_empty()
	if has_player_regions:
		if owner != GameData.OWNER_PLAYER:
			return {"ok": false, "reason": "Solo puedes refundar la base en una región controlada por tu clan."}
	else:
		# Si perdió todas las regiones, puede asentarse en un refugio neutral (nunca eliminado)
		if owner != GameData.OWNER_NEUTRAL:
			return {"ok": false, "reason": "Sin territorio propio: elige una región neutral como refugio de reagrupación."}

	var cost := get_refound_cost(map_system)
	if stone < int(cost["stone"]) or wood < int(cost["wood"]):
		return {
			"ok": false,
			"reason": "Requiere %d Piedra y %d Madera para refundar la base." % [int(cost["stone"]), int(cost["wood"])],
		}
	return {"ok": true, "cost": cost, "reason": ""}


func refound_base_in_region(region: Dictionary, map_system: MapSystem) -> Dictionary:
	var check := can_refound_in_region(region, map_system)
	if not bool(check["ok"]):
		return check

	var cost: Dictionary = check["cost"]
	stone -= int(cost["stone"])
	wood -= int(cost["wood"])

	if str(region.get("owner", "")) != GameData.OWNER_PLAYER:
		region["owner"] = GameData.OWNER_PLAYER
		region["partner_clan_id"] = ""
		region["garrison"] = {"front": 1, "ranged": 1, "flank": 0, "legendary": 0}
	region["contested"] = false
	region["truce_cycles"] = GameData.SIEGE_TRUCE_CYCLES

	base_region_id = str(region["id"])
	base_status = BASE_SETTLING
	base_integrity = GameData.BASE_SETTLEMENT_START_INTEGRITY
	base_siege_stage = 0
	settlement_cycles_remaining = GameData.BASE_SETTLEMENT_CYCLES
	times_refounded += 1

	return {
		"ok": true,
		"region_id": base_region_id,
		"region_name": str(region["name"]),
		"settlement_cycles": settlement_cycles_remaining,
		"cost": cost,
	}


func tick_base_settlement(map_system: MapSystem) -> Dictionary:
	## Avanza la ventana de asentamiento tras refundar la base y valida consistencia si la región base cambió de dueño.
	var events: Array[String] = []
	if not is_exiled():
		var br := map_system.get_region(base_region_id)
		if br.is_empty() or str(br.get("owner", "")) != GameData.OWNER_PLAYER:
			var old_name := str(br.get("name", base_region_id))
			base_status = BASE_EXILED
			base_region_id = ""
			base_integrity = 0
			base_siege_stage = 0
			settlement_cycles_remaining = 0
			events.append("El clan perdió el control de %s y entra en Exilio / Reagrupación." % old_name)
			return {"events": events, "settled": false}

		if is_settling():
			settlement_cycles_remaining = maxi(0, settlement_cycles_remaining - 1)
			base_integrity = mini(base_max_integrity, base_integrity + 20)
			if settlement_cycles_remaining == 0:
				base_status = BASE_ACTIVE
				base_integrity = base_max_integrity
				events.append("¡BASE REFUNDADA! %s consolida la nueva Base del Clan al 100%% de integridad." % str(br["name"]))
				return {"events": events, "settled": true}
			else:
				events.append("Asentando Base del Clan en %s (%d ciclo restante · Integridad %d/%d)." % [
					str(br["name"]), settlement_cycles_remaining, base_integrity, base_max_integrity
				])
	return {"events": events, "settled": false}


func can_afford(cost: Dictionary) -> bool:
	return (
		food >= int(cost.get("food", 0))
		and stone >= int(cost.get("stone", 0))
		and wood >= int(cost.get("wood", 0))
		and gold >= int(cost.get("gold", 0))
	)


func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	food -= int(cost.get("food", 0))
	stone -= int(cost.get("stone", 0))
	wood -= int(cost.get("wood", 0))
	gold -= int(cost.get("gold", 0))
	return true


func add_resources(gain: Dictionary) -> void:
	food += int(gain.get("food", 0))
	stone += int(gain.get("stone", 0))
	wood += int(gain.get("wood", 0))
	gold += int(gain.get("gold", 0))


func upgrade_building(building_id: String) -> Dictionary:
	if is_exiled():
		return {"ok": false, "reason": "En exilio: refunda primero la Base del Clan para ampliar construcciones."}
	if not GameData.CLAN_BUILDINGS.has(building_id):
		return {"ok": false, "reason": "Construcción desconocida."}

	var cfg: Dictionary = GameData.CLAN_BUILDINGS[building_id]
	var cur_lv := int(buildings.get(building_id, 1))
	var max_lv := int(cfg["max_level"])
	if cur_lv >= max_lv:
		return {"ok": false, "reason": "%s ya alcanzó el nivel máximo (%d)." % [cfg["name"], max_lv]}

	var cost := GameData.get_building_cost(building_id, cur_lv + 1)
	if not spend(cost):
		return {
			"ok": false,
			"reason": "Reserva insuficiente (requiere %d Alim, %d Piedra, %d Madera)." % [
				int(cost["food"]), int(cost["stone"]), int(cost["wood"])
			],
		}

	buildings[building_id] = cur_lv + 1
	return {
		"ok": true,
		"building_name": str(cfg["name"]),
		"new_level": cur_lv + 1,
		"cost": cost,
	}


func calculate_cycle_projection(
	map_system: MapSystem,
	trade_system: TradeSystem,
	active_food_slots: int,
	node_yield_mult: float = 1.0,
	trade_risk_mult: float = 1.0,
	era_mods: Dictionary = {},
	extra_food_slots: int = 0
) -> Dictionary:
	## Calcula ingresos territoriales, rutas comerciales espejo del clan, mantenimiento de flota,
	## límite de Alimento, rituales globales, eventos de era y sobrecarga de invocaciones.
	var base_mult := 0.5 if is_exiled() else 1.0
	var territory_food := int(round(float(int(buildings.get("granary", 1)) * 6) * base_mult))
	var territory_stone := int(round(float(int(buildings.get("bastion", 1)) * 4) * base_mult))
	var territory_wood := int(round(float(int(buildings.get("caravan", 1)) * 4 + int(buildings.get("dock", 1)) * 2) * base_mult))
	var territory_gold := 2 if is_exiled() else 4
	var territory_essence := 2 if is_exiled() else 4

	var era_food_mult := float(era_mods.get("food_yield_mult", 1.0))
	for r in map_system.get_player_regions():
		var y: Dictionary = r.get("yields", {})
		territory_food += int(round(float(int(y.get("food", 0))) * node_yield_mult * era_food_mult))
		territory_stone += int(round(float(int(y.get("stone", 0))) * node_yield_mult))
		territory_wood += int(round(float(int(y.get("wood", 0))) * node_yield_mult))
		territory_essence += int(round(float(int(y.get("essence", 0))) * node_yield_mult))

	var trade_eval := trade_system.evaluate_routes(map_system, self, trade_risk_mult, era_mods)
	var trade_totals: Dictionary = trade_eval["totals"]
	var wood_upkeep := int(trade_eval["wood_upkeep"])
	var food_upkeep := active_food_slots * 2

	var limit_info := get_summon_limit_breakdown(map_system, extra_food_slots)
	var summon_limit := int(limit_info["total"])
	var food_overload := maxi(0, active_food_slots - summon_limit)
	var subzone_prod := map_system.get_subzone_production_totals("clan_circulo_ceniza")

	return {
		"operating_routes": int(trade_eval["operating_routes"]),
		"cut_routes": int(trade_eval["cut_routes"]),
		"routes": trade_eval["routes"],
		"fleet": trade_eval["fleet"],
		"summon_limit": summon_limit,
		"summon_limit_breakdown": limit_info,
		"food_overload": food_overload,
		"subzones": subzone_prod,
		"territory": {
			"food": territory_food,
			"stone": territory_stone,
			"wood": territory_wood,
			"gold": territory_gold,
			"essence": territory_essence,
		},
		"trade": trade_totals,
		"food_upkeep": food_upkeep,
		"wood_upkeep": wood_upkeep,
		"net": {
			"food": territory_food + int(trade_totals["food"]) + int(subzone_prod["food"]) - food_upkeep,
			"stone": territory_stone + int(trade_totals["stone"]) + int(subzone_prod["stone"]),
			"wood": territory_wood + int(trade_totals["wood"]) + int(subzone_prod["wood"]) - wood_upkeep,
			"gold": territory_gold + int(trade_totals["gold"]),
			"essence": territory_essence + int(trade_totals["essence"]) + int(subzone_prod["essence"]),
		},
	}


func apply_territory_cycle(proj: Dictionary) -> void:
	## Aplica producción territorial y sustento de Alimento (el comercio espejo lo liquida TradeSystem).
	var terr: Dictionary = proj["territory"]
	var food_upkeep := int(proj["food_upkeep"])
	food = maxi(0, food + int(terr["food"]) - food_upkeep)
	stone = maxi(0, stone + int(terr["stone"]))
	wood = maxi(0, wood + int(terr["wood"]))
	gold = maxi(0, gold + int(terr["gold"]))


func get_base_build_radius() -> int:
	if base_status != BASE_ACTIVE:
		return 0
	return clampi(base_level, 1, 4)


func get_base_upgrade_cost() -> Dictionary:
	# Nv.1 -> Nv.2 empieza en Piedra + Madera; niveles superiores añaden Cristal
	return {
		"stone": 12 * base_level,
		"wood": 12 * base_level,
		"crystal": 0 if base_level <= 1 else 6 * (base_level - 1),
	}


func upgrade_base_level() -> Dictionary:
	if base_status != BASE_ACTIVE:
		return {"ok": false, "reason": "La Base del Clan debe estar activa para subir de nivel."}
	if base_level >= 4:
		return {"ok": false, "reason": "La Base del Clan ya alcanzó el nivel máximo (Nv.4)."}
	var cost := get_base_upgrade_cost()
	if stone < int(cost["stone"]) or wood < int(cost["wood"]) or crystal < int(cost["crystal"]):
		return {
			"ok": false,
			"reason": "Recursos insuficientes (requiere %d Piedra, %d Madera%s)." % [
				int(cost["stone"]),
				int(cost["wood"]),
				(", %d Cristal" % int(cost["crystal"])) if int(cost["crystal"]) > 0 else "",
			],
		}
	stone -= int(cost["stone"])
	wood -= int(cost["wood"])
	crystal -= int(cost["crystal"])
	base_level += 1
	base_max_integrity += 15
	base_integrity = mini(base_max_integrity, base_integrity + 15)
	return {
		"ok": true,
		"base_level": base_level,
		"radius": get_base_build_radius(),
		"message": "Base del Clan mejorada a Nv.%d (radio de construcción: %d saltos)." % [base_level, get_base_build_radius()],
	}


func get_landing_ship_cost() -> Dictionary:
	return {"wood": 14, "gold": 12}


func get_operational_origin_region_id(map_sys: MapSystem) -> String:
	## Si el clan se queda sin regiones en Zora (o está en exilio), redirige su origen operativo a Isla Santuario.
	if map_sys == null or map_sys.get_player_regions().is_empty() or base_status == BASE_EXILED:
		return GameData.SANCTUARY_REGION_ID
	return base_region_id


func get_summon_relay_cost() -> Dictionary:
	return {"crystal": 10, "stone": 10}


func get_total_production_slots() -> int:
	# 1 cola compartida en Base + 1 cola extra por cada Relé de Invocación activo
	return (1 if base_status == BASE_ACTIVE else 0) + summon_relays.size()


func get_relay_extraction_penalty(region_id: String) -> int:
	if not summon_relays.has(region_id):
		return 0
	return int((summon_relays[region_id] as Dictionary).get("crystal_slot_penalty", 2))


func build_summon_relay(region_id: String) -> Dictionary:
	if summon_relays.has(region_id):
		return {"ok": false, "reason": "Ya existe un Relé de Invocación en esta región."}
	var cost := get_summon_relay_cost()
	if crystal < int(cost["crystal"]) or stone < int(cost["stone"]):
		return {"ok": false, "reason": "Requiere %d Cristal y %d Piedra para construir un Relé de Invocación." % [int(cost["crystal"]), int(cost["stone"])]}
	crystal -= int(cost["crystal"])
	stone -= int(cost["stone"])
	summon_relays[region_id] = {
		"level": 1,
		"crystal_slot_penalty": 2,
		"queue_speed_bonus": 0.15,
	}
	return {
		"ok": true,
		"region_id": region_id,
		"total_slots": get_total_production_slots(),
		"message": "Relé de Invocación construido (-%d Cristal, -%d Piedra; ocupa slot de extracción: -2 Cristal/ciclo, +1 cola compartida)." % [int(cost["crystal"]), int(cost["stone"])],
	}


func to_dict() -> Dictionary:
	return {
		"clan_name": clan_name,
		"clan_tag": clan_tag,
		"clan_banner_id": clan_banner_id,
		"banner_config": banner_config.duplicate(true),
		"clan_founded": clan_founded,
		"food": food,
		"stone": stone,
		"wood": wood,
		"gold": gold,
		"crystal": crystal,
		"landing_ships": landing_ships,
		"base_region_id": base_region_id,
		"base_level": base_level,
		"base_status": base_status,
		"base_integrity": base_integrity,
		"base_max_integrity": base_max_integrity,
		"base_siege_stage": base_siege_stage,
		"settlement_cycles_remaining": settlement_cycles_remaining,
		"times_refounded": times_refounded,
		"summon_relays": summon_relays.duplicate(true),
		"buildings": buildings.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	clan_name = str(data.get("clan_name", "Círculo de Ceniza"))
	var raw_tag := str(data.get("clan_tag", "CC")).strip_edges().to_upper()
	var t_chk := GameData.validate_clan_tag(raw_tag)
	clan_tag = str(t_chk["value"]) if bool(t_chk["ok"]) else "CC"
	var raw_banner := str(data.get("clan_banner_id", "banner_nexus"))
	var raw_cfg: Variant = data.get("banner_config", {})
	if raw_cfg is Dictionary and not (raw_cfg as Dictionary).is_empty():
		banner_config = GameData.normalize_banner_config(raw_cfg as Dictionary)
	else:
		banner_config = GameData.normalize_banner_config({"banner_symbol": raw_banner})
	clan_banner_id = str(banner_config["banner_symbol"])
	clan_founded = bool(data.get("clan_founded", false))
	food = int(data.get("food", 42))
	stone = int(data.get("stone", 34))
	wood = int(data.get("wood", 38))
	gold = int(data.get("gold", 25))
	crystal = int(data.get("crystal", 18))
	landing_ships = maxi(0, int(data.get("landing_ships", 0)))
	base_region_id = str(data.get("base_region_id", GameData.INITIAL_CLAN_BASE_REGION_ID))
	base_level = clampi(int(data.get("base_level", 1)), 1, 4)
	base_status = str(data.get("base_status", BASE_ACTIVE))
	base_integrity = int(data.get("base_integrity", GameData.BASE_MAX_INTEGRITY))
	base_max_integrity = int(data.get("base_max_integrity", GameData.BASE_MAX_INTEGRITY))
	base_siege_stage = int(data.get("base_siege_stage", 0))
	settlement_cycles_remaining = int(data.get("settlement_cycles_remaining", 0))
	times_refounded = int(data.get("times_refounded", 0))
	summon_relays.clear()
	var raw_relays: Variant = data.get("summon_relays", {})
	if raw_relays is Dictionary:
		for rk in (raw_relays as Dictionary).keys():
			var rv: Variant = (raw_relays as Dictionary)[rk]
			if rv is Dictionary:
				summon_relays[str(rk)] = (rv as Dictionary).duplicate(true)
	var b: Dictionary = data.get("buildings", {})
	buildings = {
		"granary": int(b.get("granary", 1)),
		"bastion": int(b.get("bastion", 1)),
		"caravan": int(b.get("caravan", 1)),
		"dock": int(b.get("dock", 1)),
	}
