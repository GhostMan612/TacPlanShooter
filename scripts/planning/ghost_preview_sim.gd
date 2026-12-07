# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12
const MAX_PREVIEW_TICKS: int = 600


# REA (JA2 DisplayCover.cc, idea-level only — reimplemented from the
# behavioral spec in tacplan-rea/deep-open-source.md §C2, never a port):
# per-tile cover % against KNOWN enemies only. Per enemy, exposure is the
# chance-to-get-through from that enemy's cell (one walk yields LOS, hit
# chance and cover) times a range falloff; enemies with no LOS, or whose
# exposure is 5 or less, contribute nothing. The final score is
# 100 - (average + highest - highest/n), so the worst enemy drags the
# score down beyond the average. No known enemies -> 100% (fully
# covered). Solid / out-of-bounds cells and cells occupied by a known
# enemy are not evaluated (100%). Pure function — no RNG, no clock.
const COVER_MAX_RANGE_CELLS := 25.0
const COVER_MIN_COUNTED := 5.0


static func cover_pct_for_cell(map: GreyboxMap, cell: Vector2i, known_enemy_cells: Array, max_range_cells: float = COVER_MAX_RANGE_CELLS) -> int:
	if map == null or not map.in_bounds(cell) or map.is_solid(cell):
		return 100
	if known_enemy_cells.is_empty():
		return 100
	for e in known_enemy_cells:
		if Vector2i(e) == cell:
			return 100
	var segs := map.get_wall_segments()
	var doors := Visibility.closed_door_cells(map)
	var target := Vector2(cell) + Vector2(0.5, 0.5)
	var values: Array[float] = []
	var highest := 0.0
	for e in known_enemy_cells:
		var enemy_cell := Vector2i(e)
		if not map.in_bounds(enemy_cell):
			continue
		var origin := Vector2(enemy_cell) + Vector2(0.5, 0.5)
		var dist := origin.distance_to(target)
		if dist > max_range_cells:
			continue
		var ctgt := Visibility.chance_to_get_through(origin, target, segs, doors, max_range_cells, map.solid_cells)
		if ctgt <= 0.0:
			continue
		var falloff := clampf((max_range_cells - dist) / max_range_cells + 0.3, 0.0, 1.0)
		var i_cover := clampf(ctgt * 100.0 * falloff, 0.0, 100.0)
		if i_cover <= COVER_MIN_COUNTED:
			continue
		values.append(i_cover)
		highest = maxf(highest, i_cover)
	if values.is_empty():
		return 100
	var total := 0.0
	for v in values:
		total += v
	var avg := total / float(values.size())
	var cover := 100.0 - (avg + highest - highest / float(values.size()))
	return clampi(int(round(cover)), 0, 100)


# PR-C (M9): seed_val is required — no default. The preview must simulate
# with the mission seed (PlanningRoot passes _mission_seed); a default
# would silently predict a different mission than the one that runs.
# known_enemy_cells (Array[Vector2i], default empty) is the squad's known
# enemy set for cover %: pass the enemy cells the plan is made against
# (e.g. the mission briefing / spotted spawns). Unknown enemies
# contribute nothing; with none known every sample reports cover 100.
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int, known_enemy_cells: Array = []) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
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
				ops_snap.append({"id": op.id, "pos": op.pos, "floor": op.floor_idx, "halted": op.halted, "cover_pct": cover_pct_for_cell(map, GridUtil.cell_of(op.pos), known_enemy_cells)})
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
