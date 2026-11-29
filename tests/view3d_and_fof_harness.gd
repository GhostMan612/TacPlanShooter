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
		_check("sheet_exists_%s" % name, ResourceLoader.exists(path), path)
		if not ResourceLoader.exists(path):
			continue
		var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
		_check("sheet_size_%s" % name, tex != null and tex.get_width() == 512 and tex.get_height() == 64)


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
	view.free()
