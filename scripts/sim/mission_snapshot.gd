# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# MissionSnapshot is the serializable envelope around
# SimWorld.snapshot_data(): one capture per save / replay manifest,
# restored with restore_into().
#
# RNG table section (JA2 SaveLoadGame, idea-level only): the snapshot
# carries the whole pre-generated RNG table + cursor as a versioned
# "rng_table" section, so a reloaded mission replays the identical
# random future instead of re-seeding. It is attached explicitly via
# capture_with_rng() because SimWorld still owns a legacy
# RandomNumberGenerator (snapshot_data() persists it as the rng_seed /
# rng_state ints) and this section is the DeterministicRng stream
# position. Wiring SimWorld.rng over to DeterministicRng — so plain
# capture() can attach the table itself — is a follow-up, deliberately
# not done here. Restore the stream position with rng_table() and hand
# the rebuilt DeterministicRng to whatever owns the sim draws.
class_name MissionSnapshot
extends RefCounted


const RNG_TABLE_VERSION := 1

var data := {}
var captured_tick := -1


static func capture(world: SimWorld) -> MissionSnapshot:
	var s := MissionSnapshot.new()
	s.data = world.snapshot_data()
	s.captured_tick = world.tick
	return s


static func capture_with_rng(world: SimWorld, rng: DeterministicRng) -> MissionSnapshot:
	var s := capture(world)
	s.data["rng_table"] = {
		"version": RNG_TABLE_VERSION,
		"state": rng.to_state(),
	}
	return s


func has_rng_table() -> bool:
	if not data.has("rng_table"):
		return false
	var section := data["rng_table"] as Dictionary
	return section.has("state") and (section["state"] as Dictionary).has("table")


func rng_table() -> DeterministicRng:
	if not has_rng_table():
		return null
	return DeterministicRng.from_state((data["rng_table"] as Dictionary)["state"])


func restore_into(world: SimWorld) -> void:
	world.restore_from_data(data)
