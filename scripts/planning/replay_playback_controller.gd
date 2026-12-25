# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ReplayPlaybackController
extends RefCounted


var _ctx: PlanningContext = null


func _init(ctx: PlanningContext = null) -> void:
	_ctx = ctx


func step_replay_events() -> void:
	while _ctx.replay_cursor < _ctx.replay_events.size() and int(_ctx.replay_events[_ctx.replay_cursor].tick) == _ctx.world.tick + 1:
		ReplayPlayer.apply_event(_ctx.world, _ctx.replay_events[_ctx.replay_cursor])
		_ctx.replay_cursor += 1


func check_replay_completion() -> void:
	if _ctx.active_replay_manifest == null:
		return
	if _ctx.world.tick >= _ctx.active_replay_manifest.terminal_tick and _ctx.result_view == null:
		var alive_count := 0
		for op in _ctx.world.operatives:
			if op.is_alive():
				alive_count += 1
		var matched := _ctx.world.state_hash() == _ctx.active_replay_manifest.final_state_hash
		matched = matched and ReplayPlayer.journal_digest_for(_ctx.world) == _ctx.active_replay_manifest.journal_digest
		show_result(false, "Playback matches the recording." if matched else "Playback diverged from the recording.", alive_count, false, matched)


func find_actor(id: int) -> SimOperative:
	if _ctx.world == null:
		return null
	for o in _ctx.world.operatives:
		if o.id == id:
			return o
	return _ctx.world.enemy_actors.get(id, null)


func emit_audio_events(from_idx: int) -> void:
	var eb: Node = _ctx.event_bus
	if _ctx.world == null:
		return
	for i in range(from_idx, _ctx.world.journal.size()):
		var e: Dictionary = _ctx.world.journal[i]
		var ev := StringName(String(e.get("ev", "")))
		if _ctx.is_pvp() and ev in [&"go_issued", &"go_code_released"] and int(e.get("faction_id", _ctx.local_faction_id)) != _ctx.local_faction_id:
			continue
		if ev == &"breach_opened":
			var bcell := Vector2i(int(e.get("cx", 0)), int(e.get("cy", 0)))
			var bpos := GridUtil.cell_center_px(bcell)
			if eb != null:
				eb.breach_detonated.emit(bpos)
			if _ctx.vfx != null and int(e.get("floor", 0)) == _ctx.active_floor:
				_ctx.vfx.spawn_breach_shockwave(bpos)
				if _ctx.view3d != null and _ctx.view3d.is_active():
					_ctx.view3d.show_breach(bcell, _ctx.active_floor)
		elif ev == &"intel_secured" and int(e.get("faction_id", -1)) == _ctx.local_faction_id:
			_ctx.cb_set_status.call("%s has the intel. Reach EX to extract." % _ctx.squad_hud.callsign(int(e.op)))
		elif ev == &"go_issued":
			if eb != null:
				eb.go_code_issued.emit(StringName(String(e.get("code", ""))))
		elif ev == &"go_code_released":
			var rel_code := StringName(String(e.get("code", "")))
			var rel_squads: Array = e.get("squads", [])
			var rel_message := String(e.get("message", ""))
			if eb != null:
				eb.go_code_released.emit(rel_code, rel_squads, rel_message)
			var rel_ops: Array = e.get("ops", [])
			if _ctx.view3d != null and _ctx.view3d.is_active() and _ctx.view3d.vfx != null and not rel_ops.is_empty():
				var first_op := find_actor(int(rel_ops[0]))
				if first_op != null and first_op.floor_idx == _ctx.active_floor:
					var callout_text := rel_message + " — " + first_op.get_display_status()
					_ctx.view3d.vfx.spawn_go_callout(callout_text, TouchRaycaster3D.cell_center(GridUtil.cell_of(first_op.pos), first_op.floor_idx))
		elif ev == &"stairs_used" and int(e.get("op", -1)) == _ctx.selected_op:
			var s_floor := int(e.get("floor", 0))
			if s_floor != _ctx.active_floor:
				_ctx.cb_set_active_floor.call(s_floor)
		elif ev == &"shot":
			# PR-J (m47): wire gunfire audio. The sim logs every shot as
			# gunshot_unsuppressed (combat_system / ai_coordinator), with no
			# suppressed distinction, so loud=true matches the sim's own
			# acoustic model. Sound is not floor-gated, unlike the VFX below.
			var ta: Node = _ctx.tactical_audio
			if ta != null:
				ta.play_gun(true)
			var shooter := find_actor(int(e.get("op", -1)))
			var target := find_actor(int(e.get("target", -1)))
			if _ctx.vfx != null and shooter != null and target != null and shooter.floor_idx == _ctx.active_floor and _ctx.overlay.in_sight(shooter) and _ctx.overlay.in_sight(target):
				var spos := shooter.pos * float(SimConstants.GRID_CELL_SIZE_PX)
				var tpos := target.pos * float(SimConstants.GRID_CELL_SIZE_PX)
				_ctx.vfx.spawn_muzzle_flash(spos)
				_ctx.vfx.spawn_bullet_tracer(spos, tpos)
				if _ctx.view3d != null and _ctx.view3d.is_active():
					var origin := WorldView3D.actor_to_world(shooter)
					_ctx.view3d.vfx.muzzle(origin)
					_ctx.view3d.vfx.tracer(origin, WorldView3D.actor_to_world(target))
			if bool(e.get("hit", false)):
				var tid := int(e.get("target", -1))
				for op in _ctx.world.operatives:
					if op.id == tid and eb != null and op.faction_id == _ctx.local_faction_id:
						eb.operative_damaged.emit(op.id, op.hp)
						break
		elif ev == &"entity_effect" and _ctx.vfx != null and int(e.get("floor", 0)) == _ctx.active_floor:
			var ep := GridUtil.cell_center_px(Vector2i(int(e.get("tx", 0)), int(e.get("ty", 0))))
			var kind := int(e.get("kind", 0))
			if kind == int(AgentCommand.ActionKind.FLASHBANG):
				_ctx.vfx.spawn_flashbang_bloom(ep)
				_ctx.vfx.spawn_stun_ring(ep)
				if _ctx.view3d != null and _ctx.view3d.is_active():
					_ctx.view3d.vfx.flashbang(TouchRaycaster3D.cell_center(GridUtil.px_to_cell(ep), _ctx.active_floor))
			elif kind == int(AgentCommand.ActionKind.TEAR_GAS):
				_ctx.vfx.spawn_tear_gas_cloud(ep)
			elif kind == int(AgentCommand.ActionKind.FRAG):
				_ctx.vfx.spawn_breach_shockwave(ep)


func maybe_aar() -> void:
	if _ctx.world.pvp != null:
		if _ctx.world.pvp.winner != PvpMatch.PLAYING:
			var standing := 0
			for op in _ctx.world.operatives:
				if op.is_alive():
					standing += 1
			var won := _ctx.world.pvp.winner == _ctx.lan_side() if _ctx.is_lan() else _ctx.world.pvp.winner != PvpMatch.DRAW
			show_result(won, _ctx.world.pvp.reason, standing)
		return
	var alive := 0
	var halted := false
	var at_exit := false
	for op in _ctx.world.operatives:
		if op.is_alive():
			alive += 1
		halted = halted or op.halted
		var cell := GridUtil.cell_of(op.pos)
		var c3 := Vector3i(cell.x, cell.y, op.floor_idx)
		at_exit = at_exit or (op.is_alive() and op.done and _ctx.exits.has(c3))
	var rules := MissionRules.evaluate(_ctx.world)
	if bool(rules.get("failed", false)):
		show_result(false, String(rules.get("reason", "ROE violation.")), alive, true)
		return
	if _ctx.world.special_objects != null and _ctx.world.special_objects.any_detonated():
		show_result(false, "Explosive device detonated before defusal.", alive, halted)
		return
	if _ctx.world.victory != null and _ctx.world.victory.status == &"defeat":
		show_result(false, victory_defeat_reason(_ctx.world.victory.reason), alive, halted)
		return
	if alive == 0:
		show_result(false, "No operatives remaining.", alive, halted)
	elif _ctx.world.routes_settled() and not _ctx.world.special_objects.interaction_active and not (_ctx.world.victory != null and _ctx.world.victory.evaluate(_ctx.world).status == &"defeat"):
		var special_done := _ctx.world.special_objects == null or _ctx.world.special_objects.incomplete_count() == 0
		var complete := not halted and special_done and _ctx.reached_checkpoints.size() == _ctx.checkpoints.size() and (_ctx.exits.is_empty() or at_exit)
		var reason := "All routes completed."
		if halted:
			reason = "An operative halted before completing the plan."
		elif not special_done:
			reason = "One or more special objectives were not completed."
		elif _ctx.reached_checkpoints.size() != _ctx.checkpoints.size():
			reason = "One or more checkpoints were missed."
		elif not _ctx.exits.is_empty() and not at_exit:
			reason = "No operative finished at an exit."
		show_result(complete, reason, alive, halted)


static func victory_defeat_reason(reason: StringName) -> String:
	match reason:
		&"tick_limit":
			return "Time expired before the operation finished."
		&"max_operative_kia":
			return "Too many operatives were killed."
		&"max_hostage_kia":
			return "Too many hostages were killed."
		&"bomb_detonated":
			return "Explosive device detonated before defusal."
		_:
			return "No operatives remaining."


func next_campaign_map() -> String:
	var idx := CampaignScreen.MISSION_PATHS.find(_ctx.map_source)
	if idx >= 0 and idx + 1 < CampaignScreen.MISSION_PATHS.size():
		return CampaignScreen.MISSION_PATHS[idx + 1]
	return ""


func update_deployed_profiles(ps: ProgressionSave, pool: int, s_rank: bool) -> int:
	# Simulation IDs are positions in the deployment, not roster IDs.
	var by_id: Dictionary[int, UnitProfile] = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var defaults := {}
	for profile in ArmoryScreen.default_roster():
		defaults[profile.operative_id] = profile
	var recipients: Array[UnitProfile] = []
	for op in _ctx.world.operatives:
		var id := op.id
		if not _ctx.mission_loadout.is_empty():
			if op.id < 0 or op.id >= _ctx.mission_loadout.size():
				continue
			var entry: Dictionary = _ctx.mission_loadout[op.id]
			id = int(entry.get("operative_id", entry.get("roster_id", -1)))
		if not by_id.has(id) and defaults.has(id):
			by_id[id] = (defaults[id] as UnitProfile).duplicate()
			ps.profiles.append(by_id[id])
		var profile: UnitProfile = by_id.get(id)
		# Quick play and retries cannot reinstate a previous casualty.
		if profile == null or profile.status == &"kia" or recipients.has(profile):
			continue
		recipients.append(profile)
		profile.status = &"kia" if not op.is_alive() else (&"wounded" if op.health == &"wounded" else &"healthy")
		if s_rank and not profile.mission_ribbons.has(&"RIBBON_S_RANK"):
			profile.add_ribbon(&"RIBBON_S_RANK")
	var shares := MissionGrading.split_xp(pool, recipients.size())
	for i in range(recipients.size()):
		recipients[i].earn_xp(shares[i])
	return recipients.size()


func show_result(complete: bool, reason: String, alive: int, halted: bool = false, replay_verified: bool = false) -> void:
	var replaying := _ctx.active_replay_manifest != null
	var grading := {}
	var letter := ""
	if replaying:
		_ctx.last_manifest = _ctx.active_replay_manifest
	else:
		if _ctx.tutorial != null:
			_ctx.tutorial.notify_mission_end()
		if not _ctx.is_lan() or not _ctx.lockstep.finishing():
			_ctx.last_manifest = ReplayRecorder.capture(_ctx.world, _ctx.initial_snapshot, _ctx.world.go_code_stream, _ctx.world.override_stream, _ctx.map_source.get_file().get_basename())
		if _ctx.is_lan() and not _ctx.lockstep.result_confirmed:
			_ctx.lockstep.submit_result(_ctx.last_manifest)
			_ctx.cb_set_status.call("Confirming the result with the other device…")
			_ctx.hud.visible = false
			_ctx.squad_hud.set_selectable([], false)
			_ctx.mode_button.disabled = true
			return
		if not _ctx.is_2p():
			grading = MissionGrading.new().grade(_ctx.world, complete)
			letter = MissionGrading.letter_for(complete, alive == _ctx.world.operatives.size(), halted)
			if _ctx.event_bus != null:
				_ctx.event_bus.mission_completed.emit(StringName(letter))
	var rp_earned := int(grading.get("rp", 0))
	# PR-G (M22) — save policy: a failed mission banks partial credit
	# (hostage/extraction RP actually earned) and splits XP across the squad;
	# practice/greybox and two-player missions persist nothing, and per-map
	# letters record only on completion so a failed retry never overwrites
	# an earned grade with an F.
	var rp_banked := 0
	var rp_forfeited := rp_earned
	var xp_recipients := 0
	var save_failed := false
	if not replaying and _ctx.map_source != "" and _ctx.map_source != PlanningContext.GREYBOX_SOURCE and _ctx.map_source != "editor_buffer" and _ctx.two_player_config.is_empty():
		rp_banked = int(grading.get("rp_banked", rp_earned))
		rp_forfeited = int(grading.get("rp_forfeited", 0))
		var ps := ProgressionSave.load_from_disk()
		ps.campaign_state["total_rp"] = int(ps.campaign_state.get("total_rp", 0)) + rp_banked
		if complete:
			ps.campaign_state[_ctx.map_source] = letter
		xp_recipients = update_deployed_profiles(ps, rp_banked, complete and letter == "S")
		if not ps.save_to_disk():
			save_failed = true
			rp_banked = 0
			rp_forfeited = rp_earned
			xp_recipients = 0
	_ctx.result_view = AarScreen.new()
	_ctx.result_view.name = "OperationResult"
	_ctx.result_view.result = {
		"replay": replaying,
		"replay_verified": replay_verified,
		"two_player": _ctx.is_2p(),
		"can_replan": not _ctx.vault_watch and not _ctx.is_lan(),
		"completed": complete,
		"practice": _ctx.checkpoints.is_empty() and _ctx.exits.is_empty(),
		"reason": reason,
		"reached": _ctx.reached_checkpoints.size(),
		"checkpoints": _ctx.checkpoints.size(),
		"alive": alive,
		"operatives": _ctx.world.operatives.size(),
		"ticks": _ctx.world.tick,
		"seed": _ctx.mission_seed,
		"grade": letter,
		"rp": rp_earned,
		"rp_banked": rp_banked,
		"rp_forfeited": rp_forfeited,
		"save_failed": save_failed,
		"xp_pool": rp_banked if xp_recipients > 0 else 0,
		"xp_recipients": xp_recipients,
		"next_map_path": "" if replaying or _ctx.is_2p() else next_campaign_map(),
		"journal": _ctx.world.journal.duplicate(true),
	}
	if _ctx.world.pvp != null and not replaying:
		_ctx.result_view.result["winner"] = _ctx.world.pvp.winner
		_ctx.result_view.result["local_side"] = _ctx.lan_side() if _ctx.is_lan() else -1
		var survivors := [0, 0]
		for op in _ctx.world.operatives:
			if op.is_alive():
				survivors[op.faction_id] += 1
		_ctx.result_view.result["survivors"] = survivors
	_ctx.result_view.retry_requested.connect(_ctx.cb_on_reset_pressed)
	_ctx.result_view.leave_requested.connect(_ctx.cb_go_back)
	_ctx.result_view.scrub_requested.connect(scrub_replay_to_tick)
	_ctx.result_view.replay_requested.connect(on_replay_requested)
	_ctx.result_view.save_replay_requested.connect(on_save_replay_requested)
	_ctx.result_view.next_mission_requested.connect(on_next_mission)
	_ctx.hud_canvas.add_child(_ctx.result_view)
	SimClock.reset_to_planning()
	_ctx.cb_set_phase_controls.call(false)


func on_next_mission(next_path: String) -> void:
	ScreenRouter.set_param("map_path", next_path)
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.CAMPAIGN))
	ScreenRouter.goto_stage(ScreenRouter.Stage.PREP)


func scrub_replay_to_tick(target_tick: int) -> void:
	if _ctx.last_manifest == null or _ctx.world == null:
		return
	if _ctx.fog != null:
		_ctx.fog.reset_fog()
	if _ctx.overlay != null:
		_ctx.overlay.reset()
	if _ctx.vfx != null:
		_ctx.vfx.clear()
	var steps := clampi(target_tick, 0, _ctx.last_manifest.terminal_tick)
	ReplayPlayer.replay_into(_ctx.world, _ctx.last_manifest.initial_snapshot, _ctx.last_manifest.input_stream, steps)
	var subject := _ctx.world._find_operative_by_id(_ctx.selected_op)
	if subject == null and not _ctx.world.operatives.is_empty():
		subject = _ctx.world.operatives[0]
	_ctx.cb_set_active_floor.call(subject.floor_idx if subject != null else 0)
	_ctx.cb_update_fog.call()
	_ctx.cb_refresh_command_points.call()
	if _ctx.squad_hud != null:
		_ctx.squad_hud.refresh(_ctx.world)
	if _ctx.view3d != null:
		_ctx.view3d.decals.clear()
		_ctx.view3d.vfx.clear(_ctx.active_floor * WorldView3D.FLOOR_RISE)
		_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, _ctx.local_faction_id)


func on_replay_requested() -> void:
	if _ctx.last_manifest == null:
		return
	if _ctx.result_view != null:
		var rv := _ctx.result_view
		_ctx.result_view = null
		rv.visible = false
		rv.queue_free()
	_ctx.active_floor = 0
	if _ctx.controller != null:
		_ctx.controller.active_floor = 0
		_ctx.controller.map = _ctx.world.map_on_floor(0)
	if _ctx.floor_button != null and _ctx.map != null:
		_ctx.floor_button.text = "F1/%d" % _ctx.map.floor_count
	scrub_replay_to_tick(0)
	start_replay(_ctx.last_manifest)


func start_replay(manifest: ReplayManifest) -> void:
	_ctx.plan_deadline_msec = 0
	_ctx.active_replay_manifest = manifest
	_ctx.replay_events = ReplayPlayer.manifest_events(manifest)
	_ctx.replay_cursor = 0
	_ctx.reached_checkpoints.clear()
	_ctx.pending_go_codes.clear()
	_ctx.pending_pass_codes.clear()
	_ctx.active_floor = 0
	if _ctx.controller != null:
		_ctx.controller.routing_enabled = false
		_ctx.controller.controllable_ops.clear()
		_ctx.controller.map = _ctx.world.map_on_floor(0)
	SimClock.start_execution()
	_ctx.cb_sync_tokens.call()
	if _ctx.squad_hud != null:
		_ctx.squad_hud.refresh(_ctx.world)
	_ctx.cb_refresh_seed_label.call()
	_ctx.cb_set_phase_controls.call(true)
	_ctx.cb_update_fog.call()
	_ctx.cb_follow_camera.call(true)
	_ctx.cb_set_status.call("REPLAY · WATCHING (%d ticks)" % manifest.terminal_tick)


func on_save_replay_requested() -> void:
	if _ctx.result_view == null:
		return
	if _ctx.last_manifest == null:
		_ctx.result_view.set_save_status("NOTHING TO SAVE")
		return
	var res := ReplayStore.save_manifest(_ctx.last_manifest)
	if bool(res.get("ok", false)):
		_ctx.result_view.set_save_status("SAVED: " + String(res.get("id", "")))
	else:
		_ctx.result_view.set_save_status("SAVE REJECTED: " + String(res.get("reason", "error")))


func on_reset_pressed() -> void:
	if _ctx.world == null or _ctx.vault_watch or _ctx.lan_committed:
		return
	_ctx.cb_invalidate_execute_press.call()
	_ctx.controller.cancel_gesture()
	_ctx.view3d.camera.cancel_gesture()
	var dropped_kia := false
	if _ctx.result_view != null and bool(_ctx.cb_drop_kia_from_deployment.call()):
		dropped_kia = true
		if _ctx.mission_loadout.size() < 2:
			_ctx.cb_set_status.call("Too few living operatives to redeploy. Reinstate or select a new squad in the roster.")
			ScreenRouter.set_param("map_path", _ctx.map_source)
			ScreenRouter.goto_stage(ScreenRouter.Stage.PREP)
			return
	if _ctx.is_2p() and SimClock.phase == SimClock.Phase.PLANNING and _ctx.result_view == null:
		# Reset just this turn. Do not unlock the peer's plan or restart the clock.
		for id in _ctx.turn_ops(_ctx.pass_play_stage if _ctx.is_pass_play() else _ctx.lan_side()):
			_ctx.cb_clear_route.call(id)
		_ctx.overlay.reset()
		_ctx.cb_rebuild_world.call()
		_ctx.cb_set_active_floor.call(0)
		_ctx.cb_set_status.call("Your routes were cleared.")
		return
	if _ctx.is_pass_play():
		for id in range(_ctx.spawn_cells.size()):
			_ctx.cb_clear_route.call(id)
	_ctx.active_replay_manifest = null
	_ctx.last_manifest = null
	_ctx.replay_events.clear()
	if _ctx.result_view != null:
		var rv := _ctx.result_view
		_ctx.result_view = null
		rv.visible = false
		rv.queue_free()
	_ctx.pending_go_codes.clear()
	_ctx.pending_pass_codes.clear()
	_ctx.selected_node = RoutePlanner.NO_CELL
	_ctx.active_floor = 0
	_ctx.pass_play_stage = 0
	_ctx.p1_commitment = ""
	_ctx.p1_salt = ""
	if _ctx.tap_in != null:
		_ctx.tap_in.release_ai()
	if _ctx.controller != null:
		_ctx.controller.active_floor = 0
		_ctx.controller.map = _ctx.map
	if _ctx.floor_button != null and _ctx.map != null:
		_ctx.floor_button.text = "F1/%d" % _ctx.map.floor_count
	SimClock.reset_to_planning()
	_ctx.cb_rebuild_world.call()
	_ctx.cb_apply_turn_controllability.call()
	_ctx.cb_start_plan_timer.call()
	_ctx.cb_refresh_floor_visuals.call()
	_ctx.cb_set_phase_controls.call(false)
	_ctx.fog.reset_fog()
	_ctx.fog.visible = false
	_ctx.view3d.fog_overlay.visible = false
	_ctx.overlay.reset()
	if _ctx.vfx != null:
		_ctx.vfx.clear()
	_ctx.cb_fit_and_center_camera.call()
	if _ctx.view3d != null and _ctx.view3d.camera != null:
		_ctx.view3d.camera.focus(_ctx.view3d.camera.map_center())
	_ctx.cb_set_status.call(("RESET · Fallen operatives removed. " if dropped_kia else "") + (_ctx.planning_hint() if _ctx.plans.is_empty() else "RESET · Routes kept. " + _ctx.planning_hint()))
