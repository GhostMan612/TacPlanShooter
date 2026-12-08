# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name LosBlockGraph
extends RefCounted


# REA wave 2 item 15 (OpenApoc §D2, IDEAS-ONLY — GPL-3.0; fresh
# reimplementation from the behavioral description, never upstream code):
# LOS blocks as the sight+path graph. The map is partitioned into sight
# volumes (BLOCK_CELLS x BLOCK_CELLS cells); a block is solid only when
# EVERY cell in it occludes — a partially-solid block still routes, and
# the tile A* refines inside it, so a wall with a gap (or a door) stays
# passable at the block level instead of sealing the whole volume.
# Pathfinding runs on the block graph (GridPathfinder.
# find_path_via_blocks) and refines leg-by-leg with the tile A*.
# Dirty flags on destruction / door change: only dirty blocks are rebuilt,
# never re-pathed from scratch. Vision is incremental and dirty-tile
# driven (see vision_refresh_needed + Visibility.needs_vision_refresh).
# Spotting is a throttled event, rate-limited per unit (can_spot).
const BLOCK_CELLS: int = 4
const VISION_REFRESH_RANGE_CELLS: int = 20
const SPOT_COOLDOWN_TICKS: int = 30
const ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var map_w: int = 0
var map_h: int = 0
var blocks_x: int = 0
var blocks_y: int = 0
var solid_blocks := {}
var dirty_blocks := {}
var dirty_cells := {}
var _last_spot_tick := {}


func build(map: GreyboxMap) -> void:
	map_w = map.width_cells
	map_h = map.height_cells
	blocks_x = (map_w + BLOCK_CELLS - 1) / BLOCK_CELLS
	blocks_y = (map_h + BLOCK_CELLS - 1) / BLOCK_CELLS
	solid_blocks.clear()
	dirty_blocks.clear()
	dirty_cells.clear()
	_last_spot_tick.clear()
	for by in range(blocks_y):
		for bx in range(blocks_x):
			var b := Vector2i(bx, by)
			if _block_is_solid(map, b):
				solid_blocks[b] = true


func block_of(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x / BLOCK_CELLS, cell.y / BLOCK_CELLS)


func in_blocks(b: Vector2i) -> bool:
	return b.x >= 0 and b.y >= 0 and b.x < blocks_x and b.y < blocks_y


func is_block_solid(b: Vector2i) -> bool:
	return solid_blocks.has(b)


func block_cells(b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := b.x * BLOCK_CELLS
	var y0 := b.y * BLOCK_CELLS
	for y in range(y0, mini(y0 + BLOCK_CELLS, map_h)):
		for x in range(x0, mini(x0 + BLOCK_CELLS, map_w)):
			out.append(Vector2i(x, y))
	return out


func block_center(b: Vector2i) -> Vector2i:
	return Vector2i(mini(b.x * BLOCK_CELLS + BLOCK_CELLS / 2, map_w - 1), mini(b.y * BLOCK_CELLS + BLOCK_CELLS / 2, map_h - 1))


func neighbours(b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in ORTHO:
		var nb := b + d
		if in_blocks(nb) and not is_block_solid(nb):
			out.append(nb)
	return out


func _block_is_solid(map: GreyboxMap, b: Vector2i) -> bool:
	# Solid only when the block has NO walkable cell. A wall with a gap or
	# a door leaves walkable cells, so the block still routes and the tile
	# A* finds the gap during leg refinement.
	var cells := block_cells(b)
	if cells.is_empty():
		return true
	for c in cells:
		if not map.occludes(c):
			return false
	return true


# Dirty flags: mark the cell (for incremental vision) and its block (for
# the sight graph) as changed. Call after destruction or a door change.
func mark_dirty(cell: Vector2i) -> void:
	dirty_cells[cell] = true
	dirty_blocks[block_of(cell)] = true


func mark_dirty_block(b: Vector2i) -> void:
	if in_blocks(b):
		dirty_blocks[b] = true


# Rebuild only dirty blocks; returns how many were rebuilt. No-op when
# nothing is dirty. Both the block flags and the dirty-tile set clear.
func rebuild_dirty(map: GreyboxMap) -> int:
	var rebuilt := 0
	for b in dirty_blocks.keys():
		if _block_is_solid(map, b):
			solid_blocks[b] = true
		else:
			solid_blocks.erase(b)
		rebuilt += 1
	dirty_blocks.clear()
	dirty_cells.clear()
	return rebuilt


# BFS over the block graph, deterministic neighbour order. Returns the
# block path including start and goal blocks, or [] when either endpoint
# block is solid or no route exists on the block graph.
func find_block_path(start_cell: Vector2i, goal_cell: Vector2i) -> Array[Vector2i]:
	var start := block_of(start_cell)
	var goal := block_of(goal_cell)
	var empty: Array[Vector2i] = []
	if not in_blocks(start) or not in_blocks(goal):
		return empty
	if is_block_solid(start) or is_block_solid(goal):
		return empty
	if start == goal:
		var single: Array[Vector2i] = [start]
		return single
	var parent := {}
	var queue: Array[Vector2i] = [start]
	parent[start] = start
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for nb in neighbours(cur):
			if parent.has(nb):
				continue
			parent[nb] = cur
			if nb == goal:
				return _reconstruct_blocks(parent, goal)
			queue.append(nb)
	return empty


func _reconstruct_blocks(parent: Dictionary, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [goal]
	var c := goal
	while parent[c] != c:
		c = parent[c]
		path.push_front(c)
	return path


# Nearest walkable cell inside block b to near_cell (Manhattan distance,
# ties broken by (y, x) so the choice is deterministic), or (-1, -1) when
# the block has no walkable cell. Used as the leg goal when refining a
# block route with the tile A*.
func nearest_walkable_in_block(map: GreyboxMap, b: Vector2i, near_cell: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for c in block_cells(b):
		if map.is_solid(c):
			continue
		var d := absi(c.x - near_cell.x) + absi(c.y - near_cell.y)
		if d < best_d or (d == best_d and (c.y < best.y or (c.y == best.y and c.x < best.x))):
			best = c
			best_d = d
	return best


# Incremental vision, dirty-tile driven: refresh only when at least one
# changed tile is within range and in front of the observer (facing
# sign-check first, via Visibility). No dirty tiles in front -> no refresh.
func vision_refresh_needed(observer_cell: Vector2i, facing_deg: float, range_cells: int = VISION_REFRESH_RANGE_CELLS) -> bool:
	return Visibility.needs_vision_refresh(observer_cell, facing_deg, dirty_cells.keys(), range_cells)


# Spotting is a throttled event, rate-limited per unit: at most one spot
# per SPOT_COOLDOWN_TICKS per unit id. Returns true (and records the tick)
# when the unit may spot now.
func can_spot(unit_id: int, tick: int) -> bool:
	if not _last_spot_tick.has(unit_id):
		_last_spot_tick[unit_id] = tick
		return true
	if tick - int(_last_spot_tick[unit_id]) >= SPOT_COOLDOWN_TICKS:
		_last_spot_tick[unit_id] = tick
		return true
	return false
