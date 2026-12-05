# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AutoPlanner
extends RefCounted


static func build_default_plan(map: GreyboxMap, spawn_cells: Array[Vector2i], allowed_ops: Array[int] = []) -> Dictionary:
	var out: Dictionary = {}
	if map == null or spawn_cells.is_empty():
		return out
	var active_ops: Array[int] = []
	for op_id in range(spawn_cells.size()):
		if allowed_ops.is_empty() or allowed_ops.has(op_id):
			active_ops.append(op_id)
	if active_ops.is_empty():
		return out
	var raw_targets := _collect_targets(map, spawn_cells[active_ops[0]], active_ops.size())
	if raw_targets.is_empty():
		return out
	var sorted_ops: Array[int] = []
	for op_id in active_ops:
		sorted_ops.append(op_id)
	sorted_ops.sort_custom(func(a: int, b: int) -> bool:
		var sa := spawn_cells[a]
		var sb := spawn_cells[b]
		return sa.y < sb.y or (sa.y == sb.y and sa.x < sb.x)
	)
	var sorted_targets: Array[Vector2i] = []
	for t in raw_targets:
		sorted_targets.append(t)
	sorted_targets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	var claimed_doors := {}
	var claimed_cells := {}
	for sc in spawn_cells:
		claimed_cells[sc] = true
	for idx in range(sorted_ops.size()):
		var op_id: int = int(sorted_ops[idx])
		var start: Vector2i = spawn_cells[op_id]
		var goal: Vector2i = sorted_targets[idx % sorted_targets.size()]
		var full_path: Array[Vector2i] = _find_disjoint_path(map, start, goal, claimed_cells)
		if full_path.size() < 2:
			for alt in sorted_targets:
				var alt_path: Array[Vector2i] = _find_disjoint_path(map, start, alt, claimed_cells)
				if alt_path.size() >= 2:
					full_path = alt_path
					break
		if full_path.size() < 2:
			continue
		var cells: Array[Vector2i] = []
		for i in range(1, full_path.size()):
			cells.append(full_path[i])
			claimed_cells[full_path[i]] = true
		var waits := {}
		var orders := {}
		var door_breaches: Array[Vector2i] = []
		orders[start] = {"stance": &"cautious", "mode": &"engage"}
		for i in range(cells.size()):
			var c := cells[i]
			if map.door_cells.has(c) and map.is_solid(c):
				var hold_cell := start if i == 0 else cells[i - 1]
				if not waits.has(hold_cell):
					waits[hold_cell] = &"alpha"
				if not claimed_doors.has(c):
					claimed_doors[c] = true
					door_breaches.append(c)
				if i + 1 < cells.size():
					orders[cells[i]] = {"stance": &"blitz"}
		var cmds: Array[AgentCommand] = RoutePlanner.compile_commands(map, start, cells, waits, orders, 0)
		out[op_id] = {
			"cells": cells,
			"waits": waits,
			"orders": orders,
			"commands": cmds,
			"door_breaches": door_breaches,
		}
	return out


static func _find_disjoint_path(map: GreyboxMap, start: Vector2i, goal: Vector2i, claimed_cells: Dictionary) -> Array[Vector2i]:
	var scratch := GreyboxMap.from_dict(map.to_dict())
	for raw in claimed_cells.keys():
		var c: Vector2i = raw
		if c != start and c != goal and not scratch.door_cells.has(c):
			scratch.solid_cells[c] = true
	# M18: auto-planner routes are planned routes — they cross closed doors
	# deliberately and compile_commands injects the breach action, so the
	# pathfinder runs door-permissive here (see GridPathfinder.find_path).
	var path := GridPathfinder.find_path(scratch, start, goal, true)
	if path.size() >= 2:
		return path
	return GridPathfinder.find_path(map, start, goal, true)


static func _collect_targets(map: GreyboxMap, origin: Vector2i, desired_count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for obj in map.objectives:
		var c := MapEditorValidator.cell_of(obj)
		if map.in_bounds(c) and RoutePlanner.walkable(map, c) and not out.has(c):
			out.append(c)
	for zone in map.extraction_zones:
		for raw in zone.get("cells", []):
			var ec := MapEditorValidator.cell_of(raw)
			if map.in_bounds(ec) and RoutePlanner.walkable(map, ec) and not out.has(ec):
				out.append(ec)
	if not out.is_empty() and out.size() >= desired_count:
		return out
	if not out.is_empty():
		var seed_goal := out[0]
		for d in GridPathfinder.ORTHO:
			var cand := seed_goal + d
			if out.size() < desired_count and map.in_bounds(cand) and RoutePlanner.walkable(map, cand) and not out.has(cand):
				out.append(cand)
		return out
	var best := origin
	var best_d := -1
	for y in range(1, maxi(2, map.height_cells - 1)):
		for x in range(1, maxi(2, map.width_cells - 1)):
			var cand := Vector2i(x, y)
			if RoutePlanner.walkable(map, cand):
				var d := absi(cand.x - origin.x) + absi(cand.y - origin.y)
				if d > best_d:
					best_d = d
					best = cand
	if best != origin:
		out.append(best)
	return out
