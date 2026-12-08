# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GridPathfinder
extends RefCounted

const ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


# M18: doors are walls unless the caller explicitly plans through them.
# find_path defaults to door-state-aware: a closed, locked or barricaded
# door is impassable, so bare moves (tap-in override, AI tactical movement,
# replayed commands) can no longer path straight through one. Callers that
# build *planned* routes — where RoutePlanner.compile_commands injects a
# BREACH_CHARGE / LOCKPICK PERFORM_ACTION before the move into each solid
# door cell — pass through_doors=true; the breach opens the door before the
# operative steps into it. Map-connectivity checks use it for the same
# reason: a closed door is a breachable connection, not a missing one.
static func find_path(map: GreyboxMap, start: Vector2i, goal: Vector2i, through_doors: bool = false) -> Array[Vector2i]:
	var g: Dictionary = {}
	var closed: Dictionary = {}
	var parent: Dictionary = {}
	var open_set: Array = [[0, 0, start]]
	if not map.in_bounds(start) or not map.in_bounds(goal) or _is_wall(map, start, through_doors) or _is_wall(map, goal, through_doors):
		var empty: Array[Vector2i] = []
		return empty
	g[start] = 0
	while open_set.size() > 0:
		var best := 0
		for i in range(1, open_set.size()):
			if open_set[i][0] < open_set[best][0] or (open_set[i][0] == open_set[best][0] and _less(open_set[i][2], open_set[best][2])):
				best = i
		var cell: Vector2i = open_set[best][2]
		open_set.remove_at(best)
		if cell == goal:
			return _reconstruct(parent, goal)
		if closed.has(cell):
			continue
		closed[cell] = true
		for d in ORTHO:
			var nb := cell + d
			if not map.in_bounds(nb) or _is_wall(map, nb, through_doors) or closed.has(nb):
				continue
			var ng := int(g[cell]) + 1
			if g.has(nb) and int(g[nb]) <= ng:
				continue
			g[nb] = ng
			parent[nb] = cell
			open_set.push_back([ng + _heuristic(nb, goal), ng, nb])
	var empty: Array[Vector2i] = []
	return empty


static func _is_wall(map: GreyboxMap, cell: Vector2i, through_doors: bool = false) -> bool:
	# FIXUP (PR #17 CI): the old `(through_doors or not door)` formula was
	# inverted — it made a closed door passable by default and a wall when
	# planning through it. A door is a wall unless the caller plans through it.
	return map.is_solid(cell) and not (through_doors and map.door_cells.has(cell))


static func _less(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


static func _heuristic(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)


static func _reconstruct(parent: Dictionary, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [goal]
	var c := goal
	while parent.has(c):
		c = parent[c]
		path.push_front(c)
	return path


# ============================================================
# One BFS flood for move-range + attack-range.
#
# Adapted from godot-tactical-rpg (ramaureirac/godot-tactical-rpg),
# branch release/godot-v4.3, commit 9a14192c91e1247c88ddb3968e29e95ef3a8ab5c,
# files:
#   data/models/world/combat/arena/service/service.gd
#     (process_surrounding_tiles / mark_reachable_tiles /
#      mark_attackable_tiles / get_pathfinding_tilestack)
#   data/modules/tactics/level/arena/tile/raycast/tile_raycasting.gd
#     (get_all_neighbors — the height gate)
#
# MIT License
#
# Copyright (c) 2019 Rodrigo Maureira Contreras
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# Adaptation notes (TacPlan is grid-data-based, not raycast/mesh-based):
# - The flood runs over GreyboxMap cells instead of MeshInstance3D tiles;
#   neighbours are the 4 orthogonal cells, gated by _is_wall and the height
#   gate below instead of RayCast3Ds.
# - pf_root / pf_distance live in the returned Dictionaries ("parent" /
#   "distance") instead of being stamped onto tile nodes, so the flood is
#   pure and re-runnable with no per-tile reset pass.
# - The upstream occupancy rule is kept: when no ally list is passed, every
#   passable neighbour is flooded (so enemy tiles get a distance and can be
#   marked attackable); when an ally list IS passed, only unoccupied tiles
#   and ally-occupied tiles are flooded — enemy-occupied tiles block the
#   flood. flood_ranges() floods without allies so one flood serves both
#   overlays (the movement overlay excludes occupied cells; the attack
#   overlay does not).
# - get_pathfinding_tilestack's hover side-effect is dropped;
#   path_from_flood only returns cells.
# - The height gate reads _cell_height(); TacPlan maps are flat per floor
#   (GreyboxMap carries no per-cell height), so the gate passes on flat maps
#   today and the jump parameter is plumbed for future height data.
# ============================================================


# One BFS flood from `start`, capped at `max_distance` steps. Returns
# {"distance": {cell: steps}, "parent": {cell: previous cell}} — the same
# distance field serves both the move-range and the attack-range overlays,
# and the parent pointers rebuild the path (see path_from_flood).
# `occupied` maps cell -> occupier id; `allies` lists the occupier ids the
# flood may pass through. `jump` is the operative's jump: neighbours whose
# height differs from the current cell by more than `jump` are not flooded.
static func flood(map: GreyboxMap, start: Vector2i, max_distance: int, jump: int = 0, through_doors: bool = false, occupied: Dictionary = {}, allies: Array = []) -> Dictionary:
	var distance := {}
	var parent := {}
	if map == null or not map.in_bounds(start) or _is_wall(map, start, through_doors):
		return {"distance": distance, "parent": parent}
	distance[start] = 0
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var cell_dist := int(distance[cell])
		if cell_dist >= max_distance:
			continue
		for nb in _flood_neighbours(map, cell, jump, through_doors):
			if distance.has(nb):
				continue
			if occupied.has(nb) and not allies.is_empty() and not allies.has(occupied[nb]):
				continue
			distance[nb] = cell_dist + 1
			parent[nb] = cell
			queue.push_back(nb)
	return {"distance": distance, "parent": parent}


# Neighbours for the flood: the 4 orthogonal cells, in bounds, not a wall,
# and within the operative's jump of the current cell's height.
static func _flood_neighbours(map: GreyboxMap, cell: Vector2i, jump: int, through_doors: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var h := _cell_height(map, cell)
	for d in ORTHO:
		var nb := cell + d
		if not map.in_bounds(nb) or _is_wall(map, nb, through_doors):
			continue
		if absf(_cell_height(map, nb) - h) > float(jump):
			continue
		out.append(nb)
	return out


# Per-cell height for the jump gate. TacPlan maps are flat per floor, so
# this is 0.0 for every cell today; when GreyboxMap gains per-cell heights,
# implement the lookup here and the gate above starts biting.
static func _cell_height(_map: GreyboxMap, _cell: Vector2i) -> float:
	return 0.0


# Reachable overlay from one flood: (distance > 0 and <= max_distance and
# not occupied) or the root itself. Sorted for deterministic output.
static func mark_reachable(flood_result: Dictionary, root: Vector2i, max_distance: int, occupied: Dictionary = {}) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var distance: Dictionary = flood_result.get("distance", {})
	for cell in distance.keys():
		var d := int(distance[cell])
		if cell == root:
			out.append(cell)
		elif d > 0 and d <= max_distance and not occupied.has(cell):
			out.append(cell)
	out.sort()
	return out


# Attackable overlay from the SAME flood: (distance > 0 and <= max_distance)
# or the root itself. Occupied cells are NOT excluded — an occupied cell is
# a target, not an obstruction, for the attack ring.
static func mark_attackable(flood_result: Dictionary, root: Vector2i, max_distance: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var distance: Dictionary = flood_result.get("distance", {})
	for cell in distance.keys():
		var d := int(distance[cell])
		if cell == root:
			out.append(cell)
		elif d > 0 and d <= max_distance:
			out.append(cell)
	out.sort()
	return out


# Path rebuild from flood parent pointers: walk `parent` backwards from the
# goal to the start. Returns [] when the goal was never flooded.
static func path_from_flood(parent: Dictionary, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if goal == start:
		path.append(start)
		return path
	if not parent.has(goal):
		return path
	var c := goal
	while c != start:
		path.push_front(c)
		if not parent.has(c):
			var empty: Array[Vector2i] = []
			return empty
		c = parent[c]
	path.push_front(start)
	return path


# One flood per operative, both overlays: floods once to the larger of the
# two radii, then derives the reachable and attackable rings from the same
# distance field. Floods without allies so enemy tiles get a distance (and
# can be marked attackable); the reachable ring still excludes occupied cells.
static func flood_ranges(map: GreyboxMap, start: Vector2i, move_range: int, attack_range: int, jump: int = 0, through_doors: bool = false, occupied: Dictionary = {}) -> Dictionary:
	var cap := maxi(move_range, attack_range)
	var result := flood(map, start, cap, jump, through_doors, occupied, [])
	return {
		"distance": result["distance"],
		"parent": result["parent"],
		"reachable": mark_reachable(result, start, move_range, occupied),
		"attackable": mark_attackable(result, start, attack_range),
	}
