# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var _initialized := false
var _failures := 0


func _init() -> void:
	call_deferred("_ensure_initialized")


func _ensure_initialized() -> void:
	if not _initialized:
		_initialize()


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[REA_PATTERNS] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	_test_deterministic_rng()
	_test_tactical_constants_digest()
	_test_plan_schema_and_lockstep()
	_test_breach_and_pathfinder_sync()
	_test_gas_double_buffer_symmetry()
	_test_fixed_pools_and_vfx_cap()
	_test_adaptive_bgm_cue_machine()
	_test_r6_alert_sensory_and_daze()
	_test_r6_acoustics_leadership_and_training()
	_test_five_state_morale()
	_test_r6_auto_planner()
	_test_space_grunts_procedural_compound_and_decals()
	_test_custom_map_share_codec_and_ui_helpers()
	print("[REA_PATTERNS] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_deterministic_rng() -> void:
	var a := DeterministicRng.from_seed(1337)
	var b := DeterministicRng.from_seed(1337)
	var c := DeterministicRng.from_seed(1338)
	var seq_ok := true
	var diff_seen := false
	for _i in range(32):
		var va := a.next_u32()
		var vb := b.next_u32()
		var vc := c.next_u32()
		if va != vb:
			seq_ok = false
		if va != vc:
			diff_seen = true
	var snap := a.to_state()
	var resumed := DeterministicRng.from_state(snap)
	var resume_ok := a.next_u32() == resumed.next_u32() and a.next_int(100) == resumed.next_int(100)
	var sha_ok := a.state_sha256() == resumed.state_sha256() and a.cursor == 34
	_check("rng_repeatability", seq_ok and diff_seen and resume_ok and sha_ok, "cursor=%d" % a.cursor)


func _test_tactical_constants_digest() -> void:
	var base := TacticalConstants.new()
	var h0 := base.canonical_sha256()
	var rt := TacticalConstants.from_dict(base.to_dict())
	var h_rt := rt.canonical_sha256()
	var m1 := TacticalConstants.from_dict(base.to_dict())
	m1.breach_damage_wall_threshold += 1
	var m2 := TacticalConstants.from_dict(base.to_dict())
	m2.gas_decay_per_step += 2
	var m3 := TacticalConstants.from_dict(base.to_dict())
	m3.speed_blitz_px_per_sec += 4
	var ok := h0.length() == 64 and h0 == h_rt and h0 != m1.canonical_sha256() and h0 != m2.canonical_sha256() and h0 != m3.canonical_sha256()
	_check("tactical_constants_digest", ok, "sha=%s" % h0.substr(0, 12))


func _test_plan_schema_and_lockstep() -> void:
	var constants := TacticalConstants.new()
	var rng := DeterministicRng.from_seed(42)
	var map := GreyboxMap.build_default()
	var mission_sha := ReplayManifest.canonical(map.to_dict()).sha256_text()
	var squads := [
		{
			"squad_id": "ALPHA",
			"operatives": [
				{
					"op_id": "op_01",
					"kit_id": "weapon_smg_standard",
					"waypoints": [{"cell": [2, 5], "stance": "cautious", "aim_deg": 90}],
				}
			],
		}
	]
	var diff_override := {"reaction_multiplier": 0.9, "goap_cadence_ticks": 10}
	var resolved := TacticalPlanSchema.resolve_difficulty(SimConstants.Difficulty.VETERAN, diff_override)
	var plan := TacticalPlanSchema.build_plan("op01_glass_house", mission_sha, constants, rng, squads, diff_override)
	var errs := TacticalPlanSchema.validate_plan(plan)
	var session := LockstepSession.new()
	var local_hs := session.send_handshake(mission_sha, constants.canonical_sha256(), rng.to_state())
	var match_ok := session.verify_remote_handshake(local_hs)
	var bad_hs := local_hs.duplicate(true)
	bad_hs["constants_sha256"] = "0".repeat(64)
	var mismatch_rejected := not session.verify_remote_handshake(bad_hs) and session.handshake_error.find("constants_sha256_mismatch") >= 0
	session.free()
	var diff_ok := is_equal_approx(float(resolved["reaction_multiplier"]), 0.9) and int(resolved["goap_cadence_ticks"]) == 10
	_check("plan_schema_and_lockstep", errs.is_empty() and match_ok and mismatch_rejected and diff_ok, "errs=%d" % errs.size())


func _test_breach_and_pathfinder_sync() -> void:
	var map := GreyboxMap.new()
	map.width_cells = 11
	map.height_cells = 11
	for x in range(11):
		map.solid_cells[Vector2i(x, 0)] = true
		map.solid_cells[Vector2i(x, 10)] = true
	for y in range(11):
		map.solid_cells[Vector2i(0, y)] = true
		map.solid_cells[Vector2i(10, y)] = true
	for y in range(1, 10):
		var c := Vector2i(5, y)
		map.solid_cells[c] = true
		map.wall_materials[c] = &"concrete" if y == 3 else &"drywall"
	var grid := TacticalGridLayers.from_map(map)
	var constants := TacticalConstants.new()
	var before_path := GridPathfinder.find_path(map, Vector2i(2, 5), Vector2i(8, 5))
	var mask_above_before: int = grid.autotile_indices[grid.cell_idx(5, 4)]
	var breached := grid.apply_breach_blast(map, 5, 5, 1, 3, constants)
	var after_path := GridPathfinder.find_path(map, Vector2i(2, 5), Vector2i(8, 5))
	var mask_above_after: int = grid.autotile_indices[grid.cell_idx(5, 4)]
	var concrete_kept := map.solid_cells.has(Vector2i(5, 3)) and grid.tile_at(5, 3) == int(TacticalGridLayers.TileType.WALL_INDESTRUCTIBLE)
	var border_kept := map.solid_cells.has(Vector2i(5, 0))
	var rubble_set := grid.rubble_flags[grid.cell_idx(5, 5)] == 1
	var ok := before_path.is_empty() and breached.has(Vector2i(5, 5)) and not after_path.is_empty() and mask_above_before != mask_above_after and concrete_kept and border_kept and rubble_set
	_check("breach_and_pathfinder_sync", ok, "breached=%d path_len=%d" % [breached.size(), after_path.size()])


func _test_gas_double_buffer_symmetry() -> void:
	var map := GreyboxMap.new()
	map.width_cells = 15
	map.height_cells = 15
	for x in range(15):
		map.solid_cells[Vector2i(x, 0)] = true
		map.solid_cells[Vector2i(x, 14)] = true
	for y in range(15):
		map.solid_cells[Vector2i(0, y)] = true
		map.solid_cells[Vector2i(14, y)] = true
	var grid := TacticalGridLayers.from_map(map)
	var constants := TacticalConstants.new()
	var no_cpu_fog := not ("fog_memory" in grid)
	grid.seed_gas(7, 7, 255, constants)
	var skipped_ok := not grid.step_gas_diffusion(1, constants)
	for step in range(1, 11):
		grid.step_gas_diffusion(step * constants.gas_spread_interval_ticks, constants)
	var sym_ok := true
	for d in range(1, 6):
		var gn: int = int(grid.gas_density[grid.cell_idx(7, 7 - d)])
		var gs: int = int(grid.gas_density[grid.cell_idx(7, 7 + d)])
		var ge: int = int(grid.gas_density[grid.cell_idx(7 + d, 7)])
		var gw: int = int(grid.gas_density[grid.cell_idx(7 - d, 7)])
		if gn <= 0 or gn != gs or gn != ge or gn != gw:
			sym_ok = false
	var wall_zero := int(grid.gas_density[grid.cell_idx(7, 0)]) == 0 and int(grid.gas_density[grid.cell_idx(0, 7)]) == 0
	_check("gas_double_buffer_symmetry", no_cpu_fog and skipped_ok and sym_ok and wall_zero, "d1=%d d5=%d" % [int(grid.gas_density[grid.cell_idx(7, 6)]), int(grid.gas_density[grid.cell_idx(7, 2)])])


func _test_fixed_pools_and_vfx_cap() -> void:
	var constants := TacticalConstants.new()
	var p1 := FixedSimPools.from_constants(constants)
	var p2 := FixedSimPools.from_constants(constants)
	var fill_ok := true
	for i in range(128):
		if p1.spawn_projectile(i, Vector2(float(i), 0.0), Vector2(120.0, 0.0), &"9mm", 2) != i:
			fill_ok = false
		p2.spawn_projectile(i, Vector2(float(i), 0.0), Vector2(120.0, 0.0), &"9mm", 2)
	var overflow_ok := p1.spawn_projectile(999, Vector2.ZERO, Vector2.RIGHT, &"9mm", 5) == -1
	p1.step_ticks(2)
	p2.step_ticks(2)
	var reuse_ok := p1.active_projectile_count() == 0 and p1.spawn_projectile(7, Vector2(4.0, 4.0), Vector2(60.0, 0.0), &"5.56", 10) == 0
	p2.spawn_projectile(7, Vector2(4.0, 4.0), Vector2(60.0, 0.0), &"5.56", 10)
	var digest_ok := p1.state_digest() == p2.state_digest()
	var tvfx := TacticalVfx.new()
	for _j in range(400):
		tvfx.spawn_muzzle_flash(Vector2(16.0, 16.0))
	var vfx_cap_ok := tvfx.active_count() == TacticalVfx.MAX_VFX
	tvfx.clear()
	var vfx_clear_ok := tvfx.active_count() == 0
	tvfx.free()
	_check("fixed_pools_and_vfx_cap", fill_ok and overflow_ok and reuse_ok and digest_ok and vfx_cap_ok and vfx_clear_ok, "max_vfx=%d" % TacticalVfx.MAX_VFX)


func _test_adaptive_bgm_cue_machine() -> void:
	# PR-J (m44/m47): on_stealth/on_caution/on_alert/set_state deleted; the
	# dead MISSION_PERFECT/MISSION_FAIL cues are gone with their tracks.
	# Mission end returns to PLANNING for every grade until PR-K ships
	# real victory/defeat audio.
	var bgm := AdaptiveBgm.new()
	bgm.set_cue(int(AdaptiveBgm.CueState.PLANNING), false)
	var s0 := bgm.cue == int(AdaptiveBgm.CueState.PLANNING) and bgm.track == 0
	bgm.set_cue(int(AdaptiveBgm.CueState.STEALTH_INGRESS), false)
	var s1 := bgm.cue == int(AdaptiveBgm.CueState.STEALTH_INGRESS) and bgm.track == 1
	bgm.set_cue(int(AdaptiveBgm.CueState.CONTACT_ACTION), false)
	var s2 := bgm.cue == int(AdaptiveBgm.CueState.CONTACT_ACTION) and bgm.track == 2
	bgm._on_mission_completed(&"S")
	var s3 := bgm.cue == int(AdaptiveBgm.CueState.PLANNING) and bgm.track == 0
	bgm.set_cue(int(AdaptiveBgm.CueState.CONTACT_ACTION), false)
	bgm._on_mission_completed(&"F")
	var s4 := bgm.cue == int(AdaptiveBgm.CueState.PLANNING) and bgm.track == 0
	bgm._process(AdaptiveBgm.FADE_DURATION_SEC)
	var weight_ok := is_equal_approx(bgm.current_weight(int(AdaptiveBgm.CueState.PLANNING)), 1.0)
	bgm.free()
	_check("adaptive_bgm_cue_machine", s0 and s1 and s2 and s3 and s4 and weight_ok)


func _test_r6_alert_sensory_and_daze() -> void:
	var angle_ok := (
		ThreatBlackboard.vision_half_angle_for_alert(int(ThreatBlackboard.Alert.UNAWARE), true) < ThreatBlackboard.vision_half_angle_for_alert(int(ThreatBlackboard.Alert.ALERTED), true)
		and ThreatBlackboard.vision_half_angle_for_alert(int(ThreatBlackboard.Alert.ALERTED), true) < ThreatBlackboard.vision_half_angle_for_alert(int(ThreatBlackboard.Alert.COMBAT), true)
	)
	var hear_ok := (
		ThreatBlackboard.hearing_multiplier_for_alert(int(ThreatBlackboard.Alert.UNAWARE)) < ThreatBlackboard.hearing_multiplier_for_alert(int(ThreatBlackboard.Alert.ALERTED))
		and ThreatBlackboard.hearing_multiplier_for_alert(int(ThreatBlackboard.Alert.ALERTED)) < ThreatBlackboard.hearing_multiplier_for_alert(int(ThreatBlackboard.Alert.COMBAT))
	)
	var daze_unaware := ThreatBlackboard.flash_stun_ticks_for_alert(int(ThreatBlackboard.Alert.UNAWARE))
	var daze_alerted := ThreatBlackboard.flash_stun_ticks_for_alert(int(ThreatBlackboard.Alert.ALERTED))
	var daze_combat := ThreatBlackboard.flash_stun_ticks_for_alert(int(ThreatBlackboard.Alert.COMBAT))
	var daze_ok := daze_unaware == 150 and daze_alerted == 90 and daze_combat == 60

	var m := GreyboxMap.new()
	m.width_cells = 20
	m.height_cells = 14
	for x in range(20):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, 13)] = true
	for y in range(14):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(19, y)] = true
	var w := SimWorld.new()
	w.setup(m, 901)
	var none: Array[AgentCommand] = []
	w.add_operative(0, Vector2i(2, 2), none)
	for ei in range(8):
		w.add_enemy(10 + ei, Vector2i(4 + ei, 4), &"patrol_sentry", 0.0)
	w.sound_event(Vector2i(4, 3), &"gunshot_unsuppressed")
	w.ai._ingest_acoustic_events(w)
	var escalated := 0
	for ei in range(8):
		if w.ai.blackboard.alert_of(10 + ei) > int(ThreatBlackboard.Alert.UNAWARE) or w.ai.blackboard.has_threat(10 + ei):
			escalated += 1
	var seekers_ok := escalated == ThreatBlackboard.MAX_CONCURRENT_SOUND_SEEKERS

	var wf := SimWorld.new()
	wf.setup(GreyboxMap.build_default(), 902)
	wf.add_operative(0, Vector2i(2, 2), none)
	wf.add_enemy(20, Vector2i(4, 4), &"guard", 180.0)
	wf.add_enemy(21, Vector2i(5, 4), &"guard", 180.0)
	var base_morale: int = (wf.ai.enemies[20] as EnemyAi).morale
	var ent := SimEntity.new()
	ent.id = 0
	ent.kind = int(AgentCommand.ActionKind.FLASHBANG)
	ent.op_id = 0
	ent.pos = Vector2(4.5, 5.5)
	ent.floor_idx = 0
	wf._apply_entity_effect(ent)
	var brain20: EnemyAi = wf.ai.enemies[20]
	var runtime_flash_ok := brain20.stun_ticks == 150 and brain20.morale == maxi(base_morale - 18, 0)
	_check("r6_alert_sensory_and_daze", angle_ok and hear_ok and daze_ok and seekers_ok and runtime_flash_ok, "seekers=%d stun=%d morale=%d" % [escalated, brain20.stun_ticks, brain20.morale])


func _test_r6_acoustics_leadership_and_training() -> void:
	var c_light := SimOperative.new()
	c_light.stance = &"cautious"
	c_light.armor_class = &"light"
	var n_med := SimOperative.new()
	n_med.stance = &"normal"
	n_med.armor_class = &"medium"
	var b_heavy := SimOperative.new()
	b_heavy.stance = &"blitz"
	b_heavy.armor_class = &"heavy"
	var b_wounded := SimOperative.new()
	b_wounded.stance = &"blitz"
	b_wounded.armor_class = &"heavy"
	b_wounded.health = &"wounded"
	var acoustic_ok := (
		c_light.acoustic_multiplier() < n_med.acoustic_multiplier()
		and n_med.acoustic_multiplier() < b_heavy.acoustic_multiplier()
		and b_heavy.acoustic_multiplier() < b_wounded.acoustic_multiplier()
	)
	var sq := SquadConfig.new()
	var default_lead := is_equal_approx(sq.leadership_modifier(&"red"), 1.0)
	sq.set_leader_leadership(&"red", 90)
	var trained_lead := sq.leadership_modifier(&"red") < 1.0 and sq.scaled_cooldown_ticks(&"red", 180) < 180

	var save := ProgressionSave.new()
	save.campaign_state["total_rp"] = 120
	var p := UnitProfile.new()
	p.operative_id = 0
	p.codename = &"vanguard"
	save.profiles.append(p)
	var t1 := save.train_operative_stat(0, &"vanguard", int(UnitProfile.Role.POINTMAN), &"firearms")
	var t2 := save.train_operative_stat(0, &"vanguard", int(UnitProfile.Role.POINTMAN), &"firearms")
	var t3 := save.train_operative_stat(0, &"vanguard", int(UnitProfile.Role.POINTMAN), &"firearms")
	var t4_cap := not save.train_operative_stat(0, &"vanguard", int(UnitProfile.Role.POINTMAN), &"firearms")
	var train_ok := t1 and t2 and t3 and t4_cap and int(save.campaign_state["total_rp"]) == 10 and p.stat_tier(&"firearms") == 3
	var roundtrip := ProgressionSave.load_from_string(save.save_json())
	var rt_ok := roundtrip != null and not roundtrip.profiles.is_empty() and (roundtrip.profiles[0] as UnitProfile).stat_tier(&"firearms") == 3
	_check("r6_acoustics_leadership_and_training", acoustic_ok and default_lead and trained_lead and train_ok and rt_ok)


func _test_five_state_morale() -> void:
	# REA wave 2, item 11 (Battle Brothers): the exact five-state list,
	# deterministic event transitions (no dice — a bravery + adjacency
	# threshold check), the rally-back rule, and the fleeing behaviour
	# (no actions, no firing, enemy AI falls back) wired into
	# CombatSystem / SimWorld.
	var S := int(MoraleEngine.MoraleState.STEADY)
	var W := int(MoraleEngine.MoraleState.WAVERING)
	var B := int(MoraleEngine.MoraleState.BREAKING)
	var F := int(MoraleEngine.MoraleState.FLEEING)
	var C := int(MoraleEngine.MoraleState.CONFIDENT)
	var hold := MoraleEngine.apply_morale_event(S, &"ally_killed", 50, 0) == S
	var drop := MoraleEngine.apply_morale_event(S, &"ally_killed", 50, -3) == W
	var rise := MoraleEngine.apply_morale_event(W, &"enemy_killed", 50, 0) == S
	var heavy := MoraleEngine.apply_morale_event(S, &"heavy_hit", 30, 0) == W
	var rally_back := MoraleEngine.apply_morale_event(F, &"rally", 50, 0) == W
	var rally_step := MoraleEngine.apply_morale_event(B, &"rally", 50, 0) == W
	var kill_step := MoraleEngine.apply_morale_event(F, &"enemy_killed", 50, 0) == B
	var brave_hold := MoraleEngine.apply_morale_event(C, &"ally_killed", 100, 0) == C
	var mult_ok := is_equal_approx(MoraleEngine.combat_stat_multiplier(C), 1.1) and is_equal_approx(MoraleEngine.combat_stat_multiplier(S), 1.0) and is_equal_approx(MoraleEngine.combat_stat_multiplier(W), 0.9) and is_equal_approx(MoraleEngine.combat_stat_multiplier(B), 0.8) and is_equal_approx(MoraleEngine.combat_stat_multiplier(F), 0.7)
	var hit_ok := MoraleEngine.hit_modifier(C) == 1 and MoraleEngine.hit_modifier(S) == 0 and MoraleEngine.hit_modifier(W) == -1 and MoraleEngine.hit_modifier(B) == -2 and MoraleEngine.hit_modifier(F) == -3
	var act_ok := MoraleEngine.can_act(S) and MoraleEngine.can_act(B) and not MoraleEngine.can_act(F)
	var w := SimWorld.new()
	w.setup(GreyboxMap.build_default(), 4242)
	var none: Array[AgentCommand] = []
	var op0 := w.add_operative(0, Vector2i(2, 2), none)
	w.add_enemy(10, Vector2i(3, 2), &"patrol_sentry", 0.0)
	op0.morale_state = F
	var no_fire := not w.combat.can_fire(w, op0)
	var rallied := w.combat.rally_unit(w, 0) and op0.morale_state == W
	var fire_back := w.combat.can_fire(w, op0)
	var brain: EnemyAi = w.ai.enemies[10]
	brain.morale_state = F
	brain.ai_tick()
	var enemy_fallback := brain.state == int(EnemyAi.State.FALLBACK_RALLY) and not w.combat.can_fire(w, w.enemy_actors[10])
	var w2 := SimWorld.new()
	w2.setup(GreyboxMap.build_default(), 4243)
	var mv := AgentCommand.new()
	mv.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	mv.target_cell = Vector2i(4, 2)
	var cmds: Array[AgentCommand] = [mv]
	var mop := w2.add_operative(0, Vector2i(2, 2), cmds)
	mop.morale_state = F
	var start_pos := mop.pos
	for _t in range(5):
		w2.step()
	var held := mop.pos == start_pos and not mop.done
	w2.combat.rally_unit(w2, 0)
	for _t2 in range(120):
		w2.step()
	var moved := mop.pos.distance_to(start_pos) > 1.0
	_check("five_state_morale", hold and drop and rise and heavy and rally_back and rally_step and kill_step and brave_hold and mult_ok and hit_ok and act_ok and no_fire and rallied and fire_back and enemy_fallback and held and moved, "rally=%s held=%s moved=%s" % [str(rallied), str(held), str(moved)])


func _test_r6_auto_planner() -> void:
	var m := MapLoader.load_from_json("res://data/maps/op01_glass_house.json")
	var spawns: Array[Vector2i] = []
	for z in m.insertion_zones:
		for c in z.get("cells", []):
			var vc := MapEditorValidator.cell_of(c)
			if m.in_bounds(vc) and not m.is_solid(vc) and not spawns.has(vc):
				spawns.append(vc)
				if spawns.size() >= 2:
					break
	if spawns.is_empty():
		spawns.append(Vector2i(2, 2))
	if spawns.size() == 1:
		spawns.append(spawns[0] + Vector2i(0, 1))
	var auto_plans := AutoPlanner.build_default_plan(m, spawns)
	var has_both := auto_plans.has(0) and auto_plans.has(1)
	var w := SimWorld.new()
	w.setup(m, 77)
	var cmds0: Array[AgentCommand] = []
	if auto_plans.has(0):
		for c0 in auto_plans[0]["commands"]:
			cmds0.append(c0 as AgentCommand)
	var cmds1: Array[AgentCommand] = []
	if auto_plans.has(1):
		for c1 in auto_plans[1]["commands"]:
			cmds1.append(c1 as AgentCommand)
	var op0 := w.add_operative(0, spawns[0], cmds0, 0)
	var op1 := w.add_operative(1, spawns[1], cmds1, 0)
	w.issue_go_code(&"alpha")
	for _t in range(180):
		w.step()
	var moved_ok := op0.pos.distance_to(Vector2(spawns[0]) + Vector2(0.5, 0.5)) > 1.0 and op1.pos.distance_to(Vector2(spawns[1]) + Vector2(0.5, 0.5)) > 1.0
	_check("r6_auto_planner", has_both and not cmds0.is_empty() and not cmds1.is_empty() and moved_ok, "cmds0=%d cmds1=%d" % [cmds0.size(), cmds1.size()])


func _test_space_grunts_procedural_compound_and_decals() -> void:
	var m1 := ProceduralMapGenerator.generate(1337, 22, 16, 5)
	var m2 := ProceduralMapGenerator.generate(1337, 22, 16, 5)
	var m3 := ProceduralMapGenerator.generate(1338, 22, 16, 5)
	var det_ok := ReplayManifest.canonical(m1.to_dict()) == ReplayManifest.canonical(m2.to_dict()) and ReplayManifest.canonical(m1.to_dict()) != ReplayManifest.canonical(m3.to_dict())
	var seeds_valid := true
	for s in [101, 102, 103, 104, 105]:
		var gm := ProceduralMapGenerator.generate(s, 22, 16, 5)
		if not MapEditorValidator.validate(gm, true).is_empty() or gm.door_cells.is_empty() or gm.ai_spawns.is_empty():
			seeds_valid = false
	var drywall_cell := Vector2i(-1, -1)
	for k in m1.wall_materials.keys():
		if m1.wall_materials[k] == &"drywall":
			drywall_cell = k
			break
	var breach_ok := false
	if drywall_cell.x > 0:
		var grid := TacticalGridLayers.from_map(m1)
		var br := grid.apply_breach_blast(m1, drywall_cell.x, drywall_cell.y, 1, 3, TacticalConstants.new())
		breach_ok = br.has(drywall_cell) and not m1.solid_cells.has(drywall_cell)
	var tvfx := TacticalVfx.new()
	tvfx.spawn_breach_shockwave(Vector2(48.0, 48.0))
	tvfx._process(1.0)
	var decal_kept := tvfx.active_count() == 0 and tvfx.decal_count() == 1
	tvfx.clear()
	var decal_cleared := tvfx.decal_count() == 0
	tvfx.free()
	_check("space_grunts_procedural_and_decals", det_ok and seeds_valid and breach_ok and decal_kept and decal_cleared)


func _test_custom_map_share_codec_and_ui_helpers() -> void:
	var src := ProceduralMapGenerator.generate(2026, 20, 14, 4)
	var code := CustomMapIo.encode_share_code(src)
	var decoded := CustomMapIo.decode_share_code(code)
	var roundtrip_ok := decoded != null and decoded.width_cells == src.width_cells and decoded.height_cells == src.height_cells and decoded.objectives.size() == src.objectives.size()
	var reject_ok := (
		CustomMapIo.decode_share_code("") == null
		and CustomMapIo.decode_share_code("BAD:1234") == null
		and CustomMapIo.decode_share_code("TPS1:%%%") == null
		and CustomMapIo.decode_share_code("TPS1:e30=") == null
	)
	var swipe_ok := (
		UiKit.classify_axis_swipe(Vector2(4.0, -5.0)) == Vector2i.ZERO
		and UiKit.classify_axis_swipe(Vector2(24.0, 6.0)) == Vector2i(1, 0)
		and UiKit.classify_axis_swipe(Vector2(-3.0, -18.0)) == Vector2i(0, -1)
	)
	var safe := UiKit.safe_area_margins(Vector2(720.0, 1604.0))
	var safe_ok := safe.has("top") and safe.has("bottom") and float(safe["top"]) >= 0.0 and float(safe["bottom"]) >= 0.0
	_check("custom_map_codec_and_ui", code.begins_with(CustomMapIo.SHARE_PREFIX) and roundtrip_ok and reject_ok and swipe_ok and safe_ok)
