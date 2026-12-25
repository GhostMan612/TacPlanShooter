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


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[GT4_FEATURES] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	if _started:
		return
	_started = true
	await _test_projected_decals()
	_test_stage2_android_thermal()
	await _test_accesskit_and_artifacts()
	print("[GT4_FEATURES] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_projected_decals() -> void:
	var defaults: Dictionary = ThemeManager.default_settings()
	_check(bool(defaults.get("use_projected_decals", false)), "ThemeManager default_settings enables use_projected_decals")
	var m: GreyboxMap = MapLoader.load_from_json("res://data/maps/op05_penthouse_lock.json")
	_check(m != null and m.floor_count >= 2, "op05_penthouse_lock loads with >= 2 floors")
	var w: SimWorld = SimWorld.new()
	w.setup(m, 4801)
	var view: WorldView3D = WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	await process_frame
	var decals: CombatDecals3D = view.decals
	_check(decals != null, "WorldView3D creates CombatDecals3D")
	if decals == null:
		root.remove_child(view)
		view.queue_free()
		await process_frame
		return
	_check(CombatDecals3D.PROJECTED_POOL_CAP == 24, "CombatDecals3D pre-allocates 24 projected Decals")
	var tex: ImageTexture = decals.shared_scorch_texture()
	_check(tex != null and tex.get_width() == 64 and tex.get_height() == 64, "shared procedural scorch texture is 64x64")
	var pool_ok: bool = decals.decal_at(24) == null
	var shared_tex_ok: bool = tex != null
	for i in range(CombatDecals3D.PROJECTED_POOL_CAP):
		var d: Decal = decals.decal_at(i)
		if d == null or d.visible:
			pool_ok = false
		if d == null or d.texture_albedo != tex:
			shared_tex_ok = false
	_check(pool_ok, "all 24 pooled Decal nodes exist and start hidden")
	_check(shared_tex_ok, "all 24 pooled Decal nodes share one procedural ImageTexture")
	_check(decals.active_projected_count() == 0, "active_projected_count starts at 0")
	var mask0: int = CombatDecals3D.floor_decal_mask(0)
	var mask1: int = CombatDecals3D.floor_decal_mask(1)
	var layers0: int = CombatDecals3D.floor_geometry_layers(0)
	var layers1: int = CombatDecals3D.floor_geometry_layers(1)
	_check((mask0 & mask1) == 0 and mask0 != 0 and mask1 != 0, "Floor 0 and Floor 1 decal masks are disjoint")
	_check((layers0 & 1) != 0 and (layers0 & mask0) != 0 and (layers0 & mask1) == 0, "Floor 0 geometry accepts Layer 1 + Floor 0 decals only")
	_check((layers1 & 1) != 0 and (layers1 & mask1) != 0 and (layers1 & mask0) == 0, "Floor 1 geometry accepts Layer 1 + Floor 1 decals only")
	var floor0_node: VisualInstance3D = view.find_child("FloorPlates0", true, false) as VisualInstance3D
	var walls0_node: VisualInstance3D = view.find_child("Walls0", true, false) as VisualInstance3D
	var floor1_node: VisualInstance3D = view.find_child("FloorPlates1", true, false) as VisualInstance3D
	var walls1_node: VisualInstance3D = view.find_child("Walls1", true, false) as VisualInstance3D
	_check(floor0_node != null and floor0_node.layers == layers0, "FloorPlates0 uses floor_geometry_layers(0)")
	_check(walls0_node != null and walls0_node.layers == layers0, "Walls0 uses floor_geometry_layers(0)")
	_check(floor1_node != null and floor1_node.layers == layers1, "FloorPlates1 uses floor_geometry_layers(1)")
	_check(walls1_node != null and walls1_node.layers == layers1, "Walls1 uses floor_geometry_layers(1)")
	decals.stamp_breach(Vector3(3.0, 0.0, 3.0), 0)
	_check(decals.active_projected_count() == 2, "Floor 0 breach activates 2 projected Decals")
	_check(decals.decal_at(0).visible and decals.decal_at(0).cull_mask == mask0, "Floor 0 breach decal targets Floor 0 mask")
	decals.stamp_breach(Vector3(3.0, 3.2, 3.0), 1)
	_check(decals.active_projected_count() == 4, "Floor 1 breach activates 2 more projected Decals")
	_check(decals.decal_at(2).visible and decals.decal_at(2).cull_mask == mask1, "Floor 1 breach decal targets Floor 1 mask")
	var fallback_mesh: VisualInstance3D = decals.get_node_or_null("ScorchAndBrass") as VisualInstance3D
	_check(fallback_mesh != null and not fallback_mesh.visible, "fallback MultiMesh hidden while projected decals enabled")
	decals.set_use_projected_decals(false)
	_check(decals.active_projected_count() == 0 and not decals.decal_at(0).visible, "disabling projected decals hides pooled Decals")
	_check(fallback_mesh != null and fallback_mesh.visible and decals.count_stamps() == 4, "disabling projected decals reveals synchronized fallback MultiMesh")
	decals.set_use_projected_decals(true)
	_check(decals.active_projected_count() == 4 and decals.decal_at(0).visible and not fallback_mesh.visible, "re-enabling projected decals restores pooled Decals")
	decals.clear()
	_check(decals.active_projected_count() == 0 and decals.count_stamps() == 0 and not decals.decal_at(0).visible, "clear() resets both projected and fallback decal pools")
	root.remove_child(view)
	view.queue_free()
	await process_frame


func _ensure_thermal_autoloads() -> void:
	if root.get_node_or_null("EventBus") == null:
		var eb: Node = (load("res://scripts/autoload/event_bus.gd") as GDScript).new() as Node
		eb.name = "EventBus"
		root.add_child(eb)
	if root.get_node_or_null("ThermalSource") == null:
		var ts: Node = (load("res://scripts/autoload/thermal_source.gd") as GDScript).new() as Node
		ts.name = "ThermalSource"
		root.add_child(ts)
	if root.get_node_or_null("SimClock") == null:
		var sc: Node = (load("res://scripts/autoload/sim_clock.gd") as GDScript).new() as Node
		sc.name = "SimClock"
		root.add_child(sc)


func _test_stage2_android_thermal() -> void:
	_ensure_thermal_autoloads()
	var thermal: Node = root.get_node_or_null("/root/ThermalSource")
	var clock: Node = root.get_node_or_null("/root/SimClock")
	_check(thermal != null and clock != null, "ThermalSource and SimClock autoloads present")
	if thermal == null or clock == null:
		return
	thermal.call("clear_override")
	thermal.call("clear_os_thermal_provider")
	_check(int(thermal.call("map_android_thermal_status", -1)) == -1, "OS thermal -1 maps to unavailable (-1)")
	_check(int(thermal.call("map_android_thermal_status", 0)) == int(thermal.get("STATE_NORMAL")), "OS thermal 0 (NONE) maps to STATE_NORMAL")
	_check(int(thermal.call("map_android_thermal_status", 1)) == int(thermal.get("STATE_ELEVATED")), "OS thermal 1 (LIGHT) maps to STATE_ELEVATED")
	_check(int(thermal.call("map_android_thermal_status", 2)) == int(thermal.get("STATE_WARNING")), "OS thermal 2 (MODERATE) maps to STATE_WARNING")
	_check(int(thermal.call("map_android_thermal_status", 3)) == int(thermal.get("STATE_CRITICAL")), "OS thermal 3 (SEVERE) maps to STATE_CRITICAL")
	_check(int(thermal.call("map_android_thermal_status", 4)) == int(thermal.get("STATE_CRITICAL")), "OS thermal 4 (CRITICAL) maps to STATE_CRITICAL")
	_check(int(thermal.call("map_android_thermal_status", 5)) == int(thermal.get("STATE_CRITICAL")), "OS thermal 5 (EMERGENCY) maps to STATE_CRITICAL")
	_check(int(thermal.call("map_android_thermal_status", 6)) == int(thermal.get("STATE_CRITICAL")), "OS thermal 6 (SHUTDOWN) maps to STATE_CRITICAL")
	clock.call("start_execution")
	_check(Engine.max_fps == 60, "execution starts at 60 FPS before OS thermal event")
	var raw_box: Array[int] = [3]
	thermal.call("set_os_thermal_provider", func() -> int: return raw_box[0])
	_check(int(thermal.call("current_state")) == int(thermal.get("STATE_CRITICAL")), "OS status 3 drives ThermalSource to STATE_CRITICAL")
	_check(String(thermal.get("active_source")) == "android_os", "active_source switches to android_os")
	_check(Engine.max_fps == 30, "OS thermal transition auto-caps Engine.max_fps to 30 mid-execution")
	_check(StringName(clock.get("current_tier")) == &"thermal", "SimClock tier switches to thermal automatically")
	_check(is_equal_approx(float(clock.get("last_scaling_3d_scale")), 0.75), "SimClock applies 0.75 scaling_3d_scale under OS thermal")
	var dbg: Dictionary = thermal.call("get_debug_status")
	_check(int(dbg.get("os_thermal_state", -9)) == int(thermal.get("STATE_CRITICAL")) and int(dbg.get("os_raw_status", -9)) == 3, "debug status reports os_thermal_state and os_raw_status")
	raw_box[0] = 0
	thermal.call("poll_os_thermal")
	_check(int(thermal.call("current_state")) == int(thermal.get("STATE_NORMAL")), "OS status 0 restores STATE_NORMAL")
	_check(Engine.max_fps == 60 and StringName(clock.get("current_tier")) == &"nominal", "OS cool-down auto-restores 60 FPS nominal tier")
	_check(is_equal_approx(float(clock.get("last_scaling_3d_scale")), 1.0), "OS cool-down restores 1.0 scaling_3d_scale")
	raw_box[0] = -1
	thermal.call("poll_os_thermal")
	_check(String(thermal.get("active_source")) != "android_os", "OS status -1 cleanly falls back to Stage-1 proxy source")
	thermal.call("clear_os_thermal_provider")
	var dbg_after: Dictionary = thermal.call("get_debug_status")
	_check(int(dbg_after.get("os_thermal_state", 0)) == -1 and String(thermal.get("active_source")) != "android_os", "clear_os_thermal_provider restores Stage-1 fallback")
	clock.call("reset_to_planning")


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_buttons(child, out)


func _test_accesskit_and_artifacts() -> void:
	var packed: PackedScene = load("res://scenes/planning.tscn") as PackedScene
	_check(packed != null, "planning.tscn loads for AccessKit check")
	if packed != null:
		var inst: Node = packed.instantiate()
		root.add_child(inst)
		await process_frame
		await process_frame
		var tool_bar: Node = inst.find_child("PlanningTools", true, false)
		var action_bar: Node = inst.find_child("ActionBar", true, false)
		var node_menu: Node = inst.find_child("NodeMenu", true, false)
		var status_lbl: Control = inst.find_child("Status", true, false) as Control
		var squads_row: Node = inst.find_child("Squads", true, false)
		_check(tool_bar != null and action_bar != null and node_menu != null, "planning HUD containers exist")
		var tool_btns: Array[Button] = []
		if tool_bar != null:
			_collect_buttons(tool_bar, tool_btns)
		var tool_ok: bool = not tool_btns.is_empty()
		for b in tool_btns:
			if b.accessibility_name.strip_edges().is_empty() or b.accessibility_description.strip_edges().is_empty():
				tool_ok = false
		_check(tool_ok, "PlanningTools buttons expose non-empty AccessKit name & description (%d)" % tool_btns.size())
		var action_btns: Array[Button] = []
		if action_bar != null:
			_collect_buttons(action_bar, action_btns)
		var action_ok: bool = not action_btns.is_empty()
		for b in action_btns:
			if b.accessibility_name.strip_edges().is_empty() or b.accessibility_description.strip_edges().is_empty():
				action_ok = false
		_check(action_ok, "ActionBar buttons expose non-empty AccessKit name & description (%d)" % action_btns.size())
		var menu_btns: Array[Button] = []
		if node_menu != null:
			_collect_buttons(node_menu, menu_btns)
		var menu_ok: bool = not menu_btns.is_empty()
		for b in menu_btns:
			if b.accessibility_name.strip_edges().is_empty() or b.accessibility_description.strip_edges().is_empty():
				menu_ok = false
		_check(menu_ok, "NodeMenu buttons expose non-empty AccessKit name & description (%d)" % menu_btns.size())
		_check(status_lbl != null and status_lbl.accessibility_live == AccessibilityServer.LIVE_POLITE and not status_lbl.accessibility_name.is_empty(), "Status label uses LIVE_POLITE AccessKit live region")
		var op_btns: Array[Button] = []
		var pill_ok: bool = false
		if squads_row != null:
			_collect_buttons(squads_row, op_btns)
			var pills_found: int = 0
			var pills_good: int = 0
			for child in squads_row.find_children("Status_*", "Label", true, false):
				var pill: Control = child as Control
				if pill != null:
					pills_found += 1
					if pill.accessibility_live == AccessibilityServer.LIVE_POLITE and not pill.accessibility_name.is_empty() and not pill.accessibility_description.is_empty():
						pills_good += 1
			pill_ok = pills_found > 0 and pills_found == pills_good
		var op_ok: bool = not op_btns.is_empty()
		for b in op_btns:
			if b.accessibility_name.strip_edges().is_empty() or b.accessibility_description.strip_edges().is_empty():
				op_ok = false
		_check(op_ok, "SquadHud operative buttons expose AccessKit name & description (%d)" % op_btns.size())
		_check(pill_ok, "SquadHud status pills expose LIVE_POLITE AccessKit metadata")
		root.remove_child(inst)
		inst.queue_free()
		await process_frame
		await process_frame
	_check(FileAccess.file_exists("res://docs/PERFETTO-ANDROID-PROFILING.md"), "docs/PERFETTO-ANDROID-PROFILING.md exists")
	_check(FileAccess.file_exists("res://android_plugin/tacplan_thermal/src/main/java/com/tacplan/thermal/TacPlanThermalPlugin.kt"), "Route B TacPlanThermalPlugin.kt exists")
	_check(FileAccess.file_exists("res://android_plugin/tacplan_thermal/build.gradle.kts"), "Route B build.gradle.kts exists")
	_check(FileAccess.file_exists("res://android_plugin/tacplan_thermal/src/main/AndroidManifest.xml"), "Route B AndroidManifest.xml exists")
