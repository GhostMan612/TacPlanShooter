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
	await _check_shared_materials_rebuild_stable()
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
		# PF-D: materials stay bounded with actors + routes populated.
		var mats_pop: Array = []
		_collect_view_materials(view, mats_pop)
		_check(mats_pop.size() <= 40, "3D-view materials bounded with actors + routes (%d)" % mats_pop.size())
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


func _count_nodes(n: Node) -> int:
	var total := 1
	for c in n.get_children():
		total += _count_nodes(c)
	return total


# Distinct StandardMaterial3D instances live under a node (via
# material_override on any GeometryInstance3D). ShaderMaterials (floor
# cutaway, fog overlay) are not counted here.
func _collect_view_materials(n: Node, out: Array) -> void:
	var gi := n as GeometryInstance3D
	if gi != null:
		var mo := gi.material_override
		if mo is StandardMaterial3D and not out.has(mo):
			out.append(mo)
	for c in n.get_children():
		_collect_view_materials(c, out)


func _check_shared_materials_rebuild_stable() -> void:
	# PF-D acceptance: a door-signature rebuild must not grow node or
	# material counts, and the 3D-view material count must stay bounded
	# regardless of actor/prop count. op09 is the largest map (40x28x3,
	# ~400 ecosystem props pre-fix) so it is the sharpest case.
	var m := MapLoader.load_from_json("res://data/maps/op09_signal_tower.json")
	var w := SimWorld.new()
	w.setup(m, 4242)
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	view.sync_from_world(w, 0, 0)
	await process_frame
	var nodes_a := _count_nodes(view)
	var mats_a: Array = []
	_collect_view_materials(view, mats_a)
	var props_a := view.ecosystem.prop_count
	view.rebuild()
	await process_frame
	view.rebuild()
	await process_frame
	var nodes_b := _count_nodes(view)
	var mats_b: Array = []
	_collect_view_materials(view, mats_b)
	var props_b := view.ecosystem.prop_count
	_check(nodes_b == nodes_a, "rebuild does not grow node count (%d -> %d)" % [nodes_a, nodes_b])
	_check(mats_b.size() == mats_a.size(), "rebuild does not grow distinct materials (%d -> %d)" % [mats_a.size(), mats_b.size()])
	_check(props_b == props_a, "ecosystem prop count stable across rebuilds (%d -> %d)" % [props_a, props_b])
	# Bounded-count budget (worst case, every site populated): WorldView3D
	# 9 (floor/prop/AO/3 doors/shadow/2 rings) + ecosystem 5 + drones 2 +
	# vehicles 2 + route 10 (line/5 nodes/4 beacons) + VFX 5 + decals 1
	# = 34. 40 leaves headroom; unbounded pre-fix growth was ~400+.
	_check(mats_b.size() <= 40, "3D-view StandardMaterial3D count bounded (got %d)" % mats_b.size())
	# PF-D acceptance, read straight from the source: the VFX pools went
	# from 40 per-node materials (8 tracer + 4 ring + 24 rubble + 4 glow)
	# to 5 shared ones.
	var vfx_src := FileAccess.get_file_as_string("res://scripts/view3d/vfx_3d.gd")
	var vfx_news := vfx_src.count("StandardMaterial3D.new()")
	_check(vfx_news <= 5, "vfx_3d.gd shares pool materials (StandardMaterial3D.new() x%d, was 40)" % vfx_news)
	root.remove_child(view)
	view.queue_free()
	await process_frame
