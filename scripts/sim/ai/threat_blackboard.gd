# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ThreatBlackboard
extends RefCounted


const FOCAL_ANGLE := 35.0
const PERIPHERAL_ANGLE := 75.0
const FOCAL_MAX_RANGE := 100.0
const PERIPHERAL_RANGE_MULT := 0.6
const MAX_CONCURRENT_SOUND_SEEKERS := 5


enum Alert { UNAWARE, ALERTED, COMBAT }


var threats: Dictionary = {}
var alerts: Dictionary = {}
var acoustic: Array = []
var alert_level := int(Alert.UNAWARE)


func set_threat(ai_id: int, target_id: int, lkp: Vector2) -> void:
	threats[ai_id] = {"target": target_id, "lkp": lkp}


func set_alert(ai_id: int, level: int) -> void:
	alerts[ai_id] = level


func escalate(ai_id: int) -> void:
	var cur := int(alerts.get(ai_id, int(Alert.UNAWARE)))
	if cur < int(Alert.COMBAT):
		alerts[ai_id] = cur + 1
		if cur + 1 > alert_level:
			alert_level = cur + 1


func has_threat(ai_id: int) -> bool:
	return threats.has(ai_id)


func clear_threat(ai_id: int) -> void:
	threats.erase(ai_id)


func lkp_of(ai_id: int) -> Vector2:
	if threats.has(ai_id):
		var e: Dictionary = threats[ai_id]
		return Vector2(e["lkp"])
	return Vector2.ZERO


func target_of(ai_id: int) -> int:
	if threats.has(ai_id):
		var e: Dictionary = threats[ai_id]
		return int(e["target"])
	return -1


func record_acoustic(cell: Vector2i, kind: StringName, tick: int, floor_idx: int = 0) -> void:
	acoustic.append({"cell": cell, "kind": kind, "t": tick, "floor": floor_idx})


func hearing_attenuation(walls: int) -> float:
	return -0.35 * float(walls)


func alert_of(ai_id: int) -> int:
	return int(alerts.get(ai_id, int(Alert.UNAWARE)))


static func vision_half_angle_for_alert(alert_state: int, focal: bool) -> float:
	if alert_state >= int(Alert.COMBAT):
		return 60.0 if focal else 95.0
	if alert_state == int(Alert.ALERTED):
		return 48.0 if focal else 85.0
	return FOCAL_ANGLE if focal else PERIPHERAL_ANGLE


static func hearing_multiplier_for_alert(alert_state: int) -> float:
	if alert_state >= int(Alert.COMBAT):
		return 1.33
	if alert_state == int(Alert.ALERTED):
		return 1.17
	return 1.0


static func flash_stun_ticks_for_alert(alert_state: int) -> int:
	if alert_state >= int(Alert.COMBAT):
		return 60
	if alert_state == int(Alert.ALERTED):
		return 90
	return 150


func cone_visible_for_ai(ai_id: int, observer: Vector2, target: Vector2, facing_deg: float, focal: bool, segs: Array) -> bool:
	return _cone_visible_with_limit(observer, target, facing_deg, focal, vision_half_angle_for_alert(alert_of(ai_id), focal), segs)


func cone_visible(observer: Vector2, target: Vector2, facing_deg: float, focal: bool, segs: Array) -> bool:
	var limit := FOCAL_ANGLE if focal else PERIPHERAL_ANGLE
	return _cone_visible_with_limit(observer, target, facing_deg, focal, limit, segs)


func _cone_visible_with_limit(observer: Vector2, target: Vector2, facing_deg: float, focal: bool, limit: float, segs: Array) -> bool:
	var d := target - observer
	if d.length_squared() < 0.0001:
		return true
	var dist := d.length()
	var rel := wrapf(atan2(d.y, d.x) - facing_deg * PI / 180.0, -PI, PI)
	if abs(rel) > limit * PI / 180.0:
		return false
	if focal and dist > FOCAL_MAX_RANGE:
		return false
	if not focal and dist > FOCAL_MAX_RANGE * PERIPHERAL_RANGE_MULT:
		return false
	var lo_x := minf(observer.x, target.x) - 0.001
	var hi_x := maxf(observer.x, target.x) + 0.001
	var lo_y := minf(observer.y, target.y) - 0.001
	var hi_y := maxf(observer.y, target.y) + 0.001
	for s in segs:
		var seg_a: Variant = s[0]
		var seg_b: Variant = s[1]
		if not (seg_a is Vector2) or not (seg_b is Vector2):
			continue
		var a: Vector2 = seg_a
		var b: Vector2 = seg_b
		if maxf(a.x, b.x) < lo_x or minf(a.x, b.x) > hi_x:
			continue
		if maxf(a.y, b.y) < lo_y or minf(a.y, b.y) > hi_y:
			continue
		var t := Visibility._ray_hit_t(observer, d, a, b)
		if t > 0.000001 and t < 0.999999:
			return false
	return true


func to_dict() -> Dictionary:
	var positions := {}
	for id in threats:
		var at := lkp_of(id)
		positions[str(id)] = {"target": target_of(id), "x": at.x, "y": at.y}
	var alert_states := {}
	for id in alerts:
		alert_states[str(id)] = int(alerts[id])
	var acoustic_events: Array = []
	for event in acoustic:
		var cell: Vector2i = event["cell"]
		var row := [cell.x, cell.y, String(event["kind"]), int(event["t"])]
		if int(event.get("floor", 0)) != 0:
			row.append(int(event.floor))
		acoustic_events.append(row)
	return {
		"threats": positions,
		"alerts": alert_states,
		"acoustic": acoustic_events,
		"alert_level": alert_level,
	}


static func from_dict(d: Dictionary) -> ThreatBlackboard:
	var board := ThreatBlackboard.new()
	var positions: Dictionary = d.get("threats", {})
	for id in positions:
		var at: Dictionary = positions[id]
		board.set_threat(int(id), int(at["target"]), Vector2(float(at["x"]), float(at["y"])))
	var alert_states: Dictionary = d.get("alerts", {})
	for id in alert_states:
		board.set_alert(int(id), int(alert_states[id]))
	for event in d.get("acoustic", []):
		board.record_acoustic(Vector2i(int(event[0]), int(event[1])), StringName(event[2]), int(event[3]), int(event[4]) if event.size() >= 5 else 0)
	board.alert_level = int(d.get("alert_level", int(Alert.UNAWARE)))
	return board
