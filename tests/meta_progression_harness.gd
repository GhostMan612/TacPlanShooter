# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree

const TEST_SAVE_PATH := "user://prf_test_progression.json"

var _initialized := false


func _init() -> void:
	call_deferred("_ensure_initialized")


func _ensure_initialized() -> void:
	if not _initialized:
		_initialize()


func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	var failures := 0
	failures += _test_save_load()
	failures += _test_save_type_guard()
	failures += _test_save_disk_integrity()
	failures += _test_xp_roles()
	failures += _test_armory_tree()
	failures += _test_pvp_budget()
	failures += _test_mission_grading()
	print("[HARNESS] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_mission_grading() -> int:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 1337)
	var g := MissionGrading.new()
	var rp := int(g.grade(w, true)["rp"])
	var xp := int(g.grade(w, true)["xp"])
	var ok := rp == MissionGrading.RP_OBJECTIVE + MissionGrading.RP_ZERO_CASUALTIES
	ok = ok and int(g.grade(w, false)["rp"]) == MissionGrading.RP_ZERO_CASUALTIES
	ok = ok and xp == rp
	print("[HARNESS] mp_mission_grading %s (rp=%d)" % ["PASS" if ok else "FAIL", rp])
	return 0 if ok else 1


func _test_save_load() -> int:
	var s := ProgressionSave.new()
	var p := UnitProfile.new()
	p.operative_id = 1
	p.equip(&"weapon_carbine_compact")
	s.profiles.append(p)
	p.earn_xp(100)
	s.campaign_state["total_rp"] = 50
	var bought := s.unlock_item(&"tool_heartbeat_sensor", 25)
	var json := s.save_json()
	var s2 := ProgressionSave.new()
	var ok: bool = bought and s2.load_json(json) and s2.profiles.size() == 1 and s2.profiles[0].xp == 100
	ok = ok and s2.profiles[0].equipped.has(&"weapon_carbine_compact") and int(s2.campaign_state.get("total_rp", 0)) == 25 and s2.unlocked_items().has("tool_heartbeat_sensor")
	print("[HARNESS] mp_save_load %s" % ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


# m61: valid JSON with the wrong shape must return false, never raise a
# runtime type error; M21: an unknown/newer version is refused, never wiped.
func _test_save_type_guard() -> int:
	var s := ProgressionSave.new()
	var ok := true
	ok = ok and not s.load_json("[1, 2]")
	ok = ok and s.last_load_error == "wrong_shape"
	ok = ok and not s.load_json("\"x\"")
	ok = ok and not s.load_json("{\"version\": 1, \"profiles\": {}, \"campaign\": {}}")
	ok = ok and not s.load_json("{\"version\": 1, \"profiles\": [], \"campaign\": []}")
	ok = ok and not s.load_json("{\"version\": 1, \"profiles\": [42], \"campaign\": {}}")
	ok = ok and not s.load_json("{\"version\": 99, \"profiles\": [], \"campaign\": {}}")
	ok = ok and s.last_load_error == "unsupported_version"
	ok = ok and not s.load_json("{\"version\": 0, \"profiles\": [], \"campaign\": {}}")
	# A failed load_json must not half-apply: previously loaded state stays.
	var p := UnitProfile.new()
	p.operative_id = 7
	s.profiles.append(p)
	ok = ok and not s.load_json("[1, 2]")
	ok = ok and s.profiles.size() == 1 and (s.profiles[0] as UnitProfile).operative_id == 7
	# The current schema still loads after the refusals above.
	ok = ok and s.load_json("{\"version\": 1, \"profiles\": [], \"campaign\": {\"total_rp\": 5}}")
	ok = ok and s.last_load_error == "" and int(s.campaign_state.get("total_rp", 0)) == 5
	print("[HARNESS] mp_save_shape %s" % ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


# M21: atomic writes, versioned backups that are never overwritten, and a
# failed load that can never clobber the file it could not read. Exercises
# only a throwaway user:// test file, never the player's real save.
func _test_save_disk_integrity() -> int:
	var ok := true
	var base := TEST_SAVE_PATH
	_remove_test_save_files(base)
	var s := ProgressionSave.new()
	var p := UnitProfile.new()
	p.operative_id = 3
	p.earn_xp(40)
	s.profiles.append(p)
	s.campaign_state["total_rp"] = 12
	ok = ok and s.save_to_path(base)
	ok = ok and not FileAccess.file_exists(base + ".tmp")
	var loaded := ProgressionSave.load_from_path(base)
	ok = ok and not loaded.load_failed and loaded.profiles.size() == 1 and (loaded.profiles[0] as UnitProfile).xp == 40 and int(loaded.campaign_state.get("total_rp", 0)) == 12
	# Corrupt the file: the failed load preserves the payload in .bak.1,
	# leaves the original untouched, and the returned save is flagged so it
	# can never overwrite the original.
	ok = ok and _write_text(base, "[1, 2]")
	var failed := ProgressionSave.load_from_path(base)
	ok = ok and failed.load_failed and failed.last_load_error == "wrong_shape"
	ok = ok and failed.profiles.is_empty()
	ok = ok and FileAccess.file_exists(base + ".bak.1")
	ok = ok and _read_text(base + ".bak.1") == "[1, 2]"
	ok = ok and _read_text(base) == "[1, 2]"
	ok = ok and not failed.save_to_path(base)
	ok = ok and _read_text(base) == "[1, 2]"
	# A second failure rotates generations instead of destroying the first.
	ok = ok and _write_text(base, "{\"version\": 99, \"profiles\": [], \"campaign\": {}}")
	var failed2 := ProgressionSave.load_from_path(base)
	ok = ok and failed2.load_failed and failed2.last_load_error == "unsupported_version"
	ok = ok and _read_text(base + ".bak.1") == "{\"version\": 99, \"profiles\": [], \"campaign\": {}}"
	ok = ok and _read_text(base + ".bak.2") == "[1, 2]"
	ok = ok and not failed2.save_to_path(base)
	ok = ok and _read_text(base) == "{\"version\": 99, \"profiles\": [], \"campaign\": {}}"
	# Recovery: explicitly discarding the failed load clears the guard, and
	# only then can the instance save again.
	ok = ok and failed2.discard_failed_load(base)
	ok = ok and not failed2.load_failed
	ok = ok and failed2.save_to_path(base)
	ok = ok and not ProgressionSave.load_from_path(base).load_failed
	_remove_test_save_files(base)
	print("[HARNESS] mp_save_disk %s" % ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


func _write_text(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t


func _remove_test_save_files(base: String) -> void:
	for suffix in ["", ".tmp", ".bak", ".bak.1", ".bak.2", ".bak.3"]:
		var path: String = base + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _test_xp_roles() -> int:
	var p := UnitProfile.new()
	p.operative_id = 2
	var ok := p.xp == 0
	p.earn_xp(50)
	p.assign_role(UnitProfile.Role.MEDIC_RESCUE)
	ok = ok and p.xp == 50 and p.role == int(UnitProfile.Role.MEDIC_RESCUE)
	print("[HARNESS] mp_xp_roles %s" % ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


func _test_armory_tree() -> int:
	var a := ArmoryCatalog.new()
	a.unlock(&"weapon_smg_standard")
	var ok := a.is_unlocked(&"weapon_smg_standard") and not a.is_unlocked(&"vehicle_raid_van")
	a.unlock(&"vehicle_raid_van")
	ok = ok and a.is_unlocked(&"vehicle_raid_van")
	print("[HARNESS] mp_armory_tree %s" % ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


func _test_pvp_budget() -> int:
	var a := ArmoryCatalog.new()
	for item in a.WEAPONS:
		a.unlock(item)
	var p := UnitProfile.new()
	for item in a.WEAPONS:
		p.equip(item)
	var screen := ArmoryScreen.new()
	screen.armory = a
	var ok := screen.valid_for_pvp(p)
	screen.free()
	print("[HARNESS] mp_pvp_budget %s (points=%d max=%d)" % ["PASS" if ok else "FAIL", p.loadout_points(), a.STANDARDIZED_LOADOUT_POINTS])
	return 0 if ok else 1
