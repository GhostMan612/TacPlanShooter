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


# REA wave 2 — peek (Invisible, Inc., IDEAS-ONLY): the cells beyond a
# closed door that a peek reveals, without entering. peek_from_cell is
# the cell the operative stands on (adjacent to the door); the far side
# is door_cell + (door_cell - peek_from_cell). The reveal is computed
# from the threshold cell just inside the door — the closed door's own
# wall segment blocks sight from outside by design, so the peek is a
# look from the threshold, and the operative's cell never changes.
# Returns the revealed cells in deterministic BFS order (ORTHO order).
# The flood stops at solid cells (closed doors included), so the reveal
# never leaks through a second closed door or a wall.
static func peek_cells(map: GreyboxMap, peek_from_cell: Vector2i, door_cell: Vector2i, segs: Array, max_radius: int = 6) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if map == null:
		return out
	var step := door_cell - peek_from_cell
	if absi(step.x) + absi(step.y) != 1:
		return out
	var threshold := door_cell + step
	if not map.in_bounds(threshold) or map.is_solid(threshold):
		return out
	var eye := Vector2(float(threshold.x) + 0.5, float(threshold.y) + 0.5)
	var seen := {threshold: true}
	var queue: Array[Vector2i] = [threshold]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
		if _peek_line_clear(eye, center, segs):
			out.append(cell)
		if absi(cell.x - threshold.x) + absi(cell.y - threshold.y) >= max_radius:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cell + d
			if seen.has(nb) or not map.in_bounds(nb) or map.is_solid(nb):
				continue
			seen[nb] = true
			queue.append(nb)
	return out


static func _peek_line_clear(a: Vector2, b: Vector2, segs: Array) -> bool:
	var d := b - a
	for s in segs:
		var t := _ray_hit_t(a, d, s[0], s[1])
		if t > 0.000001 and t < 0.999999:
			return false
	return true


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
