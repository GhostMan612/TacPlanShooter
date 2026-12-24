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
	print("[CQB_TOOLS] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_lockpick_is_silent()
	_test_underdoor_cam_reveals_opposite_room()
	_test_smoke_blocks_sight_and_sets_gas()
	_test_floor_effects()
	_test_smoke_and_combat()
	_test_recon_ownership()
	_test_ghost_preview_detects_collision()
	_test_ghost_finishes_pending_actions()
	print("[CQB_TOOLS] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _door_map() -> GreyboxMap:
	var m := GreyboxMap.new()
	m.width_cells = 14
	m.height_cells = 10
	for x in range(14):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, 9)] = true
	for y in range(10):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(13, y)] = true
		m.solid_cells[Vector2i(6, y)] = true
	m.door_cells[Vector2i(6, 5)] = true
	m.door_open[Vector2i(6, 5)] = false
	m.door_states[Vector2i(6, 5)] = &"CLOSED_UNLOCKED"
	return m


func _test_lockpick_is_silent() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 601)
	w.door_system.add_door(Vector2i(6, 5))
	var orders := {Vector2i(5, 5): {"action": AgentCommand.ActionKind.LOCKPICK}}
	var cells: Array[Vector2i] = [Vector2i(5, 5), Vector2i(6, 5), Vector2i(8, 5)]
	var cmds := RoutePlanner.compile_commands(m, Vector2i(4, 5), cells, {}, orders, 0)
	var op := w.add_operative(0, Vector2i(4, 5), cmds, 0)
	for _t in range(260):
		w.step()
	var picked := false
	for e in w.journal:
		if StringName(e.get("ev", "")) == &"door_lockpicked":
			picked = true
	_check("lockpick_silent", picked and w.ai.blackboard.acoustic.is_empty() and GridUtil.cell_of(op.pos) == Vector2i(8, 5))


func _test_underdoor_cam_reveals_opposite_room() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 602)
	w.add_enemy(10, Vector2i(8, 5), &"guard", 180.0)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.UNDERDOOR_CAM
	cmd.target_cell = Vector2i(6, 5)
	w.add_operative(0, Vector2i(5, 5), [cmd], 0)
	for _t in range(40):
		w.step()
	_check("underdoor_cam_recon", not w.recon_pings.is_empty() and int(w.recon_pings[0]["id"]) == 10)


func _test_smoke_blocks_sight_and_sets_gas() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 603)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.SMOKE
	cmd.target_cell = Vector2i(5, 5)
	w.add_operative(0, Vector2i(4, 5), [cmd], 0)
	for _t in range(34):
		w.step()
	_check("smoke_concealment", w.ai.influence.is_smoked(Vector2i(5, 5)) and w.overlay_get(&"gas", Vector2i(5, 5)) > 0)


func _test_ghost_preview_detects_collision() -> void:
	var m := GreyboxMap.build_default()
	var c0 := AgentCommand.new()
	c0.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c0.target_cell = Vector2i(6, 4)
	var c1 := AgentCommand.new()
	c1.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c1.target_cell = Vector2i(6, 4)
	var plans := {0: [c0], 1: [c1]}
	# PR-C (M9): GhostPreviewSim.simulate takes an explicit seed (no
	# default). The preview here is movement-only, so any seed works;
	# 604 continues this harness's 601/602/603 pin sequence.
	var preview := GhostPreviewSim.simulate(m, [Vector2i(2, 4), Vector2i(6, 6)], plans, 604)
	_check("ghost_collision_detect", not (preview["collisions"] as Array).is_empty() and int(preview["total_ticks"]) > 0)
	_check("ghost_records_collision_floor", not preview.collisions.is_empty() and preview.collisions[0] is Vector3i and preview.collisions[0].z == 0)
	_check("ghost_records_final_positions", not preview.samples.is_empty() and preview.samples.back().tick == preview.total_ticks)


func _test_ghost_finishes_pending_actions() -> void:
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.UNDERDOOR_CAM
	cmd.target_cell = Vector2i(6, 5)
	var preview := GhostPreviewSim.simulate(_door_map(), [Vector2i(5, 5)], {0: [cmd]}, 605)
	_check("ghost_waits_for_pending_camera", preview.all_done and preview.total_ticks == 62, str(preview.total_ticks))
	_check("ghost_final_sample_between_intervals", not preview.samples.is_empty() and preview.samples.back().tick == 62)


func _effect(kind: int, floor_idx: int, cell: Vector2i, op_id: int = 0) -> SimEntity:
	var effect := SimEntity.new()
	effect.op_id = op_id
	effect.floor_idx = floor_idx
	effect.kind = kind
	effect.pos = Vector2(cell) + Vector2(0.5, 0.5)
	return effect


func _two_floors() -> GreyboxMap:
	var m := _door_map()
	m.floor_count = 2
	m.floor_slices = [m.to_dict(), m.to_dict()]
	m.floor_slices[1]["floor_index"] = 1
	return m


func _test_floor_effects() -> void:
	var w := SimWorld.new()
	w.setup(_two_floors(), 606)
	var pos := Vector2i(3, 5)
	w.add_operative(0, pos, [], 1)
	w.add_enemy(10, pos + Vector2i.DOWN, &"guard", 0.0, 0)
	w.add_enemy(11, pos + Vector2i.DOWN, &"guard", 0.0, 1)
	w.sound_event(pos, &"gunshot_unsuppressed", 1)
	w.ai._ingest_acoustic_events(w)
	_check("upper_sound_only_alerts_upper_guard", not w.ai.blackboard.has_threat(10) and w.ai.blackboard.target_of(11) == 0)
	_check("sound_ring_floor", w.ai.acoustic_rings(0).is_empty() and w.ai.acoustic_rings(1).size() == 1)
	w._apply_entity_effect(_effect(AgentCommand.ActionKind.SMOKE, 1, pos))
	_check("smoke_isolated_by_floor", not w.ai.influence.is_smoked(pos) and w.ai.influence_for_floor(1).is_smoked(pos))
	_check("gas_isolated_by_floor", w.overlay_get(&"gas", pos) == 0 and w.overlay_get(&"gas", pos, 1) == 192)
	_check("overlay_bounds", w.overlay_get(&"gas", Vector2i(pos.x + w.map.width_cells, pos.y - 1), 1) == 0)
	var restored := SimWorld.new()
	MissionSnapshot.capture(w).restore_into(restored)
	_check("restore_floor_effects", w.state_hash() == restored.state_hash() and restored.overlay_get(&"gas", pos, 1) == 192 and restored.ai.acoustic_rings(0).is_empty() and restored.ai.influence_for_floor(1).is_smoked(pos))
	for i in range(14):
		w.step()
		restored.step()
	_check("restored_effects_decay", w.state_hash() == restored.state_hash() and restored.overlay_get(&"gas", pos, 1) == 0 and restored.ai.influence_for_floor(1).is_smoked(pos))
	_check("ring_age_filter", w.ai.acoustic_rings(1, w.tick + 1).is_empty())


func _test_smoke_and_combat() -> void:
	var w := SimWorld.new()
	w.setup(_two_floors(), 607)
	var origin := Vector2i(3, 1)
	var goal := Vector2i(3, 8)
	var upper := w.add_operative(0, origin, [], 1)
	var lower := w.add_operative(1, origin, [], 0)
	upper.facing_deg = 90.0
	lower.facing_deg = 90.0
	var guard := w.add_enemy(10, goal, &"guard", 270.0, 1)
	var ground := w.add_enemy(11, goal, &"guard", 270.0, 0)
	var actors := w.combat.actors(w)
	_check("clear_sight_before_smoke", w.combat.pick_target(upper, actors, w, {}) == guard)
	w._apply_entity_effect(_effect(AgentCommand.ActionKind.SMOKE, 1, Vector2i(3, 5)))
	_check("smoke_blocks_direct_fire", w.combat.pick_target(upper, actors, w, {}) == null and w.combat.pick_target(guard, actors, w, {}) == null)
	_check("other_floor_still_visible", w.combat.pick_target(lower, actors, w, {}) == ground)
	w.ai.update_threats(w)
	_check("smoke_blocks_enemy_visual_contact", not w.ai.blackboard.has_threat(10) and w.ai.blackboard.has_threat(11))
	w.ai.influence_for_floor(1).clear_dynamic(240)
	_check("sight_returns_on_expiry", w.combat.pick_target(upper, actors, w, {}) == guard)


func _test_recon_ownership() -> void:
	var w := SimWorld.new()
	w.setup(_two_floors(), 608)
	var c := Vector2i(5, 5)
	w.add_operative(0, c, [], 1)
	w.add_operative(1, c + Vector2i.DOWN, [], 1)
	w.add_operative(2, c + Vector2i.RIGHT * 2, [], 1).faction_id = 1
	w.add_operative(3, c + Vector2i.RIGHT * 2, [], 0).faction_id = 1
	w._apply_entity_effect(_effect(AgentCommand.ActionKind.UNDERDOOR_CAM, 1, c))
	_check("camera_sees_only_same_floor_opponents", w.recon_pings.size() == 1 and w.recon_pings[0].id == 2 and w.recon_pings[0].faction_id == 0)
	w._apply_entity_effect(_effect(AgentCommand.ActionKind.UNDERDOOR_CAM, 1, c, 2))
	_check("second_camera_tracks_its_faction", w.recon_pings.size() == 3 and w.recon_pings[1].faction_id == 1 and w.recon_pings[2].faction_id == 1)
	_check("recon_reports_new_pings", w.journal.back().pings == 2)
