# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimHostage
extends RefCounted


enum State { CAPTIVE, FOLLOWING, EXTRACTED, KIA }


var id: int = -1
var pos: Vector2 = Vector2.ZERO
var floor_idx: int = 0
var state: int = int(State.CAPTIVE)
var escort_op_id: int = -1
var duck_ticks: int = 0
var hp: int = 100


func is_alive() -> bool:
	return hp > 0 and state != int(State.KIA)


# REA wave 2 — graduated ROE (SWAT 4, IDEAS-ONLY): a secured hostage is
# one extracted to safety; a dead hostage is KIA by state or by hp.
# is_dead() is the exact negation of is_alive().
func is_secured() -> bool:
	return state == int(State.EXTRACTED)


func is_dead() -> bool:
	return state == int(State.KIA) or hp <= 0


func to_dict() -> Dictionary:
	return {
		"id": id,
		"px": pos.x,
		"py": pos.y,
		"floor": floor_idx,
		"state": state,
		"escort_op_id": escort_op_id,
		"duck_ticks": duck_ticks,
		"hp": hp,
	}


static func from_dict(d: Dictionary) -> SimHostage:
	var h := SimHostage.new()
	h.id = int(d.get("id", -1))
	h.pos = Vector2(float(d.get("px", 0.0)), float(d.get("py", 0.0)))
	h.floor_idx = int(d.get("floor", 0))
	h.state = int(d.get("state", int(State.CAPTIVE)))
	h.escort_op_id = int(d.get("escort_op_id", -1))
	h.duck_ticks = int(d.get("duck_ticks", 0))
	h.hp = int(d.get("hp", 100))
	return h
