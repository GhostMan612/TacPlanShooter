# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name Vfx3D
extends Node3D


const LIGHT_POOL: int = 4
const TRACER_POOL: int = 8
const RING_POOL: int = 4
const RUBBLE_POOL: int = 24
const GLOW_POOL: int = 4


var _lights: Array[OmniLight3D] = []
var _tracers: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _life: Array[float] = []
var _tracer_life: Array[float] = []
var _ring_life: Array[float] = []
var _light_mesh: BoxMesh = null
var _ring_mesh: CylinderMesh = null
var _rubble: Array[MeshInstance3D] = []
var _rubble_vel: Array[Vector3] = []
var _rubble_life: Array[float] = []
var _glows: Array[Sprite3D] = []
var _glow_life: Array[float] = []
var _callouts: Array[Label3D] = []
var _callout_life: Array[float] = []
var camera: TacticalCamera3D = null
var hitstop_left: float = 0.0


func impact(punch: float = 0.28) -> void:
	hitstop_left = 0.03
	if camera != null:
		camera.shake(punch)


func _ready() -> void:
	for i in range(LIGHT_POOL):
		var l := OmniLight3D.new()
		l.name = "FlashLight%d" % i
		l.light_energy = 0.0
		l.omni_range = 7.0
		add_child(l)
		_lights.append(l)
		_life.append(0.0)
	# PF-D: one shared material per pool (was 8 tracer + 4 ring + 24
	# rubble + 4 glow materials, one per node), and one shared mesh per
	# pool (the tracer BoxMesh and ring CylinderMesh were recreated on
	# every loop iteration). 5 StandardMaterial3D total in this file.
	_light_mesh = BoxMesh.new()
	var tracer_mat := StandardMaterial3D.new()
	tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_mat.emission_enabled = true
	tracer_mat.emission = Color(1.0, 0.8, 0.25)
	for i in range(TRACER_POOL):
		var m := MeshInstance3D.new()
		m.name = "Tracer%d" % i
		m.mesh = _light_mesh
		m.material_override = tracer_mat
		m.visible = false
		add_child(m)
		_tracers.append(m)
		_tracer_life.append(0.0)
	_ring_mesh = CylinderMesh.new()
	_ring_mesh.height = 0.04
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.5, 0.12, 0.7)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(RING_POOL):
		var r := MeshInstance3D.new()
		r.name = "ShockRing%d" % i
		r.mesh = _ring_mesh
		r.material_override = ring_mat
		r.visible = false
		add_child(r)
		_rings.append(r)
		_ring_life.append(0.0)
	var cube := BoxMesh.new()
	var rubble_mats: Array[StandardMaterial3D] = []
	for rubble_col in [Color(0.42, 0.45, 0.50), Color(0.58, 0.48, 0.36)]:
		var rm := StandardMaterial3D.new()
		rm.albedo_color = rubble_col
		rm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		rubble_mats.append(rm)
	for i in range(RUBBLE_POOL):
		var r := MeshInstance3D.new()
		r.name = "Rubble%d" % i
		r.mesh = cube
		r.material_override = rubble_mats[i % 2]
		r.visible = false
		add_child(r)
		_rubble.append(r)
		_rubble_vel.append(Vector3.ZERO)
		_rubble_life.append(0.0)
	var glow_paths := [
		"res://assets/sprites/glow/glow_amber.png",
		"res://assets/sprites/glow/glow_white.png",
		"res://assets/sprites/glow/glow_cyan.png",
		"res://assets/sprites/glow/glow_red.png",
	]
	var glow_mat := StandardMaterial3D.new()
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_color = Color(1, 1, 1, 1)
	for path in glow_paths:
		var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
		if tex == null:
			continue
		var s := Sprite3D.new()
		s.texture = tex
		s.billboard = 2
		s.shaded = false
		s.visible = false
		s.material_override = glow_mat
		add_child(s)
		_glows.append(s)
		_glow_life.append(0.0)
	for i in range(4):
		var lab := Label3D.new()
		lab.name = "GoCallout%d" % i
		lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lab.font_size = 96
		lab.pixel_size = 0.0035
		lab.modulate = Color(1.0, 0.85, 0.35)
		lab.outline_size = 12
		lab.outline_modulate = Color(0.05, 0.05, 0.08, 0.9)
		lab.visible = false
		add_child(lab)
		_callouts.append(lab)
		_callout_life.append(0.0)


# PF-F: one pooled instance of each VFX mesh/material for the PSO warmup.
# The warmup shows these for 2 frames and restores them; the pools own
# the nodes, nothing is duplicated. Two rubble instances cover both
# rubble colours; all four glow quads are included (one per glow texture).
func warmup_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not _tracers.is_empty():
		out.append(_tracers[0])
	if not _rings.is_empty():
		out.append(_rings[0])
	if not _rubble.is_empty():
		out.append(_rubble[0])
	if _rubble.size() > 1:
		out.append(_rubble[1])
	for g in _glows:
		out.append(g)
	return out


func muzzle(pos: Vector3, col: Color = Color(1.0, 0.72, 0.25)) -> void:
	_spawn_light(pos, col, 6.0)
	spawn_glow(pos, 0, 0.5)


func flashbang(pos: Vector3) -> void:
	_spawn_light(pos + Vector3.UP * 1.0, Color(1, 1, 1), 12.0)
	_spawn_ring(pos, 1.6)
	spawn_glow(pos + Vector3.UP, 1, 1.8)


func spawn_glow(pos: Vector3, tex_idx: int, scale: float) -> void:
	if _glows.is_empty():
		return
	var idx := 0
	for i in range(_glow_life.size()):
		if _glow_life[i] < _glow_life[idx]:
			idx = i
	var s := _glows[idx]
	if tex_idx >= 0 and tex_idx < _glows.size():
		s.texture = _glows[tex_idx].texture
	s.position = pos
	s.scale = Vector3.ONE * scale
	s.visible = true
	_glow_life[idx] = 0.18


func spawn_go_callout(text: String, pos: Vector3) -> void:
	if _callouts.is_empty():
		return
	var idx := 0
	for i in range(_callout_life.size()):
		if _callout_life[i] < _callout_life[idx]:
			idx = i
	var lab := _callouts[idx]
	lab.text = text
	lab.position = pos + Vector3.UP * 1.1
	lab.visible = true
	_callout_life[idx] = 1.5


func breach(pos: Vector3) -> void:
	impact(0.2)
	_spawn_light(pos + Vector3.UP * 0.6, Color(1.0, 0.45, 0.1), 14.0)
	_spawn_ring(pos, 2.4)
	spawn_breach_rubble(pos)
	spawn_glow(pos + Vector3.UP * 0.6, 0, 2.2)


# Flood-fill explosion VFX (REA wave 2, item 9 — OpenApoc §D3, IDEAS-ONLY).
# The sim journals explosion_started / explosion_ended and per-cell
# explosion_hit events; the view calls explosion() for the detonation
# flash and explosion_cell() once per frontier cell the journal reports,
# so the blast reads as a visible tick-by-tick frontier instead of one
# flash. Both are fire-and-forget pool calls: a frontier larger than the
# pools simply reuses the oldest slot.
func explosion(pos: Vector3, radius_cells: float) -> void:
	impact(0.35)
	_spawn_light(pos + Vector3.UP * 0.8, Color(1.0, 0.55, 0.15), 18.0)
	_spawn_ring(pos, maxf(radius_cells, 1.0))
	spawn_breach_rubble(pos)
	spawn_glow(pos + Vector3.UP * 0.8, 0, 2.6)


func explosion_cell(pos: Vector3, power_frac: float) -> void:
	spawn_glow(pos + Vector3.UP * 0.4, 0, 0.6 + 1.6 * clampf(power_frac, 0.0, 1.0))


func spawn_breach_rubble(pos: Vector3) -> void:
	var n := 0
	for i in range(RUBBLE_POOL):
		if _rubble_life[i] > 0.0:
			continue
		var a := float(i) * 2.39996
		var speed := 1.6 + float(i % 5) * 0.45
		_rubble_vel[i] = Vector3(cos(a) * speed, 2.4 + float(i % 3) * 0.6, sin(a) * speed)
		_rubble[i].position = pos + Vector3(0.0, 0.4, 0.0)
		_rubble[i].rotation = Vector3(float(i) * 0.31, float(i) * 0.77, float(i) * 0.19)
		_rubble[i].scale = Vector3.ONE * (0.11 + float(i % 4) * 0.04)
		_rubble[i].visible = true
		_rubble_life[i] = 4.0
		n += 1
		if n >= 16:
			break


func tracer(from: Vector3, to: Vector3) -> void:
	var idx := _oldest_tracer()
	var m := _tracers[idx]
	var mid := (from + to) * 0.5
	m.position = mid
	m.scale = Vector3(0.05, 0.05, from.distance_to(to))
	m.look_at(to, Vector3.UP)
	m.visible = true
	_tracer_life[idx] = 0.08


func _spawn_light(pos: Vector3, col: Color, energy: float) -> void:
	var idx := _oldest_light()
	var l := _lights[idx]
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	_life[idx] = 0.16


func _spawn_ring(pos: Vector3, scale: float) -> void:
	var idx := _oldest_ring()
	var r := _rings[idx]
	r.position = pos + Vector3.UP * 0.1
	r.scale = Vector3.ONE * scale
	r.visible = true
	_ring_life[idx] = 0.45


func _oldest_light() -> int:
	var best := 0
	for i in range(_life.size()):
		if _life[i] < _life[best]:
			best = i
	return best


func _oldest_tracer() -> int:
	var best := 0
	for i in range(_tracer_life.size()):
		if _tracer_life[i] < _tracer_life[best]:
			best = i
	return best


func _oldest_ring() -> int:
	var best := 0
	for i in range(_ring_life.size()):
		if _ring_life[i] < _ring_life[best]:
			best = i
	return best


func _process(delta: float) -> void:
	var visual_delta := delta
	if hitstop_left > 0.0:
		hitstop_left = maxf(0.0, hitstop_left - delta)
		visual_delta = delta * 0.12
	for i in range(_life.size()):
		if _life[i] <= 0.0:
			continue
		_life[i] -= visual_delta
		_lights[i].light_energy = maxf(0.0, _life[i] * 60.0)
	for i in range(_tracer_life.size()):
		if _tracer_life[i] <= 0.0:
			continue
		_tracer_life[i] -= visual_delta
		if _tracer_life[i] <= 0.0:
			_tracers[i].visible = false
	for i in range(_ring_life.size()):
		if _ring_life[i] <= 0.0:
			continue
		_ring_life[i] -= visual_delta
		_rings[i].scale *= 1.0 + visual_delta * 1.8
		if _ring_life[i] <= 0.0:
			_rings[i].visible = false
	for i in range(RUBBLE_POOL):
		if _rubble_life[i] <= 0.0:
			continue
		_rubble_life[i] -= visual_delta
		_rubble_vel[i].y -= 7.8 * visual_delta
		_rubble[i].position += _rubble_vel[i] * visual_delta
		_rubble[i].rotation += _rubble_vel[i] * visual_delta * 0.35
		if _rubble[i].position.y < 0.1:
			_rubble[i].position.y = 0.1
			_rubble_vel[i].y = absf(_rubble_vel[i].y) * 0.34
			_rubble_vel[i].x *= 0.7
			_rubble_vel[i].z *= 0.7
		if _rubble_life[i] <= 0.0:
			_rubble[i].visible = false
	for i in range(_glow_life.size()):
		if _glow_life[i] <= 0.0:
			continue
		_glow_life[i] -= visual_delta
		_glows[i].scale *= 1.0 + visual_delta * 2.0
		if _glow_life[i] <= 0.0:
			_glows[i].visible = false
	for i in range(_callout_life.size()):
		if _callout_life[i] <= 0.0:
			continue
		_callout_life[i] -= visual_delta
		if _callout_life[i] <= 0.0:
			_callouts[i].visible = false
