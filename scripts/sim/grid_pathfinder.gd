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


# REA wave 2 — fire-point / ambush (OpenXcom AIModule.findFirePoint +
# setupAmbush, IDEAS-ONLY, GPL-3.0; fresh reimplementation, no upstream
# code). A TU-equivalent reachable set: TacPlan has no TU economy
# (movement is continuous, cells/sec), so 1 cell of BFS cost = 1
# TU-equivalent. The fire-point and ambush scorers on EnemyAi read this
# one flood instead of re-pathing per candidate. Closed doors block the
# flood (M18: a closed door is a wall unless the caller plans through it).
static func reachable_set(map: GreyboxMap, start: Vector2i, max_cost: int) -> Dictionary:
	var out := {}
	if map == null or max_cost < 0:
		return out
	if not map.in_bounds(start) or _is_wall(map, start):
		return out
	out[start] = 0
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var cost: int = int(out[cell])
		if cost >= max_cost:
			continue
		for d in ORTHO:
			var nb: Vector2i = cell + d
			if not map.in_bounds(nb) or _is_wall(map, nb) or out.has(nb):
				continue
			out[nb] = cost + 1
			queue.append(nb)
	return out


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
