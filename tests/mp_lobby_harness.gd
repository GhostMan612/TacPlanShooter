# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("[MP_LOBBY] %s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	await _check_commit_reveal()
	await _check_lan_handshake()
	_check_rejected_packets()
	await _check_launch_races()
	await _check_lockstep_sync()
	await _check_fog_factions()
	await _check_lobby_scene()
	print("[MP_LOBBY] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check_commit_reveal() -> void:
	var cr := CommitReveal.new()
	var plan := "{\"routes\":[[2,2],[8,6]]}"
	var salt := "OPR_SAMPLE_01"
	var commitment := cr.commit(plan, salt)
	_check(commitment.length() == 64, "CommitReveal produces a 64-char SHA-256 commitment")
	_check(cr.verify(plan, salt, commitment), "CommitReveal verifies the matching plan and salt")
	_check(not cr.verify(plan, "tampered_salt", commitment), "CommitReveal rejects a tampered salt")
	_check(not cr.verify("{\"routes\":[[9,9]]}", salt, commitment), "CommitReveal rejects a changed plan")
	var nonce := CommitReveal.new_salt()
	_check(LockstepSession._hex(nonce, 32) and nonce != CommitReveal.new_salt(), "each plan gets a fresh 16-byte salt")


func _check_lan_handshake() -> void:
	var mission := "op01_glass_house".sha256_text()
	var constants := "tactical_constants".sha256_text()
	var seed := DeterministicRng.from_seed(777).to_state()
	var s0 := LockstepSession.new()
	var s1 := LockstepSession.new()
	var hs0 := s0.send_handshake(mission, constants, seed)
	var hs1 := s1.send_handshake(mission, constants, seed)
	_check(String(hs0.get("kind", "")) == "lockstep_handshake", "send_handshake builds a lockstep_handshake packet")
	_check(s0.verify_remote_handshake(hs1) and s0.handshake_verified, "LAN handshake verifies matching mission, constants and seed")
	_check(s1.verify_remote_handshake(hs0) and s1.handshake_verified, "peer handshake verifies in the other direction")
	var previous := hs1.duplicate(true)
	previous.erase("protocol_version")
	_check(not s0.verify_remote_handshake(previous) and not s0.handshake_verified, "reject peers using the previous patrol rules")
	var bad := s1.build_handshake(mission, "other_constants".sha256_text(), seed)
	_check(not s0.verify_remote_handshake(bad) and String(s0.handshake_error).contains("constants_sha256_mismatch"), "handshake rejects a constants mismatch")
	var s2 := LockstepSession.new()
	_check(not s2.verify_remote_handshake(hs0) and s2.handshake_error == "local_handshake_missing", "handshake arriving before the local commitment reports local_handshake_missing")
	s2.send_handshake(mission, constants, seed)
	_check(s2.handshake_verified, "late local commitment re-verifies the stashed remote handshake")
	s0.free()
	s1.free()
	s2.free()


func _check_rejected_packets() -> void:
	var link := LockstepSession.new()
	link.assign_operators([0], [1])
	var tick := LockstepSession.DELAY
	var input := OverrideCommand.new()
	input.tick = tick
	input.op_id = 1
	input.move_dir = Vector2.RIGHT
	var row := input.to_dict()
	var frame := {"kind": "input_frame", "tick": tick, "inputs": [row], "codes": ["bravo"], "state_hash": "state".sha256_text()}
	var bad_frames := [
		{"tick": tick + 1}, {"tick": float(tick) + 0.1}, {"tick": str(tick)},
		{"inputs": null}, {"inputs": [row, row]}, {"inputs": [false]},
		{"codes": false}, {"codes": ["echo"]}, {"codes": ["alpha", "alpha"]},
		{"codes": [null]}, {"state_hash": "x".repeat(64)}, {"state_hash": null},
	]
	for invalid in [
		{"op_id": 0}, {"op_id": 1.1}, {"tick": tick - 1}, {"fire_pressed": 1},
		{"move_dir_x": INF}, {"move_dir_y": 2}, {"aim_deg": 361}, {"aim_deg": NAN},
		{"use_slot": true}, {"preserve_plan": true}, {"release_ai": true},
		{"use_slot": true, "preserve_plan": true, "move_dir_y": 1.5},
	]:
		bad_frames.append({"inputs": [row.merged(invalid, true)]})
	for fields in bad_frames:
		link.sync_error = ""
		link._receive_frame(frame.merged(fields, true))
		_check(link.sync_error != "" and link._remote_frames.is_empty() and link._remote_next_tick == tick, "malformed frame rejected: " + str(fields.keys()))
	link.sync_error = ""
	link._receive_frame(frame)
	_check(link.sync_error.is_empty() and link._remote_frames.size() == 1, "valid frame accepted after rejected inputs")
	link._receive_frame(frame)
	_check(link.sync_error != "" and link._remote_frames.size() == 1, "duplicate input cannot be applied twice")
	var text := '{"1":[]}'
	var salt := CommitReveal.new_salt()
	var commit := {"kind": "plan_commit", "hash": CommitReveal.new().commit(text, salt)}
	var reveal := {"kind": "plan_reveal", "plans": text, "salt": salt}
	for digest in [null, [], 1, "a".repeat(63), "z".repeat(64)]:
		link.sync_error = ""
		link._receive_plan({"kind": "plan_commit", "hash": digest})
		_check(link.sync_error != "" and link._remote_commitment.is_empty(), "reject invalid plan commitment")
	link.sync_error = ""
	link._receive_plan(commit)
	_check(link.sync_error.is_empty() and not link._revealed, "commitment waits for local plan")
	link._receive_plan(commit)
	_check(link.sync_error != "", "reject repeated commitment")
	link.sync_error = ""
	link._receive_plan(reveal)
	_check(link.sync_error != "" and link.verified_peer_plan.is_empty(), "reject early reveal")
	link._revealed = true
	for fields in [{"plans": null}, {"plans": "{}"}, {"salt": ""}, {"salt": "x".repeat(32)}, {"plans": "a".repeat(LockstepSession.MAX_PLAN_BYTES + 1)}]:
		link.sync_error = ""
		link._receive_plan(reveal.merged(fields, true))
		_check(link.sync_error != "" and link.verified_peer_plan.is_empty(), "reject invalid reveal")
	link.sync_error = ""
	link._receive_plan(reveal)
	_check(link.sync_error.is_empty() and link.verified_peer_plan == text, "matching reveal accepted once")
	link._receive_plan(reveal)
	_check(link.sync_error != "", "reject repeated reveal")
	var report := {"kind": "match_end", "tick": 70, "state_hash": "final".sha256_text(), "journal_digest": "events".sha256_text()}
	for bad in [{"tick": 0}, {"tick": "70"}, {"state_hash": null}, {"journal_digest": []}, {"kind": "match_ack"}]:
		link.sync_error = ""
		link._receive_result(report.merged(bad, true))
		_check(link.sync_error != "" and not link.result_confirmed and link._remote_result.is_empty(), "reject malformed or premature confirmation")
	for mismatch in [{"tick": 71}, {"state_hash": "other".sha256_text()}, {"journal_digest": "different".sha256_text()}]:
		link.sync_error = ""
		link._local_result = report.duplicate()
		link._remote_result = {}
		link._receive_result(report.merged(mismatch, true))
		_check(link.sync_error.contains("mismatch") and not link.result_confirmed, "different match reports cannot confirm")
	link.close_session()
	_check(link.verified_peer_plan.is_empty() and link.sync_error.is_empty() and link._remote_frames.is_empty() and link._remote_next_tick == tick and not link.finishing() and link._remote_result.is_empty(), "session close resets gameplay state")
	link.free()


func _check_launch_races() -> void:
	var host := TwoPlayerScreen.new()
	var guest := TwoPlayerScreen.new()
	root.add_child(host)
	root.add_child(guest)
	host._lan_role = "host"
	guest._lan_role = "client"
	host._match_seed = 1234
	var server := host.session
	var client := guest.session
	var opened := server.host_on_port(0, 0, "127.0.0.1") == OK
	opened = opened and client.connect_on_port("127.0.0.1", server.peer.host.get_local_port()) == OK
	if opened:
		for i in range(90):
			await process_frame
			if server.handshake_verified and client.handshake_verified:
				break
	var ready := server.handshake_verified and client.handshake_verified
	_check(ready, "launch fixture agrees on configuration")
	if ready:
		host._cycle_timer()
		host._toggle_fair_play()
		_check(not server.handshake_verified and host.lan_launch_button.disabled, "host configuration change invalidates launch")
		for i in range(60):
			await process_frame
			if server.handshake_verified and client.handshake_verified:
				break
		guest._cycle_timer()
		guest._toggle_fair_play()
		_check(guest._match_config() == host._match_config() and guest.timer_button.disabled and guest.fair_button.disabled, "only the host can change equipment and timer")
		host.set_process(false)
		guest.set_process(false)
		var chosen := host._match_config()
		var mode := host.mode_index
		var level := host.map_index
		host.launch_lan_match()
		host._cycle_timer()
		host._cycle_map()
		host._cycle_mode()
		host._toggle_fair_play()
		_check(not host._pending_launch.is_empty() and chosen == host._match_config() and mode == host.mode_index and level == host.map_index, "pending launch freezes all host rules")
		for stale in ["old-launch", null, []]:
			server.received_packets.append({"kind": "match_ready", "launch_id": stale, "team": guest._local_team()})
			host._process(0.0)
		_check(not host._pending_launch.is_empty() and server.get_parent() == host, "late or malformed acknowledgements cannot launch the board")
		guest._cycle_mode()
		for i in range(30):
			guest._process(0.0)
			host._process(0.0)
			if host._pending_launch.is_empty():
				break
			await process_frame
		_check(host._pending_launch.is_empty() and not server.handshake_verified and client.get_parent() == guest, "guest configuration change cancels a racing launch")
		guest._cycle_mode()
		guest._cycle_mode()
		for i in range(60):
			host._process(0.0)
			guest._process(0.0)
			if server.handshake_verified and client.handshake_verified:
				break
			await process_frame
		host.launch_lan_match()
		var launch_id: String = host._pending_launch.launch_id
		for i in range(30):
			guest._process(0.0)
			if not guest._pending_launch.is_empty():
				break
			await process_frame
		_check(client.get_parent() == guest and guest.mode_button.disabled and guest._pending_launch.get("launch_id") == launch_id, "guest waits for host confirmation after ready")
		for stale in ["previous", null, []]:
			client.received_packets.append({"kind": "match_confirm", "launch_id": stale})
			guest._process(0.0)
		_check(client.get_parent() == guest and not guest._pending_launch.is_empty(), "stale confirmation cannot move guest to board")
		server.handshake_verified = false
		host._process(0.0)
		for i in range(60):
			guest._process(0.0)
			host._process(0.0)
			if guest._pending_launch.is_empty() and server.handshake_verified and client.handshake_verified:
				break
			await process_frame
		_check(guest._pending_launch.is_empty() and host._pending_launch.is_empty() and client.get_parent() == guest and server.get_parent() == host, "cancelled launch frees both lobbies even after guest ready")
		host.launch_lan_match()
		host._launch_deadline = 0
		host._process(0.0)
		_check(not server.session_active and host._pending_launch.is_empty() and not host.mode_button.disabled and host.status_label.text.contains("timed out"), "launch timeout unlocks the lobby and requires a fresh session")
	server.close_session()
	client.close_session()
	host.queue_free()
	guest.queue_free()
	await process_frame


func _make_world() -> SimWorld:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 777)
	var wait := AgentCommand.new()
	wait.command_type = AgentCommand.CommandType.WAIT_GO_CODE
	wait.go_code = &"alpha"
	var a := w.add_operative(0, Vector2i(2, 2), [wait], 0)
	var b := w.add_operative(1, Vector2i(6, 2), [wait], 0)
	a.owner_peer_id = 0
	b.owner_peer_id = 1
	b.faction_id = 1
	_check(a != null and b != null, "two-faction lockstep fixture builds")
	return w


func _check_lockstep_sync() -> void:
	var host := TwoPlayerScreen.new()
	var guest := TwoPlayerScreen.new()
	root.add_child(host)
	root.add_child(guest)
	host._match_seed = 777
	guest._match_seed = 888
	host._lan_role = "host"
	guest._lan_role = "client"
	var s0 := host.session
	var s1 := guest.session
	var opened := s0.host_on_port(0, 0, "127.0.0.1") == OK
	_check(opened, "loopback host opens an ephemeral port")
	if opened:
		var port := s0.peer.host.get_local_port()
		_check(s1.connect_on_port("127.0.0.1", port) == OK, "loopback client connects")
		for i in range(90):
			await process_frame
			if s0.handshake_verified and s1.handshake_verified:
				break
		var verified := s0.handshake_verified and s1.handshake_verified
		_check(verified, "real ENet peers agree on a lobby handshake")
		if verified:
			_check(guest._match_seed == 777, "client adopts the host seed before verification")
			var start := s0.local_handshake.duplicate(true)
			start["kind"] = "match_start"
			start["team"] = host._local_team()
			_check(guest._can_start_match(start), "client accepts the agreed match")
			start.erase("protocol_version")
			_check(not guest._can_start_match(start), "legacy match_start cannot bypass the handshake")
			guest._cycle_mode()
			_check(not s1.handshake_verified, "a mode change invalidates the previous agreement")
			guest._cycle_mode()
			guest._cycle_mode()
			for i in range(12):
				await process_frame
			_check(s0.handshake_verified and s1.handshake_verified, "restoring the mode verifies both peers again")
			host.set_process(false)
			guest.set_process(false)
			await _exchange_frames(s0, s1)
	s0.close_session()
	s1.close_session()
	host.queue_free()
	guest.queue_free()
	await process_frame


func _exchange_frames(s0: LockstepSession, s1: LockstepSession) -> void:
	var w0 := _make_world()
	var w1 := _make_world()
	var initial := MissionSnapshot.capture(w0)
	s0.assign_operators([0], [1])
	s1.assign_operators([1], [0])
	_check(not s0.share_preview('{"0":[]}'), "PvP does not transmit route previews")
	s1.send_packet({"kind": "plan_preview", "plans": '{"1":[]}'})
	s1.send_packet({"kind": []})
	s1.send_packet({"kind": "input_frame", "tick": 0})
	s1.peer.put_packet("invalid json".to_utf8_buffer())
	for i in range(4):
		s1.poll()
		s0.poll()
		await process_frame
	_check(s0.peer_preview.is_empty() and s0._remote_frames.is_empty() and s0.sync_error.is_empty(), "ignore malformed packets, early frames and PvP previews")
	s0.set_commit_deadline(Time.get_ticks_msec() - LockstepSession.SYNC_TIMEOUT_MSEC - 1)
	s0.poll()
	_check(s0.sync_error.contains("planning timed out"), "missing commitment times out")
	s0.sync_error = ""
	s0._commit_deadline = 0
	s0._revealed = true
	s0.poll()
	_check(s0.sync_error.contains("exchange timed out"), "missing reveal times out")
	s0.sync_error = ""
	s0._clear_plans()
	_check(s0.submit_plan('{"0":[]}') and not s0.submit_plan('{"0":[1]}'), "one commitment per player")
	for i in range(24):
		s0.poll()
		s1.poll()
		if not s1._remote_commitment.is_empty():
			break
		await process_frame
	_check(not s1._remote_commitment.is_empty() and s1.verified_peer_plan.is_empty() and not s0._revealed, "P2 sees only a commitment before locking in")
	_check(s1.submit_plan('{"1":[]}'), "P2 can lock a different plan")
	for i in range(24):
		s0.poll()
		s1.poll()
		if not s0.verified_peer_plan.is_empty() and not s1.verified_peer_plan.is_empty():
			break
		await process_frame
	_check(s0.verified_peer_plan == '{"1":[]}' and s1.verified_peer_plan == '{"0":[]}', "both peer plans revealed and verified over ENet")
	var command := OverrideCommand.new()
	command.op_id = 0
	command.move_dir = Vector2.RIGHT
	command.aim_deg = 90.0
	_check(s0.queue_override(command) and not s1.queue_override(command), "each player can only redirect their own operators")
	command.op_id = 1
	command.move_dir = Vector2.LEFT
	_check(s1.queue_override(command), "P2 can issue Tap-In on the same tick")
	var host_codes: Array[StringName] = []
	var guest_codes: Array[StringName] = [&"alpha"]
	_check(not s0.ready_for_tick(w0, host_codes), "tick one waits for both initial state hashes")
	s0._frame_deadline = 0
	_check(not s0.ready_for_tick(w0, host_codes) and s0.sync_error.contains("timed out"), "stalled input exchange times out")
	s0.sync_error = ""
	s0._frame_deadline = -1
	s0._remote_frames[LockstepSession.DELAY] = {"state_hash": "different state".sha256_text()}
	_check(not s0.ready_for_tick(w0, host_codes) and s0.sync_error.contains("mismatch") and w0.tick == 0, "a different initial world blocks tick one")
	s0._remote_frames.clear()
	s0.sync_error = ""
	var tick60 := ""
	for i in range(300):
		s0.poll()
		s1.poll()
		if w0.tick < 65 and s0.ready_for_tick(w0, host_codes):
			s0.process_tick(w0)
			w0.step()
			if w0.tick == 60:
				tick60 = w0.state_hash()
		if w1.tick < 65 and i % 4 != 0 and s1.ready_for_tick(w1, guest_codes):
			s1.process_tick(w1)
			w1.step()
		if w0.tick == 65 and w1.tick == 65:
			break
		if s0.sync_error != "" or s1.sync_error != "":
			break
		if i % 4 == 0:
			await process_frame
	_check(w0.tick == 65 and w1.tick == 65, "both peers progress despite asymmetric delivery: %s / %s" % [s0.sync_error, s1.sync_error])
	_check(w0.go_code_stream.size() == 1 and w0.override_stream.size() == 2, "both players' inputs arrive exactly once")
	_check(w0.go_code_ready(&"alpha", 1) and not w0.go_code_ready(&"alpha", 0), "P2 go-code is scoped to P2")
	_check(w0.operatives[0].pending_go_code == &"alpha" and w0.operatives[1].pending_go_code == &"", "P1 is still waiting on its own ALPHA")
	_check(w0.tapin_points_for(0) == 3 and w0.tapin_points_for(1) == 3, "simultaneous Tap-In spends one CP per player")
	_check(w0.state_hash() == w1.state_hash(), "remote go-code and Tap-In yield identical state")
	_check(tick60 != "" and s0.last_sync_hash == tick60 and s1.last_sync_hash == tick60, "idle tick 60 exchanged a real state hash")
	var replay := ReplayManifest.create(w0, initial, w0.go_code_stream, w0.override_stream)
	_check(bool(ReplayPlayer.verify(replay).ok), "lockstep inputs replay at the original ticks")
	var decoded := ReplayStore.decode_share_string(ReplayStore.encode_share_string(replay))
	_check(decoded.ok and ReplayPlayer.verify(decoded.manifest).ok, "shared recordings preserve faction go-codes and independent CP")
	s0.submit_result(replay)
	for i in range(20):
		s0.poll()
		s1.poll()
		if not s1._remote_result.is_empty():
			break
		await process_frame
	_check(not s0.ready_for_tick(w0, host_codes) and not s0.result_confirmed and not s1._remote_result.is_empty(), "first peer stops advancing and waits for the other result")
	s0._finish_deadline = 0
	s0.poll()
	_check(s0.sync_error.contains("confirmation timed out"), "missing terminal confirmation times out")
	s0.sync_error = ""
	s0._finish_deadline = Time.get_ticks_msec() + LockstepSession.SYNC_TIMEOUT_MSEC
	s1.submit_result(ReplayManifest.create(w1, initial, w1.go_code_stream, w1.override_stream))
	for i in range(30):
		s1.poll()
		s0.poll()
		if s0.result_confirmed and s1.result_confirmed:
			break
		await process_frame
	_check(s0.result_confirmed and s1.result_confirmed and w0.tick == 65 and w1.tick == 65, "both reports and acknowledgements agree before leaving the board")
	s1._ack_sent = false
	s1.result_confirmed = false
	s1.peer.close()
	s1.poll()
	_check(not s1.handshake_verified and s1.sync_error.contains("disconnected") and not s1.ready_for_tick(w1, guest_codes), "lost connection stops play and reports why")


func _check_fog_factions() -> void:
	var w := _make_world()
	var fog0 := FogLayer.new()
	var fog1 := FogLayer.new()
	root.add_child(fog0)
	root.add_child(fog1)
	fog0.setup(w.map)
	fog1.setup(w.map)
	fog0.update_visibility(w, 0, 0)
	fog1.update_visibility(w, 1, 0)
	_check(fog0._live_origins.size() == 1 and fog1._live_origins.size() == 1, "per-faction FogLayer sees exactly one friendly operative")
	var o0: Vector2 = fog0._live_origins[0]
	var o1: Vector2 = fog1._live_origins[0]
	_check(o0.distance_to(o1) > 1.0, "per-faction fog isolates enemy positions")
	root.remove_child(fog0)
	root.remove_child(fog1)
	fog0.queue_free()
	fog1.queue_free()
	await process_frame


func _check_lobby_scene() -> void:
	var packed := load("res://scenes/two_player.tscn") as PackedScene
	_check(packed != null, "two_player.tscn loads")
	if packed == null:
		return
	var lobby := packed.instantiate()
	root.add_child(lobby)
	await process_frame
	_check(lobby.get_child_count() > 0, "lobby scene builds children")
	_check(TwoPlayerScreen.MODES.size() == 3, "lobby exposes co-op, PvP and Extraction Skirmish modes")
	var timers: Array[int] = TwoPlayerScreen.PLAN_TIMERS
	_check(timers.size() == 3 and timers[0] == 60 and timers[1] == 90 and timers[2] == 120, "blind-plan timers are 60/90/120 seconds")
	var screen := lobby as TwoPlayerScreen
	_check(screen != null and screen.timer_button != null and screen.fair_button != null, "lobby mounts timer and equal-RP toggles")
	if screen != null:
		var cfg: Dictionary = screen._match_config()
		_check(cfg.has("plan_timer") and cfg.has("equal_rp") and cfg.has("submode"), "match config carries timer, fair-play and submode")
		_check(screen._match_mission_sha256().length() == 64, "lobby computes a 64-char mission SHA-256 for the selected map")
		_check(screen._match_constants_sha256().length() == 64, "lobby computes a 64-char constants SHA-256")
		var rng_state: Dictionary = screen._match_rng_state()
		_check(rng_state.has("x") and rng_state.has("cursor"), "lobby match RNG state carries the DeterministicRng state keys")
		_check(screen.commit_label != null and String(screen.commit_label.text).begins_with("COMMIT-REVEAL:"), "lobby mounts the CommitReveal status line")
	root.remove_child(lobby)
	lobby.queue_free()
	await process_frame
