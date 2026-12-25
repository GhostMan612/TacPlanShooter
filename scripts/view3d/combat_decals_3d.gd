# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name CombatDecals3D
extends Node3D


const MAX_DECALS: int = 128
const PROJECTED_POOL_CAP: int = 24
const FLOOR_RISE_UNITS: float = 3.2
const SCORCH_TEX_PX: int = 64

var use_projected_decals: bool = true

var _mesh: MultiMeshInstance3D = null
var _next: int = 0
var _projected_pool: Array[Decal] = []
var _projected_next: int = 0
var _scorch_texture: ImageTexture = null


static func floor_decal_mask(floor_idx: int) -> int:
	return 1 << (clampi(floor_idx, 0, 7) + 1)


static func floor_geometry_layers(floor_idx: int) -> int:
	return 1 | floor_decal_mask(floor_idx)


func _ready() -> void:
	var settings := ThemeManager.load_settings()
	use_projected_decals = bool(settings.get("use_projected_decals", true))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = MAX_DECALS
	_mesh = MultiMeshInstance3D.new()
	_mesh.name = "ScorchAndBrass"
	_mesh.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.05, 0.04, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mesh.material_override = mat
	_mesh.visible = not use_projected_decals
	add_child(_mesh)
	var hidden := Transform3D().scaled(Vector3.ZERO)
	for i in range(MAX_DECALS):
		mm.set_instance_transform(i, hidden)
	_scorch_texture = _build_scorch_texture()
	for i in range(PROJECTED_POOL_CAP):
		var d := Decal.new()
		d.name = "ProjectedDecal%d" % i
		d.texture_albedo = _scorch_texture
		d.albedo_mix = 0.88
		d.upper_fade = 0.25
		d.lower_fade = 0.25
		d.normal_fade = 0.4
		d.distance_fade_enabled = true
		d.distance_fade_begin = 28.0
		d.distance_fade_length = 12.0
		d.size = Vector3(1.0, 0.6, 1.0)
		d.cull_mask = floor_decal_mask(0)
		d.modulate = Color(0.12, 0.10, 0.09, 0.92)
		d.visible = false
		add_child(d)
		_projected_pool.append(d)


static func _build_scorch_texture() -> ImageTexture:
	var img := Image.create(SCORCH_TEX_PX, SCORCH_TEX_PX, false, Image.FORMAT_RGBA8)
	var half := float(SCORCH_TEX_PX - 1) * 0.5
	for y in range(SCORCH_TEX_PX):
		for x in range(SCORCH_TEX_PX):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var dist := sqrt(dx * dx + dy * dy)
			var alpha := clampf(1.0 - smoothstep(0.28, 0.98, dist), 0.0, 1.0)
			var grit := 0.85 + 0.15 * float(((x * 37 + y * 17) & 7)) / 7.0
			var shade := clampf(0.12 + 0.18 * dist, 0.0, 1.0) * grit
			img.set_pixel(x, y, Color(shade, shade * 0.92, shade * 0.85, alpha))
	return ImageTexture.create_from_image(img)


func set_use_projected_decals(enabled: bool) -> void:
	use_projected_decals = enabled
	if _mesh != null:
		_mesh.visible = not enabled
	var active_count := mini(_projected_next, PROJECTED_POOL_CAP)
	for i in range(_projected_pool.size()):
		_projected_pool[i].visible = enabled and i < active_count


func stamp(pos: Vector3, scale: float = 0.6, floor_idx: int = -1) -> void:
	if _mesh == null:
		return
	var idx: int = _next % MAX_DECALS
	var t := Transform3D(Basis.from_scale(Vector3(scale, 0.02, scale)), pos + Vector3.UP * 0.04)
	_mesh.multimesh.set_instance_transform(idx, t)
	_next += 1
	if _projected_pool.is_empty():
		return
	var resolved_floor: int = floor_idx if floor_idx >= 0 else clampi(int(round(pos.y / FLOOR_RISE_UNITS)), 0, 7)
	var p_idx: int = _projected_next % PROJECTED_POOL_CAP
	var d: Decal = _projected_pool[p_idx]
	var footprint := maxf(0.35, scale * 1.4)
	d.size = Vector3(footprint, 0.6, footprint)
	d.position = pos + Vector3.UP * 0.08
	d.cull_mask = floor_decal_mask(resolved_floor)
	d.visible = use_projected_decals
	_projected_next += 1


func clear() -> void:
	if _mesh == null:
		return
	for i in range(count_stamps()):
		_mesh.multimesh.set_instance_transform(i, Transform3D().scaled(Vector3.ZERO))
	_next = 0
	for d in _projected_pool:
		d.visible = false
	_projected_next = 0


func stamp_breach(pos: Vector3, floor_idx: int = -1) -> void:
	stamp(pos, 1.1, floor_idx)
	stamp(pos + Vector3(0.4, 0.0, 0.3), 0.5, floor_idx)


func count_stamps() -> int:
	return mini(_next, MAX_DECALS)


func active_projected_count() -> int:
	if not use_projected_decals:
		return 0
	return mini(_projected_next, PROJECTED_POOL_CAP)


func decal_at(slot: int) -> Decal:
	if slot < 0 or slot >= _projected_pool.size():
		return null
	return _projected_pool[slot]


func shared_scorch_texture() -> ImageTexture:
	return _scorch_texture
