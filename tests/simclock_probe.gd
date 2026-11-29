# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends Node


func _ready() -> void:
	print("[PROBE] planning_cap=%d" % Engine.max_fps)
	SimClock.start_execution()
	print("[PROBE] execution_cap=%d phase=%d" % [Engine.max_fps, SimClock.phase])
	var tick_before: int = SimClock.tick
	SimClock.trigger_hitstop(3)
	var was_stopped: bool = SimClock.is_hitstopped()
	SimClock._physics_process(1.0 / 60.0)
	SimClock._physics_process(1.0 / 60.0)
	SimClock._physics_process(1.0 / 60.0)
	var held_exact: bool = SimClock.tick == tick_before and not SimClock.is_hitstopped()
	SimClock._physics_process(1.0 / 60.0)
	var resumed_exact: bool = SimClock.tick == tick_before + 1
	print("[PROBE] hitstop_ok=%s" % str(was_stopped and held_exact and resumed_exact))
	SimClock.reset_to_planning()
	print("[PROBE] back_to_planning_cap=%d phase=%d hitstop=%d" % [Engine.max_fps, SimClock.phase, SimClock.hitstop_ticks])
	get_tree().quit(0)
