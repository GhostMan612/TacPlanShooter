# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalGridLayers
extends RefCounted


enum TileType {
	FLOOR = 0,
	WALL_SOLID = 6,
	WALL_BREACHABLE = 7,
	DOOR_CLOSED = 8,
	WINDOW_GLASS = 9,
	WALL_INDESTRUCTIBLE = 48,
}

const BREACHABLE_MATERIALS: Array[StringName] = [
	&"breachable",
	&"drywall",
	&"wood",
	&"plaster",
	&"brick",
]

const GLASS_MATERIALS: Array[StringName] = [
	&"glass",
	&"window",
]

const INDESTRUCTIBLE_MATERIALS: Array[StringName] = [
	&"concrete",
	&"steel",
	&"reinforced",
	&"indestructible",
]

var width: int = 0
var height: int = 0
var semantic_tiles: PackedByteArray = PackedByteArray()
var autotile_indices: PackedInt32Array = PackedInt32Array()
var gas_density: PackedByteArray = PackedByteArray()
var breach_damage: PackedInt32Array = PackedInt32Array()
var rubble_flags: PackedByteArray = PackedByteArray()
var occupant_id: PackedInt32Array = PackedInt32Array()


static func from_map(map: GreyboxMap) -> TacticalGridLayers:
	var grid := TacticalGridLayers.new()
	if map == null:
		return grid
	grid.width = maxi(0, map.width_cells)
	grid.height = maxi(0, map.height_cells)
	var total: int = grid.width * grid.height
	grid.semantic_tiles.resize(total)
	grid.autotile_indices.resize(total)
	grid.gas_density.resize(total)
	grid.breach_damage.resize(total)
	grid.rubble_flags.resize(total)
	grid.occupant_id.resize(total)
	for i in range(total):
		grid.semantic_tiles[i] = int(TileType.FLOOR)
		grid.autotile_indices[i] = 0
		grid.gas_density[i] = 0
		grid.breach_damage[i] = 0
		grid.rubble_flags[i] = 0
		grid.occupant_id[i] = -1
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			var idx: int = grid.cell_idx(x, y)
			if map.door_cells.has(cell):
				grid.semantic_tiles[idx] = int(TileType.FLOOR) if bool(map.door_open.get(cell, false)) else int(TileType.DOOR_CLOSED)
			elif map.solid_cells.has(cell):
				var is_border: bool = x == 0 or y == 0 or x == grid.width - 1 or y == grid.height - 1
				var mat: StringName = map.wall_materials.get(cell, &"")
				if is_border or INDESTRUCTIBLE_MATERIALS.has(mat):
					grid.semantic_tiles[idx] = int(TileType.WALL_INDESTRUCTIBLE)
				elif GLASS_MATERIALS.has(mat):
					grid.semantic_tiles[idx] = int(TileType.WINDOW_GLASS)
				elif BREACHABLE_MATERIALS.has(mat):
					grid.semantic_tiles[idx] = int(TileType.WALL_BREACHABLE)
				else:
					grid.semantic_tiles[idx] = int(TileType.WALL_SOLID)
	grid.recompute_all_autotiles()
	return grid


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


func cell_idx(x: int, y: int) -> int:
	return y * width + x


func tile_at(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return int(TileType.WALL_INDESTRUCTIBLE)
	return int(semantic_tiles[cell_idx(x, y)])


func set_tile(x: int, y: int, tile_type: int) -> void:
	if not in_bounds(x, y):
		return
	semantic_tiles[cell_idx(x, y)] = tile_type
	recompute_autotile_3x3(x, y)


func is_wall_tile(tile_type: int) -> bool:
	return tile_type == int(TileType.WALL_SOLID) or tile_type == int(TileType.WALL_BREACHABLE) or tile_type == int(TileType.WALL_INDESTRUCTIBLE)


func blocks_gas(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return true
	var t: int = int(semantic_tiles[cell_idx(x, y)])
	return is_wall_tile(t) or t == int(TileType.DOOR_CLOSED)


func compute_autotile_mask(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return 0
	if not is_wall_tile(int(semantic_tiles[cell_idx(x, y)])):
		return 0
	var mask: int = 0
	var n: bool = is_wall_tile(tile_at(x, y - 1))
	var e: bool = is_wall_tile(tile_at(x + 1, y))
	var s: bool = is_wall_tile(tile_at(x, y + 1))
	var w: bool = is_wall_tile(tile_at(x - 1, y))
	if n:
		mask |= 1
	if e:
		mask |= 2
	if s:
		mask |= 4
	if w:
		mask |= 8
	if n and e and is_wall_tile(tile_at(x + 1, y - 1)):
		mask |= 16
	if s and e and is_wall_tile(tile_at(x + 1, y + 1)):
		mask |= 32
	if s and w and is_wall_tile(tile_at(x - 1, y + 1)):
		mask |= 64
	if n and w and is_wall_tile(tile_at(x - 1, y - 1)):
		mask |= 128
	return mask


func recompute_all_autotiles() -> void:
	for y in range(height):
		for x in range(width):
			autotile_indices[cell_idx(x, y)] = compute_autotile_mask(x, y)


func recompute_autotile_3x3(cx: int, cy: int) -> void:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx: int = cx + dx
			var ny: int = cy + dy
			if in_bounds(nx, ny):
				autotile_indices[cell_idx(nx, ny)] = compute_autotile_mask(nx, ny)


func apply_breach_blast(
	map: GreyboxMap,
	cx: int,
	cy: int,
	radius: int,
	power: int,
	constants: TacticalConstants = null
) -> Array[Vector2i]:
	var breached: Array[Vector2i] = []
	if width <= 2 or height <= 2 or power <= 0 or radius < 0:
		return breached
	var wall_threshold: int = constants.breach_damage_wall_threshold if constants != null else 3
	var r_sq: int = radius * radius
	var y_min: int = maxi(1, cy - radius)
	var y_max: int = mini(height - 2, cy + radius)
	var x_min: int = maxi(1, cx - radius)
	var x_max: int = mini(width - 2, cx + radius)
	for y in range(y_min, y_max + 1):
		for x in range(x_min, x_max + 1):
			var dx: int = x - cx
			var dy: int = y - cy
			if dx * dx + dy * dy > r_sq:
				continue
			var idx: int = cell_idx(x, y)
			var tile_type: int = int(semantic_tiles[idx])
			if tile_type != int(TileType.WALL_BREACHABLE) and tile_type != int(TileType.WINDOW_GLASS):
				continue
			breach_damage[idx] += power
			var needed: int = 1 if tile_type == int(TileType.WINDOW_GLASS) else wall_threshold
			if breach_damage[idx] >= needed:
				semantic_tiles[idx] = int(TileType.FLOOR)
				rubble_flags[idx] = 1
				var cell := Vector2i(x, y)
				if map != null:
					map.solid_cells.erase(cell)
					map.wall_materials.erase(cell)
				recompute_autotile_3x3(x, y)
				breached.append(cell)
	return breached


func seed_gas(cx: int, cy: int, density: int, constants: TacticalConstants = null) -> void:
	if not in_bounds(cx, cy) or blocks_gas(cx, cy):
		return
	var max_d: int = constants.gas_max_density if constants != null else 255
	var idx: int = cell_idx(cx, cy)
	gas_density[idx] = clampi(maxi(int(gas_density[idx]), density), 0, mini(max_d, 255))


func step_gas_diffusion(tick: int, constants: TacticalConstants = null) -> bool:
	var interval: int = maxi(1, constants.gas_spread_interval_ticks if constants != null else 15)
	if tick % interval != 0:
		return false
	var decay: int = maxi(1, constants.gas_decay_per_step if constants != null else 8)
	var total: int = width * height
	var next_gas := PackedByteArray()
	next_gas.resize(total)
	for y in range(height):
		for x in range(width):
			var idx: int = cell_idx(x, y)
			if blocks_gas(x, y):
				next_gas[idx] = 0
				continue
			var cur: int = int(gas_density[idx])
			var peak: int = cur
			if not blocks_gas(x, y - 1):
				peak = maxi(peak, int(gas_density[cell_idx(x, y - 1)]))
			if not blocks_gas(x + 1, y):
				peak = maxi(peak, int(gas_density[cell_idx(x + 1, y)]))
			if not blocks_gas(x, y + 1):
				peak = maxi(peak, int(gas_density[cell_idx(x, y + 1)]))
			if not blocks_gas(x - 1, y):
				peak = maxi(peak, int(gas_density[cell_idx(x - 1, y)]))
			if peak == 0:
				next_gas[idx] = 0
				continue
			var next_val: int = maxi(cur - decay, peak - decay * 2)
			next_gas[idx] = clampi(next_val, 0, 255)
	gas_density = next_gas
	return true


func set_occupant(x: int, y: int, entity_id: int) -> void:
	if not in_bounds(x, y):
		return
	occupant_id[cell_idx(x, y)] = entity_id


func get_occupant(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return -1
	return int(occupant_id[cell_idx(x, y)])


func canonical_state_hash() -> String:
	var payload := {
		"w": width,
		"h": height,
		"semantic_tiles": Array(semantic_tiles),
		"autotile_indices": Array(autotile_indices),
		"gas_density": Array(gas_density),
		"breach_damage": Array(breach_damage),
		"rubble_flags": Array(rubble_flags),
		"occupant_id": Array(occupant_id),
	}
	return ReplayManifest.canonical(payload).sha256_text()


static func compute_range_map(
	map: GreyboxMap,
	origin: Vector2i,
	radius: int,
	respect_los: bool = true
) -> PackedByteArray:
	var out := PackedByteArray()
	if map == null or map.width_cells <= 0 or map.height_cells <= 0 or radius < 0:
		return out
	var w := map.width_cells
	var h := map.height_cells
	out.resize(w * h)
	out.fill(0)
	if not map.in_bounds(origin):
		return out
	var segs: Array = map.get_wall_segments() if respect_los else []
	var origin_center := Vector2(origin) + Vector2(0.5, 0.5)
	var r_sq := radius * radius
	var max_span_q16: int = (radius + 1) << 16
	var y_min := maxi(0, origin.y - radius)
	var y_max := mini(h - 1, origin.y + radius)
	var x_min := maxi(0, origin.x - radius)
	var x_max := mini(w - 1, origin.x + radius)
	for y in range(y_min, y_max + 1):
		for x in range(x_min, x_max + 1):
			var dx := x - origin.x
			var dy := y - origin.y
			var d_sq := dx * dx + dy * dy
			if d_sq > r_sq:
				continue
			var cell := Vector2i(x, y)
			if respect_los and cell != origin:
				var target_center := Vector2(cell) + Vector2(0.5, 0.5)
				if not _blast_ray_reaches(origin_center, target_center, segs, cell, map):
					continue
			var dist_q16: int = FpMath.sqrt_int_to_q16(d_sq)
			@warning_ignore("integer_division")
			var weight: int = clampi(((max_span_q16 - dist_q16) * 255 + (max_span_q16 >> 1)) / max_span_q16, 1, 255)
			out[y * w + x] = weight
	return out


static func _blast_ray_reaches(
	origin_center: Vector2,
	target_center: Vector2,
	segs: Array,
	target_cell: Vector2i,
	map: GreyboxMap
) -> bool:
	if not map.is_solid(target_cell) and not map.door_cells.has(target_cell):
		return CombatSystem.line_clear(origin_center, target_center, segs)
	var dir_q16: Vector2i = FpMath.vec_norm_q16(FpMath.vec_to_q16(origin_center - target_center))
	var face_point: Vector2 = FpMath.vec_from_q16(FpMath.vec_to_q16(target_center) + Vector2i(FpMath.mul_q16(dir_q16.x, 34079), FpMath.mul_q16(dir_q16.y, 34079)))
	return CombatSystem.line_clear(origin_center, face_point, segs)


static func cells_in_range_map(range_map: PackedByteArray, w: int, min_weight: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if w <= 0 or range_map.is_empty():
		return out
	var h := int(range_map.size() / w)
	for y in range(h):
		for x in range(w):
			if int(range_map[y * w + x]) >= min_weight:
				out.append(Vector2i(x, y))
	return out


func assess_blast_preview(
	map: GreyboxMap,
	origin: Vector2i,
	radius: int,
	friendly_cells: Array[Vector2i],
	enemy_cells: Array[Vector2i],
	hostage_cells: Array[Vector2i],
	respect_los: bool = true
) -> Dictionary:
	var rmap := compute_range_map(map, origin, radius, respect_los)
	var affected := cells_in_range_map(rmap, width, 1)
	var lookup := {}
	for c in affected:
		lookup[c] = true
	var f_hits := 0
	for fc in friendly_cells:
		if lookup.has(fc):
			f_hits += 1
	var e_hits := 0
	for ec in enemy_cells:
		if lookup.has(ec):
			e_hits += 1
	var h_hits := 0
	for hc in hostage_cells:
		if lookup.has(hc):
			h_hits += 1
	var walls: Array[Vector2i] = []
	for c in affected:
		if c.x >= 1 and c.x <= width - 2 and c.y >= 1 and c.y <= height - 2:
			var t := tile_at(c.x, c.y)
			if t == int(TileType.WALL_BREACHABLE) or t == int(TileType.WINDOW_GLASS):
				walls.append(c)
	return {
		"range_map": rmap,
		"affected_cells": affected,
		"friendly_hits": f_hits,
		"enemy_hits": e_hits,
		"hostage_hits": h_hits,
		"destructible_walls": walls,
	}


func apply_range_structural_damage(
	map: GreyboxMap,
	range_map: PackedByteArray,
	power: int,
	constants: TacticalConstants = null
) -> Array[Vector2i]:
	var breached: Array[Vector2i] = []
	if width <= 2 or height <= 2 or power <= 0 or range_map.size() != width * height:
		return breached
	var wall_threshold: int = constants.breach_damage_wall_threshold if constants != null else 3
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var idx := cell_idx(x, y)
			if int(range_map[idx]) <= 0:
				continue
			var tile_type := int(semantic_tiles[idx])
			if tile_type != int(TileType.WALL_BREACHABLE) and tile_type != int(TileType.WINDOW_GLASS):
				continue
			breach_damage[idx] += power
			var needed := 1 if tile_type == int(TileType.WINDOW_GLASS) else wall_threshold
			if breach_damage[idx] >= needed:
				semantic_tiles[idx] = int(TileType.FLOOR)
				rubble_flags[idx] = 1
				var cell := Vector2i(x, y)
				if map != null:
					map.solid_cells.erase(cell)
					map.wall_materials.erase(cell)
				recompute_autotile_3x3(x, y)
				breached.append(cell)
	return breached
