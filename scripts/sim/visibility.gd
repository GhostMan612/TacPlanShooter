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


# REA (JA2-Stracciatella, idea-level only — reimplemented from the
# behavioral spec in tacplan-rea/deep-open-source.md §C2, never a port):
# LOS as a probability. JA2's CalcChanceToGetThrough walks the bullet path
# tile by tile and multiplies a running chance-to-get-through down per
# structure hit; the same number serves LOS, hit chance and AI cover
# evaluation. This is that walk in TacPlan's 2D model.
#
# TacPlan's map has full-height solid walls and doors, no per-structure
# heights, so the structure table is small: a crossed solid wall is a
# full block (hit chance 1.0 — the old boolean LOS, now expressed as a
# probability of 0), while a closed door is the partial structure (JA2's
# fence analogue, density < 100): it only degrades the chance, so a shot
# through a closed door is possible but discounted. Open doors and empty
# cells cost nothing. TacPlan has no stand/crouch/prone postures (stances
# are movement modes), so JA2's "AI evaluates cover as if standing"
# pessimism rule is a no-op here: the walk is stance-independent.
# Pure geometry and arithmetic — no RNG, no clock — so it is
# deterministic-sim-safe and costs nothing on the replay stream.
const CTGT_STEP_CELLS := 0.25
const CTGT_MAX_RANGE_CELLS := 25.0
const DOOR_HIT_CHANCE := 0.75


# One fixed-step walk from `from` to `to`, returning the chance (0.0-1.0)
# that a shot gets through. 1.0 is open ground, 0.0 is no LOS (a wall, or
# beyond max_range_cells). `closed_door_cells` maps closed door cells
# (Vector2i -> true) and `solid_cells` maps solid wall cells; build the
# door set with closed_door_cells() below, or pass map.solid_cells.
# Crossings are charged per STRUCTURE CELL, not per segment: a wall cell
# has an edge on each side, and the walk crosses both — charging both
# would bill one door twice.
static func chance_to_get_through(from: Vector2, to: Vector2, segments: Array, closed_door_cells: Dictionary = {}, max_range_cells: float = CTGT_MAX_RANGE_CELLS, solid_cells: Dictionary = {}) -> float:
	var d := to - from
	var dist := d.length()
	if dist <= 0.0:
		return 1.0
	if dist > max_range_cells:
		return 0.0
	var dir := d / dist
	var ctgt := 1.0
	var charged := {}
	var traveled := 0.0
	while traveled < dist:
		var step := minf(CTGT_STEP_CELLS, dist - traveled)
		var p0 := from + dir * traveled
		var seg_d := dir * step
		for i in range(segments.size()):
			var s: Array = segments[i]
			var t := _ray_hit_t(p0, seg_d, s[0], s[1])
			# Accept a crossing at the step's far end (t ~= 1): grid shots
			# land on step boundaries constantly (cell centers are 0.5 off
			# the walls, steps are 0.25), and _ray_hit_t rejects t == 0, so
			# the next step starting exactly on the segment would miss it.
			if t < -0.000001 or t > 1.0 + 0.000001:
				continue
			var hit_p := p0 + seg_d * t
			var cell := _structure_cell(s, hit_p, closed_door_cells, solid_cells)
			var key: String = "cell:%s" % str(cell) if cell.x >= 0 else "seg:%d" % i
			if charged.has(key):
				continue
			charged[key] = true
			var hit := 1.0
			if cell.x >= 0 and closed_door_cells.has(cell):
				hit = DOOR_HIT_CHANCE
			ctgt *= 1.0 - hit
			if ctgt <= 0.0:
				return 0.0
		traveled += step
	return ctgt


# Boolean LOS is the same walk: a line of sight exists iff the chance to
# get through is above zero.
static func has_line_of_sight(from: Vector2, to: Vector2, segments: Array, closed_door_cells: Dictionary = {}, max_range_cells: float = CTGT_MAX_RANGE_CELLS, solid_cells: Dictionary = {}) -> bool:
	return chance_to_get_through(from, to, segments, closed_door_cells, max_range_cells, solid_cells) > 0.0


# Closed-door lookup for chance_to_get_through, from a map's door state.
static func closed_door_cells(map: GreyboxMap) -> Dictionary:
	var out := {}
	if map == null:
		return out
	for cell in map.door_cells.keys():
		if not bool(map.door_open.get(cell, false)):
			out[cell] = true
	return out


# The structure cell a crossing belongs to: the solid or closed-door cell
# adjacent to the crossed edge. The edge line itself (not the crossing
# point, which can sit a float epsilon off it) decides which cells are
# adjacent: a horizontal edge at y=k borders (x, k-1) and (x, k), a
# vertical edge at x=k borders (k-1, y) and (k, y). Returns (-1, -1) when
# neither adjacent cell is a known structure (e.g. a bare map border
# edge), in which case the caller charges the segment itself.
static func _structure_cell(s: Array, p: Vector2, closed_door_cells: Dictionary, solid_cells: Dictionary) -> Vector2i:
	var horizontal := absf(float(s[0].y) - float(s[1].y)) < 0.000001
	var first := Vector2i.ZERO
	var second := Vector2i.ZERO
	if horizontal:
		var k := int(round(float(s[0].y)))
		var cx := int(floor(p.x))
		first = Vector2i(cx, k - 1)
		second = Vector2i(cx, k)
	else:
		var kx := int(round(float(s[0].x)))
		var cy := int(floor(p.y))
		first = Vector2i(kx - 1, cy)
		second = Vector2i(kx, cy)
	for cell in [first, second]:
		if closed_door_cells.has(cell) or solid_cells.has(cell):
			return cell
	return Vector2i(-1, -1)
