# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# CPU process-time sampler for the thermal proxy (recursion follow-up,
# wave 2 FAIL 2). PF-A acceptance (5) requires the only runtime
# Performance. sampler to live in scripts/debug/ — but ThermalSource is
# an autoload that runs in release builds, where FrameTelemetry never
# runs (opt-in, debug-only), so the CPU thermal leg cannot read its
# snapshot there. This tiny node is the compromise: it samples
# TIME_PROCESS at 1 Hz into `cpu_ms` and is owned as a child by
# ThermalSource, so the sampler code lives in scripts/debug/ while the
# signal stays available in every build. No HUD, no logger, no network,
# no opt-in — a pure signal source.
class_name CpuProcessSampler
extends Node


# Seconds between samples. TIME_PROCESS itself is a 1 Hz rolling max, so
# sampling faster would only repeat the same value.
const SAMPLE_INTERVAL_SECONDS := 1.0

# Milliseconds of process time in the last sampled second; -1.0 means no
# sample has been taken yet.
var cpu_ms: float = -1.0

var _timer: float = 0.0


func _ready() -> void:
	# Immediate first sample so the thermal proxy has a value from the
	# first frame instead of waiting out the first interval.
	cpu_ms = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= SAMPLE_INTERVAL_SECONDS:
		_timer = 0.0
		cpu_ms = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
