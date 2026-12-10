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
	print("[W2_PHASE_A] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_victory_hold_and_grace()
	_test_morale_and_roe()
	_test_acoustic_portals_and_cadence()
	_test_grading_and_snapshot_determinism()
	print("[W2_PHASE_A] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_victory_hold_and_grace() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [2, 2], "floor": 0}]
	m.victory_rules = [{"kind": "secure_objectives", "use_hold_timer": true}]
	m.defeat_rules = [{"kind": "squad_wiped", "grace_ticks": 5}]
	var w := SimWorld.new()
	w.setup(m, 101)
	var empty_cmds: Array[AgentCommand] = []
	w.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
	for _i in range(179):
		w.step()
	_check(w.victory.status == &"ongoing", "victory holds before 180 ticks")
	w.step()
	_check(w.victory.status == &"victory", "victory seals at tick 180 hold")

	var w2 := SimWorld.new()
	w2.setup(m, 102)
	var op := w2.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
	op.hp = 0
	op.health = &"kia"
	for _j in range(4):
		w2.step()
	_check(w2.victory.status == &"ongoing", "defeat respects grace period before expiry")
	w2.step()
	_check(w2.victory.status == &"defeat", "defeat completes after grace period")


func _test_morale_and_roe() -> void:
	var op_stress := MoraleEngine.compute_operative_stress(true, 2, 3, 80, 10)
	_check(op_stress == 0, "operative leadership and squad presence stabilize stress")
	var calm_lo := MoraleEngine.calm_down_interval_ticks(0)
	var calm_hi := MoraleEngine.calm_down_interval_ticks(100)
	_check(calm_lo == 1800 and calm_hi == 300, "self-control scales calm-down 30s to 5s")
	# m54: the MoraleEngine RoeMode system is deleted (test-only, never
	# called by the sim). The live ROE is the CombatSystem string mode; the
	# escort behaviour itself is covered by determinism_harness
	# _test_roe_modes.
	_check(CombatSystem.MODES.has(&"engage") and CombatSystem.MODES.has(&"advance") and CombatSystem.MODES.has(&"escort"), "live ROE modes are engage/advance/escort")
	var _roe_default := SimOperative.new()
	_check(CombatSystem.mode_of(_roe_default) == &"engage", "empty ROE mode defaults to engage")
	_check(MoraleEngine.resolve_enemy_break(70, 50, 0) == int(MoraleEngine.BreakOutcome.RETREAT), "enemy break delta <= 25 retreats")
	_check(MoraleEngine.resolve_enemy_break(80, 50, 0) == int(MoraleEngine.BreakOutcome.SURRENDER), "enemy break delta > 25 surrenders")
	var hs := MoraleEngine.compute_hostage_stress(MoraleEngine.GUNSHOT_STRESS_TICKS, false, 1, 0, false)
	var hs_escorted := MoraleEngine.compute_hostage_stress(0, false, 0, 2, true)
	_check(hs == 30 and hs_escorted == 0, "hostage stress spikes on gunshots and clears under escort")


func _test_acoustic_portals_and_cadence() -> void:
	var m := GreyboxMap.build_default()
	var through_closed := AcousticPortalGraph.attenuated_radius(m, Vector2i(6, 6), Vector2i(10, 6), 10.0)
	_check(bool(through_closed["reachable"]) and int(through_closed["closed_doors"]) == 1, "portal traversal counts closed door")
	_check(float(through_closed["effective_radius"]) < 5.0, "closed door attenuates radius below half")
	m.open_door(Vector2i(8, 6))
	var through_open := AcousticPortalGraph.attenuated_radius(m, Vector2i(6, 6), Vector2i(10, 6), 10.0)
	_check(float(through_open["effective_radius"]) > float(through_closed["effective_radius"]), "opened door passes stronger sound than closed")
	_check(AcousticPortalGraph.directional_movement_noise_mult(Vector2(-1, 0), 0.0) > AcousticPortalGraph.directional_movement_noise_mult(Vector2(1, 0), 0.0), "backpedal noisier than forward")
	_check(AcousticPortalGraph.ai_think_interval_ticks(int(ThreatBlackboard.Alert.COMBAT), true) == 3, "combat LOS cadence 3 ticks")
	_check(AcousticPortalGraph.ai_think_interval_ticks(int(ThreatBlackboard.Alert.UNAWARE), false) == 30, "unaware cadence 30 ticks")


func _test_grading_and_snapshot_determinism() -> void:
	var g := MissionGrading.grade_detailed(true, 0, 0, true, 120, 180)
	_check(String(g["grade"]) == "S" and int(g["score"]) == 100, "detailed S grade reaches 100")
	var gf := MissionGrading.grade_detailed(false, 0, 0, true, 120, 180)
	_check(String(gf["grade"]) == "F", "incomplete objective gets grade F")
	var m := GreyboxMap.build_default()
	m.victory_rules = [{"kind": "secure_objectives", "use_hold_timer": true}]
	var w1 := SimWorld.new()
	w1.setup(m, 777)
	var cmds: Array[AgentCommand] = []
	var op1 := w1.add_operative(0, Vector2i(2, 6), cmds, 0)
	op1.stress = 12
	for _k in range(10):
		w1.step()
	var snap := w1.snapshot_data()
	var w2 := SimWorld.new()
	w2.setup(m, 1)
	w2.restore_from_data(snap)
	_check(w1.state_hash() == w2.state_hash(), "wave 2 phase a snapshot hash parity")
