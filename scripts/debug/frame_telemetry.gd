# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-A (fixes P-M1, P-M2; D1): frame-budget telemetry sampler.
#
# The only runtime Performance. sampler in the game. Telemetry stays in
# scripts/debug/ — no Performance. call exists in runtime scripts outside
# this directory (tests/perf_stress_harness.gd uses it test-only).
#
# Sampling shape (why not just TIME_PROCESS): TIME_PROCESS is a 1 Hz
# rolling max and cannot see individual > 12 ms spikes, so per-frame
# timing is taken directly with Time.get_ticks_usec() and the p50/p95/max
# + spike count are computed from that window. The 1 Hz snapshot adds
# the CPU-side safe core: TIME_FPS, TIME_PROCESS, TIME_PHYSICS_PROCESS,
# RENDER_TOTAL_DRAW_CALLS_IN_FRAME, OBJECT_ORPHAN_NODE_COUNT,
# MEMORY_STATIC.
#
# GPU (C11, Step 0 PENDING — no device run exists yet): the GPU timer
# (viewport_set_measure_render_time) is a RenderingDevice-path feature
# and may return 0 / a constant under gl_compatibility. The probe below
# implements the audit's decision rule in code instead of assuming an
# outcome: while the verdict is pending, the GPU time is read every
# frame; if 60 consecutive readings are exactly identical (0.0, or any
# stuck constant) the timer is declared unavailable, gpu_ms is reported
# as -1.0 ("n/a") and the HUD omits the GPU row / the logger writes
# "n/a". A varying non-zero reading declares it live (< 10 ms budget).
# A silent 0 is never presented as a measurement.
#
# PF-G (thermal leg) consumes this node: snapshot dictionaries carry
# gpu_ms (-1.0 when unavailable) and governor_tier; SimClock.current_tier
# is the tier source. No network, no upload, no analytics SDK — local,
# on-device, opt-in diagnostics only (see docs/FRAME-BUDGETS.md and
# docs/PRIVACY-POLICY.md).
class_name FrameTelemetry
extends Node


signal snapshot_ready(snapshot: Dictionary)

const SNAPSHOT_INTERVAL_USEC: int = 1000000
const MAX_WINDOW_SAMPLES: int = 600
const SPIKE_THRESHOLD_MS: float = 12.0
const GPU_PROBE_FRAMES: int = 60
const GPU_VARY_EPSILON_MS: float = 0.001

# Warn thresholds (Pack 1 + C6 100 target / 150 hard ceiling).
const DRAWS_AMBER: int = 100
const DRAWS_RED: int = 150
const CPU_AMBER_MS: float = 6.0
const GPU_RED_MS: float = 10.0

# Sentinel: gpu_ms == GPU_UNAVAILABLE means "n/a", never a measurement.
const GPU_UNAVAILABLE: float = -1.0

var enabled: bool = false
var gpu_available: bool = false
var snapshot: Dictionary = {}

var _last_usec: int = 0
var _window_start_usec: int = 0
var _frame_samples_us: Array[int] = []
var _frames_total: int = 0
var _snapshot_count: int = 0
var _gpu_verdict_pending: bool = true
var _gpu_probe_frames: int = 0
var _gpu_first_value_ms: float = 0.0
var _gpu_seen_varying: bool = false
var _gpu_last_ms: float = GPU_UNAVAILABLE
var _logger: FrameTelemetryLogger = null


static func should_enable() -> bool:
	if not OS.is_debug_build():
		return false
	for arg in OS.get_cmdline_user_args():
		if arg == "--frame-hud":
			return true
	var settings := ThemeManager.load_settings()
	return bool(settings.get("frame_hud", false))


func _ready() -> void:
	set_process(false)


# Explicit enable/disable. Refuses on release builds: the HUD/telemetry
# can never be switched on in a release export, even by mistake.
func set_enabled(on: bool) -> bool:
	if on and not OS.is_debug_build():
		return false
	if on == enabled:
		return enabled
	enabled = on
	if enabled:
		_reset_state()
		set_process(true)
		_logger = FrameTelemetryLogger.new()
		_logger.start(self, _scene_name())
	else:
		set_process(false)
		if _logger != null:
			_logger.stop()
			_logger = null
		_disable_gpu_probe()
	return enabled


func is_sampling() -> bool:
	return enabled


func get_snapshot() -> Dictionary:
	return snapshot.duplicate()


func get_frame_stats() -> Dictionary:
	return _compute_frame_stats()


func get_gpu_ms() -> float:
	return _gpu_last_ms if gpu_available else GPU_UNAVAILABLE


func gpu_ms_text() -> String:
	if not gpu_available:
		return "n/a"
	return "%.2f" % _gpu_last_ms


func get_governor_tier() -> StringName:
	var clock := get_node_or_null("/root/SimClock")
	if clock != null:
		return StringName(clock.current_tier)
	return &"unknown"


func _reset_state() -> void:
	_last_usec = 0
	_window_start_usec = 0
	_frame_samples_us.clear()
	_frames_total = 0
	_snapshot_count = 0
	snapshot = {}
	gpu_available = false
	_gpu_verdict_pending = true
	_gpu_probe_frames = 0
	_gpu_first_value_ms = 0.0
	_gpu_seen_varying = false
	_gpu_last_ms = GPU_UNAVAILABLE
	_enable_gpu_probe()


func _scene_name() -> String:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return String(tree.current_scene.name)
	return "headless"


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _window_start_usec == 0:
		_window_start_usec = now
	if _last_usec > 0:
		var frame_us := now - _last_usec
		# Guard against pauses / hitches in the clock itself (suspend,
		# debugger break): a > 1 s "frame" is not a frame.
		if frame_us > 0 and frame_us < 1000000:
			_frame_samples_us.append(frame_us)
			if _frame_samples_us.size() > MAX_WINDOW_SAMPLES:
				_frame_samples_us.remove_at(0)
			_frames_total += 1
	_last_usec = now
	if _gpu_verdict_pending:
		_probe_gpu_frame()
	if now - _window_start_usec >= SNAPSHOT_INTERVAL_USEC:
		_emit_snapshot(now)


func _compute_frame_stats() -> Dictionary:
	if _frame_samples_us.is_empty():
		return {
			"frame_ms_p50": 0.0, "frame_ms_p95": 0.0, "frame_ms_max": 0.0,
			"spikes_gt_12ms": 0, "frames": 0,
		}
	var sorted := _frame_samples_us.duplicate()
	sorted.sort()
	var n := sorted.size()
	var p50 := float(sorted[int(n * 0.5)]) / 1000.0
	var p95_idx := mini(int(ceil(n * 0.95)) - 1, n - 1)
	var p95 := float(sorted[p95_idx]) / 1000.0
	var mx := float(sorted[n - 1]) / 1000.0
	var spikes := 0
	for us in sorted:
		if float(us) / 1000.0 > SPIKE_THRESHOLD_MS:
			spikes += 1
	return {
		"frame_ms_p50": p50, "frame_ms_p95": p95, "frame_ms_max": mx,
		"spikes_gt_12ms": spikes, "frames": n,
	}


func _emit_snapshot(now_usec: int) -> void:
	var stats := _compute_frame_stats()
	var gpu_ms := get_gpu_ms()
	snapshot = {
		"t_s": _snapshot_count + 1,
		"fps": float(Performance.get_monitor(Performance.TIME_FPS)),
		"frame_ms_p50": float(stats["frame_ms_p50"]),
		"frame_ms_p95": float(stats["frame_ms_p95"]),
		"frame_ms_max": float(stats["frame_ms_max"]),
		"spikes_gt_12ms": int(stats["spikes_gt_12ms"]),
		"cpu_ms": float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0,
		"physics_ms": float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0,
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"static_mb": float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0,
		"gpu_ms": gpu_ms,
		"governor_tier": get_governor_tier(),
		"max_fps": Engine.max_fps,
	}
	_snapshot_count += 1
	_frame_samples_us.clear()
	_window_start_usec = now_usec
	if _logger != null:
		_logger.write_snapshot(snapshot)
	snapshot_ready.emit(snapshot)


func _viewport_rid() -> RID:
	var vp := get_viewport()
	if vp == null:
		return RID()
	return vp.get_viewport_rid()


func _enable_gpu_probe() -> void:
	if not RenderingServer.has_method("viewport_set_measure_render_time"):
		_gpu_verdict_pending = false
		return
	var rid := _viewport_rid()
	if rid.is_valid():
		RenderingServer.viewport_set_measure_render_time(rid, true)


func _disable_gpu_probe() -> void:
	if RenderingServer.has_method("viewport_set_measure_render_time"):
		var rid := _viewport_rid()
		if rid.is_valid():
			RenderingServer.viewport_set_measure_render_time(rid, false)
	_gpu_verdict_pending = false


func _probe_gpu_frame() -> void:
	if not RenderingServer.has_method("viewport_get_measured_render_time_gpu"):
		_gpu_verdict_pending = false
		return
	var rid := _viewport_rid()
	if not rid.is_valid():
		return
	var v_ms := float(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	if _gpu_probe_frames == 0:
		_gpu_first_value_ms = v_ms
	elif absf(v_ms - _gpu_first_value_ms) > GPU_VARY_EPSILON_MS:
		_gpu_seen_varying = true
	_gpu_probe_frames += 1
	if _gpu_seen_varying and v_ms > 0.0:
		# Live timer: varying, non-zero readings.
		gpu_available = true
		_gpu_last_ms = v_ms
		_gpu_verdict_pending = false
		return
	if _gpu_probe_frames >= GPU_PROBE_FRAMES:
		# 60 consecutive identical readings (0.0, or any stuck
		# constant): the timer is not measuring under this renderer.
		# Report n/a — never the stuck value as a measurement.
		gpu_available = false
		_gpu_last_ms = GPU_UNAVAILABLE
		_gpu_verdict_pending = false
		_disable_gpu_probe()
		return
	_gpu_last_ms = v_ms if v_ms > 0.0 else GPU_UNAVAILABLE
