# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SpecialObjectSystem
extends RefCounted


const KIND_BOMB := &"bomb"
const KIND_COMPUTER := &"computer"
const KIND_SECURITY := &"security"
const DEFAULT_REQUIRED_TICKS := 90
const INTERACT_RANGE_CELLS := 1.15


var objects: Dictionary = {}
var security_disabled: bool = false


static func key_of(floor_idx: int, cell: Vector2i) -> String:
	return "%d:%d,%d" % [floor_idx, cell.x, cell.y]


func clear() -> void:
	objects.clear()
	security_disabled = false


func register_object(
	id: StringName,
	floor_idx: int,
	cell: Vector2i,
	kind: StringName = KIND_COMPUTER,
	required_ticks: int = DEFAULT_REQUIRED_TICKS,
	fuse_ticks: int = 0,
	min_difficulty: int = 0,
	linked_doors: Array[Vector2i] = [],
	alt_part: StringName = &"",
	die_part: StringName = &""
) -> void:
	var k := key_of(floor_idx, cell)
	var req := maxi(1, required_ticks)
	var fuse := maxi(0, fuse_ticks)
	var links: Array[Vector2i] = []
	for lc in linked_doors:
		links.append(lc)
	# Tile as 4 parts (OpenXcom, ideas-only): the object lives in the
	# tile's OBJECT slot. Completing it swaps the part to its alt state;
	# detonating it swaps to its die state (rubble). Defaults are derived
	# from the kind; callers may override per object.
	var kind_name := kind if kind != &"" else KIND_COMPUTER
	var alt := alt_part
	if alt == &"":
		if kind_name == KIND_BOMB:
			alt = &"bomb_defused"
		else:
			alt = StringName(String(kind_name) + "_off")
	var die := die_part if die_part != &"" else TilePart.ID_RUBBLE
	objects[k] = {
		"id": id if id != &"" else StringName("so_%d_%d_%d" % [floor_idx, cell.x, cell.y]),
		"floor": floor_idx,
		"cell": cell,
		"kind": kind_name,
		"required_ticks": req,
		"required_units": req * 100,
		"progress_units": 0,
		"progress_ticks": 0,
		"fuse_ticks": fuse,
		"fuse_left": fuse,
		"min_difficulty": clampi(min_difficulty, 0, 2),
		"completed": false,
		"detonated": false,
		"linked_doors": links,
		"alt_part": alt,
		"die_part": die,
	}


func load_from_map(map: GreyboxMap, floor_idx: int = 0, difficulty: int = 1) -> void:
	if map == null:
		return
	var diff := clampi(difficulty, 0, 2)
	for raw in map.special_objects:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var min_diff := clampi(int(entry.get("min_difficulty", 0)), 0, 2)
		if min_diff > diff:
			continue
		var sc: Vector2i = CpuCommander._cell_from_entry(entry)
		if not map.in_bounds(sc):
			continue
		var links: Array[Vector2i] = []
		for lc in entry.get("linked_doors", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		register_object(
			StringName(String(entry.get("id", ""))),
			int(entry.get("floor", floor_idx)),
			sc,
			StringName(String(entry.get("kind", "computer")).to_lower()),
			int(entry.get("required_ticks", DEFAULT_REQUIRED_TICKS)),
			int(entry.get("fuse_ticks", 0)),
			min_diff,
			links,
			StringName(String(entry.get("alt_part", ""))),
			StringName(String(entry.get("die_part", "")))
		)


static func skill_rate_units(op: SimOperative, kind: StringName) -> int:
	if op == null:
		return 100
	var stat := 50
	if kind == KIND_BOMB:
		stat = int(op.skills.get(&"demolitions", 50))
	else:
		if op.skills.has(&"electronics"):
			stat = int(op.skills[&"electronics"])
		else:
			stat = int(op.skills.get(&"stealth", 50))
	return clampi(100 + (stat - 50) * 2, 60, 200)


func step(world: SimWorld) -> void:
	if world == null or objects.is_empty():
		return
	var keys: Array = objects.keys()
	keys.sort()
	var segs_by_floor: Dictionary = {}
	for k in keys:
		var entry: Dictionary = objects[k]
		if bool(entry.get("completed", false)) or bool(entry.get("detonated", false)):
			continue
		var fl := int(entry["floor"])
		var cell := entry["cell"] as Vector2i
		var center := Vector2(cell) + Vector2(0.5, 0.5)
		var kind := entry["kind"] as StringName
		var best_op: SimOperative = null
		var best_rate := 0
		for op in world.operatives:
			if op.faction_id != 0 or not op.is_alive() or op.floor_idx != fl:
				continue
			var dist := op.pos.distance_to(center)
			if dist > INTERACT_RANGE_CELLS:
				continue
			if dist > 0.6:
				if not segs_by_floor.has(fl):
					segs_by_floor[fl] = world.map_on_floor(fl).get_wall_segments()
				if not CombatSystem.line_clear(op.pos, center, segs_by_floor[fl]):
					continue
			var rate := skill_rate_units(op, kind)
			if best_op == null or rate > best_rate or (rate == best_rate and op.id < best_op.id):
				best_op = op
				best_rate = rate
		if best_op != null:
			var req_ticks := int(entry["required_ticks"])
			var req_units := int(entry["required_units"])
			var next_units := int(entry["progress_units"]) + best_rate
			entry["progress_units"] = mini(next_units, req_units)
			entry["progress_ticks"] = mini(req_ticks, int(entry["progress_units"] / 100))
			if int(entry["progress_units"]) >= req_units:
				entry["completed"] = true
				entry["progress_ticks"] = req_ticks
				world.journal.append({
					"t": world.tick,
					"ev": &"special_object_complete",
					"id": String(entry["id"]),
					"kind": String(kind),
					"op": best_op.id,
					"cx": cell.x,
					"cy": cell.y,
					"floor": fl,
				})
				# Tile as 4 parts: completing the object swaps its OBJECT
				# part to the alt state (e.g. computer -> computer_off).
				world.swap_tile_part(fl, cell, TilePart.Part.OBJECT, StringName(String(entry.get("alt_part", ""))))
				if kind == KIND_SECURITY:
					_apply_security_disable(world, entry, fl)
		if not bool(entry["completed"]) and int(entry["fuse_ticks"]) > 0:
			var next_fuse := int(entry["fuse_left"]) - 1
			entry["fuse_left"] = maxi(0, next_fuse)
			if next_fuse <= 0:
				entry["detonated"] = true
				world.journal.append({
					"t": world.tick,
					"ev": &"bomb_detonated",
					"id": String(entry["id"]),
					"cx": cell.x,
					"cy": cell.y,
					"floor": fl,
				})
				# Tile as 4 parts: detonation swaps the OBJECT part to its
				# die state (rubble).
				world.swap_tile_part(fl, cell, TilePart.Part.OBJECT, StringName(String(entry.get("die_part", "rubble"))))
		objects[k] = entry


func _apply_security_disable(world: SimWorld, entry: Dictionary, floor_idx: int) -> void:
	security_disabled = true
	var fmap := world.map_on_floor(floor_idx)
	for raw_cell in entry.get("linked_doors", []):
		var dc := raw_cell as Vector2i
		if fmap != null and fmap.door_cells.has(dc):
			fmap.open_door(dc)
			if floor_idx == 0 and world.door_system != null:
				world.door_system.open(dc)
	var ids: Array = world.ai.enemies.keys()
	ids.sort()
	for eid in ids:
		if not world.ai.blackboard.has_threat(int(eid)):
			world.ai.blackboard.set_alert(int(eid), int(ThreatBlackboard.Alert.UNAWARE))


func has_object(floor_idx: int, cell: Vector2i) -> bool:
	return objects.has(key_of(floor_idx, cell))


# Current OBJECT-part id of the object at (floor, cell): its base id,
# its alt id once completed, its die id once detonated.
func object_part_id(floor_idx: int, cell: Vector2i) -> StringName:
	var entry := get_object(floor_idx, cell)
	if entry.is_empty():
		return &""
	if bool(entry.get("detonated", false)):
		return StringName(String(entry.get("die_part", "rubble")))
	if bool(entry.get("completed", false)):
		return StringName(String(entry.get("alt_part", "")))
	return StringName(String(entry.get("id", "")))


# The OBJECT TilePart for the object at (floor, cell), with alt/die
# cross-references. Null when no object is registered there. SimWorld
# overlays this onto the tile's parts at load time.
func tile_part_for(floor_idx: int, cell: Vector2i) -> TilePart:
	var entry := get_object(floor_idx, cell)
	if entry.is_empty():
		return null
	return TilePart.new(
		object_part_id(floor_idx, cell),
		TilePart.Part.OBJECT,
		{"is_special_object": true, "kind": String(entry.get("kind", "")), "blocks_move": false, "blocks_los": false},
		StringName(String(entry.get("alt_part", ""))),
		StringName(String(entry.get("die_part", "rubble")))
	)


func get_object(floor_idx: int, cell: Vector2i) -> Dictionary:
	var k := key_of(floor_idx, cell)
	if not objects.has(k):
		return {}
	return (objects[k] as Dictionary).duplicate(true)


func any_detonated() -> bool:
	for e in objects.values():
		if bool((e as Dictionary).get("detonated", false)):
			return true
	return false


func incomplete_count() -> int:
	var left := 0
	for e in objects.values():
		if not bool((e as Dictionary).get("completed", false)):
			left += 1
	return left


func completed_count() -> int:
	var done := 0
	for e in objects.values():
		if bool((e as Dictionary).get("completed", false)):
			done += 1
	return done


func is_empty_state() -> bool:
	return objects.is_empty() and not security_disabled


func to_dict() -> Dictionary:
	var keys: Array = objects.keys()
	keys.sort()
	var arr: Array = []
	for k in keys:
		var e: Dictionary = objects[k]
		var c := e["cell"] as Vector2i
		var links_arr: Array = []
		for lc in e.get("linked_doors", []):
			var lcv := lc as Vector2i
			links_arr.append([lcv.x, lcv.y])
		arr.append({
			"id": String(e["id"]),
			"floor": int(e["floor"]),
			"cx": c.x,
			"cy": c.y,
			"kind": String(e["kind"]),
			"required_ticks": int(e["required_ticks"]),
			"progress_units": int(e["progress_units"]),
			"progress_ticks": int(e["progress_ticks"]),
			"fuse_ticks": int(e["fuse_ticks"]),
			"fuse_left": int(e["fuse_left"]),
			"min_difficulty": int(e["min_difficulty"]),
			"completed": bool(e["completed"]),
			"detonated": bool(e["detonated"]),
			"linked_doors": links_arr,
			"alt_part": String(e.get("alt_part", "")),
			"die_part": String(e.get("die_part", "rubble")),
		})
	return {
		"security_disabled": security_disabled,
		"objects": arr,
	}


static func from_dict(d: Dictionary) -> SpecialObjectSystem:
	var sys := SpecialObjectSystem.new()
	sys.security_disabled = bool(d.get("security_disabled", false))
	for raw in d.get("objects", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw
		var links: Array[Vector2i] = []
		for lc in e.get("linked_doors", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		var fl := int(e.get("floor", 0))
		var cell := Vector2i(int(e.get("cx", 0)), int(e.get("cy", 0)))
		sys.register_object(
			StringName(String(e.get("id", ""))),
			fl,
			cell,
			StringName(String(e.get("kind", "computer"))),
			int(e.get("required_ticks", DEFAULT_REQUIRED_TICKS)),
			int(e.get("fuse_ticks", 0)),
			int(e.get("min_difficulty", 0)),
			links,
			StringName(String(e.get("alt_part", ""))),
			StringName(String(e.get("die_part", "")))
		)
		var k := key_of(fl, cell)
		var stored: Dictionary = sys.objects[k]
		stored["progress_units"] = int(e.get("progress_units", 0))
		stored["progress_ticks"] = int(e.get("progress_ticks", 0))
		stored["fuse_left"] = int(e.get("fuse_left", int(stored["fuse_ticks"])))
		stored["completed"] = bool(e.get("completed", false))
		stored["detonated"] = bool(e.get("detonated", false))
		sys.objects[k] = stored
	return sys
