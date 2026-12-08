# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name Visibility
extends RefCounted


static func compute_polygon(observer: Vector2, segments: Array, eps: float = 0.00001) -> PackedVector2Array:
	var rays := []
	for s in segments:
		for v in s:
			var d: Vector2 = v - observer
			if d.length_squared() < 0.0001:
				continue
			var a := atan2(d.y, d.x)
			rays.append(a)
			rays.append(wrap_angle(a + eps))
			rays.append(wrap_angle(a - eps))
	rays.sort()
	var pts := PackedVector2Array()
	for ang in rays:
		var dir := Vector2(cos(ang), sin(ang))
		var best := -1.0
		for s in segments:
			var t := _ray_hit_t(observer, dir, s[0], s[1])
			if t > 0 and (best < 0 or t < best):
				best = t
		if best > 0:
			pts.append(observer + dir * best)
	return pts


static func wrap_angle(a: float) -> float:
	if a > PI:
		return a - TAU
	if a < -PI:
		return a + TAU
	return a


# REA wave 2 item 15 (OpenApoc §D2, IDEAS-ONLY): facing sign-check — is the
# target in front of the observer's facing? The dot product of the facing
# direction and the direction to the target must be positive. A target on
# the observer's own tile counts as in front (nothing to turn toward).
static func facing_sign_check(observer: Vector2, facing_deg: float, target: Vector2) -> bool:
	var d := target - observer
	if d.length_squared() < 0.0001:
		return true
	var f := Vector2(cos(deg_to_rad(facing_deg)), sin(deg_to_rad(facing_deg)))
	return d.normalized().dot(f) > 0.0


# REA wave 2 item 15: incremental vision, dirty-tile driven. Refresh only
# when at least one changed tile is within range_cells of the observer AND
# in front of them (facing sign-check first). No dirty tile in front means
# no refresh — the vision polygon is left alone.
static func needs_vision_refresh(observer_cell: Vector2i, facing_deg: float, dirty_cells: Array, range_cells: int = 20) -> bool:
	var observer := Vector2(observer_cell) + Vector2(0.5, 0.5)
	for raw in dirty_cells:
		var c: Vector2i = raw
		if absi(c.x - observer_cell.x) > range_cells or absi(c.y - observer_cell.y) > range_cells:
			continue
		var centre := Vector2(c) + Vector2(0.5, 0.5)
		if observer.distance_to(centre) > float(range_cells):
			continue
		if facing_sign_check(observer, facing_deg, centre):
			return true
	return false


static func _ray_hit_t(o: Vector2, d: Vector2, a: Vector2, b: Vector2) -> float:
	var ba := b - a
	var det := d.cross(ba)
	if det == 0.0:
		return -1.0
	var w := a - o
	var t := w.cross(ba) / det
	var u := w.cross(d) / det
	if t > 0.0 and u >= -0.000001 and u <= 1.000001:
		return t
	return -1.0
