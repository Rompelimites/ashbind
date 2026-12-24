class_name MarchSystem
extends RefCounted
## Gestor de traslados de tropas en tiempo real (Ashbind / Zora).
## Calcula ETA por distancia euclidiana entre regiones, velocidad media del destacamento,
## modificadores de terreno y clima, y multiplicador de prueba del Host.
## Persiste timestamps UNIX en JSON v4 con garantía de idempotencia (sin duplicar tropas).

const MAP_SCALE_KM := 500.0
const MIN_MARCH_DISTANCE_KM := 25.0
const SPEED_TO_KMH := 5.0
const MIN_DURATION_SEC := 60

const TERRAIN_SPEED_MODS := {
	"plains": 1.10,
	"coast": 0.96,
	"forest": 0.90,
	"ash": 0.90,
	"tundra": 0.84,
	"desert": 0.82,
	"mountain": 0.78,
	"volcano": 0.78,
	"marsh": 0.76,
	"snow": 0.70,
	# Alias legacy JSON v4
	"coast_marsh": 0.92,
	"ruins": 0.90,
	"ruins_ash": 0.90,
	"snow_tundra": 0.72,
}

const WEATHER_SPEED_MODS := {
	"sun": 1.05,
	"cloudy": 1.00,
	"rain": 0.88,
	"snow": 0.78,
}

const ROLE_DEFAULT_SPEED := {
	"front": 4.0,
	"ranged": 5.0,
	"flank": 8.0,
	"armored": 2.5,
	"skirmisher": 7.0,
	"artillery": 2.0,
	"special": 5.0,
	"legendary": 4.0,
}

var active_marches: Array[Dictionary] = []
var completed_march_ids: Array[String] = []
var march_time_scale: float = 1.0
var _next_march_seq: int = 1


func reset() -> void:
	active_marches.clear()
	completed_march_ids.clear()
	march_time_scale = 1.0
	_next_march_seq = 1


static func now_unix() -> int:
	return int(Time.get_unix_time_from_system())


static func format_eta_short(seconds: int) -> String:
	var s := maxi(0, seconds)
	var h := int(s / 3600)
	var m := int((s % 3600) / 60)
	var sec := s % 60
	if h > 0:
		return "%dh %02dm" % [h, m]
	if m > 0:
		return "%dm %02ds" % [m, sec]
	return "%ds" % sec


static func format_eta_clock(seconds: int) -> String:
	var s := maxi(0, seconds)
	var h := int(s / 3600)
	var m := int((s % 3600) / 60)
	var sec := s % 60
	return "%02d:%02d:%02d" % [h, m, sec]


static func normalize_units(raw_units: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_k in raw_units.keys():
		var cnt := int(raw_units[raw_k])
		if cnt <= 0:
			continue
		var k := str(raw_k).strip_edges()
		if k == "":
			continue
		if ROLE_DEFAULT_SPEED.has(k):
			out[k] = int(out.get(k, 0)) + cnt
		else:
			var resolved := str(GameData.LEGACY_UNIT_ID_ALIASES.get(k, k))
			out[resolved] = int(out.get(resolved, 0)) + cnt
	return out


static func units_to_garrison_slots(norm_units: Dictionary) -> Dictionary:
	var slots := {"front": 0, "ranged": 0, "flank": 0, "legendary": 0}
	for k in norm_units.keys():
		var cnt := int(norm_units[k])
		if cnt <= 0:
			continue
		if slots.has(k):
			slots[k] = int(slots[k]) + cnt
		else:
			var udef := GameData.get_unit_def(str(k))
			var role := str(udef.get("role", "front"))
			match role:
				"ranged", "artillery":
					slots["ranged"] = int(slots["ranged"]) + cnt
				"flank", "skirmisher":
					slots["flank"] = int(slots["flank"]) + cnt
				"legendary", "special":
					slots["legendary"] = int(slots["legendary"]) + cnt
				_:
					slots["front"] = int(slots["front"]) + cnt
	return slots


static func get_total_units(norm_units: Dictionary) -> int:
	var total := 0
	for k in norm_units.keys():
		total += maxi(0, int(norm_units[k]))
	return total


static func compute_average_speed(norm_units: Dictionary) -> float:
	var weighted_sum := 0.0
	var total := 0
	for k in norm_units.keys():
		var cnt := maxi(0, int(norm_units[k]))
		if cnt <= 0:
			continue
		var spd := 4.0
		if ROLE_DEFAULT_SPEED.has(k):
			spd = float(ROLE_DEFAULT_SPEED[k])
		else:
			var udef := GameData.get_unit_def(str(k))
			spd = float(udef.get("speed", 4.0))
		weighted_sum += spd * float(cnt)
		total += cnt
	if total <= 0:
		return 4.0
	return maxf(1.5, weighted_sum / float(total))


static func _region_pos(region: Dictionary) -> Vector2:
	var p: Variant = region.get("pos", Vector2(0.5, 0.5))
	if p is Vector2:
		return p
	if p is Array and (p as Array).size() >= 2:
		return Vector2(float(p[0]), float(p[1]))
	if p is Dictionary:
		return Vector2(float(p.get("x", 0.5)), float(p.get("y", 0.5)))
	return Vector2(0.5, 0.5)


func calculate_march_eta(
	origin_region: Dictionary,
	target_region: Dictionary,
	raw_units: Dictionary,
	weather_id: String = "cloudy",
	scale_override: float = -1.0
) -> Dictionary:
	var norm_units := normalize_units(raw_units)
	var p_a := _region_pos(origin_region)
	var p_b := _region_pos(target_region)
	var dist_norm := p_a.distance_to(p_b)
	var dist_km := maxf(MIN_MARCH_DISTANCE_KM, dist_norm * MAP_SCALE_KM)
	if str(origin_region.get("id", "")) == str(target_region.get("id", "")):
		dist_km = 0.0

	var avg_speed := compute_average_speed(norm_units)
	var b_orig := str(origin_region.get("biome", "plains"))
	var b_targ := str(target_region.get("biome", "plains"))
	var t_mod_a := float(TERRAIN_SPEED_MODS.get(b_orig, 1.0))
	var t_mod_b := float(TERRAIN_SPEED_MODS.get(b_targ, 1.0))
	var terrain_mult := (t_mod_a + t_mod_b) * 0.5
	var weather_mult := float(WEATHER_SPEED_MODS.get(weather_id, 1.0))

	var eff_kmh := maxf(4.0, avg_speed * SPEED_TO_KMH * terrain_mult * weather_mult)
	var base_sec := 0
	if dist_km > 0.0:
		base_sec = maxi(MIN_DURATION_SEC, int(round((dist_km / eff_kmh) * 3600.0)))

	var active_scale := march_time_scale if scale_override <= 0.0 else scale_override
	active_scale = clampf(active_scale, 0.01, 100000.0)
	var final_sec := 0 if base_sec == 0 else maxi(1, int(round(float(base_sec) / active_scale)))

	return {
		"distance_km": snappedf(dist_km, 0.1),
		"avg_speed": snappedf(avg_speed, 0.01),
		"terrain_mult": snappedf(terrain_mult, 0.01),
		"weather_mult": snappedf(weather_mult, 0.01),
		"effective_speed_kmh": snappedf(eff_kmh, 0.1),
		"base_duration_sec": base_sec,
		"duration_sec": final_sec,
		"eta_short": format_eta_short(final_sec),
		"eta_clock": format_eta_clock(final_sec),
		"units": norm_units,
		"garrison_slots": units_to_garrison_slots(norm_units),
		"total_units": get_total_units(norm_units),
	}


func create_march(
	clan_id: String,
	origin_region: Dictionary,
	target_region: Dictionary,
	raw_units: Dictionary,
	weather_id: String = "cloudy",
	custom_now_unix: int = -1,
	rng_seed: int = 0,
	mission: String = "transfer"
) -> Dictionary:
	var eta := calculate_march_eta(origin_region, target_region, raw_units, weather_id)
	var total := int(eta["total_units"])
	if total <= 0:
		return {"ok": false, "reason": "Debes seleccionar al menos 1 tropa para la marcha."}
	var orig_id := str(origin_region.get("id", ""))
	var targ_id := str(target_region.get("id", ""))
	if orig_id == "" or targ_id == "" or orig_id == targ_id:
		return {"ok": false, "reason": "Origen y destino deben ser regiones distintas."}

	var dep_unix := now_unix() if custom_now_unix < 0 else custom_now_unix
	var dur_sec := int(eta["duration_sec"])
	var arr_unix := dep_unix + dur_sec
	var seq := _next_march_seq
	_next_march_seq += 1
	var seed_val := rng_seed if rng_seed > 0 else int(abs(hash("%s:%s:%d:%d" % [orig_id, targ_id, dep_unix, seq])) % 999999) + 1

	var entry := {
		"id": "march_%d_%d" % [dep_unix, seq],
		"clan_id": clan_id,
		"origin_region_id": orig_id,
		"origin_name": str(origin_region.get("name", orig_id)),
		"target_region_id": targ_id,
		"target_name": str(target_region.get("name", targ_id)),
		"units": (eta["units"] as Dictionary).duplicate(true),
		"garrison_slots": (eta["garrison_slots"] as Dictionary).duplicate(true),
		"total_units": total,
		"departure_unix": dep_unix,
		"arrival_unix": arr_unix,
		"duration_sec": dur_sec,
		"distance_km": float(eta["distance_km"]),
		"avg_speed": float(eta["avg_speed"]),
		"terrain_mult": float(eta["terrain_mult"]),
		"weather_mult": float(eta["weather_mult"]),
		"eta_short": str(eta["eta_short"]),
		"mission": mission if (mission == "explore" or mission == "transfer" or mission == "naval_landing") else "transfer",
		"status": "in_transit",
		"rng_seed": seed_val,
	}
	active_marches.append(entry)
	return {"ok": true, "march": entry, "eta": eta}


func get_remaining_seconds(march: Dictionary, custom_now_unix: int = -1) -> int:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	return maxi(0, int(march.get("arrival_unix", cur)) - cur)


func get_marches_for_region(region_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in active_marches:
		if str(m.get("status", "")) != "in_transit":
			continue
		if str(m.get("origin_region_id", "")) == region_id or str(m.get("target_region_id", "")) == region_id:
			out.append(m)
	return out


func get_nearest_march(custom_now_unix: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var best_rem := 1 << 60
	for m in active_marches:
		if str(m.get("status", "")) != "in_transit":
			continue
		var rem := get_remaining_seconds(m, custom_now_unix)
		if rem < best_rem:
			best_rem = rem
			best = m
	return best


func collect_due_marches(custom_now_unix: int = -1) -> Array[Dictionary]:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	var due: Array[Dictionary] = []
	var remaining: Array[Dictionary] = []
	for m in active_marches:
		var mid := str(m.get("id", ""))
		if completed_march_ids.has(mid):
			continue
		if str(m.get("status", "in_transit")) != "in_transit":
			continue
		if cur >= int(m.get("arrival_unix", cur)):
			var done_m := m.duplicate(true)
			done_m["status"] = "arrived"
			done_m["arrived_unix"] = cur
			completed_march_ids.append(mid)
			due.append(done_m)
		else:
			remaining.append(m)
	active_marches = remaining
	# Mantener historial acotado de IDs completados
	while completed_march_ids.size() > 200:
		completed_march_ids.pop_front()
	return due


func fast_forward_all(seconds: int, custom_now_unix: int = -1) -> int:
	var delta_s := maxi(0, seconds)
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	var touched := 0
	for m in active_marches:
		if str(m.get("status", "")) != "in_transit":
			continue
		m["arrival_unix"] = maxi(cur, int(m.get("arrival_unix", cur)) - delta_s)
		touched += 1
	return touched


func complete_all_now(custom_now_unix: int = -1) -> int:
	var cur := now_unix() if custom_now_unix < 0 else custom_now_unix
	var touched := 0
	for m in active_marches:
		if str(m.get("status", "")) != "in_transit":
			continue
		m["arrival_unix"] = cur
		touched += 1
	return touched


func set_time_scale(new_scale: float) -> void:
	march_time_scale = clampf(new_scale, 0.01, 100000.0)


func to_dict() -> Dictionary:
	var serialized: Array[Dictionary] = []
	for m in active_marches:
		serialized.append(m.duplicate(true))
	return {
		"active_marches": serialized,
		"completed_march_ids": completed_march_ids.duplicate(),
		"march_time_scale": march_time_scale,
		"next_march_seq": _next_march_seq,
	}


func from_dict(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	march_time_scale = clampf(float(d.get("march_time_scale", 1.0)), 0.01, 100000.0)
	_next_march_seq = maxi(1, int(d.get("next_march_seq", 1)))

	var raw_done: Variant = d.get("completed_march_ids", [])
	if raw_done is Array:
		for raw_id in raw_done:
			var sid := str(raw_id)
			if sid != "" and not completed_march_ids.has(sid):
				completed_march_ids.append(sid)

	var raw_list: Variant = d.get("active_marches", [])
	if raw_list is Array:
		for raw_m in raw_list:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = (raw_m as Dictionary).duplicate(true)
			var mid := str(m.get("id", ""))
			if mid == "" or completed_march_ids.has(mid):
				continue
			var norm_u := normalize_units(m.get("units", {}))
			if get_total_units(norm_u) <= 0:
				continue
			m["units"] = norm_u
			m["garrison_slots"] = units_to_garrison_slots(norm_u)
			m["total_units"] = get_total_units(norm_u)
			m["departure_unix"] = int(m.get("departure_unix", now_unix()))
			m["arrival_unix"] = int(m.get("arrival_unix", now_unix()))
			m["duration_sec"] = maxi(1, int(m.get("duration_sec", int(m["arrival_unix"]) - int(m["departure_unix"]))))
			m["distance_km"] = float(m.get("distance_km", MIN_MARCH_DISTANCE_KM))
			m["mission"] = str(m.get("mission", "transfer"))
			m["status"] = str(m.get("status", "in_transit"))
			m["rng_seed"] = int(m.get("rng_seed", 1))
			if str(m["status"]) == "in_transit":
				active_marches.append(m)
