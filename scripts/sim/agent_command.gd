# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AgentCommand
extends Resource

enum CommandType { MOVE_TO_CELL, SET_STANCE, WAIT_GO_CODE, PERFORM_ACTION, SET_FIELD_OF_FIRE, SET_MODE, USE_STAIRS, SET_SPEED }
enum ActionKind { NONE, FLASHBANG, FRAG, TEAR_GAS, BREACH_CHARGE, LOCKPICK, UNDERDOOR_CAM, SMOKE }

# R6 (1998) mode x speed: movement behaviour (mode) is orthogonal to
# movement speed/noise (speed). Speed values, in ascending noise order:
# safety (near-shuffle, quietest), advance (low ready, normal),
# blitz (maximum speed, loud by definition). Ideas-only reimplementation
# of the behavioural spec — no proprietary code.
const SPEEDS: Array[StringName] = [&"safety", &"advance", &"blitz"]
const SPEED_NOISE: Dictionary = {&"safety": 0.5, &"advance": 1.0, &"blitz": 2.0}

@export var operative_id: int = -1
@export var sequence_index: int = -1
@export var command_type: CommandType = CommandType.MOVE_TO_CELL
@export var target_cell: Vector2i = Vector2i.ZERO
@export var target_floor: int = 0
@export var bearing_deg: int = 0
@export var action_kind: ActionKind = ActionKind.NONE
@export var go_code: StringName = &""
@export var stance_name: StringName = &"normal"
@export var mode_name: StringName = &""
@export var speed_name: StringName = &"advance"


# Noise multiplier for a movement speed: the speed axis doubles as the
# noise axis (blitz is loud by definition). Unknown names fall back to
# advance (1.0) so a bad order degrades to normal, never silent.
static func speed_noise_factor(speed: StringName) -> float:
	return float(SPEED_NOISE.get(speed, 1.0))


func to_dict() -> Dictionary:
	return {
		"operative_id": operative_id,
		"sequence_index": sequence_index,
		"command_type": int(command_type),
		"target_cell_x": target_cell.x,
		"target_cell_y": target_cell.y,
		"target_floor": target_floor,
		"bearing_deg": bearing_deg,
		"action_kind": int(action_kind),
		"go_code": String(go_code),
		"stance_name": String(stance_name),
		"mode_name": String(mode_name),
		"speed_name": String(speed_name),
	}


static func from_dict(d: Dictionary) -> AgentCommand:
	var c := AgentCommand.new()
	c.operative_id = int(d.get("operative_id", -1))
	c.sequence_index = int(d.get("sequence_index", -1))
	c.command_type = int(d.get("command_type", 0)) as CommandType
	c.target_cell = Vector2i(int(d.get("target_cell_x", 0)), int(d.get("target_cell_y", 0)))
	c.target_floor = int(d.get("target_floor", 0))
	c.bearing_deg = int(d.get("bearing_deg", 0))
	c.action_kind = int(d.get("action_kind", 0)) as ActionKind
	c.go_code = StringName(String(d.get("go_code", "")))
	c.stance_name = StringName(String(d.get("stance_name", "normal")))
	c.mode_name = StringName(String(d.get("mode_name", "")))
	c.speed_name = StringName(String(d.get("speed_name", "advance")))
	return c
