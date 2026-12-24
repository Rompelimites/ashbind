class_name RitualSystem
extends RefCounted
## Rituales Globales (Alta Magia): efectos estratégicos temporales sobre defensas,
## guarniciones/asedios y nodos/rutas comerciales, con costes en Esencia + Reserva del Clan y recarga por ciclos.

# ritual_id -> ciclos restantes activo (0 = inactivo)
var active_rituals: Dictionary = {}
# ritual_id -> ciclos de recarga restantes (0 = disponible)
var cooldowns: Dictionary = {}


func reset_defaults() -> void:
	active_rituals.clear()
	cooldowns.clear()


func is_active(ritual_id: String) -> bool:
	return int(active_rituals.get(ritual_id, 0)) > 0


func get_active_remaining(ritual_id: String) -> int:
	return int(active_rituals.get(ritual_id, 0))


func get_cooldown_remaining(ritual_id: String) -> int:
	return int(cooldowns.get(ritual_id, 0))


func get_active_names() -> Array[String]:
	var names: Array[String] = []
	for rid in GameData.RITUAL_ORDER:
		if is_active(rid):
			var cfg: Dictionary = GameData.GLOBAL_RITUALS[rid]
			names.append("%s (%dc)" % [str(cfg["name"]), get_active_remaining(rid)])
	return names


func get_player_defense_bonus() -> float:
	return 0.25 if is_active("manto_basalto") else 0.0


func get_base_siege_reduction() -> float:
	return 0.30 if is_active("manto_basalto") else 0.0


func get_enemy_defense_penalty() -> float:
	return 0.20 if is_active("eclipse_hollin") else 0.0


func is_rival_siege_suppressed() -> bool:
	return is_active("eclipse_hollin")


func get_node_yield_multiplier() -> float:
	return 1.25 if is_active("flujo_cinerum") else 1.0


func get_trade_risk_multiplier() -> float:
	return 0.50 if is_active("flujo_cinerum") else 1.0


func get_effective_essence_cost(ritual_id: String, invocator: InvocatorSystem) -> int:
	var cfg: Dictionary = GameData.GLOBAL_RITUALS.get(ritual_id, {})
	var base_cost := int(cfg.get("essence_cost", 0))
	var prof := invocator.get_profile()
	if str(prof.get("favored_ritual", "")) == ritual_id:
		var disc := float(prof.get("ritual_essence_discount", 0.0))
		return maxi(1, int(round(float(base_cost) * (1.0 - disc))))
	return base_cost


func get_effective_duration(ritual_id: String, invocator: InvocatorSystem) -> int:
	var cfg: Dictionary = GameData.GLOBAL_RITUALS.get(ritual_id, {})
	var dur := int(cfg.get("duration", 2))
	var prof := invocator.get_profile()
	if str(prof.get("favored_ritual", "")) == ritual_id:
		dur += int(prof.get("ritual_extra_cycles", 0))
	return dur


func can_activate(ritual_id: String, invocator: InvocatorSystem, clan: ClanSystem) -> Dictionary:
	if not GameData.GLOBAL_RITUALS.has(ritual_id):
		return {"ok": false, "reason": "Ritual desconocido."}
	if is_active(ritual_id):
		return {"ok": false, "reason": "Ritual ya activo (%d ciclos restantes)." % get_active_remaining(ritual_id)}
	if get_cooldown_remaining(ritual_id) > 0:
		return {"ok": false, "reason": "En recarga (%d ciclos restantes)." % get_cooldown_remaining(ritual_id)}

	var cfg: Dictionary = GameData.GLOBAL_RITUALS[ritual_id]
	var ess_cost := get_effective_essence_cost(ritual_id, invocator)
	var clan_cost: Dictionary = cfg["clan_cost"]

	if invocator.essence < ess_cost:
		return {"ok": false, "reason": "Esencia insuficiente (%d/%d)." % [invocator.essence, ess_cost]}
	if not clan.can_afford(clan_cost):
		return {"ok": false, "reason": "Reserva del clan insuficiente para el ritual."}

	return {"ok": true, "reason": ""}


func activate(ritual_id: String, invocator: InvocatorSystem, clan: ClanSystem) -> Dictionary:
	var check := can_activate(ritual_id, invocator, clan)
	if not bool(check["ok"]):
		return check

	var cfg: Dictionary = GameData.GLOBAL_RITUALS[ritual_id]
	var ess_cost := get_effective_essence_cost(ritual_id, invocator)
	var dur := get_effective_duration(ritual_id, invocator)
	invocator.essence -= ess_cost
	clan.spend(cfg["clan_cost"])

	active_rituals[ritual_id] = dur
	cooldowns[ritual_id] = int(cfg["cooldown"])

	return {
		"ok": true,
		"id": ritual_id,
		"name": str(cfg["name"]),
		"essence_spent": ess_cost,
		"duration": dur,
		"effect_summary": str(cfg["effect_summary"]),
		"reason": "ALTA MAGIA ACTIVADA · %s (%d ciclos): %s" % [str(cfg["name"]), dur, str(cfg["effect_summary"])],
	}


func advance_cycle() -> Dictionary:
	var expired: Array[String] = []
	for rid in GameData.RITUAL_ORDER:
		var rem := int(active_rituals.get(rid, 0))
		if rem > 0:
			rem -= 1
			if rem <= 0:
				active_rituals.erase(rid)
				expired.append(str(GameData.GLOBAL_RITUALS[rid]["name"]))
			else:
				active_rituals[rid] = rem

		var cd := int(cooldowns.get(rid, 0))
		if cd > 0:
			cd -= 1
			if cd <= 0:
				cooldowns.erase(rid)
			else:
				cooldowns[rid] = cd

	return {"expired": expired}


func to_dict() -> Dictionary:
	return {
		"active_rituals": active_rituals.duplicate(true),
		"cooldowns": cooldowns.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	active_rituals.clear()
	cooldowns.clear()
	if data.is_empty():
		return
	var raw_act = data.get("active_rituals", {})
	if raw_act is Dictionary:
		for k in (raw_act as Dictionary).keys():
			var v := int((raw_act as Dictionary)[k])
			if v > 0:
				active_rituals[str(k)] = v
	var raw_cd = data.get("cooldowns", {})
	if raw_cd is Dictionary:
		for k in (raw_cd as Dictionary).keys():
			var v := int((raw_cd as Dictionary)[k])
			if v > 0:
				cooldowns[str(k)] = v
