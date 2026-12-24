# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const SAMPLE_TICKS: Array[int] = [0, 5, 10, 15, 20]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("[REPLAY] BEGIN")
	var failures := 0
	failures += _test_roundtrip()
	failures += _test_previous_patrol_replay()
	failures += _test_squad_and_tapin_replay()
	failures += _test_tapin_resume()
	failures += _test_tapin_boundaries()
	failures += _test_tapin_floor_and_resume()
	failures += _test_override_accounting()
	failures += _test_scrub_parity()
	failures += _test_multi_floor()
	failures += _test_negative()
	failures += _test_store_and_share_roundtrip()
	print("[REPLAY] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _cmd_move(target: Vector2i) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c.target_cell = target
	return c


func _cmd_stance(stance: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.SET_STANCE
	c.stance_name = stance
	return c


func _cmd_wait(code: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.WAIT_GO_CODE
	c.go_code = code
	return c


func _cmd_move_floor(target: Vector2i, floor_idx: int) -> AgentCommand:
	var c := _cmd_move(target)
	c.target_floor = floor_idx
	return c


func _cmd_stairs(target: Vector2i, floor_idx: int) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.USE_STAIRS
	c.target_cell = target
	c.target_floor = floor_idx
	return c


func _cmd_action(kind: AgentCommand.ActionKind, target: Vector2i) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.PERFORM_ACTION
	c.action_kind = kind
	c.target_cell = target
	return c


func _cell(pos: Vector2) -> Vector2i:
	return GridUtil.cell_of(pos)


func _plan_a() -> Array[AgentCommand]:
	var plan: Array[AgentCommand] = []
	plan.append(_cmd_move(Vector2i(7, 2)))
	plan.append(_cmd_stance(&"cautious"))
	plan.append(_cmd_move(Vector2i(7, 4)))
	return plan


func _plan_b() -> Array[AgentCommand]:
	var plan: Array[AgentCommand] = []
	plan.append(_cmd_move(Vector2i(13, 6)))
	plan.append(_cmd_wait(&"alpha"))
	plan.append(_cmd_move(Vector2i(2, 6)))
	return plan


func _record_fixture(seed_value: int, issue_tick: int, override_tick: int, total_ticks: int) -> Dictionary:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), seed_value)
	w.add_operative(0, Vector2i(2, 2), _plan_a())
	w.add_operative(1, Vector2i(13, 2), _plan_b())
	var initial := MissionSnapshot.capture(w)
	var go_codes: Array[Dictionary] = []
	var overrides: Array[OverrideCommand] = []
	var samples: Dictionary = {}
	samples[0] = w.state_hash()
	while w.tick < total_ticks:
		if w.tick == issue_tick - 1:
			w.schedule_go_code(&"alpha")
			go_codes.append({"t": w.tick + 1, "code": "alpha"})
		if w.tick == override_tick - 1:
			var oc := OverrideCommand.new()
			oc.tick = override_tick
			oc.op_id = 0
			oc.move_dir = Vector2(1, 0)
			oc.aim_deg = 90.0
			oc.fire_pressed = true
			w.apply_override(oc)
			overrides.append(oc)
		w.step()
		if SAMPLE_TICKS.has(w.tick):
			samples[w.tick] = w.state_hash()
	var manifest := ReplayManifest.create(w, initial, go_codes, overrides, "op01")
	return {
		"manifest": manifest,
		"snapshot": initial.data.duplicate(true),
		"events": ReplayPlayer.manifest_events(manifest),
		"samples": samples,
	}


func _expect(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(label)


func _fixture_ok(f: Dictionary, failures: Array[String]) -> bool:
	var ok := f.has("manifest") and f["manifest"] is ReplayManifest and f.has("events")
	_expect(ok, "fixture", failures)
	return ok


func _test_roundtrip() -> int:
	var failures: Array[String] = []
	var f := _record_fixture(1337, 5, 9, 40)
	if not _fixture_ok(f, failures):
		return failures.size()
	var manifest: ReplayManifest = f["manifest"]
	var d := manifest.to_dict()
	var rebuilt := ReplayManifest.from_dict(d)
	_expect(rebuilt.integrity_ok(), "integrity_ok_dict", failures)
	_expect(rebuilt.final_state_hash == manifest.final_state_hash, "final_hash_roundtrip", failures)
	_expect(rebuilt.input_stream.size() == manifest.input_stream.size(), "event_count_roundtrip", failures)
	var text := JSON.stringify(d, "", true, true)
	var parsed: Variant = JSON.parse_string(text)
	_expect(parsed is Dictionary, "json_parse", failures)
	if parsed is Dictionary:
		var from_json := ReplayManifest.from_dict(parsed as Dictionary)
		_expect(from_json.integrity_ok(), "integrity_ok_json", failures)
		var verdict := ReplayPlayer.verify(from_json)
		_expect(bool(verdict["ok"]), "verify_json:%s" % String(verdict.get("reason", "")), failures)
		_expect(int(verdict["ticks"]) == manifest.terminal_tick, "verify_ticks", failures)
	for issue in failures:
		print("[REPLAY] FAIL roundtrip %s" % issue)
	return failures.size()


func _test_previous_patrol_replay() -> int:
	# Recorded by a0861d9 using the former patrol RNG on OP-02, seed 1337.
	var loaded := ReplayStore.load_manifest("res://tests/fixtures/patrol_op02_a0861d9.json")
	if not loaded.ok:
		print("[REPLAY] FAIL previous_patrol_load ", loaded.reason)
		return 1
	var m: ReplayManifest = loaded.manifest
	var failures: Array[String] = []
	var verdict := ReplayPlayer.verify(m)
	_expect(bool(verdict.ok) and int(verdict.ticks) == 240, "previous_manifest:%s" % verdict.reason, failures)
	var world := SimWorld.new()
	_expect(ReplayPlayer.replay_into(world, m.initial_snapshot, m.input_stream, 120), "previous_scrub", failures)
	_expect(world.state_hash() == "b9851fe48bf25727576d10cc31146bf4f07b4bee7a474e17fc813efbee1bdf63", "previous_midpoint", failures)
	var brain: EnemyAi = world.ai.enemies.get(3)
	_expect(brain != null and brain.patrol_points == [Vector2i(14, 20), Vector2i(17, 19), Vector2i(12, 18)], "previous_waypoints", failures)
	for issue in failures:
		print("[REPLAY] FAIL ", issue)
	return failures.size()


func _test_squad_and_tapin_replay() -> int:
	var failures: Array[String] = []
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 2026)
	w.add_operative(0, Vector2i(2, 2), [_cmd_wait(&"alpha")])
	w.squad_config = SquadConfig.new()
	w.squad_config.add_member(&"gold", 0)
	var initial := MissionSnapshot.capture(w)
	w.step()
	w.schedule_go_code(&"alpha")
	w.step()
	var reassigned := ReplayManifest.create(w, initial, w.go_code_stream, [])
	_expect(bool(ReplayPlayer.verify(reassigned).ok), "custom_squad_release", failures)
	var oc := OverrideCommand.new()
	oc.tick = w.tick + 1
	oc.op_id = 0
	oc.use_slot = true
	oc.move_dir = Vector2(4, 2)
	w.apply_override(oc)
	w.step()
	w.release_tapin(0)
	w.step()
	var manifest := ReplayManifest.create(w, initial, w.go_code_stream, w.override_stream)
	var stored := ReplayStore.decode_share_string(ReplayStore.encode_share_string(manifest))
	_expect(w.tapin_points == SimConstants.TAPIN_COMMAND_POINTS_MAX - 1, "release_costs_no_extra_cp", failures)
	_expect(w.override_stream.size() == 2, "release_recorded", failures)
	_expect(stored.ok and bool(ReplayPlayer.verify(stored.manifest).ok), "release_roundtrip", failures)
	for issue in failures:
		print("[REPLAY] FAIL ", issue)
	return failures.size()


func _test_tapin_resume() -> int:
	var failures: Array[String] = []
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 1337)
	var op := w.add_operative(0, Vector2i(2, 2), [_cmd_wait(&"alpha"), _cmd_move(Vector2i(4, 2))])
	var initial := MissionSnapshot.capture(w)
	w.step()
	var redirect := OverrideCommand.new()
	redirect.tick = 2
	redirect.op_id = 0
	redirect.use_slot = true
	redirect.preserve_plan = true
	redirect.aim_deg = 90.0
	redirect.move_dir = Vector2(2, 4)
	var initial_pos := op.pos
	var initial_facing := op.facing_deg
	w.apply_override(redirect)
	w.step()
	_expect(w.has_suspended_plan(0) and op.queue.peek_next().target_cell == Vector2i(2, 4), "redirect_suspends_plan", failures)
	var other := SimWorld.new()
	other.restore_from_data(w.snapshot_data())
	_expect(other.state_hash() == w.state_hash(), "suspended_plan_snapshot", failures)
	w.release_tapin(0)
	w.step()
	_expect(not w.has_suspended_plan(0) and op.pending_go_code == &"alpha", "release_resumes_original_wait", failures)
	w.schedule_go_code(&"alpha")
	w.step()
	_expect(op.queue.cursor == 1 and op.queue.peek_next().target_cell == Vector2i(4, 2), "release_resumes_next_waypoint", failures)
	for i in range(SimConstants.TAPIN_HANDOFF_TICKS - 1):
		other.step()
	_expect(other.operatives[0].pos == initial_pos and other.operatives[0].facing_deg == initial_facing, "no_movement_or_aim_during_handoff", failures)
	other.step()
	_expect(other.operatives[0].pos != initial_pos and other.operatives[0].field_of_fire_deg == 90, "handoff_activates_on_tick_30", failures)
	var new_target := OverrideCommand.from_dict(redirect.to_dict())
	new_target.tick = other.tick + 1
	new_target.move_dir = Vector2(3, 4)
	other.apply_override(new_target)
	other.step()
	_expect(other.tapin_points_for(0) == SimConstants.TAPIN_COMMAND_POINTS_MAX - 1 and other.override_stream.size() == 2, "one_charge_per_burst", failures)
	for i in range(SimConstants.TAPIN_MAX_BURST_TICKS - 2):
		other.step()
	new_target.tick = other.tick + 1
	other.apply_override(new_target)
	other.step()
	_expect(other.override_stream.size() == 2, "redirect_cannot_renew_expiring_burst", failures)
	_expect(not other.has_suspended_plan(0) and other.operatives[0].pending_go_code == &"alpha", "time_limit_resumes_plan", failures)
	_expect(other.tapin_unit_cooldowns[0] == SimConstants.TAPIN_UNIT_COOLDOWN_TICKS and other.tapin_cooldown_for(0) == SimConstants.TAPIN_COOLDOWN_TICKS, "timeout_starts_cooldowns", failures)
	other.step()
	other.release_tapin(0)
	other.step()
	_expect(other.override_stream.size() == 2 and other.tapin_cooldown_for(0) == SimConstants.TAPIN_COOLDOWN_TICKS - 2, "late_release_preserves_cooldown", failures)
	_expect(ReplayPlayer.verify(ReplayManifest.create(other, initial, other.go_code_stream, other.override_stream)).ok, "handoff_and_timeout_replay", failures)
	var saved := ReplayManifest.create(w, initial, w.go_code_stream, w.override_stream)
	var imported := ReplayStore.decode_share_string(ReplayStore.encode_share_string(saved))
	_expect(imported.ok and ReplayPlayer.verify(imported.manifest).ok, "resumed_plan_share", failures)
	for issue in failures:
		print("[REPLAY] FAIL ", issue)
	return failures.size()


func _test_tapin_boundaries() -> int:
	var failures: Array[String] = []
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 1337)
	var op := w.add_operative(0, Vector2i(2, 2), [_cmd_wait(&"alpha")])
	var initial := MissionSnapshot.capture(w)
	var ctrl := TapInController.new()
	ctrl.world = w
	_expect(ctrl.ingest_cell_target(op, Vector2i(2, 4)) and ctrl.request_release(0), "cancel_unsent_redirect", failures)
	ctrl.apply_pending()
	w.step()
	_expect(w.override_stream.is_empty() and not w.has_suspended_plan(0) and w.tapin_points == SimConstants.TAPIN_COMMAND_POINTS_MAX, "cancel_before_tick_costs_nothing", failures)
	_expect(ctrl.ingest_cell_target(op, Vector2i(2, 4)), "redirect_after_cancel", failures)
	ctrl.apply_pending()
	w.step()
	for i in range(SimConstants.TAPIN_HANDOFF_TICKS):
		w.step()
	_expect(ctrl.request_release(0), "queue_ai_release", failures)
	ctrl.apply_pending()
	var redirect := OverrideCommand.new()
	redirect.op_id = 0
	redirect.tick = w.tick + 1
	redirect.preserve_plan = true
	redirect.use_slot = true
	redirect.move_dir = Vector2(3, 4)
	w.apply_override(redirect)
	w.release_tapin(0)
	w.step()
	_expect(not w.has_suspended_plan(0) and w.override_stream.size() == 2 and op.pending_go_code == &"alpha", "release_wins_over_same_tick_redirect_and_duplicate", failures)
	_expect(ReplayPlayer.verify(ReplayManifest.create(w, initial, [], w.override_stream)).ok, "cancel_and_release_replay", failures)
	ctrl.free()
	for issue in failures:
		print("[REPLAY] FAIL ", issue)
	return failures.size()


func _test_tapin_floor_and_resume() -> int:
	var failures: Array[String] = []
	# A delayed redirect aimed at F1 must not be reinterpreted on F2.
	var map := GreyboxMap.load_from_json("res://data/maps/op05_penthouse_lock.json")
	_expect(map != null, "tapin_floor_map", failures)
	if map != null:
		var w := SimWorld.new()
		w.setup(map, 1337)
		var op := w.add_operative(0, Vector2i(6, 6), [_cmd_stairs(Vector2i(6, 6), 1)])
		w.step()
		_expect(op.floor_idx == 1, "stair_arrival", failures)
		var stale := OverrideCommand.new()
		stale.tick = w.tick + 1
		stale.op_id = 0
		stale.use_slot = true
		stale.preserve_plan = true
		stale.target_floor = 0
		stale.move_dir = Vector2(2, 6)
		w.apply_override(stale)
		_expect(w.override_stream.is_empty() and w.tapin_points_for(0) == SimConstants.TAPIN_COMMAND_POINTS_MAX, "delayed_redirect_rejected_on_wrong_floor", failures)
	# Releasing Tap-In near stairs walks back to the entrance first.
	var w2 := SimWorld.new()
	w2.setup(map, 1338)
	var plan2: Array[AgentCommand] = [_cmd_move_floor(Vector2i(6, 6), 0), _cmd_wait(&"alpha"), _cmd_stairs(Vector2i(6, 6), 1), _cmd_move_floor(Vector2i(7, 6), 1)]
	var op2 := w2.add_operative(0, Vector2i(2, 6), plan2)
	for i in range(400):
		w2.step()
		if _cell(op2.pos) == Vector2i(6, 6) and op2.pending_go_code == &"alpha":
			break
	_expect(_cell(op2.pos) == Vector2i(6, 6) and op2.floor_idx == 0, "wait_at_stair_entrance", failures)
	var back := OverrideCommand.new()
	back.tick = w2.tick + 1
	back.op_id = 0
	back.use_slot = true
	back.preserve_plan = true
	back.target_floor = 0
	back.move_dir = Vector2(2, 6)
	back.aim_deg = 90.0
	w2.apply_override(back)
	w2.step()
	for i in range(600):
		w2.step()
		if _cell(op2.pos) == Vector2i(2, 6):
			break
	_expect(_cell(op2.pos) == Vector2i(2, 6) and w2.has_suspended_plan(0), "tapin_moved_away_from_stairs", failures)
	w2.release_tapin(0)
	w2.schedule_go_code(&"alpha")
	var returned_tick := -1
	var stair_tick := -1
	for i in range(900):
		w2.step()
		if returned_tick < 0 and _cell(op2.pos) == Vector2i(6, 6) and op2.floor_idx == 0:
			returned_tick = w2.tick
		for e in w2.journal:
			if StringName(String(e.get("ev", ""))) == &"stairs_used":
				stair_tick = int(e.t)
		if op2.floor_idx == 1 and _cell(op2.pos) == Vector2i(7, 6):
			break
	_expect(returned_tick > 0 and stair_tick >= returned_tick, "resume_returns_before_stairs", failures)
	_expect(op2.floor_idx == 1 and _cell(op2.pos) == Vector2i(7, 6), "resume_completes_stair_route", failures)
	# Releasing Tap-In before a door action returns to the action position.
	var w3 := SimWorld.new()
	w3.setup(GreyboxMap.build_default(), 1339)
	var breach := _cmd_action(AgentCommand.ActionKind.BREACH_CHARGE, Vector2i(8, 6))
	var plan3: Array[AgentCommand] = [_cmd_move(Vector2i(7, 6)), _cmd_wait(&"alpha"), breach, _cmd_move(Vector2i(9, 6))]
	var op3 := w3.add_operative(0, Vector2i(4, 6), plan3)
	for i in range(400):
		w3.step()
		if _cell(op3.pos) == Vector2i(7, 6) and op3.pending_go_code == &"alpha":
			break
	_expect(_cell(op3.pos) == Vector2i(7, 6), "wait_at_breach_position", failures)
	var away := OverrideCommand.new()
	away.tick = w3.tick + 1
	away.op_id = 0
	away.use_slot = true
	away.preserve_plan = true
	away.move_dir = Vector2(1, 6)
	away.aim_deg = 90.0
	w3.apply_override(away)
	w3.step()
	for i in range(800):
		w3.step()
		if _cell(op3.pos) == Vector2i(1, 6):
			break
	_expect(_cell(op3.pos) == Vector2i(1, 6), "tapin_moved_away_from_door", failures)
	w3.release_tapin(0)
	w3.schedule_go_code(&"alpha")
	var rejected := 0
	var breaches := 0
	for i in range(1200):
		w3.step()
		if _cell(op3.pos) == Vector2i(9, 6):
			break
	for e in w3.journal:
		if StringName(String(e.get("ev", ""))) == &"action_rejected":
			rejected += 1
		if StringName(String(e.get("ev", ""))) == &"action" and int(e.get("kind", -1)) == int(AgentCommand.ActionKind.BREACH_CHARGE):
			breaches += 1
	_expect(_cell(op3.pos) == Vector2i(9, 6) and breaches == 1 and rejected == 0, "resume_returns_and_breaches_once", failures)
	for issue in failures:
		print("[REPLAY] FAIL ", issue)
	return failures.size()


func _test_override_accounting() -> int:
	var failures: Array[String] = []
	var f := _record_fixture(1337, 5, 9, 40)
	if not _fixture_ok(f, failures):
		return failures.size()
	var manifest: ReplayManifest = f["manifest"]
	var verdict := ReplayPlayer.verify(manifest)
	_expect(bool(verdict["ok"]), "verify_protocol:%s" % String(verdict.get("reason", "")), failures)
	_expect(String(verdict.get("journal_actual", "")) == String(verdict.get("journal_expected", "")), "journal_digest", failures)
	var has_override := false
	for e in manifest.input_stream:
		if String(e.get("kind", "")) == ReplayManifest.OVERRIDE_KIND:
			has_override = true
	_expect(has_override, "override_recorded", failures)
	var bad := SimWorld.new()
	bad.restore_from_data(f["snapshot"])
	for e in manifest.input_stream:
		if String(e.get("kind", "")) == ReplayManifest.GO_CODE_KIND:
			bad.go_code_stream.append({"t": int(e.get("tick", 0)), "code": String(e.get("code", ""))})
		else:
			bad.override_stream.append(OverrideCommand.from_dict(e.get("data", {})))
	while bad.tick < manifest.terminal_tick:
		bad.step()
	_expect(bad.state_hash() != manifest.final_state_hash, "direct_injection_must_diverge", failures)
	for issue in failures:
		print("[REPLAY] FAIL override %s" % issue)
	return failures.size()


func _test_scrub_parity() -> int:
	var failures: Array[String] = []
	var f := _record_fixture(2026, 4, 8, 30)
	if not _fixture_ok(f, failures):
		return failures.size()
	var snapshot: Dictionary = f["snapshot"]
	var events: Array = f["events"]
	var samples: Dictionary = f["samples"]
	for t in SAMPLE_TICKS:
		var w := SimWorld.new()
		_expect(ReplayPlayer.replay_into(w, snapshot, events, t), "replay_ok_%d" % t, failures)
		_expect(int(w.tick) == t, "tick_%d" % t, failures)
		_expect(w.state_hash() == String(samples[t]), "hash_%d" % t, failures)
	for issue in failures:
		print("[REPLAY] FAIL scrub %s" % issue)
	return failures.size()


func _test_multi_floor() -> int:
	var failures: Array[String] = []
	var map := GreyboxMap.load_from_json("res://data/maps/op05_penthouse_lock.json")
	_expect(map != null, "map_load", failures)
	if map == null:
		return failures.size()
	var w := SimWorld.new()
	w.setup(map, 1337)
	var plan: Array[AgentCommand] = [_cmd_move(Vector2i(7, 6))]
	w.add_operative(0, Vector2i(6, 6), plan)
	var initial := MissionSnapshot.capture(w)
	for i in range(30):
		w.step()
	var manifest := ReplayManifest.create(w, initial, [], [], "op05")
	var verdict := ReplayPlayer.verify(manifest)
	_expect(bool(verdict["ok"]), "verify_multifloor:%s" % String(verdict.get("reason", "")), failures)
	var imported := ReplayStore.decode_share_string(ReplayStore.encode_share_string(manifest))
	_expect(imported.ok, "multifloor_share_roundtrip:%s" % imported.get("reason", ""), failures)
	if imported.ok:
		var replayed := ReplayPlayer.verify(imported.manifest)
		_expect(replayed.ok, "multifloor_share_verify:%s" % replayed.get("reason", ""), failures)
	_expect(manifest.initial_snapshot.get("floor_maps", []).size() > 0, "floor_slices", failures)
	for issue in failures:
		print("[REPLAY] FAIL multifloor %s" % issue)
	return failures.size()


func _has(reasons: Array[String], token: String) -> bool:
	for r in reasons:
		if r.begins_with(token):
			return true
	return false


func _test_negative() -> int:
	var failures: Array[String] = []
	var base := _record_fixture(1337, 5, 9, 40)
	if not _fixture_ok(base, failures):
		return failures.size()
	var manifest: ReplayManifest = base["manifest"]
	var d := manifest.to_dict()
	d["final_state_hash"] = "0".repeat(64)
	var tampered := ReplayManifest.from_dict(d)
	var verdict := ReplayPlayer.verify(tampered)
	_expect(not bool(verdict["ok"]), "tampered_final_hash", failures)
	d = manifest.to_dict()
	d["integrity_hash"] = "0".repeat(64)
	_expect(not ReplayManifest.from_dict(d).integrity_ok(), "bad_integrity", failures)
	_expect(ReplayManifest.MAX_BYTES == 4194304, "size_cap", failures)
	d = manifest.to_dict()
	d["schema_version"] = 2
	_expect(_has(ReplayManifest.validate(d), "schema_version"), "future_schema", failures)
	d = manifest.to_dict()
	var events: Array = d["input_stream"]
	events[0]["kind"] = "unknown"
	d["input_stream"] = events
	_expect(_has(ReplayManifest.validate(d), "event_kind"), "unknown_kind", failures)
	d = manifest.to_dict()
	events = d["input_stream"]
	events[0]["seq"] = events[1]["seq"]
	d["input_stream"] = events
	_expect(_has(ReplayManifest.validate(d), "duplicate_seq"), "duplicate_seq", failures)
	d = manifest.to_dict()
	events = d["input_stream"]
	events[0]["tick"] = 0
	d["input_stream"] = events
	_expect(_has(ReplayManifest.validate(d), "event_tick"), "bad_tick", failures)
	d = manifest.to_dict()
	var bulk: Array = []
	for i in range(ReplayManifest.MAX_EVENTS + 1):
		bulk.append({"kind": "go_code", "tick": 1, "seq": i, "code": "alpha"})
	d["input_stream"] = bulk
	_expect(_has(ReplayManifest.validate(d), "event_count"), "event_count_cap", failures)
	_expect(ReplayManifest.safe_id("../evil") == "", "path_traversal", failures)
	_expect(ReplayManifest.safe_id("op01_replay") == "op01_replay", "safe_filename", failures)
	for issue in failures:
		print("[REPLAY] FAIL negative %s" % issue)
	return failures.size()


func _test_store_and_share_roundtrip() -> int:
	var failures: Array[String] = []
	var f := _record_fixture(1337, 5, 9, 40)
	if not _fixture_ok(f, failures):
		return failures.size()
	var source: ReplayManifest = f["manifest"]
	var world := SimWorld.new()
	_expect(ReplayPlayer.replay_into(world, f["snapshot"], f["events"], source.terminal_tick), "store_replay", failures)
	var initial := MissionSnapshot.new()
	initial.data = (f["snapshot"] as Dictionary).duplicate(true)
	initial.captured_tick = 0
	var go_codes: Array[Dictionary] = []
	var overrides: Array[OverrideCommand] = []
	for e in f["events"]:
		if String(e.get("kind", "")) == ReplayManifest.GO_CODE_KIND:
			go_codes.append({"t": int(e.get("tick", 0)), "code": String(e.get("code", ""))})
		else:
			overrides.append(OverrideCommand.from_dict(e.get("data", {})))
	var captured := ReplayRecorder.capture(world, initial, go_codes, overrides, "op01")
	_expect(captured != null, "recorder_capture", failures)
	if captured == null:
		for issue in failures:
			print("[REPLAY] FAIL store %s" % issue)
		return failures.size()
	var captured_verdict := ReplayPlayer.verify(captured)
	_expect(bool(captured_verdict.get("ok", false)), "recorder_verify", failures)
	var dir := "user://replays_test"
	var saved := ReplayStore.save_manifest(captured, "phase1_replay", dir)
	_expect(bool(saved.get("ok", false)), "store_save", failures)
	if bool(saved.get("ok", false)):
		var loaded := ReplayStore.load_manifest(String(saved.get("path", "")))
		_expect(bool(loaded.get("ok", false)), "store_load", failures)
		if bool(loaded.get("ok", false)):
			var loaded_m: ReplayManifest = loaded["manifest"]
			var loaded_verdict := ReplayPlayer.verify(loaded_m)
			_expect(bool(loaded_verdict.get("ok", false)), "store_verify", failures)
		var listed := ReplayStore.list_manifests(dir)
		_expect(listed.size() >= 1, "store_list", failures)
		if listed.size() > 0:
			_expect(bool(listed[0].get("verified", false)), "store_list_verified", failures)
	var bad_path := dir + "/truncated.json"
	var bf := FileAccess.open(bad_path, FileAccess.WRITE)
	if bf != null:
		bf.store_string("{\"truncated\":")
		bf.close()
	var bad := ReplayStore.load_manifest(bad_path)
	_expect(not bool(bad.get("ok", false)), "store_truncated_rejected", failures)
	_expect(FileAccess.file_exists(bad_path + ".bak"), "store_bak_quarantine", failures)
	var code := ReplayStore.encode_share_string(captured)
	_expect(code.begins_with(ReplayStore.SHARE_PREFIX), "share_prefix", failures)
	var decoded := ReplayStore.decode_share_string(code)
	_expect(bool(decoded.get("ok", false)), "share_decode", failures)
	if bool(decoded.get("ok", false)):
		var decoded_m: ReplayManifest = decoded["manifest"]
		var decoded_verdict := ReplayPlayer.verify(decoded_m)
		_expect(bool(decoded_verdict.get("ok", false)), "share_verify", failures)
	_expect(not bool(ReplayStore.decode_share_string("TPREP1:!!!").get("ok", false)), "share_bad", failures)
	if DirAccess.dir_exists_absolute(dir):
		for fn in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + String(fn)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	for issue in failures:
		print("[REPLAY] FAIL store %s" % issue)
	return failures.size()
