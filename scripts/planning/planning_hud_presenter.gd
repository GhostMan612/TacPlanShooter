# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PlanningHudPresenter
extends RefCounted


var _ctx: PlanningContext = null


func _init(ctx: PlanningContext = null) -> void:
	_ctx = ctx


func setup_hud() -> void:
	var settings := ThemeManager.load_settings()
	_ctx.hud_canvas = CanvasLayer.new()
	_ctx.root_node.add_child(_ctx.hud_canvas)
	_ctx.loupe = PipLoupe.new()
	_ctx.hud_canvas.add_child(_ctx.loupe)
	if _ctx.controller != null:
		_ctx.controller.loupe = _ctx.loupe
	_ctx.radial_menu = RadialMenu.new()
	_ctx.radial_menu.go_code_selected.connect(_ctx.cb_select_go_code)
	_ctx.hud_canvas.add_child(_ctx.radial_menu)
	_ctx.tool_bar = HBoxContainer.new()
	_ctx.tool_bar.name = "PlanningTools"
	_ctx.tool_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.hud_canvas.add_child(_ctx.tool_bar)
	_ctx.menu_button = UiKit.button("< MENU", _ctx.cb_go_back, settings)
	_ctx.mode_button = UiKit.button("DRAW", _ctx.cb_toggle_input_mode, settings)
	_ctx.floor_button = UiKit.button("F1/%d" % _ctx.map.floor_count, _ctx.cb_cycle_floor, settings)
	_ctx.floor_button.visible = _ctx.map.floor_count > 1
	_ctx.auto_button = UiKit.button("AUTO", _ctx.cb_apply_auto_plan, settings)
	_ctx.auto_button.name = "AutoPlanButton"
	_ctx.ghost_button = UiKit.button("GHOST", _ctx.cb_run_ghost_preview, settings)
	_ctx.ghost_button.name = "GhostPreviewButton"
	_ctx.landmark_button = UiKit.button("LM", _ctx.cb_cycle_landmark.bind(1), settings)
	_ctx.landmark_button.name = "LandmarkButton"
	for b in [_ctx.menu_button, _ctx.mode_button, _ctx.floor_button, _ctx.auto_button, _ctx.ghost_button, _ctx.landmark_button]:
		b.add_theme_font_size_override("font_size", 24)
		_ctx.tool_bar.add_child(b)
	_ctx.cpu_label = Label.new()
	_ctx.cpu_label.name = "TopBarCP"
	_ctx.cpu_label.custom_minimum_size.x = 144.0
	_ctx.cpu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ctx.cpu_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.cpu_label.add_theme_color_override("font_color", Color(0.3, 0.9, 0.6))
	_ctx.cpu_label.add_theme_font_size_override("font_size", 22)
	_ctx.tool_bar.add_child(_ctx.cpu_label)
	_ctx.view_bar = null
	_ctx.hud = HBoxContainer.new()
	_ctx.hud.name = "ActionBar"
	_ctx.hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.hud.add_theme_constant_override("separation", 6)
	_ctx.hud_canvas.add_child(_ctx.hud)
	_ctx.execute_button = UiKit.button("EXECUTE", _ctx.cb_on_execute_button_pressed, settings)
	_ctx.execute_button.button_down.connect(_ctx.cb_record_execute_press)
	_ctx.alpha_button = UiKit.button("ALPHA", _ctx.cb_select_go_code.bind(&"alpha"), settings)
	_ctx.bravo_button = UiKit.button("BRAVO", _ctx.cb_select_go_code.bind(&"bravo"), settings)
	_ctx.charlie_button = UiKit.button("CHARLIE", _ctx.cb_select_go_code.bind(&"charlie"), settings)
	_ctx.delta_button = UiKit.button("DELTA", _ctx.cb_select_go_code.bind(&"delta"), settings)
	_ctx.reset_button = UiKit.button("RESET", _ctx.cb_on_reset_pressed, settings)
	_ctx.view_button = UiKit.button("2D", _ctx.cb_toggle_view3d, settings)
	_ctx.view_button.name = "ViewModeButton"
	_ctx.view_button.size_flags_stretch_ratio = 0.7
	_ctx.execute_button.size_flags_stretch_ratio = 1.6
	_ctx.reset_button.size_flags_stretch_ratio = 1.1
	var code_colors := [Color(1.0, 0.72, 0.12), Color(0.25, 0.9, 0.45), Color(0.2, 0.75, 1.0), Color(1.0, 0.48, 0.22)]
	for i in range(4):
		var cb: Button = [_ctx.alpha_button, _ctx.bravo_button, _ctx.charlie_button, _ctx.delta_button][i]
		cb.add_theme_color_override("font_color", code_colors[i])
		cb.add_theme_color_override("font_disabled_color", code_colors[i] * 0.85)
	for b in [_ctx.execute_button, _ctx.alpha_button, _ctx.bravo_button, _ctx.charlie_button, _ctx.delta_button, _ctx.reset_button, _ctx.view_button]:
		b.add_theme_font_size_override("font_size", 22)
		b.clip_text = false
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_ctx.hud.add_child(b)
	_ctx.status_label = Label.new()
	_ctx.status_label.name = "Status"
	_ctx.status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ctx.status_label.max_lines_visible = 2
	_ctx.status_label.clip_text = true
	_ctx.status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ctx.status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.status_label.add_theme_font_size_override("font_size", 23)
	_ctx.status_label.text = _ctx.planning_hint()
	_ctx.hud_canvas.add_child(_ctx.status_label)
	# PR-C (M9): the mission seed, shown so a run can be reproduced.
	_ctx.seed_label = Label.new()
	_ctx.seed_label.name = "Seed"
	_ctx.seed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ctx.seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx.seed_label.add_theme_font_size_override("font_size", 20)
	_ctx.hud_canvas.add_child(_ctx.seed_label)
	refresh_seed_label()
	build_node_menu(settings)
	set_phase_controls(false)
	_ctx.squad_hud = SquadHud.new()
	_ctx.squad_hud.squads = _ctx.squads
	_ctx.squad_hud.show_points = false
	_ctx.squad_hud.operative_selected.connect(_ctx.cb_on_operative_selected)
	_ctx.hud_canvas.add_child(_ctx.squad_hud)
	_ctx.squad_hud.apply_palette(_ctx.tm.palette())
	_ctx.squad_hud.refresh(_ctx.world)
	var hud_theme := ThemeManager.build_theme(_ctx.tm.palette(), bool(settings.get("large_touch", false)), true)
	for c in [_ctx.tool_bar, _ctx.hud, _ctx.squad_hud, _ctx.status_label, _ctx.seed_label, _ctx.node_menu]:
		(c as Control).theme = hud_theme
	_ctx.cb_configure_tokens.call(_ctx.tm.palette())
	place_hud()


func build_node_menu(settings: Dictionary) -> void:
	_ctx.node_menu = PanelContainer.new()
	_ctx.node_menu.name = "NodeMenu"
	_ctx.node_menu.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_ctx.node_menu.add_child(col)
	var rows := [
		["STANCE", "stance", [["CAUTIOUS", &"cautious"], ["NORMAL", &"normal"], ["BLITZ", &"blitz"]]],
		["MODE", "mode", [["CLEAR", &"clear"], ["ENGAGE", &"engage"], ["ADVANCE", &"advance"], ["ESCORT", &"escort"]]],
		["ACTION", "action", [["FLASH", AgentCommand.ActionKind.FLASHBANG], ["FRAG", AgentCommand.ActionKind.FRAG], ["GAS", AgentCommand.ActionKind.TEAR_GAS], ["LOCKPICK", AgentCommand.ActionKind.LOCKPICK], ["CAM", AgentCommand.ActionKind.UNDERDOOR_CAM], ["SMOKE", AgentCommand.ActionKind.SMOKE]]],
		["FACE", "fof", [["N", 270], ["E", 0], ["S", 90], ["W", 180], ["FREE", -1]]],
	]
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var title := Label.new()
		title.text = String(row[0])
		title.custom_minimum_size = Vector2(88, 0)
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 18)
		line.add_child(title)
		for opt in row[2]:
			var b := UiKit.button(String(opt[0]), _ctx.cb_set_node_order.bind(String(row[1]), opt[1]), settings)
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(0, PlanningContext.NODE_BUTTON_PX)
			b.add_theme_font_size_override("font_size", 18)
			b.clip_text = true
			b.name = "Node_%s_%s" % [String(row[1]), String(opt[0])]
			_ctx.node_buttons[b.name] = [String(row[1]), opt[1], b]
			line.add_child(b)
		col.add_child(line)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	_ctx.aim_button = UiKit.button("AIM", _ctx.cb_toggle_aim, settings)
	_ctx.aim_button.name = "Node_aim"
	_ctx.aim_button.toggle_mode = true
	_ctx.aim_button.custom_minimum_size = Vector2(0, PlanningContext.NODE_BUTTON_PX)
	_ctx.aim_button.add_theme_font_size_override("font_size", 18)
	bottom_row.add_child(_ctx.aim_button)
	var clear_btn := UiKit.button("CLEAR NODE", _ctx.cb_clear_node, settings)
	clear_btn.name = "Node_clear"
	clear_btn.custom_minimum_size = Vector2(0, PlanningContext.NODE_BUTTON_PX)
	clear_btn.add_theme_font_size_override("font_size", 18)
	clear_btn.clip_text = true
	bottom_row.add_child(clear_btn)
	var done_btn := UiKit.button("DONE", _ctx.cb_dismiss_node_menu, settings)
	done_btn.name = "Node_done"
	done_btn.custom_minimum_size = Vector2(0, PlanningContext.NODE_BUTTON_PX)
	done_btn.add_theme_font_size_override("font_size", 18)
	done_btn.clip_text = true
	bottom_row.add_child(done_btn)
	col.add_child(bottom_row)
	_ctx.hud_canvas.add_child(_ctx.node_menu)
	_ctx.node_menu.minimum_size_changed.connect(place_node_menu)


func place_hud() -> void:
	if _ctx.hud == null:
		return
	var vp: Vector2 = _ctx.viewport_size()
	var safe := UiKit.safe_area_margins(vp)
	var top_inset := float(safe.get("top", 0.0))
	var bottom_inset := float(safe.get("bottom", 0.0))
	var margin := 8.0 + float(safe.left)
	var top_h := _ctx.menu_button.custom_minimum_size.y
	var top_y := 6.0 + top_inset
	var info_y := top_y + top_h + 6.0
	var dock_h := top_h + 24.0 + bottom_inset
	var row_w := vp.x - margin - 8.0 - float(safe.right)
	_ctx.tool_bar.position = Vector2(margin, top_y)
	_ctx.tool_bar.size = Vector2(row_w, top_h)
	_ctx.hud.position = Vector2(margin, vp.y - dock_h)
	_ctx.hud.size = Vector2(row_w, top_h)
	refresh_command_points()
	_ctx.status_label.position = Vector2(margin, info_y)
	_ctx.status_label.size = Vector2(row_w, 68.0)
	_ctx.status_label.visible = _ctx.result_view == null and (_ctx.tutorial == null or not _ctx.tutorial.active)
	_ctx.seed_label.position = Vector2(margin, info_y + 68.0)
	_ctx.seed_label.size = Vector2(row_w, 30.0)
	_ctx.seed_label.visible = _ctx.status_label.visible
	if _ctx.tutorial != null:
		_ctx.tutorial.place(Rect2(margin, info_y, row_w, 98.0))
	_ctx.view3d.camera.place_controls(Rect2(margin, info_y + 104.0, row_w, top_h * 0.75))
	if _ctx.squad_hud != null:
		_ctx.squad_hud.place(Rect2(margin, vp.y - dock_h - SquadHud.HEIGHT_PX - 8.0, row_w, SquadHud.HEIGHT_PX))
		place_node_menu()


func place_node_menu() -> void:
	if _ctx.squad_hud == null or _ctx.node_menu == null:
		return
	_ctx.node_menu.size = Vector2(_ctx.squad_hud.size.x, _ctx.node_menu.get_combined_minimum_size().y)
	_ctx.node_menu.position = _ctx.squad_hud.position - Vector2(0.0, _ctx.node_menu.size.y + 8.0)


func set_phase_controls(executing: bool) -> void:
	var result_visible := _ctx.result_view != null
	var replaying := _ctx.active_replay_manifest != null
	var waiting := _ctx.lan_committed and not executing
	_ctx.tool_bar.visible = not result_visible
	if _ctx.reset_button != null:
		_ctx.reset_button.disabled = _ctx.vault_watch or _ctx.lan_committed
	if not executing and _ctx.view3d != null and _ctx.view3d.is_active():
		_ctx.view3d.release_follow()
	if _ctx.menu_button != null:
		_ctx.menu_button.visible = not result_visible
	if _ctx.status_label != null:
		_ctx.status_label.visible = not result_visible and (_ctx.tutorial == null or not _ctx.tutorial.active)
	if _ctx.seed_label != null:
		_ctx.seed_label.visible = not result_visible and (_ctx.tutorial == null or not _ctx.tutorial.active)
	if _ctx.hud != null:
		_ctx.hud.visible = not result_visible
	if _ctx.squad_hud != null:
		_ctx.squad_hud.visible = not result_visible
		var selectable: Array[int] = []
		if executing and _ctx.is_pass_play() and _ctx.is_pvp():
			selectable = _ctx.turn_ops(_ctx.local_faction_id)
		elif _ctx.is_lan() or (_ctx.is_pass_play() and not executing):
			selectable = _ctx.turn_ops(_ctx.lan_side() if _ctx.is_lan() else _ctx.pass_play_stage)
		_ctx.squad_hud.set_selectable(selectable, not (result_visible or waiting or replaying))
	refresh_command_points()
	if _ctx.execute_button != null:
		_ctx.execute_button.disabled = executing or result_visible or waiting
		if _ctx.is_pass_play() and _ctx.is_pvp() and executing and not replaying:
			_ctx.execute_button.text = "TO P%d" % (2 - _ctx.local_faction_id)
			_ctx.execute_button.disabled = result_visible
		elif _ctx.is_pass_play() and not executing:
			_ctx.execute_button.text = "COMMIT P1" if _ctx.pass_play_stage == 0 else "EXEC P2"
		else:
			_ctx.execute_button.text = "EXECUTE"
	if _ctx.mode_button != null:
		_ctx.mode_button.visible = not result_visible
		_ctx.mode_button.disabled = result_visible or replaying or waiting
		if executing:
			_ctx.mode_button.text = "REL AI"
		elif _ctx.controller != null:
			_ctx.mode_button.text = "TAP" if _ctx.controller.tap_to_cell_mode or _ctx.view3d.is_active() else "DRAW"
	if _ctx.floor_button != null:
		_ctx.floor_button.visible = (_ctx.map != null and _ctx.map.floor_count > 1) and not result_visible
	if _ctx.auto_button != null:
		_ctx.auto_button.visible = not executing and not result_visible and not waiting
	if _ctx.ghost_button != null:
		_ctx.ghost_button.visible = not executing and not result_visible and not waiting
	if _ctx.landmark_button != null:
		_ctx.landmark_button.visible = not result_visible
	if _ctx.view_bar != null:
		_ctx.view_bar.visible = not result_visible
	if _ctx.view_button != null:
		_ctx.view_button.visible = not result_visible
		_ctx.view_button.disabled = result_visible
		_ctx.view_button.text = "2D" if _ctx.view3d.is_active() else "2.5D"
	var code_buttons: Array[Button] = [_ctx.alpha_button, _ctx.bravo_button, _ctx.charlie_button, _ctx.delta_button]
	for i in range(code_buttons.size()):
		var b: Button = code_buttons[i]
		if b != null:
			b.disabled = replaying or result_visible or _ctx.lan_input_blocked() or (not executing and _ctx.selected_node == RoutePlanner.NO_CELL)
			var names: Array[String] = ["ALPHA", "BRAVO", "CHARLIE", "DELTA"]
			b.text = names[i]
	if _ctx.controller != null:
		_ctx.controller.routing_enabled = not executing and not result_visible and not waiting and not _ctx.view3d.is_active()
	if _ctx.view3d != null and _ctx.view3d.camera != null:
		_ctx.view3d.camera._hud.visible = _ctx.view3d.is_active() and not result_visible
	_ctx.cb_refresh_node_menu.call()


func refresh_seed_label() -> void:
	if _ctx.seed_label != null:
		_ctx.seed_label.text = "MISSION SEED %d" % _ctx.mission_seed
		if _ctx.plan_deadline_msec > 0:
			_ctx.seed_label.text = "P%d · PLAN %d:%02d   ·   %s" % [_ctx.local_faction_id + 1, _ctx.plan_seconds_left / 60, _ctx.plan_seconds_left % 60, _ctx.seed_label.text]


func refresh_command_points() -> void:
	if _ctx.cpu_label != null and _ctx.world != null:
		_ctx.cpu_label.text = "CP %d/%d" % [_ctx.world.tapin_points_for(_ctx.selected_op), SimConstants.TAPIN_COMMAND_POINTS_MAX]
		var cooldown := maxi(_ctx.world.tapin_cooldown_for(_ctx.selected_op), int(_ctx.world.tapin_unit_cooldowns.get(_ctx.selected_op, 0)))
		if _ctx.world.has_suspended_plan(_ctx.selected_op):
			var left := int(_ctx.world.tapin_bursts[_ctx.selected_op])
			_ctx.cpu_label.text += "\nHANDOFF" if _ctx.world.tapin_handoff_remaining(_ctx.selected_op) > 0 else "\nLIVE %.1fs" % (left * SimWorld.DT)
		elif cooldown > 0:
			_ctx.cpu_label.text += "\nCD %.1fs" % (cooldown * SimWorld.DT)


func set_status(msg: String) -> void:
	if _ctx.status_label != null:
		_ctx.status_label.text = msg
		_ctx.status_label.visible = _ctx.tutorial == null or not _ctx.tutorial.active


func on_tutorial_closed() -> void:
	if _ctx.status_label != null:
		_ctx.status_label.visible = true
	if _ctx.seed_label != null:
		_ctx.seed_label.visible = true


func toggle_view3d() -> void:
	if _ctx.tutorial != null:
		_ctx.tutorial.notify_camera()
	if _ctx.result_view != null or _ctx.view3d == null:
		return
	var enable: bool = not _ctx.view3d.is_active()
	_ctx.view3d.set_active(enable, _ctx.local_faction_id)
	for n in [_ctx.renderer, _ctx.prop_layer, _ctx.props, _ctx.overlay, _ctx.vfx]:
		if n != null:
			n.visible = not enable
	if _ctx.controller != null:
		_ctx.controller.cancel_gesture()
		_ctx.controller.set_process_unhandled_input(not enable)
		for i in range(_ctx.spawn_cells.size()):
			var line := _ctx.controller.route_line(i)
			if line != null:
				line.visible = not enable and _ctx.plan_visible(i)
	var executing := SimClock.phase == SimClock.Phase.EXECUTION
	if executing:
		_ctx.cb_update_fog.call()
		_ctx.cb_follow_camera.call(true)
	_ctx.cb_sync_tokens.call()
	set_phase_controls(executing)
	set_status("2.5D · Tap cells to extend a route." if enable and not executing else ("2.5D VIEW" if enable else "CLASSIC BLUEPRINT VIEW"))


func toggle_input_mode() -> void:
	if _ctx.active_replay_manifest != null:
		return
	if SimClock.phase == SimClock.Phase.EXECUTION:
		if _ctx.world != null and _ctx.tap_in != null:
			var rel_id := _ctx.tap_in.op_id if _ctx.tap_in.op_id >= 0 else _ctx.selected_op
			if _ctx.tap_in.request_release(rel_id):
				set_status("Returning to the planned route.")
			else:
				set_status("Select an operative with an active Tap-In.")
		return
	if _ctx.controller == null or _ctx.lan_committed:
		return
	if _ctx.view3d != null and _ctx.view3d.is_active():
		toggle_view3d()
		_ctx.controller.tap_to_cell_mode = false
	else:
		_ctx.controller.tap_to_cell_mode = not _ctx.controller.tap_to_cell_mode
	if _ctx.mode_button != null:
		_ctx.mode_button.text = "TAP" if _ctx.controller.tap_to_cell_mode else "DRAW"
	if _ctx.selected_op < 0:
		_ctx.selected_op = 0
		if _ctx.squad_hud != null:
			_ctx.squad_hud.touch_operative(0)
	set_status("TAP mode: tap a cell to path there." if _ctx.controller.tap_to_cell_mode else _ctx.planning_hint())


func haptic() -> void:
	if not OS.has_feature("mobile"):
		return
	var settings := ThemeManager.load_settings()
	if bool(settings.get("haptics_enabled", true)):
		Input.vibrate_handheld(16)


func follow_execution_camera(engage: bool = false) -> void:
	if _ctx.camera == null or _ctx.world == null:
		return
	var active: SimOperative = null
	for o in _ctx.world.operatives:
		if o.faction_id == _ctx.local_faction_id and o.is_alive() and o.floor_idx == _ctx.active_floor:
			if active != null and o.id != _ctx.selected_op:
				continue
			active = o
			if o.id == _ctx.selected_op:
				break
	if active == null:
		return
	var density := clampf(float(_ctx.world.operatives.size()) / 6.0, 0.0, 1.0)
	if engage or not _ctx.camera.manual_override:
		_ctx.camera.follow_world(GridUtil.cell_center_px(GridUtil.cell_of(active.pos)), density)
	if _ctx.view3d != null and _ctx.view3d.is_active() and (engage or _ctx.view3d.camera.follow_active):
		_ctx.view3d.follow_actor(active)


func fit_camera_to_screen() -> void:
	if _ctx.camera == null or _ctx.map == null:
		return
	var map_px_x := float(_ctx.map.width_cells * SimConstants.GRID_CELL_SIZE_PX)
	var vp_x := _ctx.viewport_size().x
	_ctx.camera.apply_uniform_zoom(vp_x / map_px_x)
	_ctx.camera.position = Vector2(map_px_x * 0.5 - 20.0 / maxf(_ctx.camera.zoom.x, 0.01), _ctx.camera.position.y)
	_ctx.camera.clamp_to_limits()


func center_camera_if_short(map_px: Vector2) -> void:
	if _ctx.camera == null:
		return
	var vp_sz := _ctx.viewport_size()
	var world_h: float = vp_sz.y / maxf(_ctx.camera.zoom.x, 0.01)
	if map_px.y + 96.0 < world_h:
		var pad_y: int = int(ceil((world_h - map_px.y) * 0.5)) + 64
		_ctx.camera.limit_left = -72
		_ctx.camera.limit_right = int(map_px.x) + 72
		_ctx.camera.limit_top = -pad_y
		_ctx.camera.limit_bottom = int(map_px.y) + pad_y
		_ctx.camera.position = map_px * 0.5
		_ctx.camera.clamp_to_limits()


func fit_and_center_camera() -> void:
	if _ctx.camera == null or _ctx.map == null:
		return
	var map_px := Vector2(_ctx.map.width_cells, _ctx.map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX)
	_ctx.camera.configure_for_map(map_px, _ctx.viewport_size())
	fit_camera_to_screen()
	center_camera_if_short(map_px)


func on_viewport_resized() -> void:
	var vp := _ctx.viewport_size()
	if _ctx.camera != null:
		_ctx.camera.set_viewport_size(vp)
		if _ctx.map != null:
			center_camera_if_short(Vector2(_ctx.map.width_cells, _ctx.map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX))
	if _ctx.view3d != null:
		_ctx.view3d.on_resize(vp)
	place_hud()


func sync_tokens() -> void:
	if _ctx.world == null or _ctx.controller == null:
		return
	for token in _ctx.controller.tokens:
		var actor := _ctx.world._find_operative_by_id(token.op_id)
		# Hostile contacts are drawn by TacticalOverlay only, never as squad tokens.
		if actor == null or actor.faction_id != _ctx.local_faction_id or (_ctx.view3d != null and _ctx.view3d.is_active()):
			token.visible = false
			continue
		if SimClock.phase == SimClock.Phase.PLANNING and _ctx.result_view == null:
			var seg_floor := int(_ctx.cb_planning_floor_for_op.call(token.op_id))
			var seg_pos: Vector2i = _ctx.cb_planning_cell_for_op.call(token.op_id, seg_floor)
			token.visible = seg_floor == _ctx.active_floor
			token.position = GridUtil.cell_center_px(seg_pos)
			continue
		token.visible = actor.floor_idx == _ctx.active_floor
		token.sync_from(actor, actor.pos * float(SimConstants.GRID_CELL_SIZE_PX))


func update_fog() -> void:
	if _ctx.fog == null or _ctx.world == null or _ctx.world.map == null:
		return
	_ctx.fog.visible = _ctx.view3d == null or not _ctx.view3d.is_active()
	if _ctx.view3d != null:
		_ctx.view3d.fog_overlay.visible = true
	_ctx.fog.update_visibility(_ctx.world, _ctx.local_faction_id, _ctx.active_floor)
	_ctx.overlay.update_contacts(_ctx.world, _ctx.fog.live_polygons_cells(), _ctx.active_floor)


func set_active_floor(fl: int) -> void:
	if _ctx.map == null:
		return
	_ctx.controller.cancel_gesture()
	_ctx.view3d.camera.cancel_gesture()
	_ctx.active_floor = clampi(fl, 0, maxi(_ctx.map.floor_count - 1, 0))
	_ctx.selected_node = RoutePlanner.NO_CELL
	if _ctx.controller != null:
		_ctx.controller.active_floor = _ctx.active_floor
		_ctx.controller.map = _ctx.world.map_on_floor(_ctx.active_floor) if _ctx.world != null else _ctx.map.slice_map(_ctx.active_floor)
	if _ctx.floor_button != null:
		_ctx.floor_button.text = "F%d/%d" % [_ctx.active_floor + 1, _ctx.map.floor_count]
	refresh_floor_visuals()
	if SimClock.phase == SimClock.Phase.PLANNING:
		set_phase_controls(false)
	else:
		update_fog()
		_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, _ctx.local_faction_id)


func refresh_floor_visuals() -> void:
	if _ctx.world == null:
		return
	if _ctx.view3d != null:
		_ctx.view3d.set_active_floor(_ctx.active_floor)
		_ctx.cb_refresh_routes_3d.call()
	if _ctx.renderer != null:
		_ctx.renderer.setup(_ctx.world.map_on_floor(_ctx.active_floor))
	if _ctx.prop_layer != null and _ctx.prop_layer.map.floor_index != _ctx.active_floor:
		_ctx.prop_layer.setup(_ctx.world.map_on_floor(_ctx.active_floor))
	if _ctx.props != null:
		_ctx.props.map = _ctx.world.map_on_floor(_ctx.active_floor)
		_ctx.props.rebuild()
	_ctx.cb_refresh_floor_routes_2d.call()
	_ctx.overlay.view_floor = _ctx.active_floor
	sync_tokens()
	if _ctx.vfx != null:
		_ctx.vfx.clear()
