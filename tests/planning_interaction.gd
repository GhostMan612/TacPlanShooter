# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends Node


var failures := 0
var board: PlanningRoot
var taps := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("[PLANNING] FAIL ", label)


func _mount(mode: String) -> void:
	ScreenRouter.set_param("map_path", CampaignScreen.MISSION_PATHS[4])
	ScreenRouter.set_param("two_player_config", {"transport": "pass_play", "mode": mode, "seed": 1337, "plan_timer": 60})
	board = (load("res://scenes/planning.tscn") as PackedScene).instantiate() as PlanningRoot
	add_child(board)
	board.set_physics_process(false)
	if not board.view3d.is_active():
		board._toggle_view3d()
	for frame in range(3):
		await get_tree().process_frame


func _unmount() -> void:
	SimClock.reset_to_planning()
	board.queue_free()
	await get_tree().process_frame


func _run() -> void:
	get_window().size = Vector2i(720, 1604)
	await _mount("pvp")
	for pixels in [Vector2i(720, 1604), Vector2i(720, 1612), Vector2i(486, 864)]:
		get_window().size = pixels
		for frame in range(3):
			await get_tree().process_frame
		_check_layout()
		_check_projection()
	_check_geometry()
	await _check_touches()
	await _check_stairs()
	_check_other_route_tap()
	_check_blind_handoff()
	await _unmount()
	await _mount("coop")
	_check_shared_handoff()
	_check_disconnected_lan()
	await _unmount()
	print("[PLANNING] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(1 if failures > 0 else 0)


func _check_layout() -> void:
	var vp := board.get_viewport_rect()
	var camera := board.view3d.camera
	var rows: Array[Control] = [board._tool_bar, board._status_label, board._seed_label, camera._controls, board.squad_hud, board._hud]
	var edge := 0.0
	for row in rows:
		var box := row.get_global_rect()
		_check(vp.encloses(box) and box.position.y >= edge, "stacked HUD row %s %s at %s" % [row.name, box, vp.size])
		edge = box.end.y
		if not row is HBoxContainer:
			continue
		var end := 0.0
		for item: Control in row.get_children():
			if not item.is_visible_in_tree():
				continue
			var rect := item.get_global_rect()
			_check(box.encloses(rect) and rect.position.x >= end, "control %s %s outside row %s" % [item.name, rect, box])
			end = rect.end.x
	_check(board._status_label.size.y <= 68.0, "status cannot stretch across the map")
	_check(board._view_button.text == "2D" and board._mode_button.text == "TAP", "active view and touch mode are labelled")
	var large_button := UiKit.button("LARGE", Callable(), {"large_touch": true})
	_check(large_button.get_combined_minimum_size().y >= float(ThemeManager.TOUCH_MIN_LARGE), "large-touch buttons meet the large target height")
	large_button.free()


func _check_projection() -> void:
	var cam := board.view3d.camera
	var vp := board.get_viewport_rect()
	var bottom := board.squad_hud.position.y
	var top := cam._controls.get_global_rect().end.y
	var map_rect := Rect2(0.0, top, vp.size.x, bottom - top)
	var last := Vector2i(board.map.width_cells - 1, board.map.height_cells - 1)
	var cells: Array[Vector2i] = [board.spawn_cells[0], Vector2i.ZERO, last, Vector2i(last.x, 0), Vector2i(0, last.y)]
	for tier in [TacticalCamera3D.Tier.MAP, TacticalCamera3D.Tier.TACTICAL]:
		cam.set_tier(tier)
		for yaw in [90.0, 180.0, 270.0, 0.0]:
			cam.target_yaw = yaw
			cam._process(4.0)
			for cell in cells:
				var p := cam.unproject_position(TouchRaycaster3D.cell_center(cell, 0))
				_check(map_rect.has_point(p), "cell %s off screen in tier %d yaw %d at %s" % [cell, tier, yaw, vp.size])
				_check(TouchRaycaster3D.screen_to_cell(cam, p, 0, vp.size) == cell, "camera picks the projected cell")
	cam.target_yaw = 90.0
	cam._process(4.0)
	var start := vp.get_center()
	var drag := start + Vector2(70.0, -35.0)
	var anchor := TouchRaycaster3D.project_to_plane(cam, start, 0.0)
	cam._pan(start, drag)
	cam._apply()
	_check(cam.unproject_position(anchor).distance_to(drag) < 0.5, "rotated pan follows the finger")
	cam.target_yaw = 0.0
	cam.focus(cam.map_center())
	cam._process(4.0)
	cam.enter_close_follow(TouchRaycaster3D.cell_center(Vector2i(3, 3), 0) + Vector3.UP * 0.9, 0.0)
	cam.change_floor(TouchRaycaster3D.FLOOR_RISE)
	_check(cam.follow_active and is_equal_approx(cam._follow_point.y, TouchRaycaster3D.FLOOR_RISE + 0.9), "3D follow survives a stair floor change")
	cam.exit_close_follow()
	cam.change_floor(0.0)
	cam._process(4.0)


func _check_geometry() -> void:
	var view := board.view3d
	var initial := board.world.state_hash()
	for floor_idx in [1, 0]:
		board._set_active_floor(floor_idx)
		var layer: Dictionary = view._floor_meshes[floor_idx]
		var other: Dictionary = view._floor_meshes[1 - floor_idx]
		_check(layer.group.is_visible_in_tree() and not other.group.is_visible_in_tree(), "only the current floor is visible")
		for mesh in ["floor", "walls", "props", "ao"]:
			_check(not other[mesh].is_visible_in_tree(), "hidden floor " + mesh)
		for prop in view.ecosystem._props_by_floor[1 - floor_idx]:
			_check(not prop.is_visible_in_tree(), "room prop on inactive floor")
		_check(board.prop_layer.map.floor_index == floor_idx and board.props.map.floor_index == floor_idx, "both 2D prop layers follow floor")
		var plane := view.fog_overlay.plane
		_check(plane.rotation.is_zero_approx() and is_equal_approx(plane.position.y, floor_idx * TouchRaycaster3D.FLOOR_RISE + 0.05), "fog lies on the selected XZ plane")
		var cell := Vector2i(6, 6)
		var origin := TouchRaycaster3D.cell_center(cell, floor_idx)
		var transform := WorldView3D.cell_transform(cell, floor_idx, 1.15, Vector3(1.5, 2.3, 1.5))
		_check(transform.origin.is_equal_approx(origin + Vector3.UP * 1.15), "mesh scaling preserves translation")
		_check(RoomEcosystem3D.cell_to_world(cell, floor_idx) == origin, "room props use the same cell center")
		var point := view.camera.unproject_position(origin)
		_check(TouchRaycaster3D.screen_to_cell(view.camera, point, floor_idx, board.get_viewport_rect().size) == cell, "upper floor ray picks the intended cell")
		for door in board.world.map_on_floor(floor_idx).door_cells:
			var mesh := layer.group.get_node("Door3D_%d_%d_f%d" % [door.x, door.y, floor_idx]) as MeshInstance3D
			_check((mesh.position - Vector3.UP * mesh.scale.y * 0.5).is_equal_approx(TouchRaycaster3D.cell_center(door, floor_idx)), "door rests in its opening")
	view.apply_lighting_preset(&"ALERT")
	view.sync_from_world(board.world, board._active_floor, board.local_faction_id)
	_check(view.active_lighting == board.map.lighting, "retry clears stale ALERT lighting")
	_check(board.world.state_hash() == initial, "floor inspection leaves the simulation unchanged")
	_check(view._floor_meshes[0].group.has_node("Site_F2_6_6") and view._floor_meshes[0].group.has_node("Site_EX_28_20"), "stairs and exit markers on OP-05")


func _touch(pos: Vector2, down: bool, index: int = 0, cancelled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = down
	event.canceled = cancelled
	get_viewport().push_input(event, true)


func _drag(from: Vector2, to: Vector2, index: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	get_viewport().push_input(event, true)


func _tap_cell(cell: Vector2i) -> void:
	var point := board.view3d.camera.unproject_position(TouchRaycaster3D.cell_center(cell, board._active_floor))
	_touch(point, true)
	_touch(point, false)


func _click(button: Button) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = button.get_global_rect().get_center()
	hover.global_position = hover.position
	get_viewport().push_input(hover, true)
	var hovered := get_viewport().gui_get_hovered_control()
	_check(not button.disabled and hovered == button, "expected %s at %s, hit %s, disabled=%s" % [button.text, hover.position, hovered, button.disabled])
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)


func _reject_gestures() -> void:
	var p := board.get_viewport_rect().get_center()
	var q := p + Vector2(60.0, 20.0)
	var before := taps
	_touch(p, true)
	_drag(p, q)
	_drag(q, p)
	_touch(p, false)
	_touch(p, true)
	_touch(p, false, 0, true)
	_touch(p, true)
	_touch(q, true, 1)
	_touch(q, false, 1)
	_touch(p, false)
	_touch(p, false, 9)
	_check(taps == before, "a returning drag, cancellation, pinch and orphaned release cannot tap the board")


func _check_touches() -> void:
	var cam := board.view3d.camera
	cam.tapped.connect(func(_pos: Vector2) -> void: taps += 1)
	board.controller.cell_tapped.connect(func(_cell: Vector2i) -> void: taps += 1)
	_reject_gestures()
	cam.focus(cam.map_center())
	cam._process(4.0)
	var cell := Vector2i(5, 2)
	_tap_cell(cell)
	_check(taps == 1 and board._has_route_node(0, cell), "one 3D touch creates one route")
	_tap_cell(cell)
	for i in range(3):
		await get_tree().process_frame
	_check(board._node_menu.visible and board._selected_node == cell, "second tap opens the selected waypoint")
	_check(board._node_menu.get_global_rect().end.y < board.squad_hud.position.y, "orders menu stays above squad cards")
	_click(board._aim_button)
	await get_tree().process_frame
	_check(board._aim_button.button_pressed and board._node_menu.size.y < 200.0, "AIM button collapses the menu")
	_tap_cell(cell + Vector2i.DOWN * 3)
	_check(not board._aim_button.button_pressed and board.node_order(0, cell).get("fof", -1) == 90, "aim tap sets a snapped bearing")
	await get_tree().process_frame
	_click(board._alpha_button)
	_check(board.view3d.route_overlay.waits.get(cell) == &"alpha", "wait beacon follows the selected order: %s node=%s" % [board._route_waits, board._selected_node])
	_tap_cell(Vector2i(5, 4))
	_check(board._marks_on_floor(0, 0).get(cell) == "A*" and board._has_route_node(0, Vector2i(5, 4)), "extending a route preserves the existing wait and bearing")
	board._toggle_view3d()
	await get_tree().process_frame
	_reject_gestures()
	var ctrl := board.controller
	var token := ctrl.tokens[0]
	var point := get_viewport().get_canvas_transform() * token.position
	var previous := board._serialize_ops_plans([0])
	_touch(point, true)
	ctrl._process(PlanningController.LONG_PRESS_SEC + 0.01)
	_check(ctrl.mode == PlanningController.Mode.ROUTING, "2D long press enters routing")
	_drag(point, point + Vector2(120.0, 20.0))
	_touch(point + Vector2(50.0, 0.0), true, 1)
	_touch(point, false)
	_touch(point, false, 1)
	_check(ctrl.mode == PlanningController.Mode.OBSERVATION and board._serialize_ops_plans([0]) == previous, "second finger cancels drawing without changing a plan")
	var saved := board.camera.position
	board.camera.set_finger_offset(Vector2(0.0, -72.0))
	board.camera.set_finger_offset(Vector2(0.0, -72.0))
	board.camera.set_finger_offset(Vector2.ZERO)
	_check(board.camera.position.is_equal_approx(saved), "finger offset restores the camera after clamping")
	board.camera.manual_override = false
	board.camera.pan_by(Vector2(12.0, 0.0))
	board._follow_execution_camera()
	_check(board.camera.manual_override, "manual 2D pan is not overridden during execution")
	board.camera.manual_override = false
	board._toggle_view3d()


func _check_stairs() -> void:
	var stairs := Vector2i(6, 6)
	_tap_cell(stairs)
	_check(board._active_floor == 1 and board.controller.active_floor == 1, "tapping stairs selects the destination floor")
	_tap_cell(Vector2i(7, 6))
	_tap_cell(stairs)
	board._on_bravo_pressed()
	board._set_node_order("mode", &"clear")
	_check(board._marks_on_floor(0, 1).get(stairs) == "B*" and board.view3d.route_overlay.waits.get(stairs) == &"bravo", "wait and mode stay on the upper floor")
	board._set_active_floor(0)
	_tap_cell(stairs)
	board._on_delta_pressed()
	_check(board._marks_on_floor(0, 0).get(stairs) == "D" and board.node_order(0, stairs).is_empty(), "same XY supports different orders on two floors")
	board._set_active_floor(1)
	_check(board.node_order(0, stairs).get("mode") == &"clear" and board.view3d.route_overlay.waits.get(stairs) == &"bravo", "lower edits preserve upper orders")
	var before_auto := board._serialize_ops_plans([0])
	_check(board.apply_auto_plan() == 0 and board._serialize_ops_plans([0]) == before_auto, "AUTO on F2 preserves the upstairs plan")
	var received := PeerPlan.decode(board._serialize_ops_plans([0, 1]), [0, 1], board.spawn_cells, board.world.floor_maps)
	_check(not received.is_empty() and received[0].segments.size() == 2 and received[0].waits.size() == 3, "multi-floor plans reconstruct with all waits")
	board._set_active_floor(0)
	await get_tree().process_frame


func _check_other_route_tap() -> void:
	board._on_route_committed(1, [Vector2i(3, 2), Vector2i(3, 4)])
	board.squad_hud.touch_operative(0)
	var before := board._serialize_ops_plans([0])
	_tap_cell(Vector2i(3, 4))
	_check(board._selected_op == 1 and board._selected_node == Vector2i(3, 4), "tapping another operative's node selects that operative")
	_check(board._serialize_ops_plans([0]) == before, "tapping another operative's node does not extend the selected route")


func _check_disconnected_lan() -> void:
	board.two_player_config = {"transport": "lan", "role": "host"}
	board._set_phase_controls(true)
	_check(board._lan_input_blocked() and board._alpha_button.disabled and board._bravo_button.disabled and board._charlie_button.disabled and board._delta_button.disabled, "disconnected LAN disables go-code buttons")
	var pending := board._pending_go_codes.size()
	board._on_alpha_pressed()
	_check(board._pending_go_codes.size() == pending, "disconnected LAN queues no go-code")


func _check_blind_handoff() -> void:
	_check(board._plan_seconds_left == 60 and board._seed_label.text.contains("1:00"), "P1 starts with a minute")
	var ghost := board.run_ghost_preview()
	var private_preview: bool = not ghost.samples.is_empty()
	for sample in ghost.samples:
		for op in sample.ops:
			private_preview = private_preview and op.id < 2
	_check(private_preview, "P1 ghosts show only P1 operatives")
	board._on_route_committed(1, [Vector2i.ZERO])
	board._on_execute_pressed()
	_check(board._pass_play_stage == 0, "blocked route prevents early commitment")
	board._record_execute_press()
	board._plan_deadline_msec = Time.get_ticks_msec() - 1
	board._tick_plan_timer()
	board._on_execute_button_pressed()
	_check(board._pass_play_stage == 1 and SimClock.phase == SimClock.Phase.PLANNING, "held COMMIT release cannot also execute P2")
	_check(board._pass_play_stage == 1 and board.local_faction_id == 1 and not board.plans.has(1) and board.plans.has(0), "P1 expiry holds blocked unit and keeps valid plan")
	_check(board._plan_seconds_left == 60 and board._seed_label.text.contains("P2"), "P2 starts with a fresh countdown")
	_check(not board.controller.tokens[0].visible and not board.controller.route_line(0).visible and board.overlay.ghost_samples.is_empty(), "P1 tokens, routes and preview hidden from P2")
	_check(not board.squad_hud.can_select(0) and board.squad_hud.can_select(2), "P2 owns only its squad")
	var locked := board._serialize_ops_plans([0, 1])
	var deadline := board._plan_deadline_msec
	board._on_route_committed(0, [Vector2i(4, 2)])
	board._on_reset_pressed()
	_check(board._serialize_ops_plans([0, 1]) == locked and deadline == board._plan_deadline_msec, "P2 edits and reset preserve P1 commitment and deadline")
	board._toggle_view3d()
	_check(not board.view3d._actors[0].visible and board.view3d._actors[2].visible and board.view3d.route_overlay.routes.is_empty() and board.view3d.route_overlay.waits.is_empty(), "3D handoff hides P1 actors and orders")
	board._plan_deadline_msec = Time.get_ticks_msec() - 1
	board._tick_plan_timer()
	_check(SimClock.phase == SimClock.Phase.EXECUTION and board.local_faction_id == 0, "empty P2 plan at expiry begins execution")
	board._on_alpha_pressed()
	board._on_execute_pressed()
	board._on_bravo_pressed()
	_check(board.local_faction_id == 1 and not board.squad_hud.can_select(0) and board.squad_hud.can_select(2), "execution switches ownership to P2")
	board._physics_process(SimWorld.DT)
	_check(board.world.go_code_ready(&"alpha", 0) and not board.world.go_code_ready(&"alpha", 1) and board.world.go_code_ready(&"bravo", 1) and not board.world.go_code_ready(&"bravo", 0), "same-tick codes keep the issuing side")
	_check(board.fog._live_origins.size() == 2 and board.fog._live_origins.has(board.world.operatives[2].pos) and not board.fog._live_origins.has(board.world.operatives[0].pos), "fog follows the active faction")
	board._on_reset_pressed()
	_check(board._pass_play_stage == 0 and board.local_faction_id == 0 and board.plans.is_empty() and board._plan_deadline_msec > 0, "restart clears both private plans and restarts P1")


func _check_shared_handoff() -> void:
	_check(board._plan_deadline_msec == 0, "co-op has no blind planning timer")
	board._on_route_committed(0, [Vector2i(5, 2)])
	board._on_route_node_tapped(board.spawn_cells[0])
	board._on_alpha_pressed()
	board._on_execute_pressed()
	_check(board.local_faction_id == 0 and not board.squad_hud.can_select(0) and board.squad_hud.can_select(2), "P2 can plan for Green and Gold")
	_check(board.view3d.route_overlay.routes.has(0) and board.view3d.route_overlay.waits.get(board.spawn_cells[0]) == &"alpha", "co-op P2 can see P1's plan")
	board._on_reset_pressed()
	_check(board.plans.has(0) and board._pass_play_stage == 1, "co-op P2 reset preserves P1")
	board._on_execute_pressed()
	board._on_alpha_pressed()
	board._physics_process(SimWorld.DT)
	_check(board.world.go_code_ready(&"alpha") and board.squad_hud.can_select(0) and board.squad_hud.can_select(2), "co-op execution shares the device and go-codes")
