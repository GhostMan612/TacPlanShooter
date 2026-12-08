# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MoraleEngine
extends RefCounted


# m54: the RoeMode enum and the ROE helpers (should_operative_engage,
# roe_speed_multiplier) were deleted — they were a third, test-only ROE
# system never called by the sim. The live ROE is the string mode on
# CombatSystem (engage/advance/escort).
enum BreakOutcome { HOLD = 0, RETREAT = 1, SURRENDER = 2 }

# Five-state morale machine (REA wave 2, item 11 — Battle Brothers,
# IDEAS-ONLY, proprietary; the state list and the rally-back rule are
# reimplemented from the published description, never from its code).
# Battle Brothers rolls dice vs bravery for its checks; TacPlan's sim is
# deterministic, so the dice are replaced by a threshold check: an event
# moves the state only when bravery + adjacency modifier fails (negative
# events) or passes (positive events) the event's threshold. Adjacent
# allies +3 / enemies -3 per unit, exactly as published.
enum MoraleState { CONFIDENT = 0, STEADY = 1, WAVERING = 2, BREAKING = 3, FLEEING = 4 }

# Hit/defence modifier per state (BB: Confident +1, Steady 0, Wavering
# -1, Breaking -2, Fleeing -3). TacPlan accuracy is a 0..1 float, so one
# step maps to HIT_ACCURACY_PER_STEP.
const MORALE_HIT_MODIFIERS: Array[int] = [1, 0, -1, -2, -3]
const HIT_ACCURACY_PER_STEP := 0.05
# Combat-stat multipliers per state (BB wiki: 1.1 / 0.9 / 0.8 / 0.7;
# Steady is 1.0 by definition, Fleeing keeps 0.7 but never acts).
const MORALE_STAT_MULTIPLIERS: Array[float] = [1.1, 1.0, 0.9, 0.8, 0.7]
# Deterministic check thresholds (bravery 0-100 + adjacency modifier).
const THRESHOLD_ALLY_KILLED := 50
const THRESHOLD_HEAVY_HIT := 40
const THRESHOLD_OUTNUMBERED := 45
const THRESHOLD_ENEMY_KILLED := 30
const THRESHOLD_RALLY := 35
const HEAVY_HIT_DAMAGE := 15
const ADJACENT_ALLY_BONUS := 3
const ADJACENT_ENEMY_PENALTY := -3
const ADJACENCY_RANGE_CELLS := 1.5

const MAX_STRESS := 100
const GUNSHOT_STRESS_TICKS := 300
const CALM_SLOW_TICKS := 1800
const CALM_FAST_TICKS := 300
const ENEMY_BREAK_SPLIT_DELTA := 25


static func compute_operative_stress(
	is_wounded: bool,
	squad_kia: int,
	living_teammates: int,
	leadership_stat: int,
	baseline: int = 0
) -> int:
	var total := baseline
	if is_wounded:
		total += 10
	total += maxi(0, squad_kia) * 5
	if living_teammates > 0:
		total -= 10
	total -= int(round(float(clampi(leadership_stat, 0, 100)) * 0.25))
	return clampi(total, 0, MAX_STRESS)


static func calm_down_interval_ticks(self_control_stat: int) -> int:
	var t := clampf(float(self_control_stat) / 100.0, 0.0, 1.0)
	return int(round(lerpf(float(CALM_SLOW_TICKS), float(CALM_FAST_TICKS), t)))


static func compute_enemy_stress(
	is_wounded: bool,
	allies_kia: int,
	visible_ops: int,
	has_nearby_ally: bool,
	out_of_ammo: bool,
	flanked_hit: bool
) -> int:
	var total := 0
	if is_wounded:
		total += 10
	total += maxi(0, allies_kia) * 15
	total += maxi(0, visible_ops) * 10
	if has_nearby_ally:
		total -= 10
	if out_of_ammo:
		total += 30
	if flanked_hit:
		total += 10
	return clampi(total, 0, MAX_STRESS)


static func resolve_enemy_break(stress: int, morale: int, suppression: int) -> int:
	if suppression >= 80 and morale <= 20:
		return int(BreakOutcome.SURRENDER)
	var delta := stress - morale
	if delta <= 0:
		return int(BreakOutcome.HOLD)
	if delta <= ENEMY_BREAK_SPLIT_DELTA:
		return int(BreakOutcome.RETREAT)
	return int(BreakOutcome.SURRENDER)


static func compute_hostage_stress(
	gunshot_ticks_left: int,
	is_wounded: bool,
	visible_captors: int,
	visible_ops: int,
	is_escorted: bool
) -> int:
	var total := 0
	if gunshot_ticks_left > 0:
		total += 20
	if is_wounded:
		total += 10
	total += maxi(0, visible_captors) * 10
	total -= maxi(0, visible_ops) * 15
	if is_escorted:
		total -= 30
	return clampi(total, 0, MAX_STRESS)


static func morale_state_name(state: int) -> String:
	match clampi(state, 0, 4):
		MoraleState.CONFIDENT:
			return "Confident"
		MoraleState.WAVERING:
			return "Wavering"
		MoraleState.BREAKING:
			return "Breaking"
		MoraleState.FLEEING:
			return "Fleeing"
	return "Steady"


static func hit_modifier(state: int) -> int:
	return int(MORALE_HIT_MODIFIERS[clampi(state, 0, 4)])


static func hit_accuracy_delta(state: int) -> float:
	return float(hit_modifier(state)) * HIT_ACCURACY_PER_STEP


static func combat_stat_multiplier(state: int) -> float:
	return float(MORALE_STAT_MULTIPLIERS[clampi(state, 0, 4)])


static func can_act(state: int) -> bool:
	# Fleeing: no actions, runs from enemies, player loses control.
	return clampi(state, 0, 4) != int(MoraleState.FLEEING)


static func morale_check_passes(bravery: int, modifier: int, threshold: int) -> bool:
	return clampi(bravery, 0, 100) + modifier >= threshold


static func bravery_of_operative(op: SimOperative) -> int:
	# Leadership is the operative's resolve analogue; untrained
	# operatives default to 50 (the same middle as EnemyAi.morale).
	return clampi(int(op.skills.get(&"leadership", 50)), 0, 100)


static func bravery_of_enemy(brain: EnemyAi) -> int:
	return clampi(brain.morale, 0, 100)


static func adjacency_modifier(actors: Array[SimOperative], op: SimOperative) -> int:
	# Adjacent allies +3 / enemies -3 per unit (BB, as published).
	# "Adjacent" is within ADJACENCY_RANGE_CELLS of the operative.
	var total := 0
	for other in actors:
		if other == op or not other.is_alive() or other.floor_idx != op.floor_idx:
			continue
		if other.pos.distance_to(op.pos) > ADJACENCY_RANGE_CELLS:
			continue
		if other.faction_id == op.faction_id:
			total += ADJACENT_ALLY_BONUS
		else:
			total += ADJACENT_ENEMY_PENALTY
	return total


static func apply_morale_event(state: int, event: StringName, bravery: int, modifier: int) -> int:
	# The deterministic replacement for BB's dice-vs-bravery check.
	# Negative events (ally_killed, heavy_hit, outnumbered) move the
	# state one step down ONLY when the check FAILS; positive events
	# (enemy_killed) move it one step up ONLY when the check PASSES.
	# Rally is the special case: it moves one step up like enemy_killed,
	# except a Fleeing unit rallies straight back to Wavering (the
	# published rally-back rule). Nothing here rolls dice or reads the
	# clock; the same (state, event, bravery, modifier) always returns
	# the same state.
	var s := clampi(state, 0, 4)
	match event:
		&"ally_killed":
			if not morale_check_passes(bravery, modifier, THRESHOLD_ALLY_KILLED):
				s = mini(s + 1, int(MoraleState.FLEEING))
		&"heavy_hit":
			if not morale_check_passes(bravery, modifier, THRESHOLD_HEAVY_HIT):
				s = mini(s + 1, int(MoraleState.FLEEING))
		&"outnumbered":
			if not morale_check_passes(bravery, modifier, THRESHOLD_OUTNUMBERED):
				s = mini(s + 1, int(MoraleState.FLEEING))
		&"enemy_killed":
			if morale_check_passes(bravery, modifier, THRESHOLD_ENEMY_KILLED):
				s = maxi(s - 1, int(MoraleState.CONFIDENT))
		&"rally":
			if morale_check_passes(bravery, modifier, THRESHOLD_RALLY):
				if s == int(MoraleState.FLEEING):
					s = int(MoraleState.WAVERING)
				else:
					s = maxi(s - 1, int(MoraleState.CONFIDENT))
	return s
