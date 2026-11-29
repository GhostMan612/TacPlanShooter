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
	print("[W2_PHASE_B] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_unified_range_map_and_perimeter_guard()
	_test_switch_system_and_snapshot_parity()
	_test_tactical_scanner_fog_safety()
	print("[W2_PHASE_B] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_unified_range_map_and_perimeter_guard() -> void:
	var m := GreyboxMap.build_default()
	m.wall_materials[Vector2i(8, 3)] = &"drywall"
	m.wall_materials[Vector2i(1, 0)] = &"drywall"
	var grid := TacticalGridLayers.from_map(m)
	var f_cells: Array[Vector2i] = [Vector2i(5, 3)]
	var e_cells: Array[Vector2i] = [Vector2i(7, 3)]
	var h_cells: Array[Vector2i] = [Vector2i(11, 3)]
	var preview := grid.assess_blast_preview(m, Vector2i(6, 3), 2, f_cells, e_cells, h_cells, true)
	_check(int(preview["friendly_hits"]) == 1 and int(preview["enemy_hits"]) == 1 and int(preview["hostage_hits"]) == 0, "blast preview respects center wall occlusion for hostage behind wall")
	var rmap: PackedByteArray = preview["range_map"]
	var breached := grid.apply_range_structural_damage(m, rmap, 5)
	_check(breached.has(Vector2i(8, 3)), "interior drywall converts to rubble")
	_check(not breached.has(Vector2i(1, 0)) and grid.tile_at(1, 0) == int(TacticalGridLayers.TileType.WALL_INDESTRUCTIBLE), "perimeter wall protected against breach")
	var blast_huge := grid.apply_breach_blast(m, 1, 1, 2, 999)
	_check(not blast_huge.has(Vector2i(0, 1)) and not blast_huge.has(Vector2i(1, 0)), "legacy apply_breach_blast preserves perimeter borders")


func _test_switch_system_and_snapshot_parity() -> void:
	var m := GreyboxMap.build_default()
	m.door_open[Vector2i(8, 6)] = false
	m.door_states[Vector2i(8, 6)] = &"LOCKED"
	m.switches = [{"id": "gate_ctrl", "floor": 0, "cell": [3, 6], "kind": "mag_lock", "linked_doors": [[8, 6]], "active": false}]
	var w1 := SimWorld.new()
	w1.setup(m, 555)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	cmd.target_cell = Vector2i(4, 6)
	var cmds: Array[AgentCommand] = [cmd]
	w1.add_operative(0, Vector2i(2, 6), cmds, 0)
	for _i in range(40):
		w1.step()
	_check(bool(m.door_open[Vector2i(8, 6)]) == false, "source blueprint untouched")
	_check(bool(w1.map.door_open.get(Vector2i(8, 6), false)), "switch opened linked mag-locked door")
	_check(w1.door_system.is_passable(Vector2i(8, 6)), "door_system updated passable")
	var snap := w1.snapshot_data()
	var w2 := SimWorld.new()
	w2.setup(m, 1)
	w2.restore_from_data(snap)
	_check(w1.state_hash() == w2.state_hash(), "switch system snapshot hash matches")


func _test_tactical_scanner_fog_safety() -> void:
	var m := GreyboxMap.build_default()
	m.switches = [{"id": "sw_a", "floor": 0, "cell": [4, 4], "kind": "power_grid", "linked_doors": [], "active": false}]
	var w := SimWorld.new()
	w.setup(m, 99)
	w.add_enemy(99, Vector2i(11, 5), &"room_anchor", 180.0, 0)
	var unseen := TacticalScanner.inspect_cell(m, w, 0, Vector2i(11, 5), int(TacticalScanner.Visibility.UNSEEN))
	_check(String(unseen["category"]) == "unseen" and String(unseen["title"]).find("HOSTILE") == -1, "scanner hides enemies in unseen cells")
	var live_enemy := TacticalScanner.inspect_cell(m, w, 0, Vector2i(11, 5), int(TacticalScanner.Visibility.LIVE))
	_check(String(live_enemy["category"]) == "hostile" and int(live_enemy["threat_level"]) == 2, "scanner exposes visible hostile intel")
	var live_sw := TacticalScanner.inspect_cell(m, w, 0, Vector2i(4, 4), int(TacticalScanner.Visibility.LIVE))
	_check(String(live_sw["category"]) == "switch", "scanner inspects switch entity")
