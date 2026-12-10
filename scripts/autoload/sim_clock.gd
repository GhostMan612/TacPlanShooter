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
# PF-A (P-M1/P-M2; D1): the governor tier of the last applied FPS cap,
# for the frame-telemetry logger / HUD (and PF-G's thermal leg). Set in
# _apply_fps_cap() alongside Engine.max_fps; defaults to planning.
# PF-G: also the last 3D resolution scale applied (harness asserts
# it). Thermal tier = 0.75.
var current_tier: StringName = &"planning"
var last_scaling_3d_scale: float = 1.0
var _reeval_timer: Timer = null


func _ready() -> void:
	# PF-G (P-m17): the cap is no longer applied only on phase
	# transitions. This timer re-evaluates it every 5 s mid-execution, so
	# an unplug, a battery-saver toggle, or a thermal threshold crossing
	# takes effect without waiting for the next phase change. The
	# re-evaluation is cheap (OS power read + settings load + thermal
	# state) and idempotent — Engine.max_fps is just re-set.
	_reeval_timer = Timer.new()
	_reeval_timer.wait_time = 5.0
	_reeval_timer.autostart = true
	_reeval_timer.timeout.connect(_apply_fps_cap)
	add_child(_reeval_timer)
	_apply_fps_cap()


# PR-C (M11): SimClock no longer advances its own tick in
# _physics_process. It is the single tick SOURCE — it owns the phase and
# hitstop gates and decides whether a tick happens — but the pump lives in
# PlanningRoot._physics_process, which calls try_advance_tick() once per
# physics frame and steps the world only when a tick is granted. Before
# this, SimClock ticked itself while PlanningRoot stepped the world on
# its own second clock, so the two counters diverged whenever hitstop
# fired — and hitstop never froze the sim at all.
func try_advance_tick() -> bool:
	if phase != Phase.EXECUTION:
		return false
	if hitstop_ticks > 0:
		hitstop_ticks -= 1
		return false
	advance_tick()
	return true


func trigger_hitstop(ticks: int) -> void:
	if ticks > 0:
		hitstop_ticks = maxi(hitstop_ticks, ticks)


func is_hitstopped() -> bool:
	return hitstop_ticks > 0


func start_execution() -> void:
	# PR-C (M11): execution always starts at tick 0 — there is no
	# pause/resume, and every execution start follows a tick-0 world
	# (fresh setup, scrub(0), or a tick-0 snapshot restore). Resetting
	# here keeps SimClock.tick == world.tick from the first granted tick,
	# even if a previous mission was left mid-execution.
	tick = 0
	hitstop_ticks = 0
	if phase == Phase.EXECUTION:
		_apply_fps_cap()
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


# PF-G (P-m17): public re-evaluation trigger — same path the 5 s timer
# takes, callable from tests and from future signals (settings change,
# thermal threshold crossing) without a phase change.
func reevaluate_fps_cap() -> void:
	_apply_fps_cap()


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
	# PF-G: ThermalSource is listed before SimClock in project.godot, so
	# it already exists when _ready() first runs this.
	var thermal_state := ThermalSource.current_state()
	var budget := PowerGovernor.compute_visual_budget(is_exec, pct, plugged, saver, high_hz, hz, thermal_state)
	Engine.max_fps = int(budget["max_fps"])
	current_tier = StringName(budget["tier"])
	# PF-G: the thermal tier additionally renders at 0.75 3D resolution
	# scale (Pack 8 ladder); every other tier renders at full scale.
	var target_scale := 0.75 if current_tier == &"thermal" else 1.0
	last_scaling_3d_scale = target_scale
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = target_scale
