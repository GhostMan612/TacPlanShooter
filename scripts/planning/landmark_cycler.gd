# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name LandmarkCycler
extends RefCounted


static func collect_landmarks(map: GreyboxMap, difficulty: int = 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if map == null:
		return out
	var seen: Dictionary = {}
	var diff := clampi(difficulty, 0, 2)
	var floors := maxi(1, map.floor_count)
	for fl in range(floors):
		var fm: GreyboxMap = map if fl == 0 else map.slice_map(fl)
		if fm == null:
			continue
		for z in fm.insertion_zones:
			var cell := _first_zone_cell(fm, z)
			if cell != Vector2i(-1, -1):
				_append_unique(out, seen, &"insertion", "INSERTION", fl, cell)
		for obj in fm.objectives:
			var oc := CpuCommander._cell_from_entry(obj)
			if fm.in_bounds(oc):
				var label := "OBJECTIVE"
				if obj is Dictionary and String(obj.get("kind", "")) != "":
					label = String(obj["kind"]).replace("_", " ").to_upper()
				_append_unique(out, seen, &"objective", label, fl, oc)
		for so in fm.special_objects:
			if typeof(so) != TYPE_DICTIONARY:
				continue
			if int((so as Dictionary).get("min_difficulty", 0)) > diff:
				continue
			var sc := CpuCommander._cell_from_entry(so)
			if fm.in_bounds(sc):
				var skind := String((so as Dictionary).get("kind", "OBJECT")).to_upper()
				_append_unique(out, seen, &"special_object", "SPECIAL " + skind, fl, sc)
		for sw in fm.switches:
			var swc := CpuCommander._cell_from_entry(sw)
			if fm.in_bounds(swc):
				var sw_kind := String((sw as Dictionary).get("kind", "PANEL")).replace("_", " ").to_upper() if sw is Dictionary else "PANEL"
				_append_unique(out, seen, &"switch", "SWITCH " + sw_kind, fl, swc)
		for cp in fm.chokepoints:
			var cpc := CpuCommander._cell_from_entry(cp)
			if fm.in_bounds(cpc):
				_append_unique(out, seen, &"chokepoint", "CHOKEPOINT", fl, cpc)
		for ez in fm.extraction_zones:
			var ec := _first_zone_cell(fm, ez)
			if ec != Vector2i(-1, -1):
				_append_unique(out, seen, &"extraction", "EXTRACTION", fl, ec)
	return out


static func _first_zone_cell(fm: GreyboxMap, zone: Variant) -> Vector2i:
	if zone is Dictionary:
		for raw in (zone as Dictionary).get("cells", []):
			var c := CpuCommander._cell_from_entry(raw)
			if fm.in_bounds(c) and not fm.is_solid(c):
				return c
	var fallback := CpuCommander._cell_from_entry(zone)
	if fm.in_bounds(fallback) and not fm.is_solid(fallback):
		return fallback
	return Vector2i(-1, -1)


static func _append_unique(
	out: Array[Dictionary],
	seen: Dictionary,
	kind: StringName,
	label: String,
	floor_idx: int,
	cell: Vector2i
) -> void:
	var key := "%d:%d,%d" % [floor_idx, cell.x, cell.y]
	if seen.has(key):
		return
	seen[key] = true
	out.append({
		"kind": kind,
		"label": label,
		"floor": floor_idx,
		"cell": cell,
	})
