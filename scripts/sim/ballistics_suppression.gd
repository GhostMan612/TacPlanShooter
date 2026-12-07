# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name BallisticsSuppression
extends RefCounted


enum Armor { LIGHT_IIA, MEDIUM_II, HEAVY_III_IV, SHIELD }
enum Medical { HEALTHY, WOUNDED, INCAPACITATED, KIA }


const ARMOR_TABLE: Dictionary = {
	&"light_iia": 2,
	&"medium_ii": 4,
	&"heavy_iii_iv": 8,
	&"shield": 3,
}


# M14: suppression is a bounded status — no single application may pin an
# operative longer than this, however many sources stack.
const MAX_SUPPRESSION_TICKS := 60


const CALIBERS: Array[Dictionary] = [
	{"name": &"9mm", "pen": 3},
	{"name": &"5.56", "pen": 6},
	{"name": &"7.62", "pen": 9},
]


var suppression: Dictionary = {}


func damage_for(caliber: StringName, armor: StringName) -> int:
	var pen := 0
	for c in CALIBERS:
		if c["name"] == caliber:
			pen = int(c["pen"])
	if pen <= 0:
		return 0
	return max(pen - int(ARMOR_TABLE.get(armor, 0)), 1)


# REA (JA2, idea-level): the LOS walk yields a hit chance, not just a
# boolean. Compose a base accuracy (e.g. CombatSystem.accuracy) with the
# chance-to-get-through from Visibility.chance_to_get_through: a shot
# that must pass a closed door, or has no path at all, is worth less than
# the same shot in the open. Pure function — no RNG, no state — so it is
# deterministic-sim-safe. Live fire resolution (CombatSystem._fire) does
# not call this yet: wiring it in changes hit resolution and is a
# follow-up decision, not part of this copy.
static func effective_hit_chance(base_accuracy: float, chance_to_get_through: float) -> float:
	return clampf(base_accuracy * clampf(chance_to_get_through, 0.0, 1.0), 0.0, 1.0)


func apply_suppression(op_id: int, ticks: int) -> void:
	suppression[op_id] = mini(ticks, MAX_SUPPRESSION_TICKS)


func suppressed_ticks(op_id: int) -> int:
	return int(suppression.get(op_id, 0))


func medical_state(health: StringName) -> int:
	if health == &"wounded":
		return int(Medical.WOUNDED)
	if health == &"incapacitated":
		return int(Medical.INCAPACITATED)
	if health == &"kia":
		return int(Medical.KIA)
	return int(Medical.HEALTHY)
