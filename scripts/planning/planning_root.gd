# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PlanningRoot
extends Node2D

var map: GreyboxMap = null
var renderer: MapRenderer = null
var props: PropsPlacement = null
var squad_hud: SquadHud = null
var _tm: ThemeManager = null
var radial_menu: RadialMenu = null
var loupe: PipLoupe = null
var prop_layer: PropLayer = null
var camera: MissionCamera = null
var view3d: WorldView3D = null
var fof_gizmo: FofConeGizmo = null
var tutorial: TutorialOverlay = null
var controller: PlanningController = null
var world: SimWorld = null
var fog: FogLayer = null
var overlay: TacticalOverlay = null
var vfx: TacticalVfx = null
# PF-K (P-m15): autoload lookups cached once in _ready() instead of on
# every granted tick in _emit_audio_events (EventBus + TacticalAudio).
# Autoloads are in the tree before the main scene loads, so the cache is
# valid from _ready on; a null cache keeps the existing null-guarded
# behaviour in _emit_audio_events.
var _event_bus: Node = null
var _tactical_audio: Node = null
var prep_flow: MissionPrepFlow = null
var tap_in: TapInController = null
var lockstep: LockstepSession = null
var local_faction_id: int = 0
var mission_loadout: Array = []
var two_player_config: Dictionary = {}
# PR-C (M9): the mission seed. Resolved once per PlanningRoot instance in
# _resolve_mission_seed() — a 2P config seed (host/client agreement), an
# explicit "mission_seed" router param (replay/verification hook), or a
# fresh random seed otherwise — and then frozen: _rebuild_world() never
# re-rolls it, so rebuilds, retries, ghost previews, and replays all run
# the same dice. Shown in the HUD seed label and the AAR.
var _mission_seed: int = 0
var _seed_label: Label = null
var _lan_committed := false
var _tactical_constants := TacticalConstants.new()
var _pass_play_stage: int = 0
var _plan_deadline_msec := 0
var _plan_seconds_left := 0
var _preview_dirty := false
var _p1_salt := ""
var _p1_commitment: String = ""
var _execute_press_generation := 0
var _execute_press_seen_generation := -1
var _initial_snapshot: MissionSnapshot = null
var _last_manifest: ReplayManifest = null
var _active_replay_manifest: ReplayManifest = null
var _replay_events: Array[Dictionary] = []
var _replay_cursor := 0
var _vault_watch := false
var mission_difficulty: int = int(SimConstants.Difficulty.VETERAN)
var _landmark_idx: int = -1

const OPERATIVE_COUNT := 2
const NODE_BUTTON_PX := 96
const GREYBOX_SOURCE := "greybox_default"

const ROUTE_HINT := "Hold unit & draw, or switch to TAP mode."

var squads := SquadConfig.new()
var spawn_cells: Array[Vector2i] = []
var plans := {}
var route_cells := {}
var _floor_segments := {}
var _route_waits := {}
var _route_orders := {}
var _node_menu: PanelContainer = null
var _aim_button: Button
var _tool_bar: HBoxContainer
var _node_buttons: Dictionary = {}
var _invalid_routes := {}
var _selected_op := -1
var _selected_node := RoutePlanner.NO_CELL
var _active_floor := 0
var _checkpoints: Array[Vector3i] = []
var _exits: Array[Vector3i] = []
var _reached_checkpoints := {}
var _result_view: AarScreen = null
var _pending_go_codes: Array[StringName] = []
var _pending_pass_codes: Array[Dictionary] = []
var _status_label: Label = null
var _cpu_label: Label = null
var map_source := ""
var _hud: HBoxContainer = null
var _menu_button: Button = null
var _mode_button: Button = null
var _floor_button: Button = null
var _auto_button: Button = null
var _ghost_button: Button = null
var _landmark_button: Button = null
var _execute_button: Button = null
var _alpha_button: Button = null
var _bravo_button: Button = null
var _charlie_button: Button = null
var _delta_button: Button = null
var _reset_button: Button = null
var _hud_canvas: CanvasLayer = null
var _view_bar: VBoxContainer = null
var _view_button: Button = null
var _yaw_ccw_button: Button = null
var _yaw_cw_button: Button = null
var _pitch_button: Button = null
var _scan_mode: bool = false


func _ready() -> void:
	# PF-K (P-m15): cache the autoload lookups once; _emit_audio_events
	# runs on every granted tick and did two get_node_or_null calls per tick.
	_event_bus = get_node_or_null("/root/EventBus")
	_tactical_audio = get_node_or_null("/root/TacticalAudio")
	var phase_name := "PLANNING" if SimClock.phase == SimClock.Phase.PLANNING else "EXECUTION"
	var method: String = ProjectSettings.get_setting("rendering/renderer/rendering_method")
	print("[TacPlan] boot OK phase=%s fps_cap=%d renderer=%s ticks_per_sec=%d" % [
		phase_name,
		Engine.max_fps,
		method,
		Engine.physics_ticks_per_second,
	])
	world = SimWorld.new()
	var incoming: Variant = ScreenRouter.get_param("replay_manifest", null)
	ScreenRouter.clear_param("replay_manifest")
	if incoming is Dictionary:
		var recorded := ReplayManifest.from_dict(incoming)
		if recorded.integrity_ok() and ReplayManifest.validate(recorded.to_dict()).is_empty():
			_vault_watch = true
			_active_replay_manifest = recorded
			world.restore_from_data(recorded.initial_snapshot)
			map = world.map
			map_source = recorded.map_id
			_mission_seed = world.rng_seed_value
			mission_difficulty = world.difficulty
			if world.squad_config != null:
				squads = world.squad_config
			for actor in world.operatives:
				spawn_cells.append(GridUtil.cell_of(actor.pos))
	if not _vault_watch:
		map = _load_selected_map()
	_load_mission_targets()
	_apply_theme()
	renderer = MapRenderer.new()
	renderer.apply_palette(_tm.palette())
	renderer.apply_theme(ThemeRegistry.for_id(map.tileset_theme))
	renderer.setup(map)
	renderer.enable_hd_tiles()
	prop_layer = PropLayer.new()
	prop_layer.setup(map)
	prop_layer.z_index = 1
	y_sort_enabled = true
	renderer.z_index = 0
	add_child(renderer)
	add_child(prop_layer)
	props = PropsPlacement.new()
	props.z_index = 1
	props.setup(map)
	add_child(props)
	fog = FogLayer.new()
	fog.setup(map)
	fog.apply_palette(_tm.palette())
	add_child(fog)
	fog.visible = false
	overlay = TacticalOverlay.new()
	overlay.local_faction_id = local_faction_id
	overlay.z_index = 2
	overlay.apply_palette(_tm.palette())
	add_child(overlay)
	vfx = TacticalVfx.new()
	vfx.z_index = 3
	add_child(vfx)
	prep_flow = MissionPrepFlow.new()
	add_child(prep_flow)
	tap_in = TapInController.new()
	add_child(tap_in)
	lockstep = ScreenRouter.get_param("lan_session") as LockstepSession
	ScreenRouter.clear_param("lan_session")
	if lockstep == null:
		lockstep = LockstepSession.new()
		add_child(lockstep)
	else:
		lockstep.reparent(self)
	tap_in.lockstep = lockstep
	if not _vault_watch:
		_load_session_configs()
		spawn_cells = _resolve_spawn_cells()
		if _is_lan():
			lockstep.assign_operators(_turn_ops(_lan_side()), _turn_ops(1 - _lan_side()))
	for i in range(spawn_cells.size()):
		var token := OperativeToken.new(i)
		token.position = GridUtil.cell_center_px(spawn_cells[i])
		token.z_index = 1
		add_child(token)
	camera = MissionCamera.new()
	add_child(camera)
	var map_px := Vector2(map.width_cells, map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX)
	camera.configure_for_map(map_px, get_viewport_rect().size)
	call_deferred("_fit_camera_to_screen")
	_center_camera_if_short(map_px)
	camera.make_current()
	controller = PlanningController.new()
	controller.camera = camera
	controller.map = map
	controller.line_container = self
	for child in get_children():
		if child is OperativeToken:
			controller.tokens.append(child as OperativeToken)
	for i in range(spawn_cells.size()):
		controller.op_colors[i] = PlanBoard.squad_color(_assigned_squad_for(i))
	controller.route_committed.connect(_on_route_committed)
	controller.cell_tapped.connect(_on_route_node_tapped)
	controller.execution_cell_tapped.connect(_on_execution_cell_tapped)
	add_child(controller)
	get_viewport().size_changed.connect(_on_viewport_resized)
	if not _vault_watch:
		_rebuild_world()
	view3d = WorldView3D.new()
	view3d.name = "WorldView3D"
	add_child(view3d)
	view3d.setup(world, map, _active_floor, get_viewport_rect().size)
	view3d.visible = false
	view3d.set_fog(fog, overlay)
	view3d.fog_overlay.visible = false
	view3d.camera.tapped.connect(_on_view_tapped)
	fof_gizmo = FofConeGizmo.new()
	fof_gizmo.name = "FofConeGizmo"
	fof_gizmo.z_index = 2
	fof_gizmo.visible = false
	fof_gizmo.bearing_selected.connect(_on_bearing_selected)
	add_child(fof_gizmo)
	if not _vault_watch and not _is_2p():
		tutorial = TutorialOverlay.new()
		tutorial.tutorial_closed.connect(_on_tutorial_closed)
		view3d.camera.view_changed.connect(tutorial.notify_camera)
		add_child(tutorial)
	if not _vault_watch:
		for i in range(spawn_cells.size()):
			squads.add_member(_assigned_squad_for(i), i)
	for i in range(spawn_cells.size()):
		if i >= mission_loadout.size():
			break
		var entry: Dictionary = mission_loadout[i] as Dictionary
		if bool(entry.get("leader", false)):
			var sq := _assigned_squad_for(i)
			squads.promote(sq, i)
			var skills: Dictionary = entry.get("skills", {}) as Dictionary
			squads.set_leader_leadership(sq, int(skills.get("leadership", 50)))
	_setup_hud()
	# Apply ownership before enabling the camera. Shader warmup can span
	# several frames, during which the board already receives input.
	_apply_turn_controllability()
	_set_phase_controls(false)
	if tutorial != null and tutorial.active and _status_label != null:
		_status_label.visible = false
	if view3d != null and not view3d.is_active() and DisplayServer.get_name() != "headless":
		_toggle_view3d()
	# PF-F (P-M7; D8 + D11): corrected PSO warmup in the live 3D scene.
	# Runs after view3d.setup() and after the 3D view is force-activated
	# above, so TacticalCamera3D is current and the warmup meshes sit
	# inside its frustum (tiny, below the floor plates — see
	# shader_warmup.gd). Skipped headless (no GL context) and when the
	# 3D view is not active.
	if view3d != null:
		var warmup := ShaderWarmup.new()
		warmup.name = "ShaderWarmup"
		add_child(warmup)
		await warmup.run(view3d, fog)
	# PF-A (P-M1/P-M2; D1): frame-budget telemetry + HUD. Mounted from
	# code, not planning.tscn (the scene is a bare root node; code-mount
	# follows the view3d / warmup pattern above). Debug builds only;
	# dormant unless enabled — no sampler running, no file writes when
	# off. Release builds mount nothing, so the HUD can never appear
	# there. Enable with `--frame-hud` or the `frame_hud` debug setting.
	if OS.is_debug_build():
		var frame_telemetry := FrameTelemetry.new()
		frame_telemetry.name = "FrameTelemetry"
		add_child(frame_telemetry)
		var frame_hud := FrameBudgetHud.new()
		frame_hud.name = "FrameBudgetHud"
		add_child(frame_hud)
		frame_hud.setup(frame_telemetry)
		frame_hud.set_enabled(FrameTelemetry.should_enable())
	_start_plan_timer()
	if _is_2p():
		_set_status(_planning_hint())
	if _vault_watch:
		_start_replay(_active_replay_manifest)
	print("[TacPlan] planning map=%s size=%dx%d floors=%d" % [map_source, map.width_cells, map.height_cells, map.floor_count])


func _load_selected_map() -> GreyboxMap:
	var inline_json: Variant = ScreenRouter.get_param("map_json", null)
	ScreenRouter.clear_param("map_json")
	if typeof(inline_json) == TYPE_STRING and String(inline_json) != "":
		var custom := MapLoader.load_from_string(String(inline_json))
		if custom.width_cells > 0 and custom.height_cells > 0:
			map_source = "editor_buffer"
			return custom
	var path := String(ScreenRouter.get_param("map_path", ScreenRouter.DEFAULT_MAP_PATH))
	if FileAccess.file_exists(path):
		var loaded := MapLoader.load_from_json(path)
		if loaded.width_cells > 0 and loaded.height_cells > 0:
			map_source = path
			return loaded
	map_source = GREYBOX_SOURCE
	return GreyboxMap.build_default()


func _follow_execution_camera(engage: bool = false) -> void:
	if camera == null or world == null:
		return
	var active: SimOperative = null
	for o in world.operatives:
		if o.faction_id == local_faction_id and o.is_alive() and o.floor_idx == _active_floor:
			if active != null and o.id != _selected_op:
				continue
			active = o
			if o.id == _selected_op:
				break
	if active == null:
		return
	var density := clampf(float(world.operatives.size()) / 6.0, 0.0, 1.0)
	if engage or not camera.manual_override:
		camera.follow_world(GridUtil.cell_center_px(GridUtil.cell_of(active.pos)), density)
	if view3d != null and view3d.is_active() and (engage or view3d.camera.follow_active):
		view3d.follow_actor(active)


func _fit_camera_to_screen() -> void:
	if camera == null or map == null:
		return
	var map_px_x := float(map.width_cells * SimConstants.GRID_CELL_SIZE_PX)
	var vp_x := get_viewport_rect().size.x
	camera.apply_uniform_zoom(vp_x / map_px_x)
	camera.position = Vector2(map_px_x * 0.5 - 20.0 / maxf(camera.zoom.x, 0.01), camera.position.y)
	camera.clamp_to_limits()


func _on_viewport_resized() -> void:
	if camera != null:
		camera.set_viewport_size(get_viewport_rect().size)
		if map != null:
			_center_camera_if_short(Vector2(map.width_cells, map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX))
	if view3d != null:
		view3d.on_resize(get_viewport_rect().size)
	_place_hud()


func _physics_process(_delta: float) -> void:
	if _is_lan() and _active_replay_manifest == null and _result_view == null:
		lockstep.poll()
		if lockstep.sync_error != "":
			_set_status(lockstep.sync_error)
			_set_phase_controls(SimClock.phase == SimClock.Phase.EXECUTION)
			return
		if lockstep.finishing():
			if lockstep.result_confirmed:
				_maybe_aar()
			return
		if SimClock.phase == SimClock.Phase.PLANNING and not _is_pvp():
			_sync_shared_routes()
		_try_start_lan()
		if lockstep.sync_error != "":
			_set_status(lockstep.sync_error)
	if _plan_deadline_msec > 0 and SimClock.phase == SimClock.Phase.PLANNING and _result_view == null:
		_tick_plan_timer()
	if radial_menu != null and Input.is_action_just_pressed(&"ui_right"):
		radial_menu.open_at(Vector2(get_viewport_rect().size.x / 2.0, get_viewport_rect().size.y / 2.0))
	if world != null and SimClock.phase == SimClock.Phase.EXECUTION:
		_follow_execution_camera()
		# PR-C (M11): SimClock is the single tick source. The world
		# advances only when SimClock grants a tick (phase EXECUTION, not
		# hitstopped), so world.tick and SimClock.tick advance in
		# lockstep and hitstop actually freezes the sim. Everything
		# sim-mutating in this block runs only on a granted tick; the
		# camera follow above and the view sync below are per-frame view
		# work and run regardless. Manual _physics_process calls (the
		# scene-smoke driver) pump exactly one tick each, as before.
		var live_lan := _is_lan() and _active_replay_manifest == null
		var ready_to_step := not live_lan or SimClock.is_hitstopped() or lockstep.ready_for_tick(world, _pending_go_codes)
		if ready_to_step and SimClock.try_advance_tick():
			if _active_replay_manifest != null:
				while _replay_cursor < _replay_events.size() and int(_replay_events[_replay_cursor].tick) == world.tick + 1:
					ReplayPlayer.apply_event(world, _replay_events[_replay_cursor])
					_replay_cursor += 1
			elif live_lan:
				lockstep.process_tick(world)
			else:
				if tap_in != null:
					tap_in.apply_pending()
				for code in _pending_go_codes:
					world.schedule_go_code(code)
				_pending_go_codes.clear()
				for event in _pending_pass_codes:
					world.schedule_go_code(event.code, event.faction_id)
				_pending_pass_codes.clear()
			var journal_start := world.journal.size()
			world.step()
			_update_fog()
			_emit_audio_events(journal_start)
			for i in range(journal_start, world.journal.size()):
				var ev_name := String(world.journal[i].get("ev", ""))
				if ev_name == "breach_opened":
					renderer.refresh()
					# PR-C (M11): hitstop finally has a production
					# trigger — freeze the sim for the breach beat.
					SimClock.trigger_hitstop(_tactical_constants.breach_hitstop_ticks)
				elif ev_name == "flash_stun":
					SimClock.trigger_hitstop(_tactical_constants.flashbang_hitstop_ticks)
				elif ev_name == "kia" and view3d != null and view3d.vfx != null:
					view3d.vfx.impact(0.3)
			_sync_tokens()
			_refresh_command_points()
			if squad_hud != null:
				squad_hud.refresh(world)
			for op in world.operatives:
				if not op.is_alive() or op.faction_id != 0:
					continue
				var cell := GridUtil.cell_of(op.pos)
				var location := Vector3i(cell.x, cell.y, op.floor_idx)
				if _checkpoints.has(location):
					_reached_checkpoints[location] = true
			if _active_replay_manifest == null:
				_maybe_aar()
			elif world.tick >= _active_replay_manifest.terminal_tick and _result_view == null:
				var alive_count := 0
				for op in world.operatives:
					if op.is_alive():
						alive_count += 1
				var matched := world.state_hash() == _active_replay_manifest.final_state_hash
				matched = matched and ReplayPlayer.journal_digest_for(world) == _active_replay_manifest.journal_digest
				_show_result(false, "Playback matches the recording." if matched else "Playback diverged from the recording.", alive_count, false, matched)
	if view3d != null and view3d.is_active():
		view3d.sync_from_world(world, _active_floor, local_faction_id)


func _emit_audio_events(from_idx: int) -> void:
	var eb: Node = _event_bus
	if world == null:
		return
	for i in range(from_idx, world.journal.size()):
		var e: Dictionary = world.journal[i]
		var ev := StringName(String(e.get("ev", "")))
		if _is_pvp() and ev in [&"go_issued", &"go_code_released"] and int(e.get("faction_id", local_faction_id)) != local_faction_id:
			continue
		if ev == &"breach_opened":
			var bcell := Vector2i(int(e.get("cx", 0)), int(e.get("cy", 0)))
			var bpos := GridUtil.cell_center_px(bcell)
			if eb != null:
				eb.breach_detonated.emit(bpos)
			if vfx != null and int(e.get("floor", 0)) == _active_floor:
				vfx.spawn_breach_shockwave(bpos)
				if view3d != null and view3d.is_active():
					view3d.show_breach(bcell, _active_floor)
		elif ev == &"intel_secured" and int(e.get("faction_id", -1)) == local_faction_id:
			_set_status("%s has the intel. Reach EX to extract." % squad_hud.callsign(int(e.op)))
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
			if view3d != null and view3d.is_active() and view3d.vfx != null and not rel_ops.is_empty():
				var first_op := _find_actor(int(rel_ops[0]))
				if first_op != null and first_op.floor_idx == _active_floor:
					var callout_text := rel_message + " — " + first_op.get_display_status()
					view3d.vfx.spawn_go_callout(callout_text, TouchRaycaster3D.cell_center(GridUtil.cell_of(first_op.pos), first_op.floor_idx))
		elif ev == &"stairs_used" and int(e.get("op", -1)) == _selected_op:
			var s_floor := int(e.get("floor", 0))
			if s_floor != _active_floor:
				_set_active_floor(s_floor)
		elif ev == &"shot":
			# PR-J (m47): wire gunfire audio. The sim logs every shot as
			# gunshot_unsuppressed (combat_system / ai_coordinator), with no
			# suppressed distinction, so loud=true matches the sim's own
			# acoustic model. Sound is not floor-gated, unlike the VFX below.
			var ta: Node = _tactical_audio
			if ta != null:
				ta.play_gun(true)
			var shooter := _find_actor(int(e.get("op", -1)))
			var target := _find_actor(int(e.get("target", -1)))
			if vfx != null and shooter != null and target != null and shooter.floor_idx == _active_floor and overlay.in_sight(shooter) and overlay.in_sight(target):
				var spos := shooter.pos * float(SimConstants.GRID_CELL_SIZE_PX)
				var tpos := target.pos * float(SimConstants.GRID_CELL_SIZE_PX)
				vfx.spawn_muzzle_flash(spos)
				vfx.spawn_bullet_tracer(spos, tpos)
				if view3d != null and view3d.is_active():
					var origin := WorldView3D.actor_to_world(shooter)
					view3d.vfx.muzzle(origin)
					view3d.vfx.tracer(origin, WorldView3D.actor_to_world(target))
			if bool(e.get("hit", false)):
				var tid := int(e.get("target", -1))
				for op in world.operatives:
					if op.id == tid and eb != null and op.faction_id == local_faction_id:
						eb.operative_damaged.emit(op.id, op.hp)
						break
		elif ev == &"entity_effect" and vfx != null and int(e.get("floor", 0)) == _active_floor:
			var ep := GridUtil.cell_center_px(Vector2i(int(e.get("tx", 0)), int(e.get("ty", 0))))
			var kind := int(e.get("kind", 0))
			if kind == int(AgentCommand.ActionKind.FLASHBANG):
				vfx.spawn_flashbang_bloom(ep)
				vfx.spawn_stun_ring(ep)
				if view3d != null and view3d.is_active():
					view3d.vfx.flashbang(TouchRaycaster3D.cell_center(GridUtil.px_to_cell(ep), _active_floor))
			elif kind == int(AgentCommand.ActionKind.TEAR_GAS):
				vfx.spawn_tear_gas_cloud(ep)
			elif kind == int(AgentCommand.ActionKind.FRAG):
				vfx.spawn_breach_shockwave(ep)


func _find_actor(id: int) -> SimOperative:
	if world == null:
		return null
	for o in world.operatives:
		if o.id == id:
			return o
	return world.enemy_actors.get(id, null)


func _sync_tokens() -> void:
	if world == null or controller == null:
		return
	for token in controller.tokens:
		var actor := world._find_operative_by_id(token.op_id)
		# Hostile contacts are drawn by TacticalOverlay only, never as squad tokens.
		if actor == null or actor.faction_id != local_faction_id or (view3d != null and view3d.is_active()):
			token.visible = false
			continue
		if SimClock.phase == SimClock.Phase.PLANNING and _result_view == null:
			var seg_floor := _planning_floor_for_op(token.op_id)
			var seg_pos := _planning_cell_for_op(token.op_id, seg_floor)
			token.visible = seg_floor == _active_floor
			token.position = GridUtil.cell_center_px(seg_pos)
			continue
		token.visible = actor.floor_idx == _active_floor
		token.sync_from(actor, actor.pos * float(SimConstants.GRID_CELL_SIZE_PX))


func _update_fog() -> void:
	if fog == null or world == null or world.map == null:
		return
	fog.visible = view3d == null or not view3d.is_active()
	if view3d != null:
		view3d.fog_overlay.visible = true
	fog.update_visibility(world, local_faction_id, _active_floor)
	overlay.update_contacts(world, fog.live_polygons_cells(), _active_floor)


func _apply_theme() -> void:
	_tm = ThemeManager.apply_saved()
	_tm.theme_changed.connect(_on_theme_changed)
	# PR-J (m43): apply_saved() already emitted theme_changed during
	# construction, before this connect existed. Re-apply under the live
	# connection so the handler actually runs; _on_theme_changed null-guards
	# the not-yet-built layers, so this is a no-op at startup and live
	# afterwards for any later apply() on this instance.
	_tm.apply()


func _on_theme_changed(pal: Dictionary) -> void:
	if renderer != null:
		renderer.apply_palette(pal)
	if fog != null:
		fog.apply_palette(pal)
	if overlay != null:
		overlay.apply_palette(pal)
	if squad_hud != null:
		squad_hud.apply_palette(pal)
		_configure_tokens(pal)


func _configure_tokens(pal: Dictionary) -> void:
	var sprite_paths: Array[String] = ["res://assets/sprites/op_pointman.png", "res://assets/sprites/op_breacher.png", "res://assets/sprites/op_heavy.png", "res://assets/sprites/op_tech.png"]
	var ink: Color = pal.get("ink", Color.WHITE) as Color
	for token in controller.tokens:
		var squad := squad_hud.squad_of(token.op_id)
		token.configure(PlanBoard.squad_color(squad), squad_hud.callsign(token.op_id), ink)
		var sp: String = sprite_paths[posmod(token.op_id, sprite_paths.size())]
		var tex := ResourceLoader.load(sp, "Texture2D") as Texture2D
		if tex != null:
			token.set_sprite(tex)


func _setup_hud() -> void:
	var settings := ThemeManager.load_settings()
	_hud_canvas = CanvasLayer.new()
	add_child(_hud_canvas)
	loupe = PipLoupe.new()
	_hud_canvas.add_child(loupe)
	if controller != null:
		controller.loupe = loupe
	radial_menu = RadialMenu.new()
	radial_menu.go_code_selected.connect(_on_radial_go_code)
	_hud_canvas.add_child(radial_menu)
	_tool_bar = HBoxContainer.new()
	_tool_bar.name = "PlanningTools"
	_tool_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_tool_bar)
	_menu_button = UiKit.button("< MENU", _go_back, settings)
	_mode_button = UiKit.button("DRAW", _toggle_input_mode, settings)
	_floor_button = UiKit.button("F1/%d" % map.floor_count, _cycle_floor, settings)
	_floor_button.visible = map.floor_count > 1
	_auto_button = UiKit.button("AUTO", _on_auto_pressed, settings)
	_auto_button.name = "AutoPlanButton"
	_ghost_button = UiKit.button("GHOST", run_ghost_preview, settings)
	_ghost_button.name = "GhostPreviewButton"
	_landmark_button = UiKit.button("LM", _on_landmark_pressed, settings)
	_landmark_button.name = "LandmarkButton"
	for b in [_menu_button, _mode_button, _floor_button, _auto_button, _ghost_button, _landmark_button]:
		b.add_theme_font_size_override("font_size", 24)
		_tool_bar.add_child(b)
	_cpu_label = Label.new()
	_cpu_label.name = "TopBarCP"
	_cpu_label.custom_minimum_size.x = 144.0
	_cpu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cpu_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cpu_label.add_theme_color_override("font_color", Color(0.3, 0.9, 0.6))
	_cpu_label.add_theme_font_size_override("font_size", 22)
	_tool_bar.add_child(_cpu_label)
	_view_bar = null
	_hud = HBoxContainer.new()
	_hud.name = "ActionBar"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_constant_override("separation", 6)
	_hud_canvas.add_child(_hud)
	_execute_button = UiKit.button("EXECUTE", _on_execute_button_pressed, settings)
	_execute_button.button_down.connect(_record_execute_press)
	_alpha_button = UiKit.button("ALPHA", _on_alpha_pressed, settings)
	_bravo_button = UiKit.button("BRAVO", _on_bravo_pressed, settings)
	_charlie_button = UiKit.button("CHARLIE", _on_charlie_pressed, settings)
	_delta_button = UiKit.button("DELTA", _on_delta_pressed, settings)
	_reset_button = UiKit.button("RESET", _on_reset_pressed, settings)
	_view_button = UiKit.button("2D", _toggle_view3d, settings)
	_view_button.name = "ViewModeButton"
	_view_button.size_flags_stretch_ratio = 0.7
	_execute_button.size_flags_stretch_ratio = 1.6
	_reset_button.size_flags_stretch_ratio = 1.1
	var code_colors := [Color(1.0, 0.72, 0.12), Color(0.25, 0.9, 0.45), Color(0.2, 0.75, 1.0), Color(1.0, 0.48, 0.22)]
	for i in range(4):
		var cb: Button = [_alpha_button, _bravo_button, _charlie_button, _delta_button][i]
		cb.add_theme_color_override("font_color", code_colors[i])
		cb.add_theme_color_override("font_disabled_color", code_colors[i] * 0.85)
	for b in [_execute_button, _alpha_button, _bravo_button, _charlie_button, _delta_button, _reset_button, _view_button]:
		b.add_theme_font_size_override("font_size", 22)
		b.clip_text = false
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hud.add_child(b)
	_status_label = Label.new()
	_status_label.name = "Status"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.max_lines_visible = 2
	_status_label.clip_text = true
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_font_size_override("font_size", 23)
	_status_label.text = _planning_hint()
	_hud_canvas.add_child(_status_label)
	# PR-C (M9): the mission seed, shown so a run can be reproduced.
	_seed_label = Label.new()
	_seed_label.name = "Seed"
	_seed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seed_label.add_theme_font_size_override("font_size", 20)
	_hud_canvas.add_child(_seed_label)
	_refresh_seed_label()
	_build_node_menu(settings)
	_set_phase_controls(false)
	squad_hud = SquadHud.new()
	squad_hud.squads = squads
	squad_hud.show_points = false
	squad_hud.operative_selected.connect(_on_operative_selected)
	_hud_canvas.add_child(squad_hud)
	squad_hud.apply_palette(_tm.palette())
	squad_hud.refresh(world)
	var hud_theme := ThemeManager.build_theme(_tm.palette(), bool(settings.get("large_touch", false)), true)
	for c in [_tool_bar, _hud, squad_hud, _status_label, _seed_label, _node_menu]:
		(c as Control).theme = hud_theme
	_configure_tokens(_tm.palette())
	_place_hud()


func _place_hud() -> void:
	if _hud == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	var safe := UiKit.safe_area_margins(vp)
	var top_inset := float(safe.get("top", 0.0))
	var bottom_inset := float(safe.get("bottom", 0.0))
	var margin := 8.0 + float(safe.left)
	var top_h := _menu_button.custom_minimum_size.y
	var top_y := 6.0 + top_inset
	var info_y := top_y + top_h + 6.0
	var dock_h := top_h + 24.0 + bottom_inset
	var row_w := vp.x - margin - 8.0 - float(safe.right)
	_tool_bar.position = Vector2(margin, top_y)
	_tool_bar.size = Vector2(row_w, top_h)
	_hud.position = Vector2(margin, vp.y - dock_h)
	_hud.size = Vector2(row_w, top_h)
	_refresh_command_points()
	_status_label.position = Vector2(margin, info_y)
	_status_label.size = Vector2(row_w, 68.0)
	_status_label.visible = _result_view == null and (tutorial == null or not tutorial.active)
	_seed_label.position = Vector2(margin, info_y + 68.0)
	_seed_label.size = Vector2(row_w, 30.0)
	_seed_label.visible = _status_label.visible
	if tutorial != null:
		tutorial.place(Rect2(margin, info_y, row_w, 98.0))
	view3d.camera.place_controls(Rect2(margin, info_y + 104.0, row_w, top_h * 0.75))
	if squad_hud != null:
		squad_hud.place(Rect2(margin, vp.y - dock_h - SquadHud.HEIGHT_PX - 8.0, row_w, SquadHud.HEIGHT_PX))
		_place_node_menu()


func _place_node_menu() -> void:
	if squad_hud == null or _node_menu == null:
		return
	_node_menu.size = Vector2(squad_hud.size.x, _node_menu.get_combined_minimum_size().y)
	_node_menu.position = squad_hud.position - Vector2(0.0, _node_menu.size.y + 8.0)


func _toggle_view3d() -> void:
	if tutorial != null:
		tutorial.notify_camera()
	if _result_view != null or view3d == null:
		return
	var enable: bool = not view3d.is_active()
	view3d.set_active(enable, local_faction_id)
	for n in [renderer, prop_layer, props, overlay, vfx]:
		if n != null:
			n.visible = not enable
	if controller != null:
		controller.cancel_gesture()
		controller.set_process_unhandled_input(not enable)
		for i in range(spawn_cells.size()):
			var line := controller.route_line(i)
			if line != null:
				line.visible = not enable and _plan_visible(i)
	var executing := SimClock.phase == SimClock.Phase.EXECUTION
	if executing:
		_update_fog()
		_follow_execution_camera(true)
	_sync_tokens()
	_set_phase_controls(executing)
	_set_status("2.5D · Tap cells to extend a route." if enable and not executing else ("2.5D VIEW" if enable else "CLASSIC BLUEPRINT VIEW"))


func _on_yaw_ccw() -> void:
	if view3d != null and view3d.is_active():
		view3d.snap_yaw(-1)


func _on_yaw_cw() -> void:
	if view3d != null and view3d.is_active():
		view3d.snap_yaw(1)


func _on_pitch_cycle() -> void:
	if view3d != null and view3d.is_active():
		view3d.cycle_pitch()


func _unhandled_input(event: InputEvent) -> void:
	if _result_view != null:
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			var act := GamepadMapper.map_button(jb.button_index)
			if act == &"cycle_landmark_next":
				cycle_landmark(1)
				return
			elif act == &"cycle_landmark_prev":
				cycle_landmark(-1)
				return
			elif act == &"cycle_floor":
				_cycle_floor()
				return
			elif act == &"toggle_view3d":
				_toggle_view3d()
				return
			elif act == &"execute_plan":
				_on_execute_pressed()
				return
			elif act == &"issue_alpha":
				_on_alpha_pressed()
				return


func _on_view_tapped(screen_pos: Vector2) -> void:
	if _result_view != null or _active_replay_manifest != null or not view3d.is_active():
		return
	var cell := TouchRaycaster3D.screen_to_cell(view3d.camera, screen_pos, _active_floor, get_viewport_rect().size)
	if SimClock.phase == SimClock.Phase.EXECUTION:
		_on_execution_cell_tapped(cell)
	else:
		_on_route_node_tapped(cell)


func _toggle_input_mode() -> void:
	if _active_replay_manifest != null:
		return
	if SimClock.phase == SimClock.Phase.EXECUTION:
		if world != null and tap_in != null:
			var rel_id := tap_in.op_id if tap_in.op_id >= 0 else _selected_op
			if tap_in.request_release(rel_id):
				_set_status("Returning to the planned route.")
			else:
				_set_status("Select an operative with an active Tap-In.")
		return
	if controller == null or _lan_committed:
		return
	if view3d != null and view3d.is_active():
		_toggle_view3d()
		controller.tap_to_cell_mode = false
	else:
		controller.tap_to_cell_mode = not controller.tap_to_cell_mode
	if _mode_button != null:
		_mode_button.text = "TAP" if controller.tap_to_cell_mode else "DRAW"
	if _selected_op < 0:
		_selected_op = 0
		if squad_hud != null:
			squad_hud.touch_operative(0)
	_set_status("TAP mode: tap a cell to path there." if controller.tap_to_cell_mode else _planning_hint())


func _cycle_floor() -> void:
	if map == null or map.floor_count <= 1:
		return
	_set_active_floor((_active_floor + 1) % map.floor_count)


func _on_landmark_pressed() -> void:
	cycle_landmark(1)


func cycle_landmark(step: int = 1) -> Dictionary:
	if map == null:
		return {}
	var lms := LandmarkCycler.collect_landmarks(map, mission_difficulty)
	if lms.is_empty():
		return {}
	_landmark_idx = posmod(_landmark_idx + step, lms.size())
	var lm: Dictionary = lms[_landmark_idx]
	var target_floor := int(lm.get("floor", 0))
	if target_floor != _active_floor:
		_set_active_floor(target_floor)
	var cell: Vector2i = lm["cell"] as Vector2i
	if camera != null:
		camera.manual_override = true
		camera.position = GridUtil.cell_center_px(cell)
		camera.clamp_to_limits()
	if view3d != null and view3d.camera != null:
		view3d.camera.focus(TouchRaycaster3D.cell_center(cell, _active_floor))
	if _landmark_button != null:
		_landmark_button.text = "LM %d/%d" % [_landmark_idx + 1, lms.size()]
	_set_status("LM %d/%d · %s (%s)" % [_landmark_idx + 1, lms.size(), String(lm.get("label", "LANDMARK")), _cell_name(cell)])
	return lm


func _set_active_floor(fl: int) -> void:
	if map == null:
		return
	controller.cancel_gesture()
	view3d.camera.cancel_gesture()
	_active_floor = clampi(fl, 0, maxi(map.floor_count - 1, 0))
	_selected_node = RoutePlanner.NO_CELL
	if controller != null:
		controller.active_floor = _active_floor
		controller.map = world.map_on_floor(_active_floor) if world != null else map.slice_map(_active_floor)
	if _floor_button != null:
		_floor_button.text = "F%d/%d" % [_active_floor + 1, map.floor_count]
	_refresh_floor_visuals()
	if SimClock.phase == SimClock.Phase.PLANNING:
		_set_phase_controls(false)
	else:
		_update_fog()
		view3d.sync_from_world(world, _active_floor, local_faction_id)


func _refresh_floor_visuals() -> void:
	if world == null:
		return
	if view3d != null:
		view3d.set_active_floor(_active_floor)
		_refresh_routes_3d()
	if renderer != null:
		renderer.setup(world.map_on_floor(_active_floor))
	if prop_layer != null and prop_layer.map.floor_index != _active_floor:
		prop_layer.setup(world.map_on_floor(_active_floor))
	if props != null:
		props.map = world.map_on_floor(_active_floor)
		props.rebuild()
	if controller != null:
		for i in range(spawn_cells.size()):
			if _floor_segments.has(i):
				var seg := _find_segment_on_floor(i, _active_floor)
				if seg.is_empty():
					controller.show_route(i, PackedVector2Array())
					controller.show_waits(i, {})
				else:
					controller.show_route(i, RoutePlanner.path_points_px(seg["start"], _current_leg_cells(i, _active_floor)))
					controller.show_waits(i, _marks_on_floor(i, _active_floor))
			elif _active_floor == 0 and route_cells.has(i):
				controller.show_route(i, RoutePlanner.path_points_px(spawn_cells[i], _current_leg_cells(i, 0)))
				controller.show_waits(i, _marks_on_floor(i, 0))
			else:
				controller.show_route(i, PackedVector2Array())
				controller.show_waits(i, {})
			controller.route_line(i).visible = _plan_visible(i) and not view3d.is_active()
	overlay.view_floor = _active_floor
	_sync_tokens()
	if vfx != null:
		vfx.clear()


func _center_camera_if_short(map_px: Vector2) -> void:
	if camera == null:
		return
	var vp_sz: Vector2 = get_viewport_rect().size
	var world_h: float = vp_sz.y / maxf(camera.zoom.x, 0.01)
	if map_px.y + 96.0 < world_h:
		var pad_y: int = int(ceil((world_h - map_px.y) * 0.5)) + 64
		camera.limit_left = -72
		camera.limit_right = int(map_px.x) + 72
		camera.limit_top = -pad_y
		camera.limit_bottom = int(map_px.y) + pad_y
		camera.position = map_px * 0.5
		camera.clamp_to_limits()


func _go_back() -> void:
	if lockstep != null and lockstep.session_active:
		lockstep.close_session()
	if SimClock.phase == SimClock.Phase.EXECUTION:
		SimClock.reset_to_planning()
	var target := int(ScreenRouter.get_param("return_stage", int(ScreenRouter.Stage.TITLE)))
	ScreenRouter.goto_stage(target)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if UiKit.is_back_event(event):
		if view3d != null and view3d.is_active():
			view3d.release_tap_in()
		_go_back()


func _on_radial_go_code(code: StringName) -> void:
	_select_go_code(code)


func _start_plan_timer() -> void:
	_plan_deadline_msec = 0
	_plan_seconds_left = 0
	if _is_pvp() and _active_replay_manifest == null:
		_plan_seconds_left = int(two_player_config.get("plan_timer", 90))
		_plan_deadline_msec = Time.get_ticks_msec() + _plan_seconds_left * 1000
		if _is_lan():
			lockstep.set_commit_deadline(_plan_deadline_msec)
	_refresh_seed_label()


func _tick_plan_timer() -> void:
	var seconds := maxi(0, ceili(float(_plan_deadline_msec - Time.get_ticks_msec()) / 1000.0))
	if seconds != _plan_seconds_left:
		_plan_seconds_left = seconds
		_refresh_seed_label()
	if seconds > 0:
		return
	_plan_deadline_msec = 0
	# A bad route must not strand either player after the countdown ends.
	var held: Array[int] = []
	if _is_lan():
		_lan_plan(held)
	for id in _turn_ops(_lan_side() if _is_lan() else _pass_play_stage):
		if _invalid_routes.has(id) or held.has(id):
			_clear_route(id)
	_rebuild_world()
	_refresh_floor_visuals()
	_on_execute_pressed(true)


func _clear_route(op_id: int) -> void:
	for store in [plans, route_cells, _route_waits, _route_orders, _floor_segments, _invalid_routes]:
		store.erase(op_id)
	_preview_dirty = true


func _record_execute_press() -> void:
	_execute_press_seen_generation = _execute_press_generation


func _on_execute_button_pressed() -> void:
	if _execute_press_seen_generation != _execute_press_generation:
		return
	_execute_press_seen_generation = -1
	_on_execute_pressed()


func _invalidate_execute_press() -> void:
	_execute_press_generation += 1


func _on_execute_pressed(expired: bool = false) -> void:
	if world == null or _result_view != null:
		return
	if _is_pass_play() and _is_pvp() and SimClock.phase == SimClock.Phase.EXECUTION and _active_replay_manifest == null:
		_set_pass_play_view(1 - local_faction_id)
		return
	if SimClock.phase != SimClock.Phase.PLANNING or _lan_committed:
		return
	if not _invalid_routes.is_empty():
		_set_status("Redraw the blocked routes before executing.")
		return
	if _is_pass_play() and _pass_play_stage == 0:
		var p1_ops := _turn_ops(0)
		var p1_routed := 0
		for op_id in p1_ops:
			if route_cells.has(op_id) and not (route_cells[op_id] as Array).is_empty():
				p1_routed += 1
		if p1_routed == 0 and not expired and not _is_pvp():
			_set_status("P1: Draw at least one route before COMMIT P1.")
			return
		_p1_salt = CommitReveal.new_salt()
		_p1_commitment = CommitReveal.new().commit(_serialize_ops_plans(p1_ops), _p1_salt)
		_pass_play_stage = 1
		_invalidate_execute_press()
		_selected_node = RoutePlanner.NO_CELL
		controller.cancel_gesture()
		view3d.camera.cancel_gesture()
		overlay.reset()
		_apply_turn_controllability()
		_set_active_floor(0)
		_start_plan_timer()
		_set_phase_controls(false)
		_set_status("Hand device to P2. " + _planning_hint())
		return
	var routed := 0
	for cells in route_cells.values():
		if not cells.is_empty():
			routed += 1
	if _is_pass_play() and _pass_play_stage == 1:
		var valid_commit := CommitReveal.new().verify(_serialize_ops_plans(_turn_ops(0)), _p1_salt, _p1_commitment)
		if not valid_commit:
			_set_status("Commit-Reveal signature mismatch.")
			return
	elif routed == 0 and not expired and not _is_2p():
		_set_status(_planning_hint())
		return
	if _is_lan():
		if not lockstep.handshake_verified or not lockstep.is_peer_connected() or lockstep.sync_error != "":
			_set_status("No verified LAN peer. Return to the lobby.")
			return
		var held: Array[int] = []
		var text := _lan_plan(held)
		if not held.is_empty():
			_set_status("Plan cannot be sent. Shorten or redraw the routes.")
			return
		if not _is_pvp() and _preview_dirty:
			_sync_shared_routes()
		if not lockstep.submit_plan(text):
			_set_status("Plan not sent. Check the LAN connection.")
			return
		_lan_committed = true
		_plan_deadline_msec = 0
		_refresh_seed_label()
		controller.cancel_gesture()
		view3d.camera.cancel_gesture()
		_selected_node = RoutePlanner.NO_CELL
		_set_phase_controls(false)
		_set_status("Plan locked. Waiting for the other player.")
		_try_start_lan()
		return
	_begin_execution()


func _begin_execution() -> void:
	_invalidate_execute_press()
	_plan_deadline_msec = 0
	_refresh_seed_label()
	controller.cancel_gesture()
	view3d.camera.cancel_gesture()
	overlay.reset()
	_initial_snapshot = MissionSnapshot.capture(world)
	_pending_go_codes.clear()
	_pending_pass_codes.clear()
	# PR-J (M7): plan committed — execution starts here for solo, pass-play
	# (after commit-reveal verify) and LAN alike. Drives the
	# AdaptiveBgm plan-commit -> stealth-ingress transition.
	var eb := get_node_or_null("/root/EventBus")
	if eb != null:
		eb.plan_committed.emit()
	SimClock.start_execution()
	if tutorial != null:
		tutorial.notify_execution()
	if _is_pass_play():
		controller.controllable_ops.clear()
		if _is_pvp():
			_set_pass_play_view(0)
	_set_phase_controls(true)
	_sync_tokens()
	_update_fog()
	_follow_execution_camera(true)
	_set_status("EXECUTING · Tap a card and a cell for Tap-In (1 CP). REL AI resumes the plan.")


func _haptic() -> void:
	if not OS.has_feature("mobile"):
		return
	var settings := ThemeManager.load_settings()
	if bool(settings.get("haptics_enabled", true)):
		Input.vibrate_handheld(16)


func _lan_input_blocked() -> bool:
	return _is_lan() and _active_replay_manifest == null and (lockstep == null or lockstep.sync_error != "" or lockstep.finishing() or not lockstep.is_peer_connected())


func _select_go_code(code: StringName) -> void:
	if _lan_input_blocked():
		_set_status(lockstep.sync_error if lockstep != null and lockstep.sync_error != "" else "LAN disconnected. Return to the lobby.")
		_set_phase_controls(SimClock.phase == SimClock.Phase.EXECUTION)
		return
	if _active_replay_manifest != null or (_lan_committed and SimClock.phase == SimClock.Phase.PLANNING):
		return
	if tutorial != null:
		tutorial.notify_gocode()
	_haptic()
	if world == null or _result_view != null:
		return
	if SimClock.phase == SimClock.Phase.EXECUTION:
		if _is_pass_play() and _is_pvp():
			var event := {"code": code, "faction_id": local_faction_id}
			if not _pending_pass_codes.has(event):
				_pending_pass_codes.append(event)
		elif not _pending_go_codes.has(code):
			_pending_go_codes.append(code)
		_set_status("GO-CODE " + String(code).to_upper() + " sent")
	elif _selected_node != RoutePlanner.NO_CELL:
		var waits: Dictionary = _route_waits.get(_selected_op, {})
		var previous: Variant = RoutePlanner._node_entry(waits, _selected_node, _active_floor, true)
		if previous != code:
			waits[_node_storage_key(_selected_node)] = code
		_route_waits[_selected_op] = waits
		_compile_route(_selected_op)
		_refresh_routes_3d()
		_rebuild_world()
		_show_selected_node()


func _on_auto_pressed() -> void:
	apply_auto_plan()


func run_ghost_preview() -> Dictionary:
	if map == null or spawn_cells.is_empty() or _lan_committed or _active_replay_manifest != null or _result_view != null or SimClock.phase != SimClock.Phase.PLANNING:
		return {}
	var allowed: Array[int] = []
	if _is_pvp():
		allowed = _turn_ops(local_faction_id)
	var res := GhostPreviewSim.simulate(map, spawn_cells, plans, _resolve_mission_seed(), allowed)
	if view3d != null and view3d.is_active():
		_toggle_view3d()
	if overlay != null:
		overlay.set_ghost_preview(res)
	var collisions: Array = res.get("collisions", [])
	var suffix := "s" if collisions.size() != 1 else ""
	_set_status("GHOST: %.1fs -> %d collision%s" % [float(res["total_ticks"]) * SimWorld.DT, collisions.size(), suffix])
	return res


func apply_auto_plan() -> int:
	if world == null or map == null or SimClock.phase != SimClock.Phase.PLANNING or _result_view != null or _lan_committed:
		return 0
	if _active_floor != 0:
		_set_status("AUTO-PLAN stages F1 routes. Switch to F1 first.")
		return 0
	var allowed := _turn_ops(_pass_play_stage if _is_pass_play() else _lan_side())
	var fmap := world.map_on_floor(0)
	var generated := AutoPlanner.build_default_plan(fmap, spawn_cells, allowed)
	if generated.is_empty():
		_set_status("AUTO-PLAN: no valid objective route found.")
		return 0
	var count := 0
	_selected_node = RoutePlanner.NO_CELL
	for k in generated.keys():
		var op_id := int(k)
		var entry: Dictionary = generated[k]
		var cells: Array[Vector2i] = []
		for c in entry.get("cells", []):
			cells.append(c as Vector2i)
		var has_upper := false
		if _floor_segments.has(op_id):
			for seg_value in _floor_segments[op_id]:
				var seg: Dictionary = seg_value
				if int(seg.get("floor", 0)) > 0 or int(seg.get("stair_to_floor", -1)) >= 0:
					has_upper = true
					break
		if has_upper:
			continue
		_route_waits[op_id] = (entry.get("waits", {}) as Dictionary).duplicate()
		_route_orders[op_id] = (entry.get("orders", {}) as Dictionary).duplicate(true)
		_invalid_routes.erase(op_id)
		if map.floor_count > 1:
			_floor_segments[op_id] = [{
				"floor": 0,
				"start": spawn_cells[op_id],
				"cells": cells,
				"stair_to_floor": -1,
				"stair_to_cell": Vector2i.ZERO,
			}]
		else:
			_floor_segments.erase(op_id)
			route_cells[op_id] = cells
		_compile_route(op_id)
		count += 1
	_rebuild_world()
	_refresh_floor_visuals()
	_set_phase_controls(false)
	if count == 0:
		_set_status("AUTO-PLAN skipped operatives with upstairs routes.")
	else:
		_set_status("AUTO-PLAN: %d route%s staged (ALPHA breach sync)." % [count, "" if count == 1 else "s"])
	return count


func _on_alpha_pressed() -> void:
	_select_go_code(&"alpha")


func _on_bravo_pressed() -> void:
	_select_go_code(&"bravo")


func _on_charlie_pressed() -> void:
	_select_go_code(&"charlie")


func _on_delta_pressed() -> void:
	_select_go_code(&"delta")


func _on_reset_pressed() -> void:
	if world == null or _vault_watch or _lan_committed:
		return
	_invalidate_execute_press()
	controller.cancel_gesture()
	view3d.camera.cancel_gesture()
	var dropped_kia := false
	if _result_view != null and _drop_kia_from_deployment():
		dropped_kia = true
		if mission_loadout.size() < 2:
			_set_status("Too few living operatives to redeploy. Reinstate or select a new squad in the roster.")
			ScreenRouter.set_param("map_path", map_source)
			ScreenRouter.goto_stage(ScreenRouter.Stage.PREP)
			return
	if _is_2p() and SimClock.phase == SimClock.Phase.PLANNING and _result_view == null:
		# Reset just this turn. Do not unlock the peer's plan or restart the clock.
		for id in _turn_ops(_pass_play_stage if _is_pass_play() else _lan_side()):
			_clear_route(id)
		overlay.reset()
		_rebuild_world()
		_set_active_floor(0)
		_set_status("Your routes were cleared.")
		return
	if _is_pass_play():
		for id in range(spawn_cells.size()):
			_clear_route(id)
	_active_replay_manifest = null
	_last_manifest = null
	_replay_events.clear()
	if _result_view != null:
		var rv := _result_view
		_result_view = null
		rv.visible = false
		rv.queue_free()
	_pending_go_codes.clear()
	_pending_pass_codes.clear()
	_selected_node = RoutePlanner.NO_CELL
	_active_floor = 0
	_pass_play_stage = 0
	_p1_commitment = ""
	_p1_salt = ""
	if tap_in != null:
		tap_in.release_ai()
	if controller != null:
		controller.active_floor = 0
		controller.map = map
	if _floor_button != null and map != null:
		_floor_button.text = "F1/%d" % map.floor_count
	SimClock.reset_to_planning()
	_rebuild_world()
	_apply_turn_controllability()
	_start_plan_timer()
	_refresh_floor_visuals()
	_set_phase_controls(false)
	fog.reset_fog()
	fog.visible = false
	view3d.fog_overlay.visible = false
	overlay.reset()
	if vfx != null:
		vfx.clear()
	if camera != null and map != null:
		var map_px := Vector2(map.width_cells, map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX)
		camera.configure_for_map(map_px, get_viewport_rect().size)
		_fit_camera_to_screen()
		_center_camera_if_short(map_px)
	if view3d != null and view3d.camera != null:
		view3d.camera.focus(view3d.camera.map_center())
	_set_status(("RESET · Fallen operatives removed. " if dropped_kia else "") + (_planning_hint() if plans.is_empty() else "RESET · Routes kept. " + _planning_hint()))


func _find_segment_index(segs: Array, floor_idx: int) -> int:
	for i in range(segs.size()):
		if int(segs[i].get("floor", -1)) == floor_idx:
			return i
	return -1


func _find_segment_on_floor(op_id: int, floor_idx: int) -> Dictionary:
	if not _floor_segments.has(op_id):
		return {}
	var segs: Array = _floor_segments[op_id]
	var idx := _find_segment_index(segs, floor_idx)
	return segs[idx] if idx >= 0 else {}


func _planning_cell_for_op(op_id: int, floor_idx: int) -> Vector2i:
	if _floor_segments.has(op_id):
		var seg := _find_segment_on_floor(op_id, floor_idx)
		if not seg.is_empty():
			return seg["start"]
	if op_id >= 0 and op_id < spawn_cells.size():
		return spawn_cells[op_id]
	return Vector2i.ZERO


func _planning_floor_for_op(op_id: int) -> int:
	if _floor_segments.has(op_id) and not _find_segment_on_floor(op_id, _active_floor).is_empty():
		return _active_floor
	return 0


func _marks_on_floor(op_id: int, floor_idx: int) -> Dictionary:
	var marks := {}
	var waits: Dictionary = _route_waits.get(op_id, {})
	for k in waits.keys():
		if _key_floor(k) == floor_idx:
			var c := _key_cell(k)
			marks[c] = String(waits[k]).substr(0, 1).to_upper()
	var orders: Dictionary = _route_orders.get(op_id, {})
	for k in orders.keys():
		if _key_floor(k) == floor_idx:
			var c := _key_cell(k)
			marks[c] = String(marks.get(c, "")) + "*"
	return marks


func _erase_floor_node_attrs(op_id: int, from_floor: int) -> void:
	for dict_root in [_route_waits, _route_orders]:
		if not dict_root.has(op_id):
			continue
		var d: Dictionary = dict_root[op_id]
		for k in d.keys():
			if _key_floor(k) == from_floor:
				d.erase(k)


static func _key_cell(k: Variant) -> Vector2i:
	if k is Vector3i:
		return Vector2i((k as Vector3i).x, (k as Vector3i).y)
	return k as Vector2i


static func _key_floor(k: Variant) -> int:
	if k is Vector3i:
		return (k as Vector3i).z
	return 0


func _node_storage_key(cell: Vector2i) -> Variant:
	if map != null and map.floor_count > 1:
		return Vector3i(cell.x, cell.y, _active_floor)
	return cell


func _plan_visible(op_id: int) -> bool:
	return not _is_pvp() or _turn_ops(local_faction_id).has(op_id)


func _refresh_routes_3d() -> void:
	if view3d == null or view3d.route_overlay == null:
		return
	var visible_routes := {}
	var teams := {}
	var waits := {}
	for id in range(spawn_cells.size()):
		if not _plan_visible(id):
			continue
		var cells := _current_leg_cells(id, _active_floor)
		if not cells.is_empty():
			cells.push_front(_planning_cell_for_op(id, _active_floor))
			visible_routes[id] = cells
			teams[id] = _assigned_squad_for(id)
			for k in _route_waits.get(id, {}):
				if _key_floor(k) == _active_floor:
					waits[_key_cell(k)] = _route_waits[id][k]
	var modes := {}
	for op_id in _route_orders.keys():
		if not _plan_visible(op_id):
			continue
		var orders: Dictionary = _route_orders[op_id]
		for k in orders.keys():
			if _key_floor(k) != _active_floor:
				continue
			var order: Dictionary = orders[k]
			if order.has("mode"):
				var mode_name := StringName(String(order["mode"]))
				var short := String(SimConstants.POINT_MODE_SHORT.get(mode_name, String(mode_name).to_upper().substr(0, 3)))
				modes[_key_cell(k)] = short
	view3d.route_overlay.set_routes(visible_routes, _active_floor, teams, modes, waits)


func _on_route_committed(op_id: int, waypoints: Array[Vector2i], extend: bool = false) -> void:
	if _lan_committed or _result_view != null or not squad_hud.can_select(op_id):
		return
	if tutorial != null:
		tutorial.notify_route()
	if SimClock.phase != SimClock.Phase.PLANNING or op_id < 0 or op_id >= spawn_cells.size():
		return
	var fmap := world.map_on_floor(_active_floor) if world != null else map
	var segs: Array = _floor_segments.get(op_id, [])
	if segs.is_empty():
		segs = [{"floor": 0, "start": spawn_cells[op_id], "cells": [], "stair_to_floor": -1, "stair_to_cell": Vector2i.ZERO}]
	var seg_idx := _find_segment_index(segs, _active_floor)
	if seg_idx < 0:
		_set_status("Route %s to a stairwell to reach F%d first." % [squad_hud.callsign(op_id), _active_floor + 1])
		return
	while segs.size() > seg_idx + 1:
		var dropped: Dictionary = segs.pop_back()
		_erase_floor_node_attrs(op_id, int(dropped.get("floor", 0)))
	var seg: Dictionary = segs[seg_idx]
	var start: Vector2i = seg["start"]
	var result := RoutePlanner.plan(fmap, start, waypoints)
	var cells: Array[Vector2i] = result["cells"]
	var blocked: Vector2i = result["blocked_at"]
	var took_stair := {}
	if map != null and map.floor_count > 1 and blocked == RoutePlanner.NO_CELL and not cells.is_empty():
		var stair := fmap.stair_at(_active_floor, cells[cells.size() - 1])
		if not stair.is_empty():
			took_stair = stair
	seg["cells"] = cells
	seg["stair_to_floor"] = int(took_stair.get("to_floor", -1)) if not took_stair.is_empty() else -1
	seg["stair_to_cell"] = Vector2i(int(took_stair["to_cell"][0]), int(took_stair["to_cell"][1])) if not took_stair.is_empty() else Vector2i.ZERO
	segs[seg_idx] = seg
	if not extend:
		_erase_floor_node_attrs(op_id, _active_floor)
	if not took_stair.is_empty():
		segs.append({
			"floor": int(seg["stair_to_floor"]),
			"start": seg["stair_to_cell"],
			"cells": [],
			"stair_to_floor": -1,
			"stair_to_cell": Vector2i.ZERO,
		})
	if map != null and map.floor_count > 1:
		_floor_segments[op_id] = segs
	else:
		_floor_segments.erase(op_id)
		route_cells[op_id] = cells
	_selected_node = RoutePlanner.NO_CELL
	squad_hud.touch_operative(op_id)
	_compile_route(op_id)
	if blocked != RoutePlanner.NO_CELL:
		_invalid_routes[op_id] = blocked
	else:
		_invalid_routes.erase(op_id)
	_rebuild_world()
	_refresh_floor_visuals()
	var who := squad_hud.callsign(op_id)
	if blocked != RoutePlanner.NO_CELL:
		_set_status("%s route blocked at %s. Redraw to continue." % [who, _cell_name(blocked)])
	elif not took_stair.is_empty():
		var next_f := int(seg["stair_to_floor"])
		_set_active_floor(next_f)
		_set_status("%s ascended stairs to F%d! Draw F%d route." % [who, next_f + 1, next_f + 1])
	else:
		var doors := (plans[op_id] as Array).size() - (route_cells[op_id] as Array).size()
		var action_note := " · %d door action%s" % [doors, "" if doors == 1 else "s"] if doors > 0 else ""
		_set_status("%s route set · %d cells%s. Tap route cell for orders." % [who, (route_cells[op_id] as Array).size(), action_note])


func _on_operative_selected(op_id: int) -> void:
	if _active_replay_manifest != null or not squad_hud.can_select(op_id):
		return
	_selected_op = op_id
	_selected_node = RoutePlanner.NO_CELL
	for token in controller.tokens:
		token.set_selected(token.op_id == op_id)
	if SimClock.phase == SimClock.Phase.PLANNING:
		_set_phase_controls(false)
	elif SimClock.phase == SimClock.Phase.EXECUTION and tap_in != null:
		tap_in.op_id = op_id
		_haptic()
		if tutorial != null:
			tutorial.notify_tapin()
		_refresh_command_points()
		if world.has_suspended_plan(op_id):
			_set_status("%s · Tap to redirect or REL AI to resume." % squad_hud.callsign(op_id))
		else:
			_set_status("TAP-IN %s · Tap a cell to redirect (1 CP)." % squad_hud.callsign(op_id))


func _on_execution_cell_tapped(cell: Vector2i) -> void:
	if _active_replay_manifest != null or SimClock.phase != SimClock.Phase.EXECUTION or _result_view != null or world == null or tap_in == null:
		return
	if _lan_input_blocked():
		_set_status(lockstep.sync_error if lockstep != null and lockstep.sync_error != "" else "LAN disconnected. Return to the lobby.")
		return
	var fmap := world.map_on_floor(_active_floor)
	if not fmap.in_bounds(cell) or fmap.is_solid(cell):
		return
	var target_id := tap_in.op_id if tap_in.op_id >= 0 else (_selected_op if _selected_op >= 0 else 0)
	var target_op: SimOperative = null
	for o in world.operatives:
		if o.id == target_id and o.faction_id == local_faction_id:
			target_op = o
			break
	if target_op == null or target_op.floor_idx != _active_floor:
		return
	if not squad_hud.can_select(target_id):
		return
	if world.tapin_handoff_remaining(target_id) > 0:
		_set_status("Radio handoff in progress.")
	elif tap_in.ingest_cell_target(target_op, cell):
		_set_status("TAP-IN queued: %s → %s" % [squad_hud.callsign(target_op.id), _cell_name(cell)])
	elif not world.can_reach_redirect(target_op, cell):
		_set_status("No open path to %s. Tap a reachable cell." % _cell_name(cell))
	elif world.tapin_points_for(target_id) <= 0:
		_set_status("No Command Points left for Tap-In.")
	else:
		_set_status("Tap-In on cooldown for %s." % squad_hud.callsign(target_op.id))


func _on_route_node_tapped(cell: Vector2i) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _result_view != null or _lan_committed:
		return
	var fmap := world.map_on_floor(_active_floor) if world != null else map
	if not fmap.in_bounds(cell):
		return
	if _aim_button.button_pressed and _selected_node != RoutePlanner.NO_CELL:
		fof_gizmo.snap_bearing_from_world(GridUtil.cell_center_px(cell))
		return
	if _scan_mode:
		var vis := int(TacticalScanner.Visibility.LIVE)
		if world != null and _active_floor == 0 and world.overlay_get(&"fog", cell) >= 255:
			vis = int(TacticalScanner.Visibility.UNSEEN)
		var report := TacticalScanner.inspect_cell(fmap, world, _active_floor, cell, vis)
		var r_lines: Array[String] = report.get("lines", [])
		var summary := String(report.get("title", "SCAN"))
		if not r_lines.is_empty():
			summary += " | " + r_lines[0]
		_set_status("SCAN: " + summary)
		return
	if controller != null and (controller.tap_to_cell_mode or view3d.is_active()):
		for i in range(spawn_cells.size()):
			if not squad_hud.can_select(i):
				continue
			if _planning_cell_for_op(i, _active_floor) == cell:
				if not _find_segment_on_floor(i, _active_floor).is_empty() or _active_floor == 0:
					squad_hud.touch_operative(i)
					_selected_node = cell if _has_route_node(i, cell) else RoutePlanner.NO_CELL
					_set_phase_controls(false)
					if _selected_node != RoutePlanner.NO_CELL:
						_show_selected_node()
					return
		var tap_op := _selected_op if _selected_op >= 0 else 0
		if tap_op < 0 or tap_op >= spawn_cells.size():
			tap_op = 0
		var other_op := -1
		for i in range(spawn_cells.size()):
			if i != tap_op and squad_hud.can_select(i) and _has_route_node(i, cell):
				other_op = i
				break
		if other_op >= 0:
			squad_hud.touch_operative(other_op)
			_selected_node = cell
			_set_phase_controls(false)
			_show_selected_node()
			return
		if not _has_route_node(tap_op, cell) and not fmap.is_solid(cell):
			var leg := _current_leg_cells(tap_op, _active_floor)
			var tail := leg[leg.size() - 1] if not leg.is_empty() else _planning_cell_for_op(tap_op, _active_floor)
			# M18: planning-phase tap extension — the extended waypoints are
			# committed via RoutePlanner.plan, which injects a breach action
			# for solid door cells, so the extension may route through a
			# closed door (through_doors=true).
			var step_path := GridPathfinder.find_path(fmap, tail, cell, true)
			if step_path.size() >= 2:
				var wps: Array[Vector2i] = []
				for c in leg:
					wps.append(c)
				for idx in range(1, step_path.size()):
					wps.append(step_path[idx])
				_on_route_committed(tap_op, wps, true)
				return
	_selected_node = RoutePlanner.NO_CELL
	if _has_route_node(_selected_op, cell):
		_selected_node = cell
	else:
		for op_id in range(spawn_cells.size()):
			if squad_hud.can_select(op_id) and _has_route_node(op_id, cell):
				squad_hud.touch_operative(op_id)
				_selected_node = cell
				break
	_set_phase_controls(false)
	if _selected_node != RoutePlanner.NO_CELL:
		_show_selected_node()


func _current_leg_cells(op_id: int, floor_idx: int) -> Array[Vector2i]:
	if _floor_segments.has(op_id):
		var seg := _find_segment_on_floor(op_id, floor_idx)
		var out: Array[Vector2i] = []
		if not seg.is_empty():
			for c in seg.get("cells", []):
				out.append(c as Vector2i)
		return out
	var out2: Array[Vector2i] = []
	if floor_idx == 0 and route_cells.has(op_id):
		for c in route_cells[op_id]:
			out2.append(c as Vector2i)
	return out2


func _has_route_node(op_id: int, cell: Vector2i) -> bool:
	if _floor_segments.has(op_id):
		var seg := _find_segment_on_floor(op_id, _active_floor)
		if seg.is_empty():
			return false
		var leg: Array = seg.get("cells", [])
		return not leg.is_empty() and (cell == seg["start"] or leg.has(cell))
	if _active_floor != 0 or not route_cells.has(op_id):
		return false
	var cells: Array[Vector2i] = route_cells[op_id]
	return not cells.is_empty() and (cell == spawn_cells[op_id] or cells.has(cell))


func _show_selected_node() -> void:
	var summary := node_summary(_selected_op, _selected_node)
	var detail := "Set orders below or a WAIT code." if summary.is_empty() else summary
	_set_status("%s · %s · %s" % [squad_hud.callsign(_selected_op), _cell_name(_selected_node), detail])
	_refresh_node_menu()


func node_order(op_id: int, cell: Vector2i) -> Dictionary:
	var orders: Dictionary = _route_orders.get(op_id, {})
	var k3 := Vector3i(cell.x, cell.y, _active_floor)
	if orders.has(k3):
		return orders[k3]
	if _active_floor == 0 and orders.has(cell):
		return orders[cell]
	return {}


func node_summary(op_id: int, cell: Vector2i) -> String:
	var parts := PackedStringArray()
	var order := node_order(op_id, cell)
	if order.has("stance"):
		parts.append(String(order["stance"]).to_upper())
	if order.has("mode"):
		parts.append(String(order["mode"]).to_upper())
	if order.has("fof"):
		parts.append(_facing_label(int(order["fof"])))
	var waits: Dictionary = _route_waits.get(op_id, {})
	var w_val: Variant = RoutePlanner._node_entry(waits, cell, _active_floor, false)
	if w_val != null:
		parts.append("WAIT " + String(w_val).to_upper())
	if order.has("action"):
		parts.append(_action_label(int(order["action"])))
	return " · ".join(parts)


static func _facing_label(bearing: int) -> String:
	if bearing < 0:
		return "FACE FREE"
	if bearing == 0:
		return "FACE E"
	if bearing == 90:
		return "FACE S"
	if bearing == 180:
		return "FACE W"
	if bearing == 270:
		return "FACE N"
	return "FACE %d" % bearing


static func _action_label(kind: int) -> String:
	if kind == int(AgentCommand.ActionKind.FLASHBANG):
		return "FLASHBANG"
	if kind == int(AgentCommand.ActionKind.FRAG):
		return "FRAG"
	if kind == int(AgentCommand.ActionKind.TEAR_GAS):
		return "GAS"
	if kind == int(AgentCommand.ActionKind.LOCKPICK):
		return "LOCKPICK"
	if kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM):
		return "CAM"
	if kind == int(AgentCommand.ActionKind.SMOKE):
		return "SMOKE"
	return "ACTION"


func _build_node_menu(settings: Dictionary) -> void:
	_node_menu = PanelContainer.new()
	_node_menu.name = "NodeMenu"
	_node_menu.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_node_menu.add_child(col)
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
			var b := UiKit.button(String(opt[0]), _set_node_order.bind(String(row[1]), opt[1]), settings)
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(0, NODE_BUTTON_PX)
			b.add_theme_font_size_override("font_size", 18)
			b.clip_text = true
			b.name = "Node_%s_%s" % [String(row[1]), String(opt[0])]
			_node_buttons[b.name] = [String(row[1]), opt[1], b]
			line.add_child(b)
		col.add_child(line)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	_aim_button = UiKit.button("AIM", _toggle_aim, settings)
	_aim_button.name = "Node_aim"
	_aim_button.toggle_mode = true
	_aim_button.custom_minimum_size = Vector2(0, NODE_BUTTON_PX)
	_aim_button.add_theme_font_size_override("font_size", 18)
	bottom_row.add_child(_aim_button)
	var clear_btn := UiKit.button("CLEAR NODE", _clear_node, settings)
	clear_btn.name = "Node_clear"
	clear_btn.custom_minimum_size = Vector2(0, NODE_BUTTON_PX)
	clear_btn.add_theme_font_size_override("font_size", 18)
	clear_btn.clip_text = true
	bottom_row.add_child(clear_btn)
	var done_btn := UiKit.button("DONE", _dismiss_node_menu, settings)
	done_btn.name = "Node_done"
	done_btn.custom_minimum_size = Vector2(0, NODE_BUTTON_PX)
	done_btn.add_theme_font_size_override("font_size", 18)
	done_btn.clip_text = true
	bottom_row.add_child(done_btn)
	col.add_child(bottom_row)
	_hud_canvas.add_child(_node_menu)
	_node_menu.minimum_size_changed.connect(_place_node_menu)


func _toggle_aim() -> void:
	_refresh_node_menu()
	if _aim_button.button_pressed:
		_set_status("Tap a map cell to set the field of fire. Tap AIM again to cancel.")
	else:
		_show_selected_node()


func _on_bearing_selected(deg: int) -> void:
	_aim_button.set_pressed_no_signal(false)
	if node_order(_selected_op, _selected_node).get("fof", -1) != deg:
		_set_node_order("fof", deg)
	else:
		_show_selected_node()


func _dismiss_node_menu() -> void:
	_selected_node = RoutePlanner.NO_CELL
	_set_phase_controls(false)
	_set_status(_planning_hint())


func _set_node_order(key: String, value: Variant) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _result_view != null or _selected_node == RoutePlanner.NO_CELL or _lan_committed:
		return
	var orders: Dictionary = _route_orders.get(_selected_op, {})
	var k: Variant = _node_storage_key(_selected_node)
	var order: Dictionary = orders.get(k, {})
	if order.has(key) and order[key] == value:
		order.erase(key)
	else:
		order[key] = value
	if order.is_empty():
		orders.erase(k)
	else:
		orders[k] = order
	_route_orders[_selected_op] = orders
	_compile_route(_selected_op)
	_refresh_routes_3d()
	_rebuild_world()
	_show_selected_node()


func _clear_node() -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _selected_node == RoutePlanner.NO_CELL or _result_view != null or _lan_committed:
		return
	var k: Variant = _node_storage_key(_selected_node)
	var orders: Dictionary = _route_orders.get(_selected_op, {})
	orders.erase(k)
	if _active_floor == 0:
		orders.erase(_selected_node)
	_route_orders[_selected_op] = orders
	var waits: Dictionary = _route_waits.get(_selected_op, {})
	waits.erase(k)
	if _active_floor == 0:
		waits.erase(_selected_node)
	_route_waits[_selected_op] = waits
	_compile_route(_selected_op)
	_refresh_routes_3d()
	_rebuild_world()
	_show_selected_node()


func _refresh_node_menu() -> void:
	if _node_menu == null:
		return
	var menu_open := SimClock.phase == SimClock.Phase.PLANNING and _result_view == null and _selected_node != RoutePlanner.NO_CELL
	_node_menu.visible = menu_open
	var aiming := menu_open and _aim_button.button_pressed
	for row in _node_menu.get_child(0).get_children():
		if row != _aim_button.get_parent():
			row.visible = not aiming
	_aim_button.text = "CANCEL AIM" if aiming else "AIM"
	if not menu_open:
		_aim_button.set_pressed_no_signal(false)
		if fof_gizmo != null:
			fof_gizmo.set_target(RoutePlanner.NO_CELL, -1)
		return
	var order := node_order(_selected_op, _selected_node)
	if fof_gizmo != null:
		fof_gizmo.set_target(_selected_node, int(order.get("fof", -1)))
		fof_gizmo.visible = not view3d.is_active()
	for key in _node_buttons:
		var entry: Array = _node_buttons[key]
		var b: Button = entry[2]
		b.set_pressed_no_signal(order.has(String(entry[0])) and order[String(entry[0])] == entry[1])


func _compile_route(op_id: int) -> void:
	_preview_dirty = true
	overlay.set_ghost_preview({})
	var waits: Dictionary = _route_waits.get(op_id, {})
	var orders: Dictionary = _route_orders.get(op_id, {})
	if _floor_segments.has(op_id):
		var segs: Array = _floor_segments[op_id]
		var all_cells: Array[Vector2i] = []
		for seg in segs:
			for c in seg.get("cells", []):
				all_cells.append(c as Vector2i)
		route_cells[op_id] = all_cells
		plans[op_id] = RoutePlanner.compile_multi_floor(world.floor_maps, segs, waits, orders)
	else:
		var cells: Array[Vector2i] = route_cells[op_id]
		plans[op_id] = RoutePlanner.compile_commands(map, spawn_cells[op_id], cells, waits, orders)
	controller.show_waits(op_id, _marks_on_floor(op_id, _active_floor))


static func _cell_name(cell: Vector2i) -> String:
	return "%s%02d" % [MapRenderer.col_letter(cell.x), cell.y + 1]


func _resolve_mission_seed() -> int:
	if _mission_seed != 0:
		return _mission_seed
	# 2P agreement wins: host and client must run the same dice, so a
	# config seed is never re-rolled on either side.
	if two_player_config.has("seed"):
		_mission_seed = maxi(1, int(two_player_config.get("seed", 0)))
	else:
		# Explicit replay/verification hook: launching planning with a
		# "mission_seed" router param replays that exact mission. The
		# param is consumed here so it cannot leak into a later mission.
		var param_seed := int(ScreenRouter.get_param("mission_seed", 0))
		ScreenRouter.clear_param("mission_seed")
		_mission_seed = param_seed if param_seed > 0 else DeterministicRng.random_seed()
	_refresh_seed_label()
	return _mission_seed


func _refresh_seed_label() -> void:
	if _seed_label != null:
		_seed_label.text = "MISSION SEED %d" % _mission_seed
		if _plan_deadline_msec > 0:
			_seed_label.text = "P%d · PLAN %d:%02d   ·   %s" % [local_faction_id + 1, _plan_seconds_left / 60, _plan_seconds_left % 60, _seed_label.text]


func _refresh_command_points() -> void:
	if _cpu_label != null and world != null:
		_cpu_label.text = "CP %d/%d" % [world.tapin_points_for(_selected_op), SimConstants.TAPIN_COMMAND_POINTS_MAX]
		var cooldown := maxi(world.tapin_cooldown_for(_selected_op), int(world.tapin_unit_cooldowns.get(_selected_op, 0)))
		if world.has_suspended_plan(_selected_op):
			var left := int(world.tapin_bursts[_selected_op])
			_cpu_label.text += "\nHANDOFF" if world.tapin_handoff_remaining(_selected_op) > 0 else "\nLIVE %.1fs" % (left * SimWorld.DT)
		elif cooldown > 0:
			_cpu_label.text += "\nCD %.1fs" % (cooldown * SimWorld.DT)


func _rebuild_world() -> void:
	var seed_val := _resolve_mission_seed()
	world.setup(map, seed_val, mission_difficulty)
	world.squad_config = squads
	if tap_in != null:
		tap_in.world = world
	_reached_checkpoints.clear()
	renderer.setup(world.map_on_floor(_active_floor))
	if props != null:
		props.map = world.map_on_floor(_active_floor)
		props.rebuild()
	_populate_world()
	_sync_tokens()
	if squad_hud != null:
		squad_hud.refresh(world)
	if view3d != null:
		view3d.decals.clear()
		view3d.vfx.clear(_active_floor * WorldView3D.FLOOR_RISE)
		# Editing an order leaves the map intact. The view detects door
		# changes on reset and rebuilds geometry only when needed.
		view3d.sync_from_world(world, _active_floor, local_faction_id)


func _set_phase_controls(executing: bool) -> void:
	var result_visible := _result_view != null
	var replaying := _active_replay_manifest != null
	var waiting := _lan_committed and not executing
	_tool_bar.visible = not result_visible
	if _reset_button != null:
		_reset_button.disabled = _vault_watch or _lan_committed
	if not executing and view3d != null and view3d.is_active():
		view3d.release_follow()
	if _menu_button != null:
		_menu_button.visible = not result_visible
	if _status_label != null:
		_status_label.visible = not result_visible and (tutorial == null or not tutorial.active)
	if _seed_label != null:
		_seed_label.visible = not result_visible and (tutorial == null or not tutorial.active)
	if _hud != null:
		_hud.visible = not result_visible
	if squad_hud != null:
		squad_hud.visible = not result_visible
		var selectable: Array[int] = []
		if executing and _is_pass_play() and _is_pvp():
			selectable = _turn_ops(local_faction_id)
		elif _is_lan() or (_is_pass_play() and not executing):
			selectable = _turn_ops(_lan_side() if _is_lan() else _pass_play_stage)
		squad_hud.set_selectable(selectable, not (result_visible or waiting or replaying))
	_refresh_command_points()
	if _execute_button != null:
		_execute_button.disabled = executing or result_visible or waiting
		if _is_pass_play() and _is_pvp() and executing and not replaying:
			_execute_button.text = "TO P%d" % (2 - local_faction_id)
			_execute_button.disabled = result_visible
		elif _is_pass_play() and not executing:
			_execute_button.text = "COMMIT P1" if _pass_play_stage == 0 else "EXEC P2"
		else:
			_execute_button.text = "EXECUTE"
	if _mode_button != null:
		_mode_button.visible = not result_visible
		_mode_button.disabled = result_visible or replaying or waiting
		if executing:
			_mode_button.text = "REL AI"
		elif controller != null:
			_mode_button.text = "TAP" if controller.tap_to_cell_mode or view3d.is_active() else "DRAW"
	if _floor_button != null:
		_floor_button.visible = (map != null and map.floor_count > 1) and not result_visible
	if _auto_button != null:
		_auto_button.visible = not executing and not result_visible and not waiting
	if _ghost_button != null:
		_ghost_button.visible = not executing and not result_visible and not waiting
	if _landmark_button != null:
		_landmark_button.visible = not result_visible
	if _view_bar != null:
		_view_bar.visible = not result_visible
	if _view_button != null:
		_view_button.visible = not result_visible
		_view_button.disabled = result_visible
		_view_button.text = "2D" if view3d.is_active() else "2.5D"
	var code_buttons := [_alpha_button, _bravo_button, _charlie_button, _delta_button]
	for i in range(code_buttons.size()):
		var b: Button = code_buttons[i]
		if b != null:
			b.disabled = replaying or result_visible or _lan_input_blocked() or (not executing and _selected_node == RoutePlanner.NO_CELL)
			var names := ["ALPHA", "BRAVO", "CHARLIE", "DELTA"]
			b.text = names[i]
	if controller != null:
		controller.routing_enabled = not executing and not result_visible and not waiting and not view3d.is_active()
	if view3d != null and view3d.camera != null:
		view3d.camera._hud.visible = view3d.is_active() and not result_visible
	_refresh_node_menu()


func _on_tutorial_closed() -> void:
	if _status_label != null:
		_status_label.visible = true
	if _seed_label != null:
		_seed_label.visible = true


func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.visible = tutorial == null or not tutorial.active


func _load_mission_targets() -> void:
	_checkpoints.clear()
	_exits.clear()
	for fl in range(map.floor_count):
		var fm := map.slice_map(fl)
		for objective in fm.objectives:
			var cell := MapEditorValidator.cell_of(objective.get("cell", []))
			var c3 := Vector3i(cell.x, cell.y, fl)
			if fm.in_bounds(cell) and not _checkpoints.has(c3):
				_checkpoints.append(c3)
		for zone in fm.extraction_zones:
			for entry in zone.get("cells", []):
				var cell := MapEditorValidator.cell_of(entry)
				var c3 := Vector3i(cell.x, cell.y, fl)
				if fm.in_bounds(cell) and not _exits.has(c3):
					_exits.append(c3)


func _planning_hint() -> String:
	if _is_extraction():
		return "Copy intel at a checkpoint. Take that operative to an amber exit."
	if _is_pvp():
		if local_faction_id == 1:
			return "P2 · Defend the checkpoints or eliminate the breachers."
		return "P1 · Secure the checkpoints and reach an exit, or eliminate the defenders."
	if _checkpoints.is_empty() and _exits.is_empty():
		return "Ground-floor practice. " + ROUTE_HINT
	var goal := "Reach the marked checkpoints. " if not _checkpoints.is_empty() else ""
	if not _exits.is_empty():
		goal += "Finish a route at an amber exit. "
	if map != null and map.floor_count > 1:
		goal = ("Multi-floor (%dF). Route to cyan stair tiles. " % map.floor_count) + goal
	return goal + ROUTE_HINT


func _maybe_aar() -> void:
	if world.pvp != null:
		if world.pvp.winner != PvpMatch.PLAYING:
			var standing := 0
			for op in world.operatives:
				if op.is_alive():
					standing += 1
			var won := world.pvp.winner == _lan_side() if _is_lan() else world.pvp.winner != PvpMatch.DRAW
			_show_result(won, world.pvp.reason, standing)
		return
	var alive := 0
	var halted := false
	var at_exit := false
	for op in world.operatives:
		if op.is_alive():
			alive += 1
		halted = halted or op.halted
		var cell := GridUtil.cell_of(op.pos)
		var c3 := Vector3i(cell.x, cell.y, op.floor_idx)
		at_exit = at_exit or (op.is_alive() and op.done and _exits.has(c3))
	var rules := MissionRules.evaluate(world)
	if bool(rules.get("failed", false)):
		_show_result(false, String(rules.get("reason", "ROE violation.")), alive, true)
		return
	if world.special_objects != null and world.special_objects.any_detonated():
		_show_result(false, "Explosive device detonated before defusal.", alive, halted)
		return
	if world.victory != null and world.victory.status == &"defeat":
		_show_result(false, _victory_defeat_reason(world.victory.reason), alive, halted)
		return
	if alive == 0:
		_show_result(false, "No operatives remaining.", alive, halted)
	elif world.routes_settled() and not world.special_objects.interaction_active and not (world.victory != null and world.victory.evaluate(world).status == &"defeat"):
		var special_done := world.special_objects == null or world.special_objects.incomplete_count() == 0
		var complete := not halted and special_done and _reached_checkpoints.size() == _checkpoints.size() and (_exits.is_empty() or at_exit)
		var reason := "All routes completed."
		if halted:
			reason = "An operative halted before completing the plan."
		elif not special_done:
			reason = "One or more special objectives were not completed."
		elif _reached_checkpoints.size() != _checkpoints.size():
			reason = "One or more checkpoints were missed."
		elif not _exits.is_empty() and not at_exit:
			reason = "No operative finished at an exit."
		_show_result(complete, reason, alive, halted)


func _victory_defeat_reason(reason: StringName) -> String:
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


func _next_campaign_map() -> String:
	var idx := CampaignScreen.MISSION_PATHS.find(map_source)
	if idx >= 0 and idx + 1 < CampaignScreen.MISSION_PATHS.size():
		return CampaignScreen.MISSION_PATHS[idx + 1]
	return ""


func _remapped_op_store(store: Dictionary, remap: Dictionary) -> Dictionary:
	var out := {}
	for old_id in store.keys():
		if remap.has(old_id):
			out[remap[old_id]] = store[old_id]
	return out


func _drop_kia_from_deployment() -> bool:
	if mission_loadout.is_empty() or map_source == "" or map_source == GREYBOX_SOURCE or map_source == "editor_buffer" or not two_player_config.is_empty():
		return false
	var ps := ProgressionSave.load_from_disk()
	var by_id: Dictionary = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var keep: Array[int] = []
	var survivors: Array = []
	for i in range(mission_loadout.size()):
		var cfg: Dictionary = mission_loadout[i]
		var oid := int(cfg.get("operative_id", cfg.get("roster_id", -1)))
		var profile: UnitProfile = by_id.get(oid)
		if profile != null and profile.status == &"kia":
			continue
		keep.append(i)
		survivors.append(cfg)
	if keep.size() == mission_loadout.size():
		return false
	var remap := {}
	var new_spawns: Array[Vector2i] = []
	for new_id in range(keep.size()):
		remap[keep[new_id]] = new_id
		new_spawns.append(spawn_cells[keep[new_id]])
	mission_loadout = survivors
	spawn_cells = new_spawns
	plans = _remapped_op_store(plans, remap)
	route_cells = _remapped_op_store(route_cells, remap)
	_floor_segments = _remapped_op_store(_floor_segments, remap)
	_route_waits = _remapped_op_store(_route_waits, remap)
	_route_orders = _remapped_op_store(_route_orders, remap)
	_invalid_routes = _remapped_op_store(_invalid_routes, remap)
	_selected_op = int(remap.get(_selected_op, 0)) if not keep.is_empty() else -1
	var fresh := SquadConfig.new()
	for i in range(mission_loadout.size()):
		fresh.add_member(_assigned_squad_for(i), i)
	for i in range(mission_loadout.size()):
		var entry: Dictionary = mission_loadout[i]
		if bool(entry.get("leader", false)):
			var sq := _assigned_squad_for(i)
			fresh.promote(sq, i)
			var skills: Dictionary = entry.get("skills", {})
			fresh.set_leader_leadership(sq, int(skills.get("leadership", 50)))
	squads = fresh
	if squad_hud != null:
		squad_hud.squads = fresh
	return true


func _deployed_kia_names() -> Array[String]:
	var out: Array[String] = []
	if map_source == "" or map_source == GREYBOX_SOURCE or map_source == "editor_buffer" or not two_player_config.is_empty():
		return out
	var ps := ProgressionSave.load_from_disk()
	var by_id: Dictionary = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var ids: Array[int] = []
	for cfg_value in mission_loadout:
		var cfg: Dictionary = cfg_value
		ids.append(int(cfg.get("operative_id", cfg.get("roster_id", -1))))
	for id in ids:
		var profile: UnitProfile = by_id.get(id)
		if profile != null and profile.status == &"kia":
			var name := String(profile.codename).to_upper()
			if not out.has(name):
				out.append(name)
	return out


func _update_deployed_profiles(ps: ProgressionSave, pool: int, s_rank: bool) -> int:
	# Simulation IDs are positions in the deployment, not roster IDs.
	var by_id: Dictionary[int, UnitProfile] = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var defaults := {}
	for profile in ArmoryScreen.default_roster():
		defaults[profile.operative_id] = profile
	var recipients: Array[UnitProfile] = []
	for op in world.operatives:
		var id := op.id
		if not mission_loadout.is_empty():
			if op.id < 0 or op.id >= mission_loadout.size():
				continue
			var entry: Dictionary = mission_loadout[op.id]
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


func _show_result(complete: bool, reason: String, alive: int, halted: bool = false, replay_verified: bool = false) -> void:
	var replaying := _active_replay_manifest != null
	var grading := {}
	var letter := ""
	if replaying:
		_last_manifest = _active_replay_manifest
	else:
		if tutorial != null:
			tutorial.notify_mission_end()
		if not _is_lan() or not lockstep.finishing():
			_last_manifest = ReplayRecorder.capture(world, _initial_snapshot, world.go_code_stream, world.override_stream, map_source.get_file().get_basename())
		if _is_lan() and not lockstep.result_confirmed:
			lockstep.submit_result(_last_manifest)
			_set_status("Confirming the result with the other device…")
			_hud.visible = false
			squad_hud.set_selectable([], false)
			_mode_button.disabled = true
			return
		if not _is_2p():
			grading = MissionGrading.new().grade(world, complete)
			letter = MissionGrading.letter_for(complete, alive == world.operatives.size(), halted)
			if _event_bus != null:
				_event_bus.mission_completed.emit(StringName(letter))
	var rp_earned := int(grading.get("rp", 0))
	# PR-G (M22) — save policy (Glenn's call, adopted default): a failed
	# mission banks the independently-computed partial credit (hostage /
	# extraction RP actually earned — MissionGrading.grade's rp_banked)
	# and XP is split across the squad instead of every operative
	# receiving the full RP as XP. Practice/greybox and two-player
	# missions still persist nothing; the per-map letter is still
	# recorded only on completion, so a failed retry never overwrites
	# an earned grade with an F. Banking goes through the PR-F save
	# path (ProgressionSave.save_to_disk: atomic write, versioned
	# backups); nothing here bypasses it. rp_banked / rp_forfeited
	# below describe what actually persisted, so the AAR can show
	# banked vs. forfeited honestly (0 banked when the gate did not run).
	var rp_banked := 0
	var rp_forfeited := rp_earned
	var xp_recipients := 0
	var save_failed := false
	if not replaying and map_source != "" and map_source != GREYBOX_SOURCE and map_source != "editor_buffer" and two_player_config.is_empty():
		rp_banked = int(grading.get("rp_banked", rp_earned))
		rp_forfeited = int(grading.get("rp_forfeited", 0))
		var ps := ProgressionSave.load_from_disk()
		ps.campaign_state["total_rp"] = int(ps.campaign_state.get("total_rp", 0)) + rp_banked
		if complete:
			ps.campaign_state[map_source] = letter
		xp_recipients = _update_deployed_profiles(ps, rp_banked, complete and letter == "S")
		if not ps.save_to_disk():
			save_failed = true
			rp_banked = 0
			rp_forfeited = rp_earned
			xp_recipients = 0
	_result_view = AarScreen.new()
	_result_view.name = "OperationResult"
	_result_view.result = {
		"replay": replaying,
		"replay_verified": replay_verified,
		"two_player": _is_2p(),
		"can_replan": not _vault_watch and not _is_lan(),
		"completed": complete,
		"practice": _checkpoints.is_empty() and _exits.is_empty(),
		"reason": reason,
		"reached": _reached_checkpoints.size(),
		"checkpoints": _checkpoints.size(),
		"alive": alive,
		"operatives": world.operatives.size(),
		"ticks": world.tick,
		"seed": _mission_seed,
		"grade": letter,
		"rp": rp_earned,
		"rp_banked": rp_banked,
		"rp_forfeited": rp_forfeited,
		"save_failed": save_failed,
		"xp_pool": rp_banked if xp_recipients > 0 else 0,
		"xp_recipients": xp_recipients,
		"next_map_path": "" if replaying or _is_2p() else _next_campaign_map(),
		"journal": world.journal.duplicate(true),
	}
	if world.pvp != null and not replaying:
		_result_view.result["winner"] = world.pvp.winner
		_result_view.result["local_side"] = _lan_side() if _is_lan() else -1
		var survivors := [0, 0]
		for op in world.operatives:
			if op.is_alive():
				survivors[op.faction_id] += 1
		_result_view.result["survivors"] = survivors
	_result_view.retry_requested.connect(_on_reset_pressed)
	_result_view.leave_requested.connect(_go_back)
	_result_view.scrub_requested.connect(scrub_replay_to_tick)
	_result_view.replay_requested.connect(_on_replay_requested)
	_result_view.save_replay_requested.connect(_on_save_replay_requested)
	_result_view.next_mission_requested.connect(_on_next_mission)
	_hud_canvas.add_child(_result_view)
	SimClock.reset_to_planning()
	_set_phase_controls(false)


func _on_next_mission(next_path: String) -> void:
	ScreenRouter.set_param("map_path", next_path)
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.CAMPAIGN))
	ScreenRouter.goto_stage(ScreenRouter.Stage.PREP)


func scrub_replay_to_tick(target_tick: int) -> void:
	if _last_manifest == null or world == null:
		return
	if fog != null:
		fog.reset_fog()
	if overlay != null:
		overlay.reset()
	if vfx != null:
		vfx.clear()
	var steps := clampi(target_tick, 0, _last_manifest.terminal_tick)
	ReplayPlayer.replay_into(world, _last_manifest.initial_snapshot, _last_manifest.input_stream, steps)
	var subject := world._find_operative_by_id(_selected_op)
	if subject == null and not world.operatives.is_empty():
		subject = world.operatives[0]
	_set_active_floor(subject.floor_idx if subject != null else 0)
	_update_fog()
	_refresh_command_points()
	if squad_hud != null:
		squad_hud.refresh(world)
	if view3d != null:
		view3d.decals.clear()
		view3d.vfx.clear(_active_floor * WorldView3D.FLOOR_RISE)
		view3d.sync_from_world(world, _active_floor, local_faction_id)


func _on_replay_requested() -> void:
	if _last_manifest == null:
		return
	if _result_view != null:
		var rv := _result_view
		_result_view = null
		rv.visible = false
		rv.queue_free()
	_active_floor = 0
	if controller != null:
		controller.active_floor = 0
		controller.map = world.map_on_floor(0)
	if _floor_button != null and map != null:
		_floor_button.text = "F1/%d" % map.floor_count
	scrub_replay_to_tick(0)
	_start_replay(_last_manifest)


func _start_replay(manifest: ReplayManifest) -> void:
	_plan_deadline_msec = 0
	_active_replay_manifest = manifest
	_replay_events = ReplayPlayer.manifest_events(manifest)
	_replay_cursor = 0
	_reached_checkpoints.clear()
	_pending_go_codes.clear()
	_pending_pass_codes.clear()
	_active_floor = 0
	if controller != null:
		controller.routing_enabled = false
		controller.controllable_ops.clear()
		controller.map = world.map_on_floor(0)
	SimClock.start_execution()
	_sync_tokens()
	if squad_hud != null:
		squad_hud.refresh(world)
	_refresh_seed_label()
	_set_phase_controls(true)
	_update_fog()
	_follow_execution_camera(true)
	_set_status("REPLAY · WATCHING (%d ticks)" % manifest.terminal_tick)


func _on_save_replay_requested() -> void:
	if _result_view == null:
		return
	if _last_manifest == null:
		_result_view.set_save_status("NOTHING TO SAVE")
		return
	var res := ReplayStore.save_manifest(_last_manifest)
	if bool(res.get("ok", false)):
		_result_view.set_save_status("SAVED: " + String(res.get("id", "")))
	else:
		_result_view.set_save_status("SAVE REJECTED: " + String(res.get("reason", "error")))


func _populate_world() -> void:
	for i in range(spawn_cells.size()):
		var plan: Array[AgentCommand] = []
		if plans.has(i):
			for cmd in plans[i]:
				plan.append(cmd)
		var op := world.add_operative(i, spawn_cells[i], plan, 0)
		if _is_pvp() and i >= 2:
			op.faction_id = 1
		if _is_2p():
			# Stable player slots persist in the replay; ENet IDs vary by run.
			op.owner_peer_id = 0 if i < 2 else 1
		if i < mission_loadout.size():
			var cfg: Dictionary = mission_loadout[i]
			op.armor_class = StringName(String(cfg.get("armor_class", "light")))
			op.heartbeat_radius = int(cfg.get("heartbeat_radius", 0))
			world.combat.calibers[op.id] = StringName(String(cfg.get("caliber", "5.56")))
			var sk_raw: Variant = cfg.get("skills", {})
			if typeof(sk_raw) == TYPE_DICTIONARY:
				var sk: Dictionary = sk_raw as Dictionary
				for sk_k in sk.keys():
					op.skills[StringName(String(sk_k))] = int(sk[sk_k])
				var sq_name := _assigned_squad_for(i)
				if squads.is_leader(sq_name, i) and sk.has("leadership"):
					squads.set_leader_leadership(sq_name, int(sk["leadership"]))
			var bonus_cp := int(cfg.get("cp_bonus", 0))
			if bonus_cp > 0 and i == 0:
				world.tapin_points = maxi(world.tapin_points, SimConstants.TAPIN_COMMAND_POINTS_MAX + bonus_cp)
	if _is_pvp():
		# Only human squads compete. Campaign AI, hostage rules and timed
		# devices would otherwise help one faction on the same map.
		world.special_objects.clear()
		world.pvp = PvpMatch.new()
		world.pvp.setup(world.floor_maps, _is_extraction())
		return
	var eid := maxi(OPERATIVE_COUNT, spawn_cells.size())
	for fl in range(world.floor_maps.size()):
		var fm := world.floor_maps[fl]
		for entry in fm.ai_spawns:
			var cell := MapEditorValidator.cell_of(entry.get("cell", []))
			if fm.in_bounds(cell) and not fm.is_solid(cell):
				world.add_enemy(eid, cell, StringName(String(entry.get("archetype", ""))), float(entry.get("facing_deg", 0.0)), fl)
				world.configure_enemy_patrol(eid, entry.get("patrol", []), bool(entry.get("rand_patrol", false)))
				eid += 1
	var hid := 0
	for fl in range(world.floor_maps.size()):
		var fm := world.floor_maps[fl]
		for entry in fm.hostage_spawns:
			var hcell := MapEditorValidator.cell_of(entry)
			if fm.in_bounds(hcell) and not fm.is_solid(hcell):
				world.add_hostage(hid, hcell, fl)
				hid += 1


func _load_session_configs() -> void:
	mission_difficulty = clampi(int(ScreenRouter.get_param("mission_difficulty", int(SimConstants.Difficulty.VETERAN))), 0, 2)
	ScreenRouter.clear_param("mission_difficulty")
	var raw_loadout: Variant = ScreenRouter.get_param("mission_loadout", [])
	ScreenRouter.clear_param("mission_loadout")
	if typeof(raw_loadout) == TYPE_ARRAY:
		mission_loadout = (raw_loadout as Array).duplicate(true)
	var raw_2p: Variant = ScreenRouter.get_param("two_player_config", {})
	ScreenRouter.clear_param("two_player_config")
	if typeof(raw_2p) == TYPE_DICTIONARY:
		two_player_config = (raw_2p as Dictionary).duplicate(true)
	if _is_2p():
		mission_difficulty = int(SimConstants.Difficulty.VETERAN)
		var mode := String(two_player_config.mode)
		var equal := bool(two_player_config.get("equal_rp", true))
		var teams: Array = two_player_config.get("teams", [])
		mission_loadout = MultiplayerSetup.loadout(teams, mode, equal)
		if mission_loadout.is_empty():
			var standard := MultiplayerSetup.team(mode)
			mission_loadout = MultiplayerSetup.loadout([standard, standard], mode, true)
	if _is_lan() and _is_pvp():
		local_faction_id = _lan_side()
	if overlay != null:
		overlay.local_faction_id = local_faction_id


func _is_lan() -> bool:
	return String(two_player_config.get("transport", "")) == "lan"


func _lan_side() -> int:
	return 1 if String(two_player_config.get("role", "host")) == "client" else 0


func _is_2p() -> bool:
	return not two_player_config.is_empty()


func _is_pvp() -> bool:
	return String(two_player_config.get("mode", "")) == "pvp"


func _is_extraction() -> bool:
	return _is_pvp() and two_player_config.get("submode", "") == "extraction"


func _is_pass_play() -> bool:
	return String(two_player_config.get("transport", "")) == "pass_play"


func _assigned_squad_for(op_id: int) -> StringName:
	if _vault_watch:
		for squad in SquadConfig.SQUADS:
			if squads.members(squad).has(op_id):
				return squad
	if op_id >= 0 and op_id < mission_loadout.size():
		return StringName(String((mission_loadout[op_id] as Dictionary).get("squad", "red")))
	return SquadConfig.SQUADS[op_id % SquadConfig.SQUADS.size()]


func _resolve_spawn_cells() -> Array[Vector2i]:
	if _is_2p():
		return MultiplayerSetup.spawn_cells(map, String(two_player_config.mode), _is_extraction())
	var count := clampi(mission_loadout.size(), 2, 4) if not mission_loadout.is_empty() else OPERATIVE_COUNT
	return spawn_cells_for(map, map_source == GREYBOX_SOURCE, count)


func _turn_ops(player_idx: int) -> Array[int]:
	var out: Array[int] = []
	if not _is_2p():
		for i in range(spawn_cells.size()):
			out.append(i)
		return out
	for i in range(player_idx * 2, mini(player_idx * 2 + 2, spawn_cells.size())):
		out.append(i)
	return out


func _apply_turn_controllability() -> void:
	if controller == null:
		return
	controller.controllable_ops.clear()
	if not _is_2p() or SimClock.phase == SimClock.Phase.EXECUTION:
		local_faction_id = 0
		if squad_hud != null:
			squad_hud.active_faction_id = 0
			squad_hud.refresh(world)
		if overlay != null:
			overlay.local_faction_id = 0
		return
	var p_idx := _pass_play_stage if _is_pass_play() else _lan_side()
	var allowed := _turn_ops(p_idx)
	for op_id in allowed:
		controller.controllable_ops[op_id] = true
	if _is_pvp():
		local_faction_id = p_idx
	if squad_hud != null:
		squad_hud.active_faction_id = local_faction_id
		squad_hud.refresh(world)
		if not allowed.is_empty():
			squad_hud.selected_op = allowed[0]
			_selected_op = allowed[0]
	if overlay != null:
		overlay.local_faction_id = local_faction_id
	for i in range(spawn_cells.size()):
		var line := controller.route_line(i)
		if line != null:
			line.visible = _plan_visible(i) and not view3d.is_active()
	_sync_tokens()
	view3d.sync_from_world(world, _active_floor, local_faction_id)


func _set_pass_play_view(side: int) -> void:
	_invalidate_execute_press()
	local_faction_id = side
	_selected_op = _turn_ops(side)[0]
	_selected_node = RoutePlanner.NO_CELL
	tap_in.op_id = _selected_op
	squad_hud.active_faction_id = side
	squad_hud.selected_op = _selected_op
	squad_hud.refresh(world)
	overlay.local_faction_id = side
	overlay.reset()
	fog.reset_fog()
	controller.cancel_gesture()
	view3d.camera.cancel_gesture()
	_set_phase_controls(true)
	_set_active_floor(world.operatives[_selected_op].floor_idx)
	view3d.sync_from_world(world, _active_floor, side)
	_set_status("P%d · Your squad controls Tap-In and go-codes." % (side + 1))


func _serialize_ops_plans(op_ids: Array[int]) -> String:
	var dump := {}
	for op_id in op_ids:
		var arr := []
		for cmd in plans.get(op_id, []):
			arr.append((cmd as AgentCommand).to_dict())
		dump[str(op_id)] = arr
	return JSON.stringify(dump)


func _lan_plan(held: Array[int]) -> String:
	# Apply the receiver's checks before sharing a preview or auto-committing.
	# An empty route explicitly replaces the peer's last preview of that unit.
	var ids := _turn_ops(_lan_side())
	var routes := {}
	for id in ids:
		var one: Array[int] = [id]
		var key := str(id)
		routes[key] = []
		if not _invalid_routes.has(id) and plans.get(id, []).size() <= PeerPlan.MAX_COMMANDS:
			var text := _serialize_ops_plans(one)
			if not PeerPlan.decode(text, one, spawn_cells, world.floor_maps).is_empty():
				for command: AgentCommand in plans.get(id, []):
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


func _decode_peer_plans(text: String) -> Dictionary:
	return PeerPlan.decode(text, _turn_ops(1 - _lan_side()), spawn_cells, world.floor_maps)


func _install_peer_plans(received: Dictionary) -> void:
	for id in received:
		var route: Dictionary = received[id]
		plans[id] = route.commands
		if not _is_pvp():
			route_cells[id] = route.cells
			_route_waits[id] = route.waits
			_route_orders[id] = route.orders
			if map.floor_count > 1:
				_floor_segments[id] = route.segments
	if not _is_pvp():
		overlay.set_ghost_preview({})
		_refresh_floor_visuals()


func _sync_shared_routes() -> void:
	if _is_pvp() or not _is_lan():
		return
	if _preview_dirty and not _lan_committed:
		var held: Array[int] = []
		var text := _lan_plan(held)
		if lockstep.share_preview(text):
			_preview_dirty = false
			if not held.is_empty():
				_set_status("Only valid routes shared. Shorten or redraw blocked routes.")
	if not lockstep.peer_preview.is_empty():
		var received := _decode_peer_plans(lockstep.peer_preview)
		lockstep.peer_preview = ""
		if received.is_empty():
			lockstep.sync_error = "Invalid shared route. Return to the lobby."
			return
		_install_peer_plans(received)


func _try_start_lan() -> void:
	if not _lan_committed or SimClock.phase != SimClock.Phase.PLANNING or lockstep.sync_error != "":
		return
	if not lockstep.handshake_verified or lockstep.verified_peer_plan.is_empty():
		return
	var received := _decode_peer_plans(lockstep.verified_peer_plan)
	if received.is_empty():
		lockstep.sync_error = "Invalid peer plan. Return to the lobby."
		return
	_install_peer_plans(received)
	_rebuild_world()
	_begin_execution()


static func spawn_cells_for(m: GreyboxMap, greybox: bool, count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if greybox:
		out.append(Vector2i(2, 2))
		out.append(Vector2i(13, 2))
		return out
	for z in m.insertion_zones:
		for c in z.get("cells", []):
			var cell := MapEditorValidator.cell_of(c)
			if out.size() < count and m.in_bounds(cell) and not m.is_solid(cell) and not out.has(cell):
				out.append(cell)
	if out.is_empty():
		for y in range(m.height_cells):
			for x in range(m.width_cells):
				if out.is_empty() and not m.is_solid(Vector2i(x, y)):
					out.append(Vector2i(x, y))
	if out.is_empty():
		return out
	var queue: Array[Vector2i] = [out[0]]
	var seen := {out[0]: true}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	while out.size() < count and not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for d in dirs:
			var n: Vector2i = cur + d
			if m.in_bounds(n) and not m.is_solid(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
				if out.size() < count and not out.has(n):
					out.append(n)
	return out
