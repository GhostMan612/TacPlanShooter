# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[DOCTRINE] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_doctrine_unlocks()
	_test_loadout_bridge()
	_test_skill_accuracy()
	_test_campaign_maps()
	print("[DOCTRINE] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_doctrine_unlocks() -> void:
	var state := {"total_rp": 200}
	var ok := SquadDoctrine.next_cost(state, &"cqb_assault") == 35
	ok = ok and SquadDoctrine.unlock_next(state, &"cqb_assault")
	ok = ok and int(state["total_rp"]) == 165 and SquadDoctrine.tier_of(state, &"cqb_assault") == 1
	ok = ok and SquadDoctrine.next_cost(state, &"cqb_assault") == 60
	ok = ok and SquadDoctrine.unlock_next(state, &"cqb_assault")
	ok = ok and int(state["total_rp"]) == 105 and SquadDoctrine.tier_of(state, &"cqb_assault") == 2
	ok = ok and SquadDoctrine.next_cost(state, &"cqb_assault") == -1 and not SquadDoctrine.unlock_next(state, &"cqb_assault")
	ok = ok and SquadDoctrine.bonus_firearms_stat(state) == 16
	ok = ok and SquadDoctrine.unlock_next(state, &"stealth_recon") and SquadDoctrine.unlock_next(state, &"coordinated_breach")
	ok = ok and SquadDoctrine.extra_heartbeat_radius(state) == 1 and SquadDoctrine.bonus_tapin_cp(state) == 1
	_check("doctrine_branch_tiers_and_bonuses", ok)


func _test_loadout_bridge() -> void:
	var prep := MissionPrepScreen.new()
	var roster := ArmoryScreen.default_roster()
	for i in range(roster.size()):
		roster[i].training_tiers[&"firearms"] = 3
		roster[i].training_tiers[&"leadership"] = 2
	prep.roster = roster
	prep.selected_ids = [0]
	prep.kit_choices = {0: {"weapon_idx": 0, "armor_idx": 0, "tool_idx": 0}}
	prep.squad_choices = {0: "red"}
	var loadout := prep.build_loadout()
	var ok := loadout.size() == 1
	if ok:
		var cfg: Dictionary = loadout[0]
		var sk: Dictionary = cfg.get("skills", {})
		ok = int(cfg.get("operative_id", -1)) >= 0
		ok = ok and int(sk.get("firearms", 0)) >= 80 and int(sk.get("leadership", 0)) >= 70
		ok = ok and int(cfg.get("cp_bonus", -1)) >= 0 and int(cfg.get("heartbeat_radius", -1)) >= 0
	_check("mission_prep_carries_trained_skills", ok)
	prep.free()


func _test_skill_accuracy() -> void:
	var skilled := SimOperative.new()
	skilled.skills[&"firearms"] = 90
	var raw := SimOperative.new()
	raw.skills[&"firearms"] = 40
	_check("firearms_skill_changes_accuracy", skilled.firearms_accuracy_bonus() > raw.firearms_accuracy_bonus())


func _test_campaign_maps() -> void:
	var ids := [
		"op01_glass_house", "op02_night_shift", "op03_iron_shutter", "op04_silent_relay",
		"op05_penthouse_lock", "op06_redline_terminal", "op07_blackwater_pier",
		"op08_cold_vault", "op09_signal_tower", "op10_sovereign_citadel",
	]
	var ok := true
	var min_spawns := 99
	for id in ids:
		var path: String = "res://data/maps/%s.json" % id
		var f := FileAccess.open(path, FileAccess.READ)
		var j := JSON.new()
		var spawn_count := 0
		if f == null or j.parse(f.get_as_text()) != OK or typeof(j.data) != TYPE_DICTIONARY:
			ok = false
		else:
			spawn_count = (j.data.get("ai_spawns", []) as Array).size()
		var m := MapLoader.load_from_json(path)
		if m == null or spawn_count < 5 or not MapEditorValidator.validate(m, true).is_empty():
			ok = false
		min_spawns = mini(min_spawns, spawn_count)
	_check("all_ten_campaign_maps_upgraded", ok, "min_spawns=%d" % min_spawns)
