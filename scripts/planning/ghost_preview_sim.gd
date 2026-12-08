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
		"door_events": [],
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
	# Door delay, two jobs (DK1, ideas-only): surface the door openings the
	# preview actually executed — opener, shooter, method, due tick — so the
	# planner can show the synchronised operation instead of a silent door.
	var door_events: Array = []
	for entry in w.journal:
		var ev := String(entry.get("ev", ""))
		if ev == "door_open_started" or ev == "door_lockpicked" or ev == "breach_opened":
			door_events.append((entry as Dictionary).duplicate(true))
	result["door_events"] = door_events
	result["total_ticks"] = w.tick
	result["all_done"] = w.all_done()
	return result
