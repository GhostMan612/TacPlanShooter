# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-G (P-M9) stage 1 — thermal-signal source, PROXY ONLY.
# There is no OS thermal signal in Godot and no Android bridge in this
# repo, so stage 1 infers heat from sustained frame-time pressure and
# reports a latched WARNING state. The real signal (Android
# PowerManager.getCurrentThermalStatus() via a Godot Android plugin /
# Java singleton bridge) is stage 2 — specced in the PF-G PR body, not
# built here.
#
# Signal priority (PF-A plan contract):
#  1. GPU: rolling average of PF-A FrameTelemetry's 1 Hz gpu_ms snapshot
#     > 13.0 ms over >= 5 snapshots (10 s window). The snapshot is read
#     duck-typed (node named "FrameTelemetry" exposing a `get_gpu_ms()`
#     method, negative = n/a) so this file parses and runs with PF-A absent.
#     Until PF-A lands there is no such node and this path is inert.
#  2. CPU fallback (live today): sustained TIME_PROCESS pressure —
#     rolling average over 120 frames > 12.0 ms, read from the child
#     CpuProcessSampler (scripts/debug/cpu_process_sampler.gd) so the
#     Performance. call lives in scripts/debug/ per PF-A acceptance (5)
#     while the leg still works in release builds, where FrameTelemetry
#     never runs. TIME_PROCESS is a 1 Hz rolling max, so a sustained
#     average above the 12 ms spike/red line means every recent second
#     contained an over-budget frame. The 12 ms line (not 13) is
#     deliberate: it is the book's CPU-side red line, the same line
#     PF-A's HUD uses for spikes.
# Hysteresis: enter on sustained heat, exit only after 30 s of sustained
# cool-down (COOL_DOWN_SECONDS), so the cap never flaps every few
# seconds. The proxy only ever reports WARNING, never CRITICAL — the
# CRITICAL state is reserved for the stage-2 OS signal.
# Registered in project.godot BEFORE SimClock so SimClock._ready() can
# read the state on its first _apply_fps_cap().
extends Node


# Thermal states — same scale as PowerGovernor.THERMAL_WARNING (2).
const STATE_NORMAL := 0
const STATE_ELEVATED := 1
const STATE_WARNING := 2
const STATE_CRITICAL := 3

# PF-A plan, §9 PF-G change sketch: gpu_ms sustained > 13.0 ms.
const GPU_SUSTAINED_MS := 13.0
const GPU_WINDOW_SAMPLES := 10
const GPU_MIN_SAMPLES := 5
# CPU fallback: sustained TIME_PROCESS average above the 12 ms red line.
const CPU_SUSTAINED_MS := 12.0
const CPU_WINDOW_FRAMES := 120
# Hysteresis: sustained cool-down required before leaving thermal.
const COOL_DOWN_SECONDS := 30.0
# A gpu_ms snapshot older than this is stale — fall back to the CPU path.
const GPU_STALE_SECONDS := 5.0
# PF-A sampler cadence: one gpu_ms snapshot per second.
const GPU_SAMPLE_INTERVAL_SECONDS := 1.0

const FRAME_TELEMETRY_PATH := "res://scripts/debug/frame_telemetry.gd"
const CPU_SAMPLER_PATH := "res://scripts/debug/cpu_process_sampler.gd"

# Which signal is driving the current state: "gpu" or "cpu".
var active_source: String = "cpu"

var _gpu_samples: Array[float] = []
var _cpu_samples: Array[float] = []
var _gpu_sample_timer: float = 0.0
var _gpu_sample_age: float = 0.0
var _telemetry_node: Node = null
var _cpu_sampler: Node = null
var _latched_thermal: bool = false
var _cool_timer: float = 0.0
# Test / harness injection. -1 = no override; otherwise forces the
# reported state (SimClock re-evaluation test, device QA). The latch
# keeps updating underneath; clearing the override restores it.
var _override_state: int = -1


func _ready() -> void:
	# Own the CPU sampler as a child (see file header): the TIME_PROCESS
	# read lives in scripts/debug/ while the CPU thermal leg stays live
	# in release builds, where FrameTelemetry never runs. If the sampler
	# file is ever absent, the leg degrades to 0.0 instead of failing
	# to load — same duck-typed posture as the FrameTelemetry lookup.
	if ResourceLoader.exists(CPU_SAMPLER_PATH):
		var sampler_script: GDScript = load(CPU_SAMPLER_PATH) as GDScript
		if sampler_script != null:
			_cpu_sampler = sampler_script.new() as Node
			if _cpu_sampler != null:
				add_child(_cpu_sampler)


func _process(delta: float) -> void:
	var cpu_ms := _read_cpu_ms()
	var gpu_ms := -1.0
	_gpu_sample_timer += delta
	if _gpu_sample_timer >= GPU_SAMPLE_INTERVAL_SECONDS:
		_gpu_sample_timer = 0.0
		gpu_ms = _read_gpu_ms()
	record_sample(gpu_ms, cpu_ms, delta)


# Reported thermal state: the injected override wins, else the latched
# proxy state. Never reports CRITICAL — the proxy cannot distinguish it.
func current_state() -> int:
	if _override_state >= 0:
		return clampi(_override_state, STATE_NORMAL, STATE_CRITICAL)
	return STATE_WARNING if _latched_thermal else STATE_NORMAL


func set_override(state: int) -> void:
	_override_state = clampi(state, STATE_NORMAL, STATE_CRITICAL)


func clear_override() -> void:
	_override_state = -1


func gpu_available() -> bool:
	return _gpu_samples.size() >= GPU_MIN_SAMPLES and _gpu_sample_age < GPU_STALE_SECONDS


# One frame of signal. gpu_ms < 0 means "no GPU snapshot this frame"
# (PF-A absent, timer n/a, or not a snapshot second). delta is the real
# frame delta in production; tests pass synthetic deltas to simulate
# sustained heat / cool-down without waiting wall-clock time.
func record_sample(gpu_ms: float, cpu_ms: float, delta: float) -> void:
	_cpu_samples.append(cpu_ms)
	if _cpu_samples.size() > CPU_WINDOW_FRAMES:
		_cpu_samples.remove_at(0)
	if gpu_ms >= 0.0:
		_gpu_samples.append(gpu_ms)
		if _gpu_samples.size() > GPU_WINDOW_SAMPLES:
			_gpu_samples.remove_at(0)
		_gpu_sample_age = 0.0
	else:
		_gpu_sample_age += delta
	active_source = "gpu" if gpu_available() else "cpu"
	if not _latched_thermal:
		if _sustained_hot():
			_latched_thermal = true
			_cool_timer = 0.0
	elif _sustained_hot():
		_cool_timer = 0.0
	else:
		_cool_timer += delta
		if _cool_timer >= COOL_DOWN_SECONDS:
			_latched_thermal = false
			_cool_timer = 0.0


func get_debug_status() -> Dictionary:
	return {
		"state": current_state(),
		"active_source": active_source,
		"gpu_available": gpu_available(),
		"gpu_avg_ms": _average(_gpu_samples),
		"cpu_avg_ms": _average(_cpu_samples),
		"latched": _latched_thermal,
		"cool_timer_s": _cool_timer,
	}


func _sustained_hot() -> bool:
	if gpu_available():
		return _average(_gpu_samples) > GPU_SUSTAINED_MS
	if _cpu_samples.size() >= CPU_WINDOW_FRAMES:
		return _average(_cpu_samples) > CPU_SUSTAINED_MS
	return false


func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for v in values:
		total += v
	return total / float(values.size())


func _read_cpu_ms() -> float:
	# Recursion FAIL 2 (wave 2): the Performance. read used to live here.
	# PF-A acceptance (5) requires the only runtime sampler in
	# scripts/debug/, so the TIME_PROCESS value now comes from the child
	# CpuProcessSampler (see _ready). Returns 0.0 when no sample exists
	# yet — headless tests drive the proxy via record_sample().
	if _cpu_sampler != null and is_instance_valid(_cpu_sampler):
		var v: Variant = _cpu_sampler.get("cpu_ms")
		if (v is float or v is int) and float(v) >= 0.0:
			return float(v)
	return 0.0


func _read_gpu_ms() -> float:
	# PF-A not merged yet: no scripts/debug/ at all, so there is nothing
	# to look up. When PF-A lands, its FrameTelemetry node exposes the
	# GPU value via the get_gpu_ms() method; negative means the GPU
	# timer returned no real values under gl_compatibility (C11 n/a
	# fallback).
	if not ResourceLoader.exists(FRAME_TELEMETRY_PATH):
		return -1.0
	if _telemetry_node != null and not is_instance_valid(_telemetry_node):
		_telemetry_node = null
	if _telemetry_node == null:
		var tree := get_tree()
		if tree == null or tree.root == null:
			return -1.0
		_telemetry_node = tree.root.find_child("FrameTelemetry", true, false)
		if _telemetry_node == null:
			return -1.0
	# FrameTelemetry exposes the GPU value as the get_gpu_ms() method,
	# not a `gpu_ms` var — .get("gpu_ms") returned null, so this leg
	# was inert and the CPU fallback carried the proxy. Duck-typed
	# .call() keeps the PF-A-absent posture: no method, no GPU signal.
	if not _telemetry_node.has_method("get_gpu_ms"):
		return -1.0
	var v: Variant = _telemetry_node.call("get_gpu_ms")
	if (v is float or v is int) and float(v) >= 0.0:
		return float(v)
	return -1.0
