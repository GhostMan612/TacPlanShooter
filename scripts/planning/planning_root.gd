# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PlanningRoot
extends Node2D


const OPERATIVE_COUNT := PlanningContext.OPERATIVE_COUNT
const NODE_BUTTON_PX := PlanningContext.NODE_BUTTON_PX
const GREYBOX_SOURCE := PlanningContext.GREYBOX_SOURCE
const ROUTE_HINT := PlanningContext.ROUTE_HINT

var _ctx: PlanningContext = PlanningContext.new()
var _bootstrapper: MissionBootstrapper = null
var _authoring: RouteAuthoringController = null
var _hud_presenter: PlanningHudPresenter = null
var _mp: MultiplayerMatchCoordinator = null
var _replay: ReplayPlaybackController = null

# Typed property aliases backed directly by _ctx so existing screens and test
# harnesses inspect or mutate the single source of truth with zero drift.
var map: GreyboxMap:
	get: return _ctx.map
	set(v): _ctx.map = v
var map_source: String:
	get: return _ctx.map_source
	set(v): _ctx.map_source = v
var world: SimWorld:
	get: return _ctx.world
	set(v): _ctx.world = v
var renderer: MapRenderer:
	get: return _ctx.renderer
	set(v): _ctx.renderer = v
var prop_layer: PropLayer:
	get: return _ctx.prop_layer
	set(v): _ctx.prop_layer = v
var props: PropsPlacement:
	get: return _ctx.props
	set(v): _ctx.props = v
var fog: FogLayer:
	get: return _ctx.fog
	set(v): _ctx.fog = v
var overlay: TacticalOverlay:
	get: return _ctx.overlay
	set(v): _ctx.overlay = v
var vfx: TacticalVfx:
	get: return _ctx.vfx
	set(v): _ctx.vfx = v
var camera: MissionCamera:
	get: return _ctx.camera
	set(v): _ctx.camera = v
var view3d: WorldView3D:
	get: return _ctx.view3d
	set(v): _ctx.view3d = v
var controller: PlanningController:
	get: return _ctx.controller
	set(v): _ctx.controller = v
var fof_gizmo: FofConeGizmo:
	get: return _ctx.fof_gizmo
	set(v): _ctx.fof_gizmo = v
var squad_hud: SquadHud:
	get: return _ctx.squad_hud
	set(v): _ctx.squad_hud = v
var loupe: PipLoupe:
	get: return _ctx.loupe
	set(v): _ctx.loupe = v
var radial_menu: RadialMenu:
	get: return _ctx.radial_menu
	set(v): _ctx.radial_menu = v
var tutorial: TutorialOverlay:
	get: return _ctx.tutorial
	set(v): _ctx.tutorial = v
var tap_in: TapInController:
	get: return _ctx.tap_in
	set(v): _ctx.tap_in = v
var lockstep: LockstepSession:
	get: return _ctx.lockstep
	set(v): _ctx.lockstep = v
var squads: SquadConfig:
	get: return _ctx.squads
	set(v): _ctx.squads = v
var local_faction_id: int:
	get: return _ctx.local_faction_id
	set(v): _ctx.local_faction_id = v
var mission_loadout: Array:
	get: return _ctx.mission_loadout
	set(v): _ctx.mission_loadout = v
var two_player_config: Dictionary:
	get: return _ctx.two_player_config
	set(v): _ctx.two_player_config = v
var spawn_cells: Array[Vector2i]:
	get: return _ctx.spawn_cells
	set(v): _ctx.spawn_cells = v
var plans: Dictionary:
	get: return _ctx.plans
	set(v): _ctx.plans = v
var route_cells: Dictionary:
	get: return _ctx.route_cells
	set(v): _ctx.route_cells = v
var _floor_segments: Dictionary:
	get: return _ctx.floor_segments
	set(v): _ctx.floor_segments = v
var _route_waits: Dictionary:
	get: return _ctx.route_waits
	set(v): _ctx.route_waits = v
var _route_orders: Dictionary:
	get: return _ctx.route_orders
	set(v): _ctx.route_orders = v
var _invalid_routes: Dictionary:
	get: return _ctx.invalid_routes
	set(v): _ctx.invalid_routes = v
var _selected_op: int:
	get: return _ctx.selected_op
	set(v): _ctx.selected_op = v
var _selected_node: Vector2i:
	get: return _ctx.selected_node
	set(v): _ctx.selected_node = v
var _active_floor: int:
	get: return _ctx.active_floor
	set(v): _ctx.active_floor = v
var _mission_seed: int:
	get: return _ctx.mission_seed
	set(v): _ctx.mission_seed = v
var _lan_committed: bool:
	get: return _ctx.lan_committed
	set(v): _ctx.lan_committed = v
var _pass_play_stage: int:
	get: return _ctx.pass_play_stage
	set(v): _ctx.pass_play_stage = v
var _p1_commitment: String:
	get: return _ctx.p1_commitment
	set(v): _ctx.p1_commitment = v
var _plan_deadline_msec: int:
	get: return _ctx.plan_deadline_msec
	set(v): _ctx.plan_deadline_msec = v
var _plan_seconds_left: int:
	get: return _ctx.plan_seconds_left
	set(v): _ctx.plan_seconds_left = v
var _pending_go_codes: Array[StringName]:
	get: return _ctx.pending_go_codes
	set(v): _ctx.pending_go_codes = v
var _last_manifest: ReplayManifest:
	get: return _ctx.last_manifest
	set(v): _ctx.last_manifest = v
var _result_view: AarScreen:
	get: return _ctx.result_view
	set(v): _ctx.result_view = v
var _tool_bar: HBoxContainer:
	get: return _ctx.tool_bar
	set(v): _ctx.tool_bar = v
var _hud: HBoxContainer:
	get: return _ctx.hud
	set(v): _ctx.hud = v
var _node_menu: PanelContainer:
	get: return _ctx.node_menu
	set(v): _ctx.node_menu = v
var _aim_button: Button:
	get: return _ctx.aim_button
	set(v): _ctx.aim_button = v
var _mode_button: Button:
	get: return _ctx.mode_button
	set(v): _ctx.mode_button = v
var _view_button: Button:
	get: return _ctx.view_button
	set(v): _ctx.view_button = v
var _execute_button: Button:
	get: return _ctx.execute_button
	set(v): _ctx.execute_button = v
var _reset_button: Button:
	get: return _ctx.reset_button
	set(v): _ctx.reset_button = v
var _alpha_button: Button:
	get: return _ctx.alpha_button
	set(v): _ctx.alpha_button = v
var _bravo_button: Button:
	get: return _ctx.bravo_button
	set(v): _ctx.bravo_button = v
var _charlie_button: Button:
	get: return _ctx.charlie_button
	set(v): _ctx.charlie_button = v
var _delta_button: Button:
	get: return _ctx.delta_button
	set(v): _ctx.delta_button = v
var _status_label: Label:
	get: return _ctx.status_label
	set(v): _ctx.status_label = v
var _seed_label: Label:
	get: return _ctx.seed_label
	set(v): _ctx.seed_label = v


func _init() -> void:
	_ctx.root_node = self
	_bootstrapper = MissionBootstrapper.new(_ctx)
	_authoring = RouteAuthoringController.new(_ctx)
	_hud_presenter = PlanningHudPresenter.new(_ctx)
	_mp = MultiplayerMatchCoordinator.new(_ctx)
	_replay = ReplayPlaybackController.new(_ctx)
	_bind_context_callbacks()


func _bind_context_callbacks() -> void:
	_ctx.cb_set_status = _hud_presenter.set_status
	_ctx.cb_rebuild_world = _bootstrapper.rebuild_world
	_ctx.cb_refresh_floor_visuals = _refresh_floor_visuals
	_ctx.cb_set_active_floor = _set_active_floor
	_ctx.cb_set_phase_controls = _hud_presenter.set_phase_controls
	_ctx.cb_refresh_seed_label = _hud_presenter.refresh_seed_label
	_ctx.cb_refresh_command_points = _hud_presenter.refresh_command_points
	_ctx.cb_refresh_node_menu = _authoring.refresh_node_menu
	_ctx.cb_refresh_routes_3d = _authoring.refresh_routes_3d
	_ctx.cb_sync_tokens = _sync_tokens
	_ctx.cb_update_fog = _update_fog
	_ctx.cb_follow_camera = _follow_execution_camera
	_ctx.cb_fit_and_center_camera = _fit_and_center_camera
	_ctx.cb_begin_execution = _mp.begin_execution
	_ctx.cb_on_execute_pressed = _mp.on_execute_pressed
	_ctx.cb_on_execute_button_pressed = _mp.on_execute_button_pressed
	_ctx.cb_record_execute_press = _mp.record_execute_press
	_ctx.cb_invalidate_execute_press = _mp.invalidate_execute_press
	_ctx.cb_on_reset_pressed = _replay.on_reset_pressed
	_ctx.cb_go_back = _go_back
	_ctx.cb_toggle_view3d = _hud_presenter.toggle_view3d
	_ctx.cb_toggle_input_mode = _hud_presenter.toggle_input_mode
	_ctx.cb_cycle_floor = _cycle_floor
	_ctx.cb_cycle_landmark = _authoring.cycle_landmark
	_ctx.cb_apply_auto_plan = _authoring.apply_auto_plan
	_ctx.cb_run_ghost_preview = _authoring.run_ghost_preview
	_ctx.cb_select_go_code = _mp.select_go_code
	_ctx.cb_assign_wait_go_code = _authoring.assign_wait_go_code
	_ctx.cb_on_operative_selected = _authoring.on_operative_selected
	_ctx.cb_apply_turn_controllability = _mp.apply_turn_controllability
	_ctx.cb_clear_route = _authoring.clear_route
	_ctx.cb_drop_kia_from_deployment = _bootstrapper.drop_kia_from_deployment
	_ctx.cb_start_plan_timer = _mp.start_plan_timer
	_ctx.cb_maybe_aar = _replay.maybe_aar
	_ctx.cb_start_replay = _replay.start_replay
	_ctx.cb_resolve_mission_seed = _bootstrapper.resolve_mission_seed
	_ctx.cb_configure_tokens = _bootstrapper.configure_tokens
	_ctx.cb_haptic = _hud_presenter.haptic
	_ctx.cb_set_node_order = _authoring.set_node_order
	_ctx.cb_toggle_aim = _authoring.toggle_aim
	_ctx.cb_clear_node = _authoring.clear_node
	_ctx.cb_dismiss_node_menu = _authoring.dismiss_node_menu
	_ctx.cb_planning_floor_for_op = _authoring.planning_floor_for_op
	_ctx.cb_planning_cell_for_op = _authoring.planning_cell_for_op
	_ctx.cb_refresh_floor_routes_2d = _authoring.refresh_floor_routes_2d


func _ready() -> void:
	# PF-K (P-m15): cache autoload lookups once for the hot tick path.
	_ctx.event_bus = get_node_or_null("/root/EventBus")
	_ctx.tactical_audio = get_node_or_null("/root/TacticalAudio")
	var phase_name := "PLANNING" if SimClock.phase == SimClock.Phase.PLANNING else "EXECUTION"
	var method: String = ProjectSettings.get_setting("rendering/renderer/rendering_method")
	print("[TacPlan] boot OK phase=%s fps_cap=%d renderer=%s ticks_per_sec=%d" % [phase_name, Engine.max_fps, method, Engine.physics_ticks_per_second])
	_ctx.world = SimWorld.new()
	_bootstrapper.ingest_incoming_replay()
	if not _ctx.vault_watch:
		_ctx.map = _bootstrapper.load_selected_map()
	_bootstrapper.load_mission_targets()
	_bootstrapper.apply_theme()
	_bootstrapper.mount_world_layers()
	_bootstrapper.mount_camera_and_views(_authoring.on_route_committed, _authoring.on_route_node_tapped, _authoring.on_execution_cell_tapped, _on_view_tapped, _authoring.on_bearing_selected, _hud_presenter.on_tutorial_closed)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_hud_presenter.setup_hud()
	_mp.apply_turn_controllability()
	_hud_presenter.set_phase_controls(false)
	if _ctx.tutorial != null and _ctx.tutorial.active and _ctx.status_label != null:
		_ctx.status_label.visible = false
	if _ctx.view3d != null and not _ctx.view3d.is_active() and DisplayServer.get_name() != "headless":
		_hud_presenter.toggle_view3d()
	# PF-F (P-M7; D8 + D11): live PSO warmup inside the active 3D camera frustum.
	if _ctx.view3d != null:
		var warmup := ShaderWarmup.new()
		warmup.name = "ShaderWarmup"
		add_child(warmup)
		await warmup.run(_ctx.view3d, _ctx.fog)
	_bootstrapper.mount_debug_hud()
	_mp.start_plan_timer()
	if _ctx.is_2p():
		_hud_presenter.set_status(_ctx.planning_hint())
	if _ctx.vault_watch:
		_replay.start_replay(_ctx.active_replay_manifest)
	print("[TacPlan] planning map=%s size=%dx%d floors=%d" % [_ctx.map_source, _ctx.map.width_cells, _ctx.map.height_cells, _ctx.map.floor_count])


func _physics_process(_delta: float) -> void:
	if _mp.poll_lan_frame():
		return
	if _ctx.plan_deadline_msec > 0 and SimClock.phase == SimClock.Phase.PLANNING and _ctx.result_view == null:
		_mp.tick_plan_timer()
	if _ctx.radial_menu != null and Input.is_action_just_pressed(&"ui_right"):
		_ctx.radial_menu.open_at(Vector2(get_viewport_rect().size.x / 2.0, get_viewport_rect().size.y / 2.0))
	if _ctx.world != null and SimClock.phase == SimClock.Phase.EXECUTION:
		_follow_execution_camera()
		var live_lan := _ctx.is_lan() and _ctx.active_replay_manifest == null
		var ready_to_step := not live_lan or SimClock.is_hitstopped() or _ctx.lockstep.ready_for_tick(_ctx.world, _ctx.pending_go_codes)
		if ready_to_step and SimClock.try_advance_tick():
			if _ctx.active_replay_manifest != null:
				_replay.step_replay_events()
			elif live_lan:
				_ctx.lockstep.process_tick(_ctx.world)
			else:
				if _ctx.tap_in != null:
					_ctx.tap_in.apply_pending()
				for code in _ctx.pending_go_codes:
					_ctx.world.schedule_go_code(code)
				_ctx.pending_go_codes.clear()
				for event in _ctx.pending_pass_codes:
					_ctx.world.schedule_go_code(event.code, event.faction_id)
				_ctx.pending_pass_codes.clear()
			var journal_start := _ctx.world.journal.size()
			_ctx.world.step()
			_update_fog()
			_replay.emit_audio_events(journal_start)
			for i in range(journal_start, _ctx.world.journal.size()):
				var ev_name := String(_ctx.world.journal[i].get("ev", ""))
				if ev_name == "breach_opened":
					_ctx.renderer.refresh()
					SimClock.trigger_hitstop(_ctx.tactical_constants.breach_hitstop_ticks)
				elif ev_name == "flash_stun":
					SimClock.trigger_hitstop(_ctx.tactical_constants.flashbang_hitstop_ticks)
				elif ev_name == "kia" and _ctx.view3d != null and _ctx.view3d.vfx != null:
					_ctx.view3d.vfx.impact(0.3)
			_sync_tokens()
			_hud_presenter.refresh_command_points()
			if _ctx.squad_hud != null:
				_ctx.squad_hud.refresh(_ctx.world)
			for op in _ctx.world.operatives:
				if not op.is_alive() or op.faction_id != 0:
					continue
				var cell := GridUtil.cell_of(op.pos)
				var location := Vector3i(cell.x, cell.y, op.floor_idx)
				if _ctx.checkpoints.has(location):
					_ctx.reached_checkpoints[location] = true
			if _ctx.active_replay_manifest == null:
				_replay.maybe_aar()
			else:
				_replay.check_replay_completion()
	if _ctx.view3d != null and _ctx.view3d.is_active():
		_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, _ctx.local_faction_id)


func _follow_execution_camera(engage: bool = false) -> void: _hud_presenter.follow_execution_camera(engage)
func _fit_camera_to_screen() -> void: _hud_presenter.fit_camera_to_screen()
func _center_camera_if_short(map_px: Vector2) -> void: _hud_presenter.center_camera_if_short(map_px)
func _fit_and_center_camera() -> void: _hud_presenter.fit_and_center_camera()
func _on_viewport_resized() -> void: _hud_presenter.on_viewport_resized()
func _sync_tokens() -> void: _hud_presenter.sync_tokens()
func _update_fog() -> void: _hud_presenter.update_fog()
func _set_active_floor(fl: int) -> void: _hud_presenter.set_active_floor(fl)
func _refresh_floor_visuals() -> void: _hud_presenter.refresh_floor_visuals()


func _cycle_floor() -> void:
	if _ctx.map != null and _ctx.map.floor_count > 1:
		_set_active_floor((_ctx.active_floor + 1) % _ctx.map.floor_count)


func _go_back() -> void:
	if _ctx.lockstep != null and _ctx.lockstep.session_active:
		_ctx.lockstep.close_session()
	if SimClock.phase == SimClock.Phase.EXECUTION:
		SimClock.reset_to_planning()
	var target := int(ScreenRouter.get_param("return_stage", int(ScreenRouter.Stage.TITLE)))
	ScreenRouter.goto_stage(target)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if UiKit.is_back_event(event):
		if _ctx.view3d != null and _ctx.view3d.is_active():
			_ctx.view3d.release_tap_in()
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if _ctx.result_view != null or not (event is InputEventJoypadButton):
		return
	var jb := event as InputEventJoypadButton
	if not jb.pressed:
		return
	match GamepadMapper.map_button(jb.button_index):
		&"cycle_landmark_next": _authoring.cycle_landmark(1)
		&"cycle_landmark_prev": _authoring.cycle_landmark(-1)
		&"cycle_floor": _cycle_floor()
		&"toggle_view3d": _hud_presenter.toggle_view3d()
		&"execute_plan": _mp.on_execute_pressed()
		&"issue_alpha": _mp.select_go_code(&"alpha")


func _on_view_tapped(screen_pos: Vector2) -> void:
	if _ctx.result_view != null or _ctx.active_replay_manifest != null or not _ctx.view3d.is_active():
		return
	var cell := TouchRaycaster3D.screen_to_cell(_ctx.view3d.camera, screen_pos, _ctx.active_floor, get_viewport_rect().size)
	if SimClock.phase == SimClock.Phase.EXECUTION:
		_authoring.on_execution_cell_tapped(cell)
	else:
		_authoring.on_route_node_tapped(cell)


# Thin 1-line delegation facade preserving the exact PlanningRoot API for scenes & harnesses.
func _toggle_view3d() -> void: _hud_presenter.toggle_view3d()
func _toggle_input_mode() -> void: _hud_presenter.toggle_input_mode()
func _on_yaw_ccw() -> void:
	if _ctx.view3d != null and _ctx.view3d.is_active(): _ctx.view3d.snap_yaw(-1)
func _on_yaw_cw() -> void:
	if _ctx.view3d != null and _ctx.view3d.is_active(): _ctx.view3d.snap_yaw(1)
func _on_pitch_cycle() -> void:
	if _ctx.view3d != null and _ctx.view3d.is_active(): _ctx.view3d.cycle_pitch()
func cycle_landmark(step: int = 1) -> Dictionary: return _authoring.cycle_landmark(step)
func run_ghost_preview() -> Dictionary: return _authoring.run_ghost_preview()
func apply_auto_plan() -> int: return _authoring.apply_auto_plan()
func node_order(op_id: int, cell: Vector2i) -> Dictionary: return _authoring.node_order(op_id, cell)
func node_summary(op_id: int, cell: Vector2i) -> String: return _authoring.node_summary(op_id, cell)
func scrub_replay_to_tick(target_tick: int) -> void: _replay.scrub_replay_to_tick(target_tick)
func _rebuild_world() -> void: _bootstrapper.rebuild_world()
func _deployed_kia_names() -> Array[String]: return _bootstrapper.deployed_kia_names()
func _clear_route(op_id: int) -> void: _authoring.clear_route(op_id)
func _marks_on_floor(op_id: int, floor_idx: int) -> Dictionary: return _authoring.marks_on_floor(op_id, floor_idx)
func _has_route_node(op_id: int, cell: Vector2i) -> bool: return _authoring.has_route_node(op_id, cell)
func _on_route_committed(op_id: int, waypoints: Array[Vector2i], extend: bool = false) -> void: _authoring.on_route_committed(op_id, waypoints, extend)
func _on_operative_selected(op_id: int) -> void: _authoring.on_operative_selected(op_id)
func _on_execution_cell_tapped(cell: Vector2i) -> void: _authoring.on_execution_cell_tapped(cell)
func _on_route_node_tapped(cell: Vector2i) -> void: _authoring.on_route_node_tapped(cell)
func _set_node_order(key: String, value: Variant) -> void: _authoring.set_node_order(key, value)
func _clear_node() -> void: _authoring.clear_node()
func _set_phase_controls(executing: bool) -> void: _hud_presenter.set_phase_controls(executing)
func _record_execute_press() -> void: _mp.record_execute_press()
func _on_execute_button_pressed() -> void: _mp.on_execute_button_pressed()
func _on_execute_pressed(expired: bool = false) -> void: _mp.on_execute_pressed(expired)
func _begin_execution() -> void: _mp.begin_execution()
func _tick_plan_timer() -> void: _mp.tick_plan_timer()
func _lan_input_blocked() -> bool: return _ctx.lan_input_blocked()
func _lan_side() -> int: return _ctx.lan_side()
func _turn_ops(player_idx: int) -> Array[int]: return _ctx.turn_ops(player_idx)
func _serialize_ops_plans(op_ids: Array[int]) -> String: return _mp.serialize_ops_plans(op_ids)
func _sync_shared_routes() -> void: _mp.sync_shared_routes()
func _on_alpha_pressed() -> void: _mp.select_go_code(&"alpha")
func _on_bravo_pressed() -> void: _mp.select_go_code(&"bravo")
func _on_charlie_pressed() -> void: _mp.select_go_code(&"charlie")
func _on_delta_pressed() -> void: _mp.select_go_code(&"delta")
func _on_reset_pressed() -> void: _replay.on_reset_pressed()
func _maybe_aar() -> void: _replay.maybe_aar()
func _update_deployed_profiles(ps: ProgressionSave, pool: int, s_rank: bool) -> int: return _replay.update_deployed_profiles(ps, pool, s_rank)
func _show_result(complete: bool, reason: String, alive: int, halted: bool = false, replay_verified: bool = false) -> void: _replay.show_result(complete, reason, alive, halted, replay_verified)
static func spawn_cells_for(m: GreyboxMap, greybox: bool, count: int) -> Array[Vector2i]: return MissionBootstrapper.spawn_cells_for(m, greybox, count)
