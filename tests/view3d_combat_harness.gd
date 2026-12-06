# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0
var _started: bool = false


func _init() -> void:
	failures = 0
	call_deferred("_run")


func _run() -> void:
	if _started:
		return
	_started = true
	await _check_raycast_roundtrip()
	await _check_world_view_build()
	await _check_follow_camera()
	await _check_warmup_list()
	print("[VIEW3D] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[VIEW3D] %s %s" % ["OK" if ok else "FAIL", what])


func _check_raycast_roundtrip() -> void:
	var cam := TacticalCamera3D.new()
	root.add_child(cam)
	cam.set_active(true)
	var cells := [Vector2i(4, 4), Vector2i(12, 8), Vector2i(24, 16)]
	var yaws := [0.0, 90.0, 180.0, 270.0]
	for tier in [0, 1, 2]:
		cam.set_tier(tier)
		for yaw in yaws:
			cam.yaw_deg = yaw
			cam.target_yaw = yaw
			cam.focus(Vector3(24.0, 0.0, 18.0))
			cam._apply()
			for cell in cells:
				var center := TouchRaycaster3D.cell_center(cell, 0)
				var screen := cam.unproject_position(center)
				var got := TouchRaycaster3D.screen_to_cell(cam, screen, 0, Vector2(720.0, 1612.0))
				_check(got == cell, "raycast tier=%d yaw=%.0f cell=%s -> %s" % [tier, yaw, str(cell), str(got)])
	root.remove_child(cam)
	cam.queue_free()
	await process_frame


func _check_follow_camera() -> void:
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 4242)
	var op := w.add_operative(0, Vector2i(4, 4), [], 0)
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	view.set_active(true)
	view.follow_actor(op)
	for i in range(3):
		view.camera._process(0.5)
	_check(view.camera.follow_active, "execution close-follow engages on lead operative")
	_check(absf(view.camera.current_pitch_deg() - 42.0) < 2.0, "close-follow pitch is 42 degrees (got %.1f)" % view.camera.current_pitch_deg())
	_check(absf(view.camera.distance - 10.0) < 0.5, "close-follow distance frames ~7-9 cells (got %.1f)" % view.camera.distance)
	view.camera.toggle_follow()
	for i in range(3):
		view.camera._process(0.5)
	_check(not view.camera.follow_active, "OVERVIEW toggle exits close-follow")
	_check(absf(view.camera.current_pitch_deg() - 52.0) < 2.0, "OVERVIEW restores 52-degree planning pitch (got %.1f)" % view.camera.current_pitch_deg())
	_check(absf(view.camera.distance - 42.0) < 0.5, "OVERVIEW restores full-building distance (got %.1f)" % view.camera.distance)
	root.remove_child(view)
	view.queue_free()
	await process_frame


func _check_world_view_build() -> void:
	for path in ["res://data/maps/op01_glass_house.json", "res://data/maps/op05_penthouse_lock.json"]:
		var m := MapLoader.load_from_json(path)
		var w := SimWorld.new()
		w.setup(m, 1337)
		var view := WorldView3D.new()
		root.add_child(view)
		view.setup(w, m, 0, Vector2(720.0, 1612.0))
		view.sync_from_world(w, 0, 0)
		var frames_ok := true
		for yaw in [0.0, 90.0, 180.0, 270.0]:
			view.camera.yaw_deg = yaw
			view.sync_from_world(w, 0, 0)
			for id in view._actors.keys():
				var s: Sprite3D = view._actors[id] as Sprite3D
				frames_ok = frames_ok and s.frame >= 0 and s.frame <= 7
		_check(frames_ok, "8dir sprite frames stay 0..7 across 90-degree yaw snaps")
		view.vfx.spawn_breach_rubble(Vector3(2.0, 0.0, 2.0))
		var rubble := 0
		for child in view.vfx.get_children():
			if child is MeshInstance3D and child.name.begins_with("Rubble") and child.visible:
				rubble += 1
		_check(rubble >= 12, "breach rubble pool spawns >= 12 debris cubes")
		_check(view.get_child_count() > 0, "builds 3D view for " + path)
		_check(view.vfx != null and view.fog_overlay != null, "vfx + fog overlay active for " + path)
		_check(view.ecosystem != null and view.ecosystem.prop_count > 0, "room ecosystem populates themed props for " + path)
		if view.decals != null:
			view.decals.stamp_breach(Vector3(2.0, 0.0, 2.0))
			_check(view.decals.count_stamps() >= 2, "combat decals stamp breach scorch marks for " + path)
		view.update_routes({&"red": [Vector2i(2, 2), Vector2i(3, 2)]})
		_check(view.route_overlay.get_child_count() >= 3, "route overlay built for " + path)
		root.remove_child(view)
		view.queue_free()
		await process_frame


func _check_warmup_list() -> void:
	# PF-F: the same warmup-list assertions as
	# tests/shader_warmup_harness.gd, run here so they execute under the
	# existing [VIEW3D] CI step (a dedicated shader_warmup CI step needs
	# a workflow edit — follow-up).
	var live := ShaderWarmup.live_shader_paths()
	_check(not live.is_empty(), "warmup list is non-empty")
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 4242)
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	var mats := ShaderWarmup.collect_materials(view, null)
	_check(mats.size() >= 6, "warmup materials cover floor/wall/fog/prop/AO/door (got %d)" % mats.size())
	_check(mats.has(view._floor_material), "warmup materials include the floor material")
	var has_cutaway := false
	for mat in mats:
		if mat is ShaderMaterial:
			var sh := (mat as ShaderMaterial).shader
			if sh != null and sh.resource_path == "res://scripts/view3d/wall_cutaway.gdshader":
				has_cutaway = true
	_check(has_cutaway, "warmup materials include wall_cutaway")
	_check(view.vfx != null and view.vfx.warmup_nodes().size() >= 4, "warmup covers the pooled VFX meshes")
	_check(ShaderWarmup.should_skip(), "warmup skips headless")
	root.remove_child(view)
	view.queue_free()
	await process_frame
