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
	print("[W2_PHASE_C] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_voice_budget_and_events()
	_test_hud_profile_and_status_strip()
	_test_room_culling_and_brightmap()
	print("[W2_PHASE_C] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_voice_budget_and_events() -> void:
	var router := VoiceBudgetRouter.new()
	var prev := router.next_variant_index(&"foot", 5, 0)
	var repeated := false
	for step_i in range(1, 20):
		var cur := router.next_variant_index(&"foot", 5, step_i)
		if cur == prev:
			repeated = true
		prev = cur
	_check(not repeated, "5-variant foley avoids immediate repeat")
	var admitted := 0
	for _i in range(25):
		if router.request_voice(1000, 500, false):
			admitted += 1
	_check(admitted == VoiceBudgetRouter.NON_ESSENTIAL_MAX_VOICES, "non-essential voice budget caps at 12")
	var ess_ok := router.request_voice(1000, 500, true)
	_check(ess_ok, "essential voice stays admitted when non-essential full")
	# S11+S12: the resolve_anim_event loop is gone with the function — no
	# live caller, no emitter. The voice-budget checks above still pin the
	# router; the WAVs the table mapped are all live files (dirt_debris,
	# blip_01, door_locked, breach_c4) and stay referenced elsewhere.


func _test_hud_profile_and_status_strip() -> void:
	_check(HudLayoutProfile.waypoint_scale(10.0) == 1.0, "waypoint scale lower clamp 1.0")
	_check(HudLayoutProfile.waypoint_scale(0.1) == 2.5, "waypoint scale upper clamp 2.5")
	_check(HudLayoutProfile.connector_width_px(0.1, 3.0) == 6.0, "connector width clamp 6.0")
	var dim := HudLayoutProfile.floor_tint(Color(1.0, 1.0, 1.0, 1.0), 1, 0)
	_check(dim.a < 0.5, "inactive floor tint dims cleanly")
	var prof := HudLayoutProfile.from_settings({"hud_hand_side": "left", "hud_button_scale": 1.2, "hud_opacity": 0.8})
	var dock := prof.dock_rect(Vector2(1080, 1920), 220, 80, 16.0, 24.0)
	_check(dock.position.x == 16.0, "left-hand HUD anchors on left edge")
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 333)
	var cmds: Array[AgentCommand] = []
	w.add_operative(0, Vector2i(2, 6), cmds, 0)
	w.add_enemy(50, Vector2i(12, 6), &"patrol_sentry", 180.0, 0)
	w.overlay_set(&"fog", Vector2i(12, 6), 255)
	var strip_hidden := CombatStatusStrip.build_summary(w, 0)
	_check(int(strip_hidden["visible_enemies"]) == 0, "status strip hides fogged enemy")
	w.overlay_set(&"fog", Vector2i(12, 6), 0)
	var strip_vis := CombatStatusStrip.build_summary(w, 0)
	_check(int(strip_vis["visible_enemies"]) == 1, "status strip reveals clear-sight enemy")


func _test_room_culling_and_brightmap() -> void:
	var m := GreyboxMap.build_default()
	var eco := RoomEcosystem3D.new()
	eco.build(m, 0)
	var near_vis := eco.apply_room_culling(Vector3(6.0, 0.0, 8.0), 100.0)
	var culled_vis := eco.apply_room_culling(Vector3(500.0, 0.0, 500.0), 10.0)
	_check(near_vis >= culled_vis and culled_vis == 0, "room culling hides distant room props")
	var bmat := RoomEcosystem3D.make_brightmap_material(Color(0.1, 0.1, 0.1), Color(0.2, 0.9, 0.7), 1.4)
	_check(bmat.emission_enabled and bmat.emission_energy_multiplier >= 1.3, "brightmap emissive material enabled")
	eco.free()
