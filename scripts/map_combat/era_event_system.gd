class_name EraEventSystem
extends RefCounted
## Motor de Eventos de Era y presión periódica de temporada.
## Se dispara y resuelve estrictamente durante la fase `cycle_resolution` (nunca en `action_window`),
## exponiendo modificadores claros para economía, comercio marítimo/terrestre, disputas e incursiones.

# Evento activo: vacío si no hay ninguno
# { "id", "name", "severity", "cycles_remaining", "summary", ... }
var active_event: Dictionary = {}
var _rotation_index: int = 0
var triggered_history: Array[Dictionary] = []


func reset_defaults() -> void:
	active_event.clear()
	_rotation_index = 0
	triggered_history.clear()


func has_active_event() -> bool:
	return not active_event.is_empty() and int(active_event.get("cycles_remaining", 0)) > 0


func get_active_id() -> String:
	return str(active_event.get("id", "")) if has_active_event() else ""


func get_active_label() -> String:
	if not has_active_event():
		return ""
	return "%s (%dc)" % [str(active_event["name"]), int(active_event["cycles_remaining"])]


func get_modifiers() -> Dictionary:
	if not has_active_event():
		return {
			"food_yield_mult": 1.0,
			"sea_yield_mult": 1.0,
			"sea_risk_bonus": 0.0,
			"land_risk_delta": 0.0,
			"gold_trade_mult": 1.0,
			"enemy_def_bonus": 0.0,
			"incursion_essence_mult": 1.0,
		}
	var cfg: Dictionary = GameData.ERA_EVENTS.get(str(active_event["id"]), {})
	return {
		"food_yield_mult": float(cfg.get("food_yield_mult", 1.0)),
		"sea_yield_mult": float(cfg.get("sea_yield_mult", 1.0)),
		"sea_risk_bonus": float(cfg.get("sea_risk_bonus", 0.0)),
		"land_risk_delta": float(cfg.get("land_risk_delta", 0.0)),
		"gold_trade_mult": float(cfg.get("gold_trade_mult", 1.0)),
		"enemy_def_bonus": float(cfg.get("enemy_def_bonus", 0.0)),
		"incursion_essence_mult": float(cfg.get("incursion_essence_mult", 1.0)),
	}


func trigger_event(event_id: String, cycle: int, map_system: MapSystem = null) -> Dictionary:
	if not GameData.ERA_EVENTS.has(event_id):
		return {"ok": false, "reason": "Evento de era desconocido."}
	var cfg: Dictionary = GameData.ERA_EVENTS[event_id]
	active_event = {
		"id": event_id,
		"name": str(cfg["name"]),
		"severity": str(cfg["severity"]),
		"cycles_remaining": int(cfg["duration"]),
		"summary": str(cfg["summary"]),
		"started_cycle": cycle,
	}

	var affected_region := ""
	if bool(cfg.get("marks_frontier_dispute", false)) and map_system != null:
		affected_region = map_system.spark_frontier_dispute()

	var hist := {
		"cycle": cycle,
		"id": event_id,
		"name": str(cfg["name"]),
		"severity": str(cfg["severity"]),
		"affected_region": affected_region,
		"summary": "EVENTO DE ERA · %s (%dc): %s%s" % [
			str(cfg["name"]),
			int(cfg["duration"]),
			str(cfg["summary"]),
			(" [%s entra en disputa]" % affected_region) if affected_region != "" else "",
		],
	}
	triggered_history.push_front(hist)
	if triggered_history.size() > 20:
		triggered_history.resize(20)
	return {"ok": true, "event": active_event, "log": hist}


func resolve_cycle(next_cycle: int, map_system: MapSystem = null) -> Dictionary:
	## Avanza duración del evento actual y dispara periódicamente uno nuevo al entrar en ciclos múltiplos del intervalo.
	var expired_name := ""
	if has_active_event():
		active_event["cycles_remaining"] = int(active_event["cycles_remaining"]) - 1
		if int(active_event["cycles_remaining"]) <= 0:
			expired_name = str(active_event["name"])
			active_event.clear()

	var started_log: Dictionary = {}
	if not has_active_event() and next_cycle >= GameData.ERA_EVENT_INTERVAL_CYCLES and next_cycle % GameData.ERA_EVENT_INTERVAL_CYCLES == 0:
		var ev_id := GameData.ERA_EVENT_ORDER[_rotation_index % GameData.ERA_EVENT_ORDER.size()]
		_rotation_index += 1
		var trig := trigger_event(ev_id, next_cycle, map_system)
		if bool(trig.get("ok", false)):
			started_log = trig["log"]

	return {
		"expired": expired_name,
		"started": started_log,
	}


func to_dict() -> Dictionary:
	return {
		"active_event": active_event.duplicate(true),
		"rotation_index": _rotation_index,
		"triggered_history": triggered_history.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset_defaults()
		return
	var raw_act = data.get("active_event", {})
	active_event = (raw_act as Dictionary).duplicate(true) if raw_act is Dictionary else {}
	_rotation_index = int(data.get("rotation_index", 0))
	triggered_history.clear()
	for h in data.get("triggered_history", []):
		if h is Dictionary:
			triggered_history.append((h as Dictionary).duplicate(true))
