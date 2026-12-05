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
	_test_ghost_preview_detects_collision()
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
