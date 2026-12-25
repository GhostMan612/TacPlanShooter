# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name Drone3DLayer
extends Node3D


const CELL_UNITS: float = 1.5
const FLOOR_RISE: float = 3.2
var _nodes: Dictionary = {}
var _parts: Dictionary = {}
var _box: BoxMesh = null
# PF-D: 2 shared body materials, one per drone kind variant (was a new
# StandardMaterial3D per spawned drone). SimDrone.Class has three kinds
# (GROUND_RECON, MICRO_UAV, UTILITY); the old code rendered two looks —
# MICRO_UAV vs everything else — preserved exactly.
var _mat_micro: StandardMaterial3D = null
var _mat_ground: StandardMaterial3D = null


func _ready() -> void:
	_box = BoxMesh.new()
	_mat_micro = StandardMaterial3D.new()
	_mat_micro.albedo_color = Color(0.25, 0.35, 0.45)
	_mat_micro.metallic = 0.4
	_mat_ground = StandardMaterial3D.new()
	_mat_ground.albedo_color = Color(0.18, 0.24, 0.30)
	_mat_ground.metallic = 0.4


func sync(w: SimWorld, floor: int, faction: int = 0) -> void:
	if w == null:
		return
	var seen := {}
	for d in w.drones:
		var owner := w._find_operative_by_id(d.owner_op)
		if floor != 0 or owner == null or owner.faction_id != faction:
			continue
		seen[d.id] = true
		if not _nodes.has(d.id):
			_spawn(d)
		var n: Node3D = _nodes[d.id]
		n.visible = true
		var bob := sin(Time.get_ticks_msec() * 0.004 + float(d.id)) * 0.12
		var base := Vector3(d.pos.x * CELL_UNITS, float(floor) * FLOOR_RISE, d.pos.y * CELL_UNITS)
		if d.kind == int(SimDrone.Class.MICRO_UAV):
			n.position = base + Vector3(0.0, 2.0 + bob, 0.0)
		else:
			n.position = base + Vector3(0.0, 0.25, 0.0)
		var parts: Dictionary = _parts.get(d.id, {})
		var body := parts.get("body") as MeshInstance3D
		if body != null:
			body.visible = not d.destroyed
		var light := parts.get("optic") as OmniLight3D
		if light != null:
			light.visible = not d.destroyed and d.battery > 0
			light.light_energy = clampf(float(d.signal_strength) / 100.0, 0.1, 1.0) * 2.0
	for id in _nodes.keys():
		if not seen.has(id):
			(_nodes[id] as Node3D).visible = false


func _spawn(d: SimDrone) -> void:
	var root := Node3D.new()
	root.name = "Drone%d" % d.id
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _box
	body.material_override = _mat_micro if d.kind == int(SimDrone.Class.MICRO_UAV) else _mat_ground
	body.scale = Vector3(0.9, 0.22, 0.9) if d.kind == int(SimDrone.Class.MICRO_UAV) else Vector3(1.0, 0.4, 1.2)
	root.add_child(body)
	var optic := OmniLight3D.new()
	optic.name = "Optic"
	optic.light_color = Color(0.2, 0.95, 1.0)
	optic.omni_range = 5.0
	optic.light_energy = 2.0
	root.add_child(optic)
	add_child(root)
	_nodes[d.id] = root
	_parts[d.id] = {"body": body, "optic": optic}
