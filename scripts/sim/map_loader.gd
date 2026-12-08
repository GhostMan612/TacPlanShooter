# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MapLoader
extends RefCounted


const GROUND_FLOOR := 0


static func load_from_json(path: String) -> GreyboxMap:
	var res := ResourceLoader.load(path, "JSON", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null or not (res is JSON):
		return GreyboxMap.new()
	var parsed: Variant = (res as JSON).get_data()
	if typeof(parsed) != TYPE_DICTIONARY:
		return GreyboxMap.new()
	return from_data(parsed as Dictionary)


static func load_from_string(text: String) -> GreyboxMap:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return GreyboxMap.new()
	var d: Dictionary = parsed
	return from_data(d)


static func from_data(d: Dictionary) -> GreyboxMap:
	if d.has("solids") or d.has("w"):
		return GreyboxMap.from_dict(d)
	# REA wave 2 item 16 (Door Kickers 1, IDEAS-ONLY): the scenario header.
	# Maps without it load exactly as before (scenario == {}).
	var scenario := parse_scenario(d.get("scenario", {}))
	# REA wave 2 item 16: "floors" is either the legacy int count or an
	# ordered array of per-floor specs (DK1's ordered <Storey> list). The
	# array is positional: entry i is floor i. A non-Dictionary entry falls
	# back to top-level defaults for that floor with a warning.
	var floors_v: Variant = d.get("floors", 1)
	var floor_specs: Array = []
	var count := 1
	if floors_v is Array:
		for entry in (floors_v as Array):
			if entry is Dictionary:
				floor_specs.append(entry)
			else:
				push_warning("[MapLoader] floors entry is not a Dictionary; using top-level defaults for that floor")
				floor_specs.append({})
		count = maxi(1, floor_specs.size())
	else:
		count = maxi(1, int(floors_v))
	var m := _build_floor(d, GROUND_FLOOR, floor_specs[0] if not floor_specs.is_empty() else {})
	m.scenario = scenario
	m.floor_count = count
	var slices: Array[GreyboxMap] = [m]
	for fl in range(1, count):
		var fm := _build_floor(d, fl, floor_specs[fl] if fl < floor_specs.size() else {})
		fm.floor_count = count
		slices.append(fm)
	var links := _normalize_stairs(d.get("stair_links", []), slices)
	m.stair_links = links
	if count > 1 or not links.is_empty():
		m.floor_slices.clear()
		for fl in range(slices.size()):
			slices[fl].stair_links = links.duplicate(true)
			m.floor_slices.append(slices[fl].to_slice_dict())
	return m


static func _build_floor(d: Dictionary, floor_idx: int, floor_spec: Dictionary = {}) -> GreyboxMap:
	var m := GreyboxMap.new()
	m.floor_index = floor_idx
	# REA wave 2 item 16: a per-floor spec overrides only the scalar map
	# properties (theme / lighting / size). Walls, doors and zones still
	# come from the top-level lists, filtered by their "floor" key.
	if floor_spec.has("floor") and int(floor_spec.get("floor", floor_idx)) != floor_idx:
		push_warning("[MapLoader] floors array is positional; entry %d declares floor %d, using position" % [floor_idx, int(floor_spec.get("floor", floor_idx))])
	m.tileset_theme = StringName(String(floor_spec.get("tileset_theme", d.get("tileset_theme", "tactical_compound"))))
	m.lighting = StringName(String(floor_spec.get("lighting", d.get("lighting", "DAY"))))
	m.width_cells = int(floor_spec.get("width_cells", d.get("width_cells", 16)))
	m.height_cells = int(floor_spec.get("height_cells", d.get("height_cells", 12)))
	if floor_idx > 0:
		for x in range(m.width_cells):
			m.solid_cells[Vector2i(x, 0)] = true
			m.solid_cells[Vector2i(x, m.height_cells - 1)] = true
		for y in range(m.height_cells):
			m.solid_cells[Vector2i(0, y)] = true
			m.solid_cells[Vector2i(m.width_cells - 1, y)] = true
	for w in d.get("walls", []):
		if not on_floor(w, floor_idx):
			continue
		var mat := StringName(String(w.get("material", "CONCRETE")))
		for c in wall_cells(_snap(w["a"]), _snap(w["b"]), m.width_cells, m.height_cells):
			m.solid_cells[c] = true
			m.wall_materials[c] = mat
	for door in d.get("doors", []):
		if not on_floor(door, floor_idx):
			continue
		var c := _snap(door["cell"])
		var state := StringName(String(door.get("state", "CLOSED_UNLOCKED")))
		m.door_cells[c] = true
		m.door_open[c] = state == &"OPEN" or state == &"BREACHED_DESTROYED"
		m.door_states[c] = state
	m.insertion_zones = floor_filter(d.get("insertion_zones", []), floor_idx)
	m.extraction_zones = floor_filter(d.get("extraction_zones", []), floor_idx)
	m.defender_zones = floor_filter(d.get("defender_zones", []), floor_idx)
	m.chokepoints = floor_filter(d.get("chokepoints", []), floor_idx)
	m.objectives = floor_filter(d.get("objectives", []), floor_idx)
	m.ai_spawns = floor_filter(d.get("ai_spawns", []), floor_idx)
	m.hostage_spawns = floor_filter(d.get("hostage_spawns", []), floor_idx)
	m.jammer_nodes = floor_filter(d.get("jammer_nodes", []), floor_idx)
	m.switches = floor_filter(d.get("switches", []), floor_idx)
	m.special_objects = floor_filter(d.get("special_objects", []), floor_idx)
	if floor_idx > 0:
		for lst in [m.objectives, m.ai_spawns, m.hostage_spawns, m.special_objects]:
			for e in lst:
				if e is Dictionary and e.has("cell"):
					_carve_walkable(m, _snap(e["cell"]))
		for zlst in [m.insertion_zones, m.extraction_zones, m.defender_zones]:
			for z in zlst:
				for raw_c in z.get("cells", []):
					_carve_walkable(m, _snap(raw_c))
		for s in d.get("stair_links", []):
			if int(s.get("from_floor", -1)) == floor_idx and s.has("from_cell"):
				_carve_walkable(m, _snap(s["from_cell"]))
			if int(s.get("to_floor", -1)) == floor_idx and s.has("to_cell"):
				_carve_walkable(m, _snap(s["to_cell"]))
	return m


static func _carve_walkable(m: GreyboxMap, c: Vector2i) -> void:
	if m.in_bounds(c) and not m.door_cells.has(c):
		m.solid_cells.erase(c)


static func _normalize_stairs(raw_links: Array, slices: Array[GreyboxMap]) -> Array:
	var out := []
	var seen := {}
	for raw in raw_links:
		if not (raw is Dictionary):
			continue
		var ff := int(raw.get("from_floor", 0))
		var tf := int(raw.get("to_floor", 0))
		if ff < 0 or ff >= slices.size() or tf < 0 or tf >= slices.size() or ff == tf:
			continue
		var fc := _snap_walkable(slices[ff], _snap(raw.get("from_cell", [0, 0])))
		var tc := _snap_walkable(slices[tf], _snap(raw.get("to_cell", [0, 0])))
		var fwd_key := "%d:%d,%d->%d:%d,%d" % [ff, fc.x, fc.y, tf, tc.x, tc.y]
		if not seen.has(fwd_key):
			seen[fwd_key] = true
			out.append({"from_floor": ff, "from_cell": [fc.x, fc.y], "to_floor": tf, "to_cell": [tc.x, tc.y]})
	for idx in range(out.size()):
		var link: Dictionary = out[idx]
		var ff := int(link["to_floor"])
		var tf := int(link["from_floor"])
		var fc: Array = link["to_cell"]
		var tc: Array = link["from_cell"]
		var rev_key := "%d:%d,%d->%d:%d,%d" % [ff, int(fc[0]), int(fc[1]), tf, int(tc[0]), int(tc[1])]
		if not seen.has(rev_key):
			seen[rev_key] = true
			out.append({"from_floor": ff, "from_cell": [int(fc[0]), int(fc[1])], "to_floor": tf, "to_cell": [int(tc[0]), int(tc[1])]})
	return out


static func _snap_walkable(m: GreyboxMap, c: Vector2i) -> Vector2i:
	var clamped := Vector2i(clampi(c.x, 0, m.width_cells - 1), clampi(c.y, 0, m.height_cells - 1))
	if not m.is_solid(clamped) or m.door_cells.has(clamped):
		return clamped
	for d in GridPathfinder.ORTHO:
		var nb: Vector2i = clamped + d
		if m.in_bounds(nb) and (not m.is_solid(nb) or m.door_cells.has(nb)):
			return nb
	return clamped


static func on_floor(entry: Variant, floor_index: int) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return floor_index == GROUND_FLOOR
	var e: Dictionary = entry
	return int(e.get("floor", GROUND_FLOOR)) == floor_index


static func floor_filter(entries: Array, floor_index: int) -> Array:
	var out := []
	for e in entries:
		if on_floor(e, floor_index):
			out.append(e)
	return out


static func wall_cells(a: Vector2i, b: Vector2i, w: int, h: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var p := a
	var steps := maxi(dx, -dy)
	for i in range(steps + 1):
		if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h:
			out.append(p)
		if p == b:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			p.x += sx
		if e2 <= dx:
			err += dx
			p.y += sy
	return out


static func _snap(p: Array) -> Vector2i:
	return Vector2i(int(float(p[0])), int(float(p[1])))


# REA wave 2 item 16 (Door Kickers 1, IDEAS-ONLY): the scenario header.
# Known keys only — id / name / type (String), counts (Dictionary),
# reference_resolve_time_seconds (number), challenges (Array). Unknown keys
# are dropped with a warning and wrong-typed values are dropped, so a
# typo'd header can never silently change a mission. Missing header -> {}.
static func parse_scenario(raw: Variant) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		if raw != null:
			push_warning("[MapLoader] scenario must be a Dictionary; ignoring")
		return out
	var d := raw as Dictionary
	for key in ["id", "name", "type"]:
		if d.has(key) and d[key] is String:
			out[key] = String(d[key])
		elif d.has(key):
			push_warning("[MapLoader] scenario.%s must be a String; ignoring" % key)
	if d.has("counts") and d["counts"] is Dictionary:
		out["counts"] = (d["counts"] as Dictionary).duplicate(true)
	elif d.has("counts"):
		push_warning("[MapLoader] scenario.counts must be a Dictionary; ignoring")
	if d.has("reference_resolve_time_seconds") and (d["reference_resolve_time_seconds"] is float or d["reference_resolve_time_seconds"] is int):
		out["reference_resolve_time_seconds"] = float(d["reference_resolve_time_seconds"])
	elif d.has("reference_resolve_time_seconds"):
		push_warning("[MapLoader] scenario.reference_resolve_time_seconds must be a number; ignoring")
	if d.has("challenges") and d["challenges"] is Array:
		out["challenges"] = (d["challenges"] as Array).duplicate(true)
	elif d.has("challenges"):
		push_warning("[MapLoader] scenario.challenges must be an Array; ignoring")
	for key in d.keys():
		if not ["id", "name", "type", "counts", "reference_resolve_time_seconds", "challenges"].has(key):
			push_warning("[MapLoader] unknown scenario key '%s'; ignoring" % String(key))
	return out


# REA wave 2 item 16: the mods rule (Door Kickers 1, IDEAS-ONLY). Mods are
# additive template folders registered in a bundle index — never edits to
# stock files. A bundle index is {"bundles": [{"id": String, "path":
# String, "templates": [String, ...]}, ...]}. This validates the index and
# returns the template folder paths; any bundle whose path resolves inside
# the stock maps folder (res://data/maps) is refused — mods may add, never
# overwrite stock. Nothing here writes to disk; registration is the rule.
# A bundle index is not a mission file: load it separately and pass the
# returned paths to whatever consumes mod templates.
static func mod_bundle_paths(bundle_index: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for bundle in bundle_index.get("bundles", []):
		if not (bundle is Dictionary):
			push_warning("[MapLoader] mod bundle entry is not a Dictionary; skipping")
			continue
		var bd := bundle as Dictionary
		var path := String(bd.get("path", ""))
		if path.is_empty():
			push_warning("[MapLoader] mod bundle '%s' has no path; skipping" % String(bd.get("id", "?")))
			continue
		if path == "res://data/maps" or path.begins_with("res://data/maps/"):
			push_error("[MapLoader] mod bundle '%s' points at stock maps (%s); mods never edit stock files" % [String(bd.get("id", "?")), path])
			continue
		for template in bd.get("templates", []):
			var tpath := path.rstrip("/") + "/" + String(template).lstrip("/")
			if not out.has(tpath):
				out.append(tpath)
	return out
