class_name IncursionSystem
extends RefCounted
## Bucle de incursiones / expediciones de riesgo-recompensa del Invocador.
## Consume Maná/Esencia/ciclos y arriesga desgaste o bajas a cambio de Esencia,
## recursos para la reserva del clan y reliquias temporales de combate.

# Expedición activa: vacío si no hay ninguna en curso
# { "id": String, "name": String, "cycles_remaining": int, "total_cycles": int }
var active_incursion: Dictionary = {}

# Reliquias temporales obtenidas:
# { "id": String, "name": String, "combat_bonus": float, "cycles_remaining": int, "summary": String }
var active_relics: Array[Dictionary] = []
var completed_count: int = 0


func reset_defaults() -> void:
	active_incursion.clear()
	active_relics.clear()
	completed_count = 0


func has_active_incursion() -> bool:
	return not active_incursion.is_empty()


func get_total_relic_combat_bonus() -> float:
	var bonus := 0.0
	for rel in active_relics:
		bonus += float(rel.get("combat_bonus", 0.0))
	return minf(bonus, 0.50)


func can_launch(incursion_id: String, invocator: InvocatorSystem) -> Dictionary:
	if has_active_incursion():
		return {
			"ok": false,
			"reason": "Ya hay una incursión en curso (%s · %d ciclos)." % [
				str(active_incursion["name"]), int(active_incursion["cycles_remaining"])
			],
		}
	if not GameData.INCURSIONS.has(incursion_id):
		return {"ok": false, "reason": "Incursión desconocida."}

	var cfg: Dictionary = GameData.INCURSIONS[incursion_id]
	if invocator.summons.is_empty():
		return {"ok": false, "reason": "Necesitas al menos una criatura invocada para expedicionar."}
	if invocator.bond < int(cfg["bond_req"]):
		return {"ok": false, "reason": "Requiere Vínculo %d+ (actual %d)." % [int(cfg["bond_req"]), invocator.bond]}
	if invocator.mana < int(cfg["mana_cost"]):
		return {"ok": false, "reason": "Maná insuficiente (%d/%d)." % [invocator.mana, int(cfg["mana_cost"])]}
	if invocator.essence < int(cfg["essence_cost"]):
		return {"ok": false, "reason": "Esencia insuficiente (%d/%d)." % [invocator.essence, int(cfg["essence_cost"])]}

	return {"ok": true, "reason": ""}


func launch_incursion(incursion_id: String, invocator: InvocatorSystem) -> Dictionary:
	var check := can_launch(incursion_id, invocator)
	if not bool(check["ok"]):
		return check

	var cfg: Dictionary = GameData.INCURSIONS[incursion_id]
	invocator.mana -= int(cfg["mana_cost"])
	invocator.essence -= int(cfg["essence_cost"])

	active_incursion = {
		"id": incursion_id,
		"name": str(cfg["name"]),
		"cycles_remaining": int(cfg["cycles"]),
		"total_cycles": int(cfg["cycles"]),
	}
	return {
		"ok": true,
		"name": str(cfg["name"]),
		"cycles": int(cfg["cycles"]),
		"reason": "Expedición enviada a %s (resuelve en %d ciclo(s))." % [str(cfg["name"]), int(cfg["cycles"])],
	}


func advance_cycle(invocator: InvocatorSystem, clan: ClanSystem, era_essence_mult: float = 1.0) -> Dictionary:
	## Reduce duración de reliquias activas y avanza/resuelve la incursión en curso.
	var expired_relics: Array[String] = []
	var kept_relics: Array[Dictionary] = []
	for rel in active_relics:
		var left := int(rel.get("cycles_remaining", 1)) - 1
		if left <= 0:
			expired_relics.append(str(rel.get("name", "Reliquia")))
		else:
			rel["cycles_remaining"] = left
			kept_relics.append(rel)
	active_relics = kept_relics

	var resolved: Dictionary = {}
	if has_active_incursion():
		active_incursion["cycles_remaining"] = maxi(0, int(active_incursion["cycles_remaining"]) - 1)
		if int(active_incursion["cycles_remaining"]) == 0:
			resolved = _resolve_active_incursion(invocator, clan, era_essence_mult)
			active_incursion.clear()

	return {
		"resolved": resolved,
		"expired_relics": expired_relics,
	}


func _resolve_active_incursion(invocator: InvocatorSystem, clan: ClanSystem, era_essence_mult: float = 1.0) -> Dictionary:
	var inc_id := str(active_incursion["id"])
	var cfg: Dictionary = GameData.INCURSIONS[inc_id]
	var prof := invocator.get_profile()
	var loot_mults: Dictionary = prof.get("incursion_loot_mult", {})
	var rec_power := float(cfg["recommended_power"])
	var my_power := float(invocator.get_total_formation_power(get_total_relic_combat_bonus()))

	var power_ratio := my_power / maxf(1.0, rec_power)
	var success_full := power_ratio >= 0.85
	var attrition := float(cfg["base_attrition"]) * (0.75 if power_ratio >= 1.1 else (1.0 if success_full else 1.38))
	attrition *= float(prof.get("incursion_attrition_mult", 1.0))
	attrition = clampf(attrition, 0.08, 0.68)

	var fallen := invocator.apply_combat_casualties(attrition)
	var reward_scale := 1.0 if success_full else 0.65
	var raw_rew: Dictionary = cfg["rewards"]

	var gained_essence := int(round(float(raw_rew.get("essence", 0)) * reward_scale * float(loot_mults.get("essence", 1.0)) * era_essence_mult))
	var clan_gain := {
		"food": int(round(float(raw_rew.get("food", 0)) * reward_scale * float(loot_mults.get("food", 1.0)))),
		"stone": int(round(float(raw_rew.get("stone", 0)) * reward_scale * float(loot_mults.get("stone", 1.0)))),
		"wood": int(round(float(raw_rew.get("wood", 0)) * reward_scale * float(loot_mults.get("wood", 1.0)))),
		"gold": int(round(float(raw_rew.get("gold", 0)) * reward_scale)),
	}
	invocator.essence += gained_essence
	clan.add_resources(clan_gain)

	var bond_gain := int(raw_rew.get("bond", 0)) if success_full else 0
	if bond_gain > 0:
		invocator.bond = mini(invocator.max_bond, invocator.bond + bond_gain)

	var relic_name := ""
	if success_full and cfg.has("relic"):
		var rel_cfg: Dictionary = cfg["relic"]
		relic_name = str(rel_cfg["name"])
		_add_or_refresh_relic(rel_cfg)

	completed_count += 1
	var summary := (
		"INCURSIÓN COMPLETADA (%s): +%d Esencia, +%d Alim, +%d Piedra, +%d Madera, +%d Oro al clan%s%s." % [
			str(cfg["name"]),
			gained_essence,
			int(clan_gain["food"]),
			int(clan_gain["stone"]),
			int(clan_gain["wood"]),
			int(clan_gain["gold"]),
			(" · Reliquia: %s" % relic_name) if relic_name != "" else "",
			(" · Bajas: %s" % ", ".join(fallen)) if not fallen.is_empty() else " · Sin bajas",
		]
	)
	return {
		"id": inc_id,
		"name": str(cfg["name"]),
		"success_full": success_full,
		"gained_essence": gained_essence,
		"clan_gain": clan_gain,
		"bond_gain": bond_gain,
		"relic_name": relic_name,
		"fallen": fallen,
		"summary": summary,
	}


func _add_or_refresh_relic(rel_cfg: Dictionary) -> void:
	var rid := str(rel_cfg["id"])
	for rel in active_relics:
		if str(rel["id"]) == rid:
			rel["cycles_remaining"] = int(rel_cfg["duration"])
			return
	active_relics.append({
		"id": rid,
		"name": str(rel_cfg["name"]),
		"combat_bonus": float(rel_cfg["combat_bonus"]),
		"cycles_remaining": int(rel_cfg["duration"]),
		"summary": str(rel_cfg["summary"]),
	})


func to_dict() -> Dictionary:
	return {
		"active_incursion": active_incursion.duplicate(true),
		"active_relics": active_relics.duplicate(true),
		"completed_count": completed_count,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset_defaults()
		return
	var raw_inc = data.get("active_incursion", {})
	active_incursion = (raw_inc as Dictionary).duplicate(true) if raw_inc is Dictionary else {}
	active_relics.clear()
	for r in data.get("active_relics", []):
		if r is Dictionary:
			active_relics.append((r as Dictionary).duplicate(true))
	completed_count = int(data.get("completed_count", 0))
