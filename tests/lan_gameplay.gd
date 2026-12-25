# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


# tools/test_lan.py starts two isolated games. Each drives the real lobby,
# planning board, fixed-tick execution, result screen and replay exporter.
var _session: LockstepSession


func _init() -> void:
	call_deferred("_run")


func _fail(reason: String) -> void:
	print("[LAN_GAME] FAIL ", reason)
	if _session != null:
		_session.close_session()
	quit(1)


func _destination(map: GreyboxMap, spawn: Vector2i) -> Vector2i:
	var dest := spawn
	var best := 0
	for dy in range(-7, 8):
		for dx in range(-7, 8):
			var cell := spawn + Vector2i(dx, dy)
			if map.is_solid(cell) or not map.stair_at(0, cell).is_empty():
				continue
			var leg := GridPathfinder.find_path(map, spawn, cell)
			if leg.size() > best and leg.size() <= 9:
				best = leg.size()
				dest = cell
	return dest


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or args[0] not in ["host", "client"]:
		_fail("Use tools/test_lan.py to start both peers.")
		return
	var host := args[0] == "host"
	var port := int(args[1])
	var mode := int(args[2])
	var coop := mode == 1
	var clock := root.get_node("SimClock")
	change_scene_to_file("res://scenes/two_player.tscn")
	await scene_changed
	var lobby := current_scene as TwoPlayerScreen
	lobby._lan_role = args[0]
	lobby.mode_index = mode
	lobby.map_index = int(args[3])
	lobby._match_seed = 1337 if host else 9001
	lobby.timer_index = 0 if host else 2
	lobby._refresh_labels()
	_session = lobby.session
	var err := _session.host_on_port(0, port, "127.0.0.1") if host else _session.connect_on_port("127.0.0.1", port)
	if err != OK:
		_fail("Could not open localhost ENet session (%s)." % err)
		return
	var deadline := Time.get_ticks_msec() + 15000
	while current_scene == lobby or current_scene == null:
		if Time.get_ticks_msec() > deadline:
			_fail("Lobby timeout: %s %s" % [_session.state, _session.handshake_error])
			return
		if host and current_scene == lobby and _session.handshake_verified:
			lobby.launch_lan_match()
		await process_frame
	var board: Variant = current_scene
	if board.lockstep != _session or not _session.handshake_verified or board.world.rng_seed_value != 1337 or board.two_player_config.plan_timer != 60:
		_fail("Lobby session, seed or host rules lost on scene change.")
		return
	var id := 0 if host else 2
	var peer_id := 2 - id
	var spawn: Vector2i = board.spawn_cells[id]
	var dest := _destination(board.map, spawn)
	var route: Array[Vector2i] = [spawn, dest]
	board._on_route_committed(id, route)
	board.controller.cell_tapped.emit(spawn)
	if host:
		board._on_bravo_pressed()
	else:
		board._on_alpha_pressed()
	if dest == spawn or board.squad_hud.can_select(peer_id) or not board.squad_hud.can_select(id):
		_fail("Local route or ownership missing.")
		return
	if not host:
		deadline = Time.get_ticks_msec() + 8000
		while _session._remote_commitment.is_empty() and _session.sync_error.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
		if _session._remote_commitment.is_empty() or not _session.verified_peer_plan.is_empty() or board.world.tick != 0:
			_fail("Expected only a commitment before P2 locks in: " + _session.sync_error)
			return
		if coop:
			if board.route_cells.get(0, []).is_empty() or board._marks_on_floor(0, 0).get(board.spawn_cells[0], "") != "B":
				_fail("Co-op route or wait marker missing before lock-in.")
				return
		elif board.plans.has(0) or board.route_cells.has(0) or board.view3d.route_overlay.routes.has(0):
			_fail("PvP orders visible before lock-in.")
			return
	if host:
		var blocked: Array[Vector2i] = [board.spawn_cells[1], Vector2i(-3, -3)]
		board._on_route_committed(1, blocked)
		board._on_execute_pressed()
		if board._lan_committed or not board._invalid_routes.has(1):
			_fail("Manual lock-in accepted a blocked route.")
			return
		if coop:
			board._sync_shared_routes()
			board._clear_route(1)
		else:
			# An invalid local command must be dropped at timeout even when
			# the editor has no blocked-cell marker for it.
			board._invalid_routes.erase(1)
			board.plans[1] = [RoutePlanner.move_cmd(Vector2i(-3, -3))]
			board._plan_deadline_msec = Time.get_ticks_msec() - 1
			board._tick_plan_timer()
			if board.plans.has(1):
				_fail("Expired invalid plan was retained.")
				return
	if not board._lan_committed:
		board._on_execute_pressed()
	if not board._lan_committed:
		_fail("Commit failed: " + board._status_label.text)
		return
	var committed: String = board._serialize_ops_plans(board._turn_ops(board._lan_side()))
	board._on_reset_pressed()
	board._on_route_committed(id, [spawn] as Array[Vector2i])
	if not board._reset_button.disabled or committed != board._serialize_ops_plans(board._turn_ops(board._lan_side())):
		_fail("Local commitment changed after lock-in.")
		return
	var sent_go := false
	var tapped := false
	var released := false
	var release_tick := 15 if int(args[3]) == 4 else 54
	deadline = Time.get_ticks_msec() + 30000
	while board._result_view == null:
		await physics_frame
		if _session.sync_error != "" or Time.get_ticks_msec() > deadline:
			_fail("Board timeout at %d: %s %s" % [board.world.tick, _session.sync_error, board._status_label.text])
			return
		if board._result_view != null:
			break
		if board.world.tick != clock.tick:
			_fail("Clock mismatch.")
			return
		if not host and not sent_go and board.world.tick >= 6:
			board._on_alpha_pressed()
			sent_go = true
		if host and not tapped and board.world.tick >= 14:
			board._on_operative_selected(id)
			board._on_execution_cell_tapped(dest)
			board._toggle_input_mode()
			if not _session.pending_inputs.is_empty():
				_fail("Unsent Tap-In was not cancelled.")
				return
			board._on_execution_cell_tapped(dest)
			tapped = true
		if host and not released and board.world.tick >= release_tick:
			board._toggle_input_mode()
			released = true
		if host and not sent_go and board.world.tick >= 60:
			board._on_bravo_pressed()
			sent_go = true
	var world: SimWorld = board.world
	var manifest: ReplayManifest = board._last_manifest
	if not _session.result_confirmed or not _session._ack_sent:
		_fail("Result opened before both devices confirmed the same recording.")
		return
	if manifest == null or manifest.terminal_tick != world.tick or world.tick <= 60:
		_fail("Match did not produce a terminal recording.")
		return
	var decoded := ReplayStore.decode_share_string(ReplayStore.encode_share_string(manifest))
	var verdict := ReplayPlayer.verify(decoded.manifest) if decoded.ok else {}
	if not decoded.ok or not verdict.ok:
		_fail("Exported match failed replay verification (%s)." % (String(decoded.get("reason", "")) if not decoded.ok else String(verdict.get("reason", ""))))
		return
	if not world.go_code_ready(&"alpha", 1) or not world.go_code_ready(&"bravo", 0) or world.go_code_ready(&"alpha", 0) != coop or world.go_code_ready(&"bravo", 1) != coop:
		_fail("Wrong faction received a go-code.")
		return
	if world.override_stream.size() != 2 or not world.override_stream.back().release_ai or world.has_suspended_plan(0) or world.tapin_points_for(0) != 3 or world.tapin_points_for(2) != 4:
		_fail("Tap-In or independent command points lost.")
		return
	if release_tick == 15 and world.override_stream[1].tick != world.override_stream[0].tick + 1:
		_fail("Release of the in-flight Tap-In missed the next input frame.")
		return
	var result: Dictionary = board._result_view.result
	var title: Label = board._result_view.find_child("ResultTitle", true, false)
	var winner := PvpMatch.PLAYING
	if not coop:
		winner = world.pvp.winner
		var side := 0 if host else 1
		var expected := "DRAW" if winner == PvpMatch.DRAW else ("VICTORY" if winner == side else "DEFEAT")
		if winner == PvpMatch.PLAYING or result.winner != winner or result.local_side != side or result.completed != (winner == side) or title.text != expected:
			_fail("Incorrect PvP result for " + args[0])
			return
	elif result.has("winner") or not title.text.ends_with("COMPLETE" if result.completed else "FAILED"):
		_fail("Incorrect co-op result.")
		return
	if result.can_replan or result.rp_banked != 0 or result.xp_recipients != 0:
		_fail("LAN result allowed a local retry or changed progression.")
		return
	print("[LAN_GAME] PASS tick=%d winner=%d state=%s journal=%s" % [world.tick, winner, manifest.final_state_hash, manifest.journal_digest])
	_session.close_session()
	quit()
