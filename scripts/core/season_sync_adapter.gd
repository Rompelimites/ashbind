class_name SeasonSyncAdapter
extends RefCounted
## Adaptador/cliente de red desacoplado para sincronización multijugador por temporadas.
## Soporta 3 modos:
## - "local_sim": servidor autoritativo simulado en memoria (pruebas de conflicto/reconciliación sin backend externo)
## - "offline": operación local pura manteniendo pending_actions en cola
## - "remote_http": contrato JSON preparado para conectar a un endpoint HTTP/REST real

const MODE_LOCAL_SIM := "local_sim"
const MODE_OFFLINE := "offline"
const MODE_REMOTE_HTTP := "remote_http"

const STATUS_OFFLINE := "offline"
const STATUS_SYNCED := "synced"
const STATUS_PENDING := "pending"
const STATUS_CONFLICT := "conflict"

var mode: String = MODE_LOCAL_SIM
var endpoint_url: String = ""
var auth_token: String = ""

# Estado autoritativo del servidor simulado (solo usado en MODE_LOCAL_SIM)
var _sim_server_revision: int = 1
var _sim_server_cycle: int = 1
var _sim_server_snapshot: Dictionary = {}
var _sim_server_locks: Dictionary = {} # lock_key -> {"player_id": String, "cycle": int}
var _sim_accepted_action_ids: Dictionary = {}


func reset_sim_server(initial_snapshot: Dictionary) -> void:
	_sim_server_snapshot = initial_snapshot.duplicate(true)
	var meta: Dictionary = _sim_server_snapshot.get("meta", {})
	_sim_server_revision = int(meta.get("revision", 1))
	_sim_server_cycle = int(_sim_server_snapshot.get("cycle", 1))
	_sim_server_locks.clear()
	_sim_accepted_action_ids.clear()


func get_sim_server_revision() -> int:
	return _sim_server_revision


func set_mode(new_mode: String) -> void:
	if new_mode in [MODE_LOCAL_SIM, MODE_OFFLINE, MODE_REMOTE_HTTP]:
		mode = new_mode


func get_mode_label() -> String:
	match mode:
		MODE_OFFLINE:
			return "Offline"
		MODE_REMOTE_HTTP:
			return "Remoto"
		_:
			return "Local Sim"


func build_action_envelope(
	season_id: String,
	world_id: String,
	clan_id: String,
	player_id: String,
	base_revision: int,
	client_revision: int,
	cycle: int,
	actions: Array[Dictionary],
	client_snapshot: Dictionary = {}
) -> Dictionary:
	## Contrato estándar de envío de acciones al backend de temporada.
	return {
		"schema_version": 4,
		"season_id": season_id,
		"world_id": world_id,
		"clan_id": clan_id,
		"player_id": player_id,
		"base_revision": base_revision,
		"client_revision": client_revision,
		"cycle": cycle,
		"actions": actions.duplicate(true),
		"client_snapshot": client_snapshot.duplicate(true),
	}


func push_actions(envelope: Dictionary) -> Dictionary:
	## Envía pending_actions al backend configurado y devuelve confirmación o conflicto autoritativo.
	if mode == MODE_OFFLINE:
		return {
			"ok": false,
			"code": "OFFLINE",
			"status": STATUS_OFFLINE,
			"reason": "Modo offline activo: las acciones permanecen en cola local.",
		}

	if mode == MODE_REMOTE_HTTP:
		if endpoint_url.strip_edges() == "":
			return {
				"ok": false,
				"code": "REMOTE_NOT_CONFIGURED",
				"status": STATUS_OFFLINE,
				"reason": "Endpoint remoto no configurado (usa modo Local Sim u Offline).",
			}
		return {
			"ok": false,
			"code": "REMOTE_TRANSPORT_DEFERRED",
			"status": STATUS_PENDING,
			"reason": "Contrato HTTP listo para %s/seasons/%s/actions." % [endpoint_url, str(envelope.get("season_id", ""))],
		}

	return _sim_handle_push(envelope)


func pull_snapshot(season_id: String, world_id: String) -> Dictionary:
	if mode == MODE_OFFLINE:
		return {"ok": false, "code": "OFFLINE", "reason": "Modo offline: no hay servidor conectado."}
	if mode == MODE_REMOTE_HTTP:
		return {"ok": false, "code": "REMOTE_NOT_CONFIGURED", "reason": "Sin endpoint remoto activo."}
	if _sim_server_snapshot.is_empty():
		return {"ok": false, "code": "NO_SNAPSHOT", "reason": "El servidor simulado aún no tiene snapshot."}

	var meta: Dictionary = _sim_server_snapshot.get("meta", {})
	if str(meta.get("season_id", season_id)) != season_id or str(meta.get("world_id", world_id)) != world_id:
		return {"ok": false, "code": "SEASON_MISMATCH", "reason": "Temporada o mundo no coinciden con el servidor."}

	return {
		"ok": true,
		"code": "OK",
		"server_revision": _sim_server_revision,
		"snapshot": _sim_server_snapshot.duplicate(true),
	}


func simulate_remote_mutation(mutated_snapshot: Dictionary, remote_locks: Dictionary = {}) -> int:
	## Helper determinista para pruebas: simula que otro jugador/ciclo avanzó el estado autoritativo del servidor.
	_sim_server_revision += 1
	var snap := mutated_snapshot.duplicate(true)
	if snap.has("meta") and snap["meta"] is Dictionary:
		snap["meta"]["revision"] = _sim_server_revision
	if snap.has("forum") and snap["forum"] is Dictionary:
		snap["forum"]["revision"] = _sim_server_revision
		snap["forum"]["last_synced_revision"] = _sim_server_revision
		snap["forum"]["pending_actions"] = []
	_sim_server_snapshot = snap
	_sim_server_cycle = int(snap.get("cycle", _sim_server_cycle))
	for lk in remote_locks.keys():
		_sim_server_locks[str(lk)] = (remote_locks[lk] as Dictionary).duplicate(true)
	return _sim_server_revision


func sim_register_remote_lock(lock_key: String, remote_player_id: String, cycle: int) -> void:
	## Simula que otro jugador reservó un bloqueo de concurrencia (ej. asalto o refundación) en el mismo ciclo.
	_sim_server_locks[lock_key] = {
		"player_id": remote_player_id,
		"cycle": cycle,
	}


func sim_onboard_remote_clan(clan_spec: Dictionary) -> Dictionary:
	## Simula la incorporación dinámica de un nuevo clan/invocador directamente en el servidor de temporada,
	## generando su enclave fronterizo, avanzando server_revision y dejando el snapshot listo para descarga.
	if _sim_server_snapshot.is_empty():
		return {"ok": false, "reason": "Servidor simulado sin snapshot inicial."}

	var tmp_map := MapSystem.new()
	tmp_map.from_dict(_sim_server_snapshot.get("map", {}))
	var res := tmp_map.onboard_clan_enclave(clan_spec)
	if not bool(res.get("ok", false)):
		return res

	var mutated := _sim_server_snapshot.duplicate(true)
	mutated["map"] = tmp_map.to_dict()

	# Si el clan incorporado es socio, registrarlo también en el diccionario de socios del snapshot
	var c_entry: Dictionary = res["clan"]
	if str(c_entry.get("relation", "")) == GameData.OWNER_ALLY and mutated.has("trade") and mutated["trade"] is Dictionary:
		var tmp_trade := TradeSystem.new()
		tmp_trade.from_dict(mutated["trade"])
		tmp_trade.register_partner_clan(str(c_entry["id"]), str(c_entry["name"]))
		mutated["trade"] = tmp_trade.to_dict()

	# Publicar aviso sincronizado en el foro del snapshot
	if mutated.has("forum") and mutated["forum"] is Dictionary:
		var threads: Array = mutated["forum"].get("threads", [])
		var reg: Dictionary = res["region"]
		threads.push_front({
			"id": "thr_onboard_%s" % str(c_entry["id"]),
			"season_id": str(mutated["forum"].get("season_id", "S1-MUNDUS-CINERUM")),
			"clan_id": str(mutated["forum"].get("clan_id", "clan_circulo_ceniza")),
			"author_id": "server_herald",
			"author_name": "Heraldo de Temporada",
			"author_role": "leader",
			"category": "diplomacy",
			"tags": ["Diplomacia", "Incorporación"],
			"sync_state": "synced",
			"title": "Nuevo clan en Zora: %s" % str(c_entry["name"]),
			"body": "%s se ha asentado en %s (junto a %s)." % [
				str(c_entry["name"]), str(reg["name"]), str(res["anchor_region_name"])
			],
			"cycle": int(mutated.get("cycle", 1)),
			"pinned": false,
			"replies": [],
		})
		mutated["forum"]["threads"] = threads

	var new_rev := simulate_remote_mutation(mutated)
	res["server_revision"] = new_rev
	return res


func _sim_handle_push(envelope: Dictionary) -> Dictionary:
	var base_rev := int(envelope.get("base_revision", 0))
	var client_rev := int(envelope.get("client_revision", base_rev))
	var cycle := int(envelope.get("cycle", 1))
	var player_id := str(envelope.get("player_id", ""))
	var actions: Array = envelope.get("actions", [])
	var client_snap: Dictionary = envelope.get("client_snapshot", {})

	# Si el servidor simulado no había sido sembrado todavía, inicializar con el estado actual
	if _sim_server_snapshot.is_empty() and not client_snap.is_empty():
		reset_sim_server(client_snap)
		return {
			"ok": true,
			"code": "INITIALIZED",
			"status": STATUS_SYNCED,
			"server_revision": _sim_server_revision,
			"accepted_count": actions.size(),
			"snapshot": _sim_server_snapshot.duplicate(true),
		}

	# 1. Validación estricta de revisión monotónica (detecta cambios remotos no descargados)
	if base_rev != _sim_server_revision:
		return {
			"ok": false,
			"code": "REVISION_CONFLICT",
			"status": STATUS_CONFLICT,
			"server_revision": _sim_server_revision,
			"client_base_revision": base_rev,
			"rejected_actions": actions.duplicate(true),
			"authoritative_snapshot": _sim_server_snapshot.duplicate(true),
			"reason": "Conflicto de revisión (base local %d vs servidor %d). Reconciliación requerida." % [base_rev, _sim_server_revision],
		}

	# 2. Validación de bloqueos de concurrencia (evita dos asaltos o refundaciones simultáneas)
	var rejected: Array[Dictionary] = []
	var newly_acquired_locks: Dictionary = {}
	var has_cycle_advance := false

	for act_raw in actions:
		if not (act_raw is Dictionary):
			continue
		var act: Dictionary = act_raw
		var act_id := str(act.get("action_id", ""))
		if act_id != "" and _sim_accepted_action_ids.has(act_id):
			continue # Idempotencia ante reintentos de red
		var act_type := str(act.get("type", ""))
		if act_type == "advance_cycle":
			has_cycle_advance = true
		var lock_key := str(act.get("lock_key", ""))
		if lock_key != "":
			var act_cycle := int(act.get("cycle", cycle))
			if _sim_server_locks.has(lock_key):
				var existing: Dictionary = _sim_server_locks[lock_key]
				if int(existing.get("cycle", -1)) == act_cycle and str(existing.get("player_id", "")) != player_id:
					rejected.append(act.duplicate(true))
					continue
			newly_acquired_locks[lock_key] = {"player_id": player_id, "cycle": act_cycle}

	if not rejected.is_empty():
		return {
			"ok": false,
			"code": "CONCURRENCY_LOCK",
			"status": STATUS_CONFLICT,
			"server_revision": _sim_server_revision,
			"rejected_actions": rejected,
			"authoritative_snapshot": _sim_server_snapshot.duplicate(true),
			"reason": "Bloqueo de concurrencia: otro jugador ya ejecutó esta operación crítica en el ciclo actual.",
		}

	# 3. Confirmar lote en el servidor simulado y avanzar revisión autoritativa monotónicamente
	var next_rev := maxi(_sim_server_revision + (1 if not actions.is_empty() else 0), client_rev)
	_sim_server_revision = next_rev

	for act_raw in actions:
		if act_raw is Dictionary:
			var aid := str((act_raw as Dictionary).get("action_id", ""))
			if aid != "":
				_sim_accepted_action_ids[aid] = true

	if has_cycle_advance or cycle > _sim_server_cycle:
		_sim_server_locks.clear()
		_sim_server_cycle = cycle
	else:
		for lk in newly_acquired_locks.keys():
			_sim_server_locks[lk] = newly_acquired_locks[lk]

	if not client_snap.is_empty():
		var committed := client_snap.duplicate(true)
		if committed.has("meta") and committed["meta"] is Dictionary:
			committed["meta"]["revision"] = _sim_server_revision
			committed["meta"]["last_synced_revision"] = _sim_server_revision
			committed["meta"]["pending_actions_count"] = 0
		if committed.has("forum") and committed["forum"] is Dictionary:
			committed["forum"]["revision"] = _sim_server_revision
			committed["forum"]["last_synced_revision"] = _sim_server_revision
			committed["forum"]["pending_actions"] = []
			for th in committed["forum"].get("threads", []):
				if th is Dictionary:
					th["sync_state"] = "synced"
		_sim_server_snapshot = committed

	return {
		"ok": true,
		"code": "ACCEPTED",
		"status": STATUS_SYNCED,
		"server_revision": _sim_server_revision,
		"accepted_count": actions.size(),
		"snapshot": _sim_server_snapshot.duplicate(true),
	}
