# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12


# REA wave 2 item 13 (Breach & Clear, IDEAS-ONLY): the ghost preview is
# atomic at ONE phase — ~5 s of sim (SimConstants.PHASE_TICKS), not the
# whole mission. One action per soldier per phase, then re-plan; cheap
# retry is the loop's virtue. The old whole-mission cap (600 ticks) is gone.
# PR-C (M9): seed_val is required — no default. The preview must simulate
# with the mission seed (PlanningRoot passes _mission_seed); a default
# would silently predict a different mission than the one that runs.
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"total_ticks": 0,
		"all_done": false,
		"phase_ticks": SimConstants.PHASE_TICKS,
		"phase_seconds": SimConstants.PHASE_SECONDS,
		"phase_complete": false,
		"sync_warnings": [],
	}
	if map == null or spawn_cells.is_empty():
		return result
	result["sync_warnings"] = sync_warnings(plans)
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
	var ended_early := false
	for _t in range(SimConstants.PHASE_TICKS):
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
			ended_early = true
			break
	result["samples"] = samples
	result["collisions"] = collisions
	result["total_ticks"] = w.tick
	result["all_done"] = w.all_done()
	result["phase_complete"] = not ended_early
	return result


# REA wave 2 item 13: B&C has no delay/wait primitive and reviewers name
# this as the sync difficulty. TacPlan's go-codes + hold orders fill exactly
# this gap — warn in preview validation when a plan has NO wait/hold/go-code
# order on any operative: the plan is unsynchronisable. A "sync order" is a
# WAIT_GO_CODE command or any command carrying a go_code. This is a warning,
# not a validation failure: the plan still simulates and executes.
static func sync_warnings(plans: Dictionary) -> Array[String]:
	var warnings: Array[String] = []
	var ops_without_sync: Array = []
	var any_sync := false
	for op_id in plans.keys():
		var has_sync := false
		for c in plans[op_id]:
			var cmd: AgentCommand = null
			if c is AgentCommand:
				cmd = c
			elif c is Dictionary:
				cmd = AgentCommand.from_dict(c)
			if cmd == null:
				continue
			if cmd.command_type == AgentCommand.CommandType.WAIT_GO_CODE or cmd.go_code != &"":
				has_sync = true
				break
		if has_sync:
			any_sync = true
		else:
			ops_without_sync.append(op_id)
	if not any_sync and not plans.is_empty():
		ops_without_sync.sort()
		warnings.append("no_sync_orders: no WAIT_GO_CODE or go-code order on any operative (ops without sync: %s) — the plan cannot be synchronised; add a hold or a go-code before execution" % [str(ops_without_sync)])
	return warnings
