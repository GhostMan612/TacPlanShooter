# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SwitchSystem
extends RefCounted


const KIND_MAG_LOCK := &"mag_lock"
const KIND_POWER_GRID := &"power_grid"
const KIND_ALARM_CUT := &"alarm_cut"
const KIND_LASER_GATE := &"laser_gate"

var switches: Dictionary = {}


static func key_of(floor_idx: int, cell: Vector2i) -> String:
	return "%d:%d,%d" % [floor_idx, cell.x, cell.y]


func clear() -> void:
	switches.clear()


func register_switch(
	id: StringName,
	floor_idx: int,
	cell: Vector2i,
	kind: StringName = KIND_MAG_LOCK,
	linked_cells: Array[Vector2i] = [],
	active: bool = false
) -> void:
	var k := key_of(floor_idx, cell)
	var links: Array[Vector2i] = []
	for lc in linked_cells:
		links.append(lc)
	switches[k] = {
		"id": id if id != &"" else StringName("sw_%d_%d_%d" % [floor_idx, cell.x, cell.y]),
		"floor": floor_idx,
		"cell": cell,
		"kind": kind if kind != &"" else KIND_MAG_LOCK,
		"active": active,
		"linked": links,
	}


func load_from_map(map: GreyboxMap, floor_idx: int = 0) -> void:
	if map == null:
		return
	for raw in map.switches:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var sc: Vector2i = CpuCommander._cell_from_entry(entry)
		if not map.in_bounds(sc):
			continue
		var links: Array[Vector2i] = []
		for lc in entry.get("linked_doors", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		register_switch(
			StringName(String(entry.get("id", ""))),
			int(entry.get("floor", floor_idx)),
			sc,
			StringName(String(entry.get("kind", "mag_lock"))),
			links,
			bool(entry.get("active", false))
		)


func has_switch(floor_idx: int, cell: Vector2i) -> bool:
	return switches.has(key_of(floor_idx, cell))


func get_switch(floor_idx: int, cell: Vector2i) -> Dictionary:
	var k := key_of(floor_idx, cell)
	if not switches.has(k):
		return {}
	return (switches[k] as Dictionary).duplicate(true)


func toggle_at(floor_idx: int, cell: Vector2i, map: GreyboxMap, doors: DoorSystem) -> Dictionary:
	var k := key_of(floor_idx, cell)
	if not switches.has(k):
		return {"changed": false}
	var entry: Dictionary = switches[k]
	var next_active := not bool(entry.get("active", false))
	entry["active"] = next_active
	switches[k] = entry
	var toggled_doors: Array[Vector2i] = []
	var links: Array = entry.get("linked", [])
	for raw_cell in links:
		var dc := raw_cell as Vector2i
		if map != null and map.door_cells.has(dc):
			if next_active:
				map.open_door(dc)
				if doors != null:
					doors.open(dc)
			else:
				# M16: close via GreyboxMap.close_door so the wall-segment
				# cache is invalidated (the old direct writes left LOS,
				# combat and fog seeing through the re-locked door).
				map.close_door(dc)
				if doors != null:
					doors.doors[dc] = {"state": int(DoorSystem.State.LOCKED), "lock_level": 1}
			toggled_doors.append(dc)
	return {
		"changed": true,
		"id": String(entry["id"]),
		"kind": String(entry["kind"]),
		"active": next_active,
		"floor": floor_idx,
		"cx": cell.x,
		"cy": cell.y,
		"doors_count": toggled_doors.size(),
	}


func to_array() -> Array:
	var keys: Array = switches.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		var e: Dictionary = switches[k]
		var c := e["cell"] as Vector2i
		var links_arr: Array = []
		for lc in e.get("linked", []):
			var lcv := lc as Vector2i
			links_arr.append([lcv.x, lcv.y])
		out.append({
			"id": String(e["id"]),
			"floor": int(e["floor"]),
			"cx": c.x,
			"cy": c.y,
			"kind": String(e["kind"]),
			"active": bool(e["active"]),
			"linked": links_arr,
		})
	return out


static func from_array(arr: Array) -> SwitchSystem:
	var sys := SwitchSystem.new()
	for raw in arr:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw
		var links: Array[Vector2i] = []
		for lc in e.get("linked", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		sys.register_switch(
			StringName(String(e.get("id", ""))),
			int(e.get("floor", 0)),
			Vector2i(int(e.get("cx", 0)), int(e.get("cy", 0))),
			StringName(String(e.get("kind", "mag_lock"))),
			links,
			bool(e.get("active", false))
		)
	return sys
