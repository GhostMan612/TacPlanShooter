# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name OverrideCommand
extends Resource


@export var tick: int = 0
@export var op_id: int = -1
@export var move_dir: Vector2 = Vector2.ZERO
@export var aim_deg: float = 0.0
@export var fire_pressed: bool = false
@export var use_slot: bool = false
@export var release_ai: bool = false
@export var preserve_plan: bool = false
@export var target_floor: int = -1


func to_dict() -> Dictionary:
	var data := {
		"tick": tick,
		"op_id": op_id,
		"move_dir_x": move_dir.x,
		"move_dir_y": move_dir.y,
		"aim_deg": aim_deg,
		"fire_pressed": fire_pressed,
		"use_slot": use_slot,
	}
	# Keep older recorded overrides byte-for-byte compatible.
	if release_ai:
		data["release_ai"] = true
	if preserve_plan:
		data["preserve_plan"] = true
	if target_floor >= 0:
		data["target_floor"] = target_floor
	return data


static func from_dict(d: Dictionary) -> OverrideCommand:
	var c := OverrideCommand.new()
	c.tick = int(d.get("tick", 0))
	c.op_id = int(d.get("op_id", -1))
	c.move_dir = Vector2(float(d.get("move_dir_x", 0.0)), float(d.get("move_dir_y", 0.0)))
	c.aim_deg = float(d.get("aim_deg", 0.0))
	c.fire_pressed = bool(d.get("fire_pressed", false))
	c.use_slot = bool(d.get("use_slot", false))
	c.release_ai = bool(d.get("release_ai", false))
	c.preserve_plan = bool(d.get("preserve_plan", false))
	c.target_floor = int(d.get("target_floor", -1))
	return c
