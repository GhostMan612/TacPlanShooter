# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12
const MAX_PREVIEW_TICKS: int = 600


# PR-C (M9): seed_val is required — no default. The preview must simulate
# with the mission seed (PlanningRoot passes _mission_seed); a default
# would silently predict a different mission than the one that runs.
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"total_ticks": 0,
		"all_done": false,
		# REA (Invisible, Inc., IDEAS-ONLY): worst exposure tier reached per
		# operative during the preview (RoutePlanner.Exposure), keyed by op
		# id. Lets the planner show "this route gets you spotted" before
		# execution, from the same deterministic sim that runs the mission.
		"worst_exposure": {},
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
	var samples: Array = []
	var collisions: Array[Vector2i] = []
	var recorded_halt := {}
	var worst_exposure := {}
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
			# Exposure is classified against the enemies as they stand at
			# this sample tick (they patrol during the preview), using the
			# floor map the operative is actually on. Wall segments are
			# read per floor from the sim world, not cached across the run.
			var observers_by_floor := {}
			var segs_by_floor := {}
			for op in w.operatives:
				var cell := GridUtil.cell_of(op.pos)
				var tier := int(RoutePlanner.Exposure.HIDDEN)
				var fmap := w.map_on_floor(op.floor_idx)
				if fmap != null:
					if not observers_by_floor.has(op.floor_idx):
						observers_by_floor[op.floor_idx] = RoutePlanner.observers_from_world(w, op.floor_idx)
					if not segs_by_floor.has(op.floor_idx):
						segs_by_floor[op.floor_idx] = fmap.get_wall_segments()
					tier = RoutePlanner.classify_cell_exposure(cell, observers_by_floor[op.floor_idx], segs_by_floor[op.floor_idx])
				worst_exposure[op.id] = maxi(int(worst_exposure.get(op.id, 0)), tier)
				ops_snap.append({"id": op.id, "pos": op.pos, "floor": op.floor_idx, "halted": op.halted, "exposure": tier})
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
	result["worst_exposure"] = worst_exposure
	return result
