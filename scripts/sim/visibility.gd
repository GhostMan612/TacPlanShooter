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


# Three-layer fog (OpenXcom pass 1 §3 + Frozen Synapse §A3.3, IDEAS-ONLY —
# behavioral spec reimplemented from scratch, never pasted source).
#
# Layer 1 LIVE: per-tile refcount of friendly observers currently seeing it.
#   Rebuilt from scratch on every dirty-driven update; never sticky.
# Layer 2 DISCOVERED: sticky per-tile flag, set the first time a tile is live,
#   never cleared. The map the player remembers.
# Layer 3 CONTACTS: per-enemy last-known cell + the sim tick it was last seen
#   (Frozen Synapse dark mode: greyed last-known position + time since seen).
#   Ages are derived from the deterministic sim tick, never wall-clock time,
#   and no unseeded RNG is used anywhere here.
#
# The fog is per-faction for the observers passed in (SimWorld builds it for
# the player faction only); it is tile-granular, so observer positions are
# snapped to their cell centre before the polygon is cast. Vision updates are
# dirty-driven by the caller (OpenApoc §D2): update_for_floor() only runs when
# an observer cell, an enemy cell, or door state changed.
class FogState:
	extends RefCounted

	enum Layer { UNSEEN, DISCOVERED, LIVE }
	enum Staleness { FRESH, STALE, COLD }

	# Contact aging tiers, in sim ticks at 60 tps (Frozen Synapse dark mode:
	# fresh intel <= 1 s, stale <= 10 s, older is cold).
	const CONTACT_FRESH_TICKS := 60
	const CONTACT_STALE_TICKS := 600

	var width := 0
	var height := 0
	# enemy_id (int) -> {"cell": Vector2i, "floor": int, "last_seen_tick": int}
	var contacts := {}
	var _live_by_floor := {}
	var _discovered_by_floor := {}
	var _spotted_by_floor := {}

	func setup(p_width: int, p_height: int) -> void:
		width = maxi(1, p_width)
		height = maxi(1, p_height)
		_live_by_floor.clear()
		_discovered_by_floor.clear()
		_spotted_by_floor.clear()
		contacts.clear()

	func reset() -> void:
		setup(width, height)

	func layer_of(cell: Vector2i, floor_idx: int) -> int:
		if not _in_bounds(cell) or not _live_by_floor.has(floor_idx):
			return Layer.UNSEEN
		var idx := cell.y * width + cell.x
		if (_live_by_floor[floor_idx] as PackedInt32Array)[idx] > 0:
			return Layer.LIVE
		if (_discovered_by_floor[floor_idx] as PackedByteArray)[idx] != 0:
			return Layer.DISCOVERED
		return Layer.UNSEEN

	func is_live(cell: Vector2i, floor_idx: int) -> bool:
		return layer_of(cell, floor_idx) == Layer.LIVE

	func is_discovered(cell: Vector2i, floor_idx: int) -> bool:
		return layer_of(cell, floor_idx) != Layer.UNSEEN

	func is_spotted(enemy_id: int) -> bool:
		for fl in _spotted_by_floor.keys():
			if (_spotted_by_floor[fl] as Dictionary).has(enemy_id):
				return true
		return false

	func spotted_ids() -> Array:
		var out: Array = []
		for fl in _spotted_by_floor.keys():
			for id in (_spotted_by_floor[fl] as Dictionary).keys():
				if not out.has(id):
					out.append(int(id))
		out.sort()
		return out

	func contact_age_ticks(enemy_id: int, now_tick: int) -> int:
		if not contacts.has(enemy_id):
			return -1
		return maxi(0, now_tick - int((contacts[enemy_id] as Dictionary)["last_seen_tick"]))

	func contact_staleness(enemy_id: int, now_tick: int) -> int:
		var age := contact_age_ticks(enemy_id, now_tick)
		if age < 0:
			return Staleness.COLD
		if age <= CONTACT_FRESH_TICKS:
			return Staleness.FRESH
		if age <= CONTACT_STALE_TICKS:
			return Staleness.STALE
		return Staleness.COLD

	func aged_contacts(now_tick: int) -> Array:
		var out: Array = []
		var ids: Array = contacts.keys()
		ids.sort()
		for id in ids:
			var c: Dictionary = contacts[id]
			var age := maxi(0, now_tick - int(c["last_seen_tick"]))
			out.append({
				"enemy_id": int(id),
				"cell": c["cell"],
				"floor": int(c["floor"]),
				"last_seen_tick": int(c["last_seen_tick"]),
				"age_ticks": age,
				"staleness": contact_staleness(int(id), now_tick),
			})
		return out

	func forget_contact(enemy_id: int) -> void:
		contacts.erase(enemy_id)

	# Zeroes the live layer and the spotted set for one floor (used when the
	# floor has no observers left). Discovered memory and contacts survive:
	# forgetting is never silent.
	func clear_floor_live(floor_idx: int) -> void:
		if _live_by_floor.has(floor_idx):
			(_live_by_floor[floor_idx] as PackedInt32Array).fill(0)
			_spotted_by_floor[floor_idx] = {}

	# Recomputes the live layer for one floor from the observers' polygons and
	# returns the newly spotted pairs: [{"observer_id", "enemy_id", "cell",
	# "floor"}] for every observer that sees an enemy no observer on this
	# floor saw on the previous update. Observers/enemies are Dictionaries
	# with {"id", "pos", "floor"}; observers also carry "can_halt" (unused
	# here — the caller decides what a spot means for the observer).
	# Contacts refresh for every enemy seen; contacts for enemies no longer
	# alive on this floor are pruned.
	func update_for_floor(now_tick: int, floor_idx: int, observers: Array, enemies: Array, wall_segments: Array, w: int, h: int) -> Array:
		_ensure_floor(floor_idx, w, h)
		var live: PackedInt32Array = _live_by_floor[floor_idx]
		var disc: PackedByteArray = _discovered_by_floor[floor_idx]
		var floor_spotted: Dictionary = _spotted_by_floor[floor_idx]
		live.fill(0)
		var seen_now := {}
		var newly_spotted: Array = []
		for ob in observers:
			var origin := Vector2(GridUtil.cell_of(ob["pos"])) + Vector2(0.5, 0.5)
			var poly := Visibility.compute_polygon(origin, wall_segments, SimConstants.LOS_VERTEX_EPSILON_RAD)
			if poly.size() < 3:
				continue
			_rasterize_into(poly, live, disc, w, h)
			for e in enemies:
				var eid := int(e["id"])
				var ecell: Vector2i = GridUtil.cell_of(e["pos"])
				if _point_in_polygon(Vector2(ecell) + Vector2(0.5, 0.5), poly):
					seen_now[eid] = true
					contacts[eid] = {"cell": ecell, "floor": floor_idx, "last_seen_tick": now_tick}
					if not floor_spotted.has(eid):
						newly_spotted.append({"observer_id": int(ob["id"]), "enemy_id": eid, "cell": ecell, "floor": floor_idx})
		_spotted_by_floor[floor_idx] = seen_now
		var alive_ids := {}
		for e in enemies:
			alive_ids[int(e["id"])] = true
		var contact_ids: Array = contacts.keys()
		for cid in contact_ids:
			var c: Dictionary = contacts[cid]
			if int(c["floor"]) == floor_idx and not alive_ids.has(int(cid)):
				contacts.erase(cid)
		return newly_spotted

	func to_dict() -> Dictionary:
		var disc_cells: Array = []
		var floors: Array = _discovered_by_floor.keys()
		floors.sort()
		for fl in floors:
			var disc: PackedByteArray = _discovered_by_floor[fl]
			for i in range(disc.size()):
				if disc[i] != 0:
					disc_cells.append([int(fl), i])
		var contact_rows: Array = []
		var ids: Array = contacts.keys()
		ids.sort()
		for id in ids:
			var c: Dictionary = contacts[id]
			var cell: Vector2i = c["cell"]
			contact_rows.append([int(id), int(cell.x), int(cell.y), int(c["floor"]), int(c["last_seen_tick"])])
		var spotted_rows: Array = []
		var sfloors: Array = _spotted_by_floor.keys()
		sfloors.sort()
		for fl in sfloors:
			var row_ids: Array = (_spotted_by_floor[fl] as Dictionary).keys()
			row_ids.sort()
			for id in row_ids:
				spotted_rows.append([int(fl), int(id)])
		return {"width": width, "height": height, "discovered": disc_cells, "contacts": contact_rows, "spotted": spotted_rows}

	func restore_from_dict(d: Dictionary) -> void:
		setup(int(d.get("width", width)), int(d.get("height", height)))
		for row in d.get("discovered", []):
			var fl := int(row[0])
			_ensure_floor(fl, width, height)
			(_discovered_by_floor[fl] as PackedByteArray)[int(row[1])] = 1
		for row in d.get("contacts", []):
			contacts[int(row[0])] = {"cell": Vector2i(int(row[1]), int(row[2])), "floor": int(row[3]), "last_seen_tick": int(row[4])}
		for row in d.get("spotted", []):
			var fl := int(row[0])
			_ensure_floor(fl, width, height)
			(_spotted_by_floor[fl] as Dictionary)[int(row[1])] = true

	func _in_bounds(cell: Vector2i) -> bool:
		return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

	func _ensure_floor(floor_idx: int, w: int, h: int) -> void:
		if _live_by_floor.has(floor_idx):
			return
		var live := PackedInt32Array()
		live.resize(maxi(1, w * h))
		_live_by_floor[floor_idx] = live
		var disc := PackedByteArray()
		disc.resize(maxi(1, w * h))
		_discovered_by_floor[floor_idx] = disc
		_spotted_by_floor[floor_idx] = {}

	static func _rasterize_into(poly: PackedVector2Array, live: PackedInt32Array, disc: PackedByteArray, w: int, h: int) -> void:
		var min_x := w
		var min_y := h
		var max_x := -1
		var max_y := -1
		for v in poly:
			var ix := int(floor(v.x))
			var iy := int(floor(v.y))
			if ix < min_x:
				min_x = ix
			if iy < min_y:
				min_y = iy
			if ix > max_x:
				max_x = ix
			if iy > max_y:
				max_y = iy
		min_x = maxi(0, min_x)
		min_y = maxi(0, min_y)
		max_x = mini(w - 1, max_x)
		max_y = mini(h - 1, max_y)
		for y in range(min_y, max_y + 1):
			for x in range(min_x, max_x + 1):
				if _point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
					var idx := y * w + x
					live[idx] += 1
					disc[idx] = 1

	static func _point_in_polygon(p: Vector2, poly: PackedVector2Array) -> bool:
		var inside := false
		var n := poly.size()
		for i in range(n):
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			if (a.y > p.y) != (b.y > p.y):
				var x_int := a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)
				if p.x < x_int:
					inside = not inside
		return inside
