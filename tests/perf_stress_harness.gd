# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const BUDGET_MEDIAN_USEC: int = 8000
const STATIC_PLATEAU_MB: float = 1.0
const STATIC_CAP_MB: float = 220.0
const PUMP_FRAMES: int = 60
const UNLOAD_FRAMES: int = 5
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[PERF] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _static_mb() -> float:
	return float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0


func _build_op09() -> Dictionary:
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
	return {"map": m, "world": w}


func _run_sim_pass() -> Dictionary:
	var built := _build_op09()
	var m: GreyboxMap = built["map"]
	var w := built["world"] as SimWorld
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
	# NEGATIVE CONTROL ONLY (scratch branch): leak one orphan per pass.
	var leak := Node.new()
	root.add_child(leak)
	root.remove_child(leak)
	return {"hash": w.state_hash(), "median_usec": median, "ticks": w.tick}


func _run_frame_pump() -> Dictionary:
	var built := _build_op09()
	var m: GreyboxMap = built["map"]
	var w := built["world"] as SimWorld
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	view.set_active(true)
	view.sync_from_world(w, 0, 0)
	var orphans_before := _orphans()
	var mem_before := _static_mb()
	var frame_times: Array[float] = []
	var draws := 0
	for i in range(PUMP_FRAMES):
		await process_frame
		frame_times.append(float(Performance.get_monitor(Performance.TIME_PROCESS)))
		draws = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var orphans_after := _orphans()
	var mem_after := _static_mb()
	root.remove_child(view)
	view.queue_free()
	for i in range(UNLOAD_FRAMES):
		await process_frame
	var orphans_unloaded := _orphans()
	var mem_unloaded := _static_mb()
	frame_times.sort()
	var p50_ms := float(frame_times[frame_times.size() / 2]) * 1000.0
	return {"orphans_before": orphans_before, "orphans_after": orphans_after, "orphans_unloaded": orphans_unloaded, "mem_before": mem_before, "mem_after": mem_after, "mem_unloaded": mem_unloaded, "draws": draws, "time_process_p50_ms": p50_ms}


func _run() -> void:
	var orphans_pre := _orphans()
	var mem_pre := _static_mb()
	var a := _run_sim_pass()
	var orphans_a := _orphans()
	var mem_a := _static_mb()
	var b := _run_sim_pass()
	var orphans_b := _orphans()
	var mem_b := _static_mb()
	var hash_ok := String(a["hash"]) == String(b["hash"]) and int(a["ticks"]) == 600
	var med := int(a["median_usec"])
	var med_b := int(b["median_usec"])
	var budget_ok := med <= BUDGET_MEDIAN_USEC
	var budget_b_ok := med_b <= BUDGET_MEDIAN_USEC
	_check("op09_600tick_determinism", hash_ok, "ticks=%d" % int(a["ticks"]))
	_check("op09_600tick_latency", budget_ok, "median_usec=%d budget=%d" % [med, BUDGET_MEDIAN_USEC])
	_check("op09_600tick_latency_b", budget_b_ok, "median_b_usec=%d budget=%d" % [med_b, BUDGET_MEDIAN_USEC])
	_check("op09_orphans_zero", orphans_b == 0 and (orphans_b - orphans_a) == 0, "orphans_pre=%d orphans_a=%d orphans_b=%d" % [orphans_pre, orphans_a, orphans_b])
	_check("op09_static_plateau", (mem_b - mem_a) <= STATIC_PLATEAU_MB, "mem_pre_mb=%.2f mem_a_mb=%.2f mem_b_mb=%.2f delta_mb=%.2f" % [mem_pre, mem_a, mem_b, mem_b - mem_a])
	_check("op09_static_cap", mem_b < STATIC_CAP_MB, "mem_b_mb=%.1f cap_mb=%.1f" % [mem_b, STATIC_CAP_MB])
	var pump := await _run_frame_pump()
	_check("op09_pump_orphans_unload", int(pump["orphans_unloaded"]) == int(pump["orphans_before"]), "orphans_before=%d orphans_after=%d orphans_unloaded=%d mem_before_mb=%.2f mem_after_mb=%.2f mem_unloaded_mb=%.2f" % [int(pump["orphans_before"]), int(pump["orphans_after"]), int(pump["orphans_unloaded"]), float(pump["mem_before"]), float(pump["mem_after"]), float(pump["mem_unloaded"])])
	print("[PERF] RESULT %s failures=%d median_usec=%d median_b_usec=%d orphans=%d mem_mb=%.1f mem_delta_mb=%.2f draws=%d time_process_p50_ms=%.2f" % ["PASS" if _failures == 0 else "FAIL", _failures, med, med_b, orphans_b, mem_b, mem_b - mem_a, int(pump["draws"]), float(pump["time_process_p50_ms"])])
	quit(1 if _failures > 0 else 0)
