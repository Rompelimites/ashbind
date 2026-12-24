class_name ForumSeasonSystem
extends RefCounted
## Foro táctico del clan y capa de sincronización por temporadas:
## - Distingue hilos en borrador local ("draft_local") frente a hilos sincronizados con el servidor ("synced")
## - Incluye metadatos de autor/rol, fijado y etiquetas de diplomacia/alerta
## - Cola ordenada de pending_actions con world_id, season_id, clan_id, player_id, rev monotónica y lock_key

const THREAD_SYNC_DRAFT := "draft_local"
const THREAD_SYNC_SYNCED := "synced"

var season_id: String = "S1-MUNDUS-CINERUM"
var world_id: String = "mundus_cinerum_01"
var clan_id: String = "clan_circulo_ceniza"
var player_id: String = "inv_kaelen"
var revision: int = 1
var last_synced_revision: int = 1
var last_sync_cycle: int = 1
var sync_status: String = SeasonSyncAdapter.STATUS_SYNCED
var turn_phase: String = "action_window" # "action_window" | "cycle_resolution"

# Bloqueos de concurrencia en el ciclo actual (evitan doble asalto o doble refundación simultánea)
var active_cycle_locks: Dictionary = {}

# Hilos/notas tácticas del foro del clan
var threads: Array[Dictionary] = []
var _next_thread_num: int = 1

# Cola ordenada de acciones locales pendientes de confirmación autoritativa
var pending_actions: Array[Dictionary] = []
var reconciled_conflicts_count: int = 0


func reset_defaults(season_num: int = 1) -> void:
	season_id = "S%d-MUNDUS-CINERUM" % season_num
	world_id = "mundus_cinerum_01"
	clan_id = "clan_circulo_ceniza"
	player_id = "inv_kaelen"
	revision = 1
	last_synced_revision = 1
	last_sync_cycle = 1
	sync_status = SeasonSyncAdapter.STATUS_SYNCED
	turn_phase = "action_window"
	active_cycle_locks.clear()
	threads.clear()
	pending_actions.clear()
	reconciled_conflicts_count = 0
	_next_thread_num = 1

	create_thread(
		"objective",
		"Objetivo de Temporada: Asegurar Puente de Caravana",
		"Despejar Puente de Caravana elimina el riesgo sobre nuestras rutas largas de Piedra (Minas de Ocre) y Madera (Puerto Salobre).",
		"Consejo del Clan",
		1,
		true,
		false,
		"leader",
		["Temporada", "Prioridad"],
		THREAD_SYNC_SYNCED
	)
	create_thread(
		"diplomacy",
		"Pacto espejo con Liga de Bruma y Pacto del Trigo",
		"Recordatorio: si un socio pierde su región productora, el recurso espejo se corta. Avisad aquí antes de atacar fronteras aliadas.",
		"Cancillería de Ceniza",
		1,
		false,
		false,
		"officer",
		["Diplomacia", "Pacto Espejo"],
		THREAD_SYNC_SYNCED
	)


func is_lock_held(lock_key: String, cycle: int) -> bool:
	if lock_key == "" or not active_cycle_locks.has(lock_key):
		return false
	var info: Dictionary = active_cycle_locks[lock_key]
	return int(info.get("cycle", -1)) == cycle


func acquire_lock(lock_key: String, cycle: int, action_type: String) -> Dictionary:
	if is_lock_held(lock_key, cycle):
		return {
			"ok": false,
			"reason": "Operación bloqueada por concurrencia en este ciclo (%s ya está en curso)." % lock_key,
		}
	active_cycle_locks[lock_key] = {
		"player_id": player_id,
		"cycle": cycle,
		"action_type": action_type,
	}
	return {"ok": true}


func clear_cycle_locks() -> void:
	active_cycle_locks.clear()


func record_action(action_type: String, payload: Dictionary, cycle: int, lock_key: String = "") -> Dictionary:
	revision += 1
	var entry := {
		"action_id": "%s_r%d" % [player_id, revision],
		"rev": revision,
		"base_revision": last_synced_revision,
		"season_id": season_id,
		"world_id": world_id,
		"clan_id": clan_id,
		"player_id": player_id,
		"cycle": cycle,
		"phase": turn_phase,
		"type": action_type,
		"lock_key": lock_key,
		"optimistic": true,
		"payload": payload.duplicate(true),
	}
	pending_actions.append(entry)
	if pending_actions.size() > 60:
		pending_actions.remove_at(0)
	if sync_status != SeasonSyncAdapter.STATUS_OFFLINE:
		sync_status = SeasonSyncAdapter.STATUS_PENDING
	return entry


func mark_actions_confirmed(server_revision: int, cycle: int) -> void:
	pending_actions.clear()
	revision = maxi(revision, server_revision)
	last_synced_revision = server_revision
	last_sync_cycle = cycle
	sync_status = SeasonSyncAdapter.STATUS_SYNCED
	# Promover todos los borradores locales de foro a hilos confirmados en servidor/temporada
	for t in threads:
		t["sync_state"] = THREAD_SYNC_SYNCED


func create_thread(
	category: String,
	title: String,
	body: String,
	author_name: String,
	cycle: int,
	pinned: bool = false,
	log_sync: bool = true,
	author_role: String = "member",
	tags: Array = [],
	initial_sync_state: String = THREAD_SYNC_DRAFT
) -> Dictionary:
	var clean_title := title.strip_edges()
	var clean_body := body.strip_edges()
	if clean_title == "" or clean_body == "":
		return {"ok": false, "reason": "Escribe un título y un mensaje para publicar en el foro."}
	var cat := category if GameData.FORUM_CATEGORIES.has(category) else "objective"

	var clean_tags: Array[String] = []
	for tg in tags:
		var s := str(tg).strip_edges()
		if s != "" and not clean_tags.has(s):
			clean_tags.append(s)
	if clean_tags.is_empty():
		match cat:
			"diplomacy": clean_tags.append("Diplomacia")
			"combat": clean_tags.append("Alerta")
			"trade": clean_tags.append("Comercio")
			_: clean_tags.append("Temporada")

	var tid := "thr_%d" % _next_thread_num
	_next_thread_num += 1
	var thread := {
		"id": tid,
		"season_id": season_id,
		"clan_id": clan_id,
		"author_id": player_id,
		"author_name": author_name,
		"author_role": author_role,
		"category": cat,
		"tags": clean_tags,
		"sync_state": initial_sync_state if log_sync else THREAD_SYNC_SYNCED,
		"title": clean_title,
		"body": clean_body,
		"cycle": cycle,
		"pinned": pinned,
		"replies": [],
	}
	threads.push_front(thread)
	if threads.size() > 40:
		threads.resize(40)
	_sort_threads()

	if log_sync:
		record_action("forum_post", {
			"thread_id": tid,
			"category": cat,
			"title": clean_title,
			"body": clean_body,
			"author_role": author_role,
			"tags": clean_tags,
		}, cycle)
	return {"ok": true, "thread": thread}


func add_reply(thread_id: String, body: String, author_name: String, cycle: int, author_role: String = "member") -> Dictionary:
	var clean_body := body.strip_edges()
	if clean_body == "":
		return {"ok": false, "reason": "La respuesta no puede estar vacía."}
	for t in threads:
		if str(t["id"]) == thread_id:
			var replies: Array = t.get("replies", [])
			replies.append({
				"author_id": player_id,
				"author_name": author_name,
				"author_role": author_role,
				"body": clean_body,
				"cycle": cycle,
			})
			t["replies"] = replies
			record_action("forum_reply", {"thread_id": thread_id, "body": clean_body, "author_role": author_role}, cycle)
			return {"ok": true, "thread": t}
	return {"ok": false, "reason": "Hilo no encontrado."}


func toggle_pin(thread_id: String, cycle: int) -> Dictionary:
	for t in threads:
		if str(t["id"]) == thread_id:
			t["pinned"] = not bool(t.get("pinned", false))
			_sort_threads()
			record_action("forum_pin", {"thread_id": thread_id, "pinned": bool(t["pinned"])}, cycle)
			return {"ok": true, "pinned": bool(t["pinned"])}
	return {"ok": false, "reason": "Hilo no encontrado."}


func get_filtered_threads(category_filter: String = "all") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in threads:
		if category_filter == "all" or str(t.get("category", "")) == category_filter:
			out.append(t)
	return out


func get_draft_thread_count() -> int:
	var n := 0
	for t in threads:
		if str(t.get("sync_state", THREAD_SYNC_SYNCED)) == THREAD_SYNC_DRAFT:
			n += 1
	return n


func _sort_threads() -> void:
	threads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := bool(a.get("pinned", false))
		var pb := bool(b.get("pinned", false))
		if pa != pb:
			return pa
		return int(a.get("cycle", 0)) > int(b.get("cycle", 0))
	)


func get_sync_meta(season_num: int, cycle_num: int) -> Dictionary:
	return {
		"season_id": "S%d-MUNDUS-CINERUM" % season_num,
		"world_id": world_id,
		"clan_id": clan_id,
		"player_id": player_id,
		"revision": revision,
		"last_synced_revision": last_synced_revision,
		"cycle": cycle_num,
		"last_sync_cycle": last_sync_cycle,
		"turn_phase": turn_phase,
		"sync_status": sync_status,
		"pending_actions_count": pending_actions.size(),
		"draft_threads_count": get_draft_thread_count(),
		"reconciled_conflicts_count": reconciled_conflicts_count,
	}


func to_dict() -> Dictionary:
	return {
		"season_id": season_id,
		"world_id": world_id,
		"clan_id": clan_id,
		"player_id": player_id,
		"revision": revision,
		"last_synced_revision": last_synced_revision,
		"last_sync_cycle": last_sync_cycle,
		"sync_status": sync_status,
		"turn_phase": turn_phase,
		"active_cycle_locks": active_cycle_locks.duplicate(true),
		"reconciled_conflicts_count": reconciled_conflicts_count,
		"next_thread_num": _next_thread_num,
		"threads": threads.duplicate(true),
		"pending_actions": pending_actions.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset_defaults(1)
		return
	season_id = str(data.get("season_id", "S1-MUNDUS-CINERUM"))
	world_id = str(data.get("world_id", "mundus_cinerum_01"))
	clan_id = str(data.get("clan_id", "clan_circulo_ceniza"))
	player_id = str(data.get("player_id", "inv_kaelen"))
	revision = int(data.get("revision", 1))
	last_synced_revision = int(data.get("last_synced_revision", revision))
	last_sync_cycle = int(data.get("last_sync_cycle", 1))
	sync_status = str(data.get("sync_status", SeasonSyncAdapter.STATUS_SYNCED))
	turn_phase = str(data.get("turn_phase", "action_window"))
	reconciled_conflicts_count = int(data.get("reconciled_conflicts_count", 0))
	_next_thread_num = int(data.get("next_thread_num", 1))

	active_cycle_locks.clear()
	var raw_locks = data.get("active_cycle_locks", {})
	if raw_locks is Dictionary:
		for lk in (raw_locks as Dictionary).keys():
			if (raw_locks as Dictionary)[lk] is Dictionary:
				active_cycle_locks[str(lk)] = ((raw_locks as Dictionary)[lk] as Dictionary).duplicate(true)

	threads.clear()
	for t in data.get("threads", []):
		if t is Dictionary:
			var td := (t as Dictionary).duplicate(true)
			if not td.has("author_role"):
				td["author_role"] = "member"
			if not td.has("sync_state"):
				td["sync_state"] = THREAD_SYNC_SYNCED
			if not td.has("tags"):
				td["tags"] = []
			threads.append(td)
	if threads.is_empty():
		reset_defaults(1)
		return

	pending_actions.clear()
	for act in data.get("pending_actions", []):
		if act is Dictionary:
			pending_actions.append((act as Dictionary).duplicate(true))
