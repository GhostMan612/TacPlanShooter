# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-G (P-M9) stage 1 + stage 2 — hardware & proxy thermal-signal source.
#
# Signal priority:
#  1. Stage 2 Android OS hardware thermal (Android 10+ / API 29+):
#     reads PowerManager.getCurrentThermalStatus() (0..6) at 1 Hz via:
#       a) injected test provider (set_os_thermal_provider),
#       b) optional Route B Godot Android plugin singleton ("TacPlanThermal"),
#       c) Godot 4.8 built-in "AndroidRuntime" singleton (Route A compatible).
#     Maps OS status 0->NORMAL, 1->ELEVATED, 2->WARNING, >=3->CRITICAL,
#     setting active_source = "android_os" and triggering immediate
#     SimClock.reevaluate_fps_cap() on state transitions.
#  2. Stage 1 GPU proxy fallback (when OS thermal is unavailable, i.e. -1):
#     rolling average of PF-A FrameTelemetry's 1 Hz gpu_ms snapshot
#     > 13.0 ms over >= 5 snapshots (10 s window).
#  3. Stage 1 CPU proxy fallback: sustained TIME_PROCESS pressure —
#     rolling average over 120 frames > 12.0 ms from child CpuProcessSampler.
#
# Registered in project.godot BEFORE SimClock so SimClock._ready() can
# read the initial thermal state on its first _apply_fps_cap().
extends Node


# Thermal states — same scale as PowerGovernor.THERMAL_WARNING (2).
const STATE_NORMAL := 0
const STATE_ELEVATED := 1
const STATE_WARNING := 2
const STATE_CRITICAL := 3

# Android PowerManager.THERMAL_STATUS_* constants (API 29+).
const ANDROID_THERMAL_NONE := 0
const ANDROID_THERMAL_LIGHT := 1
const ANDROID_THERMAL_MODERATE := 2
const ANDROID_THERMAL_SEVERE := 3
const ANDROID_THERMAL_CRITICAL := 4
const ANDROID_THERMAL_EMERGENCY := 5
const ANDROID_THERMAL_SHUTDOWN := 6

# Stage-2 OS thermal poll cadence (1 Hz).
const OS_POLL_INTERVAL_SECONDS := 1.0

# PF-A plan, §9 PF-G change sketch: gpu_ms sustained > 13.0 ms.
const GPU_SUSTAINED_MS := 13.0
const GPU_WINDOW_SAMPLES := 10
const GPU_MIN_SAMPLES := 5
# CPU fallback: sustained TIME_PROCESS average above the 12 ms red line.
const CPU_SUSTAINED_MS := 12.0
const CPU_WINDOW_FRAMES := 120
# Hysteresis: sustained cool-down required before leaving thermal proxy.
const COOL_DOWN_SECONDS := 30.0
# A gpu_ms snapshot older than this is stale — fall back to the CPU path.
const GPU_STALE_SECONDS := 5.0
# PF-A sampler cadence: one gpu_ms snapshot per second.
const GPU_SAMPLE_INTERVAL_SECONDS := 1.0

const FRAME_TELEMETRY_PATH := "res://scripts/debug/frame_telemetry.gd"
const CPU_SAMPLER_PATH := "res://scripts/debug/cpu_process_sampler.gd"

# Which signal is driving the current state: "android_os", "gpu", or "cpu".
var active_source: String = "cpu"

var _gpu_samples: Array[float] = []
var _cpu_samples: Array[float] = []
var _gpu_sample_timer: float = 0.0
var _gpu_sample_age: float = 0.0
var _os_poll_timer: float = 0.0
var _telemetry_node: Node = null
var _cpu_sampler: Node = null
var _latched_thermal: bool = false
var _cool_timer: float = 0.0
# Test / harness injection. -1 = no override; otherwise forces the
# reported state (SimClock re-evaluation test, device QA). The OS / proxy
# state keeps updating underneath; clearing the override restores it.
var _override_state: int = -1
# Stage-2 OS thermal state (-1 = unavailable / desktop / older Android).
var _os_thermal_provider: Callable = Callable()
var _os_raw_status: int = -1
var _os_thermal_state: int = -1
var _last_reported_state: int = STATE_NORMAL
var _plugin_singleton: Object = null
var _android_power_manager: Variant = null
var _android_bridge_checked: bool = false


static func map_android_thermal_status(raw_status: int) -> int:
	if raw_status < 0:
		return -1
	if raw_status == ANDROID_THERMAL_NONE:
		return STATE_NORMAL
	if raw_status == ANDROID_THERMAL_LIGHT:
		return STATE_ELEVATED
	if raw_status == ANDROID_THERMAL_MODERATE:
		return STATE_WARNING
	return STATE_CRITICAL


func _ready() -> void:
	if ResourceLoader.exists(CPU_SAMPLER_PATH):
		var sampler_script: GDScript = load(CPU_SAMPLER_PATH) as GDScript
		if sampler_script != null:
			_cpu_sampler = sampler_script.new() as Node
			if _cpu_sampler != null:
				add_child(_cpu_sampler)
	poll_os_thermal()


func _process(delta: float) -> void:
	_os_poll_timer += delta
	if _os_poll_timer >= OS_POLL_INTERVAL_SECONDS:
		_os_poll_timer = 0.0
		poll_os_thermal()
	var cpu_ms := _read_cpu_ms()
	var gpu_ms := -1.0
	_gpu_sample_timer += delta
	if _gpu_sample_timer >= GPU_SAMPLE_INTERVAL_SECONDS:
		_gpu_sample_timer = 0.0
		gpu_ms = _read_gpu_ms()
	record_sample(gpu_ms, cpu_ms, delta)


# Reported thermal state: injected override wins, then Stage-2 OS thermal,
# else the Stage-1 latched proxy state (WARNING or NORMAL).
func current_state() -> int:
	if _override_state >= 0:
		return clampi(_override_state, STATE_NORMAL, STATE_CRITICAL)
	if _os_thermal_state >= 0:
		return clampi(_os_thermal_state, STATE_NORMAL, STATE_CRITICAL)
	return STATE_WARNING if _latched_thermal else STATE_NORMAL


func set_override(state: int) -> void:
	_override_state = clampi(state, STATE_NORMAL, STATE_CRITICAL)
	_last_reported_state = current_state()


func clear_override() -> void:
	_override_state = -1
	_last_reported_state = current_state()


func set_os_thermal_provider(provider: Callable) -> void:
	_os_thermal_provider = provider
	poll_os_thermal()


func clear_os_thermal_provider() -> void:
	_os_thermal_provider = Callable()
	_os_raw_status = -1
	_os_thermal_state = -1
	_update_active_source()
	_notify_sim_clock_if_changed()


func poll_os_thermal() -> int:
	var raw := _read_android_os_thermal_status()
	_os_raw_status = raw
	_os_thermal_state = map_android_thermal_status(raw)
	_update_active_source()
	_notify_sim_clock_if_changed()
	return _os_thermal_state


func gpu_available() -> bool:
	return _gpu_samples.size() >= GPU_MIN_SAMPLES and _gpu_sample_age < GPU_STALE_SECONDS


# One frame of Stage-1 proxy signal. gpu_ms < 0 means "no GPU snapshot this
# frame". delta is the real frame delta in production; tests pass synthetic
# deltas to simulate sustained heat / cool-down without waiting wall-clock time.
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
	_update_active_source()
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
	_notify_sim_clock_if_changed()


func get_debug_status() -> Dictionary:
	return {
		"state": current_state(),
		"active_source": active_source,
		"os_thermal_state": _os_thermal_state,
		"os_raw_status": _os_raw_status,
		"gpu_available": gpu_available(),
		"gpu_avg_ms": _average(_gpu_samples),
		"cpu_avg_ms": _average(_cpu_samples),
		"latched": _latched_thermal,
		"cool_timer_s": _cool_timer,
	}


func _update_active_source() -> void:
	if _os_thermal_state >= 0:
		active_source = "android_os"
	else:
		active_source = "gpu" if gpu_available() else "cpu"


func _notify_sim_clock_if_changed() -> void:
	var cur := current_state()
	if cur == _last_reported_state:
		return
	_last_reported_state = cur
	var clock := get_node_or_null("/root/SimClock")
	if clock != null and clock.has_method("reevaluate_fps_cap"):
		clock.call("reevaluate_fps_cap")


func _read_android_os_thermal_status() -> int:
	if _os_thermal_provider.is_valid():
		return int(_os_thermal_provider.call())
	if Engine.has_singleton("TacPlanThermal"):
		if _plugin_singleton == null:
			_plugin_singleton = Engine.get_singleton("TacPlanThermal")
		if _plugin_singleton != null and _plugin_singleton.has_method("getCurrentThermalStatus"):
			return int(_plugin_singleton.call("getCurrentThermalStatus"))
	if OS.get_name() != "Android":
		return -1
	if not Engine.has_singleton("AndroidRuntime"):
		return -1
	if not _android_bridge_checked:
		_android_bridge_checked = true
		var version_cls: Variant = JavaClassWrapper.wrap("android.os.Build$VERSION")
		if version_cls != null and int(version_cls.get("SDK_INT")) >= 29:
			var runtime: Object = Engine.get_singleton("AndroidRuntime")
			if runtime != null and runtime.has_method("getApplicationContext"):
				var ctx: Variant = runtime.call("getApplicationContext")
				if ctx != null:
					_android_power_manager = ctx.call("getSystemService", "power")
	if _android_power_manager != null:
		return int(_android_power_manager.call("getCurrentThermalStatus"))
	return -1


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
	if _cpu_sampler != null and is_instance_valid(_cpu_sampler):
		var v: Variant = _cpu_sampler.get("cpu_ms")
		if (v is float or v is int) and float(v) >= 0.0:
			return float(v)
	return 0.0


func _read_gpu_ms() -> float:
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
	var v: Variant = _telemetry_node.get("gpu_ms")
	if (v is float or v is int) and float(v) >= 0.0:
		return float(v)
	return -1.0
