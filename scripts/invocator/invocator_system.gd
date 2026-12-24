class_name InvocatorSystem
extends RefCounted
## Lógica del Invocador: Maná, Esencia, Vínculo, Afinidad secundaria,
## invocación de criaturas y gestión de la formación por líneas tácticas.

var invocator_name: String = "Kaelen, Tejedor de Ceniza"
var profile_id: String = "ash_necromancer"
var mana: int = 75
var max_mana: int = 100
var essence: int = 30
var bond: int = 4
var max_bond: int = 8
var action_points: int = GameData.MAX_ACTION_POINTS_PER_CYCLE
var max_action_points: int = GameData.MAX_ACTION_POINTS_PER_CYCLE
var secondary_affinity: String = "ash"
var attack_round_order: Array[String] = ["front", "ranged", "flank"]
var round_troop_plan: Array[String] = [
	"osario_de_hueso",
	"espirales_de_umbria",
	"espectros_de_paso",
	"senor_del_sudario",
]

# Lista de criaturas invocadas:
# { "uid": int, "archetype_id": String, "line": String, "hp_ratio": float }
var summons: Array[Dictionary] = []
var _next_uid: int = 1


func reset_defaults() -> void:
	invocator_name = "Kaelen, Tejedor de Ceniza"
	profile_id = "ash_necromancer"
	mana = 75
	max_mana = 100 + int(get_profile().get("max_mana_bonus", 0))
	essence = 30
	bond = 4
	max_bond = 8
	max_action_points = GameData.MAX_ACTION_POINTS_PER_CYCLE
	action_points = max_action_points
	secondary_affinity = "ash"
	attack_round_order = ["front", "ranged", "flank"]
	round_troop_plan = _default_round_troop_plan()
	summons.clear()
	_next_uid = 1

	# Escuadra inicial equilibrada para poder probar un asalto desde el ciclo 1
	_add_free_creature("base", "front")
	_add_free_creature("base", "front")
	_add_free_creature("ranged", "ranged")
	_add_free_creature("flank", "flank")


func _add_free_creature(archetype_id: String, line: String) -> void:
	summons.append({
		"uid": _next_uid,
		"archetype_id": archetype_id,
		"line": line,
		"hp_ratio": 1.0,
	})
	_next_uid += 1


func get_profile() -> Dictionary:
	return GameData.INVOCATOR_PROFILES.get(profile_id, GameData.INVOCATOR_PROFILES["ash_necromancer"])


func set_profile(new_profile_id: String) -> Dictionary:
	if not GameData.INVOCATOR_PROFILES.has(new_profile_id):
		return {"ok": false, "reason": "Arquetipo de Invocador desconocido."}
	var changed := (profile_id != new_profile_id)
	profile_id = new_profile_id
	var prof := get_profile()
	max_mana = 100 + int(prof.get("max_mana_bonus", 0))
	mana = mini(max_mana, mana)
	if changed:
		round_troop_plan = _default_round_troop_plan()
	return {"ok": true, "profile": prof}


func has_ap(cost: int = 1) -> bool:
	return action_points >= cost


func spend_ap(cost: int = 1) -> bool:
	if action_points < cost:
		return false
	action_points -= cost
	return true


func set_attack_round_order(order: Array) -> bool:
	var cleaned: Array[String] = []
	for item in order:
		var s := str(item)
		if GameData.LINES.has(s) and not cleaned.has(s):
			cleaned.append(s)
	if cleaned.size() != 3:
		return false
	attack_round_order = cleaned
	return true


func set_first_round_line(first_line: String) -> bool:
	if not GameData.LINES.has(first_line):
		return false
	var next_order: Array[String] = [first_line]
	for ln in attack_round_order:
		if ln != first_line:
			next_order.append(ln)
	for ln in GameData.LINES:
		if not next_order.has(ln):
			next_order.append(ln)
	attack_round_order = next_order
	return true


func get_attack_order_label() -> String:
	var parts := PackedStringArray()
	for i in range(attack_round_order.size()):
		parts.append("R%d %s" % [i + 1, str(GameData.LINE_SHORT_NAMES.get(attack_round_order[i], attack_round_order[i]))])
	return " -> ".join(parts)


func _default_round_troop_plan() -> Array[String]:
	if profile_id == "ash_necromancer":
		return ["osario_de_hueso", "espirales_de_umbria", "espectros_de_paso", "senor_del_sudario"]
	if profile_id == "briar_druid":
		return ["oso_de_corteza", "espinas_de_brezo", "acechadores_de_maleza", "coloso_del_bosque"]
	if profile_id == "basalt_alchemist":
		return ["destilado_viviente", "escupidores_de_azufre", "saboteadores_de_vial", "quimera_de_mercurio"]
	if profile_id == "forge_engineer":
		return ["bastion_mecanico", "balista_de_laton", "rotores_de_asalto", "titan_de_vapor"]
	if profile_id == "dawn_celestial":
		return ["serafin_de_luz", "lanzas_de_prisma", "centellas_aladas", "solaris_del_cenit"]
	if profile_id == "abyss_damned":
		return ["fauces_de_ceniza", "brasa_errante", "acechadores_de_fosa", "leviatan_del_abismo"]
	return ["base", "ranged", "flank", "legendary"]


func set_round_troop_plan(plan: Array) -> bool:
	var cleaned: Array[String] = []
	for item in plan:
		var tid := GameData.normalize_unit_id(str(item))
		if not GameData.get_unit_def(tid).is_empty():
			cleaned.append(tid)
	if cleaned.size() != 4:
		return false
	round_troop_plan = cleaned
	return true


func set_round_troop_slot(round_index: int, troop_id: String) -> bool:
	if round_index < 0 or round_index >= 4:
		return false
	var cid := GameData.normalize_unit_id(troop_id)
	if GameData.get_unit_def(cid).is_empty():
		return false
	if round_troop_plan.size() != 4:
		round_troop_plan = _default_round_troop_plan()
	round_troop_plan[round_index] = cid
	return true


func get_round_troop_def(round_index: int, fallback_line: String = "front") -> Dictionary:
	if round_index >= 0 and round_index < round_troop_plan.size():
		var d := GameData.get_unit_def(round_troop_plan[round_index])
		if not d.is_empty():
			return d
	var fallback_id := "base"
	if fallback_line == "ranged":
		fallback_id = "ranged"
	elif fallback_line == "flank":
		fallback_id = "flank"
	return GameData.get_unit_def(fallback_id)


func get_effective_summon_costs(archetype_id: String) -> Dictionary:
	var arch: Dictionary = GameData.get_unit_def(archetype_id)
	var role := str(arch.get("role", "base"))
	var prof := get_profile()
	var m_mults: Dictionary = prof.get("mana_cost_mult_by_role", {})
	var e_mults: Dictionary = prof.get("essence_cost_mult_by_role", {})
	var mana_cost := maxi(1, int(round(float(arch.get("mana_cost", 15)) * float(m_mults.get(role, 1.0)))))
	var ess_raw := int(arch.get("essence_cost", 0))
	var essence_cost := 0 if ess_raw <= 0 else maxi(1, int(round(float(ess_raw) * float(e_mults.get(role, 1.0)))))
	return {
		"mana_cost": mana_cost,
		"essence_cost": essence_cost,
		"food_slots": int(arch.get("food_slots", 1)),
		"bond_req": int(arch.get("bond_req", 1)),
	}


func get_used_food_slots() -> int:
	var total := 0
	for unit in summons:
		var arch: Dictionary = GameData.get_unit_def(str(unit["archetype_id"]))
		total += int(arch.get("food_slots", 1))
	return total


func can_summon(archetype_id: String, food_cap: int) -> Dictionary:
	if GameData.get_unit_def(archetype_id).is_empty():
		return {"ok": false, "reason": "Arquetipo desconocido."}

	var costs := get_effective_summon_costs(archetype_id)
	var mana_cost := int(costs["mana_cost"])
	var essence_cost := int(costs["essence_cost"])
	var food_slots := int(costs["food_slots"])
	var bond_req := int(costs["bond_req"])

	if bond < bond_req:
		return {"ok": false, "reason": "Requiere Vínculo %d (actual: %d)." % [bond_req, bond]}
	if mana < mana_cost:
		return {"ok": false, "reason": "Maná insuficiente (%d/%d)." % [mana, mana_cost]}
	if essence < essence_cost:
		return {"ok": false, "reason": "Esencia insuficiente (%d/%d)." % [essence, essence_cost]}
	var used := get_used_food_slots()
	if used > food_cap:
		return {
			"ok": false,
			"reason": "Sobrecarga de Alimento (%d/%d): nuevas invocaciones bloqueadas hasta recuperar regiones de Alimento o Granero." % [used, food_cap],
		}
	if used + food_slots > food_cap:
		return {
			"ok": false,
			"reason": "Límite de Alimento del clan alcanzado (%d/%d). Sube el Granero o asegura regiones de Alimento." % [used, food_cap],
		}

	return {"ok": true, "reason": ""}


func summon_creature(archetype_id: String, food_cap: int, preferred_line: String = "") -> Dictionary:
	var check := can_summon(archetype_id, food_cap)
	if not bool(check["ok"]):
		return check

	var arch: Dictionary = GameData.get_unit_def(archetype_id)
	var costs := get_effective_summon_costs(archetype_id)
	mana -= int(costs["mana_cost"])
	essence -= int(costs["essence_cost"])

	var target_line := preferred_line
	if target_line == "" or not GameData.LINES.has(target_line):
		target_line = str(arch["preferred_line"])
		if target_line == "any":
			target_line = "front"

	var unit := {
		"uid": _next_uid,
		"archetype_id": archetype_id,
		"line": target_line,
		"hp_ratio": 1.0,
	}
	_next_uid += 1
	summons.append(unit)
	return {"ok": true, "unit": unit, "reason": "Invocado: %s en %s." % [arch["name"], GameData.LINE_SHORT_NAMES[target_line]]}


func assign_line(uid: int, new_line: String) -> bool:
	if not GameData.LINES.has(new_line):
		return false
	for unit in summons:
		if int(unit["uid"]) == uid:
			unit["line"] = new_line
			return true
	return false


func dismiss_creature(uid: int) -> Dictionary:
	for i in range(summons.size()):
		if int(summons[i]["uid"]) == uid:
			var removed: Dictionary = summons[i]
			summons.remove_at(i)
			var arch: Dictionary = GameData.get_unit_def(str(removed["archetype_id"]))
			var mana_refund := int(round(float(arch.get("mana_cost", 0)) * 0.4))
			mana = mini(max_mana, mana + mana_refund)
			return {"ok": true, "refund_mana": mana_refund, "name": str(arch.get("name", "Criatura"))}
	return {"ok": false}


func set_affinity(affinity_id: String) -> bool:
	if not GameData.AFFINITIES.has(affinity_id):
		return false
	secondary_affinity = affinity_id
	return true


func get_units_in_line(line: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for unit in summons:
		if str(unit["line"]) == line:
			out.append(unit)
	return out


func get_line_base_power(line: String, relic_bonus: float = 0.0) -> float:
	var units := get_units_in_line(line)
	if units.is_empty():
		return 0.0

	var sum := 0.0
	var has_legendary := false
	for unit in units:
		var arch: Dictionary = GameData.get_unit_def(str(unit["archetype_id"]))
		var unit_pwr := float(arch.get("combat_power", arch.get("power", 10)))
		var p := unit_pwr * clampf(float(unit.get("hp_ratio", 1.0)), 0.25, 1.0)
		var pref := str(arch.get("preferred_line", "any"))
		if pref != "any" and pref != line:
			p *= GameData.OFF_LINE_PENALTY
		if str(arch.get("role", "")) == "legendary":
			has_legendary = true
		sum += p

	# Aura rompelíneas de la criatura Legendaria (+20% a toda su línea)
	if has_legendary:
		sum *= 1.20

	# Bono por afinidad secundaria y por arquetipo de Invocador
	var aff: Dictionary = GameData.AFFINITIES.get(secondary_affinity, {})
	if str(aff.get("line_bonus", "")) == line:
		sum *= float(aff.get("multiplier", 1.0))

	var prof := get_profile()
	var line_bonuses: Dictionary = prof.get("line_bonuses", {})
	var prof_line_bonus := float(line_bonuses.get(line, 0.0))
	if prof_line_bonus > 0.0:
		sum *= 1.0 + prof_line_bonus

	# Bono ligero por nivel de Vínculo (+3% por punto sobre 1) y reliquias activas (escaladas por arquetipo)
	sum *= 1.0 + float(maxi(0, bond - 1)) * 0.03
	var eff_relic_bonus := relic_bonus * float(prof.get("relic_power_mult", 1.0))
	if eff_relic_bonus > 0.0:
		sum *= 1.0 + eff_relic_bonus
	return sum


func get_total_formation_power(relic_bonus: float = 0.0) -> int:
	var total := 0.0
	for line in GameData.LINES:
		total += get_line_base_power(line, relic_bonus)
	return int(round(total))


func apply_combat_casualties(casualty_ratio: float) -> Array[String]:
	## Aplica desgaste/bajas proporcionales tras un combate asíncrono.
	## Devuelve los nombres de las criaturas caídas.
	var fallen: Array[String] = []
	var survivors: Array[Dictionary] = []
	var prof := get_profile()
	var cas_red := float(prof.get("casualty_reduction", 0.0))
	var ratio := clampf(casualty_ratio * (1.0 - cas_red), 0.0, 0.85)

	for unit in summons:
		var arch: Dictionary = GameData.get_unit_def(str(unit["archetype_id"]))
		var role := str(arch.get("role", "base"))
		# Las legendarias resisten mejor el desgaste que las unidades base
		var effective_dmg := ratio * (0.65 if role == "legendary" else 1.0)
		var new_hp := float(unit.get("hp_ratio", 1.0)) - effective_dmg
		if new_hp <= 0.18:
			fallen.append(str(arch.get("name", "Criatura")))
		else:
			unit["hp_ratio"] = clampf(new_hp, 0.25, 1.0)
			survivors.append(unit)

	summons = survivors
	# Rasgo Cosecha de Ceniza (Nigromante): recupera Esencia por cada criatura caída
	var ess_per_fallen := int(prof.get("essence_per_fallen", 0))
	if ess_per_fallen > 0 and not fallen.is_empty():
		essence += fallen.size() * ess_per_fallen
	return fallen


func advance_cycle(essence_income: int, bastion_level: int, food_cap: int = 999) -> Dictionary:
	## Regenera Maná, suma Esencia y actualiza techo de Vínculo.
	## Si las invocaciones exceden el límite de Alimento, bloquea la curación y aplica desgaste gradual
	## (nunca destruye todas las criaturas de golpe; como máximo cae 1 criatura debilitada por ciclo).
	var prof := get_profile()
	max_bond = 6 + bastion_level
	max_mana = 100 + int(prof.get("max_mana_bonus", 0))
	var mana_regen := 35 + bond * 3 + int(prof.get("mana_regen_bonus", 0))
	var extra_ess := int(prof.get("essence_regen_bonus", 0))
	var prev_mana := mana
	mana = mini(max_mana, mana + mana_regen)
	essence += essence_income + extra_ess
	action_points = max_action_points

	var used := get_used_food_slots()
	var excess := maxi(0, used - food_cap)
	var starved: Array[String] = []
	var attrition_pct := 0

	if excess > 0 and not summons.is_empty():
		var attrition := clampf(
			GameData.FOOD_OVERLOAD_BASE_ATTRITION + float(excess - 1) * GameData.FOOD_OVERLOAD_EXTRA_PER_SLOT,
			GameData.FOOD_OVERLOAD_BASE_ATTRITION,
			GameData.FOOD_OVERLOAD_MAX_ATTRITION
		)
		attrition_pct = int(round(attrition * 100.0))
		var survivors: Array[Dictionary] = []
		var dispersed_this_cycle := false
		for unit in summons:
			var new_hp := float(unit.get("hp_ratio", 1.0)) - attrition
			if new_hp <= 0.15 and not dispersed_this_cycle:
				var arch: Dictionary = GameData.get_unit_def(str(unit["archetype_id"]))
				starved.append(str(arch.get("name", "Criatura")))
				dispersed_this_cycle = true
			else:
				unit["hp_ratio"] = clampf(new_hp, 0.20, 1.0)
				survivors.append(unit)
		summons = survivors
	else:
		for unit in summons:
			unit["hp_ratio"] = minf(1.0, float(unit.get("hp_ratio", 1.0)) + 0.35)

	return {
		"mana_gained": mana - prev_mana,
		"essence_gained": essence_income,
		"ap_refilled": action_points,
		"food_overload": excess > 0,
		"excess_slots": excess,
		"attrition_pct": attrition_pct,
		"starved_creatures": starved,
	}


func to_dict() -> Dictionary:
	return {
		"invocator_name": invocator_name,
		"profile_id": profile_id,
		"mana": mana,
		"max_mana": max_mana,
		"essence": essence,
		"bond": bond,
		"max_bond": max_bond,
		"action_points": action_points,
		"max_action_points": max_action_points,
		"secondary_affinity": secondary_affinity,
		"attack_round_order": attack_round_order.duplicate(),
		"round_troop_plan": round_troop_plan.duplicate(),
		"summons": summons.duplicate(true),
		"next_uid": _next_uid,
	}


func from_dict(data: Dictionary) -> void:
	invocator_name = str(data.get("invocator_name", "Kaelen, Tejedor de Ceniza"))
	profile_id = str(data.get("profile_id", "ash_necromancer"))
	if not GameData.INVOCATOR_PROFILES.has(profile_id):
		profile_id = "ash_necromancer"
	mana = int(data.get("mana", 75))
	max_mana = int(data.get("max_mana", 100 + int(get_profile().get("max_mana_bonus", 0))))
	essence = int(data.get("essence", 30))
	bond = int(data.get("bond", 4))
	max_bond = int(data.get("max_bond", 8))
	max_action_points = int(data.get("max_action_points", GameData.MAX_ACTION_POINTS_PER_CYCLE))
	action_points = clampi(int(data.get("action_points", max_action_points)), 0, max_action_points)
	secondary_affinity = str(data.get("secondary_affinity", "ash"))
	var raw_order: Variant = data.get("attack_round_order", [])
	if raw_order is Array and set_attack_round_order(raw_order as Array):
		pass
	else:
		attack_round_order = ["front", "ranged", "flank"]
	var raw_plan: Variant = data.get("round_troop_plan", [])
	if raw_plan is Array and set_round_troop_plan(raw_plan as Array):
		pass
	else:
		round_troop_plan = _default_round_troop_plan()
	_next_uid = int(data.get("next_uid", 1))
	summons.clear()
	var raw_summons: Array = data.get("summons", [])
	for item in raw_summons:
		if item is Dictionary:
			var item_dict: Dictionary = (item as Dictionary).duplicate(true)
			item_dict["archetype_id"] = GameData.normalize_unit_id(str(item_dict.get("archetype_id", "base")))
			summons.append(item_dict)
