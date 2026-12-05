# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ProceduralMapGenerator
extends RefCounted


const AI_POOL: Array[StringName] = [
	&"patrol_sentry",
	&"room_anchor",
	&"tactical_flanker",
	&"heavy_gunner",
]


static func generate(seed_id: int, width: int = 24, height: int = 18, room_target: int = 5) -> GreyboxMap:
	var rng := DeterministicRng.from_seed(seed_id)
	var w := clampi(width, 16, 48)
	var h := clampi(height, 12, 36)
	var m := GreyboxMap.new()
	m.width_cells = w
	m.height_cells = h
	for y in range(h):
		for x in range(w):
			var c := Vector2i(x, y)
			m.solid_cells[c] = true
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				m.wall_materials[c] = &"concrete"
	var rooms: Array[Rect2i] = _place_rooms(rng, w, h, clampi(room_target, 3, 9))
	for r in rooms:
		_carve_rect(m, r)
	for i in range(1, rooms.size()):
		_carve_corridor(m, rng, _rect_center(rooms[i - 1]), _rect_center(rooms[i]))
	if rooms.size() >= 3:
		_carve_corridor(m, rng, _rect_center(rooms[rooms.size() - 1]), _rect_center(rooms[0]))
	_place_threshold_doors(m, rooms)
	_mark_breachable_partitions(m, rng)
	_populate_zones_and_entities(m, rng, rooms)
	_repair_reachability(m, rooms)
	return m


static func _place_rooms(rng: DeterministicRng, w: int, h: int, target: int) -> Array[Rect2i]:
	var rooms: Array[Rect2i] = []
	var attempts := 0
	while rooms.size() < target and attempts < 80:
		attempts += 1
		var rw := rng.next_range(4, mini(7, maxi(4, w - 4)))
		var rh := rng.next_range(4, mini(6, maxi(4, h - 4)))
		var max_x := maxi(1, w - rw - 1)
		var max_y := maxi(1, h - rh - 1)
		var rx := rng.next_range(1, max_x)
		var ry := rng.next_range(1, max_y)
		var cand := Rect2i(rx, ry, rw, rh)
		var padded := Rect2i(rx - 1, ry - 1, rw + 2, rh + 2)
		var overlaps := false
		for existing in rooms:
			if padded.intersects(existing):
				overlaps = true
				break
		if not overlaps:
			rooms.append(cand)
	if rooms.size() < 3:
		rooms.clear()
		var third_w := maxi(4, (w - 4) / 3)
		var half_h := maxi(4, (h - 4) / 2)
		rooms.append(Rect2i(1, 1, mini(5, third_w), mini(5, half_h)))
		rooms.append(Rect2i(clampi(w / 2 - 2, 2, w - 6), 2, 4, mini(5, h - 4)))
		rooms.append(Rect2i(maxi(2, w - 6), maxi(2, h - 6), 5, 5))
	return rooms


static func _carve_rect(m: GreyboxMap, rect: Rect2i) -> void:
	var y_end := mini(m.height_cells - 1, rect.position.y + rect.size.y)
	var x_end := mini(m.width_cells - 1, rect.position.x + rect.size.x)
	for y in range(maxi(1, rect.position.y), y_end):
		for x in range(maxi(1, rect.position.x), x_end):
			var c := Vector2i(x, y)
			m.solid_cells.erase(c)
			m.wall_materials.erase(c)


static func _rect_center(rect: Rect2i) -> Vector2i:
	return Vector2i(rect.position.x + rect.size.x / 2, rect.position.y + rect.size.y / 2)


static func _carve_corridor(m: GreyboxMap, rng: DeterministicRng, a: Vector2i, b: Vector2i) -> void:
	var horiz_first := rng.next_int(2) == 0
	if horiz_first:
		_carve_line_x(m, a.x, b.x, a.y)
		_carve_line_y(m, a.y, b.y, b.x)
	else:
		_carve_line_y(m, a.y, b.y, a.x)
		_carve_line_x(m, a.x, b.x, b.y)


static func _carve_line_x(m: GreyboxMap, x0: int, x1: int, y: int) -> void:
	var lo := clampi(mini(x0, x1), 1, m.width_cells - 2)
	var hi := clampi(maxi(x0, x1), 1, m.width_cells - 2)
	var cy := clampi(y, 1, m.height_cells - 2)
	for x in range(lo, hi + 1):
		var c := Vector2i(x, cy)
		m.solid_cells.erase(c)
		m.wall_materials.erase(c)


static func _carve_line_y(m: GreyboxMap, y0: int, y1: int, x: int) -> void:
	var lo := clampi(mini(y0, y1), 1, m.height_cells - 2)
	var hi := clampi(maxi(y0, y1), 1, m.height_cells - 2)
	var cx := clampi(x, 1, m.width_cells - 2)
	for y in range(lo, hi + 1):
		var c := Vector2i(cx, y)
		m.solid_cells.erase(c)
		m.wall_materials.erase(c)


static func _place_threshold_doors(m: GreyboxMap, rooms: Array[Rect2i]) -> void:
	for r in rooms:
		var candidates: Array[Vector2i] = []
		for x in range(r.position.x, r.position.x + r.size.x):
			candidates.append(Vector2i(x, r.position.y - 1))
			candidates.append(Vector2i(x, r.position.y + r.size.y))
		for y in range(r.position.y, r.position.y + r.size.y):
			candidates.append(Vector2i(r.position.x - 1, y))
			candidates.append(Vector2i(r.position.x + r.size.x, y))
		for c in candidates:
			if c.x <= 1 or c.y <= 1 or c.x >= m.width_cells - 2 or c.y >= m.height_cells - 2:
				continue
			if m.solid_cells.has(c) or m.door_cells.has(c):
				continue
			var ns_walls := m.solid_cells.has(c + Vector2i(0, -1)) and m.solid_cells.has(c + Vector2i(0, 1))
			var ew_walls := m.solid_cells.has(c + Vector2i(-1, 0)) and m.solid_cells.has(c + Vector2i(1, 0))
			if ns_walls or ew_walls:
				m.solid_cells[c] = true
				m.door_cells[c] = true
				m.door_open[c] = false
				m.door_states[c] = &"CLOSED"
				m.chokepoints.append([c.x, c.y])


static func _mark_breachable_partitions(m: GreyboxMap, rng: DeterministicRng) -> void:
	var partition_candidates: Array[Vector2i] = []
	for y in range(2, m.height_cells - 2):
		for x in range(2, m.width_cells - 2):
			var c := Vector2i(x, y)
			if not m.solid_cells.has(c) or m.door_cells.has(c):
				continue
			var open_ns := not m.solid_cells.has(c + Vector2i(0, -1)) and not m.solid_cells.has(c + Vector2i(0, 1))
			var open_ew := not m.solid_cells.has(c + Vector2i(-1, 0)) and not m.solid_cells.has(c + Vector2i(1, 0))
			if open_ns or open_ew:
				partition_candidates.append(c)
	if partition_candidates.is_empty():
		return
	var marks: int = clampi(partition_candidates.size() / 4, 2, 6)
	for _i in range(marks):
		var pick := partition_candidates[rng.next_int(partition_candidates.size())]
		m.wall_materials[pick] = &"drywall"


static func _populate_zones_and_entities(m: GreyboxMap, rng: DeterministicRng, rooms: Array[Rect2i]) -> void:
	var entry_room := rooms[0]
	var entry_cells: Array = []
	var ey := entry_room.position.y + 1
	for dx in range(2):
		var ec := Vector2i(entry_room.position.x + 1 + dx, ey)
		if m.in_bounds(ec) and not m.solid_cells.has(ec):
			entry_cells.append([ec.x, ec.y])
	if entry_cells.is_empty():
		var fallback := _rect_center(entry_room)
		entry_cells.append([fallback.x, fallback.y])
	m.insertion_zones.append({"type": &"INSERTION", "cells": entry_cells})

	var far_idx := 0
	var far_dist := -1
	var entry_center := _rect_center(entry_room)
	for i in range(1, rooms.size()):
		var rc := _rect_center(rooms[i])
		var d := absi(rc.x - entry_center.x) + absi(rc.y - entry_center.y)
		if d > far_dist:
			far_dist = d
			far_idx = i
	var exit_center := _rect_center(rooms[far_idx])
	m.extraction_zones.append({"type": &"EXTRACTION", "cells": [[exit_center.x, exit_center.y]]})
	m.defender_zones.append({"type": &"DEFENDER", "cells": [[exit_center.x, exit_center.y]]})

	var obj_room := rooms[maxi(1, rooms.size() / 2)]
	var obj_cell := _rect_center(obj_room)
	m.objectives.append({"cell": [obj_cell.x, obj_cell.y], "id": "obj_1"})
	if rooms.size() >= 4 and far_idx != maxi(1, rooms.size() / 2):
		var obj2 := _rect_center(rooms[far_idx])
		m.objectives.append({"cell": [obj2.x, obj2.y], "id": "obj_2"})

	for i in range(1, rooms.size()):
		var r := rooms[i]
		var sp := _rect_center(r)
		if m.solid_cells.has(sp):
			continue
		var arch: StringName = AI_POOL[rng.next_int(AI_POOL.size())]
		var facing := float(rng.next_int(4) * 90)
		m.ai_spawns.append({
			"cell": [sp.x, sp.y],
			"archetype": String(arch),
			"facing_deg": facing,
		})


static func _repair_reachability(m: GreyboxMap, rooms: Array[Rect2i]) -> void:
	var start := MapEditorValidator.insertion_start(m)
	if start.x < 0:
		return
	var targets: Array[Vector2i] = []
	for obj in m.objectives:
		targets.append(MapEditorValidator.cell_of(obj))
	for z in m.extraction_zones:
		for raw in z.get("cells", []):
			targets.append(MapEditorValidator.cell_of(raw))
	for t in targets:
		if not m.in_bounds(t) or t == start:
			continue
		# M18: reachability repair is a connectivity question — a closed door
		# is a breachable connection, so do not carve a corridor through a
		# wall/door the player could breach (through_doors=true).
		if GridPathfinder.find_path(m, start, t, true).is_empty():
			var x0 := mini(start.x, t.x)
			var x1 := maxi(start.x, t.x)
			for x in range(maxi(1, x0), mini(m.width_cells - 1, x1 + 1)):
				m.solid_cells.erase(Vector2i(x, start.y))
				m.door_cells.erase(Vector2i(x, start.y))
			var y0 := mini(start.y, t.y)
			var y1 := maxi(start.y, t.y)
			for y in range(maxi(1, y0), mini(m.height_cells - 1, y1 + 1)):
				m.solid_cells.erase(Vector2i(t.x, y))
				m.door_cells.erase(Vector2i(t.x, y))
	if rooms.size() >= 1:
		var ec := _rect_center(rooms[0])
		m.solid_cells.erase(ec)
