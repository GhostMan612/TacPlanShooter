# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[W2_PHASE_E] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_power_governor()
	_test_thermal_tier()
	_test_thermal_reevaluation()
	# PF-G: the proxy test runs last among the thermal tests — it latches
	# the thermal state, and the re-evaluation test above needs the
	# latch clear to prove the override alone moves the cap.
	_test_thermal_proxy()
	_test_gamepad_mapper()
	_test_foldable_margins_and_cloud_envelope()
	print("[W2_PHASE_E] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_power_governor() -> void:
	_check(Engine.physics_ticks_per_second == 60, "physics simulation tick locked to 60 Hz")
	var plan_b := PowerGovernor.compute_visual_budget(false, 10, false, true, true, 120.0)
	_check(int(plan_b["max_fps"]) == 30, "planning phase stays capped at 30 FPS")
	var nom_b := PowerGovernor.compute_visual_budget(true, -1, false, false, false, 60.0)
	_check(int(nom_b["max_fps"]) == 60 and StringName(nom_b["tier"]) == &"nominal", "unknown desktop battery defaults nominal 60 FPS")
	var eco_b := PowerGovernor.compute_visual_budget(true, 22, false, false, true, 120.0)
	_check(int(eco_b["max_fps"]) == 45 and float(eco_b["vfx_scale"]) < 0.8, "low unplugged battery caps to 45 FPS eco")
	var crit_b := PowerGovernor.compute_visual_budget(true, 10, false, false, true, 120.0)
	_check(int(crit_b["max_fps"]) == 30 and StringName(crit_b["tier"]) == &"critical_saver", "critical unplugged battery drops to 30 FPS critical saver")
	var hr_b := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0)
	_check(int(hr_b["max_fps"]) == 120, "plugged high-refresh preference allows 120 FPS visuals")


# PF-G (P-M9): the thermal tier table. Thermal outranks eco /
# high_refresh / nominal, loses only to critical_saver, and never
# applies in planning (already 30 FPS). The warning value comes from
# the shared PowerGovernor.THERMAL_WARNING scale (0 NORMAL, 1 ELEVATED,
# 2 WARNING, 3 CRITICAL).
func _test_thermal_tier() -> void:
	var warn := PowerGovernor.THERMAL_WARNING
	var t_hr := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0, warn)
	_check(int(t_hr["max_fps"]) == 30 and float(t_hr["vfx_scale"]) == 0.35 and StringName(t_hr["tier"]) == &"thermal", "thermal outranks high_refresh: plugged 120 Hz drops to 30 FPS thermal")
	var t_nom := PowerGovernor.compute_visual_budget(true, 80, false, false, false, 60.0, warn)
	_check(int(t_nom["max_fps"]) == 30 and StringName(t_nom["tier"]) == &"thermal", "thermal outranks nominal: healthy unplugged battery drops to 30 FPS thermal")
	var t_eco := PowerGovernor.compute_visual_budget(true, 22, false, false, true, 120.0, warn)
	_check(int(t_eco["max_fps"]) == 30 and StringName(t_eco["tier"]) == &"thermal", "thermal outranks eco: low battery drops from 45 to 30 FPS thermal")
	var t_saver := PowerGovernor.compute_visual_budget(true, 90, true, true, false, 60.0, warn)
	_check(int(t_saver["max_fps"]) == 30 and StringName(t_saver["tier"]) == &"thermal", "thermal outranks plugged battery-saver eco")
	var t_crit := PowerGovernor.compute_visual_budget(true, 10, false, false, true, 120.0, warn)
	_check(int(t_crit["max_fps"]) == 30 and StringName(t_crit["tier"]) == &"critical_saver", "thermal loses only to critical_saver: 10% battery stays critical_saver")
	var t_crit_state := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0, warn + 1)
	_check(int(t_crit_state["max_fps"]) == 30 and StringName(t_crit_state["tier"]) == &"thermal", "thermal at CRITICAL also returns the thermal tier")
	var t_elev := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0, warn - 1)
	_check(int(t_elev["max_fps"]) == 120 and StringName(t_elev["tier"]) == &"high_refresh", "ELEVATED (below warning) does not trigger the thermal tier")
	var t_plan := PowerGovernor.compute_visual_budget(false, 10, false, true, true, 120.0, warn)
	_check(int(t_plan["max_fps"]) == 30 and StringName(t_plan["tier"]) == &"planning", "planning phase keeps the planning tier under thermal (already 30 FPS)")
	var t_default := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0)
	_check(int(t_default["max_fps"]) == 120 and StringName(t_default["tier"]) == &"high_refresh", "no thermal argument defaults to NORMAL: existing call sites unchanged")


# PF-G (P-m17): the cap re-evaluates mid-execution without a phase
# change. Flip the injected thermal state, re-evaluate, assert
# Engine.max_fps (plus tier and 3D scale) move — then clear it and
# assert the nominal cap comes back.
func _test_thermal_reevaluation() -> void:
	_ensure_thermal_autoloads()
	var clock = root.get_node_or_null("SimClock")
	var thermal = root.get_node_or_null("ThermalSource")
	_check(clock != null, "SimClock autoload is present for cap re-evaluation")
	_check(thermal != null, "ThermalSource autoload is present for cap re-evaluation")
	if clock == null or thermal == null:
		return
	clock.start_execution()
	_check(Engine.max_fps == 60, "execution starts at the nominal 60 FPS cap")
	thermal.set_override(thermal.STATE_WARNING)
	clock.reevaluate_fps_cap()
	_check(Engine.max_fps == 30, "thermal override re-evaluates the cap to 30 mid-execution without a phase change")
	_check(StringName(clock.current_tier) == &"thermal", "re-evaluated tier is thermal")
	_check(is_equal_approx(clock.last_scaling_3d_scale, 0.75), "thermal tier applies scaling_3d_scale 0.75")
	thermal.clear_override()
	clock.reevaluate_fps_cap()
	_check(Engine.max_fps == 60, "clearing the thermal override restores the 60 FPS cap")
	_check(StringName(clock.current_tier) == &"nominal", "cleared override restores the nominal tier")
	clock.reset_to_planning()


# PF-G (P-M9 stage 1): the proxy latch + hysteresis, driven through the
# record_sample seam with synthetic deltas (no wall-clock waiting).
# CPU path is the signal live today — PF-A's gpu_ms is n/a until PF-A
# lands — so the CPU latch is asserted first; the GPU path is asserted
# through the same seam with snapshot values.
func _test_thermal_proxy() -> void:
	_ensure_thermal_autoloads()
	var thermal = root.get_node_or_null("ThermalSource")
	_check(thermal != null, "ThermalSource autoload is present for proxy sampling")
	if thermal == null:
		return
	thermal.clear_override()
	for i in range(120):
		thermal.record_sample(-1.0, 14.0, 1.0 / 60.0)
	_check(thermal.current_state() == thermal.STATE_WARNING, "sustained CPU pressure (120 frames over 12 ms) latches thermal WARNING")
	_check(String(thermal.active_source) == "cpu", "proxy reports the CPU-side signal while gpu_ms is unavailable")
	for i in range(120):
		thermal.record_sample(-1.0, 5.0, 1.0 / 60.0)
	_check(thermal.current_state() == thermal.STATE_WARNING, "2 s cool-down does not exit thermal (hysteresis, no flapping)")
	for i in range(31):
		thermal.record_sample(-1.0, 5.0, 1.0)
	_check(thermal.current_state() == thermal.STATE_NORMAL, "30 s sustained cool-down exits thermal")
	for i in range(5):
		thermal.record_sample(14.0, 5.0, 1.0)
	_check(thermal.current_state() == thermal.STATE_WARNING, "sustained gpu_ms above 13 ms latches thermal WARNING")
	_check(String(thermal.active_source) == "gpu", "proxy reports the GPU signal when gpu_ms snapshots exist")


# --script SceneTree harnesses normally load the project autoloads; if a
# runner ever does not, instantiate the PF-G autoloads manually (in
# dependency order) so the tests above exercise the real code instead of
# silently skipping. No-op on a normal run.
func _ensure_thermal_autoloads() -> void:
	if root.get_node_or_null("EventBus") == null:
		var eb = load("res://scripts/autoload/event_bus.gd").new()
		eb.name = "EventBus"
		root.add_child(eb)
	if root.get_node_or_null("ThermalSource") == null:
		var ts = load("res://scripts/autoload/thermal_source.gd").new()
		ts.name = "ThermalSource"
		root.add_child(ts)
	if root.get_node_or_null("SimClock") == null:
		var sc = load("res://scripts/autoload/sim_clock.gd").new()
		sc.name = "SimClock"
		root.add_child(sc)


func _test_gamepad_mapper() -> void:
	_check(GamepadMapper.map_button(JOY_BUTTON_A) == &"confirm_node", "A button maps to confirm_node")
	_check(GamepadMapper.map_button(JOY_BUTTON_START) == &"execute_plan", "Start maps to execute_plan")
	_check(GamepadMapper.apply_radial_deadzone(Vector2(0.1, 0.1)) == Vector2.ZERO, "sub-deadzone stick zeroes cleanly")
	_check(GamepadMapper.apply_radial_deadzone(Vector2(1.0, 0.0)).length() > 0.99, "full deflection normalizes to 1.0")
	_check(GamepadMapper.glyph_for_action(&"confirm_node", "Sony DualSense") == "CROSS", "PlayStation profile renders CROSS glyph")
	_check(GamepadMapper.glyph_for_action(&"confirm_node", "Xbox Wireless") == "A", "Xbox profile renders A glyph")


func _test_foldable_margins_and_cloud_envelope() -> void:
	var phone_m := UiKit.foldable_content_margins(Vector2(720, 1604))
	_check(int(phone_m["left"]) == UiKit.SIDE_MARGIN, "portrait phone keeps 56px side margin")
	var fold_m := UiKit.foldable_content_margins(Vector2(1812, 2176))
	_check(int(fold_m["left"]) > UiKit.SIDE_MARGIN and (1812 - int(fold_m["left"]) - int(fold_m["right"])) <= 924, "unfolded foldable centers 920px column")
	var ps_local := ProgressionSave.new()
	ps_local.campaign_state = {"total_rp": 150, "unlocks": ["weapon_shotgun_breach"]}
	var env_local := ps_local.export_cloud_envelope("device_a", 100)
	var ps_remote := ProgressionSave.new()
	ps_remote.campaign_state = {"total_rp": 220, "unlocks": ["armor_heavy_iii"]}
	var env_remote := ps_remote.export_cloud_envelope("device_b", 200)
	_check(ProgressionSave.import_cloud_envelope(env_local) != null, "valid TPSAVE1 envelope imports")
	_check(ProgressionSave.import_cloud_envelope(env_local.replace("150", "99999")) == null, "tampered TPSAVE1 digest rejected without crash")
	var merged := ProgressionSave.resolve_cloud_conflict(env_local, env_remote)
	var unlocks := merged.unlocked_items()
	_check(int(merged.campaign_state["total_rp"]) == 220 and unlocks.has("weapon_shotgun_breach") and unlocks.has("armor_heavy_iii"), "conflict merge preserves union of unlocks and peak RP")
