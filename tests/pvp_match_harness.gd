# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("[PVP] FAIL ", what)


func _run() -> void:
	_check_maps()
	_check_equipment()
	_check_breach()
	_check_extraction()
	_check_multiplayer_tapin()
	_check_plans()
	print("[PVP] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _check_maps() -> void:
	var maps: Array[GreyboxMap] = []
	for file in DirAccess.get_files_at("res://data/maps"):
		if file.begins_with("op") and file.ends_with(".json"):
			maps.append(MapLoader.load_from_json("res://data/maps/" + file))
	_check(maps.size() == 10, "all campaign maps loaded")
	maps.append(ProceduralMapGenerator.generate(1337, 20, 14, 5))
	for m in maps:
		for mode in ["coop", "pvp", "extraction"]:
			var key := "coop" if mode == "coop" else "pvp"
			var cells := MultiplayerSetup.spawn_cells(m, key, mode == "extraction")
			_check(cells.size() == 4 and MultiplayerSetup.map_problem(m, key, mode == "extraction") == "", "%s valid spawns and targets" % mode)
			for c in cells:
				_check(cells.count(c) == 1 and not m.is_solid(c), "spawns are unique and walkable")
			var copy := MapLoader.load_from_string(JSON.stringify(m.to_dict()))
			_check(cells == MultiplayerSetup.spawn_cells(copy, key, mode == "extraction"), "map import preserves spawn order")
	var custom := GreyboxMap.new()
	_check(MultiplayerSetup.map_problem(custom, "pvp", false) != "", "reject missing insertion")
	custom.insertion_zones = [{"cells": [[0, 0]]}]
	_check(MultiplayerSetup.map_problem(custom, "pvp", true) != "", "reject missing extraction objectives")
	custom.objectives = [{"cell": [2, 2]}]
	_check(MultiplayerSetup.map_problem(custom, "pvp", true) != "", "reject missing exit")
	custom.width_cells = 3
	custom.height_cells = 1
	_check(MultiplayerSetup.map_problem(custom, "pvp", false) != "", "reject insufficient spawn space")


func _check_equipment() -> void:
	var base := MultiplayerSetup.team("pvp")
	var team: Array = JSON.parse_string(JSON.stringify(base))
	_check(MultiplayerSetup.valid_team(team, "pvp", true), "default kits survive network serialization")
	var stock := MultiplayerSetup.loadout([base, team], "pvp", true)
	_check(stock.size() == 4 and stock[0].caliber == stock[2].caliber and stock[1].heartbeat_radius == stock[3].heartbeat_radius, "equal kits")
	var profile := UnitProfile.new()
	profile.operative_id = 1
	profile.equip(&"weapon_rifle_ap")
	profile.equip(&"armor_shield")
	profile.equip(&"tool_electronics")
	profile.training_tiers[&"leadership"] = 3
	var dead := UnitProfile.new()
	dead.operative_id = 0
	dead.status = &"kia"
	var trained := MultiplayerSetup.team("pvp", [profile, dead])
	_check(not MultiplayerSetup.valid_team(trained, "pvp", true), "personal kits rejected in equal play")
	var open := MultiplayerSetup.loadout([team, trained], "pvp", false)
	_check(open.size() == 4 and open[2].armor_class == "shield" and open[2].caliber == "7.62" and open[2].skills.leadership == 90, "open roster applies kit and training and skips KIA")
	team[0].skills.firearms = 60.5
	_check(not MultiplayerSetup.valid_team(team, "pvp", false), "reject fractional skill")
	team[0].skills.firearms = 60
	team[0].items[0] = "armor_shield"
	_check(not MultiplayerSetup.valid_team(team, "pvp", false), "reject wrong slot")
	team[0].items.resize(ArmoryCatalog.STANDARDIZED_LOADOUT_POINTS + 1)
	_check(not MultiplayerSetup.valid_team(team, "pvp", true), "reject oversized kit")


func _world(extraction: bool, both: bool = false) -> SimWorld:
	var map := GreyboxMap.build_default()
	map.objectives = [{"cell": [2, 2]}, {"cell": [13, 2]}] if both else [{"cell": [2, 2]}]
	map.extraction_zones = [{"cells": [[2, 4], [13, 4]]}]
	var world := SimWorld.new()
	world.setup(map, 1337)
	world.pvp = PvpMatch.new()
	world.pvp.setup(world.floor_maps, extraction)
	for id in range(2):
		var x := 2 if id == 0 else 13
		var op := world.add_operative(id, Vector2i(x, 2), [RoutePlanner.move_cmd(Vector2i(x, 4))])
		op.faction_id = id
		op.owner_peer_id = id
	return world


func _finish(world: SimWorld) -> int:
	for i in range(100):
		if world.pvp.winner != PvpMatch.PLAYING:
			break
		world.step()
	return world.pvp.winner


func _check_breach() -> void:
	var w := _world(false)
	_check(_finish(w) == 0, "living breacher reaching all targets and exit wins")
	w = _world(false, true)
	_check(_finish(w) == 1 and w.pvp.reached.size() == 1, "defenders cannot complete breacher checkpoints")
	for side in range(2):
		w = _world(false)
		w.operatives[side].hp = 0
		_check(_finish(w) == 1 - side, "only surviving faction wins")
	w = _world(false)
	for op in w.operatives:
		op.hp = 0
	_check(_finish(w) == PvpMatch.DRAW and w.pvp.reached.is_empty(), "mutual wipe is a draw, no posthumous objectives")
	w = _world(false)
	w.operatives[0].halted = true
	_check(_finish(w) == 1, "reaching a checkpoint without an exit fails the breach")
	w = _world(false)
	w.pvp.objectives.clear()
	_check(_finish(w) == PvpMatch.DRAW, "no target awards no automatic defense")


func _check_extraction() -> void:
	var w := _world(true)
	var initial := MissionSnapshot.capture(w)
	w.step()
	_check(w.pvp.carriers.has(0) and not w.pvp.carriers.has(1) and w.pvp.winner == PvpMatch.PLAYING, "intel alone cannot win")
	var restored := SimWorld.new()
	restored.restore_from_data(w.snapshot_data())
	_check(restored.state_hash() == w.state_hash(), "snapshot keeps carriers and acquisition tick")
	_check(_finish(w) == 0 and _finish(restored) == 0 and restored.state_hash() == w.state_hash(), "only intel carrier extracts")
	var saved := ReplayManifest.create(w, initial, [], [])
	var readback := ReplayStore.decode_share_string(ReplayStore.encode_share_string(saved))
	var result := ReplayPlayer.verify(readback.manifest) if readback.ok else readback
	_check(result.ok, "extraction survives replay share and playback: " + result.reason)
	w = _world(true, true)
	_check(_finish(w) == PvpMatch.DRAW and w.pvp.reason.contains("same tick"), "simultaneous extraction draws")
	w = _world(true, true)
	w.step()
	w.operatives[0].hp = 0
	_check(_finish(w) == 1 and not w.pvp.carriers.has(0), "dead carrier drops intel and P2 can still extract")
	w = _world(true)
	w.step()
	w.operatives[0].hp = 0
	_check(_finish(w) == PvpMatch.DRAW, "elimination without intel cannot win extraction")
	w = _world(true)
	w.operatives[0].halted = true
	w.add_operative(2, Vector2i(2, 4), [])
	_check(_finish(w) == PvpMatch.DRAW, "a teammate parked at the exit cannot remotely extract intel")


func _check_multiplayer_tapin() -> void:
	var w := _world(false)
	w.squad_config = SquadConfig.new()
	w.squad_config.add_member(&"red", 0)
	w.squad_config.set_leader_leadership(&"red", 100)
	w.add_operative(2, Vector2i(4, 2), []).owner_peer_id = 0
	for id in range(2):
		var command := OverrideCommand.new()
		command.tick = 1
		command.op_id = id
		command.preserve_plan = true
		command.use_slot = true
		command.move_dir = Vector2(2 if id == 0 else 13, 5)
		w.apply_override(command)
	w.step()
	_check(w.tapin_points_for(2) == 3 and w.tapin_points_for(1) == 3, "CP follows the player slot")
	for i in range(SimConstants.TAPIN_HANDOFF_TICKS):
		w.step()
	_check(w.can_redirect(0) and not w.can_redirect(2), "one active unit per player")
	w.release_tapin(0)
	w.step()
	_check(w.tapin_cooldown_for(2) == 384 and w.tapin_cooldown_for(1) == 0 and w.has_suspended_plan(1), "leadership capped at 20%, cooldown isolated")


func _check_plans() -> void:
	var m := GreyboxMap.build_default()
	var start := Vector2i(6, 6)
	var route: Array[Vector2i] = [Vector2i(7, 6), Vector2i(8, 6), Vector2i(9, 6)]
	var commands := RoutePlanner.compile_commands(m, start, route, {start: &"alpha"}, {start: {"mode": &"clear", "stance": &"blitz", "fof": 15, "action": AgentCommand.ActionKind.FLASHBANG}})
	var rows := []
	for command in commands:
		rows.append(command.to_dict())
	var decoded := PeerPlan.decode(JSON.stringify({"0": rows}), [0], [start], [m])
	_check(not decoded.is_empty() and decoded[0].cells == route and decoded[0].waits[start] == &"alpha", "reconstruct peer actions and waits through a door")
	_check(PeerPlan.decode('{"0":[]}', [1], [start, start], [m]).is_empty(), "reject plan for wrong owner")
	_check(PeerPlan.decode('{"0":[]}', [0], [start], [m]).size() == 1, "accept empty hold")
	_check(PeerPlan.decode('{"0":[null]}', [0], [start], [m]).is_empty(), "reject malformed command")
	for mutation in [[0, "stance_name", "teleport"], [1, "mode_name", "unknown"], [2, "bearing_deg", 999], [3, "go_code", "echo"], [4, "target_cell_x", 15], [5, "target_cell_x", 7.5], [5, "target_floor", 1], [5, "command_type", AgentCommand.CommandType.USE_STAIRS], [5, "operative_id", 1], [5, "target_cell_y", []]]:
		var changed := rows.duplicate(true)
		changed[mutation[0]][mutation[1]] = mutation[2]
		_check(PeerPlan.decode(JSON.stringify({"0": changed}), [0], [start], [m]).is_empty(), "reject invalid %s" % mutation[1])
