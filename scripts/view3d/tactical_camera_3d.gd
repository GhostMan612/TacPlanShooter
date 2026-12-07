# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalCamera3D
extends Camera3D


# Attribution: camera priority order, quadrant snap, and FOV-zoom split
# adapted from godot-tactical-rpg (ramaureirac/godot-tactical-rpg),
# branch release/godot-v4.3, commit 9a14192c, MIT license (REUSABLE).
# Upstream files adapted (not pasted verbatim):
# - data/models/view/camera/tactics/service/service.gd
#   (TacticsCameraService.process(): six-step per-frame priority order)
# - data/models/view/camera/tactics/service/rotation.gd
#   (snap_to_nearest_quadrant() / calculate_nearest_quadrant():
#   nearest of 45/135/225/315 degrees, 0.2 s sine ease)
# - data/models/view/camera/tactics/service/zoom.gd
#   (zoom_camera() / apply_zoom_smoothing(): input writes only a clamped
#   target FOV; the frame loop lerps the actual FOV toward it)
# - data/models/view/camera/tactics/t_cam_res.gd + camera.tres
#   (quad_snap_duration 0.2, FOV limits 10-65 degrees)
# TacPlan keeps its own shape: damped yaw target instead of a pivot
# tween, tier distances for dolly, and touch gestures for free-look.
# See also NOTICE.md at the repo root.
enum Tier { MAP, TACTICAL, EYE }

const PITCHES: Array[float] = [88.0, 52.0, 22.0]
const DISTANCES: Array[float] = [62.0, 42.0, 14.0]
const DAMP_SECONDS: float = 0.22
const MIN_PITCH := 18.0
const MAX_PITCH := 88.0
const MIN_DISTANCE := 8.0
const MAX_DISTANCE := 96.0
const FOLLOW_PITCH: float = 42.0
const FOLLOW_DISTANCE: float = 10.0
const FOLLOW_BLEND_TAU: float = 0.15
const FOLLOW_TRANSITION_SEC: float = 0.45
# GTR quadrant rest pose: the camera always rests on a diagonal, so the
# grid stays readable after a free-look (rotation.gd: quadrants array).
const QUADRANTS: Array[float] = [45.0, 135.0, 225.0, 315.0]
const QUAD_SNAP_DURATION: float = 0.2
# GTR FOV zoom (zoom.gd + camera.tres): wheel/pinch write only a clamped
# target FOV; the frame loop lerps the actual FOV toward it. TacPlan's
# default is its previous hardcoded 55.0 degrees.
const DEFAULT_FOV: float = 55.0
const MIN_FOV: float = 10.0
const MAX_FOV: float = 65.0
const WHEEL_ZOOM_FACTOR: float = 0.9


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
var _pinch_dist: float = 0.0
var _twist_deg: float = 0.0
var _two_y: float = 0.0
var _hud: CanvasLayer = null
var _hud_buttons: Dictionary = {}
var _shake_amount: float = 0.0
var _smooth_target: Vector3 = Vector3.ZERO
var _has_smooth_target: bool = false
# GTR zoom split: input owns target_fov, the frame loop owns _current_fov.
var target_fov: float = DEFAULT_FOV
var _current_fov: float = DEFAULT_FOV
# GTR free-look / snap state: while _free_look is true the twist gesture
# owns target_yaw and no snap runs; while _snap_left > 0 the quadrant
# snap is running and twist input is ignored (service.gd: the rotate
# step is skipped while is_snapping_to_quad).
var _free_look: bool = false
var _snap_left: float = 0.0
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
	reset_zoom()


func release_tap_in() -> void:
	_pitch_override = -1.0
	tier = int(Tier.TACTICAL)
	distance = DISTANCES[tier]
	reset_zoom()


func enter_close_follow(point: Vector3, facing_deg: float = 0.0) -> void:
	follow_active = true
	_follow_point = point
	_follow_facing = facing_deg
	_pitch_override = FOLLOW_PITCH
	tier = int(Tier.TACTICAL)
	distance = FOLLOW_DISTANCE
	reset_zoom()
	_blend_left = FOLLOW_TRANSITION_SEC
	set_smooth_focus(point)
	_sync_follow_pill()


func exit_close_follow() -> void:
	if not follow_active:
		return
	follow_active = false
	_pitch_override = -1.0
	tier = int(Tier.TACTICAL)
	distance = DISTANCES[tier]
	reset_zoom()
	_blend_left = FOLLOW_TRANSITION_SEC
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
	mount_hud()


func _process(delta: float) -> void:
	if not active:
		return
	var tau: float = DAMP_SECONDS
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - delta)
		tau = FOLLOW_BLEND_TAU
	var k: float = 1.0 - exp(-delta / tau)
	# Per-frame priority order, adapted from godot-tactical-rpg
	# TacticsCameraService.process() (service.gd): free-look > snap/rotate
	# > pan > stabilise > focus > zoom smoothing. When inputs overlap,
	# the earlier step wins: a live focus target suppresses manual pan
	# (see _pan), and twist input is ignored while a snap runs.
	# 1. Free-look: while a two-finger twist is active, target_yaw follows
	# the gesture (twist_by / _gesture); no snap runs until release.
	# 2. Snap/rotate: damped yaw toward target_yaw. The 0.2 s quadrant
	# snap window counts down here; the existing damp (tau 0.22 s) is
	# the ease that carries yaw onto the quadrant, in place of the
	# upstream 0.2 s sine tween on the twist pivot.
	if _snap_left > 0.0:
		_snap_left = maxf(0.0, _snap_left - delta)
	yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(yaw_deg), deg_to_rad(target_yaw), k))
	var want_pitch := _pitch_override if _pitch_override >= 0.0 else PITCHES[clampi(tier, 0, 2)]
	_current_pitch = lerpf(_current_pitch, -want_pitch, k)
	_current_distance = lerpf(_current_distance, distance, k)
	# 5. Focus/follow: resolved before the pan lerp because the follow
	# target produces the pan target for this frame.
	if follow_active:
		var rad := deg_to_rad(_follow_facing)
		var lead := Vector3(cos(rad), 0.0, sin(rad)) * 1.5
		set_smooth_focus(_follow_point + lead)
	# 3. Pan: smooth focus toward _smooth_target.
	if _has_smooth_target:
		focus_point = focus_point.lerp(_smooth_target, clampf(k * 1.2, 0.0, 1.0))
		# PF-K (P-m12): pure threshold check — compare squared distances.
		if focus_point.distance_squared_to(_smooth_target) < 0.01 * 0.01:
			focus_point = _smooth_target
			_has_smooth_target = false
	# 4. Stabilise: shake decays to zero.
	_shake_amount = maxf(0.0, _shake_amount - delta * 1.6)
	# 6. Zoom smoothing (zoom.gd: apply_zoom_smoothing): the actual FOV
	# chases the target FOV; zoom inputs never touch it directly.
	_current_fov = lerpf(_current_fov, target_fov, k)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by_factor(WHEEL_ZOOM_FACTOR)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by_factor(1.0 / WHEEL_ZOOM_FACTOR)
			return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 2:
				_snapshot_gesture()
		else:
			_touches.erase(t.index)
			if _touches.size() < 2:
				_free_look = false
				snap_nearest()
				_pinch_dist = 0.0
		return
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		var prev: Vector2 = _touches[d.index]
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_pan(d.position - prev)
		elif _touches.size() >= 2:
			_gesture(d.position - prev)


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


func _pan(screen_delta: Vector2) -> void:
	# GTR movement.gd: move_camera() early-outs while a focus target
	# exists — focus always beats manual pan until it is reached.
	if _has_smooth_target:
		return
	var scale := _current_distance / 900.0
	focus_point.x = clampf(focus_point.x - screen_delta.x * scale, bounds.position.x, bounds.end.x)
	focus_point.z = clampf(focus_point.z - screen_delta.y * scale, bounds.position.y, bounds.end.y)


func _gesture(delta: Vector2) -> void:
	var pts := _touch_points()
	if pts.size() < 2:
		return
	_free_look = true
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var span := (b - a).length()
	if _pinch_dist > 0.0 and span > 0.0:
		# Pinch zoom: same ratio as before, but it now nudges the target
		# FOV (GTR zoom.gd) instead of the dolly distance, so pinch-zoom
		# on Android is smoothed by the frame loop, not per-event easing.
		zoom_by_factor(_pinch_dist / span)
	_pinch_dist = span
	var mid_y := (a.y + b.y) * 0.5
	_pitch_override = clampf(_pitch_override if _pitch_override >= 0.0 else PITCHES[clampi(tier, 0, 2)], MIN_PITCH, MAX_PITCH) + (mid_y - _two_y) * 0.12
	_two_y = mid_y
	var twist := rad_to_deg(atan2(b.y - a.y, b.x - a.x))
	var d: float = fposmod(twist - _twist_deg + 180.0, 360.0) - 180.0
	# Twist is ignored while the quadrant snap runs (GTR service.gd:
	# rotate is skipped while is_snapping_to_quad), but _twist_deg is
	# still updated so yaw does not jump when the snap finishes.
	if _snap_left <= 0.0:
		target_yaw += d
	_twist_deg = twist


func mount_hud() -> void:
	if _hud != null:
		return
	_hud = CanvasLayer.new()
	_hud.name = "CameraControlHud"
	_hud.layer = 5
	add_child(_hud)
	var vp: Vector2 = get_viewport().size
	var safe := UiKit.safe_area_margins(vp)
	var top_inset := float(safe.get("top", 0.0))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.position = Vector2(-62.0, 140.0 + top_inset)
	_hud.add_child(box)
	_add_pill(box, "MAP", "MAP", int(Tier.MAP))
	_add_pill(box, "2.5D", "2.5D", int(Tier.TACTICAL))
	_add_pill(box, "EYE", "EYE", int(Tier.EYE))
	_hud_buttons["FOLLOW"] = _add_pill(box, "FOLLOW", "FOLLOW", 0)
	var left := _add_pill(box, "↺", "CCW", -1)
	var right := _add_pill(box, "↻", "CW", 1)
	_hud_buttons["CCW"] = left
	_hud_buttons["CW"] = right
	var rose := CompassRose.new()
	rose.name = "CompassRose"
	rose.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	rose.position = Vector2(16.0, 118.0 + top_inset)
	rose.size = Vector2(44.0, 44.0)
	_hud.add_child(rose)


func _add_pill(parent: Node, label: String, key: String, value: int) -> Button:
	var b := Button.new()
	b.name = "Pill_" + key
	b.text = label
	b.custom_minimum_size = Vector2(52.0, 44.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.15, 0.82)
	sb.set_corner_radius_all(12)
	sb.border_color = Color(0.18, 0.83, 0.75, 0.9)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.pressed.connect(_on_pill.bind(key, value))
	parent.add_child(b)
	return b


func _on_pill(key: String, value: int) -> void:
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
	distance = DISTANCES[tier]
	reset_zoom()


func on_resize(_size: Vector2) -> void:
	_apply()


func set_active(value: bool) -> void:
	active = value
	if value:
		make_current()
	_apply()


func focus(point: Vector3) -> void:
	_has_smooth_target = false
	focus_point = point


func set_smooth_focus(point: Vector3) -> void:
	_smooth_target = point
	_has_smooth_target = true


func gesture_active() -> bool:
	return _touches.size() > 0


func free_look_active() -> bool:
	return _free_look


func set_tier(value: int) -> void:
	_on_pill("TIER", value)


func cycle_pitch() -> void:
	_on_pill("TIER", (tier + 1) % PITCHES.size())


func snap_yaw(direction: int) -> void:
	# Cardinal step (GTR rotation.gd: add_angle_to_horiz_rotation, ±90):
	# step from the nearest quadrant, not from the nearest right angle,
	# so the camera keeps resting on a diagonal after a HUD ↺/↻ tap.
	target_yaw = nearest_quadrant_yaw(target_yaw) + float(direction) * 90.0


func twist_by(delta_deg: float) -> void:
	_free_look = true
	if _snap_left <= 0.0:
		target_yaw += delta_deg


func snap_nearest() -> void:
	# Kept name for existing callers (world_view_3d, planning_root);
	# the snap itself is now the GTR quadrant snap, not a right-angle snap.
	snap_to_nearest_quadrant()


# Adapted from GTR rotation.gd: snap_to_nearest_quadrant() /
# calculate_nearest_quadrant(). On free-look release the camera rests on
# the nearest of 45/135/225/315 degrees. The upstream 0.2 s sine tween
# on the twist pivot is replaced by TacPlan's damped yaw target: the
# snap opens a 0.2 s window (QUAD_SNAP_DURATION) during which twist
# input is ignored, and the existing damp (tau 0.22 s) eases yaw onto
# the quadrant. lerp_angle in _process takes the shortest arc, so no
# ±360 fix-up is needed on the target.
func snap_to_nearest_quadrant() -> void:
	_free_look = false
	target_yaw = nearest_quadrant_yaw(target_yaw)
	_snap_left = QUAD_SNAP_DURATION


func nearest_quadrant_yaw(yaw: float) -> float:
	var current := fposmod(yaw, 360.0)
	var nearest := QUADRANTS[0]
	var smallest := 360.0
	for quadrant in QUADRANTS:
		var difference := absf(current - quadrant)
		difference = minf(difference, 360.0 - difference)
		if difference < smallest:
			smallest = difference
			nearest = quadrant
	return nearest


# Adapted from GTR zoom.gd: zoom_camera(). Input writes only the clamped
# target FOV; _process lerps the actual FOV toward it. In the MAP tier
# the camera is orthographic, so FOV is meaningless there and the wheel /
# pinch keep adjusting dolly distance as before.
func zoom_by_factor(factor: float) -> void:
	if tier == int(Tier.MAP):
		distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	else:
		target_fov = clampf(target_fov * factor, MIN_FOV, MAX_FOV)


# Adapted from GTR zoom.gd: reset_cam_zoom(). Restores the default FOV;
# the frame loop eases the actual FOV back (upstream tweens it over
# 0.5 s with a sine ease).
func reset_zoom() -> void:
	target_fov = DEFAULT_FOV


func _apply() -> void:
	var want_projection: int = Camera3D.PROJECTION_ORTHOGONAL if tier == int(Tier.MAP) else Camera3D.PROJECTION_PERSPECTIVE
	if want_projection != _last_projection:
		projection = want_projection
		_last_projection = want_projection
	if projection == Camera3D.PROJECTION_ORTHOGONAL:
		size = 34.0
	else:
		fov = _current_fov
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
