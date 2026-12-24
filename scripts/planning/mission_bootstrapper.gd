# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MissionBootstrapper
extends RefCounted


var _ctx: PlanningContext = null


func _init(ctx: PlanningContext = null) -> void:
	_ctx = ctx


func mount_world_layers() -> void:
	var root := _ctx.root_node
	_ctx.renderer = MapRenderer.new()
	_ctx.renderer.apply_palette(_ctx.tm.palette())
	_ctx.renderer.apply_theme(ThemeRegistry.for_id(_ctx.map.tileset_theme))
	_ctx.renderer.setup(_ctx.map)
	_ctx.renderer.enable_hd_tiles()
	_ctx.prop_layer = PropLayer.new()
	_ctx.prop_layer.setup(_ctx.map)
	_ctx.prop_layer.z_index = 1
	root.y_sort_enabled = true
	_ctx.renderer.z_index = 0
	root.add_child(_ctx.renderer)
	root.add_child(_ctx.prop_layer)
	_ctx.props = PropsPlacement.new()
	_ctx.props.z_index = 1
	_ctx.props.setup(_ctx.map)
	root.add_child(_ctx.props)
	_ctx.fog = FogLayer.new()
	_ctx.fog.setup(_ctx.map)
	_ctx.fog.apply_palette(_ctx.tm.palette())
	root.add_child(_ctx.fog)
	_ctx.fog.visible = false
	_ctx.overlay = TacticalOverlay.new()
	_ctx.overlay.local_faction_id = _ctx.local_faction_id
	_ctx.overlay.z_index = 2
	_ctx.overlay.apply_palette(_ctx.tm.palette())
	root.add_child(_ctx.overlay)
	_ctx.vfx = TacticalVfx.new()
	_ctx.vfx.z_index = 3
	root.add_child(_ctx.vfx)
	_ctx.prep_flow = MissionPrepFlow.new()
	root.add_child(_ctx.prep_flow)
	_ctx.tap_in = TapInController.new()
	root.add_child(_ctx.tap_in)
	_ctx.lockstep = ScreenRouter.get_param("lan_session") as LockstepSession
	ScreenRouter.clear_param("lan_session")
	if _ctx.lockstep == null:
		_ctx.lockstep = LockstepSession.new()
		root.add_child(_ctx.lockstep)
	else:
		_ctx.lockstep.reparent(root)
	_ctx.tap_in.lockstep = _ctx.lockstep
	if not _ctx.vault_watch:
		load_session_configs()
		_ctx.spawn_cells = resolve_spawn_cells()
		if _ctx.is_lan():
			_ctx.lockstep.assign_operators(_ctx.turn_ops(_ctx.lan_side()), _ctx.turn_ops(1 - _ctx.lan_side()))
	for i in range(_ctx.spawn_cells.size()):
		var token := OperativeToken.new(i)
		token.position = GridUtil.cell_center_px(_ctx.spawn_cells[i])
		token.z_index = 1
		root.add_child(token)


func mount_camera_and_views(on_route: Callable, on_node_tap: Callable, on_exec_tap: Callable, on_view_tap: Callable, on_bearing: Callable, on_tutorial_closed: Callable) -> void:
	var root := _ctx.root_node
	_ctx.camera = MissionCamera.new()
	root.add_child(_ctx.camera)
	var map_px := Vector2(_ctx.map.width_cells, _ctx.map.height_cells) * float(SimConstants.GRID_CELL_SIZE_PX)
	_ctx.camera.configure_for_map(map_px, _ctx.viewport_size())
	root.call_deferred("_fit_camera_to_screen")
	root.call("_center_camera_if_short", map_px)
	_ctx.camera.make_current()
	_ctx.controller = PlanningController.new()
	_ctx.controller.camera = _ctx.camera
	_ctx.controller.map = _ctx.map
	_ctx.controller.line_container = root
	for child in root.get_children():
		if child is OperativeToken:
			_ctx.controller.tokens.append(child as OperativeToken)
	for i in range(_ctx.spawn_cells.size()):
		_ctx.controller.op_colors[i] = PlanBoard.squad_color(_ctx.assigned_squad_for(i))
	_ctx.controller.route_committed.connect(on_route)
	_ctx.controller.cell_tapped.connect(on_node_tap)
	_ctx.controller.execution_cell_tapped.connect(on_exec_tap)
	root.add_child(_ctx.controller)
	if not _ctx.vault_watch:
		rebuild_world()
	_ctx.view3d = WorldView3D.new()
	_ctx.view3d.name = "WorldView3D"
	root.add_child(_ctx.view3d)
	_ctx.view3d.setup(_ctx.world, _ctx.map, _ctx.active_floor, _ctx.viewport_size())
	_ctx.view3d.visible = false
	_ctx.view3d.set_fog(_ctx.fog, _ctx.overlay)
	_ctx.view3d.fog_overlay.visible = false
	_ctx.view3d.camera.tapped.connect(on_view_tap)
	_ctx.fof_gizmo = FofConeGizmo.new()
	_ctx.fof_gizmo.name = "FofConeGizmo"
	_ctx.fof_gizmo.z_index = 2
	_ctx.fof_gizmo.visible = false
	_ctx.fof_gizmo.bearing_selected.connect(on_bearing)
	root.add_child(_ctx.fof_gizmo)
	if not _ctx.vault_watch and not _ctx.is_2p():
		_ctx.tutorial = TutorialOverlay.new()
		_ctx.tutorial.tutorial_closed.connect(on_tutorial_closed)
		_ctx.view3d.camera.view_changed.connect(_ctx.tutorial.notify_camera)
		root.add_child(_ctx.tutorial)
	init_squads_and_leaders()


func mount_debug_hud() -> void:
	if not OS.is_debug_build():
		return
	var root := _ctx.root_node
	var frame_telemetry := FrameTelemetry.new()
	frame_telemetry.name = "FrameTelemetry"
	root.add_child(frame_telemetry)
	var frame_hud := FrameBudgetHud.new()
	frame_hud.name = "FrameBudgetHud"
	root.add_child(frame_hud)
	frame_hud.setup(frame_telemetry)
	frame_hud.set_enabled(FrameTelemetry.should_enable())


func ingest_incoming_replay() -> void:
	var incoming: Variant = ScreenRouter.get_param("replay_manifest", null)
	ScreenRouter.clear_param("replay_manifest")
	if incoming is Dictionary:
		var recorded := ReplayManifest.from_dict(incoming)
		if recorded.integrity_ok() and ReplayManifest.validate(recorded.to_dict()).is_empty():
			_ctx.vault_watch = true
			_ctx.active_replay_manifest = recorded
			_ctx.world.restore_from_data(recorded.initial_snapshot)
			_ctx.map = _ctx.world.map
			_ctx.map_source = recorded.map_id
			_ctx.mission_seed = _ctx.world.rng_seed_value
			_ctx.mission_difficulty = _ctx.world.difficulty
			if _ctx.world.squad_config != null:
				_ctx.squads = _ctx.world.squad_config
			for actor in _ctx.world.operatives:
				_ctx.spawn_cells.append(GridUtil.cell_of(actor.pos))


func load_selected_map() -> GreyboxMap:
	var inline_json: Variant = ScreenRouter.get_param("map_json", null)
	ScreenRouter.clear_param("map_json")
	if typeof(inline_json) == TYPE_STRING and String(inline_json) != "":
		var custom := MapLoader.load_from_string(String(inline_json))
		if custom.width_cells > 0 and custom.height_cells > 0:
			_ctx.map_source = "editor_buffer"
			return custom
	var path := String(ScreenRouter.get_param("map_path", ScreenRouter.DEFAULT_MAP_PATH))
	if FileAccess.file_exists(path):
		var loaded := MapLoader.load_from_json(path)
		if loaded.width_cells > 0 and loaded.height_cells > 0:
			_ctx.map_source = path
			return loaded
	_ctx.map_source = PlanningContext.GREYBOX_SOURCE
	return GreyboxMap.build_default()


func load_mission_targets() -> void:
	_ctx.checkpoints.clear()
	_ctx.exits.clear()
	for fl in range(_ctx.map.floor_count):
		var fm := _ctx.map.slice_map(fl)
		for objective in fm.objectives:
			var cell := MapEditorValidator.cell_of(objective.get("cell", []))
			var c3 := Vector3i(cell.x, cell.y, fl)
			if fm.in_bounds(cell) and not _ctx.checkpoints.has(c3):
				_ctx.checkpoints.append(c3)
		for zone in fm.extraction_zones:
			for entry in zone.get("cells", []):
				var cell := MapEditorValidator.cell_of(entry)
				var c3 := Vector3i(cell.x, cell.y, fl)
				if fm.in_bounds(cell) and not _ctx.exits.has(c3):
					_ctx.exits.append(c3)


func load_session_configs() -> void:
	_ctx.mission_difficulty = clampi(int(ScreenRouter.get_param("mission_difficulty", int(SimConstants.Difficulty.VETERAN))), 0, 2)
	ScreenRouter.clear_param("mission_difficulty")
	var raw_loadout: Variant = ScreenRouter.get_param("mission_loadout", [])
	ScreenRouter.clear_param("mission_loadout")
	if typeof(raw_loadout) == TYPE_ARRAY:
		_ctx.mission_loadout = (raw_loadout as Array).duplicate(true)
	var raw_2p: Variant = ScreenRouter.get_param("two_player_config", {})
	ScreenRouter.clear_param("two_player_config")
	if typeof(raw_2p) == TYPE_DICTIONARY:
		_ctx.two_player_config = (raw_2p as Dictionary).duplicate(true)
	if _ctx.is_2p():
		_ctx.mission_difficulty = int(SimConstants.Difficulty.VETERAN)
		var mode := String(_ctx.two_player_config.mode)
		var equal := bool(_ctx.two_player_config.get("equal_rp", true))
		var teams: Array = _ctx.two_player_config.get("teams", [])
		_ctx.mission_loadout = MultiplayerSetup.loadout(teams, mode, equal)
		if _ctx.mission_loadout.is_empty():
			var standard := MultiplayerSetup.team(mode)
			_ctx.mission_loadout = MultiplayerSetup.loadout([standard, standard], mode, true)
	if _ctx.is_lan() and _ctx.is_pvp():
		_ctx.local_faction_id = _ctx.lan_side()
	if _ctx.overlay != null:
		_ctx.overlay.local_faction_id = _ctx.local_faction_id


func resolve_spawn_cells() -> Array[Vector2i]:
	if _ctx.is_2p():
		return MultiplayerSetup.spawn_cells(_ctx.map, String(_ctx.two_player_config.mode), _ctx.is_extraction())
	var count := clampi(_ctx.mission_loadout.size(), 2, 4) if not _ctx.mission_loadout.is_empty() else PlanningContext.OPERATIVE_COUNT
	return spawn_cells_for(_ctx.map, _ctx.map_source == PlanningContext.GREYBOX_SOURCE, count)


func init_squads_and_leaders() -> void:
	if not _ctx.vault_watch:
		for i in range(_ctx.spawn_cells.size()):
			_ctx.squads.add_member(_ctx.assigned_squad_for(i), i)
	for i in range(_ctx.spawn_cells.size()):
		if i >= _ctx.mission_loadout.size():
			break
		var entry: Dictionary = _ctx.mission_loadout[i] as Dictionary
		if bool(entry.get("leader", false)):
			var sq := _ctx.assigned_squad_for(i)
			_ctx.squads.promote(sq, i)
			var skills: Dictionary = entry.get("skills", {}) as Dictionary
			_ctx.squads.set_leader_leadership(sq, int(skills.get("leadership", 50)))


func resolve_mission_seed() -> int:
	if _ctx.mission_seed != 0:
		return _ctx.mission_seed
	# 2P agreement wins: host and client must run the same dice, so a
	# config seed is never re-rolled on either side.
	if _ctx.two_player_config.has("seed"):
		_ctx.mission_seed = maxi(1, int(_ctx.two_player_config.get("seed", 0)))
	else:
		# Explicit replay/verification hook: launching planning with a
		# "mission_seed" router param replays that exact mission. The
		# param is consumed here so it cannot leak into a later mission.
		var param_seed := int(ScreenRouter.get_param("mission_seed", 0))
		ScreenRouter.clear_param("mission_seed")
		_ctx.mission_seed = param_seed if param_seed > 0 else DeterministicRng.random_seed()
	_ctx.cb_refresh_seed_label.call()
	return _ctx.mission_seed


func rebuild_world() -> void:
	var seed_val := resolve_mission_seed()
	_ctx.world.setup(_ctx.map, seed_val, _ctx.mission_difficulty)
	_ctx.world.squad_config = _ctx.squads
	if _ctx.tap_in != null:
		_ctx.tap_in.world = _ctx.world
	_ctx.reached_checkpoints.clear()
	_ctx.renderer.setup(_ctx.world.map_on_floor(_ctx.active_floor))
	if _ctx.props != null:
		_ctx.props.map = _ctx.world.map_on_floor(_ctx.active_floor)
		_ctx.props.rebuild()
	populate_world()
	_ctx.cb_sync_tokens.call()
	if _ctx.squad_hud != null:
		_ctx.squad_hud.refresh(_ctx.world)
	if _ctx.view3d != null:
		_ctx.view3d.decals.clear()
		_ctx.view3d.vfx.clear(_ctx.active_floor * WorldView3D.FLOOR_RISE)
		# Editing an order leaves the map intact. The view detects door
		# changes on reset and rebuilds geometry only when needed.
		_ctx.view3d.sync_from_world(_ctx.world, _ctx.active_floor, _ctx.local_faction_id)


func populate_world() -> void:
	for i in range(_ctx.spawn_cells.size()):
		var plan: Array[AgentCommand] = []
		if _ctx.plans.has(i):
			for cmd in _ctx.plans[i]:
				plan.append(cmd)
		var op := _ctx.world.add_operative(i, _ctx.spawn_cells[i], plan, 0)
		if _ctx.is_pvp() and i >= 2:
			op.faction_id = 1
		if _ctx.is_2p():
			# Stable player slots persist in the replay; ENet IDs vary by run.
			op.owner_peer_id = 0 if i < 2 else 1
		if i < _ctx.mission_loadout.size():
			var cfg: Dictionary = _ctx.mission_loadout[i]
			op.armor_class = StringName(String(cfg.get("armor_class", "light")))
			op.heartbeat_radius = int(cfg.get("heartbeat_radius", 0))
			_ctx.world.combat.calibers[op.id] = StringName(String(cfg.get("caliber", "5.56")))
			var sk_raw: Variant = cfg.get("skills", {})
			if typeof(sk_raw) == TYPE_DICTIONARY:
				var sk: Dictionary = sk_raw as Dictionary
				for sk_k in sk.keys():
					op.skills[StringName(String(sk_k))] = int(sk[sk_k])
				var sq_name := _ctx.assigned_squad_for(i)
				if _ctx.squads.is_leader(sq_name, i) and sk.has("leadership"):
					_ctx.squads.set_leader_leadership(sq_name, int(sk["leadership"]))
			var bonus_cp := int(cfg.get("cp_bonus", 0))
			if bonus_cp > 0 and i == 0:
				_ctx.world.tapin_points = maxi(_ctx.world.tapin_points, SimConstants.TAPIN_COMMAND_POINTS_MAX + bonus_cp)
	if _ctx.is_pvp():
		# Only human squads compete. Campaign AI, hostage rules and timed
		# devices would otherwise help one faction on the same map.
		_ctx.world.special_objects.clear()
		_ctx.world.pvp = PvpMatch.new()
		_ctx.world.pvp.setup(_ctx.world.floor_maps, _ctx.is_extraction())
		return
	var eid := maxi(PlanningContext.OPERATIVE_COUNT, _ctx.spawn_cells.size())
	for fl in range(_ctx.world.floor_maps.size()):
		var fm := _ctx.world.floor_maps[fl]
		for entry in fm.ai_spawns:
			var cell := MapEditorValidator.cell_of(entry.get("cell", []))
			if fm.in_bounds(cell) and not fm.is_solid(cell):
				_ctx.world.add_enemy(eid, cell, StringName(String(entry.get("archetype", ""))), float(entry.get("facing_deg", 0.0)), fl)
				_ctx.world.configure_enemy_patrol(eid, entry.get("patrol", []), bool(entry.get("rand_patrol", false)))
				eid += 1
	var hid := 0
	for fl in range(_ctx.world.floor_maps.size()):
		var fm := _ctx.world.floor_maps[fl]
		for entry in fm.hostage_spawns:
			var hcell := MapEditorValidator.cell_of(entry)
			if fm.in_bounds(hcell) and not fm.is_solid(hcell):
				_ctx.world.add_hostage(hid, hcell, fl)
				hid += 1


func apply_theme() -> void:
	_ctx.tm = ThemeManager.apply_saved()
	_ctx.tm.theme_changed.connect(on_theme_changed)
	# PR-J (m43): apply_saved() already emitted theme_changed during
	# construction, before this connect existed. Re-apply under the live
	# connection so the handler actually runs; on_theme_changed null-guards
	# the not-yet-built layers, so this is a no-op at startup and live
	# afterwards for any later apply() on this instance.
	_ctx.tm.apply()


func on_theme_changed(pal: Dictionary) -> void:
	if _ctx.renderer != null:
		_ctx.renderer.apply_palette(pal)
	if _ctx.fog != null:
		_ctx.fog.apply_palette(pal)
	if _ctx.overlay != null:
		_ctx.overlay.apply_palette(pal)
	if _ctx.squad_hud != null:
		_ctx.squad_hud.apply_palette(pal)
		configure_tokens(pal)


func configure_tokens(pal: Dictionary) -> void:
	var sprite_paths: Array[String] = [
		"res://assets/sprites/op_pointman.png",
		"res://assets/sprites/op_breacher.png",
		"res://assets/sprites/op_heavy.png",
		"res://assets/sprites/op_tech.png",
	]
	var ink: Color = pal.get("ink", Color.WHITE) as Color
	for token in _ctx.controller.tokens:
		var squad := _ctx.squad_hud.squad_of(token.op_id)
		token.configure(PlanBoard.squad_color(squad), _ctx.squad_hud.callsign(token.op_id), ink)
		var sp: String = sprite_paths[posmod(token.op_id, sprite_paths.size())]
		var tex := ResourceLoader.load(sp, "Texture2D") as Texture2D
		if tex != null:
			token.set_sprite(tex)


func _remapped_op_store(store: Dictionary, remap: Dictionary) -> Dictionary:
	var out := {}
	for old_id in store.keys():
		if remap.has(old_id):
			out[remap[old_id]] = store[old_id]
	return out


func drop_kia_from_deployment() -> bool:
	if _ctx.mission_loadout.is_empty() or _ctx.map_source == "" or _ctx.map_source == PlanningContext.GREYBOX_SOURCE or _ctx.map_source == "editor_buffer" or not _ctx.two_player_config.is_empty():
		return false
	var ps := ProgressionSave.load_from_disk()
	var by_id: Dictionary = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var keep: Array[int] = []
	var survivors: Array = []
	for i in range(_ctx.mission_loadout.size()):
		var cfg: Dictionary = _ctx.mission_loadout[i]
		var oid := int(cfg.get("operative_id", cfg.get("roster_id", -1)))
		var profile: UnitProfile = by_id.get(oid)
		if profile != null and profile.status == &"kia":
			continue
		keep.append(i)
		survivors.append(cfg)
	if keep.size() == _ctx.mission_loadout.size():
		return false
	var remap := {}
	var new_spawns: Array[Vector2i] = []
	for new_id in range(keep.size()):
		remap[keep[new_id]] = new_id
		new_spawns.append(_ctx.spawn_cells[keep[new_id]])
	_ctx.mission_loadout = survivors
	_ctx.spawn_cells = new_spawns
	_ctx.plans = _remapped_op_store(_ctx.plans, remap)
	_ctx.route_cells = _remapped_op_store(_ctx.route_cells, remap)
	_ctx.floor_segments = _remapped_op_store(_ctx.floor_segments, remap)
	_ctx.route_waits = _remapped_op_store(_ctx.route_waits, remap)
	_ctx.route_orders = _remapped_op_store(_ctx.route_orders, remap)
	_ctx.invalid_routes = _remapped_op_store(_ctx.invalid_routes, remap)
	_ctx.selected_op = int(remap.get(_ctx.selected_op, 0)) if not keep.is_empty() else -1
	var fresh := SquadConfig.new()
	for i in range(_ctx.mission_loadout.size()):
		fresh.add_member(_ctx.assigned_squad_for(i), i)
	for i in range(_ctx.mission_loadout.size()):
		var entry: Dictionary = _ctx.mission_loadout[i]
		if bool(entry.get("leader", false)):
			var sq := _ctx.assigned_squad_for(i)
			fresh.promote(sq, i)
			var skills: Dictionary = entry.get("skills", {})
			fresh.set_leader_leadership(sq, int(skills.get("leadership", 50)))
	_ctx.squads = fresh
	if _ctx.squad_hud != null:
		_ctx.squad_hud.squads = fresh
	return true


func deployed_kia_names() -> Array[String]:
	var out: Array[String] = []
	if _ctx.map_source == "" or _ctx.map_source == PlanningContext.GREYBOX_SOURCE or _ctx.map_source == "editor_buffer" or not _ctx.two_player_config.is_empty():
		return out
	var ps := ProgressionSave.load_from_disk()
	var by_id: Dictionary = {}
	for profile: UnitProfile in ps.profiles:
		by_id[profile.operative_id] = profile
	var ids: Array[int] = []
	for cfg_value in _ctx.mission_loadout:
		var cfg: Dictionary = cfg_value
		ids.append(int(cfg.get("operative_id", cfg.get("roster_id", -1))))
	for id in ids:
		var profile: UnitProfile = by_id.get(id)
		if profile != null and profile.status == &"kia":
			var name := String(profile.codename).to_upper()
			if not out.has(name):
				out.append(name)
	return out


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
