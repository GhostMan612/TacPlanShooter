# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name RouteSanitizer
extends Object

const MIN_POINT_DIST_PX := 12.0
const BAKE_INTERVAL_PX := 8.0
const TENSION := 1.0 / 6.0


# Door Kickers 1 (2014, KillHouse) — proprietary, IDEAS-ONLY. Fresh
# reimplementation from the observed behaviour; no DK code or assets.
# DK shows an icon when a firing position is unusable because a hostage is
# in the line of fire ("if there is even a slight overlap with hostages").
# The check below is the plan-time version: a firing position is invalid
# when a hostage cell lies on the Bresenham line from the firing cell to
# the target cell. Deliberately NOT copied: DK's cone/overlap rendering —
# this returns data for the UI to render, it does not draw anything.


# Integer Bresenham walk from `a` to `b`, endpoints included. Deterministic.
static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := a.x
	var y0 := a.y
	var dx := absi(b.x - a.x)
	var sx := 1 if a.x < b.x else -1
	var dy := -absi(b.y - a.y)
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	while true:
		out.append(Vector2i(x0, y0))
		if x0 == b.x and y0 == b.y:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return out


# True when firing from `firing_cell` at `target_cell` is allowed: no
# hostage cell lies on the line of fire (the firing cell itself excluded —
# the shooter stands there; the target cell included, since firing AT a
# hostage cell is invalid too).
static func firing_position_valid(firing_cell: Vector2i, target_cell: Vector2i, hostage_cells: Array[Vector2i]) -> bool:
	if hostage_cells.is_empty():
		return true
	var hostages := {}
	for h in hostage_cells:
		hostages[h] = true
	for c in line_cells(firing_cell, target_cell):
		if c == firing_cell:
			continue
		if hostages.has(c):
			return false
	return true


# Plan-time invalid-firing-position indicator: for every route cell that has
# a planned target in `targets_by_cell` (cell -> target cell), flag it when
# a hostage is in the line of fire. Returns {cell: ["hostage_in_line_of_fire"]}.
# Cells with no planned target are skipped — no shot planned, nothing to flag.
static func flag_invalid_firing_positions(route_cells: Array[Vector2i], targets_by_cell: Dictionary, hostage_cells: Array[Vector2i]) -> Dictionary:
	var flags := {}
	if hostage_cells.is_empty():
		return flags
	for cell in route_cells:
		if not targets_by_cell.has(cell):
			continue
		var target: Vector2i = targets_by_cell[cell]
		if not firing_position_valid(cell, target, hostage_cells):
			flags[cell] = ["hostage_in_line_of_fire"]
	return flags


# Plan-time record of the two-job door operations on a route: one job per
# door cell crossed. The opener is the route owner; the shooter is the
# nearest covering operative, assigned at execution time by SimWorld
# (see DoorSystem.begin_open). `delay_ticks` is the explicit open delay
# the opener spends working the door while the shooter covers.
static func door_breach_jobs(route_cells: Array[Vector2i], door_cells: Dictionary, delay_ticks: int = DoorSystem.OPEN_DELAY_TICKS) -> Array:
	var jobs: Array = []
	var seen := {}
	for cell in route_cells:
		if not door_cells.has(cell) or seen.has(cell):
			continue
		seen[cell] = true
		jobs.append({"cell": cell, "delay_ticks": delay_ticks, "roles": ["opener", "shooter"], "needs_shooter": true})
	return jobs


static func decimate(points: PackedVector2Array, min_dist := MIN_POINT_DIST_PX) -> PackedVector2Array:
	var out := PackedVector2Array()
	if points.size() == 0:
		return out
	out.append(points[0])
	for i in range(1, points.size()):
		if out[out.size() - 1].distance_to(points[i]) >= min_dist:
			out.append(points[i])
	var last: Vector2 = points[points.size() - 1]
	var tail := out.size() - 1
	if out[tail] != last:
		if tail >= 1:
			out[tail] = last
		else:
			out.append(last)
	return out


static func bake_smooth(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var curve := Curve2D.new()
	curve.bake_interval = BAKE_INTERVAL_PX
	var n := points.size()
	for i in range(n):
		var prev: Vector2 = points[maxi(i - 1, 0)]
		var next: Vector2 = points[mini(i + 1, n - 1)]
		var tangent: Vector2 = (next - prev) * TENSION
		curve.add_point(points[i], -tangent, tangent)
	var baked := curve.get_baked_points()
	if baked.size() == 0:
		return points
	var last: Vector2 = points[n - 1]
	if baked[baked.size() - 1].distance_to(last) > 0.001:
		baked.append(last)
	return baked
