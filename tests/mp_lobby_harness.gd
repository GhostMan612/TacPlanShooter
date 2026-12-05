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
	var bad := s1.build_handshake(mission, "other_constants".sha256_text(), seed)
	_check(not s0.verify_remote_handshake(bad) and String(s0.handshake_error).contains("constants_sha256_mismatch"), "handshake rejects a constants mismatch")
	var s2 := LockstepSession.new()
	_check(not s2.verify_remote_handshake(hs0) and s2.handshake_error == "local_handshake_missing", "handshake arriving before the local commitment reports local_handshake_missing")
	s2.send_handshake(mission, constants, seed)
	_check(s2.handshake_verified, "late local commitment re-verifies the stashed remote handshake")


func _make_world() -> SimWorld:
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 777)
	var a := w.add_operative(0, Vector2i(2, 2), [], 0)
	var b := w.add_operative(1, Vector2i(6, 2), [], 0)
	b.faction_id = 1
	_check(a != null and b != null, "two-faction lockstep fixture builds")
	return w


func _check_lockstep_sync() -> void:
	var w0 := _make_world()
	var w1 := _make_world()
	var s0 := LockstepSession.new()
	var s1 := LockstepSession.new()
	s0.session_active = true
	s1.session_active = true
	var packet: Dictionary = {
		"op_id": 0,
		"move_dir_x": 1.0,
		"move_dir_y": 0.0,
		"aim_deg": 90.0,
		"fire_pressed": false,
		"use_slot": false,
	}
	s0.pending_inputs.append(packet.duplicate(true))
	s1.pending_inputs.append(packet.duplicate(true))
	for i in range(60):
		s0.process_tick(w0)
		s1.process_tick(w1)
		w0.step()
		w1.step()
	_check(w0.tick == 60 and w1.tick == 60, "both lockstep peers advanced 60 ticks")
	_check(w0.state_hash() == w1.state_hash(), "identical OverrideCommand streams yield identical state_hash")
	_check(s0.last_sync_hash == s1.last_sync_hash, "periodic tick hashes match across peers")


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
