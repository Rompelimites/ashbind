class_name CombatResolver
extends RefCounted
## Motor puro de resolución de combate asíncrono por líneas con contras tácticas.
## Genera tanto el reporte estructurado para el jugador como la Alerta de Patrón copiable para el clan.

static func get_defender_round_order(region: Dictionary) -> Array[String]:
	## Determina el orden de rondas (R1, R2, R3) en que el defensor despliega sus líneas.
	var explicit: Variant = region.get("defense_round_order", [])
	if explicit is Array:
		var cleaned: Array[String] = []
		for x in (explicit as Array):
			var s := str(x)
			if GameData.LINES.has(s) and not cleaned.has(s):
				cleaned.append(s)
		if cleaned.size() == 3:
			return cleaned

	var g: Dictionary = region.get("garrison", {})
	var biome := str(region.get("biome", "ash_plains"))
	var scores := {
		"front": float(int(g.get("front", 0))) * 10.0 + (4.0 if int(g.get("legendary", 0)) > 0 else 0.0) + (2.5 if biome == "mountain" or biome == "badlands" else 0.0),
		"ranged": float(int(g.get("ranged", 0))) * 10.0 + (2.5 if biome == "rift" or biome == "marsh" else 0.0),
		"flank": float(int(g.get("flank", 0))) * 10.0 + (3.0 if biome == "forest" else 0.0),
	}
	var order: Array[String] = ["front", "ranged", "flank"]
	order.sort_custom(func(a: String, b: String) -> bool:
		var sa := float(scores[a])
		var sb := float(scores[b])
		if absf(sa - sb) > 0.01:
			return sa > sb
		return a < b
	)
	return order


const SOFT_DICE_MAX_SWING := 0.12 # ±12% oscilación máxima (2d6 normalizado)

const CLAN_DEFAULT_PROFILES: Dictionary = {
	"clan_circulo_ceniza": "ash_necromancer",
	"clan_hermandad_sangre": "ash_necromancer",
	"clan_pacto_brezo": "briar_druid",
	"clan_liga_basalto": "basalt_alchemist",
	"clan_forja_hierro": "forge_engineer",
	"clan_alba_dorada": "dawn_celestial",
	"clan_legion_hollin": "abyss_damned",
}

const BIOME_FALLBACK_PROFILES: Dictionary = {
	"snow": "ash_necromancer",
	"tundra": "ash_necromancer",
	"forest": "briar_druid",
	"coast": "basalt_alchemist",
	"marsh": "basalt_alchemist",
	"ash": "forge_engineer",
	"volcano": "abyss_damned",
	"plains": "dawn_celestial",
	"desert": "dawn_celestial",
	"mountain": "abyss_damned",
	# Alias legacy
	"coast_marsh": "basalt_alchemist",
	"ruins_ash": "forge_engineer",
	"snow_tundra": "ash_necromancer",
}


static func resolve_defender_profile_id(region: Dictionary) -> String:
	var explicit := str(region.get("defender_profile_id", ""))
	if GameData.INVOCATOR_PROFILES.has(explicit):
		return explicit
	var cid := str(region.get("clan_id", ""))
	if CLAN_DEFAULT_PROFILES.has(cid):
		return str(CLAN_DEFAULT_PROFILES[cid])
	var biome_id := GameData.normalize_biome_id(str(region.get("biome", "plains")))
	if BIOME_FALLBACK_PROFILES.has(biome_id):
		return str(BIOME_FALLBACK_PROFILES[biome_id])
	return "ash_necromancer"


static func build_rival_4_round_plan(
	region: Dictionary,
	weather_id: String = "cloudy",
	time_of_day: String = "day",
	active_truce_cycles: int = -1,
	essence_budget: int = -1,
	food_cap: int = -1,
	explicit_profile_id: String = ""
) -> Dictionary:
	## Construye un plan táctico rival de 4 rondas (R1-R4) coherente con:
	## - su arquetipo de Invocador (catálogo de 8 tropas propias),
	## - el bioma, clima y franja (Día/Noche) de la subzona/región,
	## - las treguas activas y la presión de asedio,
	## respetando ventanas orientativas (preferred_rounds) y topes de Esencia/cupo.
	var profile_id := explicit_profile_id if GameData.INVOCATOR_PROFILES.has(explicit_profile_id) else resolve_defender_profile_id(region)
	var catalog := GameData.get_profile_troop_order(profile_id)
	var biome_id := GameData.normalize_biome_id(str(region.get("biome", "plains")))
	var clean_weather := weather_id if GameData.WEATHER_NAMES.has(weather_id) else "cloudy"
	var clean_tod := time_of_day if GameData.TIME_OF_DAY_NAMES.has(time_of_day) else "day"
	var terrain_mod := GameData.get_terrain_affinity_mod(profile_id, biome_id)
	var weather_mod := GameData.get_weather_affinity_mod(profile_id, clean_weather)
	var env_mod := terrain_mod + weather_mod

	var fort_level := int(region.get("fortification", 0))
	var banners: Variant = region.get("siege_banners", {})
	var under_siege := (banners is Dictionary and not (banners as Dictionary).is_empty())
	var truce_c := active_truce_cycles if active_truce_cycles >= 0 else int(region.get("truce_cycles", 0))
	var garrison: Dictionary = region.get("garrison", {})
	var has_garrison_leg := int(garrison.get("legendary", 0)) > 0

	var posture := "Adaptativo"
	var eff_ess_budget := essence_budget
	var eff_food_cap := food_cap
	if truce_c > 0:
		posture = "Conservador (Tregua)"
		if eff_ess_budget < 0:
			eff_ess_budget = 22
		if eff_food_cap < 0:
			eff_food_cap = 5
	elif under_siege or fort_level >= 2 or has_garrison_leg:
		posture = "Defensa de Asedio"
		if eff_ess_budget < 0:
			eff_ess_budget = 64
		if eff_food_cap < 0:
			eff_food_cap = 6
	else:
		posture = "Fortificado" if env_mod < -0.02 else ("Ofensivo" if env_mod > 0.04 else "Equilibrado")
		if eff_ess_budget < 0:
			eff_ess_budget = 44
		if eff_food_cap < 0:
			eff_food_cap = 6

	var def_order: Array[String] = get_defender_round_order(region)
	var plan: Array[String] = []
	var essence_used := 0
	var food_used := 0
	var used_elites: Array[String] = []

	for r_idx in range(4):
		var round_num := r_idx + 1
		var remaining_after := 3 - r_idx
		var target_line := def_order[r_idx] if r_idx < def_order.size() else "any"

		var best_id := ""
		var best_score := -999999.0

		for tid in catalog:
			var td := GameData.get_unit_def(tid)
			if td.is_empty():
				continue
			var tier_s := str(td.get("tier", "base"))
			var pref_rounds: Array = td.get("preferred_rounds", [1, 2, 3, 4])
			# Respetar ventanas orientativas de Especial (R2-R4) y Legendaria (R3-R4)
			if not pref_rounds.has(round_num):
				continue
			if (tier_s == "special" or tier_s == "legendary") and used_elites.has(tid):
				continue
			# En tregua conservadora evitar malgastar Legendaria salvo presupuesto explícito alto
			if truce_c > 0 and tier_s == "legendary" and eff_ess_budget <= 28:
				continue

			var e_cost := int(td.get("essence_cost", 0))
			var f_slots := int(td.get("food_slots", 1))
			if essence_used + e_cost > eff_ess_budget:
				continue
			if food_used + f_slots + remaining_after > eff_food_cap:
				continue

			var score := _score_rival_troop_for_round(
				td, round_num, target_line, env_mod, clean_tod, fort_level, under_siege, truce_c, plan
			)
			if score > best_score:
				best_score = score
				best_id = tid

		# Fallback seguro (tropa base de menor coste si presupuesto muy ajustado)
		if best_id == "":
			for tid in catalog:
				var td := GameData.get_unit_def(tid)
				if str(td.get("tier", "base")) == "base":
					best_id = tid
					break
		if best_id == "" and not catalog.is_empty():
			best_id = catalog[0]

		var chosen := GameData.get_unit_def(best_id)
		plan.append(best_id)
		essence_used += int(chosen.get("essence_cost", 0))
		food_used += int(chosen.get("food_slots", 1))
		var c_tier := str(chosen.get("tier", "base"))
		if c_tier == "special" or c_tier == "legendary":
			used_elites.append(best_id)

	return {
		"profile_id": profile_id,
		"profile_name": str(GameData.INVOCATOR_PROFILES.get(profile_id, {}).get("name", profile_id)),
		"plan": plan,
		"posture": posture,
		"essence_used": essence_used,
		"essence_budget": eff_ess_budget,
		"food_used": food_used,
		"food_cap": eff_food_cap,
		"env_mod": env_mod,
		"truce_cycles": truce_c,
	}


static func _score_rival_troop_for_round(
	td: Dictionary,
	round_num: int,
	target_line: String,
	env_mod: float,
	time_of_day: String,
	fort_level: int,
	under_siege: bool,
	truce_c: int,
	already_picked: Array[String]
) -> float:
	var spd := float(td.get("speed", 4))
	var def_v := float(td.get("defense", 5))
	var pwr := float(td.get("power", 5))
	var eva := float(td.get("evasion", 3))
	var mit := float(td.get("mitigation", 0.0))
	var ini := float(td.get("initiative", 3))
	var tier_s := str(td.get("tier", "base"))
	var pref_line := str(td.get("preferred_line", "any"))
	var e_cost := float(td.get("essence_cost", 0))
	var tid := str(td.get("id", ""))

	var score := pwr * 2.2 + def_v * 1.4 + ini * 0.9 + mit * 12.0

	# Coherencia con la línea defensiva prevista en R1-R3
	if target_line != "any" and pref_line == target_line:
		score += 8.0

	# Adaptación a clima y terreno
	if env_mod < -0.02 or fort_level >= 2 or under_siege:
		# Entorno adverso o asedio -> priorizar blindaje, mitigación y defensa sostenida
		score += def_v * 2.0 + mit * 24.0 - spd * 0.4
	elif env_mod > 0.04:
		# Entorno favorable -> priorizar iniciativa, velocidad, evasión y presión ofensiva
		score += spd * 1.8 + eva * 1.6 + ini * 1.5 + pwr * 1.2

	# Franja Nocturna favorece evasión e iniciativa
	if time_of_day == "night":
		score += eva * 1.3 + ini * 0.9

	# Postura conservadora en tregua penaliza gasto alto de Esencia
	if truce_c > 0:
		score -= e_cost * 0.65

	# Ventanas predilectas de Especial (R2-R3) y Legendaria (R3-R4)
	if round_num == 2 and tier_s == "special":
		score += 12.0 if under_siege else 5.0
	elif round_num == 3 and tier_s == "special":
		score += 14.0
	elif round_num == 3 and tier_s == "legendary":
		score += 10.0
	elif round_num == 4:
		if tier_s == "legendary":
			score += 24.0
		elif tier_s == "special":
			score += 16.0
		else:
			score += pwr * 1.8

	# Fomentar variedad táctica entre rondas
	if already_picked.has(tid):
		score -= 9.0

	return score


static func validate_round_plan(
	profile_id: String,
	raw_plan: Array,
	essence_budget: int = 64,
	food_cap: int = 6,
	disconnected: bool = false,
	fallback_region: Dictionary = {},
	weather_id: String = "cloudy",
	time_of_day: String = "day"
) -> Dictionary:
	## Valida un round_troop_plan (R1-R4) contra presupuesto de Esencia, cupo de Alimento y catálogo.
	## Si el jugador está desconectado o el plan es inválido/excede cupo, aplica fallback determinista seguro.
	var valid_profile := profile_id if GameData.INVOCATOR_PROFILES.has(profile_id) else "ash_necromancer"
	if disconnected:
		var reg_fb := fallback_region if not fallback_region.is_empty() else {"id": "fallback", "name": "Fallback", "biome": "plains", "garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0}}
		var ai_fb := build_rival_4_round_plan(reg_fb, weather_id, time_of_day, 0, essence_budget, food_cap, valid_profile)
		return {
			"ok": true,
			"fallback_used": true,
			"fallback_reason": "Jugador desconectado: IA de respaldo táctica aplicada.",
			"profile_id": valid_profile,
			"plan": ai_fb["plan"],
			"posture": "IA Respaldo (%s)" % str(ai_fb["posture"]),
			"essence_used": int(ai_fb["essence_used"]),
			"essence_budget": essence_budget,
			"food_used": int(ai_fb["food_used"]),
			"food_cap": food_cap,
		}

	var cleaned: Array[String] = []
	var ess_used := 0
	var food_used := 0
	var needs_fallback := (raw_plan.size() != 4)
	var reason := ""
	if not needs_fallback:
		for r_i in range(4):
			var cid := GameData.normalize_unit_id(str(raw_plan[r_i]))
			var td := GameData.get_unit_def(cid)
			if td.is_empty():
				needs_fallback = true
				reason = "Tropa desconocida en R%d (%s)." % [r_i + 1, cid]
				break
			cleaned.append(cid)
			ess_used += int(td.get("essence_cost", 0))
			food_used += int(td.get("food_slots", 1))
		if not needs_fallback and (ess_used > essence_budget or food_used > food_cap):
			needs_fallback = true
			reason = "Plan excede presupuesto (Esen %d/%d · Cupo %d/%d)." % [ess_used, essence_budget, food_used, food_cap]

	if needs_fallback:
		var reg_fb := fallback_region if not fallback_region.is_empty() else {"id": "fallback", "name": "Fallback", "biome": "plains", "garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0}}
		var ai_fb := build_rival_4_round_plan(reg_fb, weather_id, time_of_day, 0, essence_budget, food_cap, valid_profile)
		return {
			"ok": true,
			"fallback_used": true,
			"fallback_reason": reason if reason != "" else "Plan legacy/incompleto ajustado a cupo.",
			"profile_id": valid_profile,
			"plan": ai_fb["plan"],
			"posture": "Plan Ajustado (%s)" % str(ai_fb["posture"]),
			"essence_used": int(ai_fb["essence_used"]),
			"essence_budget": essence_budget,
			"food_used": int(ai_fb["food_used"]),
			"food_cap": food_cap,
		}

	return {
		"ok": true,
		"fallback_used": false,
		"fallback_reason": "",
		"profile_id": valid_profile,
		"plan": cleaned,
		"posture": "Plan Humano",
		"essence_used": ess_used,
		"essence_budget": essence_budget,
		"food_used": food_used,
		"food_cap": food_cap,
	}


static func resolve_4_round_duel(
	atk_profile_id: String,
	atk_plan: Array,
	def_profile_id: String,
	def_plan: Array,
	biome_id: String = "plains",
	weather_id: String = "cloudy",
	time_of_day: String = "day",
	rng_seed: int = 1337,
	lunar_state: String = "",
	env_amplification: float = 1.0
) -> Dictionary:
	## Resuelve un duelo simétrico completo de 4 rondas (R1-R4) entre cualesquiera 2 arquetipos
	## usando dado suave determinista (2d6 ±12%), afinidad de terreno/clima/ciclo multi-luna en ambos bandos,
	## contras de rol, esquiva, desempate por iniciativa y mitigación sin resurrección.
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var clean_biome := GameData.normalize_biome_id(biome_id)
	var clean_weather := weather_id if GameData.WEATHER_NAMES.has(weather_id) else "cloudy"
	var clean_tod := time_of_day if GameData.TIME_OF_DAY_NAMES.has(time_of_day) else "day"
	var amp := maxf(1.0, env_amplification)
	var atk_lunar_mod := GameData.get_lunar_affinity_mod(atk_profile_id, clean_tod, lunar_state) if lunar_state != "" else 0.0
	var def_lunar_mod := GameData.get_lunar_affinity_mod(def_profile_id, clean_tod, lunar_state) if lunar_state != "" else 0.0

	var atk_env_mult := maxf(0.5, 1.0 + (GameData.get_terrain_affinity_mod(atk_profile_id, clean_biome) + GameData.get_weather_affinity_mod(atk_profile_id, clean_weather)) * amp + atk_lunar_mod)
	var def_env_mult := maxf(0.5, 1.0 + (GameData.get_terrain_affinity_mod(def_profile_id, clean_biome) + GameData.get_weather_affinity_mod(def_profile_id, clean_weather)) * amp + def_lunar_mod)

	var rounds: Array[Dictionary] = []
	var atk_total := 0.0
	var def_total := 0.0
	var atk_wins := 0
	var def_wins := 0
	var atk_cum_casualties := 0.0
	var def_cum_casualties := 0.0
	var atk_mitigation_events := 0
	var def_mitigation_events := 0
	var atk_evasion_events := 0
	var def_evasion_events := 0
	var tiebreaks := 0

	for r_idx in range(4):
		var a_id := str(atk_plan[r_idx]) if r_idx < atk_plan.size() else "base"
		var d_id := str(def_plan[r_idx]) if r_idx < def_plan.size() else "base"
		var a_td := GameData.get_unit_def(a_id)
		var d_td := GameData.get_unit_def(d_id)
		var a_role := str(a_td.get("role", "base"))
		var d_role := str(d_td.get("role", "base"))
		var a_base := float(a_td.get("combat_power", a_td.get("power", 14)))
		var d_base := float(d_td.get("combat_power", d_td.get("power", 14))) * def_env_mult
		var a_cnt := GameData.get_counter_multiplier(a_role, d_role)
		var d_cnt := GameData.get_counter_multiplier(d_role, a_role)

		var sd := resolve_soft_dice_round(a_td, d_td, a_base, d_base, a_cnt, d_cnt, atk_env_mult, r_idx + 1, rng, clean_biome)
		var a_eff := float(sd["atk_eff"])
		var d_eff := float(sd["def_eff"])
		var won := bool(sd["won"])
		atk_total += a_eff
		def_total += d_eff
		if won:
			atk_wins += 1
		else:
			def_wins += 1

		# Bajas acumuladas estrictamente monótonas (>= 0 por ronda): la mitigación amortigua ESTA ronda y jamás resucita caídos previos
		var atk_round_raw_loss := clampf((d_eff / maxf(1.0, a_eff + d_eff)) * 0.30, 0.04, 0.28)
		var def_round_raw_loss := clampf((a_eff / maxf(1.0, a_eff + d_eff)) * 0.30, 0.04, 0.28)
		var atk_round_loss := maxf(0.0, atk_round_raw_loss * float(sd["atk_round_casualty_mult"]))
		var def_round_loss := maxf(0.0, def_round_raw_loss * float(sd["def_round_casualty_mult"]))
		atk_cum_casualties = minf(1.0, atk_cum_casualties + atk_round_loss)
		def_cum_casualties = minf(1.0, def_cum_casualties + def_round_loss)

		if float(sd["atk_mitigation_applied"]) > 0.0:
			atk_mitigation_events += 1
		if float(sd["def_mitigation_applied"]) > 0.0:
			def_mitigation_events += 1
		if bool(sd["atk_evaded"]):
			atk_evasion_events += 1
		if bool(sd["def_evaded"]):
			def_evasion_events += 1
		if bool(sd["initiative_tiebreak"]):
			tiebreaks += 1

		sd["atk_round_loss"] = atk_round_loss
		sd["def_round_loss"] = def_round_loss
		sd["atk_cum_casualties"] = atk_cum_casualties
		sd["def_cum_casualties"] = def_cum_casualties
		sd["atk_counter_mult"] = a_cnt
		sd["def_counter_mult"] = d_cnt
		rounds.append(sd)

	var atk_victory := atk_wins > def_wins or (atk_wins == def_wins and atk_total >= def_total)
	return {
		"rng_seed": rng_seed,
		"biome_id": clean_biome,
		"weather_id": clean_weather,
		"time_of_day": time_of_day,
		"atk_profile_id": atk_profile_id,
		"def_profile_id": def_profile_id,
		"atk_wins": atk_wins,
		"def_wins": def_wins,
		"atk_total": atk_total,
		"def_total": def_total,
		"victory": atk_victory,
		"atk_cum_casualties": atk_cum_casualties,
		"def_cum_casualties": def_cum_casualties,
		"atk_mitigation_events": atk_mitigation_events,
		"def_mitigation_events": def_mitigation_events,
		"atk_evasion_events": atk_evasion_events,
		"def_evasion_events": def_evasion_events,
		"tiebreaks": tiebreaks,
		"rounds": rounds,
	}


static func derive_combat_seed(cycle: int, region_id: String, subzone_key: String = "", assault_index: int = 0) -> int:
	var key := "noa_c%d_%s_%s_%d" % [cycle, region_id, subzone_key, assault_index]
	var h: int = int(hash(key)) & 0x7FFFFFFF
	if h == 0:
		h = 1337 + cycle
	return h


static func _roll_soft_dice(rng: RandomNumberGenerator) -> Dictionary:
	var d1 := rng.randi_range(1, 6)
	var d2 := rng.randi_range(1, 6)
	var total := d1 + d2 # 2..12, media 7
	var norm := (float(total) - 7.0) / 5.0 # -1.0 .. +1.0
	var mult := 1.0 + norm * SOFT_DICE_MAX_SWING
	return {"d1": d1, "d2": d2, "sum": total, "norm": norm, "mult": mult}


static func resolve_soft_dice_round(
	atk_troop: Dictionary,
	def_troop: Dictionary,
	base_atk: float,
	base_def: float,
	atk_counter_mult: float,
	def_counter_mult: float,
	env_atk_mult: float,
	round_num: int,
	rng: RandomNumberGenerator,
	biome_id: String = ""
) -> Dictionary:
	## Resuelve una ronda con "dado suave" determinista (2d6 ±12%), power/defense,
	## esquivas menores por speed/evasion (con bono defensivo en Pantano),
	## desempate por initiative y mitigation contra Especial/Legendaria (con bono de anillo en Ceniza).
	var clean_b := GameData.normalize_biome_id(biome_id) if biome_id != "" else ""
	var b_cfg: Dictionary = GameData.BIOME_CONFIGS.get(clean_b, {}) if clean_b != "" else {}
	var marsh_eva_def_bonus := float(b_cfg.get("eva_def_bonus", 0.0))
	var ash_mit_bonus := float(b_cfg.get("mit_bonus", 0.0))

	var atk_spd := float(atk_troop.get("speed", 4))
	var atk_def := float(atk_troop.get("defense", 5))
	var atk_pwr := float(atk_troop.get("power", 5))
	var atk_eva_pct := GameData.compute_unit_evasion_pct(atk_troop)
	var atk_mit := clampf(float(atk_troop.get("mitigation", 0.0)) + ash_mit_bonus, 0.0, 0.50)
	var atk_ini := int(atk_troop.get("initiative", 3))
	var atk_tier := str(atk_troop.get("tier", "base"))

	var def_spd := float(def_troop.get("speed", 4))
	var def_def := float(def_troop.get("defense", 5))
	var def_pwr := float(def_troop.get("power", 5))
	var def_eva_pct := GameData.compute_unit_evasion_pct(def_troop)
	var def_mit := clampf(float(def_troop.get("mitigation", 0.0)) + ash_mit_bonus, 0.0, 0.50)
	var def_ini := int(def_troop.get("initiative", 3))
	var def_tier := str(def_troop.get("tier", "base"))

	# Modificador por choque de Fuerza (power) vs Defensa (defense)
	var atk_stat_mult := clampf(1.0 + (atk_pwr - def_def) * 0.025, 0.80, 1.25)
	var def_stat_mult := clampf(1.0 + (def_pwr - atk_def) * 0.025, 0.80, 1.25)

	# Dado suave acotado (2d6 normalizado, ±12% máx.)
	var atk_roll := _roll_soft_dice(rng)
	var def_roll := _roll_soft_dice(rng)

	var atk_eff := base_atk * atk_counter_mult * env_atk_mult * atk_stat_mult * float(atk_roll["mult"])
	var def_eff := base_def * def_counter_mult * def_stat_mult * float(def_roll["mult"])

	# Evasión real (EVA%) equilibrada en trade-off inverso con MIT (Pantano potencia emboscada defensiva si EVA > 0)
	var atk_dodge_chance := 0.0 if atk_eva_pct <= 0.0 else clampf(atk_eva_pct + clampf((atk_spd - def_spd) * 0.005, -0.02, 0.03), 0.01, 0.20)
	var def_dodge_chance := 0.0 if def_eva_pct <= 0.0 else clampf(def_eva_pct + marsh_eva_def_bonus + clampf((def_spd - atk_spd) * 0.005, -0.02, 0.03), 0.01, 0.24)
	var atk_evaded := (base_atk > 0.0 and base_def > 0.0 and atk_dodge_chance > 0.0 and rng.randf() < atk_dodge_chance)
	var def_evaded := (base_atk > 0.0 and base_def > 0.0 and def_dodge_chance > 0.0 and rng.randf() < def_dodge_chance)
	if atk_evaded:
		def_eff *= 0.90
	if def_evaded:
		atk_eff *= 0.90

	# Desempate por Iniciativa (initiative) cuando el choque queda en empate técnico (±2%)
	var tie_margin := maxf(1.0, (atk_eff + def_eff) * 0.02)
	var initiative_tiebreak := false
	var won := false
	if base_atk <= 0.0:
		won = false
	elif absf(atk_eff - def_eff) <= tie_margin:
		initiative_tiebreak = true
		if atk_ini != def_ini:
			won = atk_ini > def_ini
		else:
			won = atk_spd >= def_spd
	else:
		won = atk_eff > def_eff

	# Mitigación específica contra Especiales/Legendarias (colchón de bajas en ESTA ronda; nunca resucita bajas previas)
	var def_is_elite := (def_tier == "special" or def_tier == "legendary" or str(def_troop.get("role", "")) == "legendary" or str(def_troop.get("role", "")) == "special")
	var atk_is_elite := (atk_tier == "special" or atk_tier == "legendary" or str(atk_troop.get("role", "")) == "legendary" or str(atk_troop.get("role", "")) == "special")
	var atk_mitigation_applied := atk_mit if def_is_elite else 0.0
	var def_mitigation_applied := def_mit if atk_is_elite else 0.0
	var atk_round_casualty_mult := clampf(1.0 - atk_mitigation_applied - (0.10 if atk_evaded else 0.0), 0.35, 1.0)
	var def_round_casualty_mult := clampf(1.0 - def_mitigation_applied - (0.10 if def_evaded else 0.0), 0.35, 1.0)

	return {
		"round": round_num,
		"atk_troop_id": str(atk_troop.get("id", "base")),
		"atk_troop_name": str(atk_troop.get("name", "Tropa")),
		"def_troop_id": str(def_troop.get("id", "base")),
		"def_troop_name": str(def_troop.get("name", "Guarnición")),
		"atk_eff": atk_eff,
		"def_eff": def_eff,
		"atk_dice_sum": int(atk_roll["sum"]),
		"atk_dice_mult": float(atk_roll["mult"]),
		"def_dice_sum": int(def_roll["sum"]),
		"def_dice_mult": float(def_roll["mult"]),
		"atk_eva_pct": atk_eva_pct,
		"def_eva_pct": def_eva_pct,
		"atk_dodge_chance": atk_dodge_chance,
		"def_dodge_chance": def_dodge_chance,
		"atk_evaded": atk_evaded,
		"def_evaded": def_evaded,
		"atk_initiative": atk_ini,
		"def_initiative": def_ini,
		"initiative_tiebreak": initiative_tiebreak,
		"def_is_elite": def_is_elite,
		"atk_mitigation_applied": atk_mitigation_applied,
		"def_mitigation_applied": def_mitigation_applied,
		"atk_round_casualty_mult": atk_round_casualty_mult,
		"def_round_casualty_mult": def_round_casualty_mult,
		"won": won,
	}


static func resolve_assault(
	cycle: int,
	invocator: InvocatorSystem,
	region: Dictionary,
	clan_bastion_level: int,
	relic_bonus: float = 0.0,
	enemy_def_penalty: float = 0.0,
	enemy_def_bonus: float = 0.0,
	weather_id: String = "cloudy",
	time_of_day: String = "day",
	full_control_def_bonus: float = 0.0,
	rng_seed: int = -1,
	subzone_key: String = "",
	assault_index: int = 0,
	lunar_state: String = "",
	env_amplification: float = 1.0
) -> Dictionary:
	var region_name := str(region["name"])
	var garrison: Dictionary = region["garrison"]
	var terrain_bonus := float(region.get("terrain_def_bonus", 0.0))
	var fort_level := int(region.get("fortification", 0))
	var def_multiplier := 1.0 + terrain_bonus + float(fort_level) * 0.12 + maxf(0.0, full_control_def_bonus)

	# Afinidades de Terreno, Clima y Ciclo Multi-Luna / Eclipse del ciclo actual
	var biome_id := GameData.normalize_biome_id(str(region.get("biome", "plains")))
	var biome_name := GameData.get_biome_display_name(biome_id)
	var clean_weather := weather_id if GameData.WEATHER_NAMES.has(weather_id) else "cloudy"
	var clean_tod := time_of_day if GameData.TIME_OF_DAY_NAMES.has(time_of_day) else "day"
	var clean_lunar := lunar_state if LunarCycleSystem.VALID_STATES.has(lunar_state) else ("night" if clean_tod == "night" else "day")
	var lunar_name := str(LunarCycleSystem.STATE_NAMES.get(clean_lunar, "Día Solar"))
	var amp := maxf(1.0, env_amplification)
	var weather_name := str(GameData.WEATHER_NAMES[clean_weather])
	var tod_name := str(GameData.TIME_OF_DAY_NAMES[clean_tod])
	var terrain_mod := GameData.get_terrain_affinity_mod(invocator.profile_id, biome_id)
	var weather_mod := GameData.get_weather_affinity_mod(invocator.profile_id, clean_weather)
	var lunar_mod := GameData.get_lunar_affinity_mod(invocator.profile_id, clean_tod, clean_lunar)
	var env_atk_mult := maxf(0.5, 1.0 + (terrain_mod + weather_mod) * amp + lunar_mod)

	# Si el rival defiende, no aplica el bastión del jugador pero sí rituales/eventos de era
	if str(region["owner"]) == GameData.OWNER_PLAYER:
		def_multiplier += float(clan_bastion_level) * 0.08
	else:
		def_multiplier *= maxf(0.5, 1.0 - enemy_def_penalty + enemy_def_bonus)

	var atk_order: Array[String] = invocator.attack_round_order.duplicate()
	if atk_order.size() != 3:
		atk_order = ["front", "ranged", "flank"]
	var def_order: Array[String] = get_defender_round_order(region)

	var used_seed := rng_seed if rng_seed >= 0 else derive_combat_seed(cycle, str(region["id"]), subzone_key, assault_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = used_seed

	# IA táctica rival de 4 rondas coherente con su arquetipo, clima/terreno y treguas activas
	var def_ai := build_rival_4_round_plan(region, clean_weather, clean_tod)
	var def_ai_plan: Array = def_ai.get("plan", [])

	var line_results: Array[Dictionary] = []
	var tactical_4_rounds: Array[Dictionary] = []
	var total_atk := 0.0
	var total_def := 0.0
	var lines_won := 0
	var casualty_mult_accum := 0.0
	var atk_cum_cas := 0.0
	var def_cum_cas := 0.0
	var mitigation_rounds := 0
	var tiebreak_rounds := 0
	var evasion_triggers := 0

	for round_idx in range(3):
		var atk_line: String = atk_order[round_idx]
		var def_line: String = def_order[round_idx]
		var atk_units := invocator.get_units_in_line(atk_line)
		var atk_raw := invocator.get_line_base_power(atk_line, relic_bonus)

		# Rol dominante de atacante y defensor en esta ronda para aplicar contras tácticas (estilo Empire Strike)
		var atk_role := _dominant_attacker_role(atk_units, atk_line)
		var def_info := _defender_line_info(garrison, def_line, def_multiplier)
		var def_role := str(def_info["dominant_role"])
		var def_raw := float(def_info["power"])

		var atk_mult := GameData.get_counter_multiplier(atk_role, def_role) if (atk_raw > 0.0 and def_raw > 0.0) else 1.0
		var def_mult := GameData.get_counter_multiplier(def_role, atk_role) if (atk_raw > 0.0 and def_raw > 0.0) else 1.0

		var atk_troop := _resolve_round_attacker_troop(invocator, atk_units, round_idx, atk_line)
		var def_troop := GameData.get_unit_def(str(def_ai_plan[round_idx])) if round_idx < def_ai_plan.size() else GameData.get_unit_def(def_role)
		if def_troop.is_empty():
			def_troop = GameData.get_unit_def(def_role)
		var sd := resolve_soft_dice_round(
			atk_troop,
			def_troop,
			atk_raw,
			def_raw,
			atk_mult,
			def_mult,
			env_atk_mult,
			round_idx + 1,
			rng,
			biome_id
		)
		var atk_eff := float(sd["atk_eff"])
		var def_eff := float(sd["def_eff"])
		var line_won := bool(sd["won"])

		total_atk += atk_eff
		total_def += def_eff
		casualty_mult_accum += float(sd["atk_round_casualty_mult"])
		var r_atk_loss := maxf(0.0, clampf((def_eff / maxf(1.0, atk_eff + def_eff)) * 0.28, 0.03, 0.25) * float(sd["atk_round_casualty_mult"]))
		var r_def_loss := maxf(0.0, clampf((atk_eff / maxf(1.0, atk_eff + def_eff)) * 0.28, 0.03, 0.25) * float(sd["def_round_casualty_mult"]))
		atk_cum_cas = minf(1.0, atk_cum_cas + r_atk_loss)
		def_cum_cas = minf(1.0, def_cum_cas + r_def_loss)
		if float(sd["atk_mitigation_applied"]) > 0.0:
			mitigation_rounds += 1
		if bool(sd["initiative_tiebreak"]):
			tiebreak_rounds += 1
		if bool(sd["atk_evaded"]) or bool(sd["def_evaded"]):
			evasion_triggers += 1

		if line_won:
			lines_won += 1

		var atk_short := str(GameData.LINE_SHORT_NAMES.get(atk_line, atk_line))
		var def_short := str(GameData.LINE_SHORT_NAMES.get(def_line, def_line))
		var counter_note := "Choque directo (sin contra)"
		if atk_mult > 1.05:
			counter_note = "¡Contra a favor! %s (+%d%%) supera a %s" % [atk_short, int(round((atk_mult - 1.0) * 100.0)), def_short]
		elif def_mult > 1.05:
			counter_note = "¡Contra enemiga! %s (+%d%%) frena tu %s" % [def_short, int(round((def_mult - 1.0) * 100.0)), atk_short]
		var dice_tags := PackedStringArray()
		dice_tags.append("2d6:%d (%+d%%) vs %d" % [int(sd["atk_dice_sum"]), int(round((float(sd["atk_dice_mult"]) - 1.0) * 100.0)), int(sd["def_dice_sum"])])
		if bool(sd["initiative_tiebreak"]):
			dice_tags.append("Desempate INI %d vs %d" % [int(sd["atk_initiative"]), int(sd["def_initiative"])])
		if bool(sd["atk_evaded"]):
			dice_tags.append("Esquiva propia (EVA %d%%)" % int(round(float(sd["atk_eva_pct"]) * 100.0)))
		if bool(sd["def_evaded"]):
			dice_tags.append("Esquiva rival (EVA %d%%)" % int(round(float(sd["def_eva_pct"]) * 100.0)))
		if float(sd["atk_mitigation_applied"]) > 0.0:
			dice_tags.append("Mitig. -%d%% vs Élite" % int(round(float(sd["atk_mitigation_applied"]) * 100.0)))

		var r_entry := {
			"round": round_idx + 1,
			"line": atk_line,
			"atk_line": atk_line,
			"def_line": def_line,
			"line_name": "R%d: %s vs %s" % [round_idx + 1, atk_short, def_short],
			"atk_line_name": atk_short,
			"def_line_name": def_short,
			"atk_troop_id": str(sd["atk_troop_id"]),
			"atk_troop_name": str(sd["atk_troop_name"]),
			"def_troop_id": str(sd["def_troop_id"]),
			"def_troop_name": str(sd["def_troop_name"]),
			"atk_units": atk_units.size(),
			"def_units": int(def_info["count"]),
			"atk_power": int(round(atk_eff)),
			"def_power": int(round(def_eff)),
			"atk_role": atk_role,
			"def_role": def_role,
			"atk_mult": atk_mult,
			"def_mult": def_mult,
			"atk_dice_sum": int(sd["atk_dice_sum"]),
			"atk_dice_mult": float(sd["atk_dice_mult"]),
			"def_dice_sum": int(sd["def_dice_sum"]),
			"def_dice_mult": float(sd["def_dice_mult"]),
			"atk_eva_pct": float(sd["atk_eva_pct"]),
			"def_eva_pct": float(sd["def_eva_pct"]),
			"atk_evaded": bool(sd["atk_evaded"]),
			"def_evaded": bool(sd["def_evaded"]),
			"initiative_tiebreak": bool(sd["initiative_tiebreak"]),
			"atk_mitigation_applied": float(sd["atk_mitigation_applied"]),
			"atk_round_casualty_mult": float(sd["atk_round_casualty_mult"]),
			"atk_cum_casualties": atk_cum_cas,
			"def_cum_casualties": def_cum_cas,
			"won": line_won,
			"counter_note": "%s · %s" % [counter_note, " · ".join(dice_tags)],
		}
		line_results.append(r_entry)
		tactical_4_rounds.append(r_entry)

	# Ronda 4 (Remate táctico / Élite) usando la 4ª tropa del plan del invocador vs la 4ª tropa de la IA rival
	var r4_atk_troop := invocator.get_round_troop_def(3, "front")
	var r4_def_role := "legendary" if int(garrison.get("legendary", 0)) > 0 else _line_default_role(def_order[0])
	var r4_def_troop := GameData.get_unit_def(str(def_ai_plan[3])) if def_ai_plan.size() >= 4 else GameData.get_unit_def(r4_def_role)
	if r4_def_troop.is_empty():
		r4_def_troop = GameData.get_unit_def(r4_def_role)
	var r4_base_atk := float(r4_atk_troop.get("combat_power", r4_atk_troop.get("power", 14))) * (1.0 + float(maxi(0, invocator.bond - 1)) * 0.03)
	var r4_base_def := float(r4_def_troop.get("combat_power", r4_def_troop.get("power", 14))) * def_multiplier
	var r4_sd := resolve_soft_dice_round(r4_atk_troop, r4_def_troop, r4_base_atk, r4_base_def, 1.0, 1.0, env_atk_mult, 4, rng, biome_id)
	var r4_atk_loss := maxf(0.0, clampf((float(r4_sd["def_eff"]) / maxf(1.0, float(r4_sd["atk_eff"]) + float(r4_sd["def_eff"]))) * 0.28, 0.03, 0.25) * float(r4_sd["atk_round_casualty_mult"]))
	var r4_def_loss := maxf(0.0, clampf((float(r4_sd["atk_eff"]) / maxf(1.0, float(r4_sd["atk_eff"]) + float(r4_sd["def_eff"]))) * 0.28, 0.03, 0.25) * float(r4_sd["def_round_casualty_mult"]))
	atk_cum_cas = minf(1.0, atk_cum_cas + r4_atk_loss)
	def_cum_cas = minf(1.0, def_cum_cas + r4_def_loss)
	var r4_tags := PackedStringArray()
	r4_tags.append("2d6:%d (%+d%%) vs %d" % [int(r4_sd["atk_dice_sum"]), int(round((float(r4_sd["atk_dice_mult"]) - 1.0) * 100.0)), int(r4_sd["def_dice_sum"])])
	if bool(r4_sd["initiative_tiebreak"]):
		r4_tags.append("Desempate INI %d vs %d" % [int(r4_sd["atk_initiative"]), int(r4_sd["def_initiative"])])
	if bool(r4_sd["atk_evaded"]):
		r4_tags.append("Esquiva propia (EVA %d%%)" % int(round(float(r4_sd["atk_eva_pct"]) * 100.0)))
	if bool(r4_sd["def_evaded"]):
		r4_tags.append("Esquiva rival (EVA %d%%)" % int(round(float(r4_sd["def_eva_pct"]) * 100.0)))
	if float(r4_sd["atk_mitigation_applied"]) > 0.0:
		r4_tags.append("Mitig. -%d%% vs Élite" % int(round(float(r4_sd["atk_mitigation_applied"]) * 100.0)))
	tactical_4_rounds.append({
		"round": 4,
		"line": "closing",
		"atk_line": str(r4_atk_troop.get("preferred_line", "any")),
		"def_line": str(r4_def_troop.get("preferred_line", def_order[0])),
		"line_name": "R4: %s vs %s" % [str(r4_atk_troop.get("name", "Remate")), str(r4_def_troop.get("name", "Defensa"))],
		"atk_line_name": str(r4_atk_troop.get("name", "Remate")),
		"def_line_name": str(r4_def_troop.get("name", "Defensa")),
		"atk_troop_id": str(r4_sd["atk_troop_id"]),
		"atk_troop_name": str(r4_sd["atk_troop_name"]),
		"def_troop_id": str(r4_sd["def_troop_id"]),
		"def_troop_name": str(r4_sd["def_troop_name"]),
		"atk_power": int(round(float(r4_sd["atk_eff"]))),
		"def_power": int(round(float(r4_sd["def_eff"]))),
		"atk_dice_sum": int(r4_sd["atk_dice_sum"]),
		"atk_dice_mult": float(r4_sd["atk_dice_mult"]),
		"def_dice_sum": int(r4_sd["def_dice_sum"]),
		"def_dice_mult": float(r4_sd["def_dice_mult"]),
		"atk_evaded": bool(r4_sd["atk_evaded"]),
		"def_evaded": bool(r4_sd["def_evaded"]),
		"initiative_tiebreak": bool(r4_sd["initiative_tiebreak"]),
		"atk_mitigation_applied": float(r4_sd["atk_mitigation_applied"]),
		"atk_round_casualty_mult": float(r4_sd["atk_round_casualty_mult"]),
		"atk_cum_casualties": atk_cum_cas,
		"def_cum_casualties": def_cum_cas,
		"won": bool(r4_sd["won"]),
		"counter_note": "Ronda de cierre (IA: %s) · %s" % [str(def_ai.get("posture", "Equilibrado")), " · ".join(r4_tags)],
	})

	var victory := total_atk > total_def and (lines_won >= 2 or total_atk >= total_def * 1.15)
	var ratio := total_def / maxf(1.0, total_atk)
	var base_casualty_ratio := clampf(ratio * (0.28 if victory else 0.55), 0.12, 0.72)
	# El clima también afecta al desgaste de tropas (clima adverso aumenta desgaste, favorable lo mitiga)
	var weather_casualty_delta := (-weather_mod * 0.50) if weather_mod < 0.0 else (-weather_mod * 0.40)
	# Colchón de mitigación/evasión acumulado de las rondas (siempre >= 0.0; nunca resucita tropas caídas)
	var avg_cas_mult := clampf(casualty_mult_accum / 3.0, 0.35, 1.0)
	var attacker_casualty_ratio := clampf((base_casualty_ratio + weather_casualty_delta) * avg_cas_mult, 0.06, 0.80)

	var fallen := invocator.apply_combat_casualties(attacker_casualty_ratio)

	# Desgaste a la guarnición defensora (incluso si el atacante pierde, debilita al defensor)
	var defender_damage_ratio := 1.0 if victory else clampf(total_atk / maxf(1.0, total_def) * 0.55, 0.15, 0.65)
	var spoils: Dictionary = {"food": 0, "stone": 0, "wood": 0, "essence": 0}

	if victory:
		var yields: Dictionary = region.get("yields", {})
		spoils = {
			"food": int(round(float(yields.get("food", 6)) * 0.7)),
			"stone": int(round(float(yields.get("stone", 6)) * 0.7)),
			"wood": int(round(float(yields.get("wood", 6)) * 0.7)),
			"essence": int(round(float(yields.get("essence", 6)) * 0.85)) + 6,
		}

	var pattern_alert := _build_clan_pattern_alert(cycle, region, victory, total_atk, total_def, line_results, false, 0.0, 0.0, 0, def_order, clean_weather, clean_tod)

	return {
		"cycle": cycle,
		"region_id": str(region["id"]),
		"region_name": region_name,
		"biome_id": biome_id,
		"biome_name": biome_name,
		"weather_id": clean_weather,
		"weather_name": weather_name,
		"time_of_day": clean_tod,
		"time_of_day_name": tod_name,
		"lunar_state": clean_lunar,
		"lunar_name": lunar_name,
		"eclipse_active": clean_lunar == LunarCycleSystem.STATE_ECLIPSE,
		"lunar_mod": lunar_mod,
		"env_amplification": amp,
		"terrain_mod": terrain_mod,
		"weather_mod": weather_mod,
		"weather_casualty_delta": weather_casualty_delta,
		"attacker_casualty_ratio": attacker_casualty_ratio,
		"previous_owner": str(region["owner"]),
		"defender_clan_id": str(region.get("clan_id", "neutral")),
		"defender_clan_name": str(GameData.OWNER_NAMES.get(str(region["owner"]), "Guarnición")),
		"defender_profile_id": str(def_ai.get("profile_id", "ash_necromancer")),
		"defender_ai_plan": def_ai,
		"attacker_clan_id": "clan_circulo_ceniza",
		"attack_order": atk_order,
		"defense_order": def_order,
		"victory": victory,
		"captured": false,
		"siege_banner_prev": 0.0,
		"siege_banner_progress": 0.0,
		"siege_banner_delta": GameData.SIEGE_BANNER_WIN_GAIN if victory else -GameData.SIEGE_BANNER_DEFENSE_LOSS,
		"siege_banner_extinguished": false,
		"siege_banner_reactivated": false,
		"lines_won": lines_won,
		"total_atk": int(round(total_atk)),
		"total_def": int(round(total_def)),
		"line_results": line_results,
		"round_results": line_results,
		"tactical_4_rounds": tactical_4_rounds,
		"rng_seed": used_seed,
		"soft_dice_meta": {
			"seed": used_seed,
			"max_swing_pct": int(round(SOFT_DICE_MAX_SWING * 100.0)),
			"mitigation_rounds": mitigation_rounds,
			"tiebreak_rounds": tiebreak_rounds,
			"evasion_triggers": evasion_triggers,
			"avg_casualty_mult": avg_cas_mult,
		},
		"atk_cum_casualties": atk_cum_cas,
		"def_cum_casualties": def_cum_cas,
		"fallen_creatures": fallen,
		"defender_damage_ratio": defender_damage_ratio,
		"spoils": spoils,
		"truce_applied": 0,
		"clan_alert_text": pattern_alert,
	}


static func refresh_clan_pattern_alert(report: Dictionary, region: Dictionary) -> String:
	var alert_txt := _build_clan_pattern_alert(
		int(report.get("cycle", 1)),
		region,
		bool(report.get("victory", false)),
		float(report.get("total_atk", 0)),
		float(report.get("total_def", 0)),
		report.get("line_results", []),
		bool(report.get("captured", false)),
		float(report.get("siege_banner_progress", 0.0)),
		float(report.get("siege_banner_delta", 0.0)),
		int(report.get("truce_applied", 0)),
		report.get("defense_order", []),
		str(report.get("weather_id", "cloudy")),
		str(report.get("time_of_day", "day"))
	)
	report["clan_alert_text"] = alert_txt
	return alert_txt


static func _resolve_round_attacker_troop(invocator: InvocatorSystem, atk_units: Array[Dictionary], round_idx: int, fallback_line: String) -> Dictionary:
	if not atk_units.is_empty():
		var d := GameData.get_unit_def(str(atk_units[0].get("archetype_id", "base")))
		if not d.is_empty():
			return d
	return invocator.get_round_troop_def(round_idx, fallback_line)


static func _dominant_attacker_role(units: Array[Dictionary], fallback_line: String) -> String:
	if units.is_empty():
		return _line_default_role(fallback_line)
	var counts: Dictionary = {}
	for u in units:
		var arch: Dictionary = GameData.get_unit_def(str(u["archetype_id"]))
		var r := str(arch.get("role", "base"))
		if r == "legendary":
			return "legendary"
		counts[r] = int(counts.get(r, 0)) + 1
	var best_role := _line_default_role(fallback_line)
	var best_count := -1
	for r in counts.keys():
		if int(counts[r]) > best_count:
			best_count = int(counts[r])
			best_role = str(r)
	return best_role


static func _defender_line_info(garrison: Dictionary, line: String, def_multiplier: float) -> Dictionary:
	var count := int(garrison.get(line, 0))
	var role := _line_default_role(line)
	var arch: Dictionary = GameData.CREATURE_ARCHETYPES[role]
	var power := float(count) * float(arch["power"])

	# La unidad legendaria de una guarnición refuerza el Frente
	var has_leg := (line == "front" and int(garrison.get("legendary", 0)) > 0)
	if has_leg:
		var leg_arch: Dictionary = GameData.CREATURE_ARCHETYPES["legendary"]
		power += float(int(garrison.get("legendary", 0))) * float(leg_arch["power"])
		power *= 1.15
		role = "legendary"

	return {
		"power": power * def_multiplier,
		"dominant_role": role,
		"count": count + (int(garrison.get("legendary", 0)) if has_leg else 0),
	}


static func _line_default_role(line: String) -> String:
	match line:
		"front":
			return "base"
		"ranged":
			return "ranged"
		"flank":
			return "flank"
		_:
			return "base"


static func _build_clan_pattern_alert(
	cycle: int,
	region: Dictionary,
	victory: bool,
	total_atk: float,
	total_def: float,
	line_results: Array,
	captured: bool = false,
	banner_progress: float = 0.0,
	banner_delta: float = 0.0,
	truce_applied: int = 0,
	def_order: Array = [],
	weather_id: String = "cloudy",
	time_of_day: String = "day"
) -> String:
	var garrison: Dictionary = region["garrison"]
	var front_n := int(garrison.get("front", 0))
	var ranged_n := int(garrison.get("ranged", 0))
	var flank_n := int(garrison.get("flank", 0))
	var leg_n := int(garrison.get("legendary", 0))
	var biome_lbl := GameData.get_biome_display_name(str(region.get("biome", "plains")))
	var weather_lbl := str(GameData.WEATHER_NAMES.get(weather_id, "Nublado"))
	var tod_lbl := str(GameData.TIME_OF_DAY_NAMES.get(time_of_day, "Día"))

	var order_names := PackedStringArray()
	for i in range(def_order.size()):
		order_names.append("R%d %s" % [i + 1, str(GameData.LINE_SHORT_NAMES.get(str(def_order[i]), str(def_order[i])))])
	var first_def := str(def_order[0]) if not def_order.is_empty() else "front"

	var recommendation := "Abre Ronda 1 con DISTANCIA para romper su Frente"
	if first_def == "ranged":
		recommendation = "Abre Ronda 1 con FLANCO (rápidas) para arrollar su Distancia"
	elif first_def == "flank":
		recommendation = "Abre Ronda 1 con FRENTE (básicas) para frenar sus rápidas de Flanco"

	var outcome_tag := "CONQUISTADA AL 100%" if captured else (
		"ASEDIO +%d%% (Bandera %d%%)" % [int(round(absf(banner_delta))), int(round(banner_progress))]
		if victory
		else "RECHAZADO (Bandera %d%% · %d%%)" % [int(round(banner_progress)), int(round(banner_delta))]
	)
	var line_summary := PackedStringArray()
	for lr in line_results:
		line_summary.append("%s (%d vs %d)" % [
			str(lr["line_name"]),
			int(lr["atk_power"]),
			int(lr["def_power"]),
		])

	var footer_line := (
		"Tregua corta de captura activa: %d ciclos." % truce_applied
		if truce_applied > 0
		else "Carrera de Banderas abierta: %d%%/100%% (sin tregua hasta captura)." % int(round(banner_progress))
	)
	var order_str := (" | Orden defensivo: %s" % " -> ".join(order_names)) if not order_names.is_empty() else ""
	return (
		"[ALERTA DE PATRÓN · CICLO %d] %s (%s)\n" % [cycle, str(region["name"]), outcome_tag]
		+ "Entorno del choque: %s · %s · %s\n" % [biome_lbl, weather_lbl, tod_lbl]
		+ "Guarnición: Frente %d | Distancia %d | Flanco %d%s | Fortif. Nv.%d%s\n" % [
			front_n,
			ranged_n,
			flank_n,
			(" | Legendaria %d" % leg_n) if leg_n > 0 else "",
			int(region.get("fortification", 0)),
			order_str,
		]
		+ "Rondas (%d ATK vs %d DEF): %s\n" % [int(round(total_atk)), int(round(total_def)), " · ".join(line_summary)]
		+ "Contra sugerida al clan: %s.\n" % recommendation
		+ footer_line
	)
