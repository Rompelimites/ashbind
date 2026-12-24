extends Node
## Estado global del juego (Autoload: GameState).
## Orquesta InvocatorSystem, IncursionSystem, RitualSystem, MapSystem, ClanSystem,
## TradeSystem, ForumSeasonSystem y CombatResolver, manteniendo toda la lógica
## separada de la UI y lista para sincronización por temporadas.

signal state_changed
signal combat_resolved(report: Dictionary)
signal cycle_advanced(summary: Dictionary)
signal notification_posted(message: String, severity: String)
signal sync_updated(info: Dictionary)
signal siege_banner_updated(event: Dictionary)
signal reinforcement_updated(event: Dictionary)
signal marches_updated
signal production_queue_updated

const SAVE_PATH := "user://nexus_of_ash_save.json"
const SAVE_VERSION := 4

var season: int = 1
var cycle: int = 1
var selected_region_id: String = "bastion_ceniza"
var invocator_origin_region_id: String = GameData.SANCTUARY_REGION_ID
var current_weather: String = "cloudy"
var current_time_of_day: String = "day"

var invocator: InvocatorSystem = InvocatorSystem.new()
var incursions: IncursionSystem = IncursionSystem.new()
var rituals: RitualSystem = RitualSystem.new()
var map: MapSystem = MapSystem.new()
var marches: MarchSystem = MarchSystem.new()
var production_queue: ProductionQueueSystem = ProductionQueueSystem.new()
var lunar: LunarCycleSystem = LunarCycleSystem.new()
var era_events: EraEventSystem = EraEventSystem.new()
var clan: ClanSystem = ClanSystem.new()
var governance: ClanGovernanceSystem = ClanGovernanceSystem.new()
var trade: TradeSystem = TradeSystem.new()
var forum: ForumSeasonSystem = ForumSeasonSystem.new()
var sync_adapter: SeasonSyncAdapter = SeasonSyncAdapter.new()

var reports: Array[Dictionary] = []
var chronicles: Array[String] = []
var _resolving_cycle: bool = false

# Sesión multijugador (hasta 3+ jugadores humanos + IA) y ajustes en caliente restringidos a Host
var human_sessions: Dictionary = {} # player_id -> { "player_id", "name", "clan_id", "connected", "invocator": Dictionary }
var active_human_id: String = ""
var host_player_id: String = ""
var host_debug_enabled: bool = false
var clan_founding_unlocked_override: bool = false
var autosave_on_combat: bool = true
var autosave_count: int = 0
var _march_tick_accum: float = 0.0


func _ready() -> void:
	if not load_game():
		reset_game(false)


func _process(delta: float) -> void:
	if marches.active_marches.is_empty() and production_queue.queue_jobs.is_empty():
		_march_tick_accum = 0.0
		return
	_march_tick_accum += delta
	if _march_tick_accum >= 1.0:
		_march_tick_accum = 0.0
		if not marches.active_marches.is_empty():
			process_realtime_marches()
		if not production_queue.queue_jobs.is_empty():
			process_production_queue()


func reset_game(emit_notice: bool = true) -> void:
	season = 1
	cycle = 1
	current_weather = "cloudy"
	current_time_of_day = "day"
	invocator.reset_defaults()
	incursions.reset_defaults()
	rituals.reset_defaults()
	map.reset_defaults()
	marches.reset()
	production_queue.reset()
	lunar.reset_defaults()
	era_events.reset_defaults()
	clan.reset_defaults()
	governance.reset_defaults()
	trade.reset_defaults()
	forum.reset_defaults(season)
	selected_region_id = GameData.INITIAL_CLAN_BASE_REGION_ID
	invocator_origin_region_id = GameData.SANCTUARY_REGION_ID
	reports.clear()
	chronicles.clear()
	human_sessions.clear()
	active_human_id = ""
	host_player_id = forum.player_id
	host_debug_enabled = false
	clan_founding_unlocked_override = false
	autosave_count = 0
	GameData.clear_runtime_overrides()
	_resolving_cycle = false
	_add_chronicle("Temporada %d iniciada en Zora. Base del Clan establecida en Bastión de Ceniza." % season)
	_add_chronicle("3 rutas espejo activas (2 Carretas · 1 Barco). Puente de Caravana está en disputa.")
	sync_adapter.reset_sim_server(export_season_snapshot())
	if emit_notice:
		notification_posted.emit("Partida reiniciada al Ciclo 1.", "info")
	sync_updated.emit(get_sync_status_info())
	state_changed.emit()


func select_region(region_id: String) -> void:
	if map.get_region(region_id).is_empty():
		return
	selected_region_id = region_id
	state_changed.emit()


func toggle_fog_of_war() -> bool:
	## Activa o desactiva visualmente la niebla del mapa sin borrar el progreso real de exploración.
	map.fog_visual_enabled = not map.fog_visual_enabled
	var msg := "Niebla del mapa ACTIVADA (tecla º para alternar)." if map.fog_visual_enabled else "Niebla del mapa DESACTIVADA (vista completa · pulsa º para reactivar)."
	notification_posted.emit(msg, "info")
	state_changed.emit()
	return map.fog_visual_enabled


func get_lunar_status(profile_id: String = "") -> Dictionary:
	var pid := profile_id if profile_id != "" else invocator.profile_id
	return lunar.get_status_dict(pid)


func get_current_environment() -> Dictionary:
	## Devuelve ÚNICAMENTE el clima, la franja (Día/Noche) y la fase multi-luna del ciclo actual (sin pronósticos futuros).
	var w_id := current_weather if GameData.WEATHER_NAMES.has(current_weather) else "cloudy"
	var tod_id := lunar.get_effective_time_of_day()
	current_time_of_day = tod_id
	var l_st := lunar.get_effective_state()
	var l_mod := GameData.get_lunar_affinity_mod(invocator.profile_id, tod_id, l_st)
	return {
		"weather_id": w_id,
		"weather_name": str(GameData.WEATHER_NAMES[w_id]),
		"time_of_day": tod_id,
		"time_of_day_name": str(GameData.TIME_OF_DAY_NAMES[tod_id]),
		"invocator_weather_mod": GameData.get_weather_affinity_mod(invocator.profile_id, w_id),
		"lunar_state": l_st,
		"lunar_name": lunar.get_state_display_name(),
		"eclipse_active": lunar.is_eclipse_active(),
		"convergence_active": lunar.is_convergence_active(),
		"env_amplification": lunar.get_env_amplification(),
		"invocator_lunar_mod": l_mod,
		"host_lunar_override": lunar.host_override_state,
	}


func get_summon_limit() -> int:
	return clan.get_summon_limit(map, int(invocator.get_profile().get("food_cap_bonus", 0)))


func get_summon_limit_breakdown() -> Dictionary:
	return clan.get_summon_limit_breakdown(map, int(invocator.get_profile().get("food_cap_bonus", 0)))


func get_total_formation_power() -> int:
	return invocator.get_total_formation_power(incursions.get_total_relic_combat_bonus())


func get_region_power(region: Dictionary) -> int:
	var prof := invocator.get_profile()
	var era_mods := era_events.get_modifiers()
	return map.get_region_garrison_power(
		region,
		int(clan.buildings.get("bastion", 1)),
		rituals.get_player_defense_bonus() + float(prof.get("player_def_bonus", 0.0)),
		rituals.get_enemy_defense_penalty(),
		float(era_mods.get("enemy_def_bonus", 0.0))
	)


func set_invocator_profile(profile_id: String) -> Dictionary:
	var res := invocator.set_profile(profile_id)
	if bool(res["ok"]):
		var prof: Dictionary = res["profile"]
		forum.record_action("set_invocator_profile", {"profile_id": profile_id}, cycle)
		_add_chronicle("Arquetipo del Invocador cambiado a %s (%s)." % [str(prof["name"]), str(prof["trait_name"])])
		notification_posted.emit("Arquetipo activo: %s." % str(prof["name"]), "info")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func trigger_era_event(event_id: String) -> Dictionary:
	## Permite disparar un evento de era específico (útil en pruebas o eventos de servidor).
	var res := era_events.trigger_event(event_id, cycle, map)
	if bool(res.get("ok", false)):
		var log_entry: Dictionary = res["log"]
		_add_chronicle(str(log_entry["summary"]))
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": str(log_entry["severity"]),
			"kind": "era_event",
			"route_name": "Evento de Era",
			"region_name": str(log_entry.get("affected_region", "Zora")),
			"summary": str(log_entry["summary"]),
		})
		notification_posted.emit(str(log_entry["summary"]), str(log_entry["severity"]))
		state_changed.emit()
	return res


func summon_creature(archetype_id: String, preferred_line: String = "") -> Dictionary:
	var limit := get_summon_limit()
	var res := invocator.summon_creature(archetype_id, limit, preferred_line)
	if bool(res["ok"]):
		forum.record_action("summon", {"archetype": archetype_id}, cycle)
		_add_chronicle("Invocación: %s" % str(res["reason"]))
		notification_posted.emit(str(res["reason"]), "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func assign_creature_line(uid: int, new_line: String) -> bool:
	var ok := invocator.assign_line(uid, new_line)
	if ok:
		forum.record_action("assign_line", {"uid": uid, "line": new_line}, cycle)
		state_changed.emit()
	return ok


func dismiss_creature(uid: int) -> Dictionary:
	var res := invocator.dismiss_creature(uid)
	if bool(res.get("ok", false)):
		forum.record_action("dismiss", {"uid": uid}, cycle)
		notification_posted.emit("Disuelta %s (+%d Maná recuperado)." % [str(res["name"]), int(res["refund_mana"])], "info")
		state_changed.emit()
	return res


func set_affinity(affinity_id: String) -> void:
	if invocator.set_affinity(affinity_id):
		var aff: Dictionary = GameData.AFFINITIES[affinity_id]
		forum.record_action("set_affinity", {"affinity": affinity_id}, cycle)
		notification_posted.emit("Afinidad ajustada a %s." % str(aff["name"]), "info")
		state_changed.emit()


func set_attack_round_order(order: Array) -> bool:
	if not invocator.set_attack_round_order(order):
		return false
	forum.record_action("set_attack_order", {"order": invocator.attack_round_order.duplicate()}, cycle)
	notification_posted.emit("Orden de ataque por rondas: %s." % invocator.get_attack_order_label(), "info")
	state_changed.emit()
	return true


func launch_incursion(incursion_id: String) -> Dictionary:
	if not invocator.has_ap(GameData.AP_COST_INCURSION):
		var ap_msg := "Turnos (AP) insuficientes para incursionar (%d/%d AP). Avanza el ciclo para recargar." % [
			invocator.action_points,
			invocator.max_action_points,
		]
		notification_posted.emit(ap_msg, "warning")
		return {"ok": false, "reason": ap_msg}

	var res := incursions.launch_incursion(incursion_id, invocator)
	if bool(res["ok"]):
		invocator.spend_ap(GameData.AP_COST_INCURSION)
		forum.record_action("launch_incursion", {"incursion_id": incursion_id, "ap_cost": GameData.AP_COST_INCURSION}, cycle)
		_add_chronicle("INCURSIÓN (-%d AP): %s" % [GameData.AP_COST_INCURSION, str(res["reason"])])
		notification_posted.emit(str(res["reason"]), "info")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func activate_ritual(ritual_id: String) -> Dictionary:
	var res := rituals.activate(ritual_id, invocator, clan)
	if bool(res["ok"]):
		forum.record_action("activate_ritual", {"ritual_id": ritual_id}, cycle)
		_add_chronicle(str(res["reason"]))
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "success",
			"kind": "ritual_activated",
			"route_name": "Alta Magia",
			"region_name": "Zora",
			"summary": str(res["reason"]),
		})
		notification_posted.emit("Ritual %s activo (%d ciclos)." % [str(res["name"]), int(res["duration"])], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func post_forum_thread(category: String, title: String, body: String, pinned: bool = false, tags: Array = []) -> Dictionary:
	var mem := governance.get_member()
	var role := str(mem["role"])
	var allow_pin := pinned and governance.can_pin_forum()
	var res := forum.create_thread(
		category,
		title,
		body,
		str(mem["name"]),
		cycle,
		allow_pin,
		true,
		role,
		tags,
		ForumSeasonSystem.THREAD_SYNC_DRAFT
	)
	if bool(res["ok"]):
		_add_chronicle("FORO DEL CLAN [%s · Borrador local]: %s" % [str(GameData.FORUM_CATEGORIES.get(category, category)), title.strip_edges()])
		notification_posted.emit("Borrador local publicado en el Foro (sincroniza para compartirlo en temporada).", "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func publish_latest_combat_alert_to_forum() -> Dictionary:
	if reports.is_empty():
		var msg := "No hay reportes de combate para publicar en el foro."
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}
	var latest: Dictionary = reports[0]
	var title := "Alerta táctica · %s (Ciclo %d)" % [str(latest["region_name"]), int(latest["cycle"])]
	return post_forum_thread("combat", title, str(latest.get("clan_alert_text", "")), false, ["Alerta", "Combate"])


func toggle_forum_pin(thread_id: String) -> Dictionary:
	if not governance.can_pin_forum():
		var msg := "Permiso insuficiente: solo Líder u Oficial pueden fijar hilos del foro."
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}
	var res := forum.toggle_pin(thread_id, cycle)
	if bool(res["ok"]):
		state_changed.emit()
	return res


func reply_forum_thread(thread_id: String, body: String) -> Dictionary:
	var mem := governance.get_member()
	var res := forum.add_reply(thread_id, body, str(mem["name"]), cycle, str(mem["role"]))
	if bool(res["ok"]):
		notification_posted.emit("Respuesta añadida al hilo del clan.", "info")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


# ---------------------------------------------------------------------------
# Gobernanza, permisos, propuestas por consenso e incorporación dinámica
# ---------------------------------------------------------------------------
func set_active_clan_member(player_id: String) -> bool:
	if not governance.set_active_player(player_id):
		return false
	var mem := governance.get_member()
	forum.player_id = str(mem["id"])
	notification_posted.emit("Actuando como %s [%s]." % [str(mem["name"]), governance.get_role_label(str(mem["role"]))], "info")
	state_changed.emit()
	return true


func set_clan_member_role(target_id: String, new_role: String) -> Dictionary:
	var res := governance.set_member_role(governance.active_player_id, target_id, new_role)
	if bool(res["ok"]):
		forum.record_action("set_member_role", {"target_id": target_id, "role": new_role}, cycle)
		_add_chronicle("Gobernanza: %s asignado como %s." % [str(res["target_name"]), governance.get_role_label(new_role)])
		notification_posted.emit("%s ahora es %s." % [str(res["target_name"]), governance.get_role_label(new_role)], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func create_clan_proposal(kind: String, title: String, payload: Dictionary) -> Dictionary:
	var res := governance.create_proposal(kind, title, payload, cycle)
	if bool(res["ok"]):
		var prop: Dictionary = res["proposal"]
		forum.record_action("proposal_create", {
			"proposal_id": str(prop["id"]),
			"kind": kind,
			"title": title,
			"payload": payload,
		}, cycle)
		_add_chronicle("PROPUESTA DE CLAN (%s): %s — 1/%d votos." % [
			str(prop["proposer_name"]), title, int(prop["quorum"])
		])
		notification_posted.emit("Propuesta enviada a consenso del clan: %s." % title, "info")
		state_changed.emit()
	return res


func vote_clan_proposal(proposal_id: String, approve: bool) -> Dictionary:
	var res := governance.vote_proposal(proposal_id, approve)
	if not bool(res["ok"]):
		notification_posted.emit(str(res["reason"]), "warning")
		return res

	var prop: Dictionary = res["proposal"]
	forum.record_action("proposal_vote", {
		"proposal_id": proposal_id,
		"approve": approve,
		"status": str(res["status"]),
	}, cycle)

	if str(res["status"]) == "rejected":
		_add_chronicle("Propuesta rechazada por el clan: %s." % str(prop["title"]))
		notification_posted.emit("Propuesta rechazada: %s." % str(prop["title"]), "warning")
		state_changed.emit()
		return res

	if bool(res.get("ready_to_execute", false)):
		var exec_res := _execute_approved_proposal(prop)
		res["execution"] = exec_res
		state_changed.emit()
		return res

	notification_posted.emit("Voto registrado en %s." % str(prop["title"]), "info")
	state_changed.emit()
	return res


func _execute_approved_proposal(prop: Dictionary) -> Dictionary:
	var kind := str(prop["kind"])
	var payload: Dictionary = prop.get("payload", {})
	var exec_res: Dictionary = {"ok": false, "reason": "Tipo de propuesta no soportado."}

	match kind:
		"upgrade_building":
			exec_res = _execute_upgrade_building_direct(str(payload.get("building_id", "")))
		"refound_base":
			exec_res = _execute_refound_clan_base_direct(str(payload.get("region_id", "")))
		"open_trade_route":
			exec_res = _execute_open_trade_route_direct(str(payload.get("region_id", "")))

	if bool(exec_res.get("ok", false)):
		governance.mark_proposal_executed(str(prop["id"]))
		_add_chronicle("CONSENSO EJECUTADO: %s." % str(prop["title"]))
	return exec_res


func open_partner_trade_route(region_id: String) -> Dictionary:
	var r := map.get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	if str(r.get("owner", "")) != GameData.OWNER_ALLY:
		var msg := "Solo se pueden abrir rutas espejo hacia regiones de un Clan Socio."
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}

	if not governance.can_execute_high_impact_directly():
		return create_clan_proposal(
			"open_trade_route",
			"Abrir ruta espejo hacia %s" % str(r["name"]),
			{"region_id": region_id}
		)
	return _execute_open_trade_route_direct(region_id)


func _execute_open_trade_route_direct(region_id: String) -> Dictionary:
	var r := map.get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var partner_id := map.get_region_clan_id(r)
	var vis := map.get_region_clan_visual(r)
	var prod_res := str(r.get("produces_trade_resource", "food"))
	if prod_res == "":
		prod_res = "food"
	var mode := "sea" if bool(r.get("is_port", false)) else "land"
	var res := trade.open_partner_route(partner_id, str(vis["name"]), region_id, str(r["name"]), prod_res, mode)
	if bool(res["ok"]):
		forum.record_action("open_trade_route", {"region_id": region_id, "partner_id": partner_id, "mode": mode}, cycle)
		_add_chronicle("COMERCIO DE CLAN: %s" % str(res["reason"]))
		notification_posted.emit(str(res["reason"]), "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func onboard_new_clan(clan_spec: Dictionary) -> Dictionary:
	## Incorpora un nuevo clan/invocador en mitad de la temporada en un enclave fronterizo.
	var res := map.onboard_clan_enclave(clan_spec)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "Error al incorporar clan.")), "warning")
		return res

	var c_entry: Dictionary = res["clan"]
	var reg: Dictionary = res["region"]
	if str(c_entry.get("relation", "")) == GameData.OWNER_ALLY:
		trade.register_partner_clan(str(c_entry["id"]), str(c_entry["name"]))

	forum.record_action("clan_onboard", {
		"clan_id": str(c_entry["id"]),
		"clan_name": str(c_entry["name"]),
		"region_id": str(reg["id"]),
		"anchor_region_id": str(res["anchor_region_id"]),
	}, cycle)
	_add_chronicle("INCORPORACIÓN DE TEMPORADA: %s se asentó en %s (frontera con %s)." % [
		str(c_entry["name"]), str(reg["name"]), str(res["anchor_region_name"])
	])
	notification_posted.emit("Nuevo clan en el mapa: %s (%s)." % [str(c_entry["name"]), str(reg["name"])], "success")
	state_changed.emit()
	return res


func simulate_mid_season_clan_arrival(clan_spec: Dictionary) -> Dictionary:
	## Simula la llegada de un clan nuevo en el servidor de temporada y sincroniza el snapshot autoritativo.
	var srv_res := sync_adapter.sim_onboard_remote_clan(clan_spec)
	if not bool(srv_res.get("ok", false)):
		notification_posted.emit(str(srv_res.get("reason", "No se pudo simular incorporación remota.")), "warning")
		return srv_res
	var pull := pull_authoritative_snapshot()
	if bool(pull.get("ok", false)):
		var c_entry: Dictionary = srv_res["clan"]
		var reg: Dictionary = srv_res["region"]
		_add_chronicle("SYNC TEMPORADA: Incorporación remota de %s en %s aplicada (Rev.%d)." % [
			str(c_entry["name"]), str(reg["name"]), int(srv_res["server_revision"])
		])
		state_changed.emit()
	return srv_res


func reinforce_clan_base() -> Dictionary:
	var res := clan.reinforce_base()
	if bool(res["ok"]):
		var br := map.get_region(clan.base_region_id)
		var b_name := str(br.get("name", "Base del Clan"))
		forum.record_action("reinforce_base", {"region_id": clan.base_region_id}, cycle)
		_add_chronicle("Base reforzada con Piedra en %s (+%d integridad -> %d/%d, -%d Piedra)." % [
			b_name, int(res["gained"]), int(res["integrity"]), clan.base_max_integrity, int(res["stone_spent"])
		])
		notification_posted.emit("Integridad de la Base del Clan restaurada a %d/%d." % [int(res["integrity"]), clan.base_max_integrity], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func refound_clan_base(region_id: String) -> Dictionary:
	if _resolving_cycle:
		var busy_msg := "Resolución de ciclo en curso: espera a la siguiente ventana de acciones."
		notification_posted.emit(busy_msg, "warning")
		return {"ok": false, "reason": busy_msg}

	if not governance.can_execute_high_impact_directly():
		var reg := map.get_region(region_id)
		var rname := str(reg.get("name", region_id))
		var prop_res := create_clan_proposal("refound_base", "Refundar Base del Clan en %s" % rname, {"region_id": region_id})
		prop_res["queued_as_proposal"] = true
		return prop_res

	return _execute_refound_clan_base_direct(region_id)


func _execute_refound_clan_base_direct(region_id: String) -> Dictionary:
	var lock_key := "clan_refound:%s" % forum.clan_id
	var lock_res := forum.acquire_lock(lock_key, cycle, "refound_base")
	if not bool(lock_res["ok"]):
		notification_posted.emit(str(lock_res["reason"]), "warning")
		return lock_res

	var region := map.get_region(region_id)
	var res := clan.refound_base_in_region(region, map)
	if bool(res["ok"]):
		var cost: Dictionary = res["cost"]
		forum.record_action("refound_base", {"region_id": region_id}, cycle, lock_key)
		var msg := "REAGRUPACIÓN: Base del Clan refundándose en %s (-%d Piedra, -%d Madera · ventana de asentamiento: %d ciclos)." % [
			str(res["region_name"]),
			int(cost["stone"]),
			int(cost["wood"]),
			int(res["settlement_cycles"]),
		]
		_add_chronicle(msg)
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "success",
			"kind": "base_refounded",
			"route_name": "Base del Clan",
			"region_name": str(res["region_name"]),
			"summary": msg,
		})
		notification_posted.emit("Base del Clan en asentamiento en %s (%d ciclos)." % [str(res["region_name"]), int(res["settlement_cycles"])], "success")
		state_changed.emit()
	else:
		forum.active_cycle_locks.erase(lock_key)
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func apply_rival_siege_on_base(raw_siege_power: int = 58) -> Dictionary:
	## Ejecuta una fase de asedio rival sobre la Base del Clan (nunca la derriba de un golpe desde 100%).
	if clan.is_exiled():
		return {"ok": false, "reason": "El clan ya está en exilio / reagrupación."}
	var base_region := map.get_region(clan.base_region_id)
	if base_region.is_empty():
		return {"ok": false, "reason": "Región base no encontrada."}

	var siege_red := rituals.get_base_siege_reduction() + float(invocator.get_profile().get("base_siege_reduction", 0.0))
	var res := clan.apply_siege_hit_on_base(base_region, raw_siege_power, siege_red)
	if not bool(res["ok"]):
		return res

	if bool(res["fallen"]):
		var msg := "¡BASE DEL CLAN CONQUISTADA EN %s! %s entra en Exilio / Reagrupación (identidad y crónicas conservadas). Elige otra región para refundar." % [
			str(res["lost_region_name"]).to_upper(),
			clan.clan_name,
		]
		_add_chronicle(msg)
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "danger",
			"kind": "base_fallen",
			"route_name": "Base del Clan",
			"region_name": str(res["lost_region_name"]),
			"summary": msg,
		})
		notification_posted.emit("Base perdida en %s: el clan entra en Exilio / Reagrupación." % str(res["lost_region_name"]), "danger")
	else:
		var stage_txt := "Brecha abierta" if int(res["stage"]) >= 2 else "Asedio exterior"
		var msg := "ASEDIO A LA BASE (%s) en %s: -%d integridad (%d/%d)%s. Refuerza con Piedra." % [
			stage_txt,
			str(res["region_name"]),
			int(res["damage"]),
			int(res["integrity"]),
			clan.base_max_integrity,
			" · fortificación dañada" if bool(res["fort_broken"]) else "",
		]
		_add_chronicle(msg)
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "warning",
			"kind": "base_sieged",
			"route_name": "Base del Clan",
			"region_name": str(res["region_name"]),
			"summary": msg,
		})
		notification_posted.emit("Base del Clan bajo asedio (%d/%d integridad)." % [int(res["integrity"]), clan.base_max_integrity], "warning")

	state_changed.emit()
	return res


func build_vehicle(v_type: String) -> Dictionary:
	var res := trade.build_vehicle(v_type, clan)
	if bool(res["ok"]):
		forum.record_action("build_vehicle", {"type": v_type}, cycle)
		_add_chronicle("Flota del Clan: %s" % str(res["reason"]))
		notification_posted.emit(str(res["reason"]), "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func repair_vehicle(vehicle_id: int) -> Dictionary:
	var res := trade.repair_vehicle(vehicle_id, clan)
	if bool(res["ok"]):
		forum.record_action("repair_vehicle", {"vehicle_id": vehicle_id}, cycle)
		_add_chronicle("Flota del Clan: %s" % str(res["reason"]))
		notification_posted.emit(str(res["reason"]), "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func toggle_trade_route(route_id: String) -> Dictionary:
	var res := trade.toggle_route(route_id)
	if bool(res["ok"]):
		var state_txt := "activada" if bool(res["enabled"]) else "pausada"
		forum.record_action("toggle_route", {"route_id": route_id, "enabled": bool(res["enabled"])}, cycle)
		notification_posted.emit("Ruta %s %s." % [str(res["name"]), state_txt], "info")
		state_changed.emit()
	return res


func liberate_region_to_partner(region_id: String) -> Dictionary:
	var res := map.liberate_to_partner(region_id)
	if bool(res["ok"]):
		var partner_name := trade.get_partner_name(str(res["partner_clan_id"]))
		forum.record_action("liberate_region", {"region_id": region_id}, cycle)
		_add_chronicle("Diplomacia: %s devuelta a %s. El comercio espejo podrá reanudarse." % [str(res["region_name"]), partner_name])
		notification_posted.emit("%s devuelta a %s." % [str(res["region_name"]), partner_name], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func scout_region(region_id: String) -> Dictionary:
	if _resolving_cycle:
		var busy_msg := "Resolución de ciclo en curso: no se puede explorar en este momento."
		notification_posted.emit(busy_msg, "warning")
		return {"ok": false, "reason": busy_msg}

	var check := map.can_scout_region(region_id)
	if not bool(check["ok"]):
		notification_posted.emit(str(check["reason"]), "warning")
		return check

	if not invocator.has_ap(GameData.AP_COST_SCOUT):
		var ap_msg := "Turnos (AP) insuficientes para explorar (%d/%d AP). Avanza el ciclo para recargar." % [
			invocator.action_points,
			invocator.max_action_points,
		]
		notification_posted.emit(ap_msg, "warning")
		return {"ok": false, "reason": ap_msg}

	invocator.spend_ap(GameData.AP_COST_SCOUT)
	var res := map.reveal_region_intel(region_id, GameData.INTEL_DURATION_CYCLES)
	if not bool(res["ok"]):
		return res

	var g: Dictionary = res["garrison"]
	var leg_txt := " · Legendaria %d" % int(g.get("legendary", 0)) if int(g.get("legendary", 0)) > 0 else ""
	var pattern_txt := "Frente %d · Distancia %d · Flanco %d%s (Fortif. Nv.%d)" % [
		int(g.get("front", 0)),
		int(g.get("ranged", 0)),
		int(g.get("flank", 0)),
		leg_txt,
		int(res["fortification"]),
	]
	var summary := "EXPLORACIÓN (-%d AP) en %s: formación revelada por %d ciclos -> %s." % [
		GameData.AP_COST_SCOUT,
		str(res["region_name"]),
		int(res["intel_cycles"]),
		pattern_txt,
	]
	res["pattern_text"] = pattern_txt
	res["summary"] = summary

	forum.record_action("scout_region", {
		"region_id": region_id,
		"intel_cycles": int(res["intel_cycles"]),
		"ap_cost": GameData.AP_COST_SCOUT,
	}, cycle)
	_add_chronicle(summary)
	trade.trade_reports.push_front({
		"cycle": cycle,
		"severity": "info",
		"kind": "scout_intel",
		"route_name": "Inteligencia",
		"region_name": str(res["region_name"]),
		"summary": summary,
	})
	notification_posted.emit("Inteligencia obtenida en %s: %s." % [str(res["region_name"]), pattern_txt], "success")
	state_changed.emit()
	return res


func set_round_troop_plan(plan: Array) -> bool:
	var ok := invocator.set_round_troop_plan(plan)
	if ok:
		state_changed.emit()
	return ok


func set_round_troop_slot(round_index: int, troop_id: String) -> bool:
	var ok := invocator.set_round_troop_slot(round_index, troop_id)
	if ok:
		state_changed.emit()
	return ok


func attack_region(region_id: String, preferred_source_id: String = "", rng_seed: int = -1) -> Dictionary:
	if _resolving_cycle:
		var busy_msg := "Resolución de ciclo en curso: no se pueden lanzar asaltos simultáneos."
		notification_posted.emit(busy_msg, "warning")
		return {"ok": false, "reason": busy_msg}

	var target_r := map.get_region(region_id)
	if map.is_sanctuary_region(target_r) or not bool(target_r.get("conquerable", true)):
		var s_msg := "Isla Santuario es inconquistable y está protegida contra ataques."
		notification_posted.emit(s_msg, "warning")
		return {"ok": false, "code": "SANCTUARY_PROTECTED", "reason": s_msg}

	var check := map.can_attack_region(region_id, preferred_source_id)
	if not bool(check["ok"]):
		notification_posted.emit(str(check["reason"]), "warning")
		return check
	if invocator.summons.is_empty():
		var msg := "No tienes criaturas invocadas para lanzar un asalto."
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}
	if not invocator.has_ap(GameData.AP_COST_ASSAULT):
		var ap_msg := "Turnos (AP) insuficientes para asaltar (%d/%d AP). Avanza el ciclo para recargar." % [
			invocator.action_points,
			invocator.max_action_points,
		]
		notification_posted.emit(ap_msg, "warning")
		return {"ok": false, "reason": ap_msg}

	var resolved_source_id := str(check.get("source_region_id", preferred_source_id))
	if resolved_source_id == "":
		resolved_source_id = map.find_valid_source_region_for_clan(region_id, "clan_circulo_ceniza")

	var lock_key := "region_assault:%s" % region_id
	if preferred_source_id != "" and forum.active_cycle_locks.has(lock_key):
		# Si el jugador ataca la misma región desde OTRA frontera distinta que no está en protección, usamos lock por frontera
		lock_key = "frontier_assault:%s->%s" % [resolved_source_id, region_id]
	var lock_res := forum.acquire_lock(lock_key, cycle, "attack_region")
	if not bool(lock_res["ok"]):
		notification_posted.emit(str(lock_res["reason"]), "warning")
		return lock_res

	invocator.spend_ap(GameData.AP_COST_ASSAULT)

	var region := map.get_region(region_id)
	var route_incidents := trade.on_region_attacked(cycle, region_id, map, clan)
	for inc in route_incidents:
		_add_chronicle("INCIDENTE COMERCIAL: %s" % str(inc["summary"]))

	var def_clan_id := map.get_region_clan_id(region)
	var def_clan_vis := map.get_region_clan_visual(region)
	var era_mods := era_events.get_modifiers()
	var report := CombatResolver.resolve_assault(
		cycle,
		invocator,
		region,
		int(clan.buildings.get("bastion", 1)),
		incursions.get_total_relic_combat_bonus(),
		rituals.get_enemy_defense_penalty(),
		float(era_mods.get("enemy_def_bonus", 0.0)),
		current_weather,
		lunar.get_effective_time_of_day(),
		map.get_region_full_control_def_bonus(region_id),
		rng_seed,
		"",
		reports.size(),
		lunar.get_effective_state(),
		lunar.get_env_amplification()
	)
	report["defender_clan_id"] = def_clan_id
	report["defender_clan_name"] = str(def_clan_vis["name"])
	report["attacker_clan_id"] = "clan_circulo_ceniza"
	report["attacker_clan_name"] = clan.clan_name
	report["attacker_clan_tag"] = clan.clan_tag
	report["attacker_clan_banner_id"] = clan.clan_banner_id
	report["attacker_clan_banner"] = clan.banner_config.duplicate()
	report["source_region_id"] = resolved_source_id
	var siege_res := map.apply_assault_outcome(report)
	CombatResolver.refresh_clan_pattern_alert(report, region)
	forum.record_action("attack_region", {
		"region_id": region_id,
		"victory": bool(report["victory"]),
		"captured": bool(report.get("captured", false)),
		"siege_banner_progress": float(report.get("siege_banner_progress", 0.0)),
	}, cycle, lock_key)

	_emit_siege_and_reinforcement_events(siege_res.get("events", []))

	if bool(report.get("captured", false)):
		var spoils: Dictionary = report["spoils"]
		clan.add_resources(spoils)
		invocator.essence += int(spoils.get("essence", 0))
		invocator.bond = mini(invocator.max_bond, invocator.bond + 1)
		_add_chronicle("VICTORIA Y CAPTURA (100%%) en %s: territorio anexionado (+%d Esencia, Vínculo %d)." % [
			str(report["region_name"]),
			int(spoils.get("essence", 0)),
			invocator.bond,
		])
		notification_posted.emit("¡%s conquistada al 100%%! Tregua de %d ciclos activa." % [
			str(report["region_name"]), int(report.get("truce_applied", GameData.SIEGE_TRUCE_CYCLES))
		], "success")
	elif bool(report["victory"]):
		invocator.essence += 4
		notification_posted.emit("Asedio exitoso en %s: bandera al %d%% (+%d%% · +4 Esencia)." % [
			str(report["region_name"]),
			int(round(float(report.get("siege_banner_progress", 0.0)))),
			int(round(GameData.SIEGE_BANNER_WIN_GAIN)),
		], "success")
	else:
		var prog_after := int(round(float(report.get("siege_banner_progress", 0.0))))
		var ext_note := " (bandera extinguida)" if bool(report.get("siege_banner_extinguished", false)) else (" (bandera al %d%%)" % prog_after)
		notification_posted.emit("Asalto rechazado en %s: defensa resta -%d%%%s." % [
			str(report["region_name"]),
			int(round(GameData.SIEGE_BANNER_DEFENSE_LOSS)),
			ext_note,
		], "danger")

	reports.push_front(report)
	if reports.size() > 100:
		reports.resize(100)

	if autosave_on_combat:
		if save_game():
			autosave_count += 1

	combat_resolved.emit(report)
	state_changed.emit()
	return {"ok": true, "report": report, "siege": siege_res, "trade_incidents": route_incidents}


func attack_subzone(region_id: String, subzone_key: String, preferred_source_id: String = "", rng_seed: int = -1) -> Dictionary:
	## Asalto de Bandera de Asedio (+25% / -15%) dirigido a una subzona táctica específica.
	if _resolving_cycle:
		var busy_msg := "Resolución de ciclo en curso: no se pueden lanzar asaltos simultáneos."
		notification_posted.emit(busy_msg, "warning")
		return {"ok": false, "reason": busy_msg}

	var target_r := map.get_region(region_id)
	if map.is_sanctuary_region(target_r) or not bool(target_r.get("conquerable", true)):
		var s_msg := "Isla Santuario es inconquistable y está protegida contra ataques."
		notification_posted.emit(s_msg, "warning")
		return {"ok": false, "code": "SANCTUARY_PROTECTED", "reason": s_msg}

	var check := map.can_attack_subzone(region_id, subzone_key, preferred_source_id)
	if not bool(check["ok"]):
		notification_posted.emit(str(check["reason"]), "warning")
		return check
	if invocator.summons.is_empty():
		var msg := "No tienes criaturas invocadas para lanzar un asalto."
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}
	if not invocator.has_ap(GameData.AP_COST_ASSAULT):
		var ap_msg := "Turnos (AP) insuficientes para asaltar (%d/%d AP). Avanza el ciclo para recargar." % [
			invocator.action_points,
			invocator.max_action_points,
		]
		notification_posted.emit(ap_msg, "warning")
		return {"ok": false, "reason": ap_msg}

	var target_rid := str(check.get("target_region_id", region_id))
	var mr_id := str(check.get("macro_region_id", ""))
	var resolved_source_id := str(check.get("source_region_id", preferred_source_id))
	var lock_key := "subzone_assault:%s:%s" % [mr_id, subzone_key]
	var lock_res := forum.acquire_lock(lock_key, cycle, "attack_subzone")
	if not bool(lock_res["ok"]):
		notification_posted.emit(str(lock_res["reason"]), "warning")
		return lock_res

	invocator.spend_ap(GameData.AP_COST_ASSAULT)
	var region := map.get_region(target_rid)
	var def_clan_id := map.get_region_clan_id(region)
	var def_clan_vis := map.get_region_clan_visual(region)
	var era_mods := era_events.get_modifiers()
	var report := CombatResolver.resolve_assault(
		cycle,
		invocator,
		region,
		int(clan.buildings.get("bastion", 1)),
		incursions.get_total_relic_combat_bonus(),
		rituals.get_enemy_defense_penalty(),
		float(era_mods.get("enemy_def_bonus", 0.0)),
		current_weather,
		lunar.get_effective_time_of_day(),
		map.get_region_full_control_def_bonus(target_rid),
		rng_seed,
		subzone_key,
		reports.size(),
		lunar.get_effective_state(),
		lunar.get_env_amplification()
	)
	report["defender_clan_id"] = def_clan_id
	report["defender_clan_name"] = str(def_clan_vis["name"])
	report["attacker_clan_id"] = "clan_circulo_ceniza"
	report["attacker_clan_name"] = clan.clan_name
	report["attacker_clan_tag"] = clan.clan_tag
	report["attacker_clan_banner_id"] = clan.clan_banner_id
	report["attacker_clan_banner"] = clan.banner_config.duplicate()
	report["source_region_id"] = resolved_source_id
	report["subzone_key"] = subzone_key

	var sub_res := map.apply_subzone_siege_outcome(
		mr_id,
		subzone_key,
		"clan_circulo_ceniza",
		bool(report["victory"]),
		cycle,
		resolved_source_id
	)
	report["subzone_name"] = str(sub_res.get("subzone_name", subzone_key))
	report["region_name"] = "%s · %s" % [str(sub_res.get("macro_region_name", region["name"])), str(report["subzone_name"])]
	report["captured"] = bool(sub_res.get("captured_subzone", false))
	report["unified_macro_region"] = bool(sub_res.get("unified_macro_region", false))
	report["siege_banner_prev"] = float(sub_res.get("prev_progress", 0.0))
	report["siege_banner_progress"] = float(sub_res.get("new_progress", 0.0))
	report["siege_banner_delta"] = float(sub_res.get("delta", 0.0))
	if not bool(sub_res.get("unified_macro_region", false)) and resolved_source_id != "" and resolved_source_id != target_rid:
		map.set_frontier_truce(resolved_source_id, target_rid, GameData.FRONTIER_TRUCE_CYCLES)
		report["frontier_truce_applied"] = GameData.FRONTIER_TRUCE_CYCLES

	CombatResolver.refresh_clan_pattern_alert(report, region)
	forum.record_action("attack_subzone", {
		"macro_region_id": mr_id,
		"region_id": target_rid,
		"subzone_key": subzone_key,
		"victory": bool(report["victory"]),
		"captured_subzone": bool(sub_res.get("captured_subzone", false)),
		"unified_macro_region": bool(sub_res.get("unified_macro_region", false)),
	}, cycle, lock_key)

	_emit_siege_and_reinforcement_events(sub_res.get("events", []))

	if bool(sub_res.get("unified_macro_region", false)):
		var spoils: Dictionary = report["spoils"]
		clan.add_resources(spoils)
		invocator.essence += int(spoils.get("essence", 0))
		invocator.bond = mini(invocator.max_bond, invocator.bond + 1)
		notification_posted.emit("¡CONTROL COMPLETO en %s! Bono Regional desbloqueado." % str(sub_res["macro_region_name"]), "success")
	elif bool(sub_res.get("captured_subzone", false)):
		invocator.essence += 4
		notification_posted.emit("Subzona %s capturada al 100%% (Control Parcial activo)." % str(sub_res["subzone_name"]), "success")
	elif bool(report["victory"]):
		invocator.essence += 3
		notification_posted.emit("Asedio de subzona %s al %d%% (+%d%%)." % [
			str(sub_res["subzone_name"]), int(round(float(sub_res["new_progress"]))), int(round(GameData.SIEGE_BANNER_WIN_GAIN))
		], "success")
	else:
		notification_posted.emit("Asalto rechazado en subzona %s (-%d%%)." % [
			str(sub_res["subzone_name"]), int(round(GameData.SIEGE_BANNER_DEFENSE_LOSS))
		], "danger")

	reports.push_front(report)
	if reports.size() > 100:
		reports.resize(100)
	if autosave_on_combat:
		if save_game():
			autosave_count += 1
	combat_resolved.emit(report)
	state_changed.emit()
	return {"ok": true, "report": report, "subzone_siege": sub_res}


func resolve_siege_combat(
	region_id: String,
	attacker_clan_id: String,
	attacker_victory: bool,
	source_region_id: String = ""
) -> Dictionary:
	## Permite resolver un combate de Bandera de Asedio de cualquier clan (jugador, socio o rival)
	## emitiendo los reportes, crónicas y señales correspondientes.
	var siege_res := map.apply_siege_combat_outcome(
		region_id,
		attacker_clan_id,
		attacker_victory,
		cycle,
		source_region_id
	)
	if not bool(siege_res.get("ok", false)):
		return siege_res
	_emit_siege_and_reinforcement_events(siege_res.get("events", []))
	state_changed.emit()
	return siege_res


func dispatch_reinforcement(
	origin_region_id: String,
	target_region_id: String,
	garrison: Dictionary,
	deduct_from_origin: bool = true,
	clan_id: String = "clan_circulo_ceniza",
	cycles_override: int = -1
) -> Dictionary:
	var res := map.queue_reinforcement(clan_id, origin_region_id, target_region_id, garrison, deduct_from_origin, cycles_override)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "No se pudo enviar refuerzo.")), "warning")
		return res
	var entry: Dictionary = res["reinforcement"]
	forum.record_action("dispatch_reinforcement", {
		"reinforcement_id": int(entry["id"]),
		"origin_region_id": origin_region_id,
		"target_region_id": target_region_id,
		"garrison": entry["garrison"],
	}, cycle)
	var ev := {
		"kind": "reinforcement_dispatched",
		"severity": "info",
		"cycle": cycle,
		"reinforcement_id": int(entry["id"]),
		"clan_id": clan_id,
		"origin_region_id": origin_region_id,
		"target_region_id": target_region_id,
		"last_safe_region_id": str(entry["last_safe_region_id"]),
		"cycles_remaining": int(entry["cycles_remaining"]),
		"summary": "REFUERZOS EN TRÁNSITO: de %s hacia %s (%d ciclo(s))." % [
			str(res["origin_name"]),
			str(res["target_name"]),
			int(entry["cycles_remaining"]),
		],
	}
	_add_chronicle(str(ev["summary"]))
	reinforcement_updated.emit(ev)
	notification_posted.emit(str(ev["summary"]), "info")
	state_changed.emit()
	return res


func get_active_marches() -> Array[Dictionary]:
	return marches.active_marches


func preview_troop_march(origin_region_id: String, target_region_id: String, units: Dictionary) -> Dictionary:
	var orig := map.get_region(origin_region_id)
	var targ := map.get_region(target_region_id)
	if orig.is_empty() or targ.is_empty():
		return {"ok": false, "reason": "Región de origen o destino no encontrada."}
	var eta := marches.calculate_march_eta(orig, targ, units, current_weather)
	eta["ok"] = int(eta.get("total_units", 0)) > 0
	return eta


func dispatch_troop_march(
	origin_region_id: String,
	target_region_id: String,
	units: Dictionary,
	clan_id: String = "clan_circulo_ceniza",
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	var orig := map.get_region(origin_region_id)
	var targ := map.get_region(target_region_id)
	if orig.is_empty() or targ.is_empty():
		return {"ok": false, "reason": "Región de origen o destino no encontrada."}
	if origin_region_id == target_region_id:
		return {"ok": false, "reason": "El origen y el destino no pueden ser la misma región."}
	if map.get_region_clan_id(orig) != clan_id:
		return {"ok": false, "reason": "Solo puedes iniciar marchas desde regiones controladas por tu clan."}

	var norm_units := MarchSystem.normalize_units(units)
	var slots := MarchSystem.units_to_garrison_slots(norm_units)
	var total_send := MarchSystem.get_total_units(norm_units)
	if total_send <= 0:
		return {"ok": false, "reason": "Debes enviar al menos 1 unidad."}

	# Validar y descontar (bloquear en origen) las tropas enviadas dejando mínimo 1 guarnición
	var orig_g: Dictionary = orig.get("garrison", {})
	var orig_total := int(orig_g.get("front", 0)) + int(orig_g.get("ranged", 0)) + int(orig_g.get("flank", 0)) + int(orig_g.get("legendary", 0))
	if orig_total - total_send < 1:
		return {"ok": false, "reason": "Debes dejar al menos 1 tropa defendiendo %s." % str(orig.get("name", origin_region_id))}
	for k in ["front", "ranged", "flank", "legendary"]:
		var req := int(slots.get(k, 0))
		if req > int(orig_g.get(k, 0)):
			return {"ok": false, "reason": "Tropas insuficientes (%s) en %s." % [k, str(orig.get("name", origin_region_id))]}

	var created := marches.create_march(clan_id, orig, targ, norm_units, current_weather, custom_now_unix, rng_seed)
	if not bool(created.get("ok", false)):
		return created

	for k in ["front", "ranged", "flank", "legendary"]:
		orig_g[k] = maxi(0, int(orig_g.get(k, 0)) - int(slots.get(k, 0)))
	orig["garrison"] = orig_g

	var m: Dictionary = created["march"]
	var msg := "MARCHA INICIADA: %s -> %s · %d ud(s) · %.0f km · ETA %s" % [
		str(m["origin_name"]),
		str(m["target_name"]),
		int(m["total_units"]),
		float(m["distance_km"]),
		str(m["eta_short"]),
	]
	forum.record_action("dispatch_troop_march", {
		"march_id": str(m["id"]),
		"origin_region_id": origin_region_id,
		"target_region_id": target_region_id,
		"units": m["units"],
		"arrival_unix": int(m["arrival_unix"]),
	}, cycle)
	_add_chronicle(msg)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(msg, "info")
	marches_updated.emit()
	state_changed.emit()
	return {"ok": true, "march": m, "eta": created["eta"], "message": msg}


func process_realtime_marches(custom_now_unix: int = -1, emit_signals: bool = true) -> Array[Dictionary]:
	var due := marches.collect_due_marches(custom_now_unix)
	if due.is_empty():
		return []

	var results: Array[Dictionary] = []
	for m in due:
		var cid := str(m.get("clan_id", "clan_circulo_ceniza"))
		var targ_id := str(m.get("target_region_id", ""))
		var orig_id := str(m.get("origin_region_id", ""))
		var mission := str(m.get("mission", "transfer"))
		var slots: Dictionary = m.get("garrison_slots", MarchSystem.units_to_garrison_slots(m.get("units", {})))
		var total_u := int(m.get("total_units", 0))
		var targ := map.get_region(targ_id)
		var delivery_region_id := targ_id
		var outcome := "delivered"
		var summary := ""
		var discovery_info: Dictionary = {}

		if mission == "naval_landing":
			discovery_info = map.discover_region(targ_id, cid, clan.base_region_id)
			var is_free_for_base := (
				not targ.is_empty()
				and not bool(discovery_info.get("has_rival_base", false))
				and not bool(discovery_info.get("is_sea", false))
				and (str(targ.get("owner", GameData.OWNER_NEUTRAL)) == GameData.OWNER_NEUTRAL or map.get_region_clan_id(targ) == cid)
			)
			if is_free_for_base:
				targ["owner"] = GameData.OWNER_PLAYER
				targ["clan_id"] = cid
				var tg_land: Dictionary = targ.get("garrison", {})
				for k in ["front", "ranged", "flank", "legendary"]:
					tg_land[k] = int(tg_land.get(k, 0)) + int(slots.get(k, 0))
				targ["garrison"] = tg_land
				clan.base_region_id = targ_id
				clan.base_status = ClanSystem.BASE_ACTIVE
				clan.base_integrity = clan.base_max_integrity
				clan.base_siege_stage = 0
				map.init_fog_for_clan(cid, targ_id)
				outcome = "landed_base_founded"
				summary = "DESEMBARCO EXITOSO: %s descubierta (%s) y establecida como Base del Clan (%d ud(s) desplegadas)." % [
					str(discovery_info.get("region_name", targ_id)),
					str(discovery_info.get("biome_name", "Costa")),
					total_u,
				]
			else:
				# Región ocupada por Base/clan rival: revelar y devolver destacamento a Isla Santuario
				var sanct_r := map.get_region(GameData.SANCTUARY_REGION_ID)
				if not sanct_r.is_empty():
					delivery_region_id = GameData.SANCTUARY_REGION_ID
					var sg_ret: Dictionary = sanct_r.get("garrison", {})
					for k in ["front", "ranged", "flank", "legendary"]:
						sg_ret[k] = int(sg_ret.get(k, 0)) + int(slots.get(k, 0))
					sanct_r["garrison"] = sg_ret
				outcome = "landing_blocked_occupied"
				summary = "DESEMBARCO RECHAZADO: %s está ocupada (%s); tropas reagrupadas en Isla Santuario." % [
					str(discovery_info.get("region_name", targ_id)),
					str(discovery_info.get("owner_clan_name", "Rival")),
				]
		elif mission == "explore":
			discovery_info = map.discover_region(targ_id, cid, clan.base_region_id)
			# Devolver exploradores a origen (o Base) sin duplicar ni perder unidades
			var ret_r := map.get_region(orig_id)
			if ret_r.is_empty() or map.get_region_clan_id(ret_r) != cid:
				ret_r = map.get_region(clan.base_region_id)
			if not ret_r.is_empty():
				delivery_region_id = str(ret_r.get("id", orig_id))
				var rg: Dictionary = ret_r.get("garrison", {})
				for k in ["front", "ranged", "flank", "legendary"]:
					rg[k] = int(rg.get(k, 0)) + int(slots.get(k, 0))
				ret_r["garrison"] = rg
			outcome = "discovered"
			var extra_base := ""
			if bool(discovery_info.get("has_rival_base", false)):
				extra_base = " · ¡BASE RIVAL DETECTADA (%s)!" % str((discovery_info.get("base_info", {}) as Dictionary).get("clan_name", "Rival"))
			elif bool(discovery_info.get("is_occupied", false)):
				extra_base = " · Ocupada por %s" % str(discovery_info.get("owner_clan_name", "Rival"))
			summary = "REGIÓN DESCUBIERTA: %s (%s · Cristal +%d/c%s)%s" % [
				str(discovery_info.get("region_name", targ_id)),
				str(discovery_info.get("biome_name", "Llanura")),
				int(discovery_info.get("crystal_yield", 1)),
				" · MAR" if bool(discovery_info.get("is_sea", false)) else "",
				extra_base,
			]
		elif not targ.is_empty() and map.get_region_clan_id(targ) == cid:
			var tg: Dictionary = targ.get("garrison", {})
			for k in ["front", "ranged", "flank", "legendary"]:
				tg[k] = int(tg.get(k, 0)) + int(slots.get(k, 0))
			targ["garrison"] = tg
			summary = "MARCHA COMPLETADA: %d ud(s) llegaron a %s desde %s." % [
				total_u, str(targ.get("name", targ_id)), str(m.get("origin_name", orig_id))
			]
		else:
			# Destino cambió de manos o es hostil: anclar en origen si sigue siendo aliado, o en la Base del Clan
			var safe_r := map.get_region(orig_id)
			if safe_r.is_empty() or map.get_region_clan_id(safe_r) != cid:
				safe_r = map.get_region(clan.base_region_id)
			if not safe_r.is_empty():
				delivery_region_id = str(safe_r.get("id", orig_id))
				var sg: Dictionary = safe_r.get("garrison", {})
				for k in ["front", "ranged", "flank", "legendary"]:
					sg[k] = int(sg.get(k, 0)) + int(slots.get(k, 0))
				safe_r["garrison"] = sg
				outcome = "anchored_safe"
				summary = "MARCHA REDIRIGIDA: %s cambió de dueño; %d ud(s) reagrupadas en %s." % [
					str(m.get("target_name", targ_id)), total_u, str(safe_r.get("name", delivery_region_id))
				]
			else:
				outcome = "dispersed"
				summary = "MARCHA DISPERSADA: sin nodo seguro aliado para %d ud(s)." % total_u

		_add_chronicle(summary)
		results.append({
			"march_id": str(m.get("id", "")),
			"mission": mission,
			"outcome": outcome,
			"delivery_region_id": delivery_region_id,
			"total_units": total_u,
			"discovery": discovery_info,
			"summary": summary,
		})
		if emit_signals:
			notification_posted.emit(summary, "success" if (outcome == "delivered" or outcome == "discovered" or outcome == "landed_base_founded") else "warning")

	if autosave_on_combat:
		save_game()
	if emit_signals:
		marches_updated.emit()
		state_changed.emit()
	return results


func dispatch_exploration_march(
	origin_region_id: String,
	target_region_id: String,
	units: Dictionary = {"flank": 1},
	clan_id: String = "clan_circulo_ceniza",
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	## Envía exploradores desde una región descubierta y propia hacia una región en niebla (tiempo real).
	var orig := map.get_region(origin_region_id)
	var targ := map.get_region(target_region_id)
	if orig.is_empty() or targ.is_empty():
		return {"ok": false, "reason": "Región de origen o destino no encontrada."}
	if not map.is_region_discovered(origin_region_id, clan_id):
		return {"ok": false, "reason": "El origen debe estar descubierto."}
	if map.get_region_clan_id(orig) != clan_id:
		return {"ok": false, "reason": "Solo puedes despachar exploradores desde una región controlada por tu clan."}

	var norm_units := MarchSystem.normalize_units(units)
	var slots := MarchSystem.units_to_garrison_slots(norm_units)
	var total_send := MarchSystem.get_total_units(norm_units)
	if total_send <= 0:
		return {"ok": false, "reason": "Selecciona al menos 1 unidad exploradora."}

	var orig_g: Dictionary = orig.get("garrison", {})
	var orig_total := int(orig_g.get("front", 0)) + int(orig_g.get("ranged", 0)) + int(orig_g.get("flank", 0)) + int(orig_g.get("legendary", 0))
	if orig_total - total_send < 1:
		return {"ok": false, "reason": "Deja al menos 1 unidad defendiendo %s." % str(orig.get("name", origin_region_id))}
	for k in ["front", "ranged", "flank", "legendary"]:
		if int(slots.get(k, 0)) > int(orig_g.get(k, 0)):
			return {"ok": false, "reason": "Tropas insuficientes (%s) en %s para explorar." % [k, str(orig.get("name", origin_region_id))]}

	var created := marches.create_march(clan_id, orig, targ, norm_units, current_weather, custom_now_unix, rng_seed, "explore")
	if not bool(created.get("ok", false)):
		return created

	for k in ["front", "ranged", "flank", "legendary"]:
		orig_g[k] = maxi(0, int(orig_g.get(k, 0)) - int(slots.get(k, 0)))
	orig["garrison"] = orig_g

	var m: Dictionary = created["march"]
	var msg := "EXPLORACIÓN INICIADA: %s -> región en niebla (%s) · %.0f km · ETA %s" % [
		str(m["origin_name"]),
		target_region_id,
		float(m["distance_km"]),
		str(m["eta_short"]),
	]
	_add_chronicle(msg)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(msg, "info")
	marches_updated.emit()
	state_changed.emit()
	return {"ok": true, "march": m, "eta": created["eta"], "message": msg}


func upgrade_clan_base() -> Dictionary:
	var res := clan.upgrade_base_level()
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "No se pudo mejorar la Base.")), "warning")
		return res
	_add_chronicle(str(res["message"]))
	if autosave_on_combat:
		save_game()
	notification_posted.emit(str(res["message"]), "success")
	state_changed.emit()
	return res


func anchor_region(region_id: String, clan_id: String = "clan_circulo_ceniza") -> Dictionary:
	var res := map.anchor_region(region_id, clan_id, cycle)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "No se pudo anclar la región.")), "warning")
		return res
	_add_chronicle(str(res["message"]))
	if autosave_on_combat:
		save_game()
	notification_posted.emit(str(res["message"]), "info")
	state_changed.emit()
	return res


func get_operational_origin_region_id() -> String:
	return clan.get_operational_origin_region_id(map)


func enqueue_landing_ship_construction(custom_now_unix: int = -1, rng_seed: int = 0) -> Dictionary:
	## Construye un Barco de Desembarco (Madera + Oro) en la cola UNIX compartida desde Isla Santuario / origen operativo.
	var cost := clan.get_landing_ship_cost()
	if clan.wood < int(cost["wood"]) or clan.gold < int(cost["gold"]):
		var msg_fail := "Recursos insuficientes para Barco de Desembarco (requiere %d Madera y %d Oro)." % [int(cost["wood"]), int(cost["gold"])]
		notification_posted.emit(msg_fail, "warning")
		return {"ok": false, "code": "INSUFFICIENT_RESOURCES", "reason": msg_fail}
	var origin_id := get_operational_origin_region_id()
	var slots_cap := maxi(1, clan.get_total_production_slots())
	var res := production_queue.enqueue_landing_ship(origin_id, slots_cap, 1200, custom_now_unix, rng_seed)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "Cola llena.")), "warning")
		return res
	clan.wood -= int(cost["wood"])
	clan.gold -= int(cost["gold"])
	var j: Dictionary = res["job"]
	var msg := "ASTILLERO SANTUARIO: Barco de Desembarco en cola (-%d Madera, -%d Oro) · ETA %s" % [
		int(cost["wood"]), int(cost["gold"]), MarchSystem.format_eta_short(int(j["duration_sec"]))
	]
	_add_chronicle(msg)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(msg, "info")
	production_queue_updated.emit()
	state_changed.emit()
	return {"ok": true, "job": j, "message": msg}


func dispatch_naval_landing(
	target_coastal_region_id: String,
	units: Dictionary = {"front": 1},
	clan_id: String = "clan_circulo_ceniza",
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	## Lanza una marcha naval en tiempo real desde Isla Santuario hacia cualquier región costera de Zora.
	if clan.landing_ships < 1:
		return {"ok": false, "code": "NO_LANDING_SHIP", "reason": "Necesitas construir un Barco de Desembarco en Isla Santuario antes de zarpar."}
	var orig := map.get_region(GameData.SANCTUARY_REGION_ID)
	var targ := map.get_region(target_coastal_region_id)
	if orig.is_empty() or targ.is_empty():
		return {"ok": false, "reason": "Isla Santuario o costa destino no encontrada."}
	if not map.is_coastal_region(targ):
		return {"ok": false, "code": "NOT_COASTAL", "reason": "El desembarco naval solo puede apuntar a regiones costeras de Zora."}

	var norm_units := MarchSystem.normalize_units(units)
	if MarchSystem.get_total_units(norm_units) <= 0:
		norm_units = {"front": 1}
	var created := marches.create_march(clan_id, orig, targ, norm_units, current_weather, custom_now_unix, rng_seed, "naval_landing")
	if not bool(created.get("ok", false)):
		return created

	clan.landing_ships -= 1
	var m: Dictionary = created["march"]
	var msg := "DESEMBARCO NAVAL INICIADO: Isla Santuario -> %s · %.0f km · ETA %s" % [
		str(m["target_name"]), float(m["distance_km"]), str(m["eta_short"])
	]
	_add_chronicle(msg)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(msg, "info")
	marches_updated.emit()
	state_changed.emit()
	return {"ok": true, "march": m, "eta": created["eta"], "message": msg}


func launch_anchored_incursion(region_id: String, rng_seed: int = 0) -> Dictionary:
	## Lanza una incursión de materiales desde una región anclada o desde Isla Santuario si el clan no tiene regiones en Zora.
	var r := map.get_region(region_id)
	if r.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var is_sanctuary_refuge := (region_id == GameData.SANCTUARY_REGION_ID and get_operational_origin_region_id() == GameData.SANCTUARY_REGION_ID)
	if not is_sanctuary_refuge and not map.is_region_anchored(region_id, "clan_circulo_ceniza", clan.base_region_id, clan.get_base_build_radius()):
		return {"ok": false, "code": "NOT_ANCHORED", "reason": "Solo las regiones ancladas (o Isla Santuario sin territorio) habilitan incursiones de materiales."}
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed > 0 else int(abs(hash("%s:%d:%d" % [region_id, cycle, invocator.bond])) % 999999) + 1
	var success := rng.randf() < 0.78
	var loot := {"stone": 0, "wood": 0, "crystal": 0, "gold": 0}
	if success:
		loot["stone"] = 6 + (rng.randi() % 5)
		loot["wood"] = 5 + (rng.randi() % 5)
		loot["crystal"] = map.get_region_crystal_yield(r) + (rng.randi() % 3)
		loot["gold"] = 4 + (rng.randi() % 4)
		clan.stone += int(loot["stone"])
		clan.wood += int(loot["wood"])
		clan.crystal += int(loot["crystal"])
		clan.gold += int(loot["gold"])
	if map.anchored_regions.has(region_id):
		var a: Dictionary = map.anchored_regions[region_id]
		a["incursions_launched"] = int(a.get("incursions_launched", 0)) + 1
	var summary := (
		"INCURSIÓN ANCLADA (%s): Éxito · +%d Piedra, +%d Madera, +%d Cristal, +%d Oro." % [
			str(r.get("name", region_id)), int(loot["stone"]), int(loot["wood"]), int(loot["crystal"]), int(loot["gold"])
		]
		if success
		else "INCURSIÓN ANCLADA (%s): Sin botín (patrulla rival en la zona)." % str(r.get("name", region_id))
	)
	_add_chronicle(summary)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(summary, "success" if success else "warning")
	state_changed.emit()
	return {"ok": true, "success": success, "loot": loot, "rng_seed": rng.seed, "summary": summary}


func build_summon_relay(region_id: String) -> Dictionary:
	var b_chk := map.can_build_in_region(region_id, "clan_circulo_ceniza", clan.base_region_id, clan.get_base_build_radius())
	if not bool(b_chk.get("ok", false)):
		notification_posted.emit(str(b_chk.get("reason", "Construcción bloqueada.")), "warning")
		return b_chk
	var res := clan.build_summon_relay(region_id)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "No se pudo construir el Relé.")), "warning")
		return res
	_add_chronicle(str(res["message"]))
	if autosave_on_combat:
		save_game()
	notification_posted.emit(str(res["message"]), "success")
	production_queue_updated.emit()
	state_changed.emit()
	return res


func enqueue_unit_production(
	raw_unit_id: String,
	count: int = 1,
	source_id: String = "base",
	custom_now_unix: int = -1,
	rng_seed: int = 0
) -> Dictionary:
	var target_region := clan.base_region_id
	var speed_bonus := 0.0
	if source_id.begins_with("relay:"):
		var r_id := source_id.substr(6)
		if not clan.summon_relays.has(r_id):
			return {"ok": false, "reason": "No existe un Relé de Invocación en %s." % r_id}
		target_region = r_id
		speed_bonus = float((clan.summon_relays[r_id] as Dictionary).get("queue_speed_bonus", 0.15))

	var res := production_queue.enqueue_unit(
		raw_unit_id,
		count,
		source_id,
		target_region,
		clan.get_total_production_slots(),
		speed_bonus,
		custom_now_unix,
		rng_seed
	)
	if not bool(res.get("ok", false)):
		notification_posted.emit(str(res.get("reason", "Cola llena.")), "warning")
		return res
	var j: Dictionary = res["job"]
	var msg := "COLA DE GENERACIÓN: %dx %s (%s) · ETA %s" % [
		int(j["count"]),
		str(j["unit_name"]),
		source_id,
		MarchSystem.format_eta_short(int(j["duration_sec"])),
	]
	_add_chronicle(msg)
	if autosave_on_combat:
		save_game()
	notification_posted.emit(msg, "info")
	production_queue_updated.emit()
	state_changed.emit()
	return res


func process_production_queue(custom_now_unix: int = -1, emit_signals: bool = true) -> Array[Dictionary]:
	var due := production_queue.collect_due_jobs(custom_now_unix)
	if due.is_empty():
		return []
	var delivered: Array[Dictionary] = []
	for j in due:
		var jtype := str(j.get("job_type", "unit"))
		var uid := str(j.get("unit_id", "base"))
		var cnt := int(j.get("count", 1))
		var rid := str(j.get("region_id", clan.base_region_id))
		var summary := ""
		if jtype == "landing_ship":
			clan.landing_ships += cnt
			summary = "BARCO DE DESEMBARCO LISTO: +%d barco disponible en Isla Santuario (total: %d)." % [cnt, clan.landing_ships]
		else:
			var reg := map.get_region(rid)
			if reg.is_empty():
				reg = map.get_region(clan.base_region_id)
			if not reg.is_empty():
				var slots := MarchSystem.units_to_garrison_slots({uid: cnt})
				var rg: Dictionary = reg.get("garrison", {})
				for k in ["front", "ranged", "flank", "legendary"]:
					rg[k] = int(rg.get(k, 0)) + int(slots.get(k, 0))
				reg["garrison"] = rg
			summary = "GENERACIÓN COMPLETADA: %dx %s desplegados en %s." % [
				cnt, str(j.get("unit_name", uid)), str(reg.get("name", rid))
			]
		_add_chronicle(summary)
		delivered.append({"job_id": str(j["id"]), "job_type": jtype, "unit_id": uid, "count": cnt, "region_id": rid, "summary": summary})
		if emit_signals:
			notification_posted.emit(summary, "success")
	if autosave_on_combat:
		save_game()
	if emit_signals:
		production_queue_updated.emit()
		state_changed.emit()
	return delivered


func trigger_caravan_ambush(route_id: String, attacker_clan_id: String = "legion_hollin", rng_seed: int = 0) -> Dictionary:
	var res := trade.resolve_caravan_ambush(route_id, attacker_clan_id, rng_seed, map, clan, cycle)
	if not bool(res.get("ok", false)):
		return res
	_add_chronicle(str(res["summary"]))
	if autosave_on_combat:
		save_game()
	notification_posted.emit(str(res["summary"]), "danger" if bool(res["ambush_success"]) else "info")
	state_changed.emit()
	return res


func _emit_siege_and_reinforcement_events(events: Array) -> void:
	for raw_ev in events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev
		var kind := str(ev.get("kind", ""))
		var summary := str(ev.get("summary", ""))
		var ev_cycle := int(ev.get("cycle", cycle))
		if ev_cycle < 0:
			ev_cycle = cycle
		if summary != "":
			_add_chronicle(summary)
		var is_reinf := kind.begins_with("reinforcement_")
		trade.trade_reports.push_front({
			"cycle": ev_cycle,
			"severity": str(ev.get("severity", "warning")),
			"kind": kind,
			"route_name": "Refuerzos en Tránsito" if is_reinf else "Banderas de Asedio",
			"region_name": str(ev.get("region_name", ev.get("target_region_name", "Zora"))),
			"summary": summary,
		})
		if trade.trade_reports.size() > 60:
			trade.trade_reports.resize(60)
		if is_reinf:
			reinforcement_updated.emit(ev)
		else:
			siege_banner_updated.emit(ev)


func fortify_region(region_id: String) -> Dictionary:
	var region := map.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	var cost_stone := clan.get_fortify_stone_cost(int(region.get("fortification", 0)))
	if clan.stone < cost_stone:
		var msg := "Piedra insuficiente en la Reserva del Clan (%d/%d)." % [clan.stone, cost_stone]
		notification_posted.emit(msg, "warning")
		return {"ok": false, "reason": msg}

	var res := map.fortify_region(region_id)
	if bool(res["ok"]):
		clan.stone -= cost_stone
		forum.record_action("fortify_region", {"region_id": region_id, "level": int(res["new_level"])}, cycle)
		_add_chronicle("Defensas reforzadas en %s (Fortificación Nv.%d, -%d Piedra)." % [
			str(res["region_name"]),
			int(res["new_level"]),
			cost_stone,
		])
		notification_posted.emit("Fortificación de %s subida a Nv.%d." % [str(res["region_name"]), int(res["new_level"])], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func upgrade_building(building_id: String) -> Dictionary:
	if not governance.can_execute_high_impact_directly():
		var cfg: Dictionary = GameData.CLAN_BUILDINGS.get(building_id, {})
		var b_name := str(cfg.get("name", building_id))
		var next_lv := int(clan.buildings.get(building_id, 1)) + 1
		var prop_res := create_clan_proposal(
			"upgrade_building",
			"Mejorar %s a Nivel %d" % [b_name, next_lv],
			{"building_id": building_id}
		)
		prop_res["queued_as_proposal"] = true
		return prop_res
	return _execute_upgrade_building_direct(building_id)


func _execute_upgrade_building_direct(building_id: String) -> Dictionary:
	var res := clan.upgrade_building(building_id)
	if bool(res["ok"]):
		invocator.max_bond = 6 + int(clan.buildings.get("bastion", 1))
		forum.record_action("upgrade_building", {"building_id": building_id, "level": int(res["new_level"])}, cycle)
		_add_chronicle("Base del Clan: %s mejorado a Nivel %d." % [str(res["building_name"]), int(res["new_level"])])
		notification_posted.emit("%s ahora es Nivel %d." % [str(res["building_name"]), int(res["new_level"])], "success")
		state_changed.emit()
	else:
		notification_posted.emit(str(res["reason"]), "warning")
	return res


func get_cycle_projection() -> Dictionary:
	return clan.calculate_cycle_projection(
		map,
		trade,
		invocator.get_used_food_slots(),
		rituals.get_node_yield_multiplier(),
		rituals.get_trade_risk_multiplier(),
		era_events.get_modifiers(),
		int(invocator.get_profile().get("food_cap_bonus", 0))
	)


func advance_cycle(forced_trade_roll: float = -1.0) -> Dictionary:
	if _resolving_cycle:
		return {"ok": false, "reason": "Ya existe una resolución de ciclo en curso."}

	# Separación estricta de fase: bloquea nuevas acciones de jugador mientras se resuelve el ciclo/asedio
	_resolving_cycle = true
	forum.turn_phase = "cycle_resolution"

	var proj := get_cycle_projection()
	clan.apply_territory_cycle(proj)

	# 0.5 Producción de Subzonas: Parcial = solo recurso básico (sin Maná ni Esencia); Completo = Bono Regional (+Maná, +Esencia, +extra)
	var sub_prod: Dictionary = proj.get("subzones", map.get_subzone_production_totals("clan_circulo_ceniza"))
	var crystal_gain := 0
	for pr in map.get_player_regions():
		var prid := str(pr["id"])
		crystal_gain += maxi(0, map.get_region_crystal_yield(pr) - clan.get_relay_extraction_penalty(prid))
	clan.crystal += crystal_gain
	clan.add_resources({
		"food": int(sub_prod.get("food", 0)),
		"stone": int(sub_prod.get("stone", 0)),
		"wood": int(sub_prod.get("wood", 0)),
	})

	# 1. Comercio espejo, mantenimiento de flota en Madera e interceptaciones (Flujo de Cinerum + Evento de Era)
	var era_mods := era_events.get_modifiers()
	var trade_res := trade.resolve_cycle(cycle, map, clan, forced_trade_roll, rituals.get_trade_risk_multiplier(), era_mods)
	var delivered: Dictionary = trade_res["delivered"]
	var terr: Dictionary = proj["territory"]

	var actual_net := {
		"food": int(terr["food"]) + int(delivered["food"]) + int(sub_prod.get("food", 0)) - int(proj["food_upkeep"]),
		"stone": int(terr["stone"]) + int(delivered["stone"]) + int(sub_prod.get("stone", 0)),
		"wood": int(terr["wood"]) + int(delivered["wood"]) + int(sub_prod.get("wood", 0)) - int(trade_res["wood_upkeep"]),
		"gold": int(terr["gold"]) + int(delivered["gold"]),
		"crystal": crystal_gain,
		"essence": int(terr["essence"]) + int(delivered["essence"]) + int(sub_prod.get("essence", 0)),
	}

	# 2. Invocador: Maná/Esencia (sumando Maná de Control Completo de Macro-Regiones) y desgaste gradual si excede límite de Alimento
	var current_food_cap := get_summon_limit()
	var inv_res := invocator.advance_cycle(
		int(actual_net["essence"]),
		int(clan.buildings.get("bastion", 1)),
		current_food_cap
	)
	var full_ctrl_mana := int(sub_prod.get("mana", 0))
	if full_ctrl_mana > 0:
		invocator.mana = mini(invocator.max_mana, invocator.mana + full_ctrl_mana)
		inv_res["mana_gained"] = int(inv_res.get("mana_gained", 0)) + full_ctrl_mana

	# 3. Incursiones del Invocador y reliquias temporales
	var inc_res := incursions.advance_cycle(invocator, clan, float(era_mods.get("incursion_essence_mult", 1.0)))
	var inc_resolved: Dictionary = inc_res.get("resolved", {})
	if not inc_resolved.is_empty():
		_add_chronicle(str(inc_resolved["summary"]))
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "success" if bool(inc_resolved["success_full"]) else "warning",
			"kind": "incursion_resolved",
			"route_name": "Incursión del Invocador",
			"region_name": str(inc_resolved["name"]),
			"summary": str(inc_resolved["summary"]),
		})
	for exp_rel in inc_res.get("expired_relics", []):
		_add_chronicle("Reliquia agotada: %s." % str(exp_rel))

	# 4. Ventana de asentamiento de Base del Clan
	var base_tick := clan.tick_base_settlement(map)
	for b_ev in base_tick["events"]:
		_add_chronicle(str(b_ev))

	# 5. Mapa, Banderas de Asedio (>=100% antes de decadencia), Refuerzos en tránsito y presión rival
	var map_res := map.advance_cycle(cycle)
	var siege_cycle_events: Array = map_res.get("siege_events", [])
	var reinf_cycle_events: Array = map_res.get("reinforcement_events", [])
	_emit_siege_and_reinforcement_events(siege_cycle_events)
	_emit_siege_and_reinforcement_events(reinf_cycle_events)

	var base_siege_res: Dictionary = {}
	if not clan.is_exiled() and not clan.is_settling() and not bool(base_tick.get("settled", false)):
		var br := map.get_region(clan.base_region_id)
		if not br.is_empty() and int(br.get("truce_cycles", 0)) == 0 and map.is_region_threatened_by_rival(clan.base_region_id):
			if rituals.is_rival_siege_suppressed():
				_add_chronicle("Eclipse de Hollín frenó el asedio rival sobre %s este ciclo." % str(br["name"]))
			else:
				base_siege_res = apply_rival_siege_on_base(56)

	# 6. Avance de duración y recargas de Rituales Globales
	var rit_res := rituals.advance_cycle()
	for exp_rit in rit_res.get("expired", []):
		_add_chronicle("Ritual global finalizado: %s." % str(exp_rit))

	cycle += 1
	if cycle > GameData.SEASON_LENGTH_CYCLES:
		season += 1
		cycle = 1
		forum.season_id = "S%d-MUNDUS-CINERUM" % season
		_add_chronicle("=== NUEVA TEMPORADA %d EN ZORA ===" % season)

	# Rotación determinista de Clima (Sol, Lluvia, Nublado, Nieve) y Reloj Multi-Luna / Eclipses Erráticos
	var w_idx := GameData.WEATHER_ORDER.find(current_weather)
	current_weather = GameData.WEATHER_ORDER[(w_idx + 1) % GameData.WEATHER_ORDER.size()]
	var lunar_tick := lunar.advance_cycle(season, cycle)
	current_time_of_day = str(lunar_tick["time_of_day"])
	if bool(lunar_tick.get("eclipse_started", false)):
		_add_chronicle("ECLIPSE ERRÁTICO: las tres lunas de Zora oscurecen el cielo (Noche +8%%, Neutros +3%%, Día -4%%, Clima/Bioma x1.25).")
	elif bool(lunar_tick.get("eclipse_ended", false)):
		_add_chronicle("Eclipse Errático disipado: las lunas de Zora retornan a %s." % lunar.get_state_display_name())

	# 7. Eventos de Era periódicos (resueltos estrictamente dentro de cycle_resolution)
	var era_res := era_events.resolve_cycle(cycle, map)
	var era_expired := str(era_res.get("expired", ""))
	if era_expired != "":
		_add_chronicle("Evento de Era finalizado: %s." % era_expired)
	var era_started: Dictionary = era_res.get("started", {})
	if not era_started.is_empty():
		_add_chronicle(str(era_started["summary"]))
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": str(era_started.get("severity", "warning")),
			"kind": "era_event",
			"route_name": "Evento de Era",
			"region_name": str(era_started.get("affected_region", "Zora")),
			"summary": str(era_started["summary"]),
		})

	var trade_events: Array = trade_res["events"]
	for ev in trade_events:
		_add_chronicle("COMERCIO: %s" % str(ev["summary"]))

	var world_events: Array = map_res["world_events"]
	for we in world_events:
		_add_chronicle(str(we))

	if bool(inv_res.get("food_overload", false)):
		var starved: Array = inv_res.get("starved_creatures", [])
		var food_msg := "DÉFICIT DE ALIMENTO (%d/%d): desgaste gradual (-%d%% HP) en tus criaturas%s." % [
			invocator.get_used_food_slots(),
			current_food_cap,
			int(inv_res["attrition_pct"]),
			(" · dispersada: %s" % ", ".join(starved)) if not starved.is_empty() else "",
		]
		_add_chronicle(food_msg)
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "warning",
			"kind": "food_attrition",
			"route_name": "Sustento del Clan",
			"region_name": "Reserva de Alimento",
			"summary": food_msg,
		})

	forum.clear_cycle_locks()
	forum.turn_phase = "action_window"
	_resolving_cycle = false
	forum.record_action("advance_cycle", {"cycle": cycle, "season": season}, cycle)
	forum.last_sync_cycle = cycle

	var summary := {
		"season": season,
		"cycle": cycle,
		"net": actual_net,
		"trade_delivered": delivered,
		"operating_routes": int(trade_res["operating_routes"]),
		"cut_routes": int(trade_res["cut_routes"]),
		"trade_events": trade_events,
		"world_events": world_events,
		"incursion_resolved": inc_resolved,
		"expired_rituals": rit_res.get("expired", []),
		"era_event_started": era_started,
		"era_event_expired": era_expired,
		"food_overload": bool(inv_res.get("food_overload", false)),
		"base_siege": base_siege_res,
		"base_status": clan.base_status,
		"mana_gained": int(inv_res["mana_gained"]),
		"ended_truces": map_res["ended_truces"],
		"replenished_units": int(map_res["replenished_units"]),
		"siege_events": siege_cycle_events,
		"reinforcement_events": reinf_cycle_events,
		"subzone_production": sub_prod,
		"weather": current_weather,
		"time_of_day": current_time_of_day,
	}

	_add_chronicle(
		"Ciclo %d: %+d Alim, %+d Piedra, %+d Madera, %+d Oro, %+d Esencia (%d rutas espejo · +%d Maná)." % [
			cycle,
			int(actual_net["food"]),
			int(actual_net["stone"]),
			int(actual_net["wood"]),
			int(actual_net["gold"]),
			int(actual_net["essence"]),
			int(trade_res["operating_routes"]),
			int(inv_res["mana_gained"]),
		]
	)
	var ended_truces: Array = map_res["ended_truces"]
	if not ended_truces.is_empty():
		_add_chronicle("Tregua finalizada en: %s." % ", ".join(ended_truces))

	save_game()

	var notice_sev := "info"
	var notice_msg := "Ciclo %d iniciado · %d rutas comerciales espejo liquidadas." % [cycle, int(trade_res["operating_routes"])]
	if not inc_resolved.is_empty():
		notice_sev = "success" if bool(inc_resolved["success_full"]) else "warning"
		notice_msg = str(inc_resolved["summary"])
	elif bool(inv_res.get("food_overload", false)):
		notice_sev = "warning"
		notice_msg = "Ciclo %d · Déficit de Alimento: desgaste gradual (-%d%% HP) en invocaciones." % [cycle, int(inv_res["attrition_pct"])]
	elif not trade_events.is_empty():
		var first_ev: Dictionary = trade_events[0]
		notice_sev = str(first_ev.get("severity", "warning"))
		notice_msg = "Ciclo %d · %s" % [cycle, str(first_ev["summary"])]
	notification_posted.emit(notice_msg, notice_sev)

	sync_updated.emit(get_sync_status_info())
	cycle_advanced.emit(summary)
	state_changed.emit()
	return summary


# ---------------------------------------------------------------------------
# Sincronización multijugador por temporadas (confirmación optimista / reconciliación)
# ---------------------------------------------------------------------------
func set_sync_mode(new_mode: String) -> void:
	sync_adapter.set_mode(new_mode)
	if new_mode == SeasonSyncAdapter.MODE_OFFLINE:
		forum.sync_status = SeasonSyncAdapter.STATUS_OFFLINE
	elif forum.pending_actions.is_empty():
		forum.sync_status = SeasonSyncAdapter.STATUS_SYNCED
	else:
		forum.sync_status = SeasonSyncAdapter.STATUS_PENDING
	notification_posted.emit("Sincronización cambiada a modo %s." % sync_adapter.get_mode_label(), "info")
	sync_updated.emit(get_sync_status_info())
	state_changed.emit()


func cycle_sync_mode() -> void:
	if sync_adapter.mode == SeasonSyncAdapter.MODE_LOCAL_SIM:
		set_sync_mode(SeasonSyncAdapter.MODE_OFFLINE)
	else:
		set_sync_mode(SeasonSyncAdapter.MODE_LOCAL_SIM)


func get_sync_status_info() -> Dictionary:
	var mode_label := sync_adapter.get_mode_label()
	var pending_n := forum.pending_actions.size()
	var st := forum.sync_status
	if sync_adapter.mode == SeasonSyncAdapter.MODE_OFFLINE:
		st = SeasonSyncAdapter.STATUS_OFFLINE
	return {
		"mode": sync_adapter.mode,
		"mode_label": mode_label,
		"status": st,
		"revision": forum.revision,
		"last_synced_revision": forum.last_synced_revision,
		"pending_count": pending_n,
		"reconciled_conflicts": forum.reconciled_conflicts_count,
		"turn_phase": forum.turn_phase,
		"season_id": forum.season_id,
		"world_id": forum.world_id,
	}


func sync_with_server() -> Dictionary:
	## Envía pending_actions al adaptador de red; confirma acciones optimistas o reconcilia
	## descargando y aplicando el snapshot autoritativo si existe conflicto de revisión o concurrencia.
	if _resolving_cycle:
		return {"ok": false, "code": "CYCLE_RESOLVING", "reason": "Espera a que termine la resolución de ciclo."}

	var envelope := sync_adapter.build_action_envelope(
		forum.season_id,
		forum.world_id,
		forum.clan_id,
		forum.player_id,
		forum.last_synced_revision,
		forum.revision,
		cycle,
		forum.pending_actions,
		export_season_snapshot()
	)
	var resp := sync_adapter.push_actions(envelope)
	var code := str(resp.get("code", ""))

	if bool(resp.get("ok", false)):
		var srv_rev := int(resp.get("server_revision", forum.revision))
		var accepted_n := int(resp.get("accepted_count", 0))
		forum.mark_actions_confirmed(srv_rev, cycle)
		save_game()
		notification_posted.emit("Sincronizado (%s · Rev.%d · %d acciones confirmadas)." % [
			sync_adapter.get_mode_label(), srv_rev, accepted_n
		], "success")
		sync_updated.emit(get_sync_status_info())
		state_changed.emit()
		return {
			"ok": true,
			"reconciled": false,
			"code": code,
			"server_revision": srv_rev,
			"accepted_count": accepted_n,
		}

	if code == "OFFLINE" or code == "REMOTE_NOT_CONFIGURED":
		forum.sync_status = SeasonSyncAdapter.STATUS_OFFLINE
		notification_posted.emit(str(resp.get("reason", "Modo offline.")), "info")
		sync_updated.emit(get_sync_status_info())
		state_changed.emit()
		return resp

	# Conflicto de revisión o bloqueo de concurrencia -> rechazar acciones obsoletas y reconciliar con snapshot autoritativo
	if code == "REVISION_CONFLICT" or code == "CONCURRENCY_LOCK":
		var rejected_actions: Array = resp.get("rejected_actions", [])
		var auth_snap: Dictionary = resp.get("authoritative_snapshot", {})
		var srv_rev := int(resp.get("server_revision", forum.revision))
		var prev_conflicts := forum.reconciled_conflicts_count

		if not auth_snap.is_empty():
			import_season_snapshot(auth_snap, false)

		forum.revision = maxi(forum.revision, srv_rev)
		forum.last_synced_revision = srv_rev
		forum.pending_actions.clear()
		forum.reconciled_conflicts_count = prev_conflicts + 1
		forum.sync_status = SeasonSyncAdapter.STATUS_SYNCED

		var rec_msg := "RECONCILIACIÓN (%s): estado actualizado a Rev.%d del servidor (%d acción(es) locales descartadas por conflicto)." % [
			code, srv_rev, rejected_actions.size()
		]
		_add_chronicle(rec_msg)
		trade.trade_reports.push_front({
			"cycle": cycle,
			"severity": "warning",
			"kind": "sync_reconciled",
			"route_name": "Sincronización de Temporada",
			"region_name": forum.world_id,
			"summary": rec_msg,
		})
		save_game()
		notification_posted.emit("Conflicto resuelto: estado reconciliado a Rev.%d." % srv_rev, "warning")
		sync_updated.emit(get_sync_status_info())
		state_changed.emit()
		return {
			"ok": false,
			"reconciled": true,
			"code": code,
			"server_revision": srv_rev,
			"rejected_count": rejected_actions.size(),
			"reason": str(resp.get("reason", rec_msg)),
		}

	notification_posted.emit(str(resp.get("reason", "Error de sincronización.")), "warning")
	sync_updated.emit(get_sync_status_info())
	state_changed.emit()
	return resp


func pull_authoritative_snapshot() -> Dictionary:
	var resp := sync_adapter.pull_snapshot(forum.season_id, forum.world_id)
	if not bool(resp.get("ok", false)):
		notification_posted.emit(str(resp.get("reason", "No se pudo descargar snapshot.")), "warning")
		return resp
	var snap: Dictionary = resp.get("snapshot", {})
	if import_season_snapshot(snap, false):
		var srv_rev := int(resp.get("server_revision", forum.revision))
		forum.mark_actions_confirmed(srv_rev, cycle)
		save_game()
		notification_posted.emit("Snapshot autoritativo aplicado (Rev.%d)." % srv_rev, "success")
		sync_updated.emit(get_sync_status_info())
		state_changed.emit()
		return {"ok": true, "server_revision": srv_rev}
	return {"ok": false, "reason": "Snapshot incompatible."}


# ---------------------------------------------------------------------------
# Sesión multijugador (3 jugadores humanos + IA) y ajustes en caliente (Host/Debug)
# ---------------------------------------------------------------------------
func setup_multi_human_session(players: Array, new_host_id: String = "", enable_host_debug: bool = true) -> Dictionary:
	## Inicializa una sesión compartida con N jugadores humanos (p.ej. 3) + IA rival.
	if players.is_empty():
		return {"ok": false, "reason": "Se requiere al menos un jugador humano."}
	human_sessions.clear()
	var first_id := ""
	for p_raw in players:
		if not (p_raw is Dictionary):
			continue
		var p: Dictionary = p_raw
		var pid := str(p.get("player_id", "")).strip_edges()
		if pid == "":
			continue
		var pname := str(p.get("name", pid))
		var cid := str(p.get("clan_id", "clan_circulo_ceniza"))
		var prof_id := str(p.get("profile_id", "ash_necromancer"))
		if not GameData.INVOCATOR_PROFILES.has(prof_id):
			prof_id = "ash_necromancer"

		var temp_inv := InvocatorSystem.new()
		temp_inv.reset_defaults()
		temp_inv.invocator_name = pname
		temp_inv.set_profile(prof_id)
		var custom_plan: Variant = p.get("round_troop_plan", [])
		if custom_plan is Array and not (custom_plan as Array).is_empty():
			temp_inv.set_round_troop_plan(custom_plan as Array)

		human_sessions[pid] = {
			"player_id": pid,
			"name": pname,
			"clan_id": cid,
			"clan_name": str(p.get("clan_name", clan.clan_name)),
			"clan_tag": str(p.get("clan_tag", clan.clan_tag)),
			"clan_banner_id": str(p.get("clan_banner_id", clan.clan_banner_id)),
			"banner_config": GameData.normalize_banner_config(p.get("banner_config", clan.banner_config)),
			"connected": bool(p.get("connected", true)),
			"invocator": temp_inv.to_dict(),
		}
		if first_id == "":
			first_id = pid

	if first_id == "":
		return {"ok": false, "reason": "Ningún jugador válido en la lista."}

	host_player_id = new_host_id if (new_host_id != "" and human_sessions.has(new_host_id)) else first_id
	host_debug_enabled = enable_host_debug
	active_human_id = ""
	switch_active_human(first_id)
	_add_chronicle("SESIÓN MULTIJUGADOR: %d jugadores humanos conectados contra la IA (Host: %s)." % [human_sessions.size(), host_player_id])
	if autosave_on_combat:
		save_game()
	state_changed.emit()
	return {"ok": true, "player_count": human_sessions.size(), "host_player_id": host_player_id, "active_human_id": active_human_id}


func can_found_clan(target_region_id: String = "") -> Dictionary:
	## Requisito configurable para desbloquear la fundación/personalización de Clan dentro de la partida.
	## Si se indica target_region_id, exige región descubierta, terrestre y sin Base/ocupación rival.
	if target_region_id != "":
		var r := map.get_region(target_region_id)
		if r.is_empty():
			return {"ok": false, "code": "REGION_NOT_FOUND", "reason": "Región objetivo no encontrada."}
		if not map.is_region_discovered(target_region_id, "clan_circulo_ceniza"):
			return {"ok": false, "code": "REGION_UNDISCOVERED", "reason": "No puedes fundar un clan en una región aún en niebla. Explórala primero."}
		if map.is_sea_region(r):
			return {"ok": false, "code": "REGION_IS_SEA", "reason": "No puedes fundar una Base de Clan en mar."}
		var b_info := map.has_any_clan_base(target_region_id, "")
		if bool(b_info.get("is_rival", false)):
			return {
				"ok": false,
				"code": "RIVAL_BASE_EXISTS",
				"occupant_clan": str(b_info.get("clan_name", "Rival")),
				"reason": "Bloqueado: ya existe una Base de clan rival (%s) en %s." % [str(b_info.get("clan_name", "Rival")), str(r.get("name", target_region_id))],
			}
		var owner_str := str(r.get("owner", GameData.OWNER_NEUTRAL))
		if owner_str == GameData.OWNER_RIVAL or owner_str == GameData.OWNER_ALLY:
			var o_vis := map.get_region_clan_visual(r)
			return {
				"ok": false,
				"code": "REGION_OCCUPIED",
				"occupant_clan": str(o_vis["name"]),
				"reason": "Bloqueado: %s está ocupada por %s." % [str(r.get("name", target_region_id)), str(o_vis["name"])],
			}
	if clan_founding_unlocked_override:
		return {"ok": true, "reason": ""}
	var missing := PackedStringArray()
	if cycle < GameData.CLAN_FOUNDING_MIN_CYCLE:
		missing.append("Ciclo %d+ (actual %d)" % [GameData.CLAN_FOUNDING_MIN_CYCLE, cycle])
	if map.get_player_regions().size() < GameData.CLAN_FOUNDING_MIN_REGIONS:
		missing.append("%d+ región propia" % GameData.CLAN_FOUNDING_MIN_REGIONS)
	if clan.gold < GameData.CLAN_FOUNDING_MIN_GOLD:
		missing.append("%d Oro en reserva (actual %d)" % [GameData.CLAN_FOUNDING_MIN_GOLD, clan.gold])
	if invocator.bond < GameData.CLAN_FOUNDING_MIN_BOND:
		missing.append("Vínculo %d+ (actual %d)" % [GameData.CLAN_FOUNDING_MIN_BOND, invocator.bond])
	if not missing.is_empty():
		return {"ok": false, "reason": "Requisitos para fundar Clan: " + ", ".join(missing) + "."}
	return {"ok": true, "reason": ""}


func found_or_update_clan(new_clan_name: String, new_clan_tag: String, new_banner_config: Dictionary, target_region_id: String = "") -> Dictionary:
	## Funda o personaliza el Clan desde la pestaña Clan con siglas de 2-3 letras A-Z y estandarte compuesto.
	var chk := can_found_clan(target_region_id)
	if not bool(chk["ok"]):
		return chk
	var res := clan.set_clan_identity(new_clan_name, new_clan_tag, new_banner_config)
	if not bool(res.get("ok", false)):
		return res

	# Actualizar el color/nombre/sigla del clan del jugador en el mapa y en multi_human_session
	var p_col := Color.html(str(clan.banner_config.get("primary_color", "#234C52")))
	map.register_clan("clan_circulo_ceniza", clan.clan_name, GameData.OWNER_PLAYER, p_col.lightened(0.28), clan.clan_tag)
	_sync_active_human_to_store()
	_add_chronicle("CLAN FUNDADO: %s · Estandarte %s (%s / %s)." % [
		clan.get_clan_display_label(),
		str(GameData.BANNER_SHAPES.get(str(clan.banner_config["banner_shape"]), "Escudo")),
		str(clan.banner_config["primary_color"]),
		str(clan.banner_config["secondary_color"]),
	])
	save_game()
	notification_posted.emit("Clan actualizado: %s" % clan.get_clan_display_label(), "success")
	state_changed.emit()
	return res


func configure_login_profile(
	player_id: String,
	alias: String,
	profile_id: String,
	new_clan_name: String = "",
	new_clan_tag: String = "",
	new_clan_banner_id: String = ""
) -> Dictionary:
	## Configura el acceso inicial (alias, player_id autogenerado si viene vacío, arquetipo)
	## sincronizando round_troop_plan (R1-R4) sin romper LEGACY_UNIT_ID_ALIASES.
	var clean_alias := alias.strip_edges()
	if clean_alias.length() < 2 or clean_alias.length() > 28:
		return {"ok": false, "reason": "El nombre del invocador debe tener entre 2 y 28 caracteres."}
	var resolved_pid := player_id.strip_edges()
	if resolved_pid == "":
		resolved_pid = GameData.generate_player_id_from_alias(clean_alias)
	var pid_chk := GameData.validate_player_id(resolved_pid)
	if not bool(pid_chk["ok"]):
		return pid_chk
	if not GameData.INVOCATOR_PROFILES.has(profile_id):
		return {"ok": false, "reason": "Arquetipo desconocido: %s" % profile_id}

	if new_clan_name.strip_edges() != "" or new_clan_tag.strip_edges() != "" or new_clan_banner_id.strip_edges() != "":
		var c_name := new_clan_name if new_clan_name.strip_edges() != "" else clan.clan_name
		var c_tag := new_clan_tag if new_clan_tag.strip_edges() != "" else clan.clan_tag
		var c_ban := new_clan_banner_id if new_clan_banner_id.strip_edges() != "" else clan.clan_banner_id
		var clan_res := clan.set_clan_identity(c_name, c_tag, c_ban)
		if not bool(clan_res.get("ok", false)):
			return clan_res

	var clean_pid := str(pid_chk["value"])
	forum.player_id = clean_pid
	invocator.invocator_name = clean_alias
	invocator.set_profile(profile_id)
	if host_player_id == "" or active_human_id == "":
		host_player_id = clean_pid

	var target_key := active_human_id if (active_human_id != "" and human_sessions.has(active_human_id)) else clean_pid
	if target_key != clean_pid and human_sessions.has(target_key):
		human_sessions.erase(target_key)
	active_human_id = clean_pid
	human_sessions[clean_pid] = {
		"player_id": clean_pid,
		"name": clean_alias,
		"clan_id": forum.clan_id,
		"clan_name": clan.clan_name,
		"clan_tag": clan.clan_tag,
		"clan_banner_id": clan.clan_banner_id,
		"banner_config": clan.banner_config.duplicate(true),
		"connected": true,
		"invocator": invocator.to_dict(),
	}

	var prof := invocator.get_profile()
	_add_chronicle("PERFIL ACTIVO: %s (%s · ID: %s)." % [clean_alias, str(prof["name"]), clean_pid])
	save_game()
	state_changed.emit()
	return {
		"ok": true,
		"player_id": clean_pid,
		"alias": clean_alias,
		"profile_id": profile_id,
		"class_emblem_path": str(prof.get("emblem_path", "")),
		"round_troop_plan": invocator.round_troop_plan.duplicate(),
		"clan_name": clan.clan_name,
		"clan_tag": clan.clan_tag,
		"clan_banner_id": clan.clan_banner_id,
		"banner_config": clan.banner_config.duplicate(true),
	}


func has_saved_game() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func _sync_active_human_to_store() -> void:
	if active_human_id != "" and human_sessions.has(active_human_id):
		var entry: Dictionary = human_sessions[active_human_id]
		entry["invocator"] = invocator.to_dict()
		entry["clan_name"] = clan.clan_name
		entry["clan_tag"] = clan.clan_tag
		entry["clan_banner_id"] = clan.clan_banner_id
		entry["banner_config"] = clan.banner_config.duplicate(true)
		human_sessions[active_human_id] = entry


func switch_active_human(player_id: String) -> bool:
	if not human_sessions.has(player_id):
		return false
	_sync_active_human_to_store()
	active_human_id = player_id
	var entry: Dictionary = human_sessions[player_id]
	invocator.from_dict(entry.get("invocator", {}))
	forum.player_id = player_id
	forum.clan_id = str(entry.get("clan_id", "clan_circulo_ceniza"))
	state_changed.emit()
	return true


func set_human_connected(player_id: String, connected: bool) -> bool:
	if not human_sessions.has(player_id):
		return false
	var entry: Dictionary = human_sessions[player_id]
	entry["connected"] = connected
	human_sessions[player_id] = entry
	state_changed.emit()
	return true


func resolve_multi_human_assault(
	attacker_player_id: String,
	region_id: String,
	subzone_key: String = "",
	shared_rng_seed: int = -1,
	defender_player_id: String = ""
) -> Dictionary:
	## Resuelve un choque sincronizado de 4 rondas bajo un rng_seed común para un jugador humano
	## contra la IA (u otro jugador humano), validando cupo/Esencia y aplicando fallback seguro ante desconexiones.
	_sync_active_human_to_store()
	var region := map.get_region(region_id)
	if region.is_empty():
		return {"ok": false, "reason": "Región no encontrada."}
	if not human_sessions.has(attacker_player_id):
		return {"ok": false, "reason": "Jugador atacante no registrado en la sesión."}

	var atk_entry: Dictionary = human_sessions[attacker_player_id]
	var atk_inv := InvocatorSystem.new()
	atk_inv.from_dict(atk_entry.get("invocator", {}))
	var atk_disconnected := not bool(atk_entry.get("connected", true))
	var atk_ess_budget := maxi(44, atk_inv.essence + 30)
	var atk_food_cap := clampi(get_summon_limit(), 4, 8)
	var atk_valid := CombatResolver.validate_round_plan(
		atk_inv.profile_id,
		atk_inv.round_troop_plan,
		atk_ess_budget,
		atk_food_cap,
		atk_disconnected,
		region,
		current_weather,
		current_time_of_day
	)

	var def_profile_id := CombatResolver.resolve_defender_profile_id(region)
	var def_plan_info: Dictionary
	var def_name := str(GameData.OWNER_NAMES.get(str(region.get("owner", "")), "Guarnición IA"))
	if defender_player_id != "" and human_sessions.has(defender_player_id):
		var def_entry: Dictionary = human_sessions[defender_player_id]
		var def_inv := InvocatorSystem.new()
		def_inv.from_dict(def_entry.get("invocator", {}))
		def_profile_id = def_inv.profile_id
		def_name = str(def_entry.get("name", defender_player_id))
		def_plan_info = CombatResolver.validate_round_plan(
			def_inv.profile_id,
			def_inv.round_troop_plan,
			maxi(44, def_inv.essence + 30),
			clampi(get_summon_limit(), 4, 8),
			not bool(def_entry.get("connected", true)),
			region,
			current_weather,
			current_time_of_day
		)
	else:
		def_plan_info = CombatResolver.build_rival_4_round_plan(region, current_weather, current_time_of_day)

	var used_seed := shared_rng_seed if shared_rng_seed >= 0 else CombatResolver.derive_combat_seed(cycle, "%s|%s" % [region_id, attacker_player_id], subzone_key, reports.size())
	var biome_id := GameData.normalize_biome_id(str(region.get("biome", "plains")))
	var duel := CombatResolver.resolve_4_round_duel(
		str(atk_valid["profile_id"]),
		atk_valid["plan"],
		def_profile_id,
		def_plan_info["plan"],
		biome_id,
		current_weather,
		lunar.get_effective_time_of_day(),
		used_seed,
		lunar.get_effective_state(),
		lunar.get_env_amplification()
	)

	var tactical_4_rounds: Array[Dictionary] = []
	for rr in (duel["rounds"] as Array):
		var rd: Dictionary = rr
		var tags := PackedStringArray()
		tags.append("2d6:%d (%+d%%) vs %d" % [int(rd["atk_dice_sum"]), int(round((float(rd["atk_dice_mult"]) - 1.0) * 100.0)), int(rd["def_dice_sum"])])
		if bool(rd["initiative_tiebreak"]):
			tags.append("Desempate INI %d vs %d" % [int(rd["atk_initiative"]), int(rd["def_initiative"])])
		if float(rd["atk_mitigation_applied"]) > 0.0:
			tags.append("Mitig. -%d%% vs Élite" % int(round(float(rd["atk_mitigation_applied"]) * 100.0)))
		tactical_4_rounds.append({
			"round": int(rd["round"]),
			"line_name": "R%d: %s vs %s" % [int(rd["round"]), str(rd["atk_troop_name"]), str(rd["def_troop_name"])],
			"atk_line_name": str(rd["atk_troop_name"]),
			"def_line_name": str(rd["def_troop_name"]),
			"atk_troop_id": str(rd["atk_troop_id"]),
			"atk_troop_name": str(rd["atk_troop_name"]),
			"def_troop_id": str(rd["def_troop_id"]),
			"def_troop_name": str(rd["def_troop_name"]),
			"atk_power": int(round(float(rd["atk_eff"]))),
			"def_power": int(round(float(rd["def_eff"]))),
			"atk_dice_sum": int(rd["atk_dice_sum"]),
			"atk_dice_mult": float(rd["atk_dice_mult"]),
			"def_dice_sum": int(rd["def_dice_sum"]),
			"def_dice_mult": float(rd["def_dice_mult"]),
			"atk_mitigation_applied": float(rd["atk_mitigation_applied"]),
			"atk_cum_casualties": float(rd["atk_cum_casualties"]),
			"def_cum_casualties": float(rd["def_cum_casualties"]),
			"won": bool(rd["won"]),
			"counter_note": " · ".join(tags),
		})

	var report := {
		"cycle": cycle,
		"region_id": region_id,
		"region_name": str(region["name"]),
		"subzone_key": subzone_key,
		"biome_id": biome_id,
		"biome_name": GameData.get_biome_display_name(biome_id),
		"weather_id": current_weather,
		"weather_name": str(GameData.WEATHER_NAMES.get(current_weather, "Nublado")),
		"time_of_day": lunar.get_effective_time_of_day(),
		"time_of_day_name": str(GameData.TIME_OF_DAY_NAMES.get(lunar.get_effective_time_of_day(), "Día")),
		"lunar_state": lunar.get_effective_state(),
		"lunar_name": lunar.get_state_display_name(),
		"eclipse_active": lunar.is_eclipse_active(),
		"lunar_mod": GameData.get_lunar_affinity_mod(str(atk_valid["profile_id"]), lunar.get_effective_time_of_day(), lunar.get_effective_state()),
		"terrain_mod": GameData.get_terrain_affinity_mod(str(atk_valid["profile_id"]), biome_id),
		"weather_mod": GameData.get_weather_affinity_mod(str(atk_valid["profile_id"]), current_weather),
		"attacker_player_id": attacker_player_id,
		"attacker_player_name": str(atk_entry.get("name", attacker_player_id)),
		"attacker_clan_name": str(atk_entry.get("clan_name", clan.clan_name)),
		"attacker_clan_tag": str(atk_entry.get("clan_tag", clan.clan_tag)),
		"attacker_clan_banner_id": str(atk_entry.get("clan_banner_id", clan.clan_banner_id)),
		"attacker_clan_banner": GameData.normalize_banner_config(atk_entry.get("banner_config", clan.banner_config)),
		"attacker_profile_id": str(atk_valid["profile_id"]),
		"attacker_plan_meta": atk_valid,
		"defender_clan_name": def_name,
		"defender_profile_id": def_profile_id,
		"defender_ai_plan": def_plan_info,
		"victory": bool(duel["victory"]),
		"captured": false,
		"lines_won": int(duel["atk_wins"]),
		"total_atk": int(round(float(duel["atk_total"]))),
		"total_def": int(round(float(duel["def_total"]))),
		"rng_seed": used_seed,
		"atk_cum_casualties": float(duel["atk_cum_casualties"]),
		"def_cum_casualties": float(duel["def_cum_casualties"]),
		"tactical_4_rounds": tactical_4_rounds,
		"round_results": tactical_4_rounds,
		"line_results": tactical_4_rounds,
		"fallen_creatures": [],
		"siege_banner_delta": GameData.SIEGE_BANNER_WIN_GAIN if bool(duel["victory"]) else -GameData.SIEGE_BANNER_DEFENSE_LOSS,
		"siege_banner_progress": GameData.SIEGE_BANNER_WIN_GAIN if bool(duel["victory"]) else 0.0,
		"clan_alert_text": "[SESIÓN 3J · CICLO %d · SEMILLA #%d] %s (%s) vs %s (%s) en %s: %d-%d rondas · Bajas acum. %d%% vs %d%%." % [
			cycle, used_seed, str(atk_entry.get("name", attacker_player_id)), str(atk_valid["posture"]),
			def_name, str(def_plan_info.get("posture", "Equilibrado")), str(region["name"]),
			int(duel["atk_wins"]), int(duel["def_wins"]),
			int(round(float(duel["atk_cum_casualties"]) * 100.0)),
			int(round(float(duel["def_cum_casualties"]) * 100.0)),
		],
	}

	reports.push_front(report)
	if reports.size() > 100:
		reports.resize(100)
	var saved_ok := false
	if autosave_on_combat:
		saved_ok = save_game()
		if saved_ok:
			autosave_count += 1
	combat_resolved.emit(report)
	state_changed.emit()
	return {"ok": true, "report": report, "autosaved": saved_ok}


func is_host_authorized(requester_player_id: String = "") -> bool:
	if not host_debug_enabled:
		return false
	var req := requester_player_id if requester_player_id != "" else (active_human_id if active_human_id != "" else forum.player_id)
	var host := host_player_id if host_player_id != "" else forum.player_id
	return req == host


func apply_hot_tweak(command: String, requester_player_id: String = "") -> Dictionary:
	## Comando de ajuste en caliente restringido al Host (sin perder el estado de la partida).
	## Sintaxis:
	## - "essence <troop_id> <cost>"
	## - "weather <profile_id> <weather_id> <mod_float>"
	## - "stat <troop_id> <power|defense|mitigation> <val>"
	## - "reload" / "reset"
	if not is_host_authorized(requester_player_id):
		return {"ok": false, "code": "HOST_ONLY", "reason": "Acceso denegado: solo el Host con modo debug activo puede aplicar ajustes en caliente."}

	var tokens := command.strip_edges().split(" ", false)
	if tokens.is_empty():
		return {"ok": false, "code": "EMPTY_CMD", "reason": "Comando vacío."}

	var verb := str(tokens[0]).to_lower()
	match verb:
		"reload", "reset":
			GameData.clear_runtime_overrides()
			lunar.set_host_override("auto")
			current_time_of_day = lunar.get_effective_time_of_day()
			_add_chronicle("HOST HOT-TWEAK: Tablas base y reloj multi-luna recargados sin perder la partida.")
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "reload", "reason": "Tablas de balance base y reloj multi-luna restaurados."}
		"essence":
			if tokens.size() < 3:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: essence <troop_id> <cost>"}
			var tid := str(tokens[1])
			var cost := int(tokens[2])
			if not GameData.set_essence_override(tid, cost):
				return {"ok": false, "code": "UNKNOWN_TROOP", "reason": "Tropa desconocida: %s" % tid}
			_add_chronicle("HOST HOT-TWEAK: Coste de Esencia de %s ajustado a %d." % [tid, cost])
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "essence", "troop_id": tid, "value": cost, "reason": "Esencia de %s -> %d." % [tid, cost]}
		"weather":
			if tokens.size() < 4:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: weather <profile_id> <weather_id> <mod_float>"}
			var pid := str(tokens[1])
			var wid := str(tokens[2])
			var wmod := float(tokens[3])
			if not GameData.set_weather_mod_override(pid, wid, wmod):
				return {"ok": false, "code": "INVALID_WEATHER", "reason": "Clase o clima inválido: %s / %s" % [pid, wid]}
			_add_chronicle("HOST HOT-TWEAK: Clima %s para %s ajustado a %+d%%." % [wid, pid, int(round(wmod * 100.0))])
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "weather", "profile_id": pid, "weather_id": wid, "value": wmod, "reason": "Clima %s (%s) -> %+d%%." % [wid, pid, int(round(wmod * 100.0))]}
		"stat":
			if tokens.size() < 4:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: stat <troop_id> <power|defense|mitigation> <val>"}
			var tid := str(tokens[1])
			var sk := str(tokens[2])
			var val: Variant = float(tokens[3]) if sk == "mitigation" else int(tokens[3])
			if not GameData.set_troop_stat_override(tid, sk, val):
				return {"ok": false, "code": "INVALID_STAT", "reason": "Tropa o stat inválido: %s / %s" % [tid, sk]}
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "stat", "troop_id": tid, "stat": sk, "value": val, "reason": "%s.%s -> %s." % [tid, sk, str(val)]}
		"march_speed":
			if tokens.size() < 2:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: march_speed <multiplicador> (ej. 60 o 3600)"}
			var mult := float(tokens[1])
			marches.set_time_scale(mult)
			_add_chronicle("HOST HOT-TWEAK: Multiplicador de marcha ajustado a %.1fx." % marches.march_time_scale)
			if autosave_on_combat:
				save_game()
			marches_updated.emit()
			state_changed.emit()
			return {"ok": true, "action": "march_speed", "value": marches.march_time_scale, "reason": "Velocidad de marcha -> %.1fx." % marches.march_time_scale}
		"march_advance":
			if tokens.size() < 2:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: march_advance <segundos>"}
			var adv_s := int(tokens[1])
			var touched := marches.fast_forward_all(adv_s)
			var done_arr := process_realtime_marches()
			return {"ok": true, "action": "march_advance", "touched": touched, "arrived": done_arr.size(), "reason": "Adelantados %ds en %d marcha(s) (%d llegada(s))." % [adv_s, touched, done_arr.size()]}
		"march_finish":
			var touched_f := marches.complete_all_now()
			var done_f := process_realtime_marches()
			return {"ok": true, "action": "march_finish", "touched": touched_f, "arrived": done_f.size(), "reason": "Completadas %d marcha(s) en curso." % done_f.size()}
		"queue_speed":
			if tokens.size() < 2:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: queue_speed <multiplicador>"}
			production_queue.set_time_scale(float(tokens[1]))
			if autosave_on_combat:
				save_game()
			production_queue_updated.emit()
			state_changed.emit()
			return {"ok": true, "action": "queue_speed", "value": production_queue.queue_time_scale, "reason": "Velocidad de cola -> %.1fx." % production_queue.queue_time_scale}
		"queue_finish":
			var touched_q := production_queue.complete_all_now()
			var done_q := process_production_queue()
			return {"ok": true, "action": "queue_finish", "touched": touched_q, "completed": done_q.size(), "reason": "Completados %d trabajo(s) de cola." % done_q.size()}
		"reveal_all":
			var cnt_rev := map.reveal_all_for_clan("clan_circulo_ceniza")
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "reveal_all", "revealed": cnt_rev, "reason": "Niebla revelada (%d regiones)." % cnt_rev}
		"lunar":
			if tokens.size() < 2:
				return {"ok": false, "code": "BAD_ARGS", "reason": "Uso: lunar <auto|day|night|convergence|eclipse>"}
			var lres := lunar.set_host_override(str(tokens[1]))
			if not bool(lres.get("ok", false)):
				return lres
			current_time_of_day = lunar.get_effective_time_of_day()
			_add_chronicle("HOST HOT-TWEAK: %s" % str(lres["reason"]))
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "lunar", "state": str(lres["effective_state"]), "override": str(lres["override"]), "reason": str(lres["reason"])}
		"eclipse":
			var mode_s := str(tokens[1]).to_lower() if tokens.size() >= 2 else ("off" if lunar.is_eclipse_active() else "on")
			var target_l := "eclipse" if mode_s in ["on", "1", "true", "start"] else "auto"
			var eres := lunar.set_host_override(target_l)
			current_time_of_day = lunar.get_effective_time_of_day()
			_add_chronicle("HOST HOT-TWEAK: %s" % str(eres["reason"]))
			if autosave_on_combat:
				save_game()
			state_changed.emit()
			return {"ok": true, "action": "eclipse", "eclipse_active": lunar.is_eclipse_active(), "state": str(eres["effective_state"]), "reason": str(eres["reason"])}
		_:
			return {"ok": false, "code": "UNKNOWN_CMD", "reason": "Comando desconocido: %s (usa essence, weather, stat, march_speed, march_advance, march_finish, queue_speed, queue_finish, reveal_all, lunar, eclipse o reload)." % verb}


func export_season_snapshot() -> Dictionary:
	## Estructura serializable ordenada para guardado local y futura sincronización con backend multijugador por temporadas.
	_sync_active_human_to_store()
	return {
		"version": SAVE_VERSION,
		"meta": forum.get_sync_meta(season, cycle),
		"season": season,
		"cycle": cycle,
		"environment": {
			"weather": current_weather,
			"time_of_day": lunar.get_effective_time_of_day(),
			"lunar_state": lunar.get_effective_state(),
		},
		"lunar_clock": lunar.to_dict(),
		"selected_region_id": selected_region_id,
		"invocator_origin_region_id": invocator_origin_region_id,
		"invocator": invocator.to_dict(),
		"incursions": incursions.to_dict(),
		"rituals": rituals.to_dict(),
		"map": map.to_dict(),
		"pending_reinforcements": map.serialize_reinforcements(),
		"troop_movements": marches.to_dict(),
		"production_queue": production_queue.to_dict(),
		"era_events": era_events.to_dict(),
		"clan": clan.to_dict(),
		"governance": governance.to_dict(),
		"trade": trade.to_dict(),
		"forum": forum.to_dict(),
		"multi_human_session": {
			"active_human_id": active_human_id,
			"host_player_id": host_player_id,
			"host_debug_enabled": host_debug_enabled,
			"players": human_sessions.duplicate(true),
		},
		"runtime_balance_overrides": GameData.export_runtime_overrides(),
		"reports": reports.duplicate(true),
		"chronicles": chronicles.duplicate(),
	}


func import_season_snapshot(parsed: Dictionary, reseed_sim_server: bool = true) -> bool:
	if int(parsed.get("version", 1)) < 2:
		return false

	season = int(parsed.get("season", 1))
	cycle = int(parsed.get("cycle", 1))
	var env_raw: Variant = parsed.get("environment", {})
	if env_raw is Dictionary:
		var env_d: Dictionary = env_raw
		var loaded_w := str(env_d.get("weather", "cloudy"))
		var loaded_tod := str(env_d.get("time_of_day", "day"))
		current_weather = loaded_w if GameData.WEATHER_NAMES.has(loaded_w) else "cloudy"
		current_time_of_day = loaded_tod if GameData.TIME_OF_DAY_NAMES.has(loaded_tod) else "day"
	else:
		current_weather = "cloudy"
		current_time_of_day = "day"
	if parsed.has("lunar_clock") and parsed["lunar_clock"] is Dictionary:
		lunar.from_dict(parsed["lunar_clock"])
		current_time_of_day = lunar.get_effective_time_of_day()
	else:
		lunar.from_legacy_environment(season, cycle, current_time_of_day)
		current_time_of_day = lunar.get_effective_time_of_day()
	selected_region_id = str(parsed.get("selected_region_id", GameData.INITIAL_CLAN_BASE_REGION_ID))
	invocator_origin_region_id = str(parsed.get("invocator_origin_region_id", GameData.SANCTUARY_REGION_ID))
	invocator.from_dict(parsed.get("invocator", {}))
	incursions.from_dict(parsed.get("incursions", {}))
	rituals.from_dict(parsed.get("rituals", {}))
	map.from_dict(parsed.get("map", {}))
	if parsed.has("pending_reinforcements") and map.in_transit_reinforcements.is_empty():
		map.load_reinforcements(parsed.get("pending_reinforcements", []))
	marches.from_dict(parsed.get("troop_movements", {}))
	production_queue.from_dict(parsed.get("production_queue", {}))
	era_events.from_dict(parsed.get("era_events", {}))
	clan.from_dict(parsed.get("clan", {}))
	governance.from_dict(parsed.get("governance", {}))
	trade.from_dict(parsed.get("trade", {}))
	forum.from_dict(parsed.get("forum", {}))

	# Restaurar sesión de múltiples humanos y ajustes en caliente (con fallback seguro para snapshots legacy)
	human_sessions.clear()
	active_human_id = ""
	host_player_id = forum.player_id
	host_debug_enabled = false
	var mh_raw: Variant = parsed.get("multi_human_session", {})
	if mh_raw is Dictionary and not (mh_raw as Dictionary).is_empty():
		var mh: Dictionary = mh_raw
		active_human_id = str(mh.get("active_human_id", ""))
		host_player_id = str(mh.get("host_player_id", forum.player_id))
		host_debug_enabled = bool(mh.get("host_debug_enabled", false))
		var players_raw: Variant = mh.get("players", {})
		if players_raw is Dictionary:
			human_sessions = (players_raw as Dictionary).duplicate(true)

	var ov_raw: Variant = parsed.get("runtime_balance_overrides", {})
	if ov_raw is Dictionary:
		GameData.import_runtime_overrides(ov_raw as Dictionary)
	else:
		GameData.clear_runtime_overrides()

	reports.clear()
	for r in parsed.get("reports", []):
		if r is Dictionary:
			reports.append(r)

	chronicles.clear()
	for c in parsed.get("chronicles", []):
		chronicles.append(str(c))

	if reseed_sim_server:
		sync_adapter.reset_sim_server(export_season_snapshot())

	# Si había marchas o trabajos de cola vencidos mientras la app estuvo cerrada, resolverlos ahora sin duplicar
	process_realtime_marches(-1, false)
	process_production_queue(-1, false)

	sync_updated.emit(get_sync_status_info())
	marches_updated.emit()
	production_queue_updated.emit()
	state_changed.emit()
	return true


func save_game() -> bool:
	var payload := export_season_snapshot()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	return import_season_snapshot(parsed)


func _add_chronicle(entry: String) -> void:
	chronicles.push_front("[T%d·C%d] %s" % [season, cycle, entry])
	if chronicles.size() > 60:
		chronicles.resize(60)
