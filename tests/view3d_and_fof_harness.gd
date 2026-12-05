# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const SHEETS: Array[String] = [
	"op_pointman_8dir",
	"op_breacher_8dir",
	"op_shield_8dir",
	"op_tech_8dir",
	"hostile_sentry_8dir",
	"hostage_8dir",
]


var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[VIEW3D_FOF] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_sheets()
	_test_gizmo()
	_test_hostage_3d()
	print("[VIEW3D_FOF] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_sheets() -> void:
	for name in SHEETS:
		var path := "res://assets/sprites/8dir/%s.png" % name
		var f := FileAccess.open(path, FileAccess.READ)
		_check("sheet_exists_%s" % name, f != null, path)
		if f == null:
			continue
		var head := f.get_buffer(24)
		f.close()
		var sig_ok: bool = head.size() == 24
		if sig_ok:
			var expected: Array[int] = [137, 80, 78, 71, 13, 10, 26, 10]
			for i in range(8):
				if int(head[i]) != expected[i]:
					sig_ok = false
					break
		var w := (int(head[16]) << 24) | (int(head[17]) << 16) | (int(head[18]) << 8) | int(head[19])
		var h := (int(head[20]) << 24) | (int(head[21]) << 16) | (int(head[22]) << 8) | int(head[23])
		_check("sheet_size_%s" % name, sig_ok and w == 512 and h == 64, "%dx%d" % [w, h])


func _test_gizmo() -> void:
	var g := FofConeGizmo.new()
	root.add_child(g)
	g.set_target(Vector2i(5, 5), -1)
	_check("gizmo_visible", g.visible)
	_check("gizmo_reset_snap", g.snap_bearing_from_world(g.position + Vector2(2, 2)) == -1)
	_check("gizmo_snap_east", g.snap_bearing_from_world(g.position + Vector2(80, 0)) == 0)
	_check("gizmo_snap_south", g.snap_bearing_from_world(g.position + Vector2(0, 80)) == 90)
	_check("gizmo_snap_west", g.snap_bearing_from_world(g.position + Vector2(-80, 0)) == 180)
	g.set_target(RoutePlanner.NO_CELL, -1)
	_check("gizmo_hide_no_cell", not g.visible and g.snap_bearing_from_world(g.position + Vector2(80, 0)) == -1)
	g.queue_free()


func _test_hostage_3d() -> void:
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 7788)
	w.add_hostage(0, Vector2i(4, 4), 0)
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(1024, 768))
	view.sync_from_world(w, 0, 0)
	var key := 10000
	_check("hostage_actor_created", view._actors.has(key))
	if view._actors.has(key):
		var node := view._actors[key] as Node3D
		_check("hostage_actor_visible", node != null and node.visible)
	view.queue_free()
