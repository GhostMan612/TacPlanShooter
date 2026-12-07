# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GamepadMapper
extends RefCounted


const STICK_DEADZONE := 0.22


static func map_button(button_index: int) -> StringName:
	match button_index:
		JOY_BUTTON_A:
			return &"confirm_node"
		JOY_BUTTON_B:
			return &"cancel_back"
		JOY_BUTTON_X:
			return &"issue_alpha"
		JOY_BUTTON_Y:
			return &"toggle_view3d"
		JOY_BUTTON_LEFT_SHOULDER:
			return &"cycle_unit_prev"
		JOY_BUTTON_RIGHT_SHOULDER:
			return &"cycle_unit_next"
		JOY_BUTTON_START:
			return &"execute_plan"
		JOY_BUTTON_BACK:
			return &"cycle_floor"
		JOY_BUTTON_DPAD_UP:
			return &"cycle_landmark_next"
		JOY_BUTTON_DPAD_DOWN:
			return &"cycle_landmark_prev"
		JOY_BUTTON_DPAD_LEFT:
			return &"cycle_stance"
		JOY_BUTTON_DPAD_RIGHT:
			return &"cycle_mode"
		_:
			return &""


static func apply_radial_deadzone(raw: Vector2, deadzone: float = STICK_DEADZONE) -> Vector2:
	var mag := raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var scaled := clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.001), 0.0, 1.0)
	return raw.normalized() * scaled


static func detect_profile(joy_name: String) -> StringName:
	var lower := joy_name.to_lower()
	if lower.find("dualsense") >= 0 or lower.find("dualshock") >= 0 or lower.find("playstation") >= 0:
		return &"playstation"
	if lower.find("android") >= 0 or lower.find("backbone") >= 0 or lower.find("kishi") >= 0:
		return &"mobile_hid"
	return &"xbox"


static func glyph_for_action(action: StringName, joy_name: String) -> String:
	var prof := detect_profile(joy_name)
	if prof == &"playstation":
		match action:
			&"confirm_node": return "CROSS"
			&"cancel_back": return "CIRCLE"
			&"issue_alpha": return "SQUARE"
			&"toggle_view3d": return "TRIANGLE"
			&"cycle_unit_prev": return "L1"
			&"cycle_unit_next": return "R1"
			&"execute_plan": return "OPTIONS"
			&"cycle_landmark_next": return "DPAD UP"
			&"cycle_landmark_prev": return "DPAD DOWN"
			&"cycle_stance": return "DPAD LEFT"
			&"cycle_mode": return "DPAD RIGHT"
			_: return ""
	match action:
		&"confirm_node": return "A"
		&"cancel_back": return "B"
		&"issue_alpha": return "X"
		&"toggle_view3d": return "Y"
		&"cycle_unit_prev": return "LB"
		&"cycle_unit_next": return "RB"
		&"execute_plan": return "START"
		&"cycle_landmark_next": return "DPAD UP"
		&"cycle_landmark_prev": return "DPAD DOWN"
		&"cycle_stance": return "DPAD LEFT"
		&"cycle_mode": return "DPAD RIGHT"
		_: return ""
