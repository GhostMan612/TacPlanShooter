# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TilePart
extends RefCounted


# Tile as 4 parts with alt / die cross-references (OpenXcom, GPL-3.0,
# IDEAS-ONLY). Fresh reimplementation from the observed behaviour; no
# upstream code. One data shape yields doors, destructible walls, and
# scorched-earth floors with no per-tile state machine: a tile is floor /
# west wall / north wall / object, each part carries its properties plus an
# `alt` (toggled state) and a `die` (destroyed state) cross-reference, and
# changing state is a data swap of one part. Spawn/patrol waypoints live in
# a separate node list (SimWorld.tile_nodes), never baked into tiles.
# The map format is NOT rewritten: data/maps/*.json load exactly as before.
# TileParts are derived at load time from the parsed GreyboxMap (+ door
# states + special objects) and rebuilt deterministically on restore.
enum Part { FLOOR, WEST_WALL, NORTH_WALL, OBJECT }

const ID_FLOOR := &"floor"
const ID_FLOOR_SCORCHED := &"floor_scorched"
const ID_WALL := &"wall"
const ID_WALL_RUBBLE := &"wall_rubble"
const ID_DOOR_CLOSED := &"door_closed"
const ID_DOOR_OPEN := &"door_open"
const ID_DOOR_RUBBLE := &"door_rubble"
const ID_RUBBLE := &"rubble"


var part_id: StringName = &""
var part: int = Part.FLOOR
var properties: Dictionary = {}
var alt_id: StringName = &""
var die_id: StringName = &""


func _init(p_part_id: StringName = &"", p_part: int = Part.FLOOR, p_properties: Dictionary = {}, p_alt_id: StringName = &"", p_die_id: StringName = &"") -> void:
	part_id = p_part_id
	part = p_part
	properties = (p_properties as Dictionary).duplicate(true)
	alt_id = p_alt_id
	die_id = p_die_id


func is_door() -> bool:
	return bool(properties.get("is_door", false))


func blocks_move() -> bool:
	return bool(properties.get("blocks_move", false))


func blocks_los() -> bool:
	return bool(properties.get("blocks_los", false))


# Toggle to the alt state (e.g. closed door -> open door). The swapped
# part's own alt points back, so toggling again returns to this state.
func toggle_to_alt() -> TilePart:
	if alt_id == &"":
		return self
	return TilePart.new(alt_id, part, properties, part_id, die_id)


# Destroy to the die state (e.g. wall -> rubble, floor -> scorched earth).
# The die state has no further die; its alt is the original alt.
func destroy_to_die() -> TilePart:
	if die_id == &"":
		return self
	return TilePart.new(die_id, part, properties, alt_id, die_id)


func to_dict() -> Dictionary:
	return {"id": String(part_id), "part": part, "props": properties.duplicate(true), "alt": String(alt_id), "die": String(die_id)}


static func from_dict(d: Dictionary) -> TilePart:
	return TilePart.new(
		StringName(String(d.get("id", ""))),
		int(d.get("part", Part.FLOOR)),
		d.get("props", {}),
		StringName(String(d.get("alt", ""))),
		StringName(String(d.get("die", "")))
	)


# Build the 4 parts of one cell from the parsed map. Door cells carry the
# door in the OBJECT slot (closed / alt open / die rubble, from the live
# door state); solid cells carry both wall parts; every cell carries a
# floor part; a special object, when given, occupies the OBJECT slot of an
# otherwise open cell. Pure derivation — no map data is changed.
static func build_tile(m: GreyboxMap, cell: Vector2i, door_state: StringName = &"", special_part: TilePart = null) -> Dictionary:
	var parts := {}
	parts[Part.FLOOR] = TilePart.new(
		ID_FLOOR, Part.FLOOR,
		{"blocks_move": false, "blocks_los": false, "tu_cost": 4},
		&"", ID_FLOOR_SCORCHED
	)
	if m.door_cells.has(cell):
		var door_id := ID_DOOR_CLOSED
		if door_state == &"OPEN":
			door_id = ID_DOOR_OPEN
		elif door_state == &"BREACHED_DESTROYED":
			door_id = ID_DOOR_RUBBLE
		parts[Part.OBJECT] = TilePart.new(
			door_id, Part.OBJECT,
			{"is_door": true, "blocks_move": door_id == ID_DOOR_CLOSED, "blocks_los": door_id == ID_DOOR_CLOSED},
			ID_DOOR_OPEN, ID_DOOR_RUBBLE
		)
		return parts
	if m.solid_cells.has(cell):
		var wall_props := {"blocks_move": true, "blocks_los": true, "armor": 0}
		parts[Part.WEST_WALL] = TilePart.new(ID_WALL, Part.WEST_WALL, wall_props, &"", ID_WALL_RUBBLE)
		parts[Part.NORTH_WALL] = TilePart.new(ID_WALL, Part.NORTH_WALL, wall_props, &"", ID_WALL_RUBBLE)
		return parts
	if special_part != null:
		parts[Part.OBJECT] = special_part
	return parts
