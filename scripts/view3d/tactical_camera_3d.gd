# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalCamera3D
extends Camera3D

signal tapped(screen_pos: Vector2)
signal view_changed


enum Tier { MAP, TACTICAL, EYE }

const PITCHES: Array[float] = [88.0, 52.0, 22.0]
const DISTANCES: Array[float] = [62.0, 42.0, 14.0]
const DAMP_SECONDS: float = 0.22
const MIN_PITCH := 18.0
const MAX_PITCH := 88.0
const MIN_DISTANCE := 8.0
const MAX_DISTANCE := 96.0
const FOV_DEG := 55.0
const FOLLOW_PITCH: float = 42.0
const FOLLOW_DISTANCE: float = 10.0
const FOLLOW_BLEND_TAU: float = 0.15
const FOLLOW_TRANSITION_SEC: float = 0.45


var tier: int = int(Tier.TACTICAL)
var yaw_deg: float = 0.0
var target_yaw: float = 0.0
var focus_point: Vector3 = Vector3.ZERO
var distance: float = 42.0
var active: bool = false
var bounds: Rect2 = Rect2(-80.0, -80.0, 180.0, 180.0)
var cutaway_material: ShaderMaterial = null

var _current_pitch: float = -52.0
var _current_distance: float = 42.0
var _pitch_override: float = -1.0
var _last_projection: int = -1
var _touches: Dictionary = {}
var _tap_finger := -1
var _tap_start := Vector2.ZERO
var _tap_time := 0
var _pinch_dist: float = 0.0
var _twist_deg: float = 0.0
var _two_y: float = 0.0
var _hud: CanvasLayer = null
var _controls: HBoxContainer
var _hud_buttons: Dictionary = {}
var _overview_distance := 42.0
var _map_width := 34.0
var _floor_y := 0.0
var _shake_amount: float = 0.0
var _smooth_target: Vector3 = Vector3.ZERO
var _has_smooth_target: bool = false
var follow_active: bool = false
var _follow_point: Vector3 = Vector3.ZERO
var _follow_facing: float = 0.0
var _blend_left: float = 0.0


func shake(amount: float) -> void:
	_shake_amount = maxf(_shake_amount, amount)


func enter_tap_in_follow() -> void:
	_pitch_override = -1.0
	tier = int(Tier.EYE)
	distance = DISTANCES[tier]


func release_tap_in() -> void:
	_pitch_override = -1.0
	tier = int(Tier.TACTICAL)
	distance = _overview_distance


func enter_close_follow(point: Vector3, facing_deg: float = 0.0) -> void:
	follow_active = true
	_follow_point = point
	_follow_facing = facing_deg
	_pitch_override = FOLLOW_PITCH
	tier = int(Tier.TACTICAL)
	distance = FOLLOW_DISTANCE
	_blend_left = FOLLOW_TRANSITION_SEC
	set_smooth_focus(point)
	_sync_follow_pill()


func exit_close_follow() -> void:
	if not follow_active:
		return
	follow_active = false
	_pitch_override = -1.0
	tier = int(Tier.TACTICAL)
	distance = _overview_distance
	_blend_left = FOLLOW_TRANSITION_SEC
	set_smooth_focus(map_center())
	_sync_follow_pill()


func update_follow_target(point: Vector3, facing_deg: float) -> void:
	_follow_point = point
	_follow_facing = facing_deg


func toggle_follow() -> void:
	if follow_active:
		exit_close_follow()
	else:
		enter_close_follow(focus_point, _follow_facing)


func current_pitch_deg() -> float:
	return absf(_current_pitch)


func _sync_follow_pill() -> void:
	var btn: Variant = _hud_buttons.get("FOLLOW", null)
	if btn is Button:
		(btn as Button).text = "OVERVIEW" if follow_active else "FOLLOW"


func _ready() -> void:
	keep_aspect = Camera3D.KEEP_WIDTH
	mount_hud()


func configure_map(extent: Vector2, floor_y: float) -> void:
	bounds = Rect2(Vector2.ZERO, extent)
	_floor_y = floor_y
	# Fit the nearest wall at any cardinal yaw, including portrait displays.
	var span := maxf(extent.x, extent.y)
	var pitch := deg_to_rad(PITCHES[Tier.TACTICAL])
	_map_width = span / 0.9
	_overview_distance = maxf(DISTANCES[Tier.TACTICAL], 0.5 * _map_width / tan(deg_to_rad(FOV_DEG) * 0.5) + 0.5 * span * cos(pitch) + 2.5)
	distance = _overview_distance
	_current_distance = distance
	focus(map_center())


func map_center() -> Vector3:
	var center := bounds.get_center()
	return Vector3(center.x, _floor_y, center.y)


func change_floor(floor_y: float) -> void:
	var was_following := follow_active
	var delta_y := floor_y - _floor_y
	_floor_y = floor_y
	cancel_gesture()
	if was_following:
		_follow_point.y += delta_y
		focus_point.y = floor_y
		set_smooth_focus(_follow_point)
		_sync_follow_pill()
	else:
		exit_close_follow()
		focus(map_center())
	_shake_amount = 0.0
	_apply()


func _process(delta: float) -> void:
	if not active:
		return
	var tau: float = DAMP_SECONDS
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - delta)
		tau = FOLLOW_BLEND_TAU
	var k: float = 1.0 - exp(-delta / tau)
	if follow_active:
		var rad := deg_to_rad(_follow_facing)
		var lead := Vector3(cos(rad), 0.0, sin(rad)) * 1.5
		set_smooth_focus(_follow_point + lead)
	yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(yaw_deg), deg_to_rad(target_yaw), k))
	var want_pitch := _pitch_override if _pitch_override >= 0.0 else PITCHES[clampi(tier, 0, 2)]
	_current_pitch = lerpf(_current_pitch, -want_pitch, k)
	_current_distance = lerpf(_current_distance, distance, k)
	if _has_smooth_target:
		focus_point = focus_point.lerp(_smooth_target, clampf(k * 1.2, 0.0, 1.0))
		# PF-K (P-m12): pure threshold check — compare squared distances.
		if focus_point.distance_squared_to(_smooth_target) < 0.01 * 0.01:
			focus_point = _smooth_target
			_has_smooth_target = false
	_shake_amount = maxf(0.0, _shake_amount - delta * 1.6)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			distance = clampf(distance * 0.9, MIN_DISTANCE, maxf(MAX_DISTANCE, _overview_distance))
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			distance = clampf(distance * 1.1, MIN_DISTANCE, maxf(MAX_DISTANCE, _overview_distance))
			return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.canceled:
			cancel_gesture()
		elif t.pressed:
			_touches[t.index] = t.position
			_tap_finger = t.index if _touches.size() == 1 else -1
			_tap_start = t.position
			_tap_time = Time.get_ticks_msec()
			if _touches.size() == 2:
				_snapshot_gesture()
		elif _touches.has(t.index):
			var is_tap := t.index == _tap_finger
			is_tap = is_tap and t.position.distance_to(_tap_start) < PlanningController.SLOP_PX
			is_tap = is_tap and Time.get_ticks_msec() - _tap_time <= PlanningController.TAP_MAX_SEC * 1000.0
			_tap_finger = -1
			_touches.erase(t.index)
			if _touches.size() == 2:
				_snapshot_gesture()
			if _touches.size() < 2 and _pinch_dist > 0.0:
				snap_nearest()
				_pinch_dist = 0.0
			if is_tap:
				tapped.emit(t.position)
		return
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		if d.index == _tap_finger and d.position.distance_to(_tap_start) >= PlanningController.SLOP_PX:
			_tap_finger = -1
		var prev: Vector2 = _touches[d.index]
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_pan(prev, d.position)
		elif _touches.size() == 2:
			_gesture()


func _snapshot_gesture() -> void:
	var pts := _touch_points()
	if pts.size() < 2:
		return
	var delta: Vector2 = pts[1] - pts[0]
	_pinch_dist = delta.length()
	_twist_deg = rad_to_deg(atan2(delta.y, delta.x))
	_two_y = (pts[0].y + pts[1].y) * 0.5


func _touch_points() -> Array:
	var out := []
	for k in _touches.keys():
		out.append(_touches[k])
	return out


func _pan(previous: Vector2, current_pos: Vector2) -> void:
	if _tap_finger >= 0:
		return
	var before := TouchRaycaster3D.project_to_plane(self, previous, focus_point.y)
	var after := TouchRaycaster3D.project_to_plane(self, current_pos, focus_point.y)
	if not before.is_finite() or not after.is_finite():
		return
	exit_close_follow()
	_has_smooth_target = false
	focus_point.x = clampf(focus_point.x + before.x - after.x, bounds.position.x, bounds.end.x)
	focus_point.z = clampf(focus_point.z + before.z - after.z, bounds.position.y, bounds.end.y)


func _gesture() -> void:
	var pts := _touch_points()
	if pts.size() < 2:
		return
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var span := (b - a).length()
	if _pinch_dist > 0.0 and span > 0.0:
		distance = clampf(distance * (_pinch_dist / span), MIN_DISTANCE, maxf(MAX_DISTANCE, _overview_distance))
	_pinch_dist = span
	var mid_y := (a.y + b.y) * 0.5
	var pitch := _pitch_override if _pitch_override >= 0.0 else PITCHES[clampi(tier, 0, 2)]
	_pitch_override = clampf(pitch + (mid_y - _two_y) * 0.12, MIN_PITCH, MAX_PITCH)
	_two_y = mid_y
	var twist := rad_to_deg(atan2(b.y - a.y, b.x - a.x))
	var d: float = fposmod(twist - _twist_deg + 180.0, 360.0) - 180.0
	target_yaw += d
	_twist_deg = twist


func mount_hud() -> void:
	if _hud != null:
		return
	_hud = CanvasLayer.new()
	_hud.name = "CameraControlHud"
	_hud.layer = 5
	_hud.visible = active
	add_child(_hud)
	var box := HBoxContainer.new()
	box.name = "CameraControls"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	_hud.add_child(box)
	_controls = box
	var rose := CompassRose.new()
	rose.name = "CompassRose"
	rose.camera = self
	rose.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rose.custom_minimum_size = Vector2(100.0, 88.0)
	box.add_child(rose)
	_add_pill(box, "MAP", "MAP", int(Tier.MAP))
	_add_pill(box, "2.5D", "2.5D", int(Tier.TACTICAL))
	_add_pill(box, "EYE", "EYE", int(Tier.EYE))
	_hud_buttons["FOLLOW"] = _add_pill(box, "FOLLOW", "FOLLOW", 0)
	var left := _add_pill(box, "↺", "CCW", -1)
	var right := _add_pill(box, "↻", "CW", 1)
	_hud_buttons["CCW"] = left
	_hud_buttons["CW"] = right
	place_controls(Rect2(8.0, 246.0, get_viewport().get_visible_rect().size.x - 16.0, 96.0))


func place_controls(rect: Rect2) -> void:
	_controls.position = rect.position
	_controls.size = rect.size


func _add_pill(parent: Node, label: String, key: String, value: int) -> Button:
	var b := Button.new()
	b.name = "Pill_" + key
	b.text = label
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 32 if key in ["CCW", "CW"] else 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.15, 0.82)
	sb.set_corner_radius_all(12)
	sb.border_color = Color(0.18, 0.83, 0.75, 0.9)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.12, 0.42, 0.39, 0.95)
	b.add_theme_stylebox_override("pressed", pressed)
	b.pressed.connect(_on_pill.bind(key, value))
	parent.add_child(b)
	return b


func _on_pill(key: String, value: int) -> void:
	view_changed.emit()
	if key == "CCW" or key == "CW":
		snap_yaw(value)
		return
	if key == "FOLLOW":
		toggle_follow()
		return
	follow_active = false
	_sync_follow_pill()
	_pitch_override = -1.0
	tier = clampi(value, 0, 2)
	distance = _overview_distance if tier == Tier.TACTICAL else DISTANCES[tier]
	if tier != Tier.EYE:
		set_smooth_focus(map_center())


func on_resize(_size: Vector2) -> void:
	_apply()


func set_active(value: bool) -> void:
	active = value
	cancel_gesture()
	if _hud != null:
		_hud.visible = value
	if value:
		make_current()
	_apply()


func cancel_gesture() -> void:
	_touches.clear()
	_tap_finger = -1
	_pinch_dist = 0.0


func focus(point: Vector3) -> void:
	_has_smooth_target = false
	focus_point = point


func set_smooth_focus(point: Vector3) -> void:
	_smooth_target = point
	_has_smooth_target = true


func gesture_active() -> bool:
	return _touches.size() > 0


func set_tier(value: int) -> void:
	_on_pill("TIER", value)


func cycle_pitch() -> void:
	_on_pill("TIER", (tier + 1) % PITCHES.size())


func snap_yaw(direction: int) -> void:
	target_yaw = roundf(target_yaw / 90.0) * 90.0 + float(direction) * 90.0


func twist_by(delta_deg: float) -> void:
	target_yaw += delta_deg


func snap_nearest() -> void:
	target_yaw = roundf(target_yaw / 90.0) * 90.0


func _apply() -> void:
	var want_projection: int = Camera3D.PROJECTION_ORTHOGONAL if tier == int(Tier.MAP) else Camera3D.PROJECTION_PERSPECTIVE
	if want_projection != _last_projection:
		projection = want_projection
		_last_projection = want_projection
	if projection == Camera3D.PROJECTION_ORTHOGONAL:
		size = _map_width * _current_distance / DISTANCES[Tier.MAP]
	else:
		fov = FOV_DEG
	near = 0.05
	var pitch_rad: float = deg_to_rad(-_current_pitch)
	var yaw_rad: float = deg_to_rad(yaw_deg)
	var horizontal: float = cos(pitch_rad) * _current_distance
	var offset := Vector3(sin(yaw_rad) * horizontal, sin(pitch_rad) * _current_distance, cos(yaw_rad) * horizontal)
	global_position = focus_point + offset
	if _shake_amount > 0.0:
		global_position += Vector3(sin(Time.get_ticks_msec() * 0.13), cos(Time.get_ticks_msec() * 0.19), 0.0) * _shake_amount
	look_at(focus_point, Vector3.UP)
	force_update_transform()
	if cutaway_material != null:
		cutaway_material.set_shader_parameter("focus_pos", focus_point)
