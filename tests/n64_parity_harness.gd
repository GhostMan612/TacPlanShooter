# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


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
	failures += _test_pointmode_clear()
	failures += _test_synchronized_gocode()
	failures += _test_pending_serialization()
	print("[HARNESS] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _cmd_move(target: Vector2i) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c.target_cell = target
	return c


func _cmd_mode(mode: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.SET_MODE
	c.mode_name = mode
	return c


func _cmd_wait(code: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.WAIT_GO_CODE
	c.go_code = code
	return c


func _roe_world(mode: StringName, seed_value: int, enemy_cell: Vector2i, enemy_facing: float) -> SimWorld:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), seed_value)
	var plan: Array[AgentCommand] = [_cmd_mode(mode), _cmd_move(Vector2i(5, 5)), _cmd_move(Vector2i(5, 5))]
	var op := w.add_operative(0, Vector2i(2, 5), plan)
	op.armor_class = &"heavy"
	w.add_enemy(10, enemy_cell, &"patrol_sentry", enemy_facing)
	return w


func _first_shot(w: SimWorld, shooter: int) -> int:
	for e in w.journal:
		if StringName(String(e.get("ev", ""))) == &"shot" and int(e["op"]) == shooter:
			return int(e["t"])
	return -1


func _test_pointmode_clear() -> int:
	var ok := true
	for mode in SimConstants.POINT_MODES:
		var c := _cmd_mode(mode)
		var restored := AgentCommand.from_dict(c.to_dict())
		ok = ok and restored.mode_name == mode
		var o := SimOperative.new()
		o.mode_name = mode
		ok = ok and o.get_display_status() == String(mode).to_upper()
	# S13: FriendlyReflexAi is deleted (fourth ROE system, test-only).
	# CLEAR is a live CombatSystem string mode; check it there instead.
	ok = ok and CombatSystem.MODES.has(&"clear")
	var _clear_op := SimOperative.new()
	_clear_op.mode_name = &"clear"
	ok = ok and CombatSystem.mode_of(_clear_op) == &"clear"
	var clear_world := _roe_world(&"clear", 77, Vector2i(2, 3), 90.0)
	var engage_world := _roe_world(&"engage", 77, Vector2i(2, 3), 90.0)
	for i in range(20):
		clear_world.step()
		engage_world.step()
	ok = ok and clear_world.operatives[0].pos.x < 2.6
	ok = ok and engage_world.operatives[0].pos.x > 3.0
	ok = ok and _first_shot(clear_world, 0) > 0
	print("[HARNESS] pointmode_clear %s (clear_x=%.2f engage_x=%.2f clear_shot=%d)" % [
		"PASS" if ok else "FAIL",
		clear_world.operatives[0].pos.x,
		engage_world.operatives[0].pos.x,
		_first_shot(clear_world, 0),
	])
	return 0 if ok else 1


func _build_gocode_world(seed_value: int) -> SimWorld:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), seed_value)
	var cfg := SquadConfig.new()
	cfg.add_member(&"red", 0)
	cfg.add_member(&"blue", 1)
	w.squad_config = cfg
	var plan_a: Array[AgentCommand] = [_cmd_mode(&"advance"), _cmd_wait(&"alpha"), _cmd_move(Vector2i(3, 2))]
	var plan_b: Array[AgentCommand] = [_cmd_mode(&"engage"), _cmd_wait(&"alpha"), _cmd_move(Vector2i(13, 3))]
	w.add_operative(0, Vector2i(2, 2), plan_a)
	w.add_operative(1, Vector2i(13, 2), plan_b)
	return w


func _find_release_event(w: SimWorld) -> Dictionary:
	for e in w.journal:
		if StringName(String(e.get("ev", ""))) == &"go_code_released":
			return e
	return {}


func _test_synchronized_gocode() -> int:
	var w := _build_gocode_world(4242)
	w.step()
	var red := w.operatives[0]
	var blue := w.operatives[1]
	var waiting_ok := red.get_display_status() == "WAIT A" and blue.get_display_status() == "WAIT A"
	var tick_before := w.tick
	w.issue_go_code(&"alpha")
	var event := _find_release_event(w)
	var squads: Array = event.get("squads", [])
	var ops: Array = event.get("ops", [])
	var released_ok := red.pending_go_code == &"" and blue.pending_go_code == &""
	released_ok = released_ok and red.get_display_status() == "ADVANCE" and blue.get_display_status() == "ENGAGE"
	released_ok = released_ok and int(event.get("t", -1)) == tick_before
	released_ok = released_ok and squads.size() == 2 and squads.has(&"red") and squads.has(&"blue")
	released_ok = released_ok and ops.size() == 2 and int(ops[0]) == 0 and int(ops[1]) == 1
	released_ok = released_ok and String(event.get("message", "")) == "ALPHA GO"
	var run_a := _build_gocode_world(4242)
	run_a.step()
	run_a.issue_go_code(&"alpha")
	for i in range(30):
		run_a.step()
	var run_b := _build_gocode_world(4242)
	run_b.step()
	run_b.issue_go_code(&"alpha")
	for i in range(30):
		run_b.step()
	var hash_ok := run_a.state_hash() == run_b.state_hash()
	var ok := waiting_ok and released_ok and hash_ok
	print("[HARNESS] synchronized_4squad_gocode %s (waiting=%s released=%s hash=%s)" % [
		"PASS" if ok else "FAIL",
		str(waiting_ok),
		str(released_ok),
		str(hash_ok),
	])
	return 0 if ok else 1


func _test_pending_serialization() -> int:
	var o := SimOperative.new()
	o.id = 3
	o.queue = CommandQueue.new(3)
	o.set_pending_go_code(&"bravo")
	o.mode_name = &"clear"
	var restored := SimOperative.from_dict(o.to_dict())
	var ok := restored.pending_go_code == &"bravo"
	ok = ok and restored.wait_code == &"bravo"
	ok = ok and restored.get_display_status() == "WAIT B"
	restored.clear_pending_go_code()
	ok = ok and restored.get_display_status() == "CLEAR"
	print("[HARNESS] pending_serialization %s (status=%s)" % ["PASS" if ok else "FAIL", restored.get_display_status()])
	return 0 if ok else 1
