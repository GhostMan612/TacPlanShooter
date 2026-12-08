# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name DoorSystem
extends RefCounted


enum State { OPEN, CLOSED_UNLOCKED, LOCKED, BARRICADED, BREACHED_DESTROYED }


# Door Kickers 1 (2014, KillHouse) — proprietary, IDEAS-ONLY. Fresh
# reimplementation from the observed behaviour; no DK code or assets.
# The door has a delay, so the breach has two jobs: an explicit open delay
# during which the opener can't fire; opener + shooter as two troopers
# (the shooter is the nearest covering operative at open time, or -1 when
# the opener works alone); an invalid-firing-position indicator at plan
# time lives in RouteSanitizer. Turns every hard door into a small
# synchronised operation. Deliberately NOT copied: breach tools, noise
# propagation, go-code choreography — those stay out of this PR.
const OPEN_DELAY_TICKS: int = 30


var doors: Dictionary = {}
# cell -> {"opener": int, "shooter": int, "due": int, "method": StringName}.
# An entry exists from begin_open until the door finishes opening
# (complete_open / cancel_open) or the sim restores without it.
var openings: Dictionary = {}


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


# Start opening a door: records the two jobs (opener + shooter) and the
# tick the door finishes opening. Returns false when the cell is not a
# door, is already open / destroyed, or is already opening.
func begin_open(cell: Vector2i, opener_id: int, shooter_id: int, now_tick: int, delay_ticks: int = OPEN_DELAY_TICKS) -> bool:
	if not doors.has(cell) or openings.has(cell):
		return false
	var st := state(cell)
	if st == int(State.OPEN) or st == int(State.BREACHED_DESTROYED):
		return false
	openings[cell] = {
		"opener": int(opener_id),
		"shooter": int(shooter_id),
		"due": int(now_tick) + maxi(1, int(delay_ticks)),
		"method": &"open",
	}
	return true


func is_opening(cell: Vector2i) -> bool:
	return openings.has(cell)


func opening_for(cell: Vector2i) -> Dictionary:
	if not openings.has(cell):
		return {}
	return (openings[cell] as Dictionary).duplicate(true)


# True while `op_id` is the opener of a door that has not finished opening
# yet. CombatSystem.can_fire asks this: the opener can't fire during the
# delay — the shooter covers.
func is_opener_busy(op_id: int, now_tick: int) -> bool:
	for entry in openings.values():
		var rec := entry as Dictionary
		if int(rec.get("opener", -1)) == int(op_id) and int(rec.get("due", 0)) > int(now_tick):
			return true
	return false


func shooter_for(cell: Vector2i) -> int:
	if not openings.has(cell):
		return -1
	return int((openings[cell] as Dictionary).get("shooter", -1))


# The delay elapsed: the door is open and the opening record is gone.
func complete_open(cell: Vector2i) -> bool:
	if not openings.has(cell):
		return false
	openings.erase(cell)
	open(cell)
	return true


func cancel_open(cell: Vector2i) -> void:
	openings.erase(cell)


# Opening rows for snapshots: [x, y, opener, shooter, due, method].
# Sorted by cell so snapshots are deterministic.
func openings_to_array() -> Array:
	var rows: Array = []
	for cell in GreyboxMap.sorted_cells(openings):
		var rec: Dictionary = openings[cell]
		rows.append([cell.x, cell.y, int(rec.get("opener", -1)), int(rec.get("shooter", -1)), int(rec.get("due", 0)), String(rec.get("method", "open"))])
	return rows


func set_openings(rows: Array) -> void:
	openings.clear()
	for row in rows:
		if typeof(row) != TYPE_ARRAY or (row as Array).size() < 5:
			continue
		var cell := Vector2i(int(row[0]), int(row[1]))
		openings[cell] = {
			"opener": int(row[2]),
			"shooter": int(row[3]),
			"due": int(row[4]),
			"method": StringName(String(row[5])) if (row as Array).size() >= 6 else &"open",
		}


func to_array() -> Array:
	var rows: Array = []
	for cell in GreyboxMap.sorted_cells(doors):
		var door: Dictionary = doors[cell]
		rows.append([cell.x, cell.y, int(door["state"]), int(door["lock_level"])])
	return rows


static func from_array(rows: Array) -> DoorSystem:
	var system := DoorSystem.new()
	for row in rows:
		var cell := Vector2i(int(row[0]), int(row[1]))
		system.doors[cell] = {"state": int(row[2]), "lock_level": int(row[3])}
	return system
