# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12
const MAX_PREVIEW_TICKS: int = 600

# REA (Frozen Synapse, ideas-only — behavioral spec only, no proprietary
# code): the preview states its assumption, as the source game does. A
# scripted enemy holds its hypothetical orders until contact, when the
# live AI reacts; enemies with no scripted orders are absent from the
# preview, exactly as before.
const HYPOTHETICAL_ASSUMPTION := "enemy holds scripted orders until contact"


# PR-C (M9): seed_val is required — no default. The preview must simulate
# with the mission seed (PlanningRoot passes _mission_seed); a default
# would silently predict a different mission than the one that runs.
#
# enemy_orders (optional): hypothetical enemy orders, keyed by the enemy
# id the live world would assign the map's ai_spawns in order — the same
# allocation as PlanningRoot._populate_world (first id is
# maxi(2, spawn_cells.size()), then one per valid ai_spawn entry, floor
# by floor). Each value is an Array of AgentCommand (or their dicts): the
# orders the planner wants that enemy to play against the plan. Only
# enemies with non-empty orders are spawned into the preview; the orders
# run through the enemy's existing command queue, ahead of its patrol,
# and are labelled hypothetical in the samples so the overlay can render
# them as a what-if, never as the enemy's real plan.
static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int, enemy_orders: Dictionary = {}) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"total_ticks": 0,
		"all_done": false,
		"enemy_orders_applied": [],
		"assumption": HYPOTHETICAL_ASSUMPTION,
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
	var applied: Array[int] = []
	_spawn_hypothetical_enemies(w, spawn_cells.size(), enemy_orders, applied)
	result["enemy_orders_applied"] = applied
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
			for eid_key in w.enemy_actors.keys():
				var e: SimOperative = w.enemy_actors[eid_key]
				var e_brain: EnemyAi = w.ai.enemies.get(eid_key)
				ops_snap.append({"id": e.id, "pos": e.pos, "floor": e.floor_idx, "halted": e.halted, "faction": 1, "hypothetical": e_brain != null and e_brain.hypothetical})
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


# Spawns only the enemies the planner scripted orders for. Enemy ids are
# allocated exactly as PlanningRoot._populate_world allocates them, so the
# planner addresses the same enemy it sees on the board. An entry with no
# usable commands spawns nothing: the preview stays a vacuum for that
# enemy, as it was before hypothetical orders existed.
static func _spawn_hypothetical_enemies(w: SimWorld, friendly_count: int, enemy_orders: Dictionary, applied: Array[int]) -> void:
	var eid := maxi(2, friendly_count)
	for fl in range(w.floor_maps.size()):
		var fm := w.floor_maps[fl]
		for entry in fm.ai_spawns:
			var cell := MapEditorValidator.cell_of(entry.get("cell", []))
			var valid := fm.in_bounds(cell) and not fm.is_solid(cell)
			if valid and enemy_orders.has(eid):
				var cmds := _commands_from(enemy_orders[eid])
				if not cmds.is_empty():
					var enemy := w.add_enemy(eid, cell, StringName(String(entry.get("archetype", ""))), float(entry.get("facing_deg", 0.0)), fl)
					w.configure_enemy_patrol(eid, entry.get("patrol", []), bool(entry.get("rand_patrol", false)))
					enemy.queue.reset(cmds)
					var brain: EnemyAi = w.ai.enemies.get(eid)
					if brain != null:
						brain.hypothetical = true
					applied.append(eid)
			eid += 1


static func _commands_from(raw: Variant) -> Array[AgentCommand]:
	var cmds: Array[AgentCommand] = []
	if typeof(raw) != TYPE_ARRAY:
		return cmds
	for c in (raw as Array):
		if c is AgentCommand:
			cmds.append(AgentCommand.from_dict((c as AgentCommand).to_dict()))
		elif typeof(c) == TYPE_DICTIONARY:
			cmds.append(AgentCommand.from_dict(c))
	return cmds
