# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12
const MAX_PREVIEW_TICKS: int = 600


# Item 8 (godot-tactical-rpg, MIT): one BFS flood per operative gives both
# the move-range and the attack-range overlay — see
# GridPathfinder.flood_ranges. The ranges below are preview-horizon rings,
# not a per-turn move budget (TacPlan has no turn-based move budget): the
# preview runs at most MAX_PREVIEW_TICKS, so an operative at base speed can
# cover at most BASE_SPEED_CELLS_PER_SEC * MAX_PREVIEW_TICKS / 60 cells
# (40 at base speed); the attack ring is CombatSystem.ENGAGE_RANGE_CELLS.
static func preview_ranges(map: GreyboxMap, start_cell: Vector2i, move_range: int, attack_range: int, jump: int = 0, occupied: Dictionary = {}) -> Dictionary:
	return GridPathfinder.flood_ranges(map, start_cell, move_range, attack_range, jump, false, occupied)


# PR-C (M9): seed_val is required — no default. The preview must simulate
# with the mission seed (PlanningRoot passes _mission_seed); a default
# would silently predict a different mission than the one that runs.
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"ranges": {},
		"total_ticks": 0,
		"all_done": false,
	}
	if map == null or spawn_cells.is_empty():
		return result
	var w := SimWorld.new()
	w.setup(map, seed_val)
	for op_id in range(spawn_cells.size()):
		var cmds: Array[AgentCommand] = []
		if plans.has(op_id):
			for c in plans[op_id]:
				cmds.append(AgentCommand.from_dict((c as AgentCommand).to_dict()))
		w.add_operative(op_id, spawn_cells[op_id], cmds, 0)
	var occupied_cells := {}
	for op_id in range(spawn_cells.size()):
		occupied_cells[spawn_cells[op_id]] = op_id
	var move_range := int(SimConstants.BASE_SPEED_CELLS_PER_SEC * float(MAX_PREVIEW_TICKS) / 60.0)
	var ranges := {}
	for op_id in range(spawn_cells.size()):
		ranges[op_id] = preview_ranges(map, spawn_cells[op_id], move_range, int(CombatSystem.ENGAGE_RANGE_CELLS), 0, occupied_cells)
	result["ranges"] = ranges
	var samples: Array = []
	var collisions: Array[Vector2i] = []
	var recorded_halt := {}
	for _t in range(MAX_PREVIEW_TICKS):
		var waiting_codes: Dictionary = {}
		var all_waiting_or_done := true
		for op in w.operatives:
			if op.is_alive() and not op.done and not op.halted:
				if op.wait_code != &"":
					waiting_codes[op.wait_code] = true
				else:
					all_waiting_or_done = false
		if all_waiting_or_done and not waiting_codes.is_empty():
			for code in waiting_codes.keys():
				w.issue_go_code(StringName(code))
		w.step()
		for op in w.operatives:
			if op.halted and not recorded_halt.has(op.id):
				recorded_halt[op.id] = true
				collisions.append(GridUtil.cell_of(op.pos))
		if (w.tick % SAMPLE_INTERVAL_TICKS) == 0:
			var ops_snap: Array = []
			for op in w.operatives:
				ops_snap.append({"id": op.id, "pos": op.pos, "floor": op.floor_idx, "halted": op.halted})
			samples.append({"tick": w.tick, "ops": ops_snap})
		var finished := w.all_done() and w.pending.is_empty() and w.entities.is_empty()
		var halted_all := true
		for op in w.operatives:
			if not op.done and not op.halted and op.is_alive():
				halted_all = false
				break
		if finished or halted_all:
			break
	result["samples"] = samples
	result["collisions"] = collisions
	result["total_ticks"] = w.tick
	result["all_done"] = w.all_done()
	return result
