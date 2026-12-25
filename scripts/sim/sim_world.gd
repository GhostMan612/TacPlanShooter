# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimWorld
extends RefCounted

const DT := 1.0 / 60.0

# M19: a move blocked for this many ticks (3.0 s at 60 Hz) halts the
# operative instead of retrying the same step forever. A halted operative
# counts toward check_mission's all_finished, so the mission can terminate
# (AAR / RP) instead of softlocking. Matches the collision-halt precedent,
# which also terminates via halted = true.
const BLOCKED_HALT_TICKS := 180

var map: GreyboxMap = null
var floor_maps: Array[GreyboxMap] = []
# PR-C (M10): DeterministicRng is the sim's single RNG. The combat draws
# in CombatSystem, the procedural map generator, and the lockstep
# handshake seed all run through this instance, so the handshake state
# and the world RNG state are the same object.
var rng := DeterministicRng.new()
var rng_seed_value: int = 0
# Record the rules with the mission. Pre-revision recordings used a single
# influence map and allowed direct targeting through smoke.
const RULES_REVISION := 3
var rules_revision := RULES_REVISION
var tick := 0
var go_codes_issued := {}
var go_code_stream: Array[Dictionary] = []
var squad_config: SquadConfig = null
var operatives: Array[SimOperative] = []
var enemy_actors: Dictionary = {}
var hostages: Array[SimHostage] = []
var secured_enemies: Dictionary = {}
var pending: Array[Dictionary] = []
var entities: Array[SimEntity] = []
var entity_seq := 0
var journal: Array[Dictionary] = []
var recon_pings: Array[Dictionary] = []
var override_stream: Array[OverrideCommand] = []
var tapin_player_cooldown: int = 0
var tapin_unit_cooldowns: Dictionary = {}
var tapin_bursts: Dictionary = {}
var tapin_points: int = SimConstants.TAPIN_COMMAND_POINTS_MAX
var _player_points := {}
var _player_cooldowns := {}
var _suspended_plans: Dictionary[int, CommandQueue] = {}
var _suspended_bearings: Dictionary = {}
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
var victory := VictoryConditions.new()
var pvp: PvpMatch
var switch_system := SwitchSystem.new()
var special_objects := SpecialObjectSystem.new()
var difficulty: int = int(SimConstants.Difficulty.VETERAN)
var _switch_visited: Dictionary = {}
var drones: Array[SimDrone] = []
var vehicles: Array[SimVehicle] = []
var ai := AiCoordinator.new()
var combat := CombatSystem.new()
var influence_map: InfluenceMap = ai.influence
var cpu_commander: CpuCommander = ai.commander
var fatal_funnel_history: Array = []
var _funnel_visited: Dictionary = {}
var gas_map := PackedByteArray()
var damage_map := PackedByteArray()
var fog_map := PackedByteArray()
var _render_raw_buf := PackedInt32Array()


func fill_raw_render_records() -> PackedInt32Array:
	var enemy_ids: Array = enemy_actors.keys()
	enemy_ids.sort()
	var total: int = operatives.size() + enemy_ids.size() + hostages.size() + drones.size()
	_render_raw_buf.resize(total * RenderSnapshot.STRIDE)
	var idx: int = 0
	for o in operatives:
		var flags: int = 0
		if o.is_alive():
			flags |= RenderSnapshot.FLAG_ALIVE
		if o.done:
			flags |= RenderSnapshot.FLAG_DONE
		if o.halted:
			flags |= RenderSnapshot.FLAG_HALTED
		if o.move_blocked_from != 0:
			flags |= RenderSnapshot.FLAG_BLOCKED
		if o.health == &"wounded":
			flags |= RenderSnapshot.FLAG_WOUNDED
		var pq: Vector2i = FpMath.vec_to_q16(o.pos)
		_render_raw_buf[idx] = RenderSnapshot.KIND_OPERATIVE
		_render_raw_buf[idx + 1] = o.id
		_render_raw_buf[idx + 2] = o.faction_id
		_render_raw_buf[idx + 3] = o.floor_idx
		_render_raw_buf[idx + 4] = pq.x
		_render_raw_buf[idx + 5] = pq.y
		_render_raw_buf[idx + 6] = FpMath.to_q16(o.facing_deg)
		_render_raw_buf[idx + 7] = flags
		idx += RenderSnapshot.STRIDE
	for eid in enemy_ids:
		var e: SimOperative = enemy_actors[eid]
		var eflags: int = 0
		if e.is_alive():
			eflags |= RenderSnapshot.FLAG_ALIVE
		if e.done:
			eflags |= RenderSnapshot.FLAG_DONE
		if e.halted:
			eflags |= RenderSnapshot.FLAG_HALTED
		if e.move_blocked_from != 0:
			eflags |= RenderSnapshot.FLAG_BLOCKED
		if e.health == &"wounded":
			eflags |= RenderSnapshot.FLAG_WOUNDED
		var epq: Vector2i = FpMath.vec_to_q16(e.pos)
		_render_raw_buf[idx] = RenderSnapshot.KIND_ENEMY
		_render_raw_buf[idx + 1] = e.id
		_render_raw_buf[idx + 2] = e.faction_id
		_render_raw_buf[idx + 3] = e.floor_idx
		_render_raw_buf[idx + 4] = epq.x
		_render_raw_buf[idx + 5] = epq.y
		_render_raw_buf[idx + 6] = FpMath.to_q16(e.facing_deg)
		_render_raw_buf[idx + 7] = eflags
		idx += RenderSnapshot.STRIDE
	for h in hostages:
		var hflags: int = 0
		if h.is_alive():
			hflags |= RenderSnapshot.FLAG_ALIVE
		if h.state == int(SimHostage.State.EXTRACTED):
			hflags |= RenderSnapshot.FLAG_EXTRACTED
		var hpq: Vector2i = FpMath.vec_to_q16(h.pos)
		_render_raw_buf[idx] = RenderSnapshot.KIND_HOSTAGE
		_render_raw_buf[idx + 1] = h.id
		_render_raw_buf[idx + 2] = 0
		_render_raw_buf[idx + 3] = h.floor_idx
		_render_raw_buf[idx + 4] = hpq.x
		_render_raw_buf[idx + 5] = hpq.y
		_render_raw_buf[idx + 6] = 0
		_render_raw_buf[idx + 7] = hflags
		idx += RenderSnapshot.STRIDE
	for drone in drones:
		var dflags: int = 0 if drone.destroyed else RenderSnapshot.FLAG_ALIVE
		var dfaction: int = 0
		var downer: SimOperative = _find_operative_by_id(drone.owner_op)
		if downer != null:
			dfaction = downer.faction_id
		var dpq: Vector2i = FpMath.vec_to_q16(drone.pos)
		_render_raw_buf[idx] = RenderSnapshot.KIND_DRONE
		_render_raw_buf[idx + 1] = drone.id
		_render_raw_buf[idx + 2] = dfaction
		_render_raw_buf[idx + 3] = 0
		_render_raw_buf[idx + 4] = dpq.x
		_render_raw_buf[idx + 5] = dpq.y
		_render_raw_buf[idx + 6] = 0
		_render_raw_buf[idx + 7] = dflags
		idx += RenderSnapshot.STRIDE
	return _render_raw_buf


static func overlay_index(cell: Vector2i, width: int) -> int:
	return cell.y * width + cell.x


func reset_overlays() -> void:
	var n := maxi(1, map.width_cells * map.height_cells)
	gas_map.resize(n * maxi(1, floor_maps.size()))
	damage_map.resize(n)
	fog_map.resize(n)
	gas_map.fill(0)
	damage_map.fill(0)
	fog_map.fill(255)


func _overlay_cell(kind: StringName, cell: Vector2i, floor_idx: int) -> int:
	if floor_idx < 0 or floor_idx >= floor_maps.size() or not map.in_bounds(cell):
		return -1
	if floor_idx != 0 and kind != &"gas":
		return -1
	return floor_idx * map.width_cells * map.height_cells + overlay_index(cell, map.width_cells)


func overlay_set(kind: StringName, cell: Vector2i, value: int, floor_idx: int = 0) -> void:
	var idx := _overlay_cell(kind, cell, floor_idx)
	if idx < 0:
		return
	match kind:
		&"gas": gas_map[idx] = clampi(value, 0, 255)
		&"damage": damage_map[idx] = clampi(value, 0, 255)
		&"fog": fog_map[idx] = clampi(value, 0, 255)


func overlay_get(kind: StringName, cell: Vector2i, floor_idx: int = 0) -> int:
	var idx := _overlay_cell(kind, cell, floor_idx)
	if idx < 0:
		return 0
	match kind:
		&"gas": return gas_map[idx]
		&"damage": return damage_map[idx]
		&"fog": return fog_map[idx]
	return 0


func spread_gas(origin: Vector2i, radius: int, ticks: int, floor_idx: int = 0) -> void:
	var layer := map_on_floor(floor_idx)
	for y in range(maxi(0, origin.y - radius), mini(layer.height_cells, origin.y + radius + 1)):
		for x in range(maxi(0, origin.x - radius), mini(layer.width_cells, origin.x + radius + 1)):
			var c := Vector2i(x, y)
			if (c - origin).length_squared() <= radius * radius and not layer.is_solid(c):
				overlay_set(&"gas", c, clampi(ticks * 16, 0, 255), floor_idx)


func tick_overlays() -> void:
	for i in range(gas_map.size()):
		if gas_map[i] > 0:
			gas_map[i] = maxi(0, gas_map[i] - 16)
	for i in range(damage_map.size()):
		if damage_map[i] > 0:
			damage_map[i] = maxi(0, damage_map[i] - 8)


func setup(p_map: GreyboxMap, seed_value: int, p_difficulty: int = int(SimConstants.Difficulty.VETERAN)) -> void:
	rules_revision = RULES_REVISION
	map = GreyboxMap.from_dict(p_map.to_dict())
	difficulty = clampi(p_difficulty, 0, 2)
	floor_maps.clear()
	floor_maps.append(map)
	for fl in range(1, map.floor_count):
		floor_maps.append(map.slice_map(fl))
	reset_overlays()
	rng = DeterministicRng.from_seed(seed_value)
	rng_seed_value = seed_value
	tick = 0
	go_codes_issued.clear()
	go_code_stream.clear()
	squad_config = null
	operatives.clear()
	hostages.clear()
	secured_enemies.clear()
	pending.clear()
	journal.clear()
	recon_pings.clear()
	entities.clear()
	entity_seq = 0
	override_stream.clear()
	tapin_points = SimConstants.TAPIN_COMMAND_POINTS_MAX
	tapin_player_cooldown = 0
	_player_points.clear()
	_player_cooldowns.clear()
	_suspended_plans.clear()
	_suspended_bearings.clear()
	tapin_unit_cooldowns.clear()
	tapin_bursts.clear()
	drones.clear()
	vehicles.clear()
	enemy_actors.clear()
	fatal_funnel_history.clear()
	_funnel_visited.clear()
	ai = AiCoordinator.new()
	influence_map = ai.influence
	cpu_commander = ai.commander
	ai.setup_floors(floor_maps)
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
	victory = VictoryConditions.new()
	pvp = null
	switch_system = SwitchSystem.new()
	special_objects = SpecialObjectSystem.new()
	_switch_visited.clear()
	for fl in range(floor_maps.size()):
		switch_system.load_from_map(floor_maps[fl], fl)
		special_objects.load_from_map(floor_maps[fl], fl, difficulty)


func map_on_floor(f: int) -> GreyboxMap:
	if f >= 0 and f < floor_maps.size():
		return floor_maps[f]
	return map


func add_operative(id: int, spawn_cell: Vector2i, commands: Array[AgentCommand], p_floor: int = 0) -> SimOperative:
	var o := SimOperative.new()
	o.id = id
	o.pos = Vector2(spawn_cell) + Vector2(0.5, 0.5)
	o.floor_idx = p_floor
	o.queue = CommandQueue.new(id)
	o.queue.reset(commands)
	operatives.append(o)
	return o


func add_enemy(id: int, spawn_cell: Vector2i, archetype: StringName, facing_deg: float = 0.0, p_floor: int = 0) -> SimOperative:
	var o := SimOperative.new()
	o.id = id
	o.pos = Vector2(spawn_cell) + Vector2(0.5, 0.5)
	o.floor_idx = p_floor
	o.facing_deg = facing_deg
	o.queue = CommandQueue.new(id)
	o.faction_id = 1
	enemy_actors[id] = o
	ai.add_enemy(id, archetype)
	combat.register_enemy(id, archetype)
	return o


func configure_enemy_patrol(id: int, raw_patrol: Array, rand_patrol: bool = false, radius: int = PatrolRouteGenerator.DEFAULT_RADIUS) -> Array[Vector2i]:
	var actor: SimOperative = enemy_actors.get(id)
	var brain: EnemyAi = ai.enemies.get(id)
	if actor == null or brain == null:
		return []
	var fmap := map_on_floor(actor.floor_idx)
	var origin := GridUtil.cell_of(actor.pos)
	var pts: Array[Vector2i] = []
	if not raw_patrol.is_empty():
		pts = PatrolRouteGenerator.normalize_waypoints(fmap, origin, raw_patrol)
	elif rand_patrol:
		var rs: Dictionary = rng.to_state()
		var patrol_seed := int(rs["x"]) ^ int(rs["y"]) ^ int(rs["z"]) ^ int(rs["w"])
		pts = PatrolRouteGenerator.generate_seeded_loop(fmap, origin, patrol_seed, id, actor.floor_idx, radius)
	if not pts.is_empty():
		brain.patrol_points = pts
		brain.patrol_index = 0
		brain.patrol_dwell_ticks = 0
		brain.state = int(EnemyAi.State.PATROL)
	return pts


func add_hostage(id: int, spawn_cell: Vector2i, p_floor: int = 0) -> SimHostage:
	var h := SimHostage.new()
	h.id = id
	h.pos = Vector2(spawn_cell) + Vector2(0.5, 0.5)
	h.floor_idx = p_floor
	h.state = int(SimHostage.State.CAPTIVE)
	hostages.append(h)
	return h


func _step_hostages() -> void:
	if hostages.is_empty():
		return
	var segs_by_floor: Dictionary = {}
	for h in hostages:
		if not h.is_alive() or h.state == int(SimHostage.State.EXTRACTED):
			continue
		if h.duck_ticks > 0:
			h.duck_ticks -= 1
			continue
		var fmap := map_on_floor(h.floor_idx)
		if not segs_by_floor.has(h.floor_idx):
			segs_by_floor[h.floor_idx] = fmap.get_wall_segments()
		var segs: Array = segs_by_floor[h.floor_idx]
		if h.state == int(SimHostage.State.CAPTIVE):
			for op in operatives:
				if op.faction_id != 0 or not op.is_alive() or op.floor_idx != h.floor_idx:
					continue
				# PF-K (P-m12): pure threshold check — compare squared distances.
				if op.pos.distance_squared_to(h.pos) <= 1.5 * 1.5 and CombatSystem.line_clear(op.pos, h.pos, segs):
					h.state = int(SimHostage.State.FOLLOWING)
					h.escort_op_id = op.id
					journal.append({"t": tick, "ev": &"hostage_rescued", "hostage": h.id, "op": op.id})
					break
		elif h.state == int(SimHostage.State.FOLLOWING):
			var escort := _find_operative_by_id(h.escort_op_id)
			if escort == null or not escort.is_alive():
				h.state = int(SimHostage.State.CAPTIVE)
				h.escort_op_id = -1
				continue
			if escort.floor_idx != h.floor_idx:
				h.floor_idx = escort.floor_idx
				h.pos = escort.pos
			else:
				var hpos_q16: Vector2i = FpMath.vec_to_q16(h.pos)
				var epos_q16: Vector2i = FpMath.vec_to_q16(escort.pos)
				var hdelta_q16: Vector2i = epos_q16 - hpos_q16
				var hdist_q16: int = FpMath.vec_len_q16(hdelta_q16)
				if hdist_q16 > 55706:
					var hstep_q16: int = mini(hdist_q16 - 55706, 3714)
					var cand := FpMath.vec_from_q16(Vector2i(
						hpos_q16.x + FpMath.mul_div_i64(hdelta_q16.x, hstep_q16, hdist_q16),
						hpos_q16.y + FpMath.mul_div_i64(hdelta_q16.y, hstep_q16, hdist_q16)
					))
					var ccell := GridUtil.cell_of(cand)
					var fm2 := map_on_floor(h.floor_idx)
					if fm2.in_bounds(ccell) and not fm2.is_solid(ccell):
						h.pos = cand
			var hcell := GridUtil.cell_of(h.pos)
			if _is_extraction_cell(map_on_floor(h.floor_idx), hcell):
				h.state = int(SimHostage.State.EXTRACTED)
				journal.append({"t": tick, "ev": &"hostage_extracted", "hostage": h.id})


func _find_operative_by_id(op_id: int) -> SimOperative:
	for o in operatives:
		if o.id == op_id:
			return o
	return null


static func _is_extraction_cell(fmap: GreyboxMap, c: Vector2i) -> bool:
	if fmap == null:
		return false
	for z in fmap.extraction_zones:
		for raw in z.get("cells", []):
			if MapEditorValidator.cell_of(raw) == c:
				return true
	return false


func _step_custody() -> void:
	for eid_raw in enemy_actors.keys():
		var eid := int(eid_raw)
		if secured_enemies.has(eid) or not ai.enemies.has(eid):
			continue
		var brain: EnemyAi = ai.enemies[eid]
		if brain.state != int(EnemyAi.State.SURRENDER):
			continue
		var e: SimOperative = enemy_actors[eid_raw]
		if e == null or not e.is_alive():
			continue
		for op in operatives:
			# PF-K (P-m12): pure threshold check — compare squared distances.
			if op.faction_id == 0 and op.is_alive() and op.floor_idx == e.floor_idx and op.pos.distance_squared_to(e.pos) <= 1.5 * 1.5:
				secured_enemies[eid] = true
				journal.append({"t": tick, "ev": &"enemy_secured", "op": eid, "by": op.id})
				break


func _owner_of(op_id: int) -> int:
	var op := _find_operative_by_id(op_id)
	return op.owner_peer_id if op != null else -1


func tapin_points_for(op_id: int) -> int:
	return int(_player_points.get(_owner_of(op_id), tapin_points))


func tapin_cooldown_for(op_id: int) -> int:
	return int(_player_cooldowns.get(_owner_of(op_id), tapin_player_cooldown))


func _set_tapin_cooldown(op_id: int, ticks: int) -> void:
	var owner := _owner_of(op_id)
	if owner >= 0:
		_player_cooldowns[owner] = ticks
	else:
		tapin_player_cooldown = ticks
	tapin_unit_cooldowns[op_id] = SimConstants.TAPIN_UNIT_COOLDOWN_TICKS


func tapin_handoff_remaining(op_id: int) -> int:
	return maxi(0, int(tapin_bursts.get(op_id, 0)) - SimConstants.TAPIN_MAX_BURST_TICKS)


func _last_override_for(op_id: int) -> OverrideCommand:
	for i in range(override_stream.size() - 1, -1, -1):
		if override_stream[i].op_id == op_id:
			return override_stream[i]
	return null


func can_redirect(op_id: int) -> bool:
	var op := _find_operative_by_id(op_id)
	if op == null or not op.is_alive():
		return false
	if has_suspended_plan(op_id):
		# The countdown advances before the next tick's input is processed.
		var last := _last_override_for(op_id)
		return tapin_handoff_remaining(op_id) == 0 and int(tapin_bursts[op_id]) > 1 and (last == null or not last.release_ai)
	for active_id in _suspended_plans:
		if _owner_of(active_id) == op.owner_peer_id:
			return false
	return tapin_points_for(op_id) > 0 and tapin_cooldown_for(op_id) <= 0 and int(tapin_unit_cooldowns.get(op_id, 0)) <= 0


func apply_override(oc: OverrideCommand) -> void:
	if oc.release_ai:
		var last := _last_override_for(oc.op_id)
		if oc.tick != tick + 1 or last == null or last.release_ai:
			return
		if last.preserve_plan:
			if not has_suspended_plan(oc.op_id) and last.tick != oc.tick:
				return
		else:
			# Legacy redirects replaced the plan and applied cooldown immediately.
			_set_tapin_cooldown(oc.op_id, SimConstants.TAPIN_COOLDOWN_TICKS)
		override_stream.append(OverrideCommand.from_dict(oc.to_dict()))
		return
	if oc.use_slot and oc.preserve_plan:
		if oc.tick != tick + 1 or not can_redirect(oc.op_id):
			return
		var op := _find_operative_by_id(oc.op_id)
		if op == null or (oc.target_floor >= 0 and oc.target_floor != op.floor_idx):
			return
		var goal := Vector2i(oc.move_dir)
		if Vector2(goal) != oc.move_dir or not can_reach_redirect(op, goal):
			return
		if has_suspended_plan(oc.op_id):
			# A new destination within the same burst neither spends another
			# point nor resets the timeout.
			override_stream.append(OverrideCommand.from_dict(oc.to_dict()))
			return
	if tapin_cooldown_for(oc.op_id) > 0:
		return
	var ucd: int = int(tapin_unit_cooldowns.get(oc.op_id, 0))
	if ucd > 0:
		return
	var points := tapin_points_for(oc.op_id)
	if points <= 0:
		return
	var burst: int = int(tapin_bursts.get(oc.op_id, 0))
	if burst >= SimConstants.TAPIN_MAX_BURST_TICKS:
		return
	var owner := _owner_of(oc.op_id)
	if owner >= 0:
		_player_points[owner] = points - 1
	else:
		tapin_points -= 1
	_set_tapin_cooldown(oc.op_id, SimConstants.TAPIN_HANDOFF_TICKS)
	tapin_bursts[oc.op_id] = burst + 1
	override_stream.append(OverrideCommand.from_dict(oc.to_dict()))
	journal.append({"t": oc.tick, "ev": &"override", "op": oc.op_id})


func can_reach_redirect(op: SimOperative, goal: Vector2i) -> bool:
	var fmap := map_on_floor(op.floor_idx)
	return not fmap.is_solid(goal) and not GridPathfinder.find_path(fmap, GridUtil.cell_of(op.pos), goal).is_empty()


func release_tapin(op_id: int) -> void:
	var release := OverrideCommand.new()
	release.tick = tick + 1
	release.op_id = op_id
	release.release_ai = true
	apply_override(release)


func has_suspended_plan(op_id: int) -> bool:
	return _suspended_plans.has(op_id)


func _stair_link_for(op: SimOperative, cmd: AgentCommand) -> Dictionary:
	if op == null or cmd == null:
		return {}
	for link_value in map_on_floor(op.floor_idx).stair_links:
		if not link_value is Dictionary:
			continue
		var link: Dictionary = link_value
		if int(link.get("from_floor", -1)) != op.floor_idx or int(link.get("to_floor", -1)) != cmd.target_floor:
			continue
		var tc: Array = link.get("to_cell", [])
		if tc.size() >= 2 and Vector2i(int(tc[0]), int(tc[1])) == cmd.target_cell:
			return link
	return {}


func _last_move_target(queue: CommandQueue, before: int, floor_idx: int) -> Vector2i:
	if queue == null:
		return Vector2i(-1, -1)
	for i in range(mini(before, queue.commands.size()) - 1, -1, -1):
		var cmd := queue.commands[i]
		if cmd.command_type == AgentCommand.CommandType.MOVE_TO_CELL and cmd.target_floor == floor_idx:
			return cmd.target_cell
	return Vector2i(-1, -1)


func _insert_return_move(op: SimOperative, cell: Vector2i) -> void:
	var mv := AgentCommand.new()
	mv.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	mv.target_cell = cell
	mv.target_floor = op.floor_idx
	op.queue.commands.insert(op.queue.cursor, mv)
	for i in range(op.queue.commands.size()):
		op.queue.commands[i].sequence_index = i


func _action_would_fail(op: SimOperative, cmd: AgentCommand) -> bool:
	var fmap := map_on_floor(op.floor_idx)
	var target := cmd.target_cell
	if not fmap.in_bounds(target):
		return true
	var center := Vector2(target) + Vector2(0.5, 0.5)
	var range_cells := float(SimConstants.ACTION_MAX_RANGE_CELLS)
	if op.pos.distance_squared_to(center) > range_cells * range_cells:
		return true
	if cmd.action_kind in [AgentCommand.ActionKind.BREACH_CHARGE, AgentCommand.ActionKind.LOCKPICK, AgentCommand.ActionKind.UNDERDOOR_CAM]:
		return not fmap.door_cells.has(target)
	return fmap.is_solid(target)


func _stair_approach(op: SimOperative, cmd: AgentCommand, cmd_index: int) -> Vector2i:
	var link := _stair_link_for(op, cmd)
	if not link.is_empty():
		var fc: Array = link.get("from_cell", [])
		if fc.size() >= 2:
			return Vector2i(int(fc[0]), int(fc[1]))
	return _last_move_target(op.queue, cmd_index, op.floor_idx)


# A Tap-In burst can end away from the cell the suspended plan expects.
# Walking back first preserves stairs/actions instead of teleporting past
# them or silently discarding them when they are out of range.
func _repair_resumed_plan(op: SimOperative) -> void:
	if op == null or op.queue == null:
		return
	var queue := op.queue
	var next := queue.peek_next()
	if next == null or next.command_type == AgentCommand.CommandType.MOVE_TO_CELL:
		return
	var idx := queue.cursor
	var cmd := next
	if cmd.command_type not in [AgentCommand.CommandType.USE_STAIRS, AgentCommand.CommandType.PERFORM_ACTION]:
		var found := false
		for i in range(queue.cursor, queue.commands.size()):
			var ahead := queue.commands[i]
			if ahead.command_type == AgentCommand.CommandType.MOVE_TO_CELL:
				return
			if ahead.command_type in [AgentCommand.CommandType.USE_STAIRS, AgentCommand.CommandType.PERFORM_ACTION]:
				idx = i
				cmd = ahead
				found = true
				break
		if not found:
			return
	var approach := Vector2i(-1, -1)
	if cmd.command_type == AgentCommand.CommandType.USE_STAIRS:
		approach = _stair_approach(op, cmd, idx)
	elif _action_would_fail(op, cmd):
		approach = _last_move_target(queue, idx, op.floor_idx)
	if approach.x < 0 or approach == GridUtil.cell_of(op.pos):
		return
	var fmap := map_on_floor(op.floor_idx)
	if fmap.is_solid(approach) or GridPathfinder.find_path(fmap, GridUtil.cell_of(op.pos), approach).is_empty():
		return
	_insert_return_move(op, approach)


func _resume_plan(op_id: int) -> void:
	if not has_suspended_plan(op_id):
		return
	var op := _find_operative_by_id(op_id)
	var cooldown := SimConstants.TAPIN_COOLDOWN_TICKS
	if op != null and squad_config != null:
		var scaled := squad_config.scaled_cooldown_ticks(_squad_name_of(op), cooldown)
		cooldown = clampi(scaled, roundi(cooldown * 0.8), cooldown)
	_set_tapin_cooldown(op_id, cooldown)
	if op != null:
		op.queue = _suspended_plans[op_id]
		op.clear_pending_go_code()
		op.active_path = PackedVector2Array()
		op.path_index = 0
		op.move_carry = 0.0
		op.move_blocked_from = 0
		op.halted = false
		_repair_resumed_plan(op)
		op.done = op.queue.is_complete()
		if not op.done:
			op.field_of_fire_deg = int(_suspended_bearings.get(op_id, -1))
			if op.field_of_fire_deg >= 0:
				op.facing_deg = op.field_of_fire_deg
	_suspended_plans.erase(op_id)
	_suspended_bearings.erase(op_id)
	tapin_bursts.erase(op_id)


static func _aim_redirect(op: SimOperative, aim_deg: float) -> void:
	op.facing_deg = aim_deg
	op.field_of_fire_deg = roundi(fposmod(aim_deg, 360.0)) % 360


func _process_overrides() -> void:
	for oc in override_stream:
		if oc.tick != tick:
			continue
		if oc.release_ai:
			_resume_plan(oc.op_id)
			continue
		for o in operatives:
			if o.id != oc.op_id or not o.is_alive():
				continue
			if oc.use_slot:
				var fmap := map_on_floor(o.floor_idx)
				var goal := Vector2i(int(round(oc.move_dir.x)), int(round(oc.move_dir.y)))
				if oc.preserve_plan and not has_suspended_plan(o.id):
					# Keep the command cursor, then path from the new cell on release.
					_suspended_plans[o.id] = o.queue
					_suspended_bearings[o.id] = o.field_of_fire_deg
					o.queue = CommandQueue.new(o.id)
					tapin_bursts[o.id] = SimConstants.TAPIN_MAX_BURST_TICKS + SimConstants.TAPIN_HANDOFF_TICKS
					tapin_unit_cooldowns.erase(o.id)
					o.move_carry = 0.0
				elif oc.preserve_plan:
					_aim_redirect(o, oc.aim_deg)
				else:
					# Older recordings used immediate, permanent redirects.
					o.facing_deg = oc.aim_deg
					o.field_of_fire_deg = int(round(fposmod(oc.aim_deg, 360.0)))
				if goal == GridUtil.cell_of(o.pos):
					var empty: Array[AgentCommand] = []
					o.queue.reset(empty)
					o.active_path = PackedVector2Array()
					o.path_index = 0
					o.clear_pending_go_code()
					o.halted = false
					o.done = true
				elif fmap.in_bounds(goal) and not fmap.is_solid(goal):
					var mv := AgentCommand.new()
					mv.command_type = AgentCommand.CommandType.MOVE_TO_CELL
					mv.target_cell = goal
					var cmds: Array[AgentCommand] = [mv]
					o.queue.reset(cmds)
					o.active_path = PackedVector2Array()
					o.path_index = 0
					o.clear_pending_go_code()
					o.halted = false
					o.done = false
					o.move_blocked_from = 0
				continue
			if oc.aim_deg != 0.0:
				o.facing_deg = oc.aim_deg
			var md_q16: Vector2i = FpMath.vec_to_q16(oc.move_dir)
			if FpMath.vec_len_q16(md_q16) > 0:
				var dir_q16: Vector2i = FpMath.vec_norm_q16(md_q16)
				var mstep_q16: int = o.speed_q16_per_tick() * int(SimConstants.BASE_SPEED_CELLS_PER_SEC)
				var cand := FpMath.vec_from_q16(FpMath.vec_to_q16(o.pos) + Vector2i(FpMath.mul_q16(dir_q16.x, mstep_q16), FpMath.mul_q16(dir_q16.y, mstep_q16)))
				var fmap2 := map_on_floor(o.floor_idx)
				var ccell := GridUtil.cell_of(cand)
				if fmap2.in_bounds(ccell) and not fmap2.is_solid(ccell):
					o.pos = cand


func schedule_go_code(code: StringName, faction_id: int = -1) -> void:
	var event := {"t": tick + 1, "code": String(code)}
	if faction_id >= 0:
		event["faction_id"] = faction_id
	go_code_stream.append(event)


func _process_go_code_stream() -> void:
	for e in go_code_stream:
		if int(e["t"]) == tick:
			issue_go_code(StringName(String(e["code"])), int(e.get("faction_id", -1)))


func _squad_name_of(o: SimOperative) -> StringName:
	if squad_config != null:
		for sq in SquadConfig.SQUADS:
			if squad_config.members(sq).has(o.id):
				return sq
	return SquadConfig.SQUADS[posmod(o.id, SquadConfig.SQUADS.size())]


static func _go_key(code: StringName, faction_id: int) -> StringName:
	return code if faction_id < 0 else StringName("%d:%s" % [faction_id, code])


func issue_go_code(code: StringName, faction_id: int = -1) -> void:
	if go_code_ready(code, faction_id):
		return
	go_codes_issued[_go_key(code, faction_id)] = true
	var released_squads: Array[StringName] = []
	var released_ops: Array[int] = []
	for sq in SquadConfig.SQUADS:
		var squad_released := false
		for o in operatives:
			if faction_id >= 0 and o.faction_id != faction_id:
				continue
			if _squad_name_of(o) != sq:
				continue
			if o.pending_go_code != code and o.wait_code != code:
				continue
			o.clear_pending_go_code()
			if o.queue != null:
				o.queue.advance_cursor()
			released_ops.append(o.id)
			squad_released = true
			journal.append({"t": tick, "ev": &"go_released", "op": o.id, "code": String(code)})
		if squad_released:
			released_squads.append(sq)
	var release := {
		"t": tick,
		"ev": &"go_code_released",
		"kind": &"go_code_released",
		"code": String(code),
		"squads": released_squads,
		"ops": released_ops,
		"message": String(code).to_upper() + " GO",
	}
	var issued := {"t": tick, "ev": &"go_issued", "code": String(code)}
	if faction_id >= 0:
		release["faction_id"] = faction_id
		issued["faction_id"] = faction_id
	journal.append(release)
	journal.append(issued)


func go_code_ready(code: StringName, faction_id: int = -1) -> bool:
	return go_codes_issued.has(code) or (faction_id >= 0 and go_codes_issued.has(_go_key(code, faction_id)))


func heartbeat_radius_of(o: SimOperative) -> int:
	return int(o.heartbeat_radius)


func sound_event(cell: Vector2i, kind: StringName, floor_idx: int = 0) -> void:
	ai.blackboard.record_acoustic(cell, kind, tick, floor_idx if rules_revision >= 2 else 0)


func smoke_blocks_sight(from: Vector2, to: Vector2, floor_idx: int) -> bool:
	if rules_revision < 2:
		return false
	var field := ai.influence_for_floor(floor_idx)
	if field.smoke_zones.is_empty():
		return false
	return field.is_smoked(GridUtil.cell_of(from)) or field.is_smoked(GridUtil.cell_of(to)) or not CombatSystem.line_clear(from, to, field.smoke_edges)


func routes_settled() -> bool:
	if operatives.is_empty() or not pending.is_empty() or not entities.is_empty():
		return false
	for op in operatives:
		if op.is_alive() and (has_suspended_plan(op.id) or not (op.done or op.halted)):
			return false
	return true


func check_mission() -> Dictionary:
	var dead := 0
	var alive := 0
	var all_finished := not operatives.is_empty()
	var objectives_left := 0
	for o in operatives:
		if o.is_alive():
			alive += 1
		else:
			dead += 1
		all_finished = all_finished and (o.done or o.halted or not o.is_alive())
	for fl in range(floor_maps.size()):
		var fm: GreyboxMap = floor_maps[fl]
		for obj in fm.objectives:
			var cell := CpuCommander._cell_from_entry(obj)
			if fm.in_bounds(cell) and not _has_ops_at_floor(cell, fl):
				objectives_left += 1
	var special_left := special_objects.incomplete_count() if special_objects != null else 0
	var detonated := special_objects.any_detonated() if special_objects != null else false
	var all_dead := not operatives.is_empty() and dead == operatives.size()
	var complete := all_dead or (not detonated and all_finished and pending.is_empty() and entities.is_empty() and special_left == 0)
	return {"complete": complete, "dead": dead, "alive": alive, "objectives_left": objectives_left + special_left, "detonated": detonated}


func _has_ops_at_floor(c: Vector2i, f: int) -> bool:
	for o in operatives:
		if o.is_alive() and o.floor_idx == f and GridUtil.cell_of(o.pos) == c:
			return true
	return false


func _has_ops_at(c: Vector2i) -> bool:
	for o in operatives:
		if o.is_alive() and GridUtil.cell_of(o.pos) == c:
			return true
	return false


func _has_spawns_at(c: Vector2i) -> bool:
	for op in enemy_actors.values():
		var e: SimOperative = op
		if e.is_alive() and GridUtil.cell_of(e.pos) == c:
			return true
	return false


func record_funnel_encounter(cell: Vector2i, op_id: int) -> void:
	fatal_funnel_history.append({"t": tick, "cell": [int(cell.x), int(cell.y)], "op": op_id})
	journal.append({"t": tick, "ev": &"funnel_hit", "op": op_id, "cell": [int(cell.x), int(cell.y)]})


func step() -> void:
	tick += 1
	tick_overlays()
	_process_go_code_stream()
	if tapin_player_cooldown > 0:
		tapin_player_cooldown -= 1
	_tick_down_tapin()
	_tick_drones()
	_process_overrides()
	_process_pending()
	_step_entities()
	ai.step_world(self)
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
	_step_hostages()
	_step_custody()
	special_objects.step(self)
	victory.step(self)
	if pvp != null:
		pvp.step(self)


func _tick_drones() -> void:
	for d in drones:
		if not d.destroyed:
			d.battery -= 1
			if d.battery <= 0:
				d.destroyed = true


func spawn_drone(owner_op: int) -> SimDrone:
	var d := SimDrone.new()
	d.id = drones.size()
	d.owner_op = owner_op
	d.kind = SimDrone.Class.GROUND_RECON
	drones.append(d)
	return d


func destroy_drone(id: int) -> void:
	for d in drones:
		if d.id == id:
			d.destroyed = true


func _tick_down_tapin() -> void:
	for player in _player_cooldowns:
		_player_cooldowns[player] = maxi(0, int(_player_cooldowns[player]) - 1)
	for k in tapin_unit_cooldowns.keys():
		tapin_unit_cooldowns[k] = int(tapin_unit_cooldowns[k]) - 1
	for k in tapin_bursts.keys():
		tapin_bursts[k] = int(tapin_bursts[k]) - 1
		if not has_suspended_plan(k):
			continue
		var op := _find_operative_by_id(k)
		if tapin_bursts[k] <= 0 or op == null or not op.is_alive():
			_resume_plan(k)
		elif tapin_bursts[k] == SimConstants.TAPIN_MAX_BURST_TICKS:
			for command in override_stream:
				if command.op_id == k and command.tick == tick - SimConstants.TAPIN_HANDOFF_TICKS:
					_aim_redirect(op, command.aim_deg)
					break


func all_done() -> bool:
	for o in operatives:
		if not o.done:
			return false
	return true


func _overrides_arr() -> Array:
	var arr := []
	for oc in override_stream:
		arr.append(oc.to_dict())
	return arr


func snapshot_data() -> Dictionary:
	var issued_arr: Array[String] = []
	for k in go_codes_issued.keys():
		issued_arr.append(String(k))
	issued_arr.sort()
	var ops_arr: Array = []
	for o in operatives:
		ops_arr.append(o.to_dict())
	var pending_arr: Array = []
	for e in pending:
		var pending_row := {
			"due": int(e["due"]),
			"cx": int(e["cx"]),
			"cy": int(e["cy"]),
			"floor": int(e.get("floor", 0)),
			"op": int(e["op"]),
		}
		if bool(e.get("quiet", false)):
			pending_row["quiet"] = true
		pending_arr.append(pending_row)
	var extra_floors: Array = []
	for fl in range(1, floor_maps.size()):
		extra_floors.append(floor_maps[fl].to_slice_dict())
	var entities_arr: Array = []
	for e in entities:
		entities_arr.append(e.to_dict())
	var enemies_arr: Array = []
	var enemy_ids: Array = enemy_actors.keys()
	enemy_ids.sort()
	for id in enemy_ids:
		enemies_arr.append((enemy_actors[id] as SimOperative).to_dict())
	var drones_arr: Array = []
	for drone in drones:
		drones_arr.append(drone.to_dict())
	var vehicles_arr: Array = []
	for vehicle in vehicles:
		vehicles_arr.append(vehicle.to_dict())
	var snap_out := {
		"tick": tick,
		"rng_seed": rng_seed_value,
		"rng_state": rng.to_state(),
		"go_issued": issued_arr,
		"map": map.to_dict(),
		"floor_maps": extra_floors,
		"pending": pending_arr,
		"entities": entities_arr,
		"override_stream": _overrides_arr(),
		"operatives": ops_arr,
		"enemy_actors": enemies_arr,
		"ai": ai.to_dict(rules_revision >= 2),
		"combat": combat.to_dict(),
		"drones": drones_arr,
		"vehicles": vehicles_arr,
		"door_system": door_system.to_array(),
		"suppression": _int_dict_pairs(ballistics.suppression),
		"journal": journal.duplicate(true),
		"entity_seq": entity_seq,
		"go_code_stream": go_code_stream.duplicate(true),
		"tapin_points": tapin_points,
		"tapin_player_cooldown": tapin_player_cooldown,
		"tapin_unit_cooldowns": _int_dict_pairs(tapin_unit_cooldowns),
		"tapin_bursts": _int_dict_pairs(tapin_bursts),
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
		"victory": victory.to_dict(),
		"switch_system": switch_system.to_array(),
		"switch_visited": _sorted_keys_arr(_switch_visited),
	}
	if rules_revision >= 2:
		snap_out["rules_revision"] = rules_revision
		if gas_map.count(0) != gas_map.size():
			snap_out["gas"] = Array(gas_map)
	if squad_config != null:
		snap_out["squads"] = squad_config.to_dict()
	if pvp != null:
		snap_out["pvp"] = pvp.to_dict()
	if not _player_points.is_empty():
		snap_out["player_points"] = _int_dict_pairs(_player_points)
	if not _player_cooldowns.is_empty():
		snap_out["player_cooldowns"] = _int_dict_pairs(_player_cooldowns)
	if not _suspended_plans.is_empty():
		var queues := []
		var ids := _suspended_plans.keys()
		ids.sort()
		for id in ids:
			queues.append(_suspended_plans[id].to_dict())
		snap_out["suspended_plans"] = queues
		if not _suspended_bearings.is_empty():
			snap_out["suspended_bearings"] = _int_dict_pairs(_suspended_bearings)
	if not recon_pings.is_empty():
		snap_out["recon_pings"] = recon_pings.duplicate(true)
	if not hostages.is_empty():
		var h_arr: Array = []
		for h in hostages:
			h_arr.append(h.to_dict())
		snap_out["hostages"] = h_arr
	if not secured_enemies.is_empty():
		snap_out["secured_enemies"] = _int_dict_pairs(secured_enemies)
	if difficulty != int(SimConstants.Difficulty.VETERAN):
		snap_out["difficulty"] = difficulty
	if special_objects != null and not special_objects.is_empty_state():
		snap_out["special_objects"] = special_objects.to_dict()
	return snap_out


static func _sorted_keys_arr(dict: Dictionary) -> Array:
	var keys: Array = dict.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append(String(k))
	return out


func _funnel_visited_arr() -> Array:
	var keys: Array = _funnel_visited.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append(String(k))
	return out


static func _int_dict_pairs(d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append([int(k), int(d[k])])
	return out


static func _pairs_to_int_dict(pairs: Array) -> Dictionary:
	var out := {}
	for p in pairs:
		out[int(p[0])] = int(p[1])
	return out


func restore_from_data(d: Dictionary) -> void:
	rules_revision = int(d.get("rules_revision", 1))
	recon_pings.clear()
	for rp in d.get("recon_pings", []):
		var ping: Dictionary = rp.duplicate(true)
		for key in ["floor", "until_tick", "id", "faction_id"]:
			if ping.has(key):
				ping[key] = int(ping[key])
		ping.cell = [int(ping.cell[0]), int(ping.cell[1])]
		recon_pings.append(ping)
	hostages.clear()
	for hd in d.get("hostages", []):
		hostages.append(SimHostage.from_dict(hd))
	secured_enemies.clear()
	for sp_row in d.get("secured_enemies", []):
		secured_enemies[int(sp_row[0])] = true
	tick = int(d["tick"])
	rng_seed_value = int(d["rng_seed"])
	# PR-C (M10): rng_state is a DeterministicRng state dict. Legacy
	# snapshots/manifests stored a RandomNumberGenerator int state, which
	# cannot resume this stream; for those, restart the stream from the
	# seed. That is exact for every real use: initial snapshots are always
	# captured at tick 0, before any draw, where from_seed IS the state.
	var rs: Variant = d.get("rng_state", {})
	if rs is Dictionary:
		rng = DeterministicRng.from_state(rs as Dictionary)
	else:
		rng = DeterministicRng.from_seed(rng_seed_value)
	go_codes_issued.clear()
	for s in d.get("go_issued", []):
		go_codes_issued[StringName(String(s))] = true
	map = GreyboxMap.from_dict(d.get("map", {}))
	squad_config = SquadConfig.from_dict(d["squads"]) if d.get("squads") is Dictionary else null
	floor_maps.clear()
	floor_maps.append(map)
	var extra: Array = d.get("floor_maps", [])
	if not extra.is_empty():
		for fd in extra:
			floor_maps.append(GreyboxMap.from_dict(fd))
	else:
		for fl in range(1, map.floor_count):
			floor_maps.append(map.slice_map(fl))
	reset_overlays()
	if d.get("gas") is Array and d.gas.size() == gas_map.size():
		gas_map = PackedByteArray(d.gas)
	pending.clear()
	for e in d.get("pending", []):
		var pending_row := {
			"due": int(e["due"]),
			"cx": int(e["cx"]),
			"cy": int(e["cy"]),
			"floor": int(e.get("floor", 0)),
			"op": int(e["op"]),
		}
		if bool(e.get("quiet", false)):
			pending_row["quiet"] = true
		pending.append(pending_row)
	entities.clear()
	for ed in d.get("entities", []):
		entities.append(SimEntity.from_dict(ed))
	operatives.clear()
	for od in d.get("operatives", []):
		operatives.append(SimOperative.from_dict(od))
	journal = d.get("journal", []).duplicate(true)
	override_stream.clear()
	for od in d.get("override_stream", []):
		override_stream.append(OverrideCommand.from_dict(od))
	entity_seq = int(d.get("entity_seq", entities.size()))
	go_code_stream.clear()
	for g in d.get("go_code_stream", []):
		var event := {"t": int(g["t"]), "code": String(g["code"])}
		if g.has("faction_id"):
			event["faction_id"] = int(g["faction_id"])
		go_code_stream.append(event)
	_player_points = _pairs_to_int_dict(d.get("player_points", []))
	_player_cooldowns = _pairs_to_int_dict(d.get("player_cooldowns", []))
	_suspended_bearings = _pairs_to_int_dict(d.get("suspended_bearings", []))
	_suspended_plans.clear()
	for data in d.get("suspended_plans", []):
		var queue := CommandQueue.from_dict(data)
		_suspended_plans[queue.operative_id] = queue
	tapin_points = int(d.get("tapin_points", SimConstants.TAPIN_COMMAND_POINTS_MAX))
	tapin_player_cooldown = int(d.get("tapin_player_cooldown", 0))
	tapin_unit_cooldowns = _pairs_to_int_dict(d.get("tapin_unit_cooldowns", []))
	tapin_bursts = _pairs_to_int_dict(d.get("tapin_bursts", []))
	fatal_funnel_history = d.get("fatal_funnels", []).duplicate(true)
	_funnel_visited.clear()
	for fk in d.get("funnel_visited", []):
		_funnel_visited[String(fk)] = true

	drones.clear()
	for dd in d.get("drones", []):
		drones.append(SimDrone.from_dict(dd))
	vehicles.clear()
	for vd in d.get("vehicles", []):
		vehicles.append(SimVehicle.from_dict(vd))
	enemy_actors.clear()
	for ed in d.get("enemy_actors", []):
		var enemy := SimOperative.from_dict(ed)
		enemy_actors[enemy.id] = enemy
	ai = AiCoordinator.from_dict(d.get("ai", {}))
	influence_map = ai.influence
	cpu_commander = ai.commander
	combat = CombatSystem.from_dict(d.get("combat", {}))
	door_system = DoorSystem.from_array(d.get("door_system", []))
	ballistics = BallisticsSuppression.new()
	ballistics.suppression = _pairs_to_int_dict(d.get("suppression", []))
	victory = VictoryConditions.from_dict(d.get("victory", {}))
	pvp = PvpMatch.from_dict(d.pvp, floor_maps) if d.get("pvp") is Dictionary else null
	switch_system = SwitchSystem.from_array(d.get("switch_system", []))
	difficulty = clampi(int(d.get("difficulty", int(SimConstants.Difficulty.VETERAN))), 0, 2)
	special_objects = SpecialObjectSystem.from_dict(d.get("special_objects", {}))
	_switch_visited.clear()
	for sk in d.get("switch_visited", []):
		_switch_visited[String(sk)] = true


func state_hash() -> String:
	return JSON.stringify(snapshot_data(), "", true, true).sha256_text()


func _process_pending() -> void:
	var keep: Array[Dictionary] = []
	for e in pending:
		if int(e["due"]) <= tick:
			var cell := Vector2i(int(e["cx"]), int(e["cy"]))
			var fl := int(e.get("floor", 0))
			map_on_floor(fl).open_door(cell)
			if bool(e.get("quiet", false)):
				door_system.unlock_quietly(cell)
				journal.append({"t": tick, "ev": &"door_lockpicked", "cx": cell.x, "cy": cell.y, "floor": fl})
			else:
				door_system.breach(cell, &"c4")
				sound_event(cell, &"door_breach", fl)
				var blast_pos := Vector2(cell) + Vector2(0.5, 0.5)
				for h in hostages:
					# PF-K (P-m12): pure threshold check — compare squared distances.
					if h.is_alive() and h.floor_idx == fl and h.pos.distance_squared_to(blast_pos) <= 3.5 * 3.5:
						h.duck_ticks = maxi(h.duck_ticks, 90)
				journal.append({"t": tick, "ev": &"breach_opened", "cx": cell.x, "cy": cell.y, "floor": fl})
		else:
			keep.append(e)
	pending = keep


func _step_operative(o: SimOperative) -> void:
	if o.done or o.halted or not o.is_alive():
		return
	if tapin_handoff_remaining(o.id) > 0:
		return
	if o.cooldown_ticks > 0:
		o.cooldown_ticks -= 1
		return
	if o.pending_go_code != &"":
		if not go_code_ready(o.pending_go_code, o.faction_id):
			return
		o.clear_pending_go_code()
		o.queue.advance_cursor()
		journal.append({"t": tick, "ev": &"go_released", "op": o.id})
	if combat.holds_position(o):
		return
	while true:
		var cmd := o.queue.peek_next()
		if cmd == null:
			o.done = true
			o.move_carry = 0.0
			journal.append({"t": tick, "ev": &"op_done", "op": o.id})
			return
		match cmd.command_type:
			AgentCommand.CommandType.SET_STANCE:
				o.stance = cmd.stance_name
				journal.append({"t": tick, "ev": &"stance_set", "op": o.id, "stance": String(cmd.stance_name)})
				o.queue.advance_cursor()
			AgentCommand.CommandType.SET_FIELD_OF_FIRE:
				o.field_of_fire_deg = cmd.bearing_deg
				if cmd.bearing_deg >= 0:
					o.facing_deg = cmd.bearing_deg
				journal.append({"t": tick, "ev": &"fof_set", "op": o.id, "bearing": cmd.bearing_deg})
				o.queue.advance_cursor()
			AgentCommand.CommandType.WAIT_GO_CODE:
				if go_code_ready(cmd.go_code, o.faction_id):
					o.queue.advance_cursor()
				else:
					o.set_pending_go_code(cmd.go_code)
					o.move_carry = 0.0
					journal.append({"t": tick, "ev": &"go_wait", "op": o.id, "code": String(cmd.go_code)})
					return
			AgentCommand.CommandType.MOVE_TO_CELL:
				_step_move(o, cmd)
				return
			AgentCommand.CommandType.SET_MODE:
				# m53: an unknown ROE string is rejected loudly instead of
				# silently falling through to advance-like behaviour — the
				# mode is left unchanged and the bad command is dropped.
				if cmd.mode_name != &"" and not CombatSystem.MODES.has(cmd.mode_name):
					push_error("TacPlanShooter: rejecting unknown ROE mode '%s' for operative %d (valid: engage/advance/escort)" % [String(cmd.mode_name), o.id])
					journal.append({"t": tick, "ev": &"mode_rejected", "op": o.id, "mode": String(cmd.mode_name)})
				else:
					o.mode_name = cmd.mode_name
					journal.append({"t": tick, "ev": &"mode_set", "op": o.id, "mode": String(cmd.mode_name)})
				o.queue.advance_cursor()
			AgentCommand.CommandType.USE_STAIRS:
				var from_cell := _stair_approach(o, cmd, o.queue.cursor)
				var dest_floor := clampi(cmd.target_floor, 0, maxi(floor_maps.size() - 1, 0))
				var dest_map := map_on_floor(dest_floor)
				if from_cell.x < 0 or GridUtil.cell_of(o.pos) != from_cell or not dest_map.in_bounds(cmd.target_cell) or dest_map.is_solid(cmd.target_cell):
					var fmap_now := map_on_floor(o.floor_idx)
					if from_cell.x >= 0 and not fmap_now.is_solid(from_cell) and not GridPathfinder.find_path(fmap_now, GridUtil.cell_of(o.pos), from_cell).is_empty():
						_insert_return_move(o, from_cell)
						continue
					journal.append({"t": tick, "ev": &"stairs_rejected", "op": o.id, "from_floor": o.floor_idx, "tx": int(cmd.target_cell.x), "ty": int(cmd.target_cell.y), "to_floor": dest_floor, "reason": "no_route_to_stairs" if from_cell.x >= 0 else "no_stair_approach"})
					o.queue.advance_cursor()
					continue
				o.floor_idx = dest_floor
				o.pos = Vector2(cmd.target_cell) + Vector2(0.5, 0.5)
				o.active_path = PackedVector2Array()
				o.path_index = 0
				o.move_carry = 0.0
				journal.append({"t": tick, "ev": &"stairs_used", "op": o.id, "floor": o.floor_idx, "cx": cmd.target_cell.x, "cy": cmd.target_cell.y})
				o.queue.advance_cursor()
			AgentCommand.CommandType.PERFORM_ACTION:
				o.move_carry = 0.0
				_step_action(o, cmd)
				return
			_:
				o.queue.advance_cursor()


func _step_move(o: SimOperative, cmd: AgentCommand) -> void:
	var fmap := map_on_floor(o.floor_idx)
	if o.active_path.size() == 0:
		var start := GridUtil.cell_of(o.pos)
		var goal := cmd.target_cell
		if not fmap.in_bounds(goal):
			journal.append({"t": tick, "ev": &"move_rejected", "op": o.id, "tx": int(goal.x), "ty": int(goal.y)})
			o.queue.advance_cursor()
			return
		var path := GridPathfinder.find_path(fmap, start, goal)
		if path.is_empty():
			# M20: find_path returns [] both when the goal is unreachable
			# and when the operative's own start cell is solid (e.g. a door
			# closed under it) — journal it instead of silently dropping
			# the move. start == goal returns [goal] (size 1), not [].
			var reason := "no_route"
			if fmap.is_solid(start):
				reason = "start_solid"
			elif fmap.is_solid(goal):
				reason = "goal_solid"
			journal.append({"t": tick, "ev": &"move_unreachable", "op": o.id, "tx": int(goal.x), "ty": int(goal.y), "sx": int(start.x), "sy": int(start.y), "reason": reason})
			o.queue.advance_cursor()
			return
		if path.size() == 1:
			# start == goal: already there.
			o.queue.advance_cursor()
			return
		var centers := PackedVector2Array()
		for c in path:
			centers.append(Vector2(c) + Vector2(0.5, 0.5))
		o.active_path = centers
		o.path_index = 0
		journal.append({"t": tick, "ev": &"move_start", "op": o.id, "tx": int(goal.x), "ty": int(goal.y)})
	var committed := false
	var remaining := 0.0
	if rules_revision < 3:
		var rev2: Dictionary = LegacyFloatReplay.step_move_rev2(self, o, fmap)
		committed = bool(rev2["committed"])
		remaining = float(rev2["remaining"])
	else:
		var rem_q16: int = o.speed_q16_per_tick() + FpMath.to_q16(o.move_carry)
		o.move_carry = 0.0
		while rem_q16 > 0 and o.path_index < o.active_path.size() - 1:
			var pos_q16: Vector2i = FpMath.vec_to_q16(o.pos)
			var tgt_q16: Vector2i = FpMath.vec_to_q16(o.active_path[o.path_index + 1])
			var st: PackedInt32Array = FpMath.step_toward_q16(pos_q16.x, pos_q16.y, tgt_q16.x, tgt_q16.y, rem_q16)
			var cand := FpMath.vec_from_q16(Vector2i(st[0], st[1]))
			var next_idx: int = o.path_index + (1 if st[4] == 1 else 0)
			var rem_after_q16: int = st[2]
			var cell := GridUtil.cell_of(cand)
			if not fmap.in_bounds(cell) or fmap.is_solid(cell):
				if o.move_blocked_from == 0:
					o.move_blocked_from = tick
					journal.append({"t": tick, "ev": &"move_blocked", "op": o.id, "x": cand.x, "y": cand.y})
				elif tick - o.move_blocked_from >= BLOCKED_HALT_TICKS:
					o.halted = true
					o.active_path = PackedVector2Array()
					o.path_index = 0
					o.move_blocked_from = 0
					journal.append({"t": tick, "ev": &"move_blocked_halt", "op": o.id, "x": cand.x, "y": cand.y, "blocked_for": BLOCKED_HALT_TICKS})
				break
			o.pos = cand
			o.path_index = next_idx
			rem_q16 = rem_after_q16
			committed = true
			if o.move_blocked_from != 0:
				journal.append({"t": tick, "ev": &"move_unblocked", "op": o.id, "x": cand.x, "y": cand.y})
				o.move_blocked_from = 0
			if o.field_of_fire_deg < 0 and tgt_q16 != pos_q16:
				o.facing_deg = FpMath.from_q16(st[3])
		remaining = FpMath.from_q16(rem_q16)
	if committed and o.path_index >= o.active_path.size() - 1:
		o.active_path = PackedVector2Array()
		journal.append({"t": tick, "ev": &"move_end", "op": o.id, "px": o.pos.x, "py": o.pos.y})
		o.queue.advance_cursor()
		var nxt := o.queue.peek_next()
		o.move_carry = remaining if nxt != null and nxt.command_type == AgentCommand.CommandType.MOVE_TO_CELL else 0.0
	if committed:
		if not fmap.chokepoints.is_empty():
			var c_now := GridUtil.cell_of(o.pos)
			for cp in fmap.chokepoints:
				var cp_cell := CpuCommander._cell_from_entry(cp)
				if cp_cell == c_now:
					var fk := "%d:%d,%d,%d" % [o.id, o.floor_idx, cp_cell.x, cp_cell.y]
					if not _funnel_visited.has(fk):
						_funnel_visited[fk] = true
						record_funnel_encounter(cp_cell, o.id)
		var sw_cell := GridUtil.cell_of(o.pos)
		if switch_system.has_switch(o.floor_idx, sw_cell):
			var sk := "%d:%s" % [o.id, SwitchSystem.key_of(o.floor_idx, sw_cell)]
			if not _switch_visited.has(sk):
				_switch_visited[sk] = true
				var res := switch_system.toggle_at(o.floor_idx, sw_cell, fmap, door_system)
				if bool(res.get("changed", false)):
					journal.append({"t": tick, "ev": &"switch_toggled", "op": o.id, "id": String(res["id"]), "active": bool(res["active"])})
		_check_collision(o)


func _step_action(o: SimOperative, cmd: AgentCommand) -> void:
	var fmap := map_on_floor(o.floor_idx)
	var target := cmd.target_cell
	var target_center := Vector2(target) + Vector2(0.5, 0.5)
	# PF-K (P-m12): pure threshold check — compare squared distances.
	var range_cells := float(SimConstants.ACTION_MAX_RANGE_CELLS)
	var in_range := o.pos.distance_squared_to(target_center) <= range_cells * range_cells
	var is_door := fmap.door_cells.has(target)
	var is_door_tool := (
		cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE
		or cmd.action_kind == AgentCommand.ActionKind.LOCKPICK
		or cmd.action_kind == AgentCommand.ActionKind.UNDERDOOR_CAM
	)
	var valid := fmap.in_bounds(target) and in_range
	if is_door_tool:
		valid = valid and is_door
	else:
		valid = valid and not fmap.is_solid(target)
	if not valid:
		journal.append({
			"t": tick,
			"ev": &"action_rejected",
			"op": o.id,
			"kind": int(cmd.action_kind),
			"tx": int(target.x),
			"ty": int(target.y),
		})
		o.queue.advance_cursor()
		return
	var fuse := o.demolitions_fuse_ticks(SimConstants.ACTION_FUSE_TICKS)
	o.cooldown_ticks = SimConstants.ACTION_COOLDOWN_TICKS
	journal.append({
		"t": tick,
		"ev": &"action",
		"op": o.id,
		"kind": int(cmd.action_kind),
		"tx": int(target.x),
		"ty": int(target.y),
		"fuse": fuse,
	})
	if cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE:
		pending.append({
			"due": tick + fuse,
			"cx": int(target.x),
			"cy": int(target.y),
			"floor": o.floor_idx,
			"op": o.id,
			"quiet": false,
		})
	elif cmd.action_kind == AgentCommand.ActionKind.LOCKPICK:
		pending.append({
			"due": tick + 45,
			"cx": int(target.x),
			"cy": int(target.y),
			"floor": o.floor_idx,
			"op": o.id,
			"quiet": true,
		})
	elif cmd.action_kind == AgentCommand.ActionKind.UNDERDOOR_CAM:
		var cam_e := SimEntity.new()
		cam_e.id = entity_seq
		cam_e.kind = int(AgentCommand.ActionKind.UNDERDOOR_CAM)
		cam_e.op_id = o.id
		cam_e.pos = target_center
		cam_e.floor_idx = o.floor_idx
		cam_e.spawned_tick = tick
		cam_e.due_tick = tick + 18
		entities.append(cam_e)
		entity_seq += 1
		journal.append({"t": tick, "ev": &"entity_spawned", "id": cam_e.id, "op": o.id, "kind": cam_e.kind, "tx": int(target.x), "ty": int(target.y), "floor": o.floor_idx})
	elif cmd.action_kind != AgentCommand.ActionKind.NONE:
		var e := SimEntity.new()
		e.id = entity_seq
		e.kind = int(cmd.action_kind)
		e.op_id = o.id
		e.pos = target_center
		e.floor_idx = o.floor_idx
		e.spawned_tick = tick
		e.due_tick = tick + SimConstants.ACTION_ENTITY_LIFE_TICKS
		entities.append(e)
		entity_seq += 1
		journal.append({"t": tick, "ev": &"entity_spawned", "id": e.id, "op": o.id, "kind": e.kind, "tx": int(target.x), "ty": int(target.y), "floor": o.floor_idx})
	o.queue.advance_cursor()


func _step_entities() -> void:
	var keep: Array[SimEntity] = []
	for e in entities:
		if e.done or e.due_tick > tick:
			keep.append(e)
			continue
		e.done = true
		_apply_entity_effect(e)
		journal.append({"t": tick, "ev": &"entity_effect", "id": e.id, "op": e.op_id, "kind": e.kind, "tx": int(e.pos.x), "ty": int(e.pos.y), "floor": e.floor_idx})
	entities = keep


# M14: faction of the operative that threw/spawned an entity (flashbang,
# frag). Unknown thrower ids fail safe to the player faction, so an
# unattributed blast can only affect non-player actors.
func _thrower_faction(op_id: int) -> int:
	for op in combat.actors(self):
		if op.id == op_id:
			return op.faction_id
	return 0


func _apply_entity_effect(e: SimEntity) -> void:
	if e.kind in [AgentCommand.ActionKind.TEAR_GAS, AgentCommand.ActionKind.SMOKE]:
		var origin := GridUtil.cell_of(e.pos)
		ai.influence_for_floor(e.floor_idx).add_smoke_zone(origin, 2, tick + 240)
		if e.kind == int(AgentCommand.ActionKind.SMOKE):
			spread_gas(origin, 2, 12, e.floor_idx if rules_revision >= 2 else 0)
		return
	if e.kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM):
		var faction := _thrower_faction(e.op_id)
		var start := recon_pings.size() if rules_revision >= 2 else 0
		var targets: Array = combat.actors(self) if rules_revision >= 2 else enemy_actors.values()
		for enemy: SimOperative in targets:
			if enemy == null or not enemy.is_alive() or enemy.floor_idx != e.floor_idx:
				continue
			if rules_revision >= 2 and enemy.faction_id == faction:
				continue
			if enemy.pos.distance_squared_to(e.pos) <= 5.5 * 5.5:
				var ec := GridUtil.cell_of(enemy.pos)
				var ping := {"cell": [ec.x, ec.y], "floor": e.floor_idx, "until_tick": tick + 360, "id": enemy.id}
				if rules_revision >= 2:
					ping["faction_id"] = faction
				recon_pings.append(ping)
		journal.append({"t": tick, "ev": &"underdoor_recon", "op": e.op_id, "pings": recon_pings.size() - start})
		return
	if e.kind == int(AgentCommand.ActionKind.FLASHBANG):
		var segs: Array = map_on_floor(e.floor_idx).get_wall_segments()
		var thrower_faction := _thrower_faction(e.op_id)
		for op in combat.actors(self):
			if op.done or not op.is_alive() or op.floor_idx != e.floor_idx:
				continue
			# PF-K (P-m12): pure threshold check — compare squared distances.
			if op.pos.distance_squared_to(e.pos) <= 2.5 * 2.5 and CombatSystem.line_clear(e.pos, op.pos, segs):
				# M14: a flashbang suppresses only the other faction — the
				# thrower's own squad is not suppressed by its own bang.
				# (The stun/morale half below stays enemy-only; see M15.)
				if op.faction_id != thrower_faction:
					ballistics.apply_suppression(op.id, 60)
				if ai.enemies.has(op.id):
					var brain: EnemyAi = ai.enemies[op.id]
					var alert_before: int = ai.blackboard.alert_of(op.id)
					brain.stun_ticks = ThreatBlackboard.flash_stun_ticks_for_alert(alert_before)
					brain.transition(int(EnemyAi.State.STUNNED))
					var morale_drop: int = 18 if AiCoordinator.has_nearby_ally(self, op, 4.0) else 25
					brain.morale = maxi(brain.morale - morale_drop, 0)
					ai.blackboard.set_alert(op.id, maxi(alert_before, int(ThreatBlackboard.Alert.ALERTED)))
					journal.append({"t": tick, "ev": &"flash_stun", "op": op.id, "by": e.op_id, "ticks": brain.stun_ticks})
		for h in hostages:
			# PF-K (P-m12): pure threshold check — compare squared distances.
			if h.is_alive() and h.floor_idx == e.floor_idx and h.pos.distance_squared_to(e.pos) <= 3.5 * 3.5:
				h.duck_ticks = maxi(h.duck_ticks, 90)
		return
	if e.kind != int(AgentCommand.ActionKind.FRAG):
		return
	# PF-K (P-m12): pure threshold checks below — compare squared distances.
	var frag_r := float(SimConstants.FRAG_RADIUS_CELLS)
	for op in combat.actors(self):
		if op.id == e.op_id or op.done or not op.is_alive() or op.floor_idx != e.floor_idx:
			continue
		# M14 (reverted for frags): a frag is deliberately indiscriminate —
		# it wounds the thrower's own squad too. The determinism harness
		# pins this as intended behavior ("danger close" is a player
		# decision): tests/determinism_harness.gd ~line 540 asserts a
		# friendly caught in the blast takes FRAG_DAMAGE. The faction
		# check applies to flashbangs only (above); enemy GOAP already
		# refuses frags when a hostage is near.
		if op.pos.distance_squared_to(e.pos) <= frag_r * frag_r:
			op.hp = maxi(op.hp - SimConstants.FRAG_DAMAGE, 0)
			if op.hp == 0:
				op.health = &"kia"
				journal.append({"t": tick, "ev": &"kia", "op": op.id, "by": e.op_id})
			elif op.hp <= CombatSystem.WOUNDED_HP:
				op.health = &"wounded"
	for h in hostages:
		if not h.is_alive() or h.floor_idx != e.floor_idx:
			continue
		if h.pos.distance_squared_to(e.pos) <= frag_r * frag_r:
			h.hp = maxi(h.hp - SimConstants.FRAG_DAMAGE, 0)
			if h.pos.distance_squared_to(e.pos) <= 0.75 * 0.75:
				h.hp = 0
			h.duck_ticks = maxi(h.duck_ticks, 90)
			if h.hp == 0:
				h.state = int(SimHostage.State.KIA)
				journal.append({"t": tick, "ev": &"hostage_kia", "hostage": h.id, "by": e.op_id})


func _check_collision(o: SimOperative) -> void:
	var plan := _collision_plan(o)
	for p in operatives:
		if p == o or p.floor_idx != o.floor_idx or p.done or not p.is_alive():
			continue
		if p.active_path.is_empty() and p.queue.peek_next() == null:
			continue
		if _polyline_intersects(plan, _collision_plan(p)):
			o.halted = true
			p.halted = true
			journal.append({"t": tick, "ev": &"collision_halt", "op": o.id})
			journal.append({"t": tick, "ev": &"collision_halt", "op": p.id})


static func _collision_plan(o: SimOperative) -> Array[Vector2]:
	var out: Array[Vector2] = [o.pos]
	for i in range(o.path_index + 1, o.active_path.size()):
		out.append(o.active_path[i])
	return out


static func _polyline_intersects(a: Array[Vector2], b: Array[Vector2]) -> bool:
	if a.size() == 0 or b.size() == 0:
		return false
	if a.size() == 1:
		for i in range(b.size() - 1):
			if _point_on_segment(a[0], b[i], b[i + 1]):
				return true
	if b.size() == 1:
		for i in range(a.size() - 1):
			if _point_on_segment(b[0], a[i], a[i + 1]):
				return true
	for i in range(a.size() - 1):
		for j in range(b.size() - 1):
			if _segments_intersect(a[i], a[i + 1], b[j], b[j + 1]):
				return true
	return false


static func _point_on_segment(p: Vector2, a: Vector2, b: Vector2) -> bool:
	# PF-K (P-m12): pure threshold check — compare squared distances.
	if (b - a).length_squared() < 0.0001:
		return p.distance_squared_to(a) < 0.001 * 0.001
	var cross := (p - a).cross(b - a)
	if absf(cross) > 1e-4:
		return false
	var dot := (p - a).dot(b - a)
	return dot >= -1e-4 and dot <= (b - a).length_squared() + 1e-4


static func _segments_intersect(p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2) -> bool:
	var d1 := (p2 - p1).cross(p3 - p1)
	var d2 := (p2 - p1).cross(p4 - p1)
	var d3 := (p4 - p3).cross(p1 - p3)
	var d4 := (p4 - p3).cross(p2 - p3)
	if ((d1 > 0.0 and d2 < 0.0) or (d1 < 0.0 and d2 > 0.0)) and ((d3 > 0.0 and d4 < 0.0) or (d3 < 0.0 and d4 > 0.0)):
		return true
	if absf(d1) <= 1e-9 and _point_on_segment(p3, p1, p2):
		return true
	if absf(d2) <= 1e-9 and _point_on_segment(p4, p1, p2):
		return true
	if absf(d3) <= 1e-9 and _point_on_segment(p1, p3, p4):
		return true
	if absf(d4) <= 1e-9 and _point_on_segment(p2, p3, p4):
		return true
	return false
