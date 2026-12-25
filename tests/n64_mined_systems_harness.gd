# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var _failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[N64_SYSTEMS] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_special_objects_skill_and_fuse()
	_test_patrol_routes_and_goap_interrupt()
	_test_difficulty_end_to_end()
	_test_landmarks_gamepad_and_doom64_lighting()
	print("[N64_SYSTEMS] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_special_objects_skill_and_fuse() -> void:
	var fast_ticks := _run_bomb_defusal_ticks(90)
	var slow_ticks := _run_bomb_defusal_ticks(30)
	_check("special_object_bomb_skill_scaling", fast_ticks > 0 and slow_ticks > fast_ticks, "fast=%d slow=%d" % [fast_ticks, slow_ticks])

	var m_sec := GreyboxMap.build_default()
	var door_cell := Vector2i(8, 6)
	m_sec.door_open[door_cell] = false
	m_sec.door_states[door_cell] = &"LOCKED"
	m_sec.special_objects.append({
		"id": "sec_hub",
		"floor": 0,
		"cell": [3, 3],
		"kind": "security",
		"required_ticks": 20,
		"linked_doors": [[8, 6]],
	})
	var w_sec := SimWorld.new()
	w_sec.setup(m_sec, 42)
	var empty_cmds: Array[AgentCommand] = []
	var op_sec := w_sec.add_operative(0, Vector2i(3, 3), empty_cmds, 0)
	op_sec.skills[&"electronics"] = 90
	w_sec.add_enemy(10, Vector2i(12, 6), &"patrol_sentry", 180.0, 0)
	w_sec.ai.blackboard.set_alert(10, int(ThreatBlackboard.Alert.ALERTED))
	var scan_before := TacticalScanner.inspect_cell(w_sec.map, w_sec, 0, Vector2i(3, 3))
	for i in range(25):
		w_sec.step()
	var sec_ok := w_sec.special_objects.security_disabled
	sec_ok = sec_ok and bool(w_sec.map.door_open.get(door_cell, false))
	sec_ok = sec_ok and w_sec.ai.blackboard.alert_of(10) == int(ThreatBlackboard.Alert.UNAWARE)
	sec_ok = sec_ok and StringName(scan_before.get("category", &"")) == &"special_object"
	_check("special_object_security_unlock_and_deescalate", sec_ok)

	var m_fuse := GreyboxMap.build_default()
	m_fuse.special_objects.append({
		"id": "timed_bomb",
		"floor": 0,
		"cell": [12, 4],
		"kind": "bomb",
		"required_ticks": 60,
		"fuse_ticks": 15,
	})
	var w_fuse := SimWorld.new()
	w_fuse.setup(m_fuse, 99)
	w_fuse.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
	for i in range(20):
		w_fuse.step()
	var fuse_ok := w_fuse.special_objects.any_detonated() and w_fuse.victory.status == &"defeat" and w_fuse.victory.reason == &"bomb_detonated"
	_check("special_object_bomb_fuse_defeat", fuse_ok, "status=%s reason=%s" % [String(w_fuse.victory.status), String(w_fuse.victory.reason)])

	var m_diff := GreyboxMap.build_default()
	m_diff.special_objects.append({"id": "tier1_term", "floor": 0, "cell": [4, 4], "kind": "computer", "required_ticks": 30, "min_difficulty": 2})
	var w_rec := SimWorld.new()
	w_rec.setup(m_diff, 11, int(SimConstants.Difficulty.RECRUIT))
	var w_t1 := SimWorld.new()
	w_t1.setup(m_diff, 11, int(SimConstants.Difficulty.TIER_ONE))
	_check("special_object_difficulty_gating", w_rec.special_objects.incomplete_count() == 0 and w_t1.special_objects.incomplete_count() == 1)

	var m_snap := GreyboxMap.build_default()
	m_snap.special_objects.append({"id": "snap_comp", "floor": 0, "cell": [3, 3], "kind": "computer", "required_ticks": 40})
	var w_a := SimWorld.new()
	w_a.setup(m_snap, 77)
	w_a.add_operative(0, Vector2i(3, 3), empty_cmds, 0)
	for i in range(15):
		w_a.step()
	var snap := MissionSnapshot.capture(w_a)
	var w_b := SimWorld.new()
	w_b.setup(m_snap, 77)
	snap.restore_into(w_b)
	for i in range(35):
		w_a.step()
		w_b.step()
	_check("special_object_snapshot_determinism", w_a.special_objects.completed_count() == 1 and w_a.state_hash() == w_b.state_hash())


func _run_bomb_defusal_ticks(demo_skill: int) -> int:
	var m := GreyboxMap.build_default()
	m.special_objects.append({"id": "b1", "floor": 0, "cell": [3, 3], "kind": "bomb", "required_ticks": 90})
	var w := SimWorld.new()
	w.setup(m, 1337)
	var empty_cmds: Array[AgentCommand] = []
	var op := w.add_operative(0, Vector2i(3, 3), empty_cmds, 0)
	op.skills[&"demolitions"] = demo_skill
	for t in range(1, 200):
		w.step()
		if w.special_objects.completed_count() == 1:
			return t
	return -1


func _test_patrol_routes_and_goap_interrupt() -> void:
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 555)
	var start_cell := Vector2i(11, 3)
	w.add_enemy(10, start_cell, &"patrol_sentry", 0.0, 0)
	var rng_before: Dictionary = w.rng.to_state()
	var pts := w.configure_enemy_patrol(10, [[11, 8], [13, 8]], false)
	var rng_unchanged: bool = w.rng.to_state() == rng_before
	for i in range(90):
		w.step()
	var actor: SimOperative = w.enemy_actors[10]
	var brain: EnemyAi = w.ai.enemies[10]
	var moved := GridUtil.cell_of(actor.pos) != start_cell and brain.state == int(EnemyAi.State.PATROL)
	_check("patrol_authored_route_moves_and_isolates_rng", pts.size() >= 2 and moved and rng_unchanged)

	var op02 := MapLoader.load_from_json("res://data/maps/op02_night_shift.json")
	var h1 := _run_rand_patrol_hash(op02, 1337)
	var h2 := _run_rand_patrol_hash(op02, 1337)
	_check("patrol_seeded_randroutedef_deterministic", h1["moved"] and h1["hash"] == h2["hash"] and h1["rng_ok"], "moved=%s eq=%s rng=%s pts=%d start=%s end=%s" % [str(h1["moved"]), str(h1["hash"] == h2["hash"]), str(h1["rng_ok"]), int(h1["pts_count"]), str(h1["start"]), str(h1["end"])])
	var seeded := SimWorld.new()
	seeded.setup(m, 555)
	seeded.add_enemy(10, start_cell, &"patrol_sentry")
	var before := seeded.rng.to_state()
	var route := seeded.configure_enemy_patrol(10, [], true)
	_check("patrol_deterministic_rng_route", route == [Vector2i(10, 5), Vector2i(11, 1), start_cell])
	_check("patrol_local_rng_repeatable", route == seeded.configure_enemy_patrol(10, [], true) and seeded.rng.to_state() == before)

	var w_int := SimWorld.new()
	w_int.setup(m, 202)
	w_int.add_enemy(10, Vector2i(11, 3), &"patrol_sentry", 90.0, 0)
	w_int.configure_enemy_patrol(10, [[11, 9]], false)
	var empty_cmds: Array[AgentCommand] = []
	w_int.add_operative(0, Vector2i(11, 6), empty_cmds, 0)
	for i in range(15):
		w_int.step()
	var int_brain: EnemyAi = w_int.ai.enemies[10]
	_check("patrol_interrupts_on_contact", w_int.ai.blackboard.has_threat(10) and int_brain.state != int(EnemyAi.State.PATROL))


func _run_rand_patrol_hash(m: GreyboxMap, seed_val: int) -> Dictionary:
	var w := SimWorld.new()
	w.setup(m, seed_val)
	var eid := 10
	var rng_before: Dictionary = w.rng.to_state()
	var first_id := -1
	var first_start := Vector2i(-1, -1)
	var first_pts := 0
	for entry in m.ai_spawns:
		var cell := MapEditorValidator.cell_of(entry.get("cell", []))
		if m.in_bounds(cell) and not m.is_solid(cell):
			w.add_enemy(eid, cell, StringName(String(entry.get("archetype", "patrol_sentry"))), float(entry.get("facing_deg", 0.0)), 0)
			var pts := w.configure_enemy_patrol(eid, entry.get("patrol", []), bool(entry.get("rand_patrol", false)))
			if first_id < 0 and not pts.is_empty():
				first_id = eid
				first_start = cell
				first_pts = pts.size()
			eid += 1
	var rng_ok: bool = w.rng.to_state() == rng_before
	var moved := false
	var end_cell := first_start
	for i in range(120):
		w.step()
		if first_id >= 0:
			var a: SimOperative = w.enemy_actors[first_id]
			end_cell = GridUtil.cell_of(a.pos)
			if end_cell != first_start:
				moved = true
	return {"moved": moved, "hash": w.state_hash(), "rng_ok": rng_ok, "pts_count": first_pts, "start": first_start, "end": end_cell}


func _test_difficulty_end_to_end() -> void:
	var m := GreyboxMap.build_default()
	var empty_cmds: Array[AgentCommand] = []
	var reactions: Array[int] = []
	var rps: Array[int] = []
	for d in [int(SimConstants.Difficulty.RECRUIT), int(SimConstants.Difficulty.VETERAN), int(SimConstants.Difficulty.TIER_ONE)]:
		var w := SimWorld.new()
		w.setup(m, 1337, d)
		w.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
		w.add_enemy(10, Vector2i(12, 6), &"room_anchor", 180.0, 0)
		reactions.append(w.combat.reaction_for_world(w, 10))
		rps.append(int(MissionGrading.new().grade(w, true)["rp"]))
	var react_ok := reactions[0] > reactions[1] and reactions[1] > reactions[2]
	var rp_ok := rps[2] > rps[1] and rps[1] > rps[0]
	var cadence_ok := GoapPlanner.should_replan(24, 0, AiArchetypes.goap_cadence(0)) and not GoapPlanner.should_replan(12, 0, AiArchetypes.goap_cadence(0))
	cadence_ok = cadence_ok and GoapPlanner.should_replan(8, 0, AiArchetypes.goap_cadence(2))
	_check("difficulty_reactions_cadence_and_rp", react_ok and rp_ok and cadence_ok, "react=%s rp=%s" % [str(reactions), str(rps)])

	var prep := MissionPrepScreen.new()
	prep.roster = ArmoryScreen.default_roster()
	prep.selected_ids = [0]
	prep.kit_choices = {0: {"weapon_idx": 0, "armor_idx": 0, "tool_idx": 3}}
	prep.squad_choices = {0: "red"}
	var d0 := prep.difficulty
	prep.cycle_difficulty()
	var d1 := prep.difficulty
	prep.cycle_difficulty()
	var d2 := prep.difficulty
	var loadout := prep.build_loadout()
	var elec := int((loadout[0].get("skills", {}) as Dictionary).get("electronics", 0)) if not loadout.is_empty() else 0
	_check("mission_prep_difficulty_and_electronics_kit", d0 == 1 and d1 == 2 and d2 == 0 and elec >= 70, "elec=%d" % elec)
	prep.free()


func _test_landmarks_gamepad_and_doom64_lighting() -> void:
	var op05 := MapLoader.load_from_json("res://data/maps/op05_penthouse_lock.json")
	var lms := LandmarkCycler.collect_landmarks(op05, int(SimConstants.Difficulty.VETERAN))
	var has_insertion := false
	var has_objective := false
	var has_extraction := false
	for lm in lms:
		var k := StringName(lm.get("kind", &""))
		if k == &"insertion":
			has_insertion = true
		elif k == &"objective":
			has_objective = true
		elif k == &"extraction":
			has_extraction = true
	_check("landmark_cycler_collects_tactical_points", lms.size() >= 3 and has_insertion and has_objective and has_extraction, "count=%d" % lms.size())

	var gp_ok := GamepadMapper.map_button(JOY_BUTTON_DPAD_UP) == &"cycle_landmark_next"
	gp_ok = gp_ok and GamepadMapper.map_button(JOY_BUTTON_DPAD_DOWN) == &"cycle_landmark_prev"
	gp_ok = gp_ok and GamepadMapper.map_button(JOY_BUTTON_DPAD_LEFT) == &"cycle_stance"
	gp_ok = gp_ok and GamepadMapper.map_button(JOY_BUTTON_DPAD_RIGHT) == &"cycle_mode"
	gp_ok = gp_ok and GamepadMapper.map_button(JOY_BUTTON_A) == &"confirm_node"
	_check("gamepad_mapper_n64_dpad_bindings", gp_ok)

	var m_night := MapLoader.load_from_json("res://data/maps/op02_night_shift.json")
	var w3 := SimWorld.new()
	w3.setup(m_night, 1337)
	w3.special_objects.register_object(&"b_alert", 0, Vector2i(4, 4), SpecialObjectSystem.KIND_BOMB, 60, 2)
	var v3d := WorldView3D.new()
	root.add_child(v3d)
	v3d.setup(w3, m_night, 0, Vector2(1080, 1920))
	var night_ok := m_night.lighting == &"NIGHT" and v3d.active_lighting == &"NIGHT"
	var day_cfg := v3d.apply_lighting_preset(&"DAY")
	var low_cfg := v3d.apply_lighting_preset(&"LOW_LIGHT")
	var night_cfg := v3d.apply_lighting_preset(&"NIGHT")
	var order_ok := float(day_cfg["sun_energy"]) > float(low_cfg["sun_energy"]) and float(low_cfg["sun_energy"]) > float(night_cfg["sun_energy"])
	for i in range(4):
		w3.step()
	v3d.sync_from_world(w3, 0, 0)
	var alert_ok := v3d.active_lighting == &"ALERT"
	root.remove_child(v3d)
	v3d.free()
	_check("doom64_sector_lighting_presets_and_alert", night_ok and order_ok and alert_ok)
