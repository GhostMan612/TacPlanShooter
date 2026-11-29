# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends Node


const SC := preload("res://scripts/sim/sim_constants.gd")

enum Phase { PLANNING, EXECUTION }

var phase: Phase = Phase.PLANNING
var tick: int = 0
var hitstop_ticks: int = 0


func _ready() -> void:
	_apply_fps_cap()


func _physics_process(_delta: float) -> void:
	if phase == Phase.EXECUTION:
		if hitstop_ticks > 0:
			hitstop_ticks -= 1
			return
		advance_tick()


func trigger_hitstop(ticks: int) -> void:
	if ticks > 0:
		hitstop_ticks = maxi(hitstop_ticks, ticks)


func is_hitstopped() -> bool:
	return hitstop_ticks > 0


func start_execution() -> void:
	if phase == Phase.EXECUTION:
		return
	phase = Phase.EXECUTION
	_apply_fps_cap()
	EventBus.phase_changed.emit(phase)


func reset_to_planning() -> void:
	phase = Phase.PLANNING
	tick = 0
	hitstop_ticks = 0
	_apply_fps_cap()
	EventBus.phase_changed.emit(phase)


func advance_tick() -> void:
	tick += 1
	EventBus.tick_advanced.emit(tick)


func _apply_fps_cap() -> void:
	var is_exec := phase == Phase.EXECUTION
	var pct := -1
	if OS.has_method("get_power_percent_left"):
		pct = int(OS.call("get_power_percent_left"))
	var plugged := true
	if OS.has_method("get_power_state"):
		var st := int(OS.call("get_power_state"))
		plugged = st == 2 or st == 3
	var hz := 60.0
	if DisplayServer.get_name() != "headless" and DisplayServer.has_method("screen_get_refresh_rate"):
		hz = maxf(60.0, float(DisplayServer.call("screen_get_refresh_rate")))
	var settings := ThemeManager.load_settings()
	var saver := bool(settings.get("battery_saver", false))
	var high_hz := bool(settings.get("high_refresh", false))
	var budget := PowerGovernor.compute_visual_budget(is_exec, pct, plugged, saver, high_hz, hz)
	Engine.max_fps = int(budget["max_fps"])
