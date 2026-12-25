# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PeerPlan
extends RefCounted


const MAX_COMMANDS := 512
const NUMBERS := ["operative_id", "sequence_index", "command_type", "target_cell_x", "target_cell_y", "target_floor", "bearing_deg", "action_kind"]
const NAMES := ["go_code", "stance_name", "mode_name"]


static func decode(text: String, ids: Array[int], spawns: Array[Vector2i], floors: Array[GreyboxMap]) -> Dictionary:
	var json := JSON.new()
	if floors.is_empty() or not LockstepSession._valid_plan_size(text) or json.parse(text) != OK:
		return {}
	var payload: Variant = json.data
	if not payload is Dictionary or payload.size() != ids.size():
		return {}
	var result := {}
	for id in ids:
		var rows: Variant = payload.get(str(id))
		if id < 0 or id >= spawns.size() or not rows is Array or rows.size() > MAX_COMMANDS:
			return {}
		var plan := _decode_route(rows, spawns[id], floors)
		if plan.is_empty():
			return {}
		result[id] = plan
	return result


static func _valid_row(row: Variant) -> bool:
	if not row is Dictionary or row.size() != NUMBERS.size() + NAMES.size():
		return false
	for field in NUMBERS:
		if not LockstepSession.is_whole(row.get(field)):
			return false
	for field in NAMES:
		if not row.get(field) is String or row[field].length() > 16:
			return false
	if not AgentCommand.CommandType.values().has(int(row.command_type)) or not AgentCommand.ActionKind.values().has(int(row.action_kind)):
		return false
	if not SimConstants.STANCE_SPEED_MULTIPLIERS.has(StringName(row.stance_name)):
		return false
	if row.mode_name != "" and not CombatSystem.MODES.has(StringName(row.mode_name)):
		return false
	if row.go_code != "" and not SimConstants.GO_CODES.has(StringName(row.go_code)):
		return false
	return row.bearing_deg >= -1 and row.bearing_deg < 360


static func _segment(floor_idx: int, start: Vector2i) -> Dictionary:
	return {"floor": floor_idx, "start": start, "cells": [], "stair_to_floor": -1, "stair_to_cell": Vector2i.ZERO}


static func _decode_route(rows: Array, start: Vector2i, floors: Array[GreyboxMap]) -> Dictionary:
	var cell := start
	var fl := 0
	var seg := _segment(fl, cell)
	var segments := [seg]
	var cells: Array[Vector2i] = []
	var waits := {}
	var orders := {}
	for row in rows:
		if not _valid_row(row):
			return {}
		var cmd := AgentCommand.from_dict(row)
		var key: Variant = Vector3i(cell.x, cell.y, fl) if floors.size() > 1 else cell
		var order: Dictionary = orders.get(key, {})
		var fm := floors[fl]
		var target := cmd.target_cell
		match cmd.command_type:
			AgentCommand.CommandType.MOVE_TO_CELL:
				if cmd.target_floor != fl or not fm.in_bounds(target) or cell.distance_squared_to(target) != 1:
					return {}
				if fm.is_solid(target) and not fm.door_cells.has(target):
					return {}
				cell = target
				cells.append(cell)
				seg.cells.append(cell)
			AgentCommand.CommandType.USE_STAIRS:
				var stair := fm.stair_at(fl, cell)
				if stair.is_empty() or cmd.target_floor != int(stair.to_floor) or target != MapEditorValidator.cell_of(stair.to_cell):
					return {}
				fl = cmd.target_floor
				if fl < 0 or fl >= floors.size() or floors[fl].is_solid(target):
					return {}
				seg.stair_to_floor = fl
				seg.stair_to_cell = target
				cell = target
				seg = _segment(fl, cell)
				segments.append(seg)
			AgentCommand.CommandType.WAIT_GO_CODE:
				if cmd.go_code == &"":
					return {}
				waits[key] = cmd.go_code
			AgentCommand.CommandType.PERFORM_ACTION:
				# Automatic breaches are derived from doors on the route.
				if cmd.action_kind != AgentCommand.ActionKind.BREACH_CHARGE:
					order["action"] = cmd.action_kind
			AgentCommand.CommandType.SET_FIELD_OF_FIRE:
				order["fof"] = cmd.bearing_deg
			AgentCommand.CommandType.SET_STANCE:
				order["stance"] = cmd.stance_name
			AgentCommand.CommandType.SET_MODE:
				if cmd.mode_name == &"":
					return {}
				order["mode"] = cmd.mode_name
		if not order.is_empty():
			orders[key] = order
	# Accept only commands the local planner could emit, including grenade
	# range, breach placement, stair destinations and command ordering.
	var commands := RoutePlanner.compile_multi_floor(floors, segments, waits, orders)
	if commands.size() != rows.size():
		return {}
	for i in range(commands.size()):
		var expected := commands[i].to_dict()
		for field in expected:
			if expected[field] != rows[i][field]:
				return {}
	return {"commands": commands, "segments": segments, "cells": cells, "waits": waits, "orders": orders}
