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


# REA wave 2 item 15 (OpenApoc §D2, IDEAS-ONLY): pathfinding on the block
# graph — coarse route over LOS blocks, refined leg-by-leg with the tile
# A*, falling back to plain find_path when the block graph has no route
# (e.g. start/goal inside a solid block) or any leg fails. The block route
# is the sight+path graph; the tile A* only ever refines inside it. Leg
# goals are the nearest walkable cell of each block to the leg start, so a
# partially-solid block still routes instead of failing on its centre.
static func find_path_via_blocks(map: GreyboxMap, graph: LosBlockGraph, start: Vector2i, goal: Vector2i, through_doors: bool = false) -> Array[Vector2i]:
	if graph == null:
		return find_path(map, start, goal, through_doors)
	var blocks := graph.find_block_path(start, goal)
	if blocks.is_empty():
		return find_path(map, start, goal, through_doors)
	var full: Array[Vector2i] = []
	var leg_start := start
	for bi in range(blocks.size()):
		var b: Vector2i = blocks[bi]
		var leg_goal := goal
		if bi < blocks.size() - 1:
			leg_goal = graph.nearest_walkable_in_block(map, b, leg_start)
			if leg_goal == Vector2i(-1, -1):
				return find_path(map, start, goal, through_doors)
		var leg := find_path(map, leg_start, leg_goal, through_doors)
		if leg.is_empty():
			return find_path(map, start, goal, through_doors)
		for c in leg:
			if full.is_empty() or full[full.size() - 1] != c:
				full.append(c)
		leg_start = leg_goal
	return full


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
