# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimWorld
extends RefCounted

const DT := 1.0 / 60.0
# Flood-fill explosion block-graph throttle (REA wave 2, item 9 —
# OpenApoc battle.cpp:updatePathfinding LIMIT_PER_TICK = 10): at most
# ten block-graph revalidations per tick after a big explosion.
const PATH_UPDATE_LIMIT_PER_TICK := 10

var map: GreyboxMap = null
var floor_maps: Array[GreyboxMap] = []
var rng := RandomNumberGenerator.new()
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
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
var victory := VictoryConditions.new()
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
# Flood-fill explosion state (REA wave 2, item 9 — OpenApoc §D3,
# IDEAS-ONLY). destroyed_parts / damaged_parts / destroyed_ground are
# keyed "floor:x,y". damaged_parts holds remaining HP for a part that
# took blast damage but survived; destroyed_parts records parts the blast
# destroyed (walls removed from solid_cells, doors breached); destroyed_
# ground records floor cells whose ground tile swapped to destroyed-ground
# (never deleted — the cell stays walkable).
var destroyed_parts := {}
var damaged_parts := {}
var destroyed_ground := {}
# Block-graph revalidation queue: every destroyed part queues one entry;
# step() applies at most PATH_UPDATE_LIMIT_PER_TICK per tick.
var pending_path_updates: Array = []
var _path_update_keys := {}


static func overlay_index(cell: Vector2i, width: int) -> int:
	return cell.y * width + cell.x


func reset_overlays() -> void:
	var n := maxi(1, map.width_cells * map.height_cells)
	gas_map.resize(n)
	damage_map.resize(n)
	fog_map.resize(n)
	gas_map.fill(0)
	damage_map.fill(0)
	fog_map.fill(255)


func overlay_set(kind: StringName, cell: Vector2i, value: int) -> void:
	var idx := overlay_index(cell, map.width_cells)
	if idx < 0 or idx >= gas_map.size():
		return
	match kind:
		&"gas": gas_map[idx] = clampi(value, 0, 255)
		&"damage": damage_map[idx] = clampi(value, 0, 255)
		&"fog": fog_map[idx] = clampi(value, 0, 255)


func overlay_get(kind: StringName, cell: Vector2i) -> int:
	var idx := overlay_index(cell, map.width_cells)
	if idx < 0 or idx >= gas_map.size():
		return 0
	match kind:
		&"gas": return gas_map[idx]
		&"damage": return damage_map[idx]
		&"fog": return fog_map[idx]
	return 0


func spread_gas(origin: Vector2i, radius: int, ticks: int) -> void:
	for y in range(maxi(0, origin.y - radius), mini(map.height_cells, origin.y + radius + 1)):
		for x in range(maxi(0, origin.x - radius), mini(map.width_cells, origin.x + radius + 1)):
			var c := Vector2i(x, y)
			if Vector2(c - origin).length() <= float(radius) and not map.is_solid(c):
				overlay_set(&"gas", c, clampi(ticks * 16, 0, 255))


func tick_overlays() -> void:
	for i in range(gas_map.size()):
		if gas_map[i] > 0:
			gas_map[i] = maxi(0, gas_map[i] - 16)
		if damage_map[i] > 0:
			damage_map[i] = maxi(0, damage_map[i] - 8)


func _part_key(floor_idx: int, cell: Vector2i) -> String:
	return "%d:%d,%d" % [floor_idx, cell.x, cell.y]


func mark_ground_destroyed(cell: Vector2i, floor_idx: int) -> void:
	# Ground swaps to a destroyed-ground tile, never deleted: the cell
	# stays walkable and stays in the map; only its rendered state
	# changes (the view reads destroyed_ground for the scorch decal).
	destroyed_ground[_part_key(floor_idx, cell)] = true


func part_hp(cell: Vector2i, floor_idx: int) -> int:
	var key := _part_key(floor_idx, cell)
	if damaged_parts.has(key):
		return int(damaged_parts[key])
	var fmap := map_on_floor(floor_idx)
	if fmap.door_cells.has(cell):
		return 25
	var mat: StringName = fmap.wall_materials.get(cell, &"drywall")
	return int(CombatSystem.EXPLOSION_PART_HP.get(mat, CombatSystem.EXPLOSION_PART_HP[&"default"]))


func damage_map_part(cell: Vector2i, floor_idx: int, power: int) -> bool:
	# Applies blast power to one map part (wall or door). A damaged part
	# swaps type: it keeps its cell and its remaining HP until the HP is
	# gone, then it is destroyed — the cell leaves solid_cells (or the
	# door is breached open) and the part is recorded in destroyed_parts.
	# Returns true when the part was destroyed by this hit.
	var fmap := map_on_floor(floor_idx)
	if not fmap.in_bounds(cell) or not fmap.is_solid(cell):
		return false
	var key := _part_key(floor_idx, cell)
	var hp_left := part_hp(cell, floor_idx) - maxi(power, 0)
	if hp_left > 0:
		damaged_parts[key] = hp_left
		journal.append({"t": tick, "ev": &"part_damaged", "cx": cell.x, "cy": cell.y, "floor": floor_idx, "hp": hp_left})
		return false
	damaged_parts.erase(key)
	_destroy_map_part(cell, floor_idx)
	return true


func _destroy_map_part(cell: Vector2i, floor_idx: int) -> void:
	var fmap := map_on_floor(floor_idx)
	var was_door := fmap.door_cells.has(cell)
	if was_door:
		fmap.door_open[cell] = true
		fmap.door_states[cell] = &"BREACHED_DESTROYED"
		door_system.breach(cell, &"frag")
	else:
		fmap.solid_cells.erase(cell)
	destroyed_parts[_part_key(floor_idx, cell)] = true
	_queue_path_update(floor_idx, cell)
	journal.append({"t": tick, "ev": &"part_destroyed", "cx": cell.x, "cy": cell.y, "floor": floor_idx, "door": was_door})
	_check_falling_parts(cell, floor_idx)


func _check_falling_parts(destroyed_cell: Vector2i, floor_idx: int) -> void:
	# OpenApoc support, adapted to TacPlan's 2D floor slices (no Z axis):
	# a solid part is supported when it has at least one solid orthogonal
	# neighbour. Destroying a part can leave a neighbour with no support
	# at all; that part FALLS — it leaves the map and deals damage to
	# anything standing in its cell. Door cells never fall (the frame
	# holds them). Candidates are processed in (y, x) order so the fall
	# chain is deterministic.
	var fmap := map_on_floor(floor_idx)
	var queue: Array[Vector2i] = []
	for d in GridPathfinder.ORTHO:
		var nb := destroyed_cell + d
		if fmap.in_bounds(nb) and fmap.is_solid(nb) and not fmap.door_cells.has(nb):
			queue.append(nb)
	queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if not fmap.is_solid(cell) or fmap.door_cells.has(cell):
			continue
		if _has_solid_neighbour(fmap, cell):
			continue
		fmap.solid_cells.erase(cell)
		destroyed_parts[_part_key(floor_idx, cell)] = true
		_queue_path_update(floor_idx, cell)
		journal.append({"t": tick, "ev": &"part_fell", "cx": cell.x, "cy": cell.y, "floor": floor_idx})
		for op in combat.actors(self):
			if not op.is_alive() or op.floor_idx != floor_idx:
				continue
			if GridUtil.cell_of(op.pos) != cell:
				continue
			op.hp = maxi(op.hp - CombatSystem.EXPLOSION_FALL_DAMAGE, 0)
			journal.append({"t": tick, "ev": &"fall_damage", "op": op.id, "cx": cell.x, "cy": cell.y, "dmg": CombatSystem.EXPLOSION_FALL_DAMAGE, "hp": op.hp})
			if op.hp == 0:
				op.health = &"kia"
				op.active_path = PackedVector2Array()
				journal.append({"t": tick, "ev": &"kia", "op": op.id, "by": -1})
			elif op.hp <= CombatSystem.WOUNDED_HP:
				op.health = &"wounded"
		for d2 in GridPathfinder.ORTHO:
			var nb2 := cell + d2
			if fmap.in_bounds(nb2) and fmap.is_solid(nb2) and not fmap.door_cells.has(nb2) and not queue.has(nb2):
				queue.append(nb2)
		queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))


static func _has_solid_neighbour(fmap: GreyboxMap, cell: Vector2i) -> bool:
	for d in GridPathfinder.ORTHO:
		var nb := cell + d
		if fmap.in_bounds(nb) and fmap.is_solid(nb):
			return true
	return false


func _queue_path_update(floor_idx: int, cell: Vector2i) -> void:
	var key := _part_key(floor_idx, cell)
	if _path_update_keys.has(key):
		return
	_path_update_keys[key] = true
	pending_path_updates.append([floor_idx, cell.x, cell.y])


func _process_pathfinding_updates() -> void:
	# OpenApoc battle.cpp:updatePathfinding LIMIT_PER_TICK = 10: at most
	# ten block-graph revalidations per tick. A revalidation marks the
	# floor's wall-segment cache dirty and rebuilds it; until its turn
	# comes, the cache stays stale (LOS briefly treats the destroyed part
	# as still standing — the bounded cost of not lagging the tick).
	# Movement never waits: is_solid() reads the live cell set directly.
	# Note the throttle bounds SimWorld-driven revalidation only: any
	# other caller of get_wall_segments() still rebuilds the lazy cache on
	# demand, which is a correctness fallback, not a second throttle.
	var n := mini(PATH_UPDATE_LIMIT_PER_TICK, pending_path_updates.size())
	if n <= 0:
		return
	var floors: Dictionary = {}
	for i in range(n):
		var row: Array = pending_path_updates.pop_front()
		_path_update_keys.erase(_part_key(int(row[0]), Vector2i(int(row[1]), int(row[2]))))
		floors[int(row[0])] = true
	for f in floors.keys():
		var fmap := map_on_floor(int(f))
		fmap._wall_segments_dirty = true
		fmap.get_wall_segments()
	if pending_path_updates.is_empty():
		journal.append({"t": tick, "ev": &"path_graph_caught_up", "remaining": 0})


func setup(p_map: GreyboxMap, seed_value: int, p_difficulty: int = int(SimConstants.Difficulty.VETERAN)) -> void:
	map = GreyboxMap.from_dict(p_map.to_dict())
	difficulty = clampi(p_difficulty, 0, 2)
	reset_overlays()
	floor_maps.clear()
	floor_maps.append(map)
	for fl in range(1, map.floor_count):
		floor_maps.append(map.slice_map(fl))
	rng.seed = seed_value
	tick = 0
	go_codes_issued.clear()
	go_code_stream.clear()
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
	tapin_unit_cooldowns.clear()
	tapin_bursts.clear()
	drones.clear()
	vehicles.clear()
	enemy_actors.clear()
	fatal_funnel_history.clear()
	_funnel_visited.clear()
	destroyed_parts.clear()
	damaged_parts.clear()
	destroyed_ground.clear()
	pending_path_updates.clear()
	_path_update_keys.clear()
	ai = AiCoordinator.new()
	influence_map = ai.influence
	cpu_commander = ai.commander
	ai.influence.ensure_size(map)
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
	victory = VictoryConditions.new()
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
		pts = PatrolRouteGenerator.generate_seeded_loop(fmap, origin, int(rng.seed), id, actor.floor_idx, radius)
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
				if op.pos.distance_to(h.pos) <= 1.5 and CombatSystem.line_clear(op.pos, h.pos, segs):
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
				var delta := escort.pos - h.pos
				var dist := delta.length()
				if dist > 0.85:
					var step_len := minf(dist - 0.85, 3.4 * DT)
					var cand := h.pos + (delta / dist) * step_len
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
			if op.faction_id == 0 and op.is_alive() and op.floor_idx == e.floor_idx and op.pos.distance_to(e.pos) <= 1.5:
				secured_enemies[eid] = true
				journal.append({"t": tick, "ev": &"enemy_secured", "op": eid, "by": op.id})
				break


func apply_override(oc: OverrideCommand) -> void:
	if tapin_player_cooldown > 0:
		return
	var ucd: int = int(tapin_unit_cooldowns.get(oc.op_id, 0))
	if ucd > 0:
		return
	if tapin_points <= 0:
		return
	tapin_points -= 1
	tapin_player_cooldown = SimConstants.TAPIN_HANDOFF_TICKS
	tapin_unit_cooldowns[oc.op_id] = SimConstants.TAPIN_UNIT_COOLDOWN_TICKS
	var burst: int = int(tapin_bursts.get(oc.op_id, 0))
	if burst >= SimConstants.TAPIN_MAX_BURST_TICKS:
		return
	tapin_bursts[oc.op_id] = burst + 1
	override_stream.append(OverrideCommand.from_dict(oc.to_dict()))
	journal.append({"t": oc.tick, "ev": &"override", "op": oc.op_id})


func release_tapin(op_id: int) -> void:
	tapin_player_cooldown = SimConstants.TAPIN_COOLDOWN_TICKS
	tapin_unit_cooldowns[op_id] = SimConstants.TAPIN_UNIT_COOLDOWN_TICKS


func _process_overrides() -> void:
	for oc in override_stream:
		if oc.tick != tick:
			continue
		for o in operatives:
			if o.id != oc.op_id or not o.is_alive():
				continue
			if oc.use_slot:
				o.facing_deg = oc.aim_deg
				o.field_of_fire_deg = int(round(fposmod(oc.aim_deg, 360.0)))
				var fmap := map_on_floor(o.floor_idx)
				var goal := Vector2i(int(round(oc.move_dir.x)), int(round(oc.move_dir.y)))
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
			if oc.move_dir.length() > 0.000001:
				var cand := o.pos + oc.move_dir.normalized() * SimConstants.BASE_SPEED_CELLS_PER_SEC * o.speed_cells_per_sec() * (1.0 / 60.0)
				var fmap2 := map_on_floor(o.floor_idx)
				var ccell := GridUtil.cell_of(cand)
				if fmap2.in_bounds(ccell) and not fmap2.is_solid(ccell):
					o.pos = cand


func schedule_go_code(code: StringName) -> void:
	go_code_stream.append({"t": tick + 1, "code": String(code)})


func _process_go_code_stream() -> void:
	for e in go_code_stream:
		if int(e["t"]) == tick:
			issue_go_code(StringName(String(e["code"])))


func _squad_name_of(o: SimOperative) -> StringName:
	if squad_config != null:
		for sq in SquadConfig.SQUADS:
			if squad_config.members(sq).has(o.id):
				return sq
	return SquadConfig.SQUADS[posmod(o.id, SquadConfig.SQUADS.size())]


func issue_go_code(code: StringName) -> void:
	if go_codes_issued.has(code):
		return
	go_codes_issued[code] = true
	var released_squads: Array[StringName] = []
	var released_ops: Array[int] = []
	for sq in SquadConfig.SQUADS:
		var squad_released := false
		for o in operatives:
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
	journal.append({
		"t": tick,
		"ev": &"go_code_released",
		"kind": &"go_code_released",
		"code": String(code),
		"squads": released_squads,
		"ops": released_ops,
		"message": String(code).to_upper() + " GO",
	})
	journal.append({"t": tick, "ev": &"go_issued", "code": String(code)})


func go_code_ready(code: StringName) -> bool:
	return go_codes_issued.has(code)


func heartbeat_radius_of(o: SimOperative) -> int:
	return int(o.heartbeat_radius)


func sound_event(cell: Vector2i, kind: StringName) -> void:
	ai.blackboard.record_acoustic(cell, kind, tick)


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
	combat.tick_explosions(self)
	_process_pathfinding_updates()
	ai.step_world(self)
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
	_step_hostages()
	_step_custody()
	special_objects.step(self)
	victory.step(self)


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
	for k in tapin_unit_cooldowns.keys():
		tapin_unit_cooldowns[k] = int(tapin_unit_cooldowns[k]) - 1
	for k in tapin_bursts.keys():
		tapin_bursts[k] = int(tapin_bursts[k]) - 1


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
		"rng_seed": rng.seed,
		"rng_state": rng.state,
		"go_issued": issued_arr,
		"map": map.to_dict(),
		"floor_maps": extra_floors,
		"pending": pending_arr,
		"entities": entities_arr,
		"override_stream": _overrides_arr(),
		"operatives": ops_arr,
		"enemy_actors": enemies_arr,
		"ai": ai.to_dict(),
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
		"destroyed_parts": _sorted_keys_arr(destroyed_parts),
		"damaged_parts": _str_int_pairs(damaged_parts),
		"destroyed_ground": _sorted_keys_arr(destroyed_ground),
		"pending_path_updates": pending_path_updates.duplicate(true),
	}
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


static func _str_int_pairs(d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append([String(k), int(d[k])])
	return out


func restore_from_data(d: Dictionary) -> void:
	recon_pings.clear()
	for rp in d.get("recon_pings", []):
		recon_pings.append((rp as Dictionary).duplicate(true))
	hostages.clear()
	for hd in d.get("hostages", []):
		hostages.append(SimHostage.from_dict(hd))
	secured_enemies.clear()
	for sp_row in d.get("secured_enemies", []):
		secured_enemies[int(sp_row[0])] = true
	tick = int(d["tick"])
	rng.seed = int(d["rng_seed"])
	rng.state = int(d["rng_state"])
	go_codes_issued.clear()
	for s in d.get("go_issued", []):
		go_codes_issued[StringName(String(s))] = true
	map = GreyboxMap.from_dict(d.get("map", {}))
	floor_maps.clear()
	floor_maps.append(map)
	var extra: Array = d.get("floor_maps", [])
	if not extra.is_empty():
		for fd in extra:
			floor_maps.append(GreyboxMap.from_dict(fd))
	else:
		for fl in range(1, map.floor_count):
			floor_maps.append(map.slice_map(fl))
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
		go_code_stream.append({"t": int(g["t"]), "code": String(g["code"])})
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
	switch_system = SwitchSystem.from_array(d.get("switch_system", []))
	difficulty = clampi(int(d.get("difficulty", int(SimConstants.Difficulty.VETERAN))), 0, 2)
	special_objects = SpecialObjectSystem.from_dict(d.get("special_objects", {}))
	_switch_visited.clear()
	for sk in d.get("switch_visited", []):
		_switch_visited[String(sk)] = true
	destroyed_parts.clear()
	for k in d.get("destroyed_parts", []):
		destroyed_parts[String(k)] = true
	damaged_parts.clear()
	for p in d.get("damaged_parts", []):
		damaged_parts[String(p[0])] = int(p[1])
	destroyed_ground.clear()
	for k in d.get("destroyed_ground", []):
		destroyed_ground[String(k)] = true
	pending_path_updates.clear()
	_path_update_keys.clear()
	for row in d.get("pending_path_updates", []):
		pending_path_updates.append([int(row[0]), int(row[1]), int(row[2])])
		_path_update_keys[_part_key(int(row[0]), Vector2i(int(row[1]), int(row[2])))] = true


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
				sound_event(cell, &"door_breach")
				var blast_pos := Vector2(cell) + Vector2(0.5, 0.5)
				for h in hostages:
					if h.is_alive() and h.floor_idx == fl and h.pos.distance_to(blast_pos) <= 3.5:
						h.duck_ticks = maxi(h.duck_ticks, 90)
				journal.append({"t": tick, "ev": &"breach_opened", "cx": cell.x, "cy": cell.y, "floor": fl})
		else:
			keep.append(e)
	pending = keep


func _step_operative(o: SimOperative) -> void:
	if o.done or o.halted or not o.is_alive():
		return
	if o.cooldown_ticks > 0:
		o.cooldown_ticks -= 1
		return
	if o.pending_go_code != &"":
		if not go_codes_issued.has(o.pending_go_code):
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
				if go_codes_issued.has(cmd.go_code):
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
				o.mode_name = cmd.mode_name
				journal.append({"t": tick, "ev": &"mode_set", "op": o.id, "mode": String(cmd.mode_name)})
				o.queue.advance_cursor()
			AgentCommand.CommandType.USE_STAIRS:
				o.floor_idx = clampi(cmd.target_floor, 0, maxi(floor_maps.size() - 1, 0))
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
		if path.size() <= 1:
			o.queue.advance_cursor()
			return
		var centers := PackedVector2Array()
		for c in path:
			centers.append(Vector2(c) + Vector2(0.5, 0.5))
		o.active_path = centers
		o.path_index = 0
		journal.append({"t": tick, "ev": &"move_start", "op": o.id, "tx": int(goal.x), "ty": int(goal.y)})
	var speed := o.speed_cells_per_sec()
	var remaining := speed * DT + o.move_carry
	o.move_carry = 0.0
	var committed := false
	while remaining > 0.0 and o.path_index < o.active_path.size() - 1:
		var target := o.active_path[o.path_index + 1]
		var to_target := target - o.pos
		var dist := to_target.length()
		if dist <= 0.0:
			o.path_index += 1
			continue
		var cand: Vector2
		var next_idx: int
		var rem_after: float
		if dist <= remaining:
			cand = target
			next_idx = o.path_index + 1
			rem_after = remaining - dist
		else:
			cand = o.pos + to_target * (remaining / dist)
			next_idx = o.path_index
			rem_after = 0.0
		var cell := GridUtil.cell_of(cand)
		if not fmap.in_bounds(cell) or fmap.is_solid(cell):
			if o.move_blocked_from == 0:
				o.move_blocked_from = tick
				journal.append({"t": tick, "ev": &"move_blocked", "op": o.id, "x": cand.x, "y": cand.y})
			break
		o.pos = cand
		o.path_index = next_idx
		remaining = rem_after
		var heading := to_target.normalized()
		committed = true
		if o.move_blocked_from != 0:
			journal.append({"t": tick, "ev": &"move_unblocked", "op": o.id, "x": cand.x, "y": cand.y})
			o.move_blocked_from = 0
		if o.field_of_fire_deg < 0:
			o.facing_deg = rad_to_deg(heading.angle())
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
	var in_range := o.pos.distance_to(target_center) <= float(SimConstants.ACTION_MAX_RANGE_CELLS)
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


func _apply_entity_effect(e: SimEntity) -> void:
	if e.kind == int(AgentCommand.ActionKind.TEAR_GAS):
		ai.influence.add_smoke_zone(GridUtil.cell_of(e.pos), 2, tick + 240)
		return
	if e.kind == int(AgentCommand.ActionKind.SMOKE):
		var origin := GridUtil.cell_of(e.pos)
		ai.influence.add_smoke_zone(origin, 2, tick + 240)
		spread_gas(origin, 2, 12)
		return
	if e.kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM):
		for eid_raw in enemy_actors.keys():
			var enemy: SimOperative = enemy_actors[eid_raw]
			if enemy != null and enemy.is_alive() and enemy.floor_idx == e.floor_idx:
				if enemy.pos.distance_to(e.pos) <= 5.5:
					var ec := GridUtil.cell_of(enemy.pos)
					recon_pings.append({"cell": [ec.x, ec.y], "floor": e.floor_idx, "until_tick": tick + 360, "id": enemy.id})
		journal.append({"t": tick, "ev": &"underdoor_recon", "op": e.op_id, "pings": recon_pings.size()})
		return
	if e.kind == int(AgentCommand.ActionKind.FLASHBANG):
		var segs: Array = map_on_floor(e.floor_idx).get_wall_segments()
		for op in combat.actors(self):
			if op.done or not op.is_alive() or op.floor_idx != e.floor_idx:
				continue
			if op.pos.distance_to(e.pos) <= 2.5 and CombatSystem.line_clear(e.pos, op.pos, segs):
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
			if h.is_alive() and h.floor_idx == e.floor_idx and h.pos.distance_to(e.pos) <= 3.5:
				h.duck_ticks = maxi(h.duck_ticks, 90)
		return
	if e.kind != int(AgentCommand.ActionKind.FRAG):
		return
	# Flood-fill explosion (REA wave 2, item 9): the FRAG no longer deals
	# instant radial damage. Detonating starts a frontier that expands one
	# step per tick with power depleting per step (depletion IS the
	# radius); the thrower is excluded from the blast. The tuned
	# power/depletion (105/40) preserves the two pinned FRAG behaviours:
	# Manhattan-2 damage is exactly FRAG_DAMAGE (25), and ground-zero
	# damage (105) kills a 100-HP hostage standing on the blast cell.
	# Balance change, deliberate: ground zero is now lethal to anyone
	# standing on it, and ring-1 damage rises 25 -> 65.
	combat.start_explosion(self, GridUtil.cell_of(e.pos), e.floor_idx, CombatSystem.FRAG_EXPLOSION_POWER, CombatSystem.FRAG_EXPLOSION_DEPLETION, e.op_id)
	for h in hostages:
		if not h.is_alive() or h.floor_idx != e.floor_idx:
			continue
		if h.pos.distance_to(e.pos) <= float(SimConstants.FRAG_RADIUS_CELLS):
			h.duck_ticks = maxi(h.duck_ticks, 90)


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
	if (b - a).length_squared() < 0.0001:
		return p.distance_to(a) < 0.001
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