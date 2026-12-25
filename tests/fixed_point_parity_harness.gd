# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0
var _started: bool = false


func _init() -> void:
	failures = 0
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[FP_PARITY] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	if _started:
		return
	_started = true
	_test_static_zero_float_audit()
	_test_rust_vs_gdscript_fp_math()
	_test_multimap_sim_parity()
	await _test_render_snapshot_pod()
	_test_rules_revision_compat()
	SimBackend.set_force_gdscript(false)
	print("[FP_PARITY] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if not name.begins_with("."):
			var full: String = dir_path.path_join(name)
			if dir.current_is_dir():
				_collect_gd_files(full, out)
			elif name.ends_with(".gd"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


func _test_static_zero_float_audit() -> void:
	var files: Array[String] = []
	_collect_gd_files("res://scripts/sim", files)
	files.sort()
	var rx_fn := RegEx.new()
	rx_fn.compile("\\b(sin|cos|tan|asin|acos|atan|atan2|sqrt|pow|exp|log|deg_to_rad|rad_to_deg|angle_difference|from_angle)\\s*\\(")
	var rx_meth := RegEx.new()
	rx_meth.compile("\\.(angle|angle_to|angle_to_point|rotated|normalized|distance_to|length)\\s*\\(")
	var violations: Array[String] = []
	var scanned: int = 0
	for path in files:
		if path.ends_with("/visibility.gd") or path.ends_with("/legacy_float_replay.gd"):
			continue
		scanned += 1
		var src: String = FileAccess.get_file_as_string(path)
		var lines: PackedStringArray = src.split("\n")
		for idx in range(lines.size()):
			var code: String = lines[idx].split("#")[0]
			if rx_fn.search(code) != null:
				violations.append("%s:%d %s" % [path, idx + 1, code.strip_edges()])
				continue
			var m: RegExMatch = rx_meth.search(code)
			if m != null:
				var hit: String = m.get_string(0)
				if hit.begins_with(".length") and (path.ends_with("/replay_manifest.gd") or path.ends_with("/tactical_plan_schema.gd")):
					continue
				if hit.begins_with(".angle_to") and code.contains("CombatSystem.angle_to("):
					continue
				violations.append("%s:%d %s" % [path, idx + 1, code.strip_edges()])
	if not violations.is_empty():
		for v in violations.slice(0, 10):
			print("[FP_PARITY] FLOAT_VIOLATION ", v)
	_check(scanned >= 44 and violations.is_empty(), "static audit finds 0 float trig/sqrt/normalize/distance sites across %d live scripts/sim files" % scanned)


func _test_rust_vs_gdscript_fp_math() -> void:
	_check(SimBackend.is_native_available(), "TacPlanNativeSim GDExtension is loaded")
	_check(SimBackend.native_abi_version() == 2, "TacPlanNativeSim reports ABI version 2")
	var rng := DeterministicRng.from_seed(4805)
	var edge_vecs: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(65536, 0), Vector2i(0, 65536), Vector2i(-65536, 0), Vector2i(0, -65536),
		Vector2i(65536, 65536), Vector2i(-65536, 65536), Vector2i(-65536, -65536), Vector2i(65536, -65536),
		Vector2i(1, 0), Vector2i(0, -1), Vector2i(3536, 0), Vector2i(3 * 65536, 4 * 65536),
		Vector2i(-196608, 262144), Vector2i(2097152, -1310720),
	]
	var mismatches: int = 0
	var total: int = 2000
	for i in range(total):
		var dx: int
		var dy: int
		if i < edge_vecs.size():
			dx = edge_vecs[i].x
			dy = edge_vecs[i].y
		else:
			dx = rng.next_range(-2097152, 2097152)
			dy = rng.next_range(-2097152, 2097152)
		SimBackend.set_force_gdscript(false)
		var nat_m: PackedInt32Array = SimBackend.fp_vec_metrics(dx, dy)
		SimBackend.set_force_gdscript(true)
		var gd_m: PackedInt32Array = SimBackend.fp_vec_metrics(dx, dy)
		if nat_m != gd_m:
			mismatches += 1
		var deg_q16: int = (i - 1000) * 40000 if i >= 4 else (i * 90 * 65536)
		SimBackend.set_force_gdscript(false)
		var nat_sc: PackedInt32Array = SimBackend.fp_sin_cos_deg(deg_q16)
		SimBackend.set_force_gdscript(true)
		var gd_sc: PackedInt32Array = SimBackend.fp_sin_cos_deg(deg_q16)
		if nat_sc != gd_sc:
			mismatches += 1
		var px: int = rng.next_range(0, 1048576)
		var py: int = rng.next_range(0, 1048576)
		var step_q16: int = 4369 if (i % 3 == 0) else (6990 if (i % 3 == 1) else 2184)
		SimBackend.set_force_gdscript(false)
		var nat_st: PackedInt32Array = SimBackend.fp_step_toward(px, py, px + dx, py + dy, step_q16)
		SimBackend.set_force_gdscript(true)
		var gd_st: PackedInt32Array = SimBackend.fp_step_toward(px, py, px + dx, py + dy, step_q16)
		if nat_st != gd_st:
			mismatches += 1
		var facing_q16: int = rng.next_range(-180 * 65536, 360 * 65536)
		var limit_q16: int = 60 * 65536
		var range_q16: int = 12 * 65536
		SimBackend.set_force_gdscript(false)
		var nat_c: bool = SimBackend.fp_cone_check(px, py, px + dx, py + dy, facing_q16, limit_q16, range_q16)
		SimBackend.set_force_gdscript(true)
		var gd_c: bool = SimBackend.fp_cone_check(px, py, px + dx, py + dy, facing_q16, limit_q16, range_q16)
		if nat_c != gd_c:
			mismatches += 1
	SimBackend.set_force_gdscript(false)
	_check(mismatches == 0, "2000-sample Rust vs GDScript Q16.16/BAM16 bit-exact parity (mismatches=%d)" % mismatches)


func _cmd_move(cell: Vector2i) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c.target_cell = cell
	return c


func _cmd_wait(code: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.WAIT_GO_CODE
	c.go_code = code
	return c


func _cmd_stance(st: StringName) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.SET_STANCE
	c.stance_name = st
	return c


func _cmd_action(kind: AgentCommand.ActionKind, cell: Vector2i) -> AgentCommand:
	var c := AgentCommand.new()
	c.command_type = AgentCommand.CommandType.PERFORM_ACTION
	c.action_kind = kind
	c.target_cell = cell
	return c


func _run_sim_pass(map_src: GreyboxMap, seed_id: int, force_gd: bool) -> Dictionary:
	SimBackend.set_force_gdscript(force_gd)
	var w := SimWorld.new()
	w.setup(map_src, seed_id)
	var starts: Array[Vector2i] = []
	for z in map_src.insertion_zones:
		for raw in z.get("cells", []):
			var c := MapEditorValidator.cell_of(raw)
			if map_src.in_bounds(c) and not map_src.is_solid(c) and not starts.has(c):
				starts.append(c)
	if starts.size() < 2:
		starts = [Vector2i(2, 2), Vector2i(3, 2)]
	var target_a: Vector2i = Vector2i(mini(map_src.width_cells - 3, starts[0].x + 8), mini(map_src.height_cells - 3, starts[0].y + 4))
	if map_src.is_solid(target_a):
		target_a = starts[0]
	var plan0: Array[AgentCommand] = [_cmd_stance(&"blitz"), _cmd_wait(&"alpha")]
	var leg0: Array[Vector2i] = GridPathfinder.find_path(map_src, starts[0], target_a, true)
	for i in range(1, mini(leg0.size(), 10)):
		plan0.append(_cmd_move(leg0[i]))
	plan0.append(_cmd_action(AgentCommand.ActionKind.SMOKE, starts[0]))
	w.add_operative(0, starts[0], plan0, 0)
	var plan1: Array[AgentCommand] = [_cmd_stance(&"cautious"), _cmd_wait(&"alpha")]
	var leg1: Array[Vector2i] = GridPathfinder.find_path(map_src, starts[1], target_a, true)
	for i in range(1, mini(leg1.size(), 8)):
		plan1.append(_cmd_move(leg1[i]))
	w.add_operative(1, starts[1], plan1, 0)
	var enemy_id: int = 100
	for sp in map_src.ai_spawns:
		var ec := MapEditorValidator.cell_of(sp.get("cell", [10, 6]))
		var fl: int = int(sp.get("floor", 0))
		var arch := StringName(String(sp.get("archetype", "patrol_sentry")))
		var fdeg: float = float(sp.get("facing_deg", 180.0))
		w.add_enemy(enemy_id, ec, arch, fdeg, fl)
		w.configure_enemy_patrol(enemy_id, sp.get("patrol", []), bool(sp.get("rand_patrol", false)))
		enemy_id += 1
	var hashes: Dictionary = {}
	for t in range(1, 241):
		if t == 15:
			w.schedule_go_code(&"alpha")
		if t == 60:
			var oc := OverrideCommand.new()
			oc.tick = 61
			oc.op_id = 1
			oc.move_dir = Vector2(1.0, 0.5)
			oc.aim_deg = 45.0
			w.apply_override(oc)
		w.step()
		if t in [30, 90, 180, 240]:
			hashes[t] = w.state_hash()
	return {
		"rules_revision": w.rules_revision,
		"hashes": hashes,
		"journal": JSON.stringify(w.journal),
	}


func _test_multimap_sim_parity() -> void:
	var cases: Array[Dictionary] = [
		{"name": "op01_glass_house", "map": MapLoader.load_from_json("res://data/maps/op01_glass_house.json"), "seed": 1337},
		{"name": "op05_penthouse_lock", "map": MapLoader.load_from_json("res://data/maps/op05_penthouse_lock.json"), "seed": 2026},
		{"name": "op09_signal_tower", "map": MapLoader.load_from_json("res://data/maps/op09_signal_tower.json"), "seed": 4242},
		{"name": "procedural_4242", "map": ProceduralMapGenerator.generate(4242), "seed": 4242},
	]
	for entry in cases:
		var m: GreyboxMap = entry["map"]
		var nm: String = String(entry["name"])
		var s: int = int(entry["seed"])
		var res_nat: Dictionary = _run_sim_pass(m, s, false)
		var res_gd: Dictionary = _run_sim_pass(m, s, true)
		var rev_ok: bool = int(res_nat["rules_revision"]) == 3 and int(res_gd["rules_revision"]) == 3
		var hashes_ok: bool = (res_nat["hashes"] as Dictionary) == (res_gd["hashes"] as Dictionary)
		var journal_ok: bool = String(res_nat["journal"]) == String(res_gd["journal"])
		_check(rev_ok and hashes_ok and journal_ok, "full 240-tick Native vs GDScript parity on %s (rev=%d)" % [nm, int(res_nat["rules_revision"])])
	SimBackend.set_force_gdscript(false)


func _test_render_snapshot_pod() -> void:
	var m: GreyboxMap = MapLoader.load_from_json("res://data/maps/op05_penthouse_lock.json")
	var w := SimWorld.new()
	w.setup(m, 5555)
	var op0: SimOperative = w.add_operative(0, Vector2i(2, 2), [], 0)
	op0.facing_deg = -90.0
	w.add_operative(1, Vector2i(3, 2), [], 1)
	w.add_enemy(10, Vector2i(8, 6), &"room_anchor", 180.0, 0)
	w.add_enemy(11, Vector2i(8, 6), &"patrol_sentry", 90.0, 1)
	w.add_hostage(0, Vector2i(6, 4), 0)
	var dr: SimDrone = w.spawn_drone(0)
	dr.pos = Vector2(4.5, 4.5)
	SimBackend.set_force_gdscript(false)
	var pod_nat: PackedInt32Array = RenderSnapshot.capture(w, 0, 0)
	SimBackend.set_force_gdscript(true)
	var pod_gd: PackedInt32Array = RenderSnapshot.capture(w, 0, 0)
	SimBackend.set_force_gdscript(false)
	_check(pod_nat == pod_gd and pod_nat.size() == 6 * RenderSnapshot.STRIDE, "RenderSnapshot POD buffer matches Native vs GDScript (%d ints)" % pod_nat.size())
	var origins: Array[Vector2] = RenderSnapshot.fog_origins(pod_nat)
	_check(origins.size() == 2, "RenderSnapshot tags 2 F0 fog origins (op0 + drone, got %d)" % origins.size())
	var lead_idx: int = RenderSnapshot.lead_focus_index(pod_nat)
	_check(lead_idx == 0 and is_equal_approx(RenderSnapshot.facing_deg_at(pod_nat, 0), 270.0), "RenderSnapshot normalizes -90 deg -> 270 deg and tags lead focus")
	var view := WorldView3D.new()
	root.add_child(view)
	view.setup(w, m, 0, Vector2(720.0, 1612.0))
	view.sync_from_world(w, 0, 0)
	var fog := FogLayer.new()
	root.add_child(fog)
	fog.setup(m)
	fog.update_visibility(w, 0, 0)
	var renderer := MapRenderer.new()
	root.add_child(renderer)
	renderer.setup(m)
	renderer.set_render_snapshot(view.last_render_snapshot)
	await process_frame
	_check(view.last_render_snapshot == pod_nat and renderer.last_render_snapshot == pod_nat, "WorldView3D and MapRenderer consume flat POD RenderSnapshot")
	_check(fog.live_polygons_cells().size() >= 1, "FogLayer computes visibility polygons from POD fog origins")
	root.remove_child(renderer)
	renderer.queue_free()
	root.remove_child(fog)
	fog.queue_free()
	root.remove_child(view)
	view.queue_free()
	await process_frame


func _test_rules_revision_compat() -> void:
	var loaded: Dictionary = ReplayStore.load_manifest("res://tests/fixtures/patrol_op02_a0861d9.json")
	_check(bool(loaded.get("ok", false)), "historical rev-1 fixture patrol_op02_a0861d9.json loads")
	if bool(loaded.get("ok", false)):
		var m: ReplayManifest = loaded["manifest"]
		var v: Dictionary = ReplayPlayer.verify(m)
		_check(bool(v.get("ok", false)) and int(v.get("ticks", 0)) == 240, "historical rev-1 fixture verifies at tick 240")
		var w_mid := SimWorld.new()
		var ok_mid: bool = ReplayPlayer.replay_into(w_mid, m.initial_snapshot, m.input_stream, 120)
		_check(ok_mid and w_mid.rules_revision == 1 and w_mid.state_hash() == "b9851fe48bf25727576d10cc31146bf4f07b4bee7a474e17fc813efbee1bdf63", "historical rev-1 fixture matches exact tick-120 hash")
	var w3 := SimWorld.new()
	w3.setup(MapLoader.load_from_json("res://data/maps/op01_glass_house.json"), 9090)
	w3.add_operative(0, Vector2i(2, 2), [_cmd_wait(&"alpha"), _cmd_move(Vector2i(5, 2))], 0)
	var snap0 := MissionSnapshot.capture(w3)
	var go_codes: Array[Dictionary] = [{"t": 10, "code": "alpha"}]
	for t in range(1, 61):
		if t == 10:
			w3.schedule_go_code(&"alpha")
		w3.step()
	var man3 := ReplayManifest.create(w3, snap0, go_codes, [], "op01")
	_check(int(man3.initial_snapshot.get("rules_revision", 0)) == 3, "fresh ReplayManifest stamps rules_revision=3")
	SimBackend.set_force_gdscript(false)
	var v_nat: Dictionary = ReplayPlayer.verify(man3)
	SimBackend.set_force_gdscript(true)
	var v_gd: Dictionary = ReplayPlayer.verify(man3)
	SimBackend.set_force_gdscript(false)
	_check(bool(v_nat.get("ok", false)) and bool(v_gd.get("ok", false)), "rev-3 ReplayManifest verifies bit-identically under Native Rust and GDScript fallback")
