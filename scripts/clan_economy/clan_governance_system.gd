class_name ClanGovernanceSystem
extends RefCounted
## Gobernanza ligera y consenso de clan:
## - Roles: leader (Líder), officer (Oficial), member (Miembro)
## - Permisos diferenciados para acciones de alto impacto y moderación del foro
## - Flujo de propuestas y votación (construcciones clave, refundación de base, apertura de rutas)

const ROLE_LEADER := "leader"
const ROLE_OFFICER := "officer"
const ROLE_MEMBER := "member"

const ROLE_LABELS: Dictionary = {
	"leader": "Líder",
	"officer": "Oficial",
	"member": "Miembro",
}

const DEFAULT_QUORUM := 2

# Miembros del clan: player_id -> { "id", "name", "role" }
var members: Dictionary = {}
var active_player_id: String = "inv_kaelen"
var strict_consensus: bool = false

# Propuestas de alto impacto:
# { "id", "kind", "title", "payload", "proposer_id", "proposer_name", "proposer_role",
#   "cycle", "quorum", "approvals": Array[String], "rejections": Array[String], "status": String }
var proposals: Array[Dictionary] = []
var _next_proposal_num: int = 1


func reset_defaults() -> void:
	members = {
		"inv_kaelen": {"id": "inv_kaelen", "name": "Kaelen, Tejedor de Ceniza", "role": ROLE_LEADER},
		"inv_lyra": {"id": "inv_lyra", "name": "Lyra, Vigía del Basalto", "role": ROLE_OFFICER},
		"inv_doran": {"id": "inv_doran", "name": "Doran, Arriero de Brezo", "role": ROLE_MEMBER},
	}
	active_player_id = "inv_kaelen"
	strict_consensus = false
	proposals.clear()
	_next_proposal_num = 1


func get_member(player_id: String = "") -> Dictionary:
	var pid := active_player_id if player_id == "" else player_id
	return members.get(pid, {"id": pid, "name": pid, "role": ROLE_MEMBER})


func get_role(player_id: String = "") -> String:
	return str(get_member(player_id).get("role", ROLE_MEMBER))


func get_role_label(role: String) -> String:
	return str(ROLE_LABELS.get(role, "Miembro"))


func set_active_player(player_id: String) -> bool:
	if not members.has(player_id):
		return false
	active_player_id = player_id
	return true


func add_member(player_id: String, display_name: String, role: String = ROLE_MEMBER) -> Dictionary:
	var clean_role := role if ROLE_LABELS.has(role) else ROLE_MEMBER
	var entry := {"id": player_id, "name": display_name, "role": clean_role}
	members[player_id] = entry
	return entry


func set_member_role(actor_id: String, target_id: String, new_role: String) -> Dictionary:
	if get_role(actor_id) != ROLE_LEADER:
		return {"ok": false, "reason": "Solo el Líder del clan puede cambiar roles."}
	if not members.has(target_id):
		return {"ok": false, "reason": "Miembro no encontrado."}
	if not ROLE_LABELS.has(new_role):
		return {"ok": false, "reason": "Rol inválido."}
	members[target_id]["role"] = new_role
	return {"ok": true, "target_name": str(members[target_id]["name"]), "new_role": new_role}


func can_pin_forum(player_id: String = "") -> bool:
	var r := get_role(player_id)
	return r == ROLE_LEADER or r == ROLE_OFFICER


func can_execute_high_impact_directly(player_id: String = "") -> bool:
	## En modo estándar, el Líder ejecuta directo; Oficiales y Miembros pasan por propuesta/consenso.
	## Si strict_consensus = true, incluso el Líder requiere aprobación por consenso.
	if strict_consensus:
		return false
	return get_role(player_id) == ROLE_LEADER


func create_proposal(kind: String, title: String, payload: Dictionary, cycle: int, proposer_id: String = "") -> Dictionary:
	var pid := active_player_id if proposer_id == "" else proposer_id
	var mem := get_member(pid)
	var prop_id := "prop_%d" % _next_proposal_num
	_next_proposal_num += 1

	var prop := {
		"id": prop_id,
		"kind": kind,
		"title": title,
		"payload": payload.duplicate(true),
		"proposer_id": pid,
		"proposer_name": str(mem["name"]),
		"proposer_role": str(mem["role"]),
		"cycle": cycle,
		"quorum": DEFAULT_QUORUM,
		"approvals": [pid],
		"rejections": [],
		"status": "open", # "open" | "approved" | "rejected" | "executed"
	}
	proposals.push_front(prop)
	if proposals.size() > 25:
		proposals.resize(25)
	return {"ok": true, "proposal": prop}


func get_proposal(proposal_id: String) -> Dictionary:
	for p in proposals:
		if str(p["id"]) == proposal_id:
			return p
	return {}


func vote_proposal(proposal_id: String, approve: bool, voter_id: String = "") -> Dictionary:
	var pid := active_player_id if voter_id == "" else voter_id
	var prop := get_proposal(proposal_id)
	if prop.is_empty():
		return {"ok": false, "reason": "Propuesta no encontrada."}
	if str(prop["status"]) != "open":
		return {"ok": false, "reason": "La propuesta ya fue cerrada (%s)." % str(prop["status"])}

	var approvals: Array = prop["approvals"]
	var rejections: Array = prop["rejections"]
	approvals.erase(pid)
	rejections.erase(pid)

	if approve:
		approvals.append(pid)
	else:
		rejections.append(pid)

	var voter_role := get_role(pid)
	var quorum := int(prop.get("quorum", DEFAULT_QUORUM))

	if not approve and (voter_role == ROLE_LEADER or rejections.size() >= quorum):
		prop["status"] = "rejected"
		return {"ok": true, "status": "rejected", "ready_to_execute": false, "proposal": prop}

	if approve and (approvals.size() >= quorum or (voter_role == ROLE_LEADER and not strict_consensus)):
		prop["status"] = "approved"
		return {"ok": true, "status": "approved", "ready_to_execute": true, "proposal": prop}

	return {"ok": true, "status": "open", "ready_to_execute": false, "proposal": prop}


func mark_proposal_executed(proposal_id: String) -> void:
	var prop := get_proposal(proposal_id)
	if not prop.is_empty():
		prop["status"] = "executed"


func get_open_proposals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in proposals:
		if str(p["status"]) == "open" or str(p["status"]) == "approved":
			out.append(p)
	return out


func to_dict() -> Dictionary:
	return {
		"members": members.duplicate(true),
		"active_player_id": active_player_id,
		"strict_consensus": strict_consensus,
		"proposals": proposals.duplicate(true),
		"next_proposal_num": _next_proposal_num,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset_defaults()
		return
	var raw_mem = data.get("members", {})
	if raw_mem is Dictionary and not (raw_mem as Dictionary).is_empty():
		members = (raw_mem as Dictionary).duplicate(true)
	else:
		reset_defaults()
		return
	active_player_id = str(data.get("active_player_id", "inv_kaelen"))
	if not members.has(active_player_id):
		active_player_id = str(members.keys()[0])
	strict_consensus = bool(data.get("strict_consensus", false))
	_next_proposal_num = int(data.get("next_proposal_num", 1))
	proposals.clear()
	for p in data.get("proposals", []):
		if p is Dictionary:
			proposals.append((p as Dictionary).duplicate(true))
