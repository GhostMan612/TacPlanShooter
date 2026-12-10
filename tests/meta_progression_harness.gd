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
	# PR-G (M22): on success everything computed is banked; on failure
	# only independently-computed achievement credit is banked and the
	# objective / zero-casualty / speed bonuses are forfeited.
	var gs := g.grade(w, true)
	ok = ok and int(gs["rp_banked"]) == rp and int(gs["rp_forfeited"]) == 0
	var gf := g.grade(w, false)
	ok = ok and int(gf["rp_banked"]) == 0 and int(gf["rp_forfeited"]) == MissionGrading.RP_ZERO_CASUALTIES
	# Partial credit: one hostage extracted + one enemy secured on a
	# failed mission banks 20 + 15; the zero-casualty bonus is forfeited.
	var w2 := SimWorld.new()
	w2.setup(GreyboxMap.build_default(), 1337)
	var h2 := w2.add_hostage(0, Vector2i(5, 5), 0)
	h2.state = int(SimHostage.State.EXTRACTED)
	w2.secured_enemies[10] = true
	var gp := g.grade(w2, false)
	ok = ok and int(gp["rp"]) == MissionGrading.RP_ZERO_CASUALTIES + MissionGrading.RP_HOSTAGE_EXTRACTED + MissionGrading.RP_ENEMY_SECURED
	ok = ok and int(gp["rp_banked"]) == MissionGrading.RP_HOSTAGE_EXTRACTED + MissionGrading.RP_ENEMY_SECURED
	ok = ok and int(gp["rp_forfeited"]) == MissionGrading.RP_ZERO_CASUALTIES
	# Hostage KIA on a failed mission: the penalty wipes the partial
	# credit too (banked clamps at 0); nothing is banked.
	var w3 := SimWorld.new()
	w3.setup(GreyboxMap.build_default(), 1337)
	var h3 := w3.add_hostage(0, Vector2i(5, 5), 0)
	h3.state = int(SimHostage.State.KIA)
	var gk := g.grade(w3, false)
	ok = ok and int(gk["rp"]) == 0 and int(gk["rp_banked"]) == 0 and int(gk["rp_forfeited"]) == 0
	# XP split: exact, deterministic, remainder to the front of the squad.
	var sh100 := MissionGrading.split_xp(100, 4)
	ok = ok and sh100.size() == 4 and sh100[0] == 25 and sh100[1] == 25 and sh100[2] == 25 and sh100[3] == 25
	var sh101 := MissionGrading.split_xp(101, 4)
	ok = ok and sh101.size() == 4 and sh101[0] == 26 and sh101[1] == 25 and sh101[2] == 25 and sh101[3] == 25
	var sh101_sum := 0
	for v in sh101:
		sh101_sum += v
	ok = ok and sh101_sum == 101
	var sh0 := MissionGrading.split_xp(0, 3)
	ok = ok and sh0.size() == 3 and sh0[0] == 0 and sh0[2] == 0
	ok = ok and MissionGrading.split_xp(10, 0).is_empty()
	var sh7 := MissionGrading.split_xp(7, 1)
	ok = ok and sh7.size() == 1 and sh7[0] == 7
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
	# PR-G (M22): duplicate() round-trips every field and is independent.
	var q := UnitProfile.new()
	q.operative_id = 4
	q.codename = &"specter"
	q.assign_role(UnitProfile.Role.MARKSMAN_OVERWATCH)
	q.earn_xp(80)
	q.add_ribbon(&"RIBBON_S_RANK")
	q.equip(&"weapon_smg_standard")
	q.training_tiers[&"firearms"] = 2
	var qc := q.duplicate()
	ok = ok and qc != null and qc.operative_id == 4 and qc.codename == &"specter" and qc.role == int(UnitProfile.Role.MARKSMAN_OVERWATCH)
	ok = ok and qc.xp == 80 and qc.mission_ribbons.has(&"RIBBON_S_RANK") and qc.equipped.has(&"weapon_smg_standard") and qc.stat_tier(&"firearms") == 2
	qc.earn_xp(20)
	qc.training_tiers[&"firearms"] = 3
	ok = ok and q.xp == 80 and q.stat_tier(&"firearms") == 2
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