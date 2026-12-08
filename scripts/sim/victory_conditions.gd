# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name VictoryConditions
extends RefCounted


const DEFAULT_WIN_HOLD_TICKS := 180
const DEFAULT_DEFEAT_GRACE_TICKS := 360

var status: StringName = &"ongoing"
var reason: StringName = &""
var win_hold_counter: int = 0
var defeat_grace_counter: int = 0
var resolved_tick: int = -1


func reset() -> void:
	status = &"ongoing"
	reason = &""
	win_hold_counter = 0
	defeat_grace_counter = 0
	resolved_tick = -1


func step(world: SimWorld) -> Dictionary:
	if world == null or status != &"ongoing":
		return to_dict()
	var eval := evaluate(world)
	var candidate: StringName = eval["status"]
	if candidate == &"defeat":
		win_hold_counter = 0
		var need_grace := int(eval.get("grace_ticks", 0))
		defeat_grace_counter += 1
		if defeat_grace_counter >= maxi(1, need_grace):
			status = &"defeat"
			reason = eval["reason"]
			resolved_tick = world.tick
			world.journal.append({"t": world.tick, "ev": "mission_defeat", "reason": String(reason)})
		return to_dict()
	defeat_grace_counter = 0
	if candidate == &"victory":
		var need_hold := int(eval.get("hold_ticks", 0))
		win_hold_counter += 1
		if win_hold_counter >= maxi(1, need_hold):
			status = &"victory"
			reason = eval["reason"]
			resolved_tick = world.tick
			world.journal.append({"t": world.tick, "ev": "mission_victory", "reason": String(reason)})
		return to_dict()
	win_hold_counter = 0
	return to_dict()


func evaluate(world: SimWorld) -> Dictionary:
	if world == null or world.map == null:
		return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	if world.special_objects != null and world.special_objects.any_detonated():
		return {"status": &"defeat", "reason": &"bomb_detonated", "hold_ticks": 0, "grace_ticks": 0}
	# REA wave 2 — graduated ROE (SWAT 4, IDEAS-ONLY): the mission-rules
	# fail states (hostage casualty, surrendering suspect killed) are
	# instant defeat, with zero grace. MissionRules.evaluate was
	# previously only read by the grader, so a hostage death never ended
	# the mission — now it does, here.
	var rules := MissionRules.evaluate(world)
	if bool(rules.get("failed", false)):
		return {"status": &"defeat", "reason": String(rules.get("reason", "roe_violation")), "hold_ticks": 0, "grace_ticks": 0}
	var ops_alive := 0
	var ops_kia := 0
	var all_finished := not world.operatives.is_empty()
	for o in world.operatives:
		if o.is_alive():
			ops_alive += 1
		else:
			ops_kia += 1
		all_finished = all_finished and (o.done or o.halted or not o.is_alive())
	var enemies_alive := 0
	for op in world.enemy_actors.values():
		var e: SimOperative = op
		if e == null or not e.is_alive():
			continue
		var brain: EnemyAi = world.ai.enemies.get(e.id)
		if brain != null and brain.state == int(EnemyAi.State.SURRENDER):
			continue
		enemies_alive += 1
	var hostages_total := world.map.hostage_spawns.size()
	var hostages_extracted := 0
	for hs in world.map.hostage_spawns:
		var hc := CpuCommander._cell_from_entry(hs)
		if _hostage_evacuated(world, hc):
			hostages_extracted += 1
	var hostages_kia := 0
	var defeat_rules: Array = world.map.defeat_rules
	if defeat_rules.is_empty():
		if not world.operatives.is_empty() and ops_alive == 0:
			return {"status": &"defeat", "reason": &"squad_wiped", "hold_ticks": 0, "grace_ticks": 0}
	else:
		for raw_rule in defeat_rules:
			if typeof(raw_rule) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = raw_rule
			var kind := String(r.get("kind", ""))
			var grace := clampi(int(r.get("grace_ticks", 0)), 0, 1800)
			if kind == "squad_wiped" and not world.operatives.is_empty() and ops_alive == 0:
				return {"status": &"defeat", "reason": &"squad_wiped", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "max_operative_kia" and ops_kia > int(r.get("limit", 0)):
				return {"status": &"defeat", "reason": &"max_operative_kia", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "max_hostage_kia" and hostages_kia > int(r.get("limit", 0)):
				return {"status": &"defeat", "reason": &"max_hostage_kia", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "tick_limit" and world.tick > int(r.get("max_ticks", 7200)):
				return {"status": &"defeat", "reason": &"tick_limit", "hold_ticks": 0, "grace_ticks": grace}
	var victory_rules: Array = world.map.victory_rules
	var special_left := world.special_objects.incomplete_count() if world.special_objects != null else 0
	if victory_rules.is_empty():
		var objectives_left := _count_unreached_objectives(world)
		if all_finished and world.pending.is_empty() and world.entities.is_empty() and objectives_left == 0 and special_left == 0:
			return {"status": &"victory", "reason": &"objectives_complete", "hold_ticks": 0, "grace_ticks": 0}
		return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	var max_hold := 0
	for raw_rule in victory_rules:
		if typeof(raw_rule) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = raw_rule
		var kind := String(r.get("kind", ""))
		var hold := clampi(int(r.get("hold_ticks", 0)), 0, 1800)
		if bool(r.get("use_hold_timer", false)) and hold <= 0:
			hold = DEFAULT_WIN_HOLD_TICKS
		max_hold = maxi(max_hold, hold)
		if kind == "secure_objectives":
			if _count_unreached_objectives(world) > 0 or special_left > 0:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
		elif kind == "complete_special_objects":
			if special_left > 0:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
		elif kind == "eliminate_threats":
			if enemies_alive > 0:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
		elif kind == "extract_hostages":
			if hostages_total > 0 and hostages_extracted < hostages_total:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	if special_left > 0:
		return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	return {"status": &"victory", "reason": &"rules_satisfied", "hold_ticks": max_hold, "grace_ticks": 0}


static func _count_unreached_objectives(world: SimWorld) -> int:
	var left := 0
	for fl in range(world.floor_maps.size()):
		var fm: GreyboxMap = world.floor_maps[fl]
		for obj in fm.objectives:
			var cell := CpuCommander._cell_from_entry(obj)
			if fm.in_bounds(cell) and not world._has_ops_at_floor(cell, fl):
				left += 1
	return left


static func _hostage_evacuated(world: SimWorld, cell: Vector2i) -> bool:
	if not world.map.in_bounds(cell):
		return false
	var on_extraction := false
	for z in world.map.extraction_zones:
		if CpuCommander._cell_from_entry(z) == cell:
			on_extraction = true
			break
	if not on_extraction:
		return false
	for o in world.operatives:
		if o.is_alive() and GridUtil.cell_of(o.pos) == cell:
			return true
	return false


func to_dict() -> Dictionary:
	return {
		"status": String(status),
		"reason": String(reason),
		"win_hold_counter": win_hold_counter,
		"defeat_grace_counter": defeat_grace_counter,
		"resolved_tick": resolved_tick,
	}


static func from_dict(d: Dictionary) -> VictoryConditions:
	var v := VictoryConditions.new()
	v.status = StringName(String(d.get("status", "ongoing")))
	v.reason = StringName(String(d.get("reason", "")))
	v.win_hold_counter = int(d.get("win_hold_counter", 0))
	v.defeat_grace_counter = int(d.get("defeat_grace_counter", 0))
	v.resolved_tick = int(d.get("resolved_tick", -1))
	return v
