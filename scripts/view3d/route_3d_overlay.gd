# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name Route3DOverlay
extends Node3D


const CELL_UNITS: float = 1.5
const FLOOR_RISE: float = 3.2
var SQUAD_COLORS: Dictionary = {
	&"red": Color.html("#EF4444"),
	&"blue": Color.html("#3B82F6"),
	&"green": Color.html("#22C55E"),
	&"gold": Color.html("#F59E0B"),
}
const GO_COLORS: Array[Color] = [Color(1.0, 0.75, 0.1), Color(0.2, 0.9, 0.5), Color(0.2, 0.75, 1.0), Color(1.0, 0.3, 0.25)]


var routes: Dictionary = {}
var node_modes: Dictionary = {}
var waits: Dictionary = {}
var _squads: Dictionary = {}
var active_floor: int = 0
var _ribbon: MeshInstance3D = null
var _nodes: Node3D = null
var _beacons: Node3D = null
var _labels: Node3D = null
var _line_material: StandardMaterial3D = null
var _sphere: SphereMesh = null
var _box: BoxMesh = null
# PF-D: palette materials, one per colour (was a new StandardMaterial3D
# per waypoint and per beacon on every _rebuild()). Node colours come from
# SQUAD_COLORS (4) plus the Color.WHITE fallback; beacon colours from
# GO_COLORS (4) — so both palettes are bounded at 5 / 4 entries.
var _node_materials: Dictionary = {}
var _beacon_materials: Dictionary = {}


func _ready() -> void:
	_line_material = StandardMaterial3D.new()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.vertex_color_use_as_albedo = true
	_ribbon = MeshInstance3D.new()
	_ribbon.name = "RouteRibbons"
	_ribbon.mesh = ImmediateMesh.new()
	_ribbon.material_override = _line_material
	add_child(_ribbon)
	_nodes = Node3D.new()
	_nodes.name = "Waypoints"
	add_child(_nodes)
	_beacons = Node3D.new()
	_beacons.name = "GoCodeBeacons"
	add_child(_beacons)
	_labels = Node3D.new()
	_labels.name = "ModeLabels"
	add_child(_labels)
	_sphere = SphereMesh.new()
	_sphere.radius = 0.16
	_sphere.height = 0.32
	_box = BoxMesh.new()
	_ensure_palettes()


# PF-D: build the node/beacon palettes once. Called from _ready() and
# defensively from _rebuild() in case set_routes() runs before _ready().
func _ensure_palettes() -> void:
	if not _node_materials.is_empty():
		return
	for key in SQUAD_COLORS.keys():
		var col: Color = SQUAD_COLORS[key]
		_node_materials[col] = _make_palette_material(col)
	_node_materials[Color.WHITE] = _make_palette_material(Color.WHITE)
	for col in GO_COLORS:
		_beacon_materials[col] = _make_palette_material(col)


func _make_palette_material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _palette_material(col: Color, palette: Dictionary) -> StandardMaterial3D:
	if palette.has(col):
		return palette[col]
	var mat := _make_palette_material(col)
	palette[col] = mat
	return mat


func set_routes(src: Dictionary, floor: int, squads: Dictionary = {}, modes: Dictionary = {}, go_codes: Dictionary = {}) -> void:
	routes = src.duplicate(true)
	_squads = squads.duplicate()
	node_modes = modes.duplicate()
	waits = go_codes.duplicate()
	active_floor = floor
	_rebuild()


func set_node_modes(modes: Dictionary) -> void:
	node_modes = modes.duplicate(true)
	_rebuild()


func _rebuild() -> void:
	if _ribbon == null:
		return
	_ensure_palettes()
	for group in [_nodes, _beacons, _labels]:
		for child in group.get_children():
			child.hide()
			child.queue_free()
	var lines := ImmediateMesh.new()
	var added := false
	var idx := 0
	for key in routes.keys():
		var cells: Array = routes[key]
		var col: Color = SQUAD_COLORS.get(_squads.get(key, key), Color.WHITE)
		if cells.size() < 2:
			continue
		if not added:
			lines.surface_begin(Mesh.PRIMITIVE_LINES)
		var i := 0
		while i < cells.size() - 1:
			var a: Vector2i = cells[i]
			var b: Vector2i = cells[i + 1]
			lines.surface_set_color(col)
			lines.surface_add_vertex(TouchRaycaster3D.cell_center(a, active_floor) + Vector3.UP * 0.08)
			lines.surface_add_vertex(TouchRaycaster3D.cell_center(b, active_floor) + Vector3.UP * 0.08)
			added = true
			i += 1
		var last: Vector2i = cells[cells.size() - 1]
		_add_node(last, col, idx + 1)
		idx += 1
	if added:
		lines.surface_end()
	_ribbon.mesh = lines
	for cell in waits:
		var g := SimConstants.GO_CODES.find(waits[cell])
		if g >= 0:
			var p := TouchRaycaster3D.cell_center(cell, active_floor) + Vector3.UP * 0.45
			_add_beacon(p, GO_COLORS[g])
	if _labels != null:
		for cell_key in node_modes.keys():
			_add_mode_label(cell_key as Vector2i, String(node_modes[cell_key]))


func _add_mode_label(cell: Vector2i, text: String) -> void:
	var lab := Label3D.new()
	lab.text = text
	lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lab.font_size = 72
	lab.pixel_size = 0.0032
	lab.modulate = Color(1.0, 0.92, 0.55)
	lab.outline_size = 10
	lab.outline_modulate = Color(0.04, 0.04, 0.07, 0.9)
	lab.position = TouchRaycaster3D.cell_center(cell, active_floor) + Vector3.UP * 0.62
	lab.name = "Mode_%s_%d_%d" % [text, cell.x, cell.y]
	_labels.add_child(lab)


func _add_node(cell: Vector2i, col: Color, number: int) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _sphere
	m.material_override = _palette_material(col, _node_materials)
	m.position = TouchRaycaster3D.cell_center(cell, active_floor) + Vector3.UP * 0.18
	m.name = "WP%d" % number
	_nodes.add_child(m)


func _add_beacon(pos: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _box
	m.material_override = _palette_material(col, _beacon_materials)
	m.position = pos
	m.scale = Vector3(0.5, 0.9, 0.5)
	_beacons.add_child(m)
