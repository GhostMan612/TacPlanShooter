# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends Node


var failures := 0


func _ready() -> void:
	# m35: the probe used to print the caps and always exit 0, asserting
	# nothing. It now checks every printed value against the caps SimClock
	# is supposed to enforce (SimConstants.PLANNING_FPS_CAP = 30 in
	# planning, EXECUTION_FPS_CAP = 60 in execution) and exits non-zero on
	# any mismatch. The printed lines are unchanged: CI still greps the
	# exact cap strings (planning_cap=30, execution_cap=60,
	# back_to_planning_cap=30).
	# PR-C (M11): SimClock no longer ticks itself in _physics_process —
	# PlanningRoot pumps it via try_advance_tick() once per physics frame
	# and steps the world only when a tick is granted. The probe drives
	# the same pump directly, so it still proves hitstop freezes the tick.
	var planning_cap: int = Engine.max_fps
	print("[PROBE] planning_cap=%d" % planning_cap)
	_check(planning_cap == SimConstants.PLANNING_FPS_CAP, "planning cap is 30")
	SimClock.start_execution()
	var execution_cap: int = Engine.max_fps
	print("[PROBE] execution_cap=%d phase=%d" % [execution_cap, SimClock.phase])
	_check(execution_cap == SimConstants.EXECUTION_FPS_CAP, "execution cap is 60")
	_check(SimClock.phase == SimClock.Phase.EXECUTION, "start_execution enters EXECUTION")
	var tick_before: int = SimClock.tick
	SimClock.trigger_hitstop(3)
	var was_stopped: bool = SimClock.is_hitstopped()
	var granted_1: bool = SimClock.try_advance_tick()
	var granted_2: bool = SimClock.try_advance_tick()
	var granted_3: bool = SimClock.try_advance_tick()
	var held_exact: bool = SimClock.tick == tick_before and not SimClock.is_hitstopped()
	var resumed: bool = SimClock.try_advance_tick()
	var resumed_exact: bool = resumed and SimClock.tick == tick_before + 1
	var hitstop_ok: bool = was_stopped and held_exact and resumed_exact and not granted_1 and not granted_2 and not granted_3
	print("[PROBE] hitstop_ok=%s" % str(hitstop_ok))
	_check(hitstop_ok, "hitstop holds the tick for 3 frames then resumes")
	SimClock.reset_to_planning()
	var back_cap: int = Engine.max_fps
	print("[PROBE] back_to_planning_cap=%d phase=%d hitstop=%d" % [back_cap, SimClock.phase, SimClock.hitstop_ticks])
	_check(back_cap == SimConstants.PLANNING_FPS_CAP, "reset returns to the 30 cap")
	_check(SimClock.phase == SimClock.Phase.PLANNING, "reset returns to PLANNING")
	_check(SimClock.hitstop_ticks == 0, "reset clears hitstop")
	_check(SimClock.tick == 0, "reset clears the tick")
	print("[PROBE] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(1 if failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[PROBE] %s %s" % ["OK" if ok else "FAIL", what])
