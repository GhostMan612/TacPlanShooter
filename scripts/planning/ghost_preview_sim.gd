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
# REA wave 2 item 14 (Into the Breach, IDEAS-ONLY): enemy_spawns is
# optional — each entry {"id": int, "cell": Vector2i or [x, y],
# "archetype": StringName, "facing_deg": float, "floor": int}. With no
# spawns the preview behaves exactly as before (operatives only); with
# spawns the preview world also runs the enemy AI and combat, and the
# result carries the planning-phase telegraph (see telegraphed_intents).
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int, enemy_spawns: Array = []) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"total_ticks": 0,
		"all_done": false,
		"telegraphed_intents": [],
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
	for spawn in enemy_spawns:
		if not (spawn is Dictionary):
			continue
		var sd := spawn as Dictionary
		var eid := int(sd.get("id", -1))
		if eid < 0:
			continue
		var ecell := Vector2i(-1, -1)
		var raw_cell: Variant = sd.get("cell", null)
		if raw_cell is Vector2i:
			ecell = raw_cell
		elif raw_cell is Array and (raw_cell as Array).size() >= 2:
			ecell = Vector2i(int(raw_cell[0]), int(raw_cell[1]))
		if ecell == Vector2i(-1, -1):
			continue
		w.add_enemy(eid, ecell, StringName(String(sd.get("archetype", "patrol_sentry"))), float(sd.get("facing_deg", 0.0)), int(sd.get("floor", 0)))
	# Planning-phase telegraph: spot once before any step so the preview
	# result shows what the enemies intend before the player commits.
	w.ai.update_threats(w)
	var intents := w.ai.telegraphed_intents(w)
	result["telegraphed_intents"] = intents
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
			intents = w.ai.telegraphed_intents(w)
			var ops_snap: Array = []
			for op in w.operatives:
				ops_snap.append({"id": op.id, "pos": op.pos, "floor": op.floor_idx, "halted": op.halted})
			samples.append({"tick": w.tick, "ops": ops_snap, "intents": intents})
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
	result["telegraphed_intents"] = intents
	return result
