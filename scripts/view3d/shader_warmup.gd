# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-F (fixes P-M7; D8 + D11): corrected PSO warmup for gl_compatibility.
#
# Ubershaders / pipeline precompilation are inert under gl_compatibility
# (C1), so the manual 2-frame warmup is the only tool. The handbook v1.1
# step-1 wording is followed literally: "place tiny warmup meshes INSIDE
# the active camera frustum (behind UI overlay!)". The book's snippet is
# NOT copied verbatim (N1): it positions a mesh at (0, 0, -2) with no
# camera verification, which warms nothing on a 2D screen. This build
# warms inside the live 3D scene in front of TacticalCamera3D, verifies
# the anchor is in the frustum, and logs the warmed material count
# instead of assuming the meshes rendered.
#
# Placement (verified against planning_root.gd _ready() / _toggle_view3d()
# and world_view_3d.gd setup() at 3f342cc): mission entry force-activates
# the 3D view, which hides the 2D planning layers; the HUD CanvasLayer
# holds only small controls (top buttons, bottom action bar, SquadHud
# dock) — there is NO full-screen opaque Control over the 3D view, so
# "behind the UI overlay" alone hides nothing in the middle of the
# screen. The warmup meshes are therefore placed tiny (0.05 scale) 0.5
# units BELOW the opaque floor plates at the camera focus point (dead
# centre of the frustum). From any above-map camera angle (pitch 18-88
# deg, distance 8-96) the sight line crosses the floor plates, which
# cover every map cell, so the meshes are depth-occluded and never
# visible — while Godot still issues their draw calls (no occlusion
# culling; only frustum culling), which is what compiles the shaders.
# The fog_mask canvas_item shader cannot ride on a 3D mesh, so it is
# warmed by a 4x4 ColorRect with modulate alpha 0 reusing the
# FogLayer-owned ShaderMaterial: the draw is still submitted (canvas
# culling is by rect-vs-viewport, not by alpha) and its output is fully
# transparent. Warmup runs for exactly 2 rendered frames, then frees
# everything. Skipped entirely on headless (no GL context).
class_name ShaderWarmup
extends Node


const WARMUP_FRAMES: int = 2
const WARMUP_SCALE: float = 0.05
const BELOW_FLOOR: float = 0.5
const FOG_MASK_PATH: String = "res://scripts/planning/fog_mask.gdshader"
const WALL_CUTAWAY_PATH: String = "res://scripts/view3d/wall_cutaway.gdshader"


static func should_skip() -> bool:
	return DisplayServer.get_name() == "headless"


# File-backed live-game shaders. The third live shader (fog overlay) is
# inline code in Fog3DOverlay.SHADER_CODE and has no file path.
static func live_shader_paths() -> Array[String]:
	var out: Array[String] = []
	out.append(FOG_MASK_PATH)
	out.append(WALL_CUTAWAY_PATH)
	return out


# Shaders that exist in the tree but are never used by the game. Warming
# them would be pure hitch. The headless test fails if any .gdshader in
# the tree is in neither this list nor live_shader_paths().
static func excluded_shader_paths() -> Array[String]:
	var out: Array[String] = []
	out.append("res://addons/tacplanshooter_hd/shaders/tactical_25d_atmosphere.gdshader")
	out.append("res://addons/tacplanshooter_hd/shaders/tactical_25d_wall_ao.gdshader")
	out.append("res://addons/tacplanshooter_hd/shaders/tactical_emissive_glow.gdshader")
	out.append("res://addons/tacplanshooter_hd/shaders/tactical_flashlight_cone.gdshader")
	out.append("res://addons/tacplanshooter_hd/shaders/palette_swap.gdshader")
	return out


# The exact warmup surface: every live material, deduplicated by identity.
# view3d supplies the 3D-side materials; fog supplies the 2D fog_mask
# ShaderMaterial (a canvas_item shader — it cannot ride on a 3D mesh).
static func collect_materials(view3d: WorldView3D, fog: FogLayer) -> Array[Material]:
	var out: Array[Material] = []
	if view3d != null:
		for m in view3d.warmup_materials():
			if m != null and not out.has(m):
				out.append(m)
	if fog != null:
		var fm := fog.warmup_material()
		if fm != null and not out.has(fm):
			out.append(fm)
	return out


# Runs the warmup and returns the number of materials warmed (0 when
# skipped). Called from PlanningRoot._ready() after view3d.setup() and
# after the 3D view is force-activated, so TacticalCamera3D is current.
func run(view3d: WorldView3D, fog: FogLayer) -> int:
	if should_skip():
		print("[WARMUP] SKIP headless (no GL context)")
		queue_free()
		return 0
	if view3d == null or view3d.camera == null or not view3d.is_active():
		print("[WARMUP] SKIP 3D view not active (no live camera frustum)")
		queue_free()
		return 0
	var cam := view3d.camera
	var anchor := Vector3(cam.focus_point.x, float(view3d.active_floor) * WorldView3D.FLOOR_RISE - BELOW_FLOOR, cam.focus_point.z)
	if not cam.is_position_in_frustum(anchor):
		print("[WARMUP] SKIP anchor outside TacticalCamera3D frustum")
		queue_free()
		return 0
	var mats3d := view3d.warmup_materials()
	var fog_mat: ShaderMaterial = null
	if fog != null:
		fog_mat = fog.warmup_material()
	var vfx_nodes: Array[Node3D] = []
	if view3d.vfx != null:
		vfx_nodes = view3d.vfx.warmup_nodes()
	if mats3d.is_empty() and fog_mat == null and vfx_nodes.is_empty():
		print("[WARMUP] SKIP no warmup materials")
		queue_free()
		return 0
	var box := BoxMesh.new()
	var rig: Array[MeshInstance3D] = []
	var i := 0
	for m in mats3d:
		var mi := MeshInstance3D.new()
		mi.name = "WarmupMesh%d" % i
		mi.mesh = box
		mi.material_override = m
		mi.position = anchor + Vector3(float(i % 5) * 0.2 - 0.4, 0.0, float(i / 5) * 0.2)
		mi.scale = Vector3.ONE * WARMUP_SCALE
		view3d.add_child(mi)
		rig.append(mi)
		i += 1
	var fog_rect: ColorRect = null
	if fog_mat != null:
		fog_rect = ColorRect.new()
		fog_rect.name = "WarmupFogRect"
		fog_rect.position = Vector2.ZERO
		fog_rect.size = Vector2(4.0, 4.0)
		fog_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fog_rect.material = fog_mat
		add_child(fog_rect)
	var saved: Array[Dictionary] = []
	for n in vfx_nodes:
		saved.append({"node": n, "pos": n.position, "scale": n.scale, "visible": n.visible})
		n.position = anchor
		n.scale = Vector3.ONE * WARMUP_SCALE
		n.visible = true
	for f in range(WARMUP_FRAMES):
		await get_tree().process_frame
	for s in saved:
		var n := s["node"] as Node3D
		if is_instance_valid(n):
			n.position = s["pos"]
			n.scale = s["scale"]
			n.visible = s["visible"]
	for mi in rig:
		if is_instance_valid(mi):
			mi.queue_free()
	if fog_rect != null and is_instance_valid(fog_rect):
		fog_rect.queue_free()
	var vfx_mats: Array[Material] = []
	for n in vfx_nodes:
		var om: Material = null
		if n is MeshInstance3D:
			om = (n as MeshInstance3D).material_override
		elif n is Sprite3D:
			om = (n as Sprite3D).material_override
		if om != null and not vfx_mats.has(om):
			vfx_mats.append(om)
	var warmed := mats3d.size() + (1 if fog_mat != null else 0) + vfx_mats.size()
	print("[WARMUP] warmed %d materials (%d 3d + %d fog + %d vfx), vfx_nodes=%d, anchor_in_frustum=true" % [warmed, mats3d.size(), 1 if fog_mat != null else 0, vfx_mats.size(), vfx_nodes.size()])
	queue_free()
	return warmed
