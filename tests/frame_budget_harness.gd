# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-A (fixes P-M1, P-M2; D1): headless frame-budget harness.
#
# Same pattern as tests/perf_stress_harness.gd (SceneTree script,
# _check() plumbing, "[FRAMEBUDGET] RESULT PASS|FAIL" + quit(1) on
# failure, gated in CI by tools/ci_gate.sh on that marker). Loads the
# planning scene, steps 60 frames, tears it down, and asserts the
# frame-budget quantities that are meaningful headless:
#   - OBJECT_ORPHAN_NODE_COUNT == 0 after teardown, and no leak
#     across the load/unload cycle (orphans after == orphans before);
#   - MEMORY_STATIC plateau across the cycle (<= 1 MiB growth) and
#     below the 220 MB cap;
#   - the FrameTelemetry sampler itself produces a 1 Hz snapshot with
#     live CPU-side values, and reports gpu_ms as n/a headless (the
#     dummy renderer measures 0 GPU cost — the GPU verdict is
#     device-QA only, per C11).
#
# GPU / draw-call budgets are EXCLUDED headless by design: under the
# dummy renderer RENDER_TOTAL_DRAW_CALLS_IN_FRAME reads 0 and GPU time
# is 0 by construction, so asserting them here would pass vacuously.
# They are printed when available and asserted on device (PF-H).
extends SceneTree


const PUMP_FRAMES: int = 60
const UNLOAD_FRAMES: int = 5
const STATIC_PLATEAU_MB: float = 1.0
const STATIC_CAP_MB: float = 220.0
const TELEMETRY_MAX_FRAMES: int = 600

var _failures := 0
var _telemetry_snapshot: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[FRAMEBUDGET] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _static_mb() -> float:
	return float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0


func _on_telemetry_snapshot(snapshot: Dictionary) -> void:
	_telemetry_snapshot = snapshot.duplicate()


func _run() -> void:
	var orphans_pre := _orphans()
	var mem_pre := _static_mb()
	var packed := load("res://scenes/planning.tscn") as PackedScene
	_check("framebudget_scene_loads", packed != null, "planning.tscn")
	if packed == null:
		print("[FRAMEBUDGET] RESULT FAIL failures=%d" % _failures)
		quit(1)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	for i in range(PUMP_FRAMES):
		await process_frame
	var orphans_loaded := _orphans()
	var mem_loaded := _static_mb()
	# Drive the sampler directly: a dedicated FrameTelemetry node with
	# sampling forced on (the planning scene's own telemetry stays
	# dormant headless — no --frame-hud arg in CI).
	var telemetry := FrameTelemetry.new()
	root.add_child(telemetry)
	telemetry.snapshot_ready.connect(_on_telemetry_snapshot)
	var started := telemetry.set_enabled(true)
	var waited := 0
	# set_enabled() refuses on non-debug builds by design; in that case
	# the telemetry probe is skipped (not failed) — CI runs the editor
	# binary, which is a debug build, so the probe runs there.
	while started and _telemetry_snapshot.is_empty() and waited < TELEMETRY_MAX_FRAMES:
		await process_frame
		waited += 1
	var snap := _telemetry_snapshot.duplicate()
	telemetry.set_enabled(false)
	root.remove_child(telemetry)
	telemetry.queue_free()
	# Teardown: the load/unload cycle must not leak nodes or memory.
	root.remove_child(inst)
	inst.queue_free()
	for i in range(UNLOAD_FRAMES):
		await process_frame
	var orphans_unloaded := _orphans()
	var mem_unloaded := _static_mb()
	_check("framebudget_orphans_zero", orphans_unloaded == 0, "orphans_pre=%d orphans_loaded=%d orphans_unloaded=%d" % [orphans_pre, orphans_loaded, orphans_unloaded])
	_check("framebudget_orphans_no_leak", orphans_unloaded == orphans_pre, "orphans_pre=%d orphans_unloaded=%d" % [orphans_pre, orphans_unloaded])
	_check("framebudget_static_plateau", (mem_unloaded - mem_pre) <= STATIC_PLATEAU_MB, "mem_pre_mb=%.2f mem_loaded_mb=%.2f mem_unloaded_mb=%.2f delta_mb=%.2f" % [mem_pre, mem_loaded, mem_unloaded, mem_unloaded - mem_pre])
	_check("framebudget_static_cap", mem_unloaded < STATIC_CAP_MB, "mem_unloaded_mb=%.1f cap_mb=%.1f" % [mem_unloaded, STATIC_CAP_MB])
	if OS.is_debug_build():
		_check("framebudget_telemetry_started", started, "set_enabled(true) on a debug/headless build")
		_check("framebudget_telemetry_snapshot", not snap.is_empty(), "waited_frames=%d" % waited)
		if not snap.is_empty():
			_check("framebudget_telemetry_fps_live", float(snap.get("fps", 0.0)) > 0.0, "fps=%.1f" % float(snap.get("fps", 0.0)))
			_check("framebudget_telemetry_frame_ms_live", float(snap.get("frame_ms_p50", 0.0)) >= 0.0 and int(snap.get("spikes_gt_12ms", -1)) >= 0, "frame_ms_p50=%.2f spikes=%d" % [float(snap.get("frame_ms_p50", 0.0)), int(snap.get("spikes_gt_12ms", 0))])
			# Headless GPU time is 0 by construction (dummy renderer): the
			# sampler must report n/a, never a silent 0 as a measurement.
			_check("framebudget_telemetry_gpu_na", float(snap.get("gpu_ms", 0.0)) < 0.0, "gpu_ms=%s" % str(snap.get("gpu_ms", "?")))
	else:
		print("[FRAMEBUDGET] telemetry checks skipped: not a debug build")
	var gpu_text := "n/a"
	if not snap.is_empty() and float(snap.get("gpu_ms", -1.0)) >= 0.0:
		gpu_text = "%.2f" % float(snap.get("gpu_ms", 0.0))
	var fps_text := 0.0
	var p50_text := 0.0
	if not snap.is_empty():
		fps_text = float(snap.get("fps", 0.0))
		p50_text = float(snap.get("frame_ms_p50", 0.0))
	print("[FRAMEBUDGET] RESULT %s failures=%d orphans=%d orphans_pre=%d mem_mb=%.1f mem_delta_mb=%.2f frames=%d fps=%.1f frame_ms_p50=%.2f gpu_ms=%s" % [
		"PASS" if _failures == 0 else "FAIL",
		_failures, orphans_unloaded, orphans_pre, mem_unloaded, mem_unloaded - mem_pre,
		PUMP_FRAMES, fps_text, p50_text, gpu_text,
	])
	quit(1 if _failures > 0 else 0)
