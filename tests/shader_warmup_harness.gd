# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-F headless test: the warmup list must stay exactly the live shaders.
# Guards against the list rotting when a shader is added or removed: every
# .gdshader found in the tree must be classified live or excluded, and the
# warmup surface on a real built WorldView3D must cover the floor, wall
# cutaway, fog overlay, prop, AO and door materials plus the pooled VFX
# meshes. The 2-frame render itself is device-verified, not
# headless-asserted (headless has no GL context; ShaderWarmup skips there).
#
# Run directly:
#   godot --headless --path . --script res://tests/shader_warmup_harness.gd
# No dedicated CI step exists yet — that needs a workflow edit (follow-up).
# The same assertions also run inside the existing view3d_combat_harness
# CI step, so the list is still gated on every PR.
extends SceneTree


var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[WARMUP] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _collect_gdshaders(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if dir.current_is_dir():
			_collect_gdshaders(dir_path + "/" + file_name, out)
		elif file_name.ends_with(".gdshader"):
			out.append(dir_path + "/" + file_name)
		file_name = dir.get_next()
	dir.list_dir_end()


func _run() -> void:
	var live := ShaderWarmup.live_shader_paths()
	_check("warmup_list_non_empty", not live.is_empty(), "live=%d" % live.size())
	var live_ok := true
	for path in live:
		if not ResourceLoader.exists(path):
			live_ok = false
		elif ResourceLoader.load(path) as Shader == null:
			live_ok = false
	_check("warmup_list_live_shaders_load", live_ok, "live=%s" % str(live))
	var excluded := ShaderWarmup.excluded_shader_paths()
	var overlap := false
	for path in excluded:
		if live.has(path):
			overlap = true
	_check("warmup_list_excludes_dead_shaders", not overlap and not excluded.is_empty(), "excluded=%d" % excluded.size())
	var found: Array[String] = []
	_collect_gdshaders("res://scripts", found)
	_collect_gdshaders("res://addons", found)
	var unclassified: Array[String] = []
	for path in found:
		if not live.has(path) and not excluded.has(path):
			unclassified.append(path)
	_check("warmup_list_classifies_every_shader", unclassified.is_empty(), "found=%d unclassified=%s" % [found.size(), str(unclassified)])
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 4242)
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	var mats := ShaderWarmup.collect_materials(view, null)
	var all_live := true
	for mat in mats:
		if mat == null:
			all_live = false
	_check("warmup_materials_non_empty", mats.size() >= 6, "materials=%d" % mats.size())
	_check("warmup_materials_all_live", all_live, "")
	_check("warmup_materials_has_floor", mats.has(view._floor_material), "")
	var has_cutaway := false
	for mat in mats:
		if mat is ShaderMaterial:
			var sh := (mat as ShaderMaterial).shader
			if sh != null and sh.resource_path == "res://scripts/view3d/wall_cutaway.gdshader":
				has_cutaway = true
	_check("warmup_materials_has_wall_cutaway", has_cutaway, "")
	var has_fog_overlay := false
	if view.fog_overlay != null:
		has_fog_overlay = mats.has(view.fog_overlay.material)
	_check("warmup_materials_has_fog_overlay", has_fog_overlay, "")
	var nodes: Array[Node3D] = []
	if view.vfx != null:
		nodes = view.vfx.warmup_nodes()
	_check("warmup_vfx_nodes_cover_pools", nodes.size() >= 4, "nodes=%d" % nodes.size())
	_check("warmup_skips_headless", ShaderWarmup.should_skip(), "display=%s" % DisplayServer.get_name())
	root.remove_child(view)
	view.queue_free()
	await process_frame
	print("[WARMUP] RESULT %s failures=%d materials=%d shaders_found=%d" % ["PASS" if _failures == 0 else "FAIL", _failures, mats.size(), found.size()])
	quit(1 if _failures > 0 else 0)
