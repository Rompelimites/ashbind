class_name ProductionQueueSystem
extends RefCounted
## Cola compartida de generación/reclutamiento con temporizador real (Base y Relés de Cristal).
## Usa timestamps UNIX persistentes en JSON v4, entrega idempotente (sin duplicar unidades)
## y soporta multiplicador/completado rápido desde el overlay del Host (F9, HOST_ONLY).

const DEFAULT_BASE_DURATION_SEC := 900 # 15 min base por unidad base
const SPECIAL_DURATION_SEC := 1800     # 30 min por Especial
const LEGENDARY_DURATION_SEC := 3600   # 60 min por Legendaria

var queue_jobs: Array[Dictionary] = []
var completed_job_ids: Array[String] = []
var queue_time_scale: float = 1.0
var _next_job_seq: int = 1


func reset() -> void:
	queue_jobs.clear()
	completed_job_ids.clear()
	queue_time_scale = 1.0
	_next_job_seq = 1


static func now_unix() -> int:
	return int(Time.get_unix_time_from_system())


static func compute_unit_duration_sec(unit_id: String, count: int, speed_bonus: float = 0.0, time_scale: float = 1.0) -> int:
	var td := GameData.get_unit_def(unit_id)
	var tier := str(td.get("tier", "base"))
	var per_unit := DEFAULT_BASE_DURATION_SEC
	if tier == "legendary":
		per_unit = LEGENDARY_DURATION_SEC
	elif tier == "special":
		per_unit = SPECIAL_DURATION_SEC
	var raw_sec := float(per_unit * maxi(1, count)) * clampf(1.0 - speed_bonus, 0.40, 1.0)
	return maxi(1, int(round(raw_sec / clampf(time_scale, 0.01, 100000.0))))


func get_active_jobs() -> Array[Dictionary]:
	return queue_jobs


func get_nearest_job(custom_now_unix: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var best_rem := 1 << 60
	for j in queue_jobs:
		if str(j.get("status", "")) != "queued":
			continue
		var rem := get_remaining_seconds(j, custom_now_unix)
		if rem < best_rem:
			best_rem = rem
			best = j
	return best


func get_remaining_seconds(job: Dictionary, custom_now_unix: int = -1) -> int:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	return maxi(0, int(job.get("finish_unix", cur)) - cur)


func enqueue_unit(
	raw_unit_id: String,
	count: int,
	source_id: String,
	region_id: String,
	max_slots: int,
	speed_bonus: float = 0.0,
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	var cnt := maxi(0, count)
	if cnt <= 0:
		return {"ok": false, "reason": "Cantidad inválida para la cola de generación."}
	if queue_jobs.size() >= maxi(1, max_slots):
		return {
			"ok": false,
			"code": "QUEUE_FULL",
			"reason": "Cola compartida llena (%d/%d slots). Construye un Relé de Invocación para añadir otra cola." % [queue_jobs.size(), max_slots],
		}

	var resolved_id := GameData.normalize_unit_id(raw_unit_id)
	var td := GameData.get_unit_def(resolved_id)
	if td.is_empty():
		return {"ok": false, "reason": "Unidad desconocida: %s" % raw_unit_id}

	var start_u := now_unix() if custom_now_unix < 0 else custom_now_unix
	var dur_s := compute_unit_duration_sec(resolved_id, cnt, speed_bonus, queue_time_scale)
	var seq := _next_job_seq
	_next_job_seq += 1
	var seed_val := rng_seed if rng_seed > 0 else int(abs(hash("%s:%s:%d:%d" % [resolved_id, region_id, start_u, seq])) % 999999) + 1

	var job := {
		"id": "prod_%d_%d" % [start_u, seq],
		"job_type": "unit",
		"unit_id": resolved_id,
		"unit_name": str(td.get("name", resolved_id)),
		"role": str(td.get("role", "base")),
		"count": cnt,
		"source_id": source_id, # "base" | "relay:<region_id>"
		"region_id": region_id,
		"started_unix": start_u,
		"finish_unix": start_u + dur_s,
		"duration_sec": dur_s,
		"status": "queued",
		"rng_seed": seed_val,
	}
	queue_jobs.append(job)
	return {"ok": true, "job": job}


func enqueue_landing_ship(
	region_id: String,
	max_slots: int,
	base_duration_sec: int = 1200,
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	if queue_jobs.size() >= maxi(1, max_slots):
		return {
			"ok": false,
			"code": "QUEUE_FULL",
			"reason": "Cola compartida llena (%d/%d slots)." % [queue_jobs.size(), max_slots],
		}
	var start_u := now_unix() if custom_now_unix < 0 else custom_now_unix
	var dur_s := maxi(1, int(round(float(base_duration_sec) / clampf(queue_time_scale, 0.01, 100000.0))))
	var seq := _next_job_seq
	_next_job_seq += 1
	var seed_val := rng_seed if rng_seed > 0 else int(abs(hash("landing_ship:%s:%d:%d" % [region_id, start_u, seq])) % 999999) + 1
	var job := {
		"id": "ship_%d_%d" % [start_u, seq],
		"job_type": "landing_ship",
		"unit_id": "landing_ship",
		"unit_name": "Barco de Desembarco",
		"role": "ship",
		"count": 1,
		"source_id": "sanctuary_dock",
		"region_id": region_id,
		"started_unix": start_u,
		"finish_unix": start_u + dur_s,
		"duration_sec": dur_s,
		"status": "queued",
		"rng_seed": seed_val,
	}
	queue_jobs.append(job)
	return {"ok": true, "job": job}


func collect_due_jobs(custom_now_unix: int = -1) -> Array[Dictionary]:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	var due: Array[Dictionary] = []
	var remaining: Array[Dictionary] = []
	for j in queue_jobs:
		var jid := str(j.get("id", ""))
		if completed_job_ids.has(jid):
			continue
		if str(j.get("status", "queued")) != "queued":
			continue
		if cur >= int(j.get("finish_unix", cur)):
			var done_j := j.duplicate(true)
			done_j["status"] = "completed"
			done_j["completed_unix"] = cur
			completed_job_ids.append(jid)
			due.append(done_j)
		else:
			remaining.append(j)
	queue_jobs = remaining
	while completed_job_ids.size() > 200:
		completed_job_ids.pop_front()
	return due


func set_time_scale(new_scale: float) -> void:
	queue_time_scale = clampf(new_scale, 0.01, 100000.0)


func complete_all_now(custom_now_unix: int = -1) -> int:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	var touched := 0
	for j in queue_jobs:
		if str(j.get("status", "")) != "queued":
			continue
		j["finish_unix"] = cur
		touched += 1
	return touched


func to_dict() -> Dictionary:
	var serialized: Array[Dictionary] = []
	for j in queue_jobs:
		serialized.append(j.duplicate(true))
	return {
		"queue_jobs": serialized,
		"completed_job_ids": completed_job_ids.duplicate(),
		"queue_time_scale": queue_time_scale,
		"next_job_seq": _next_job_seq,
	}


func from_dict(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	queue_time_scale = clampf(float(d.get("queue_time_scale", 1.0)), 0.01, 100000.0)
	_next_job_seq = maxi(1, int(d.get("next_job_seq", 1)))

	var raw_done: Variant = d.get("completed_job_ids", [])
	if raw_done is Array:
		for raw_id in raw_done:
			var sid := str(raw_id)
			if sid != "" and not completed_job_ids.has(sid):
				completed_job_ids.append(sid)

	var raw_jobs: Variant = d.get("queue_jobs", [])
	if raw_jobs is Array:
		for raw_j in raw_jobs:
			if not (raw_j is Dictionary):
				continue
			var j: Dictionary = (raw_j as Dictionary).duplicate(true)
			var jid := str(j.get("id", ""))
			if jid == "" or completed_job_ids.has(jid):
				continue
			j["job_type"] = str(j.get("job_type", "unit"))
			if str(j["job_type"]) == "unit":
				j["unit_id"] = GameData.normalize_unit_id(str(j.get("unit_id", "base")))
			j["count"] = maxi(1, int(j.get("count", 1)))
			j["started_unix"] = int(j.get("started_unix", now_unix()))
			j["finish_unix"] = int(j.get("finish_unix", now_unix()))
			j["duration_sec"] = maxi(1, int(j.get("duration_sec", int(j["finish_unix"]) - int(j["started_unix"]))))
			j["status"] = str(j.get("status", "queued"))
			if str(j["status"]) == "queued":
				queue_jobs.append(j)
