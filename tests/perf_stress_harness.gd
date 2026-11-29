# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const BUDGET_MEDIAN_USEC: int = 8000
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[PERF] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run_sim_pass() -> Dictionary:
	var m := MapLoader.load_from_json("res://data/maps/op09_signal_tower.json")
	var w := SimWorld.new()
	w.setup(m, 9001)
	var none: Array[AgentCommand] = []
	for i in range(4):
		w.add_operative(i, Vector2i(2 + i, 2), none, 0)
	var eid := 100
	for s in m.ai_spawns:
		var c := MapEditorValidator.cell_of(s.get("cell", []))
		var fl := int(s.get("floor", 0))
		if w.map_on_floor(fl).in_bounds(c):
			w.add_enemy(eid, c, StringName(String(s.get("archetype", "guard"))), float(s.get("facing_deg", 0.0)), fl)
			eid += 1
	var timings: Array[int] = []
	var segs := m.get_wall_segments()
	for t in range(600):
		var t0 := Time.get_ticks_usec()
		w.step()
		if (t % 10) == 0:
			var _poly := Visibility.compute_polygon(w.operatives[0].pos, segs, SimConstants.LOS_VERTEX_EPSILON_RAD)
		var dt_us := Time.get_ticks_usec() - t0
		timings.append(dt_us)
	timings.sort()
	var median := int(timings[timings.size() / 2])
	return {"hash": w.state_hash(), "median_usec": median, "ticks": w.tick}


func _run() -> void:
	var a := _run_sim_pass()
	var b := _run_sim_pass()
	var hash_ok := String(a["hash"]) == String(b["hash"]) and int(a["ticks"]) == 600
	var med := int(a["median_usec"])
	var budget_ok := med <= BUDGET_MEDIAN_USEC
	_check("op09_600tick_determinism", hash_ok, "ticks=%d" % int(a["ticks"]))
	_check("op09_600tick_latency", budget_ok, "median_usec=%d budget=%d" % [med, BUDGET_MEDIAN_USEC])
	print("[PERF] RESULT %s failures=%d median_usec=%d" % ["PASS" if _failures == 0 else "FAIL", _failures, med])
	quit(1 if _failures > 0 else 0)
