# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# Historical rules_revision < 3 (rev 1 / rev 2) IEEE-754 replay compatibility
# decoder (CP-124). Isolates legacy float stepping so pre-GT-5 fixtures
# (e.g. tests/fixtures/patrol_op02_a0861d9.json) verify bit-for-bit while
# all live rules_revision >= 3 simulation runs pure integer Q16.16 FpMath.
class_name LegacyFloatReplay
extends RefCounted


static func step_active_path_rev2(world: SimWorld, actor: SimOperative) -> bool:
	var fmap: GreyboxMap = world.map_on_floor(actor.floor_idx)
	var rem: float = actor.speed_cells_per_sec() * SimWorld.DT
	while rem > 0.00001 and actor.path_index < actor.active_path.size() - 1:
		var tgt: Vector2 = actor.active_path[actor.path_index + 1]
		var delta: Vector2 = tgt - actor.pos
		var dist: float = delta.length()
		if dist <= 0.0001:
			actor.pos = tgt
			actor.path_index += 1
			continue
		var cand: Vector2 = tgt if dist <= rem else actor.pos + delta * (rem / dist)
		var cand_cell: Vector2i = GridUtil.cell_of(cand)
		if not fmap.in_bounds(cand_cell) or fmap.is_solid(cand_cell):
			actor.active_path = PackedVector2Array()
			actor.path_index = 0
			return false
		actor.pos = cand
		if actor.field_of_fire_deg < 0:
			actor.facing_deg = rad_to_deg(delta.angle())
		if dist <= rem:
			rem -= dist
			actor.path_index += 1
		else:
			rem = 0.0
	if actor.path_index >= actor.active_path.size() - 1:
		actor.active_path = PackedVector2Array()
		actor.path_index = 0
		return true
	return false


static func step_move_rev2(world: SimWorld, o: SimOperative, fmap: GreyboxMap) -> Dictionary:
	var speed: float = o.speed_cells_per_sec()
	var remaining: float = speed * SimWorld.DT + o.move_carry
	o.move_carry = 0.0
	var committed: bool = false
	while remaining > 0.0 and o.path_index < o.active_path.size() - 1:
		var target: Vector2 = o.active_path[o.path_index + 1]
		var to_target: Vector2 = target - o.pos
		var dist: float = to_target.length()
		if dist <= 0.0:
			o.path_index += 1
			continue
		var cand: Vector2
		var next_idx: int
		var rem_after: float
		if dist <= remaining:
			cand = target
			next_idx = o.path_index + 1
			rem_after = remaining - dist
		else:
			cand = o.pos + to_target * (remaining / dist)
			next_idx = o.path_index
			rem_after = 0.0
		var cell: Vector2i = GridUtil.cell_of(cand)
		if not fmap.in_bounds(cell) or fmap.is_solid(cell):
			if o.move_blocked_from == 0:
				o.move_blocked_from = world.tick
				world.journal.append({"t": world.tick, "ev": &"move_blocked", "op": o.id, "x": cand.x, "y": cand.y})
			elif world.tick - o.move_blocked_from >= SimWorld.BLOCKED_HALT_TICKS:
				o.halted = true
				o.active_path = PackedVector2Array()
				o.path_index = 0
				o.move_blocked_from = 0
				world.journal.append({"t": world.tick, "ev": &"move_blocked_halt", "op": o.id, "x": cand.x, "y": cand.y, "blocked_for": SimWorld.BLOCKED_HALT_TICKS})
			break
		o.pos = cand
		o.path_index = next_idx
		remaining = rem_after
		var heading: Vector2 = to_target.normalized()
		committed = true
		if o.move_blocked_from != 0:
			world.journal.append({"t": world.tick, "ev": &"move_unblocked", "op": o.id, "x": cand.x, "y": cand.y})
			o.move_blocked_from = 0
		if o.field_of_fire_deg < 0:
			o.facing_deg = rad_to_deg(heading.angle())
	return {"committed": committed, "remaining": remaining}


static func fire_hit_rev2(world: SimWorld, shooter: SimOperative, target_pos: Vector2) -> bool:
	var dist: float = shooter.pos.distance_to(target_pos)
	var acc: float = clampf(
		CombatSystem.accuracy(shooter.stance, dist, world.ballistics.suppressed_ticks(shooter.id) > 0) + shooter.firearms_accuracy_bonus(),
		CombatSystem.MIN_ACCURACY,
		CombatSystem.MAX_ACCURACY
	)
	return world.rng.next_float() < acc
