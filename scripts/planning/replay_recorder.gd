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
