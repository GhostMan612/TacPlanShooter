# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name WorldView3D
extends Node3D

const CELL_UNITS: float = 1.5
const FLOOR_RISE: float = 3.2
const WALL_HEIGHT: float = 2.6
const ACTOR_LIFT: float = 0.9

var world: SimWorld = null
var map: GreyboxMap = null
var active_floor: int = 0
var camera: TacticalCamera3D = null
var route_overlay: Route3DOverlay = null
var fog_overlay: Fog3DOverlay = null
var _fog: FogLayer
var _contacts: TacticalOverlay
var _local_faction := 0
var _sensor_marks: Dictionary[int, Label3D] = {}
var vfx: Vfx3D = null
var drone_layer: Drone3DLayer = null
var vehicle_layer: Vehicle3DLayer = null
var ecosystem: RoomEcosystem3D = null
var decals: CombatDecals3D = null
var _floor_root: Node3D = null
var _actor_root: Node3D = null
var _floor_meshes: Dictionary = {}
var _actors: Dictionary = {}
var _door_signature: String = ""
var _active: bool = false
var last_render_snapshot: PackedInt32Array = PackedInt32Array()
var _box_mesh: BoxMesh = null
var _floor_material: StandardMaterial3D = null
var _wall_material: ShaderMaterial = null
var _actor_textures: Array[Texture2D] = []
var _dir_textures: Dictionary = {}
var _lamps: Array[OmniLight3D] = []
var _sun: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var active_lighting: StringName = &"DAY"
var _preset_lamp_energy: float = 0.0
var _preset_lamp_color: Color = Color(1.0, 0.702, 0.278)
# PF-D: shared materials/meshes, created once in setup(). Previously every
# actor/prop/door allocated its own StandardMaterial3D (and often its own
# mesh) per build — 2 decal materials + 2 meshes per actor (up to ~50
# actors), one material per prop (~400 per op09 build), one BoxMesh +
# material per door per rebuild. All of these are now shared and bounded.
var _prop_material: StandardMaterial3D = null
var _ao_material: StandardMaterial3D = null
var _door_mesh: BoxMesh = null
var _door_materials: Dictionary = {}
var _shadow_material: StandardMaterial3D = null
var _shadow_mesh: PlaneMesh = null
var _ring_mesh: TorusMesh = null
var _ring_friendly_material: StandardMaterial3D = null
var _ring_hostile_material: StandardMaterial3D = null


func setup(w: SimWorld, m: GreyboxMap, floor: int, viewport: Vector2) -> void:
	world = w
	map = m
	active_floor = floor
	_floor_root = Node3D.new()
	_floor_root.name = "FloorGeometry"
	add_child(_floor_root)
	_actor_root = Node3D.new()
	_actor_root.name = "Actors"
	add_child(_actor_root)
	route_overlay = Route3DOverlay.new()
	route_overlay.name = "RouteOverlay3D"
	add_child(route_overlay)
	fog_overlay = Fog3DOverlay.new()
	fog_overlay.name = "FogOverlay3D"
	add_child(fog_overlay)
	vfx = Vfx3D.new()
	vfx.name = "Vfx3D"
	add_child(vfx)
	drone_layer = Drone3DLayer.new()
	drone_layer.name = "Drones3D"
	add_child(drone_layer)
	vehicle_layer = Vehicle3DLayer.new()
	vehicle_layer.name = "Vehicles3D"
	add_child(vehicle_layer)
	ecosystem = RoomEcosystem3D.new()
	ecosystem.name = "RoomEcosystem3D"
	add_child(ecosystem)
	decals = CombatDecals3D.new()
	decals.name = "CombatDecals3D"
	add_child(decals)
	var bus := get_node_or_null("/root/EventBus")
	if bus != null:
		if not bus.operative_damaged.is_connected(_on_op_damaged_3d):
			bus.operative_damaged.connect(_on_op_damaged_3d)
	camera = TacticalCamera3D.new()
	camera.configure_map(Vector2(map.width_cells, map.height_cells) * CELL_UNITS, floor * FLOOR_RISE)
	camera.name = "TacticalCamera3D"
	add_child(camera)
	_sun = DirectionalLight3D.new()
	_sun.name = "TacticalSun"
	_sun.light_energy = 0.8
	_sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	add_child(_sun)
	_world_env = WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.08, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.30, 0.40, 0.54)
	e.ambient_light_energy = 0.42
	_world_env.environment = e
	add_child(_world_env)
	for i in range(4):
		var lamp := OmniLight3D.new()
		lamp.name = "AmbientLamp%d" % i
		lamp.light_color = Color(1.0, 0.702, 0.278)
		lamp.light_energy = 0.0
		lamp.omni_range = 7.0
		add_child(lamp)
		_lamps.append(lamp)
	if vfx != null:
		vfx.camera = camera
	_box_mesh = BoxMesh.new()
	_floor_material = StandardMaterial3D.new()
	_floor_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_floor_material.albedo_color = Color(0.62, 0.70, 0.82)
	_floor_material.roughness = 0.9
	_floor_material.uv1_triplanar = true
	var floor_tex := ResourceLoader.load("res://assets/textures/concrete_seamless_256.png", "Texture2D") as Texture2D
	if floor_tex != null:
		_floor_material.albedo_texture = floor_tex
	var floor_normal := ResourceLoader.load("res://assets/textures/spacegrunts_25d_tileset_n.png", "Texture2D") as Texture2D
	if floor_normal != null:
		_floor_material.normal_texture = floor_normal
	# PF-D: shared greybox materials — one instance each, reused by every
	# floor/door/actor until the view is freed. Values are byte-identical
	# to the per-instance materials they replace (see _build_props,
	# _build_ao, _build_doors, _add_ground_decals).
	_prop_material = StandardMaterial3D.new()
	_prop_material.albedo_color = Color(0.28, 0.33, 0.40)
	_prop_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_ao_material = StandardMaterial3D.new()
	_ao_material.albedo_color = Color(0.02, 0.04, 0.07, 0.42)
	_ao_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_door_mesh = BoxMesh.new()
	_door_materials = _build_door_materials()
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.albedo_color = Color(0.0, 0.0, 0.0, 0.45)
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mesh = PlaneMesh.new()
	_shadow_mesh.size = Vector2(1.1, 0.7)
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.48
	_ring_mesh.outer_radius = 0.54
	_ring_friendly_material = StandardMaterial3D.new()
	_ring_friendly_material.albedo_color = Color(0.25, 0.9, 0.55, 0.85)
	_ring_friendly_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_hostile_material = StandardMaterial3D.new()
	_ring_hostile_material.albedo_color = Color(1.0, 0.35, 0.25, 0.85)
	_ring_hostile_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shader_path := "res://scripts/view3d/wall_cutaway.gdshader"
	if ResourceLoader.exists(shader_path):
		_wall_material = ShaderMaterial.new()
		_wall_material.shader = ResourceLoader.load(shader_path) as Shader
		camera.cutaway_material = _wall_material
	var paths := [
		"res://assets/sprites/op_breacher.png",
		"res://assets/sprites/op_pointman.png",
		"res://assets/sprites/op_tech.png",
		"res://assets/sprites/op_heavy.png",
		"res://assets/sprites/op_hostile_sentry.png",
	]
	for path in paths:
		if ResourceLoader.exists(path):
			var tex := ResourceLoader.load(path) as Texture2D
			if tex != null:
				_actor_textures.append(tex)
	var dir_paths := {
		&"pointman": "res://assets/sprites/8dir/op_pointman_8dir.png",
		&"breacher": "res://assets/sprites/8dir/op_breacher_8dir.png",
		&"shield": "res://assets/sprites/8dir/op_shield_8dir.png",
		&"tech": "res://assets/sprites/8dir/op_tech_8dir.png",
		&"hostile": "res://assets/sprites/8dir/hostile_sentry_8dir.png",
		&"hostage": "res://assets/sprites/8dir/hostage_8dir.png",
	}
	for key in dir_paths.keys():
		var path: String = dir_paths[key]
		if ResourceLoader.exists(path):
			var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
			if tex != null:
				_dir_textures[key] = tex
	rebuild()
	apply_lighting_preset(map.lighting if map != null else &"DAY")
	camera.on_resize(viewport)


func is_active() -> bool:
	return _active


func set_fog(f: FogLayer, contacts: TacticalOverlay = null) -> void:
	_fog = f
	_contacts = contacts
	if f != null and fog_overlay != null and map != null:
		fog_overlay.configure(f, map, active_floor)


# PF-F: the warmup surface for ShaderWarmup. Returns every live material
# the 3D view draws on its first frames (floor, cutaway walls, fog
# overlay, the shared prop / AO / door materials), deduplicated by
# identity. PF-D: prop / AO / door materials are shared members created
# once in setup(), so they are listed directly instead of being collected
# from the live _floor_root children. All three door materials are listed
# even if no door of that state exists on the current map — any state can
# appear after a door-signature rebuild.
func warmup_materials() -> Array[Material]:
	var out: Array[Material] = []
	if _floor_material != null and not out.has(_floor_material):
		out.append(_floor_material)
	if _wall_material != null and not out.has(_wall_material):
		out.append(_wall_material)
	if fog_overlay != null and fog_overlay.material != null and not out.has(fog_overlay.material):
		out.append(fog_overlay.material)
	if _prop_material != null and not out.has(_prop_material):
		out.append(_prop_material)
	if _ao_material != null and not out.has(_ao_material):
		out.append(_ao_material)
	for key in _door_materials.keys():
		var dm: Material = _door_materials[key]
		if dm != null and not out.has(dm):
			out.append(dm)
	return out


# PF-D: the three door materials, by state. DoorSystem has five states
# (OPEN, CLOSED_UNLOCKED, LOCKED, BARRICADED, BREACHED_DESTROYED) but the
# old per-door code rendered only three looks: OPEN grey-blue, destroyed
# dark + orange emission, and everything else red — preserved exactly.
static func _build_door_materials() -> Dictionary:
	var out := {}
	var open_mat := StandardMaterial3D.new()
	open_mat.albedo_color = Color(0.24, 0.30, 0.38)
	open_mat.emission_enabled = true
	open_mat.emission = open_mat.albedo_color * 0.3
	out[&"OPEN"] = open_mat
	var closed_mat := StandardMaterial3D.new()
	closed_mat.albedo_color = Color(0.55, 0.20, 0.12)
	closed_mat.emission_enabled = true
	closed_mat.emission = closed_mat.albedo_color * 0.3
	out[&"CLOSED"] = closed_mat
	var destroyed_mat := StandardMaterial3D.new()
	destroyed_mat.albedo_color = Color(0.16, 0.18, 0.21)
	destroyed_mat.emission_enabled = true
	destroyed_mat.emission = Color(0.95, 0.45, 0.10)
	destroyed_mat.emission_energy_multiplier = 0.6
	out[&"BREACHED_DESTROYED"] = destroyed_mat
	return out


func _door_material_for(state: StringName) -> StandardMaterial3D:
	if state == &"OPEN":
		return _door_materials[&"OPEN"]
	if state == &"BREACHED_DESTROYED":
		return _door_materials[&"BREACHED_DESTROYED"]
	return _door_materials[&"CLOSED"]


func update_routes(src: Dictionary) -> void:
	if route_overlay != null:
		route_overlay.set_routes(src, active_floor)


static func world_pos_to_3d(p: Vector2, floor: int) -> Vector3:
	return Vector3(p.x * CELL_UNITS, float(floor) * FLOOR_RISE + 0.6, p.y * CELL_UNITS)


func show_breach(cell: Vector2i, floor: int) -> void:
	if floor != active_floor:
		return
	var wp := TouchRaycaster3D.cell_center(cell, floor)
	if vfx != null:
		vfx.breach(wp)
	if decals != null:
		decals.stamp_breach(wp, floor)
	if camera != null:
		camera.shake(0.45)
	# PF-D (P-m11): the ad-hoc breach flash lived here — one OmniLight3D
	# per breach, outside the 4-light Vfx3D pool, timer-freed. Deleted:
	# vfx.breach() above already spawns a pooled light (energy 14.0) plus
	# ring, rubble and glow for the same event. No comment or test in the
	# repo asserts the double-flash look is intentional, so the pooled
	# flash is now the only one. If the double flash is ever wanted back,
	# extend the Vfx3D pool — do not re-add an ad-hoc light here.


func _on_op_damaged_3d(_id: int, _hp: int) -> void:
	if camera != null:
		camera.shake(0.18)


func set_active(value: bool, faction: int = 0) -> void:
	_active = value
	visible = value
	if camera != null:
		camera.set_active(value)
	if value:
		sync_from_world(world, active_floor, faction)


func on_resize(size: Vector2) -> void:
	if camera != null:
		camera.on_resize(size)


static func cell_to_world(cell: Vector2i, floor: int) -> Vector3:
	return Vector3(float(cell.x) * CELL_UNITS, float(floor) * FLOOR_RISE, float(cell.y) * CELL_UNITS)


static func actor_to_world(o: SimOperative) -> Vector3:
	return Vector3(o.pos.x * CELL_UNITS, float(o.floor_idx) * FLOOR_RISE + ACTOR_LIFT, o.pos.y * CELL_UNITS)


func set_active_floor(f: int) -> void:
	var changed := active_floor != f
	active_floor = f
	_apply_floor_visibility()
	if _fog != null:
		fog_overlay.configure(_fog, map, f)
	if changed and camera != null:
		decals.clear()
		vfx.clear(f * FLOOR_RISE)
		camera.change_floor(f * FLOOR_RISE)
		ecosystem.apply_room_culling(camera.focus_point, 42.0, active_floor)


func snap_yaw(direction: int) -> void:
	if camera != null:
		camera.snap_yaw(direction)


func twist_by(delta_deg: float) -> void:
	if camera != null:
		camera.twist_by(delta_deg)


func snap_nearest() -> void:
	if camera != null:
		camera.snap_nearest()


func cycle_pitch() -> void:
	if camera != null:
		camera.cycle_pitch()


func follow_actor(o: SimOperative) -> void:
	if camera == null or o == null:
		return
	var point := actor_to_world(o)
	if camera.follow_active:
		camera.update_follow_target(point, o.facing_deg)
	else:
		camera.enter_close_follow(point, o.facing_deg)


func release_follow() -> void:
	if camera != null and camera.follow_active:
		camera.exit_close_follow()


func release_tap_in() -> void:
	if camera != null:
		camera.release_tap_in()


func rebuild() -> void:
	if world == null or map == null or _floor_root == null:
		return
	for child in _floor_root.get_children():
		child.visible = false
		child.queue_free()
	_floor_meshes.clear()
	var count: int = maxi(1, map.floor_count)
	for f in range(count):
		var fm: GreyboxMap = world.map_on_floor(f)
		if fm == null:
			fm = map.slice_map(f)
		if fm == null:
			continue
		var group := Node3D.new()
		group.name = "Level%d" % f
		_floor_root.add_child(group)
		var plate := _build_floor(fm, f)
		var walls := _build_walls(fm, f)
		var props := _build_props(fm, f)
		group.add_child(plate)
		group.add_child(walls)
		group.add_child(props)
		var ao := _build_ao(fm, f)
		group.add_child(ao)
		_build_doors(fm, f, group)
		_build_markers(fm, f, group)
		if ecosystem != null:
			ecosystem.build(fm, f)
		_floor_meshes[f] = {"group": group, "floor": plate, "walls": walls, "ao": ao, "props": props}
	_door_signature = _signature()
	_apply_floor_visibility()
	if ecosystem != null and camera != null:
		ecosystem.apply_room_culling(camera.focus_point, 42.0, active_floor)
	if map != null:
		apply_lighting_preset(map.lighting)


func apply_lighting_preset(preset: StringName) -> Dictionary:
	var key := String(preset).strip_edges().to_upper()
	var norm := &"DAY"
	var sun_energy := 0.80
	var sun_color := Color(1.0, 0.98, 0.94)
	var ambient_color := Color(0.30, 0.40, 0.54)
	var ambient_energy := 0.42
	var bg := Color(0.05, 0.08, 0.12)
	var lamp_energy := 0.0
	var lamp_color := Color(1.0, 0.702, 0.278)
	if key == "LOW_LIGHT" or key == "LOW LIGHT" or key == "DUSK":
		norm = &"LOW_LIGHT"
		sun_energy = 0.46
		sun_color = Color(0.92, 0.78, 0.62)
		ambient_color = Color(0.20, 0.24, 0.38)
		ambient_energy = 0.30
		bg = Color(0.03, 0.05, 0.09)
		lamp_energy = 0.65
		lamp_color = Color(1.0, 0.68, 0.28)
	elif key == "NIGHT" or key == "DARK":
		norm = &"NIGHT"
		sun_energy = 0.22
		sun_color = Color(0.55, 0.72, 0.95)
		ambient_color = Color(0.10, 0.20, 0.32)
		ambient_energy = 0.24
		bg = Color(0.02, 0.03, 0.06)
		lamp_energy = 0.90
		lamp_color = Color(0.45, 0.88, 0.95)
	elif key == "ALERT" or key == "EMERGENCY" or key == "EMERGENCY_RED":
		norm = &"ALERT"
		sun_energy = 0.30
		sun_color = Color(1.0, 0.38, 0.32)
		ambient_color = Color(0.34, 0.10, 0.12)
		ambient_energy = 0.28
		bg = Color(0.07, 0.02, 0.03)
		lamp_energy = 1.15
		lamp_color = Color(1.0, 0.22, 0.18)
	active_lighting = norm
	_preset_lamp_energy = lamp_energy
	_preset_lamp_color = lamp_color
	if _sun != null:
		_sun.light_energy = sun_energy
		_sun.light_color = sun_color
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.background_color = bg
		_world_env.environment.ambient_light_color = ambient_color
		_world_env.environment.ambient_light_energy = ambient_energy
	if not _lamps.is_empty():
		var spots: Array[Vector2i] = []
		if map != null:
			var fm: GreyboxMap = world.map_on_floor(active_floor) if world != null else map
			if fm != null:
				for so in fm.special_objects:
					var sc := CpuCommander._cell_from_entry(so)
					if fm.in_bounds(sc):
						spots.append(sc)
				for obj in fm.objectives:
					var oc := CpuCommander._cell_from_entry(obj)
					if fm.in_bounds(oc):
						spots.append(oc)
				if spots.is_empty():
					spots.append(Vector2i(fm.width_cells / 4, fm.height_cells / 4))
					spots.append(Vector2i(fm.width_cells * 3 / 4, fm.height_cells / 4))
					spots.append(Vector2i(fm.width_cells / 4, fm.height_cells * 3 / 4))
					spots.append(Vector2i(fm.width_cells * 3 / 4, fm.height_cells * 3 / 4))
		for i in range(_lamps.size()):
			var lamp := _lamps[i]
			lamp.light_color = lamp_color
			lamp.light_energy = lamp_energy if i < spots.size() else 0.0
			if i < spots.size():
				lamp.position = TouchRaycaster3D.cell_center(spots[i], active_floor) + Vector3(0.0, 2.1, 0.0)
	return {
		"preset": active_lighting,
		"sun_energy": sun_energy,
		"ambient_energy": ambient_energy,
		"lamp_energy": lamp_energy,
	}


static func cell_transform(cell: Vector2i, floor: int, height: float, size: Vector3) -> Transform3D:
	# Scaling a translated transform scales its origin too, separating the
	# floor, walls and props from the cells used for routes and raycasts.
	return Transform3D(Basis.from_scale(size), TouchRaycaster3D.cell_center(cell, floor) + Vector3.UP * height)


func _build_floor(fm: GreyboxMap, floor: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.mesh = _box_mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var cells: Array[Vector2i] = []
	for y in range(fm.height_cells):
		for x in range(fm.width_cells):
			cells.append(Vector2i(x, y))
	mm.instance_count = cells.size()
	for i in range(cells.size()):
		var c: Vector2i = cells[i]
		mm.set_instance_transform(i, cell_transform(c, floor, -0.06, Vector3(CELL_UNITS, 0.1, CELL_UNITS)))
		var shade: float = 0.0 if ((c.x + c.y) & 1) == 0 else 0.35
		mm.set_instance_custom_data(i, Color(shade, 0.0, 0.0, 1.0))
	var inst := MultiMeshInstance3D.new()
	inst.name = "FloorPlates%d" % floor
	inst.layers = CombatDecals3D.floor_geometry_layers(floor)
	inst.multimesh = mm
	if _floor_material != null:
		inst.material_override = _floor_material
	return inst


func _build_walls(fm: GreyboxMap, floor: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.mesh = _box_mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var cells: Array[Vector2i] = []
	for key in fm.solid_cells.keys():
		if not fm.door_cells.has(key):
			cells.append(Vector2i(key))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	mm.instance_count = cells.size()
	for i in range(cells.size()):
		var c: Vector2i = cells[i]
		mm.set_instance_transform(i, cell_transform(c, floor, WALL_HEIGHT * 0.5, Vector3(CELL_UNITS, WALL_HEIGHT, CELL_UNITS)))
		mm.set_instance_custom_data(i, Color(1.0, 0.0, 0.0, 1.0))
	var inst := MultiMeshInstance3D.new()
	inst.name = "Walls%d" % floor
	inst.layers = CombatDecals3D.floor_geometry_layers(floor)
	inst.multimesh = mm
	if _wall_material != null:
		inst.material_override = _wall_material
	return inst


func _build_props(fm: GreyboxMap, floor: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.mesh = _box_mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var spots: Array[Vector2i] = []
	for y in range(1, fm.height_cells - 1):
		for x in range(1, fm.width_cells - 1):
			var c := Vector2i(x, y)
			var h := (x * 73856093) ^ (y * 19349663)
			if (h & 7) == 0 and not fm.is_solid(c):
				spots.append(c)
	mm.instance_count = spots.size()
	for i in range(spots.size()):
		var c: Vector2i = spots[i]
		mm.set_instance_transform(i, cell_transform(c, floor, 0.35, Vector3(0.55, 0.7, 0.55)))
	var inst := MultiMeshInstance3D.new()
	inst.name = "RoomProps%d" % floor
	inst.layers = CombatDecals3D.floor_geometry_layers(floor)
	inst.multimesh = mm
	# PF-D: one shared prop material for all floors/rebuilds (was a new
	# StandardMaterial3D per floor per rebuild).
	if _prop_material != null:
		inst.material_override = _prop_material
	return inst


func _build_ao(fm: GreyboxMap, floor: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.mesh = _box_mesh
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var spots: Array[Vector2i] = []
	for y in range(fm.height_cells):
		for x in range(fm.width_cells):
			var c := Vector2i(x, y)
			if fm.is_solid(c):
				continue
			if fm.solid_cells.has(c + Vector2i(0, -1)) or fm.solid_cells.has(c + Vector2i(-1, 0)) or fm.solid_cells.has(c + Vector2i(1, 0)):
				spots.append(c)
	mm.instance_count = spots.size()
	for i in range(spots.size()):
		var c: Vector2i = spots[i]
		mm.set_instance_transform(i, cell_transform(c, floor, 0.02, Vector3(CELL_UNITS, 0.02, CELL_UNITS)))
	var inst := MultiMeshInstance3D.new()
	inst.name = "WallAO%d" % floor
	inst.layers = CombatDecals3D.floor_geometry_layers(floor)
	inst.multimesh = mm
	# PF-D: one shared AO material for all floors/rebuilds (was a new
	# StandardMaterial3D per floor per rebuild).
	if _ao_material != null:
		inst.material_override = _ao_material
	return inst


func _build_doors(fm: GreyboxMap, floor: int, group: Node3D) -> void:
	for key in fm.door_cells.keys():
		var c := Vector2i(key)
		var box := MeshInstance3D.new()
		box.name = "Door3D_%d_%d_f%d" % [c.x, c.y, floor]
		box.layers = CombatDecals3D.floor_geometry_layers(floor)
		# PF-D: one shared BoxMesh + one shared material per door state
		# (was a new BoxMesh + new StandardMaterial3D per door per rebuild).
		box.mesh = _door_mesh
		var state := fm.door_state(c)
		box.material_override = _door_material_for(state)
		var open := not fm.is_solid(c)
		box.scale = Vector3(1.35, 0.08 if open else 2.2, 0.25)
		box.position = TouchRaycaster3D.cell_center(c, floor) + Vector3.UP * box.scale.y * 0.5
		if fm.solid_cells.has(c + Vector2i.UP) or fm.solid_cells.has(c + Vector2i.DOWN):
			box.rotation.y = PI * 0.5
		group.add_child(box)


func _build_markers(fm: GreyboxMap, floor: int, group: Node3D) -> void:
	for target in fm.objectives:
		_add_marker(group, MapEditorValidator.cell_of(target), floor, "OBJ", Color("55e5ff"))
	for zone in fm.extraction_zones:
		for cell in zone.get("cells", []):
			_add_marker(group, MapEditorValidator.cell_of(cell), floor, "EX", Color("ffc354"))
	for stair in fm.stairs_from_floor(floor):
		_add_marker(group, MapEditorValidator.cell_of(stair.from_cell), floor, "F%d" % (int(stair.to_floor) + 1), Color("c1b6ff"))


func _add_marker(group: Node3D, cell: Vector2i, floor: int, text: String, tint: Color) -> void:
	if not world.map_on_floor(floor).in_bounds(cell):
		return
	var marker := Label3D.new()
	marker.name = "Site_%s_%d_%d" % [text, cell.x, cell.y]
	marker.text = text
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = tint
	marker.no_depth_test = true
	marker.font_size = 72
	marker.pixel_size = 0.006
	marker.outline_size = 14
	marker.position = TouchRaycaster3D.cell_center(cell, floor) + Vector3.UP * 0.22
	group.add_child(marker)


func _apply_floor_visibility() -> void:
	for f in _floor_meshes.keys():
		var entry: Dictionary = _floor_meshes[f]
		(entry.group as Node3D).visible = int(f) == active_floor


func _signature() -> String:
	if world == null:
		return ""
	var out := PackedStringArray()
	for fm in world.floor_maps:
		for key in fm.door_cells:
			out.append("%d:%s:%s" % [fm.floor_index, str(key), fm.door_state(key)])
	out.sort()
	return "|".join(out)


func sync_from_world(w: SimWorld, floor: int, local_faction: int) -> void:
	if w == null:
		return
	world = w
	if local_faction != _local_faction:
		vfx.clear(active_floor * FLOOR_RISE)
		decals.clear()
		# Friendly and hostile rigs have different sprites and ground rings.
		for actor in _actors.values():
			if is_instance_valid(actor):
				actor.hide()
				actor.queue_free()
		_actors.clear()
		_local_faction = local_faction
	if active_floor != floor:
		set_active_floor(floor)
	var sig := _signature()
	if sig != _door_signature:
		rebuild()
	else:
		_apply_floor_visibility()
	var seen := {}
	for o in w.operatives:
		_sync_actor(o, seen, local_faction)
	if drone_layer != null:
		drone_layer.sync(w, active_floor, local_faction)
	if vehicle_layer != null:
		vehicle_layer.sync(w, active_floor)
	last_render_snapshot = RenderSnapshot.capture(w, active_floor, local_faction)
	if _wall_material != null:
		var lead_idx: int = RenderSnapshot.lead_focus_index(last_render_snapshot)
		if lead_idx >= 0:
			var lp: Vector2 = RenderSnapshot.pos_at(last_render_snapshot, lead_idx)
			_wall_material.set_shader_parameter("focus_pos", Vector3(lp.x * CELL_UNITS, float(active_floor) * FLOOR_RISE + ACTOR_LIFT, lp.y * CELL_UNITS))
	for id in w.enemy_actors.keys():
		var enemy: Variant = w.enemy_actors[id]
		if enemy is SimOperative:
			_sync_actor(enemy as SimOperative, seen, local_faction)
	for h in w.hostages:
		_sync_hostage(h, seen)
	_sync_sensor_marks()
	if w.special_objects != null and w.special_objects.any_detonated():
		if active_lighting != &"ALERT":
			apply_lighting_preset(&"ALERT")
	elif active_lighting == &"ALERT" and map != null:
		apply_lighting_preset(map.lighting)
	_update_lamps(w)
	# PF-D: apply_room_culling() had zero game-code callers (only the
	# phase-C harness exercised it). Wire it into the camera sync path so
	# distant room props hide around the camera focus (42-unit radius).
	if ecosystem != null and camera != null:
		ecosystem.apply_room_culling(camera.focus_point, 42.0, active_floor)
	for id in _actors.keys():
		if not is_instance_valid(_actors[id]):
			_actors.erase(id)
			continue
		if not seen.has(id):
			var stale := _actors[id] as Node3D
			if stale != null:
				stale.visible = false


func _sync_sensor_marks() -> void:
	for mark in _sensor_marks.values():
		mark.visible = false
	if _contacts == null:
		return
	for id in _contacts.contacts:
		var point: Dictionary = _contacts.contacts[id]
		if not point.get("sensor", false) or not point.visible or point.floor != active_floor:
			continue
		if not _sensor_marks.has(id):
			var blip := Label3D.new()
			blip.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			blip.no_depth_test = true
			blip.text = "●"
			blip.modulate = Color(1.0, 0.7, 0.0)
			blip.font_size = 96
			_actor_root.add_child(blip)
			_sensor_marks[id] = blip
		_sensor_marks[id].position = world_pos_to_3d(point.pos, active_floor)
		_sensor_marks[id].visible = true


func _sync_hostage(h: SimHostage, seen: Dictionary) -> void:
	if h == null:
		return
	var key := 10000 + h.id
	if not _actors.has(key) or not is_instance_valid(_actors[key]):
		var sprite := Sprite3D.new()
		sprite.name = "Hostage%d" % h.id
		sprite.billboard = 2
		sprite.shaded = false
		sprite.centered = true
		sprite.pixel_size = 0.035
		sprite.hframes = 8
		sprite.vframes = 1
		if _dir_textures.has(&"hostage"):
			sprite.texture = _dir_textures[&"hostage"]
		_actor_root.add_child(sprite)
		_actors[key] = sprite
	var node := _actors[key] as Node3D
	if not is_instance_valid(node):
		return
	seen[key] = true
	node.visible = h.floor_idx == active_floor and h.is_alive() and h.state != int(SimHostage.State.EXTRACTED)
	node.global_position = Vector3(h.pos.x * CELL_UNITS, float(h.floor_idx) * FLOOR_RISE + ACTOR_LIFT, h.pos.y * CELL_UNITS)


func _update_lamps(w: SimWorld) -> void:
	if _lamps.is_empty() or w == null or camera == null:
		return
	var focus := camera.focus_point
	var candidates: Array = []
	var fm := w.map_on_floor(active_floor)
	for raw in fm.door_cells.keys():
		var cell: Variant = raw
		if not (cell is Vector2i):
			continue
		var c := cell as Vector2i
		if not fm.in_bounds(c):
			continue
		var pos := TouchRaycaster3D.cell_center(c, active_floor)
		candidates.append({"pos": pos, "warm": true, "d": pos.distance_to(focus)})
	for raw in fm.jammer_nodes:
		var cell_data: Variant = raw.get("cell", []) if raw is Dictionary else raw
		var jc := MapEditorValidator.cell_of(cell_data)
		var pos := TouchRaycaster3D.cell_center(jc, active_floor)
		candidates.append({"pos": pos, "warm": false, "d": pos.distance_to(focus)})
	candidates.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
	for i in range(_lamps.size()):
		var lamp := _lamps[i]
		if i >= candidates.size():
			lamp.light_energy = 0.0
			continue
		var entry: Dictionary = candidates[i]
		lamp.global_position = (entry["pos"] as Vector3) + Vector3(0.0, 2.1, 0.0)
		if active_lighting == &"ALERT" or active_lighting == &"NIGHT":
			lamp.light_color = _preset_lamp_color
			lamp.light_energy = _preset_lamp_energy
		else:
			var base_e := _preset_lamp_energy if _preset_lamp_energy > 0.0 else (1.5 if i < 2 else 1.0)
			lamp.light_color = Color(1.0, 0.702, 0.278) if bool(entry["warm"]) else Color(0.176, 0.831, 0.745)
			lamp.light_energy = base_e


func _add_ground_decals(node: Node3D, friendly: bool) -> void:
	# PF-D: 3 shared decal materials + 2 shared meshes for all actors
	# (was a new PlaneMesh + material and TorusMesh + material per actor).
	var shadow := MeshInstance3D.new()
	shadow.name = "FootShadow"
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.position = Vector3(0.0, -ACTOR_LIFT + 0.06, 0.0)
	node.add_child(shadow)
	var ring := MeshInstance3D.new()
	ring.name = "SquadRing"
	ring.mesh = _ring_mesh
	ring.material_override = _ring_friendly_material if friendly else _ring_hostile_material
	ring.position = Vector3(0.0, -ACTOR_LIFT + 0.09, 0.0)
	node.add_child(ring)


func _sync_actor(o: SimOperative, seen: Dictionary, local_faction: int) -> void:
	if o == null:
		return
	if not _actors.has(o.id) or not is_instance_valid(_actors[o.id]):
		var is_friendly: bool = o.faction_id == local_faction
		var tint := Color(0.82, 0.92, 1.0) if is_friendly else Color(1.0, 0.82, 0.78)
		var rig := Unit8DirSpriteRig.new()
		rig.name = "Actor%d" % o.id
		if rig.configure(is_friendly, tint):
			_actor_root.add_child(rig)
			_actors[o.id] = rig
			_add_ground_decals(rig, is_friendly)
		else:
			rig.queue_free()
			var sprite := Sprite3D.new()
			sprite.name = "Actor%d" % o.id
			sprite.billboard = 2
			sprite.shaded = false
			sprite.centered = true
			sprite.pixel_size = 0.035
			sprite.hframes = 8
			sprite.vframes = 1
			var key: StringName = &"pointman" if is_friendly else &"hostile"
			if _dir_textures.has(key):
				sprite.texture = _dir_textures[key]
			elif not _actor_textures.is_empty():
				var idx: int = o.id if is_friendly else _actor_textures.size() - 1
				sprite.texture = _actor_textures[posmod(idx, _actor_textures.size())]
			_actor_root.add_child(sprite)
			_actors[o.id] = sprite
			_add_ground_decals(sprite, is_friendly)
	var node := _actors[o.id] as Node3D
	if not is_instance_valid(node):
		return
	seen[o.id] = true
	node.visible = o.floor_idx == active_floor and o.is_alive() and (_contacts == null or _contacts.in_sight(o))
	var actor_scale := 1.35 if camera != null and camera.follow_active else 1.0
	if not is_equal_approx(node.scale.y, actor_scale):
		node.scale = Vector3.ONE * actor_scale
		node.get_node("FootShadow").position.y = (-ACTOR_LIFT + 0.06) / actor_scale
		node.get_node("SquadRing").position.y = (-ACTOR_LIFT + 0.09) / actor_scale
	if node is Unit8DirSpriteRig:
		node.update_from_sim(actor_to_world(o), deg_to_rad(o.facing_deg), camera)
	elif node is Sprite3D:
		var s := node as Sprite3D
		s.global_position = actor_to_world(o)
		var rel_deg := wrapf(o.facing_deg - (camera.yaw_deg if camera != null else 0.0) + 22.5, 0.0, 360.0)
		s.frame = int(floor(rel_deg / 45.0)) % 8
