# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TapInController
extends Node2D


var world: SimWorld = null
var lockstep: LockstepSession = null
var op_id: int = -1
var _pending: Array[OverrideCommand] = []


func ingest(move_dir: Vector2, aim_deg: float, fire_pressed: bool, use_slot: bool, target_floor: int = -1) -> bool:
	if world == null or op_id < 0:
		return false
	var oc := OverrideCommand.new()
	oc.op_id = op_id
	oc.move_dir = move_dir
	oc.aim_deg = aim_deg
	oc.fire_pressed = fire_pressed
	oc.use_slot = use_slot
	oc.preserve_plan = use_slot
	oc.target_floor = target_floor
	return _queue_command(oc)


func request_release(id: int) -> bool:
	if world == null or id < 0:
		return false
	# Unsent taps can be cancelled without spending CP. A redirect already
	# sent to a peer must be followed by a release in a later input frame.
	var needs_release := world.has_suspended_plan(id)
	var cancelled := false
	if lockstep != null and lockstep.session_active:
		if lockstep.has_outgoing_override(id, true):
			return false
		cancelled = lockstep.cancel_unsent_redirect(id)
		needs_release = needs_release or lockstep.has_outgoing_override(id, false)
	else:
		for command in _pending.duplicate():
			if command.op_id == id:
				if command.release_ai:
					return false
				if command.use_slot:
					_pending.erase(command)
					cancelled = true
	if not needs_release:
		if cancelled:
			op_id = -1
		return cancelled
	var oc := OverrideCommand.new()
	oc.op_id = id
	oc.release_ai = true
	if not _queue_command(oc):
		return false
	op_id = -1
	return true


func _queue_command(command: OverrideCommand) -> bool:
	if lockstep != null and lockstep.session_active:
		return lockstep.queue_override(command)
	_pending.append(command)
	return true


func apply_pending() -> void:
	for command in _pending:
		command.tick = world.tick + 1
		world.apply_override(command)
	_pending.clear()


func ingest_cell_target(op: SimOperative, cell: Vector2i) -> bool:
	if world == null or op == null or not op.is_alive():
		return false
	if not world.can_redirect(op.id) or not world.can_reach_redirect(op, cell):
		return false
	if lockstep != null and lockstep.session_active:
		if lockstep.has_outgoing_override(op.id, true) or (not world.has_suspended_plan(op.id) and lockstep.has_outgoing_override(op.id, false)):
			return false
	else:
		for pending in _pending:
			if pending.op_id == op.id:
				return false
	op_id = op.id
	var center := Vector2(cell) + Vector2(0.5, 0.5)
	var aim := op.facing_deg if cell == GridUtil.cell_of(op.pos) else CombatSystem.angle_to(op.pos, center)
	if aim == 0.0:
		aim = 0.001
	var target_vec := Vector2(float(cell.x), float(cell.y))
	return ingest(target_vec, aim, false, true, op.floor_idx)


func release_ai() -> void:
	op_id = -1
	_pending.clear()
