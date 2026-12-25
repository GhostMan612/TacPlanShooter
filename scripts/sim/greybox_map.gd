# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GreyboxMap
extends RefCounted

var width_cells := 16
var height_cells := 12
var floor_index := 0
var floor_count := 1
var tileset_theme: StringName = &"tactical_compound"
var solid_cells := {}
var door_cells := {}
var door_open := {}
var door_states := {}
var wall_materials := {}
var insertion_zones := []
var extraction_zones := []
var defender_zones := []
var chokepoints := []
var objectives := []
var ai_spawns := []
var hostage_spawns := []
var jammer_nodes := []
var stair_links := []
var floor_slices := []
var _wall_segments_cache: Array = []
var _wall_segments_dirty: bool = true
var _flat_segments_cache: PackedFloat32Array = PackedFloat32Array()
var _packed_flags_cache: PackedByteArray = PackedByteArray()
var _packed_flags_sig: Vector4i = Vector4i(-1, -1, -1, -1)
var _packed_flags_door_sig: int = -1
var victory_rules := []
var defeat_rules := []
var switches := []
var special_objects := []
var lighting: StringName = &"DAY"


static func build_default() -> GreyboxMap:
	var m := GreyboxMap.new()
	m.tileset_theme = &"tactical_compound"
	m.width_cells = 16
	m.height_cells = 12
	for x in range(m.width_cells):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, m.height_cells - 1)] = true
	for y in range(m.height_cells):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(m.width_cells - 1, y)] = true
	for y in range(m.height_cells):
		if y != 6:
			m.solid_cells[Vector2i(8, y)] = true
	m.door_cells[Vector2i(8, 6)] = true
	m.door_open[Vector2i(8, 6)] = false
	m.door_states[Vector2i(8, 6)] = &"CLOSED_UNLOCKED"
	return m


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width_cells and cell.y < height_cells


func is_solid(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return true
	if door_cells.has(cell):
		return not bool(door_open.get(cell, false))
	return solid_cells.has(cell)


func open_door(cell: Vector2i) -> void:
	if door_cells.has(cell):
		_wall_segments_dirty = true
		_flat_segments_cache = PackedFloat32Array()
		_packed_flags_door_sig = -1
		door_open[cell] = true
		if door_states.has(cell) and door_states[cell] != &"BREACHED_DESTROYED":
			door_states[cell] = &"OPEN"


# Mirror of open_door for the close/re-lock path (M16): closing a door must
# invalidate the wall-segment cache exactly like opening one does, or LOS,
# combat and fog keep seeing through a door that movement treats as solid.
# A BREACHED_DESTROYED door cannot be re-locked.
func close_door(cell: Vector2i, state: StringName = &"LOCKED") -> void:
	if door_cells.has(cell) and door_states.get(cell, &"") != &"BREACHED_DESTROYED":
		_wall_segments_dirty = true
		_flat_segments_cache = PackedFloat32Array()
		_packed_flags_door_sig = -1
		door_open[cell] = false
		door_states[cell] = state


func door_state(cell: Vector2i) -> StringName:
	if not door_cells.has(cell):
		return &""
	if door_states.has(cell):
		return door_states[cell]
	return &"OPEN" if bool(door_open.get(cell, false)) else &"CLOSED_UNLOCKED"


func extract_segments() -> Dictionary:
	var segs := get_wall_segments()
	var verts := {}
	for s in segs:
		verts[s[0]] = true
		verts[s[1]] = true
	return {"segments": segs, "vertices": Array(verts.keys())}


func occludes(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return true
	return is_solid(cell)


func get_wall_segments() -> Array:
	if not _wall_segments_dirty:
		return _wall_segments_cache.duplicate(false)
	var segs := []
	var w := width_cells
	var h := height_cells
	for y in range(1, h):
		var run := -1
		for x in range(w + 1):
			var edge := x < w and occludes(Vector2i(x, y - 1)) != occludes(Vector2i(x, y))
			if edge and run < 0:
				run = x
			elif not edge and run >= 0:
				segs.append([Vector2(run, y), Vector2(x, y)])
				run = -1
	for x in range(1, w):
		var run := -1
		for y in range(h + 1):
			var edge := y < h and occludes(Vector2i(x - 1, y)) != occludes(Vector2i(x, y))
			if edge and run < 0:
				run = y
			elif not edge and run >= 0:
				segs.append([Vector2(x, run), Vector2(x, y)])
				run = -1
	segs.append([Vector2(0, 0), Vector2(w, 0)])
	segs.append([Vector2(w, 0), Vector2(w, h)])
	segs.append([Vector2(w, h), Vector2(0, h)])
	segs.append([Vector2(0, h), Vector2(0, 0)])
	_wall_segments_cache = segs.duplicate(false)
	_wall_segments_dirty = false
	_flat_segments_cache = PackedFloat32Array()
	return segs


func get_flat_wall_segments() -> PackedFloat32Array:
	var segs := get_wall_segments()
	var needed := segs.size() * 4
	if _flat_segments_cache.size() != needed:
		var flat := PackedFloat32Array()
		flat.resize(needed)
		var idx := 0
		for s in segs:
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			flat[idx] = a.x
			flat[idx + 1] = a.y
			flat[idx + 2] = b.x
			flat[idx + 3] = b.y
			idx += 4
		_flat_segments_cache = flat
	return _flat_segments_cache


func get_packed_cell_flags() -> PackedByteArray:
	var door_sig := 0
	for k in door_cells.keys():
		if bool(door_open.get(k, false)):
			var c: Vector2i = k as Vector2i
			door_sig = door_sig * 131 + c.x * 31 + c.y + 1
	var sig := Vector4i(width_cells, height_cells, solid_cells.size(), door_cells.size())
	if sig == _packed_flags_sig and door_sig == _packed_flags_door_sig and _packed_flags_cache.size() == width_cells * height_cells:
		return _packed_flags_cache
	var total := maxi(0, width_cells * height_cells)
	var flags := PackedByteArray()
	flags.resize(total)
	for k in solid_cells.keys():
		var c: Vector2i = k as Vector2i
		if c.x >= 0 and c.y >= 0 and c.x < width_cells and c.y < height_cells:
			flags[c.y * width_cells + c.x] |= 1
	for k in door_cells.keys():
		var c: Vector2i = k as Vector2i
		if c.x >= 0 and c.y >= 0 and c.x < width_cells and c.y < height_cells:
			var bit := 2 | (4 if bool(door_open.get(k, false)) else 0)
			flags[c.y * width_cells + c.x] |= bit
	_packed_flags_cache = flags
	_packed_flags_sig = sig
	_packed_flags_door_sig = door_sig
	return _packed_flags_cache


static func load_from_json(path: String) -> GreyboxMap:
	return MapLoader.load_from_json(path)


static func load_from_string(text: String) -> GreyboxMap:
	return MapLoader.load_from_string(text)


static func sorted_cells(cells: Dictionary) -> Array:
	var keys := cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return keys


func slice_map(f: int) -> GreyboxMap:
	if f <= 0 or floor_slices.is_empty():
		return self
	var idx := clampi(f, 0, floor_slices.size() - 1)
	if idx == 0:
		return self
	return GreyboxMap.from_dict(floor_slices[idx])


func stairs_from_floor(f: int) -> Array:
	var out := []
	for s in stair_links:
		if int(s.get("from_floor", -1)) == f:
			out.append(s)
	return out


func stair_at(f: int, cell: Vector2i) -> Dictionary:
	for s in stair_links:
		if int(s.get("from_floor", -1)) == f:
			var fc: Array = s.get("from_cell", [])
			if fc.size() >= 2 and int(fc[0]) == cell.x and int(fc[1]) == cell.y:
				return s
	return {}


func to_slice_dict() -> Dictionary:
	var solids: Array = []
	for k in sorted_cells(solid_cells):
		solids.append([int(k.x), int(k.y)])
	var doors: Array = []
	for k in sorted_cells(door_cells):
		doors.append([int(k.x), int(k.y)])
	var opens: Array = []
	for k in sorted_cells(door_open):
		opens.append([int(k.x), int(k.y), bool(door_open[k])])
	var states: Array = []
	for k in sorted_cells(door_states):
		states.append([int(k.x), int(k.y), String(door_states[k])])
	var mats: Array = []
	for k in sorted_cells(wall_materials):
		mats.append([int(k.x), int(k.y), String(wall_materials[k])])
	return {
		"door_states": states,
		"wall_materials": mats,
		"w": width_cells,
		"h": height_cells,
		"floor_index": floor_index,
		"floor_count": floor_count,
		"tileset_theme": String(tileset_theme),
		"solids": solids,
		"door_cells": doors,
		"door_open": opens,
		"insertion_zones": insertion_zones.duplicate(true),
		"extraction_zones": extraction_zones.duplicate(true),
		"defender_zones": defender_zones.duplicate(true),
		"chokepoints": chokepoints.duplicate(true),
		"objectives": objectives.duplicate(true),
		"ai_spawns": ai_spawns.duplicate(true),
		"hostage_spawns": hostage_spawns.duplicate(true),
		"jammer_nodes": jammer_nodes.duplicate(true),
		"stair_links": stair_links.duplicate(true),
		"victory_rules": victory_rules.duplicate(true),
		"defeat_rules": defeat_rules.duplicate(true),
		"switches": switches.duplicate(true),
		"special_objects": special_objects.duplicate(true),
		"lighting": String(lighting),
	}


func to_dict() -> Dictionary:
	var d := to_slice_dict()
	d["floor_slices"] = floor_slices.duplicate(true)
	return d


static func from_dict(d: Dictionary) -> GreyboxMap:
	var m := _from_slice_dict(d)
	for slice in d.get("floor_slices", []):
		# JSON decodes grid integers as floats. Reuse the same typed decoder
		# for stored floor templates and live floors so their hashes agree.
		if slice is Dictionary:
			m.floor_slices.append(_from_slice_dict(slice).to_slice_dict())
	return m


static func _copy_metadata(value: Variant) -> Variant:
	# The authored maps and replay JSON both carry untyped numbers as doubles.
	# Match that representation for in-memory maps before hashing a snapshot.
	if value is Array:
		var items := []
		for item in value:
			items.append(_copy_metadata(item))
		return items
	if value is Dictionary:
		var fields := {}
		for key in value:
			fields[key] = _copy_metadata(value[key])
		return fields
	if value is int:
		return float(value)
	return value


static func _from_slice_dict(d: Dictionary) -> GreyboxMap:
	var m := GreyboxMap.new()
	m.width_cells = int(d.get("w", 16))
	m.height_cells = int(d.get("h", 12))
	m.floor_index = int(d.get("floor_index", 0))
	m.floor_count = int(d.get("floor_count", 1))
	m.tileset_theme = StringName(String(d.get("tileset_theme", "tactical_compound")))
	for s in d.get("solids", []):
		m.solid_cells[Vector2i(int(s[0]), int(s[1]))] = true
	for dc in d.get("door_cells", []):
		m.door_cells[Vector2i(int(dc[0]), int(dc[1]))] = true
	for os in d.get("door_open", []):
		m.door_open[Vector2i(int(os[0]), int(os[1]))] = bool(os[2])
	for st in d.get("door_states", []):
		m.door_states[Vector2i(int(st[0]), int(st[1]))] = StringName(String(st[2]))
	for mt in d.get("wall_materials", []):
		m.wall_materials[Vector2i(int(mt[0]), int(mt[1]))] = StringName(String(mt[2]))
	m.insertion_zones = _copy_metadata(d.get("insertion_zones", []))
	m.extraction_zones = _copy_metadata(d.get("extraction_zones", []))
	m.defender_zones = _copy_metadata(d.get("defender_zones", []))
	m.chokepoints = _copy_metadata(d.get("chokepoints", []))
	m.objectives = _copy_metadata(d.get("objectives", []))
	m.ai_spawns = _copy_metadata(d.get("ai_spawns", []))
	m.hostage_spawns = _copy_metadata(d.get("hostage_spawns", []))
	m.jammer_nodes = _copy_metadata(d.get("jammer_nodes", []))
	for link in d.get("stair_links", []):
		if not link is Dictionary:
			continue
		var stair: Dictionary = link.duplicate(true)
		for key in ["from_floor", "to_floor"]:
			if stair.has(key):
				stair[key] = int(stair[key])
		for key in ["from_cell", "to_cell"]:
			var cell: Variant = stair.get(key)
			if cell is Array and cell.size() == 2:
				stair[key] = [int(cell[0]), int(cell[1])]
		m.stair_links.append(stair)
	m.victory_rules = _copy_metadata(d.get("victory_rules", []))
	m.defeat_rules = _copy_metadata(d.get("defeat_rules", []))
	m.switches = _copy_metadata(d.get("switches", []))
	m.special_objects = _copy_metadata(d.get("special_objects", []))
	m.lighting = StringName(String(d.get("lighting", "DAY")))
	return m
