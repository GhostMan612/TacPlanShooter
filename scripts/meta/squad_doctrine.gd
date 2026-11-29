# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SquadDoctrine
extends RefCounted


const BRANCHES: Array[StringName] = [&"cqb_assault", &"stealth_recon", &"coordinated_breach"]
const MAX_TIER: int = 2
const TIER_COSTS: Array[int] = [35, 60]
const LABELS := {
	&"cqb_assault": "CQB ASSAULT (FAST REACTION & FLASH)",
	&"stealth_recon": "STEALTH RECON (QUIET STEP & SENSOR)",
	&"coordinated_breach": "COORDINATED BREACH (+CP & GO-SYNC)",
}


static func tier_of(campaign_state: Dictionary, branch: StringName) -> int:
	var raw: Variant = campaign_state.get("doctrine", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var d: Dictionary = raw as Dictionary
	return clampi(int(d.get(String(branch), 0)), 0, MAX_TIER)


static func next_cost(campaign_state: Dictionary, branch: StringName) -> int:
	if not BRANCHES.has(branch):
		return -1
	var t := tier_of(campaign_state, branch)
	if t >= MAX_TIER:
		return -1
	return int(TIER_COSTS[t])


static func unlock_next(campaign_state: Dictionary, branch: StringName) -> bool:
	var cost := next_cost(campaign_state, branch)
	if cost < 0:
		return false
	var rp := int(campaign_state.get("total_rp", 0))
	if rp < cost:
		return false
	campaign_state["total_rp"] = rp - cost
	var cur: Dictionary = {}
	var raw: Variant = campaign_state.get("doctrine", {})
	if typeof(raw) == TYPE_DICTIONARY:
		cur = (raw as Dictionary).duplicate(true)
	cur[String(branch)] = tier_of(campaign_state, branch) + 1
	campaign_state["doctrine"] = cur
	return true


static func bonus_tapin_cp(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"coordinated_breach")


static func extra_heartbeat_radius(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"stealth_recon")


static func bonus_firearms_stat(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"cqb_assault") * 8
