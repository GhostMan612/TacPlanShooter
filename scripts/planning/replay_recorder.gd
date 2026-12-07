# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ReplayRecorder
extends RefCounted


static func capture(
	world: SimWorld,
	initial: MissionSnapshot,
	go_codes: Array,
	overrides: Array,
	map_id: String = "custom"
) -> ReplayManifest:
	if world == null or initial == null:
		return null
	if initial.captured_tick != 0 or world.tick < 1:
		return null
	var clean_id := ReplayManifest.safe_id(map_id)
	if clean_id.is_empty():
		clean_id = "op_replay"
	return ReplayManifest.create(world, initial, go_codes, overrides, clean_id)


# REA (TBW §A5.2, IDEAS-ONLY): free in-turn rewind, locked at the boundary.
# The plan history is a stack of deep-copied route-table snapshots
# (op_id -> Array[Vector2i]), one pushed before each committed route
# change. The first entry is the start-of-turn state. Pure functions:
# no time, no RNG — rewind is a determinism feature, so restoring from
# the same history always restores the same plan.
static func push_plan_state(history: Array, routes: Dictionary) -> void:
	history.append(routes.duplicate(true))


static func pop_plan_state(history: Array) -> Dictionary:
	if history.is_empty():
		return {}
	var snapshot := history.pop_back() as Dictionary
	return snapshot.duplicate(true)


static func start_plan_state(history: Array) -> Dictionary:
	if history.is_empty():
		return {}
	return (history[0] as Dictionary).duplicate(true)


static func truncate_plan_history(history: Array) -> void:
	if history.size() <= 1:
		return
	history.resize(1)


static func plan_history_depth(history: Array) -> int:
	return history.size()


static func clear_plan_history(history: Array) -> void:
	history.clear()
