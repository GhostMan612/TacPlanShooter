# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PatrolRouteGenerator
extends RefCounted


const DEFAULT_RADIUS := 5
const MAX_GENERATED_WAYPOINTS := 2


static func normalize_waypoints(map: GreyboxMap, origin: Vector2i, raw_patrol: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if map == null or raw_patrol.is_empty():
		return out
	var prev := origin
	for entry in raw_patrol:
		var cell := CpuCommander._cell_from_entry(entry)
		if not map.in_bounds(cell) or map.is_solid(cell) or cell == prev:
			continue
		var path := GridPathfinder.find_path(map, prev, cell)
		if path.size() >= 2 and _path_clear_for_patrol(map, path):
			out.append(cell)
			prev = cell
	if not out.is_empty() and out[out.size() - 1] != origin:
		var back := GridPathfinder.find_path(map, prev, origin)
		if back.size() >= 2 and _path_clear_for_patrol(map, back):
			out.append(origin)
	return out


static func generate_seeded_loop(
	map: GreyboxMap,
	origin: Vector2i,
	seed_val: int,
	unit_id: int,
	floor_idx: int = 0,
	radius: int = DEFAULT_RADIUS
) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if map == null or not map.in_bounds(origin) or map.is_solid(origin):
		return out
	var r := clampi(radius, 2, 10)
	var candidates: Array[Vector2i] = []
	var min_x := maxi(1, origin.x - r)
	var max_x := mini(map.width_cells - 2, origin.x + r)
	var min_y := maxi(1, origin.y - r)
	var max_y := mini(map.height_cells - 2, origin.y + r)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var c := Vector2i(x, y)
			var md := absi(c.x - origin.x) + absi(c.y - origin.y)
			if md < 2 or md > r + 2:
				continue
			if map.is_solid(c) or map.door_cells.has(c):
				continue
			var path := GridPathfinder.find_path(map, origin, c)
			if path.size() >= 3 and _path_clear_for_patrol(map, path):
				candidates.append(c)
	if candidates.is_empty():
		return out
	var local_rng := RandomNumberGenerator.new()
	var mixed := ((seed_val * 1103515245) + (unit_id * 7919) + (floor_idx * 104729) + 12345) & 0x7fffffff
	local_rng.seed = mixed
	var first_idx := local_rng.randi_range(0, candidates.size() - 1)
	var wp1 := candidates[first_idx]
	out.append(wp1)
	if MAX_GENERATED_WAYPOINTS >= 2 and candidates.size() >= 2:
		var best_pool: Array[Vector2i] = []
		for c in candidates:
			if c == wp1:
				continue
			if absi(c.x - wp1.x) + absi(c.y - wp1.y) >= 2:
				var leg := GridPathfinder.find_path(map, wp1, c)
				if leg.size() >= 3 and _path_clear_for_patrol(map, leg):
					best_pool.append(c)
		if not best_pool.is_empty():
			var second_idx := local_rng.randi_range(0, best_pool.size() - 1)
			out.append(best_pool[second_idx])
	out.append(origin)
	return out


static func _path_clear_for_patrol(map: GreyboxMap, path: Array[Vector2i]) -> bool:
	for c in path:
		if map.door_cells.has(c) and not bool(map.door_open.get(c, false)):
			return false
		if map.solid_cells.has(c):
			return false
	return true
