class_name LunarCycleSystem
extends RefCounted
## Reloj astronómico multi-luna y eclipses erráticos de Zora (Ashbind).
## - 3 lunas con periodos orbitales inconmensurables (Cineris 7c, Velo 11c, Ceniza Roja errática).
## - Alterna fases de Día / Noche, Convergencia Lunar y ventanas de Eclipse Errático
##   impredecibles (deterministas por astro_seed, sin exponer pronósticos futuros).
## - Persiste en JSON v4 con fallback limpio para partidas previas y soporta override HOST_ONLY.

const STATE_DAY := "day"
const STATE_NIGHT := "night"
const STATE_CONVERGENCE := "convergence"
const STATE_ECLIPSE := "eclipse"

const VALID_STATES := [STATE_DAY, STATE_NIGHT, STATE_CONVERGENCE, STATE_ECLIPSE]

const STATE_NAMES := {
	STATE_DAY: "Día Solar",
	STATE_NIGHT: "Noche Multi-Luna",
	STATE_CONVERGENCE: "Convergencia Lunar",
	STATE_ECLIPSE: "Eclipse Errático",
}

const MOON_PERIODS := {
	"cineris": 7,
	"velo": 11,
	"ceniza_roja": 5,
}

var astro_seed: int = 202607
var tick_count: int = 0
var moon_phases: Dictionary = {"cineris": 0, "velo": 0, "ceniza_roja": 0}
var phase_state: String = STATE_DAY
var eclipse_active: bool = false
var eclipse_cycles_remaining: int = 0
var eclipse_cooldown: int = 1
var eclipse_count: int = 0
var host_override_state: String = "" # "" = automático (solo editable por Host F9)


func reset_defaults(seed_val: int = 202607) -> void:
	astro_seed = seed_val if seed_val > 0 else 202607
	tick_count = 0
	moon_phases = {"cineris": 1, "velo": 3, "ceniza_roja": 0}
	phase_state = STATE_DAY
	eclipse_active = false
	eclipse_cycles_remaining = 0
	eclipse_cooldown = 1
	eclipse_count = 0
	host_override_state = ""


func from_legacy_environment(season: int, cycle: int, time_of_day: String) -> void:
	## Fallback limpio para snapshots JSON v4 previos sin clave `lunar_clock`.
	reset_defaults(202607 + season * 97)
	tick_count = maxi(0, cycle - 1)
	moon_phases = {
		"cineris": (1 + tick_count) % int(MOON_PERIODS["cineris"]),
		"velo": (3 + tick_count) % int(MOON_PERIODS["velo"]),
		"ceniza_roja": tick_count % int(MOON_PERIODS["ceniza_roja"]),
	}
	phase_state = STATE_NIGHT if time_of_day == "night" else STATE_DAY
	eclipse_active = false
	eclipse_cycles_remaining = 0
	host_override_state = ""


func get_effective_state() -> String:
	if host_override_state != "" and VALID_STATES.has(host_override_state):
		return host_override_state
	return phase_state if VALID_STATES.has(phase_state) else STATE_DAY


func is_eclipse_active() -> bool:
	return get_effective_state() == STATE_ECLIPSE


func is_convergence_active() -> bool:
	return get_effective_state() == STATE_CONVERGENCE


func get_effective_time_of_day() -> String:
	var st := get_effective_state()
	if st == STATE_NIGHT or st == STATE_ECLIPSE:
		return "night"
	if st == STATE_CONVERGENCE:
		return "night" if (tick_count % 2 == 1) else "day"
	return "day"


func get_env_amplification() -> float:
	var st := get_effective_state()
	if st == STATE_ECLIPSE:
		return 1.25
	if st == STATE_CONVERGENCE:
		return 1.15
	return 1.0


func set_host_override(state_id: String) -> Dictionary:
	var clean := state_id.strip_edges().to_lower()
	if clean == "auto" or clean == "clear" or clean == "off" or clean == "":
		host_override_state = ""
		return {
			"ok": true,
			"override": "",
			"effective_state": get_effective_state(),
			"time_of_day": get_effective_time_of_day(),
			"reason": "Reloj multi-luna devuelto a modo automático (%s)." % get_state_display_name(),
		}
	if not VALID_STATES.has(clean):
		return {
			"ok": false,
			"code": "INVALID_LUNAR_STATE",
			"reason": "Estado lunar inválido: %s (usa auto, day, night, convergence o eclipse)." % state_id,
		}
	host_override_state = clean
	return {
		"ok": true,
		"override": host_override_state,
		"effective_state": get_effective_state(),
		"time_of_day": get_effective_time_of_day(),
		"reason": "Override lunar del Host activo: %s." % get_state_display_name(),
	}


func advance_cycle(season: int, cycle: int) -> Dictionary:
	## Avanza el reloj astronómico 1 ciclo. Devuelve eventos sin revelar pronósticos futuros.
	var prev_state := get_effective_state()
	tick_count += 1

	# Órbita regular de Cineris y Velo; Ceniza Roja sufre perturbación errática determinista
	var rng := RandomNumberGenerator.new()
	rng.seed = int(astro_seed ^ (season * 4999) ^ (cycle * 7919) ^ (tick_count * 104729))
	var erratic_step := 1 + (rng.randi() % 2) # 1 o 2 pasos impredecibles
	moon_phases["cineris"] = (int(moon_phases.get("cineris", 0)) + 1) % int(MOON_PERIODS["cineris"])
	moon_phases["velo"] = (int(moon_phases.get("velo", 0)) + 1) % int(MOON_PERIODS["velo"])
	moon_phases["ceniza_roja"] = (int(moon_phases.get("ceniza_roja", 0)) + erratic_step) % int(MOON_PERIODS["ceniza_roja"])

	var c_ph := int(moon_phases["cineris"])
	var v_ph := int(moon_phases["velo"])
	var r_ph := int(moon_phases["ceniza_roja"])
	var aligned_count := 0
	if c_ph == 0:
		aligned_count += 1
	if v_ph == 0:
		aligned_count += 1
	if r_ph == 0:
		aligned_count += 1

	var eclipse_started := false
	var eclipse_ended := false
	if eclipse_active:
		eclipse_cycles_remaining -= 1
		if eclipse_cycles_remaining <= 0:
			eclipse_active = false
			eclipse_cycles_remaining = 0
			eclipse_cooldown = 2 + (rng.randi() % 3) # 2..4 ciclos antes del siguiente posible eclipse
			eclipse_ended = true
	else:
		if eclipse_cooldown > 0:
			eclipse_cooldown -= 1
		var roll := rng.randf()
		var trigger_chance := 0.14
		if aligned_count >= 2:
			trigger_chance = 0.65
		elif aligned_count == 1:
			trigger_chance = 0.24
		if eclipse_cooldown <= 0 and (aligned_count >= 3 or roll < trigger_chance):
			eclipse_active = true
			eclipse_cycles_remaining = 1 + (1 if rng.randf() < 0.35 else 0) # 1-2 ciclos
			eclipse_count += 1
			eclipse_started = true

	if eclipse_active:
		phase_state = STATE_ECLIPSE
	elif aligned_count >= 2:
		phase_state = STATE_CONVERGENCE
	else:
		# Alternancia natural Día / Noche modulada por la luz de las 3 lunas
		var dark_score := (1 if c_ph >= 4 else 0) + (1 if v_ph >= 6 else 0) + (1 if r_ph >= 3 else 0)
		if dark_score >= 2:
			phase_state = STATE_NIGHT
		elif dark_score == 0:
			phase_state = STATE_DAY
		else:
			phase_state = STATE_NIGHT if prev_state == STATE_DAY else STATE_DAY

	return {
		"state": get_effective_state(),
		"state_name": get_state_display_name(),
		"time_of_day": get_effective_time_of_day(),
		"eclipse_started": eclipse_started and host_override_state == "",
		"eclipse_ended": eclipse_ended and host_override_state == "",
		"eclipse_active": is_eclipse_active(),
		"host_overridden": host_override_state != "",
	}


func get_state_display_name() -> String:
	return str(STATE_NAMES.get(get_effective_state(), "Día Solar"))


func get_hud_badge_text(compact: bool = false) -> String:
	var st := get_effective_state()
	var ov_tag := "*" if host_override_state != "" else ""
	match st:
		STATE_ECLIPSE:
			return ("◉ ECLIPSE%s" % ov_tag) if compact else ("◉ ECLIPSE ERRÁTICO%s" % ov_tag)
		STATE_CONVERGENCE:
			return ("◐ Converg.%s" % ov_tag) if compact else ("◐ Convergencia%s" % ov_tag)
		STATE_NIGHT:
			return ("☾ Noche%s" % ov_tag) if compact else ("☾ Noche Multi-Luna%s" % ov_tag)
		_:
			return ("☀ Día%s" % ov_tag) if compact else ("☀ Día Solar%s" % ov_tag)


func get_status_dict(profile_id: String = "") -> Dictionary:
	var st := get_effective_state()
	var tod := get_effective_time_of_day()
	var mod := GameData.get_lunar_affinity_mod(profile_id, tod, st) if profile_id != "" else 0.0
	return {
		"state": st,
		"state_name": get_state_display_name(),
		"time_of_day": tod,
		"eclipse_active": st == STATE_ECLIPSE,
		"convergence_active": st == STATE_CONVERGENCE,
		"env_amplification": get_env_amplification(),
		"host_override": host_override_state,
		"host_overridden": host_override_state != "",
		"moon_phases": moon_phases.duplicate(true),
		"eclipse_count": eclipse_count,
		"invocator_lunar_mod": mod,
		"hud_text": get_hud_badge_text(false),
		"hud_compact": get_hud_badge_text(true),
	}


func to_dict() -> Dictionary:
	return {
		"astro_seed": astro_seed,
		"tick_count": tick_count,
		"moon_phases": moon_phases.duplicate(true),
		"phase_state": phase_state,
		"eclipse_active": eclipse_active,
		"eclipse_cycles_remaining": eclipse_cycles_remaining,
		"eclipse_cooldown": eclipse_cooldown,
		"eclipse_count": eclipse_count,
		"host_override_state": host_override_state,
	}


func from_dict(data: Dictionary) -> void:
	astro_seed = maxi(1, int(data.get("astro_seed", 202607)))
	tick_count = maxi(0, int(data.get("tick_count", 0)))
	var raw_m: Variant = data.get("moon_phases", {})
	if raw_m is Dictionary:
		var md: Dictionary = raw_m
		moon_phases = {
			"cineris": clampi(int(md.get("cineris", 1)), 0, int(MOON_PERIODS["cineris"]) - 1),
			"velo": clampi(int(md.get("velo", 3)), 0, int(MOON_PERIODS["velo"]) - 1),
			"ceniza_roja": clampi(int(md.get("ceniza_roja", 0)), 0, int(MOON_PERIODS["ceniza_roja"]) - 1),
		}
	else:
		moon_phases = {"cineris": 1, "velo": 3, "ceniza_roja": 0}
	var st := str(data.get("phase_state", STATE_DAY))
	phase_state = st if VALID_STATES.has(st) else STATE_DAY
	eclipse_active = bool(data.get("eclipse_active", phase_state == STATE_ECLIPSE))
	eclipse_cycles_remaining = maxi(0, int(data.get("eclipse_cycles_remaining", 1 if eclipse_active else 0)))
	eclipse_cooldown = maxi(0, int(data.get("eclipse_cooldown", 1)))
	eclipse_count = maxi(0, int(data.get("eclipse_count", 0)))
	var ov := str(data.get("host_override_state", ""))
	host_override_state = ov if VALID_STATES.has(ov) else ""
