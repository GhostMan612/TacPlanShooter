# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MissionGrading
extends RefCounted


const RP_OBJECTIVE := 50
const RP_ZERO_CASUALTIES := 25
const RP_HOSTAGE_EXTRACTED := 20
const RP_ENEMY_SECURED := 15
const RP_SPECIAL_OBJECT := 20
const RP_HOSTAGE_KIA_PENALTY := 50
const DIFFICULTY_RP_MULTIPLIERS: Array[float] = [0.85, 1.0, 1.35]


static func letter_for(completed: bool, zero_casualties: bool, halted: bool) -> String:
	if not completed:
		return "F"
	if zero_casualties and not halted:
		return "S"
	if zero_casualties or not halted:
		return "A"
	return "B"


func grade(world: SimWorld, completed: bool) -> Dictionary:
	var zero_casualties := true
	var speed_bonus := 0
	for o in world.operatives:
		if not o.is_alive():
			zero_casualties = false
		if o.speed_cells_per_sec() > 4.0:
			speed_bonus += 5
	var rules := MissionRules.evaluate(world)
	var rp_objective := RP_OBJECTIVE if completed else 0
	var rp_zero_casualties := RP_ZERO_CASUALTIES if zero_casualties else 0
	var rp_hostage := int(rules.get("hostages_extracted", 0)) * RP_HOSTAGE_EXTRACTED
	var rp_secured := int(rules.get("enemies_secured", 0)) * RP_ENEMY_SECURED
	var rp_special := 0
	if world.special_objects != null:
		rp_special = world.special_objects.completed_count() * RP_SPECIAL_OBJECT
	# Signed contribution (<= 0): the hostage-KIA penalty.
	var rp_hostage_kia_penalty := -int(rules.get("hostages_kia", 0)) * RP_HOSTAGE_KIA_PENALTY
	var diff_mult: float = DIFFICULTY_RP_MULTIPLIERS[clampi(world.difficulty, 0, 2)]
	var rp_raw := maxi(rp_objective + rp_zero_casualties + speed_bonus + rp_hostage + rp_secured + rp_special + rp_hostage_kia_penalty, 0)
	var rp := int(roundf(float(rp_raw) * diff_mult))
	# PR-G (M22) — save policy. rp_banked is what actually persists: the
	# full computed RP on a completed mission, but on a failed mission
	# only the independently-computed achievement credit — hostages
	# extracted + enemies secured + special objects, less the hostage-KIA
	# penalty, clamped at 0. Objective, zero-casualty and speed bonuses are
	# forfeited on failure: they reward a completed run, not work done
	# on a failed one. rp_forfeited is the computed RP that is not
	# banked (rp - rp_banked, always >= 0). "rp" / "xp" keep their old
	# meaning (total computed RP) so existing harness expectations
	# still hold; the banking decision lives in the caller
	# (PlanningRoot._show_result), not here.
	var rp_banked := rp
	if not completed:
		var rp_achievement := maxi(rp_hostage + rp_secured + rp_special + rp_hostage_kia_penalty, 0)
		rp_banked = mini(int(roundf(float(rp_achievement) * diff_mult)), rp)
	var rp_forfeited := rp - rp_banked
	return {
		"rp": rp,
		"xp": rp,
		"rp_objective": rp_objective,
		"rp_zero_casualties": rp_zero_casualties,
		"rp_speed": speed_bonus,
		"rp_hostage": rp_hostage,
		"rp_secured": rp_secured,
		"rp_hostage_kia_penalty": rp_hostage_kia_penalty,
		"rp_banked": rp_banked,
		"rp_forfeited": rp_forfeited,
	}


# PR-G (M22): split an XP pool evenly across `count` squad members. The
# remainder (pool % count) goes one extra XP each to the first `remainder`
# members in loadout order, so the split is exact and deterministic: the
# shares always sum to `pool`. Returns [] for count <= 0 (no recipients,
# no division by zero).
static func split_xp(pool: int, count: int) -> Array[int]:
	var shares: Array[int] = []
	if count <= 0:
		return shares
	var p := maxi(pool, 0)
	var base := p / count
	var remainder := p % count
	for i in range(count):
		shares.append(base + (1 if i < remainder else 0))
	return shares


static func grade_detailed(
	objectives_done: bool,
	ops_kia: int,
	hostages_kia: int,
	unspotted: bool,
	elapsed_ticks: int,
	par_ticks: int
) -> Dictionary:
	if not objectives_done:
		return {"grade": "F", "score": 0, "rp_bonus": 0}
	var score := 60
	if ops_kia == 0:
		score += 20
	else:
		score -= mini(40, ops_kia * 15)
	if hostages_kia == 0:
		score += 10
	else:
		score -= mini(40, hostages_kia * 20)
	if unspotted:
		score += 5
	if par_ticks > 0 and elapsed_ticks <= par_ticks:
		score += 5
	score = clampi(score, 0, 100)
	var letter := "C"
	if score >= 95 and ops_kia == 0 and hostages_kia == 0:
		letter = "S"
	elif score >= 80:
		letter = "A"
	elif score >= 65:
		letter = "B"
	var rp_bonus := 50 + int(score / 2)
	return {"grade": letter, "score": score, "rp_bonus": rp_bonus}