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

const MAX_STRESS := 100
const GUNSHOT_STRESS_TICKS := 300
const CALM_SLOW_TICKS := 1800
const CALM_FAST_TICKS := 300
const ENEMY_BREAK_SPLIT_DELTA := 25


# REA wave 2 — turn end by idle time (OpenApoc battle.cpp:updateTB,
# IDEAS-ONLY, GPL-3.0). Low-morale units interrupt first: the threshold
# matches EnemyAi.surrender_check (morale <= 20).
const LOW_MORALE_THRESHOLD := 20


static func is_low_morale(morale: int) -> bool:
	return morale <= LOW_MORALE_THRESHOLD


# Deterministic interrupt order: lowest morale first, then highest stress,
# then lowest unit id. Input: Array of {"id": int, "morale": int,
# "stress": int}; returns the unit ids in interrupt order.
static func order_interrupt_queue(units: Array) -> Array[int]:
	var rows: Array = units.duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := int(a.get("morale", 0))
		var mb := int(b.get("morale", 0))
		if ma != mb:
			return ma < mb
		var sa := int(a.get("stress", 0))
		var sb := int(b.get("stress", 0))
		if sa != sb:
			return sa > sb
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	var out: Array[int] = []
	for r in rows:
		out.append(int((r as Dictionary).get("id", -1)))
	return out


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
