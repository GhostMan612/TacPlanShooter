# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name UnitProfile
extends RefCounted


enum Role { SQUAD_LEADER, POINTMAN, BREACHER, SHIELD_HEAVY, TECH_DRONE_OPERATOR, MARKSMAN_OVERWATCH, MEDIC_RESCUE }

const TRAINABLE_STATS: Array[StringName] = [&"firearms", &"demolitions", &"stealth", &"leadership"]
const MAX_TRAINING_TIER: int = 3
const TRAINING_COSTS: Array[int] = [20, 35, 55]


var operative_id := -1
var codename := &""
var xp := 0
var role := int(Role.POINTMAN)
var mission_ribbons: Array[StringName] = []
var equipped: Array[StringName] = []
var training_tiers: Dictionary = {}
var status: StringName = &"healthy"
# Roster contract (REA wave 2, item 10 — JA2 §C3, READ-ONLY / IDEA-LEVEL;
# JA2 has no SPDX license, so this is a fresh reimplementation of the
# idea, never a port). A contract is time-boxed in missions remaining:
#   contract_missions_left = -1: no time-boxed contract (permanent roster
#     member; the legacy default — every pre-existing profile reads this).
#   contract_missions_left >= 0: missions left on the current contract;
#     reaching 0 raises a renewal prompt at the prep screen.
#   contract_renewal_pending = true: the contract expired and the
#     operative awaits a renewal decision (renew or strategic removal).
#   contract_equipment_ask: the kit the operative asks for at renewal
#     ("" = no ask). The ask is recorded; granting it is a follow-up that
#     needs the armory economy, not this PR.
var contract_missions_left: int = -1
var contract_renewal_pending: bool = false
var contract_equipment_ask: StringName = &""


func status_label() -> String:
	match status:
		&"wounded":
			return "WOUNDED"
		&"kia":
			return "KIA"
	return "HEALTHY"


func assign_role(role: int) -> void:
	self.role = role


func sign_contract(missions: int) -> void:
	contract_missions_left = maxi(missions, 0)
	contract_renewal_pending = false
	contract_equipment_ask = &""


func begin_renewal(equipment_ask: StringName = &"") -> void:
	contract_renewal_pending = true
	contract_equipment_ask = equipment_ask


func renew_contract(missions: int, equipment_ask: StringName = &"") -> void:
	contract_missions_left = maxi(missions, 0)
	contract_renewal_pending = false
	# The ask is recorded on the profile; granting it is a follow-up
	# (armory economy), not this PR.
	contract_equipment_ask = equipment_ask


func contract_status_label() -> String:
	if contract_renewal_pending:
		return "RENEWAL DUE"
	if contract_missions_left < 0:
		return "PERMANENT"
	if contract_missions_left == 0:
		return "CONTRACT ENDED"
	return "%d MISSIONS LEFT" % contract_missions_left


func earn_xp(amount: int) -> void:
	xp += max(int(amount), 0)


# PR-G (M22): UnitProfile extends RefCounted, which has no duplicate()
# (that is a Resource method) — PlanningRoot._show_result called
# (profile as UnitProfile).duplicate(true) to seed a fresh profile from
# the default roster, which crashed with "Nonexistent function
# 'duplicate'" the first time a campaign mission ended with a fresh
# save, aborting the AAR entirely. Copy via the dict round-trip, which
# preserves every persisted field.
func duplicate() -> UnitProfile:
	return UnitProfile.from_dict(to_dict())


func add_ribbon(name: StringName) -> void:
	mission_ribbons.append(name)


func equip(item: StringName) -> void:
	equipped.append(item)


func loadout_points() -> int:
	return equipped.size()


func stat_tier(stat: StringName) -> int:
	return clampi(int(training_tiers.get(stat, 0)), 0, MAX_TRAINING_TIER)


func next_training_cost(stat: StringName) -> int:
	if not TRAINABLE_STATS.has(stat):
		return -1
	var tier := stat_tier(stat)
	if tier >= MAX_TRAINING_TIER:
		return -1
	return int(TRAINING_COSTS[tier])


func effective_stat(stat: StringName, base_val: int = 60) -> int:
	return clampi(base_val + stat_tier(stat) * 10, 0, 100)


func to_dict() -> Dictionary:
	var ribs := []
	for r in mission_ribbons:
		ribs.append(String(r))
	var eq := []
	for e in equipped:
		eq.append(String(e))
	var out := {
		"operative_id": operative_id,
		"codename": String(codename),
		"status": String(status),
		"xp": xp,
		"role": role,
		"mission_ribbons": ribs,
		"equipped": eq,
	}
	# Contract state is the save section (JA2 §C3: contract state is
	# itself a save section). Written only when a contract exists, so
	# pre-contract saves keep their exact shape.
	if contract_missions_left >= 0 or contract_renewal_pending:
		out["contract"] = {
			"missions_left": contract_missions_left,
			"renewal_pending": contract_renewal_pending,
			"equipment_ask": String(contract_equipment_ask),
		}
	if not training_tiers.is_empty():
		var tt := {}
		var keys: Array = training_tiers.keys()
		keys.sort()
		for k in keys:
			tt[String(k)] = int(training_tiers[k])
		out["training_tiers"] = tt
	return out


static func from_dict(d: Dictionary) -> UnitProfile:
	var p := UnitProfile.new()
	p.operative_id = int(d.get("operative_id", -1))
	p.codename = StringName(String(d.get("codename", "")))
	p.xp = int(d.get("xp", 0))
	p.role = int(d.get("role", int(Role.POINTMAN)))
	p.status = StringName(String(d.get("status", "healthy")))
	for r in d.get("mission_ribbons", []):
		p.mission_ribbons.append(StringName(String(r)))
	for e in d.get("equipped", []):
		p.equipped.append(StringName(String(e)))
	var tt_raw: Variant = d.get("training_tiers", {})
	if typeof(tt_raw) == TYPE_DICTIONARY:
		var tt_dict: Dictionary = tt_raw
		for k in tt_dict.keys():
			p.training_tiers[StringName(String(k))] = clampi(int(tt_dict[k]), 0, MAX_TRAINING_TIER)
	var contract_raw: Variant = d.get("contract", {})
	if typeof(contract_raw) == TYPE_DICTIONARY:
		var contract_dict: Dictionary = contract_raw
		p.contract_missions_left = int(contract_dict.get("missions_left", -1))
		p.contract_renewal_pending = bool(contract_dict.get("renewal_pending", false))
		p.contract_equipment_ask = StringName(String(contract_dict.get("equipment_ask", "")))
	return p