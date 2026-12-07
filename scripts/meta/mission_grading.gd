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
	var rp := 0
	if completed:
		rp += RP_OBJECTIVE
	if zero_casualties:
		rp += RP_ZERO_CASUALTIES
	rp += speed_bonus
	var rules := MissionRules.evaluate(world)
	rp += int(rules.get("hostages_extracted", 0)) * RP_HOSTAGE_EXTRACTED
	rp += int(rules.get("enemies_secured", 0)) * RP_ENEMY_SECURED
	if world.special_objects != null:
		rp += world.special_objects.completed_count() * RP_SPECIAL_OBJECT
	rp -= int(rules.get("hostages_kia", 0)) * RP_HOSTAGE_KIA_PENALTY
	rp = maxi(rp, 0)
	var diff_mult: float = DIFFICULTY_RP_MULTIPLIERS[clampi(world.difficulty, 0, 2)]
	rp = int(roundf(float(rp) * diff_mult))
	return {"rp": rp, "xp": rp}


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
