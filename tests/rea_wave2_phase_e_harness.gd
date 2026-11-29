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
