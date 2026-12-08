# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name DoorSystem
extends RefCounted


enum State { OPEN, CLOSED_UNLOCKED, LOCKED, BARRICADED, BREACHED_DESTROYED }


# Tile as 4 parts with alt / die (OpenXcom, GPL-3.0, IDEAS-ONLY). A door is
# data, not an object: its OBJECT tile part swaps to `alt_part` when opened
# and to `die_part` when destroyed (see TilePart). The cross-references live
# in a separate dict so open()/breach()/unlock_quietly() — which rebuild the
# door record — cannot drop them. Defaults are the TilePart ids; callers
# may override per door with set_part_ids().
var doors: Dictionary = {}
var door_parts: Dictionary = {}


func set_part_ids(cell: Vector2i, alt_part: StringName, die_part: StringName) -> void:
	door_parts[cell] = {"alt": alt_part, "die": die_part}


func alt_part_id(cell: Vector2i) -> StringName:
	if door_parts.has(cell):
		return StringName(String((door_parts[cell] as Dictionary).get("alt", "door_open")))
	return &"door_open"


func die_part_id(cell: Vector2i) -> StringName:
	if door_parts.has(cell):
		return StringName(String((door_parts[cell] as Dictionary).get("die", "door_rubble")))
	return &"door_rubble"


func add_door(cell: Vector2i) -> void:
	doors[cell] = {"state": int(State.CLOSED_UNLOCKED), "lock_level": 0}


func has(cell: Vector2i) -> bool:
	return doors.has(cell)


func state(cell: Vector2i) -> int:
	if not doors.has(cell):
		return int(State.OPEN)
	return int(doors[cell].get("state", int(State.OPEN)))


func set_lock(cell: Vector2i, level: int) -> void:
	if doors.has(cell):
		doors[cell]["lock_level"] = clamp(int(level), 0, 2)


func open(cell: Vector2i) -> void:
	doors[cell] = {"state": int(State.OPEN), "lock_level": 0}


func is_passable(cell: Vector2i) -> bool:
	var st := state(cell)
	return st == int(State.OPEN) or st == int(State.BREACHED_DESTROYED)


func breach(cell: Vector2i, method: StringName) -> bool:
	var st := state(cell)
	if st == int(State.BARRICADED):
		doors[cell] = {"state": int(State.BREACHED_DESTROYED), "lock_level": 0}
		return true
	if st == int(State.LOCKED):
		var lvl := int(doors[cell].get("lock_level", 0))
		if method == &"c4" or method == &"shotgun_breach" or (method == &"ram" and lvl <= 1):
			doors[cell] = {"state": int(State.BREACHED_DESTROYED), "lock_level": 0}
			return true
		return false
	doors[cell] = {"state": int(State.BREACHED_DESTROYED), "lock_level": 0}
	return true


func unlock_quietly(cell: Vector2i) -> bool:
	var st := state(cell)
	if st == int(State.BARRICADED):
		return false
	doors[cell] = {"state": int(State.OPEN), "lock_level": 0}
	return true


func to_array() -> Array:
	var rows: Array = []
	for cell in GreyboxMap.sorted_cells(doors):
		var door: Dictionary = doors[cell]
		rows.append([cell.x, cell.y, int(door["state"]), int(door["lock_level"]), String(alt_part_id(cell)), String(die_part_id(cell))])
	return rows


static func from_array(rows: Array) -> DoorSystem:
	var system := DoorSystem.new()
	for row in rows:
		var cell := Vector2i(int(row[0]), int(row[1]))
		system.doors[cell] = {"state": int(row[2]), "lock_level": int(row[3])}
		if (row as Array).size() >= 6:
			system.set_part_ids(cell, StringName(String(row[4])), StringName(String(row[5])))
	return system
