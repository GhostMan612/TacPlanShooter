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
	print("[HOSTAGE_ROE] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_rescue_escort_and_extract()
	_test_frag_roe_failure_and_grading()
	_test_surrender_custody()
	_test_snapshot_roundtrip_and_backcompat()
	print("[HOSTAGE_ROE] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _box_with_exit() -> GreyboxMap:
	var m := GreyboxMap.new()
	m.width_cells = 14
	m.height_cells = 10
	for x in range(14):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, 9)] = true
	for y in range(10):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(13, y)] = true
	m.extraction_zones.append({"cells": [[10, 5]]})
	return m


func _move(c: Vector2i) -> AgentCommand:
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	cmd.target_cell = c
	return cmd


func _frag(c: Vector2i) -> AgentCommand:
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.FRAG
	cmd.target_cell = c
	return cmd


func _test_rescue_escort_and_extract() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 501)
	w.add_hostage(0, Vector2i(5, 5), 0)
	w.add_operative(0, Vector2i(3, 5), [_move(Vector2i(5, 5)), _move(Vector2i(11, 5))])
	var saw_following := false
	for _t in range(260):
		w.step()
		if w.hostages[0].state == int(SimHostage.State.FOLLOWING):
			saw_following = true
		if w.hostages[0].state == int(SimHostage.State.EXTRACTED):
			break
	var rules := MissionRules.evaluate(w)
	_check("rescue_escort_extract", saw_following and w.hostages[0].state == int(SimHostage.State.EXTRACTED) and not bool(rules["failed"]) and int(rules["hostages_extracted"]) == 1)


func _test_frag_roe_failure_and_grading() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 502)
	w.add_hostage(0, Vector2i(5, 5), 0)
	w.add_operative(0, Vector2i(3, 5), [_frag(Vector2i(5, 5))])
	for _t in range(120):
		w.step()
	var rules := MissionRules.evaluate(w)
	var rp_res := MissionGrading.new().grade(w, false)
	_check("frag_roe_failure", bool(rules["failed"]) and w.hostages[0].state == int(SimHostage.State.KIA) and int(rp_res["rp"]) == 0)


func _test_surrender_custody() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 503)
	w.add_enemy(10, Vector2i(6, 5), &"guard", 0.0)
	var captive: SimOperative = w.enemy_actors[10]
	captive.hp = 1000
	(w.ai.enemies[10] as EnemyAi).transition(int(EnemyAi.State.SURRENDER))
	w.add_operative(0, Vector2i(4, 5), [_move(Vector2i(6, 5))])
	w.operatives[0].mode_name = CombatSystem.MODE_ADVANCE
	for _t in range(100):
		w.step()
	var rules := MissionRules.evaluate(w)
	_check("surrender_custody", w.secured_enemies.has(10) and int(rules["enemies_secured"]) == 1)


func _test_snapshot_roundtrip_and_backcompat() -> void:
	var base := SimWorld.new()
	base.setup(_box_with_exit(), 504)
	var snap_empty := base.snapshot_data()
	var backcompat_ok := not snap_empty.has("hostages") and not snap_empty.has("secured_enemies")
	base.add_hostage(0, Vector2i(5, 5), 0)
	base.secured_enemies[10] = true
	var snap_full := MissionSnapshot.capture(base)
	var w2 := SimWorld.new()
	w2.restore_from_data(snap_full.data)
	_check("snapshot_roundtrip_backcompat", backcompat_ok and w2.state_hash() == base.state_hash() and w2.hostages.size() == 1 and w2.secured_enemies.has(10))
