# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MultiplayerMatchCoordinator
extends RefCounted


var _ctx: PlanningContext = null


func _init(ctx: PlanningContext = null) -> void:
	_ctx = ctx


func poll_lan_frame() -> bool:
	if not _ctx.is_lan() or _ctx.active_replay_manifest != null or _ctx.result_view != null:
		return false
	_ctx.lockstep.poll()
	if _ctx.lockstep.sync_error != "":
		_ctx.cb_set_status.call(_ctx.lockstep.sync_error)
		_ctx.cb_set_phase_controls.call(SimClock.phase == SimClock.Phase.EXECUTION)
		return true
	if _ctx.lockstep.finishing():
		if _ctx.lockstep.result_confirmed:
			_ctx.cb_maybe_aar.call()
		return true
	if SimClock.phase == SimClock.Phase.PLANNING and not _ctx.is_pvp():
		sync_shared_routes()
	try_start_lan()
	if _ctx.lockstep.sync_error != "":
		_ctx.cb_set_status.call(_ctx.lockstep.sync_error)
	return false


func start_plan_timer() -> void:
	_ctx.plan_deadline_msec = 0
	_ctx.plan_seconds_left = 0
	if _ctx.is_pvp() and _ctx.active_replay_manifest == null:
		_ctx.plan_seconds_left = int(_ctx.two_player_config.get("plan_timer", 90))
		_ctx.plan_deadline_msec = Time.get_ticks_msec() + _ctx.plan_seconds_left * 1000
		if _ctx.is_lan():
			_ctx.lockstep.set_commit_deadline(_ctx.plan_deadline_msec)
	_ctx.cb_refresh_seed_label.call()


func tick_plan_timer() -> void:
	var seconds := maxi(0, ceili(float(_ctx.plan_deadline_msec - Time.get_ticks_msec()) / 1000.0))
	if seconds != _ctx.plan_seconds_left:
		_ctx.plan_seconds_left = seconds
		_ctx.cb_refresh_seed_label.call()
	if seconds > 0:
		return
	_ctx.plan_deadline_msec = 0
	# A bad route must not strand either player after the countdown ends.
	var held: Array[int] = []
	if _ctx.is_lan():
		lan_plan(held)
	for id in _ctx.turn_ops(_ctx.lan_side() if _ctx.is_lan() else _ctx.pass_play_stage):
		if _ctx.invalid_routes.has(id) or held.has(id):
			_ctx.cb_clear_route.call(id)
	_ctx.cb_rebuild_world.call()
	_ctx.cb_refresh_floor_visuals.call()
	on_execute_pressed(true)


func record_execute_press() -> void:
	_ctx.execute_press_seen_generation = _ctx.execute_press_generation


func on_execute_button_pressed() -> void:
	if _ctx.execute_press_seen_generation != _ctx.execute_press_generation:
		return
	_ctx.execute_press_seen_generation = -1
	on_execute_pressed()


func invalidate_execute_press() -> void:
	_ctx.execute_press_generation += 1


func on_execute_pressed(expired: bool = false) -> void:
	if _ctx.world == null or _ctx.result_view != null:
		return
	if _ctx.is_pass_play() and _ctx.is_pvp() and SimClock.phase == SimClock.Phase.EXECUTION and _ctx.active_replay_manifest == null:
		set_pass_play_view(1 - _ctx.local_faction_id)
		return
	if SimClock.phase != SimClock.Phase.PLANNING or _ctx.lan_committed:
		return
	if not _ctx.invalid_routes.is_empty():
		_ctx.cb_set_status.call("Redraw the blocked routes before executing.")
		return
	if _ctx.is_pass_play() and _ctx.pass_play_stage == 0:
		var p1_ops := _ctx.turn_ops(0)
		var p1_routed := 0
		for op_id in p1_ops:
			if _ctx.route_cells.has(op_id) and not (_ctx.route_cells[op_id] as Array).is_empty():
				p1_routed += 1
		if p1_routed == 0 and not expired and not _ctx.is_pvp():
			_ctx.cb_set_status.call("P1: Draw at least one route before COMMIT P1.")
			return
		_ctx.p1_salt = CommitReveal.new_salt()
		_ctx.p1_commitment = CommitReveal.new().commit(serialize_ops_plans(p1_ops), _ctx.p1_salt)
		_ctx.pass_play_stage = 1
		invalidate_execute_press()
		_ctx.selected_node = RoutePlanner.NO_CELL
		_ctx.controller.cancel_gesture()
		_ctx.view3d.camera.cancel_gesture()
		_ctx.overlay.reset()
		apply_turn_controllability()
		_ctx.cb_set_active_floor.call(0)
		start_plan_timer()
		_ctx.cb_set_phase_controls.call(false)
		_ctx.cb_set_status.call("Hand device to P2. " + _ctx.planning_hint())
		return
	var routed := 0
	for cells in _ctx.route_cells.values():
		if not cells.is_empty():
			routed += 1
	if _ctx.is_pass_play() and _ctx.pass_play_stage == 1:
		var valid_commit := CommitReveal.new().verify(serialize_ops_plans(_ctx.turn_ops(0)), _ctx.p1_salt, _ctx.p1_commitment)
		if not valid_commit:
			_ctx.cb_set_status.call("Commit-Reveal signature mismatch.")
			return
	elif routed == 0 and not expired and not _ctx.is_2p():
		_ctx.cb_set_status.call(_ctx.planning_hint())
		return
	if _ctx.is_lan():
		if not _ctx.lockstep.handshake_verified or not _ctx.lockstep.is_peer_connected() or _ctx.lockstep.sync_error != "":
			_ctx.cb_set_status.call("No verified LAN peer. Return to the lobby.")
			return
		var held: Array[int] = []
		var text := lan_plan(held)
		if not held.is_empty():
			_ctx.cb_set_status.call("Plan cannot be sent. Shorten or redraw the routes.")
			return
		if not _ctx.is_pvp() and _ctx.preview_dirty:
			sync_shared_routes()
		if not _ctx.lockstep.submit_plan(text):
			_ctx.cb_set_status.call("Plan not sent. Check the LAN connection.")
			return
		_ctx.lan_committed = true
		_ctx.plan_deadline_msec = 0
		_ctx.cb_refresh_seed_label.call()
		_ctx.controller.cancel_gesture()
		_ctx.view3d.camera.cancel_gesture()
		_ctx.selected_node = RoutePlanner.NO_CELL
		_ctx.cb_set_phase_controls.call(false)
		_ctx.cb_set_status.call("Plan locked. Waiting for the other player.")
		try_start_lan()
		return
	begin_execution()


func begin_execution() -> void:
	invalidate_execute_press()
	_ctx.plan_deadline_msec = 0
	_ctx.cb_refresh_seed_label.call()
	_ctx.controller.cancel_gesture()
	_ctx.view3d.camera.cancel_gesture()
	_ctx.overlay.reset()
	_ctx.initial_snapshot = MissionSnapshot.capture(_ctx.world)
	_ctx.pending_go_codes.clear()
	_ctx.pending_pass_codes.clear()
	# PR-J (M7): plan committed — execution starts here for solo, pass-play
	# (after commit-reveal verify) and LAN alike. Drives the
	# AdaptiveBgm plan-commit -> stealth-ingress transition.
	var eb: Node = _ctx.event_bus
	if eb == null and _ctx.root_node != null:
		eb = _ctx.root_node.get_node_or_null("/root/EventBus")
	if eb != null:
		eb.plan_committed.emit()
	SimClock.start_execution()
	if _ctx.tutorial != null:
		_ctx.tutorial.notify_execution()
	if _ctx.is_pass_play():
		_ctx.controller.controllable_ops.clear()
		if _ctx.is_pvp():
			set_pass_play_view(0)
	_ctx.cb_set_phase_controls.call(true)
	_ctx.cb_sync_tokens.call()
	_ctx.cb_update_fog.call()
	_ctx.cb_follow_camera.call(true)
	_ctx.cb_set_status.call("EXECUTING · Tap a card and a cell for Tap-In (1 CP). REL AI resumes the plan.")


func select_go_code(code: StringName) -> void:
	if _ctx.lan_input_blocked():
		_ctx.cb_set_status.call(_ctx.lockstep.sync_error if _ctx.lockstep != null and _ctx.lockstep.sync_error != "" else "LAN disconnected. Return to the lobby.")
		_ctx.cb_set_phase_controls.call(SimClock.phase == SimClock.Phase.EXECUTION)
		return
	if _ctx.active_replay_manifest != null or (_ctx.lan_committed and SimClock.phase == SimClock.Phase.PLANNING):
		return
	if _ctx.tutorial != null:
		_ctx.tutorial.notify_gocode()
	_ctx.cb_haptic.call()
	if _ctx.world == null or _ctx.result_view != null:
		return
	if SimClock.phase == SimClock.Phase.EXECUTION:
		if _ctx.is_pass_play() and _ctx.is_pvp():
			var event := {"code": code, "faction_id": _ctx.local_faction_id}
			if not _ctx.pending_pass_codes.has(event):
				_ctx.pending_pass_codes.append(event)
		elif not _ctx.pending_go_codes.has(code):
			_ctx.pending_go_codes.append(code)
		_ctx.cb_set_status.call("GO-CODE " + String(code).to_upper() + " sent")
	elif _ctx.selected_node != RoutePlanner.NO_CELL:
		_ctx.cb_assign_wait_go_code.call(code)


func apply_turn_controllability() -> void:
	if _ctx.controller == null:
		return
	_ctx.controller.controllable_ops.clear()
	if not _ctx.is_2p() or SimClock.phase == SimClock.Phase.EXECUTION:
		_ctx.local_faction_id = 0
		if _ctx.squad_hud != null:
			_ctx.squad_hud.active_faction_id = 0
			_ctx.squad_hud.refresh(_ctx.world)
		if _ctx.overlay != null:
			_ctx.overlay.local_faction_id = 0
		return
	var p_idx := _ctx.pass_play_stage if _ctx.is_pass_play() else _ctx.lan_side()
	var allowed := _ctx.turn_ops(p_idx)
	for op_id in allowed:
		_ctx.controller.controllable_ops[op_id] = true
	if _ctx.is_pvp():
		_ctx.local_faction_id = p_idx
	if _ctx.squad_hud != null:
		_ctx.squad_hud.active_faction_id = _ctx.local_faction_id
		_ctx.squad_hud.refresh(_ctx.world)
		if not allowed.is_empty():
			_ctx.squad_hud.selected_op = allowed[0]
			_ctx.selected_op = allowed[0]
	if _ctx.overlay != null:
		_ctx.overlay.local_faction_id = _ctx.local_faction_id
	for i in range(_ctx.spawn_cells.size()):
		var line := _ctx.controller.route_line(i)
		if line != null:
			line.visible = _ctx.plan_visible(i) and not _ctx.view3d.is_active()
	_ctx.cb_sync_tokens.call()
	_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, _ctx.local_faction_id)


func set_pass_play_view(side: int) -> void:
	invalidate_execute_press()
	_ctx.local_faction_id = side
	_ctx.selected_op = _ctx.turn_ops(side)[0]
	_ctx.selected_node = RoutePlanner.NO_CELL
	_ctx.tap_in.op_id = _ctx.selected_op
	_ctx.squad_hud.active_faction_id = side
	_ctx.squad_hud.selected_op = _ctx.selected_op
	_ctx.squad_hud.refresh(_ctx.world)
	_ctx.overlay.local_faction_id = side
	_ctx.overlay.reset()
	_ctx.fog.reset_fog()
	_ctx.controller.cancel_gesture()
	_ctx.view3d.camera.cancel_gesture()
	_ctx.cb_set_phase_controls.call(true)
	_ctx.cb_set_active_floor.call(_ctx.world.operatives[_ctx.selected_op].floor_idx)
	_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, side)
	_ctx.cb_set_status.call("P%d · Your squad controls Tap-In and go-codes." % (side + 1))


func serialize_ops_plans(op_ids: Array[int]) -> String:
	var dump := {}
	for op_id in op_ids:
		var arr := []
		for cmd in _ctx.plans.get(op_id, []):
			arr.append((cmd as AgentCommand).to_dict())
		dump[str(op_id)] = arr
	return JSON.stringify(dump)


func lan_plan(held: Array[int]) -> String:
	# Apply the receiver's checks before sharing a preview or auto-committing.
	# An empty route explicitly replaces the peer's last preview of that unit.
	var ids := _ctx.turn_ops(_ctx.lan_side())
	var routes := {}
	for id in ids:
		var one: Array[int] = [id]
		var key := str(id)
		routes[key] = []
		if not _ctx.invalid_routes.has(id) and _ctx.plans.get(id, []).size() <= PeerPlan.MAX_COMMANDS:
			var text := serialize_ops_plans(one)
			if not PeerPlan.decode(text, one, _ctx.spawn_cells, _ctx.world.floor_maps).is_empty():
				for command: AgentCommand in _ctx.plans.get(id, []):
					routes[key].append(command.to_dict())
				continue
		held.append(id)
	var packet := JSON.stringify(routes)
	if not LockstepSession._valid_plan_size(packet):
		var longest := ids[0]
		for id in ids:
			if routes[str(id)].size() > routes[str(longest)].size():
				longest = id
		held.append(longest)
		routes[str(longest)] = []
		packet = JSON.stringify(routes)
	return packet


func decode_peer_plans(text: String) -> Dictionary:
	return PeerPlan.decode(text, _ctx.turn_ops(1 - _ctx.lan_side()), _ctx.spawn_cells, _ctx.world.floor_maps)


func install_peer_plans(received: Dictionary) -> void:
	for id in received:
		var route: Dictionary = received[id]
		_ctx.plans[id] = route.commands
		if not _ctx.is_pvp():
			_ctx.route_cells[id] = route.cells
			_ctx.route_waits[id] = route.waits
			_ctx.route_orders[id] = route.orders
			if _ctx.map.floor_count > 1:
				_ctx.floor_segments[id] = route.segments
	if not _ctx.is_pvp():
		_ctx.overlay.set_ghost_preview({})
		_ctx.cb_refresh_floor_visuals.call()


func sync_shared_routes() -> void:
	if _ctx.is_pvp() or not _ctx.is_lan():
		return
	if _ctx.preview_dirty and not _ctx.lan_committed:
		var held: Array[int] = []
		var text := lan_plan(held)
		if _ctx.lockstep.share_preview(text):
			_ctx.preview_dirty = false
			if not held.is_empty():
				_ctx.cb_set_status.call("Only valid routes shared. Shorten or redraw blocked routes.")
	if not _ctx.lockstep.peer_preview.is_empty():
		var received := decode_peer_plans(_ctx.lockstep.peer_preview)
		_ctx.lockstep.peer_preview = ""
		if received.is_empty():
			_ctx.lockstep.sync_error = "Invalid shared route. Return to the lobby."
			return
		install_peer_plans(received)


func try_start_lan() -> void:
	if not _ctx.lan_committed or SimClock.phase != SimClock.Phase.PLANNING or _ctx.lockstep.sync_error != "":
		return
	if not _ctx.lockstep.handshake_verified or _ctx.lockstep.verified_peer_plan.is_empty():
		return
	var received := decode_peer_plans(_ctx.lockstep.verified_peer_plan)
	if received.is_empty():
		_ctx.lockstep.sync_error = "Invalid peer plan. Return to the lobby."
		return
	install_peer_plans(received)
	_ctx.cb_rebuild_world.call()
	begin_execution()
