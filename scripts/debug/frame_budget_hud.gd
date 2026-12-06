# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-A (fixes P-M1, P-M2; D1): debug-only frame-budget HUD overlay.
#
# visible = false by default; enabled only through FrameTelemetry
# (debug build + `--frame-hud` CLI arg or the `frame_hud` debug
# setting). Never mounted in release builds (PlanningRoot mounts it
# only when OS.is_debug_build()), and set_enabled() refuses outside
# debug builds. When off, the sampler is stopped and no file is
# written — zero effect on the game.
#
# Warn thresholds (Pack 1 + C6): draws >= 100 amber / >= 150 red,
# orphans > 0 red, TIME_PROCESS >= 6 ms amber, spikes > 12 ms red,
# gpu_ms >= 10 ms red when the GPU timer is live. GPU shows an
# explicit "n/a (unavailable under gl_compatibility)" when the timer
# is unavailable (C11 Step 0 pending) — never a silent 0.
class_name FrameBudgetHud
extends CanvasLayer


var _telemetry: FrameTelemetry = null
var _label: RichTextLabel = null
var _enabled: bool = false


func _ready() -> void:
	layer = 100
	visible = false
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(8.0, 8.0)
	_label.custom_minimum_size = Vector2(400.0, 320.0)
	_label.text = "FRAME BUDGET (debug)\nwaiting for first snapshot…"
	add_child(_label)


func setup(telemetry: FrameTelemetry) -> void:
	_telemetry = telemetry
	if _telemetry != null:
		_telemetry.snapshot_ready.connect(_on_telemetry_snapshot)


# Toggles the overlay + sampler + CSV logger together. No-op (returns
# false) on release builds.
func set_enabled(on: bool) -> bool:
	if on and not OS.is_debug_build():
		return false
	_enabled = on
	visible = on
	if _telemetry != null:
		_telemetry.set_enabled(on)
	if on:
		_refresh()
	return _enabled


func is_enabled() -> bool:
	return _enabled


func _on_telemetry_snapshot(_snapshot: Dictionary) -> void:
	if _enabled:
		_refresh()


func _row(label: String, value: String, color: String) -> String:
	return "[color=%s]%s: %s[/color]\n" % [color, label, value]


func _refresh() -> void:
	if _telemetry == null or _label == null:
		return
	var snap := _telemetry.get_snapshot()
	if snap.is_empty():
		_label.text = "FRAME BUDGET (debug)\nwaiting for first snapshot…"
		return
	var draws := int(snap.get("draws", 0))
	var draws_color := "#ffffff"
	if draws >= FrameTelemetry.DRAWS_RED:
		draws_color = "#ff5555"
	elif draws >= FrameTelemetry.DRAWS_AMBER:
		draws_color = "#ffcc00"
	var orphans := int(snap.get("orphans", 0))
	var orphans_color := "#55ff55" if orphans == 0 else "#ff5555"
	var cpu_ms := float(snap.get("cpu_ms", 0.0))
	var cpu_color := "#ffcc00" if cpu_ms >= FrameTelemetry.CPU_AMBER_MS else "#ffffff"
	var spikes := int(snap.get("spikes_gt_12ms", 0))
	var spikes_color := "#ff5555" if spikes > 0 else "#ffffff"
	var gpu_ms := float(snap.get("gpu_ms", -1.0))
	var gpu_text := "n/a (unavailable under gl_compatibility)"
	var gpu_color := "#aaaaaa"
	if gpu_ms >= 0.0:
		gpu_text = "%.2f ms" % gpu_ms
		gpu_color = "#ff5555" if gpu_ms >= FrameTelemetry.GPU_RED_MS else "#ffffff"
	var text := "[b]FRAME BUDGET (debug)[/b]\n"
	text += _row("fps", "%.1f" % float(snap.get("fps", 0.0)), "#ffffff")
	text += _row("frame p50/p95/max ms", "%.2f / %.2f / %.2f" % [
		float(snap.get("frame_ms_p50", 0.0)),
		float(snap.get("frame_ms_p95", 0.0)),
		float(snap.get("frame_ms_max", 0.0)),
	], "#ffffff")
	text += _row("spikes >12ms", str(spikes), spikes_color)
	text += _row("cpu (TIME_PROCESS) ms", "%.2f" % cpu_ms, cpu_color)
	text += _row("physics ms", "%.2f" % float(snap.get("physics_ms", 0.0)), "#ffffff")
	text += _row("draws", "%d (target <100, ceiling 150)" % draws, draws_color)
	text += _row("orphans", str(orphans), orphans_color)
	text += _row("static MB", "%.1f" % float(snap.get("static_mb", 0.0)), "#ffffff")
	text += _row("gpu ms", gpu_text, gpu_color)
	text += _row("governor", "%s (max_fps %d)" % [
		String(snap.get("governor_tier", "unknown")),
		int(snap.get("max_fps", 0)),
	], "#ffffff")
	_label.text = text
