# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalOverlay
extends Node2D


const RING_LIFE_TICKS := 24
const DIAMOND_RADIUS := 7.0
const LABEL_SIZE := 7
const TICKS_PER_SEC := 60.0


var world: SimWorld = null
var local_faction_id := 0
var view_floor := 0
var contacts: Dictionary = {}
var ghost_samples: Array = []
var ghost_collisions: Array[Vector3i] = []
var hostile_color := Color(0.94, 0.27, 0.27)
var ring_color := Color(1.0, 0.7, 0.0)
var ink := Color(0.9, 0.92, 0.95)


func apply_palette(pal: Dictionary) -> void:
	hostile_color = pal.get("red", hostile_color)
	ring_color = pal.get("amber", ring_color)
	ink = pal.get("ink", ink)
	queue_redraw()


func reset() -> void:
	world = null
	contacts.clear()
	ghost_samples.clear()
	ghost_collisions.clear()
	queue_redraw()


func set_ghost_preview(preview: Dictionary) -> void:
	ghost_samples = (preview.get("samples", []) as Array).duplicate(true)
	ghost_collisions.clear()
	for c in preview.get("collisions", []):
		ghost_collisions.append(c as Vector3i)
	queue_redraw()


func update_contacts(w: SimWorld, live_polys_cells: Array[PackedVector2Array], p_floor: int = 0) -> void:
	world = w
	view_floor = p_floor
	for contact in contacts.values():
		contact["visible"] = false
	for id in w.enemy_actors:
		_update_contact(w.enemy_actors[id], live_polys_cells)
	for o in w.operatives:
		_update_contact(o, live_polys_cells)
	queue_redraw()


func _update_contact(o: SimOperative, polygons: Array[PackedVector2Array]) -> void:
	if o.faction_id == local_faction_id or o.floor_idx != view_floor:
		return
	var in_sight := false
	for poly in polygons:
		if Geometry2D.is_point_in_polygon(o.pos, poly):
			in_sight = true
			break
	if not in_sight and o.is_alive():
		for observer in world.operatives:
			var radius := observer.heartbeat_radius
			if radius <= 0 or not observer.is_alive() or observer.faction_id != local_faction_id or observer.floor_idx != view_floor:
				continue
			if observer.pos.distance_squared_to(o.pos) <= radius * radius:
				contacts[o.id] = {"pos": o.pos, "tick": world.tick, "floor": view_floor, "visible": true, "alive": true, "sensor": true}
				return
	if in_sight:
		contacts[o.id] = {"pos": o.pos, "tick": world.tick, "floor": view_floor, "visible": true, "alive": o.is_alive()}


func in_sight(o: SimOperative) -> bool:
	if o.faction_id == local_faction_id:
		return true
	var contact: Dictionary = contacts.get(o.id, {})
	return bool(contact.get("visible", false)) and not bool(contact.get("sensor", false)) and int(contact.get("floor", -1)) == o.floor_idx


func visible_contacts() -> Array:
	var out := []
	for k in contacts.keys():
		if bool(contacts[k]["visible"]):
			out.append(k)
	return out


func lkp_contacts() -> Array:
	var out := []
	for k in contacts.keys():
		if not bool(contacts[k]["visible"]):
			out.append(k)
	return out


func seconds_since_contact(id: int) -> float:
	if world == null or not contacts.has(id):
		return -1.0
	return float(int(world.tick) - int(contacts[id]["tick"])) / TICKS_PER_SEC


static func diamond(center: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(center + Vector2(0, -r))
	pts.append(center + Vector2(r, 0))
	pts.append(center + Vector2(0, r))
	pts.append(center + Vector2(-r, 0))
	return pts


func _draw() -> void:
	_draw_ghosts()
	if world == null:
		return
	var s := float(SimConstants.GRID_CELL_SIZE_PX)
	var now := int(world.tick)
	for ring in world.ai.acoustic_rings(view_floor, now - RING_LIFE_TICKS):
		var age := now - int(ring["tick"])
		if age < 0 or age > RING_LIFE_TICKS:
			continue
		var center := GridUtil.cell_center_px(ring["cell"])
		var a := 1.0 - float(age) / float(RING_LIFE_TICKS)
		draw_arc(center, 6.0 + (1.0 - a) * 20.0, 0.0, TAU, 32, Color(ring_color.r, ring_color.g, ring_color.b, a * 0.9), 1.5)
	var font := ThemeDB.fallback_font
	for k in contacts.keys():
		var c: Dictionary = contacts[k]
		if int(c.get("floor", 0)) != view_floor:
			continue
		var px: Vector2 = c["pos"] * s
		var pts := diamond(px, DIAMOND_RADIUS)
		var closed := pts.duplicate()
		closed.append(pts[0])
		if bool(c["visible"]):
			if bool(c.get("sensor", false)):
				draw_circle(px, 3.0, ring_color)
				continue
			if bool(c["alive"]):
				draw_colored_polygon(pts, Color(hostile_color.r, hostile_color.g, hostile_color.b, 0.85))
			draw_polyline(closed, hostile_color.lightened(0.3), 1.5)
			if not bool(c["alive"]):
				draw_line(px + Vector2(-4, -4), px + Vector2(4, 4), hostile_color, 1.5)
				draw_line(px + Vector2(4, -4), px + Vector2(-4, 4), hostile_color, 1.5)
		else:
			var age_sec := seconds_since_contact(int(k))
			var fade := clampf(1.0 - age_sec / 20.0, 0.25, 1.0)
			draw_polyline(closed, Color(hostile_color.r, hostile_color.g, hostile_color.b, 0.7 * fade), 1.0)
			draw_string(font, px + Vector2(-DIAMOND_RADIUS, -DIAMOND_RADIUS - 2.0), "?%ds" % int(age_sec), HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color(ink.r, ink.g, ink.b, fade))
	for h in world.hostages:
		if h.floor_idx != view_floor:
			continue
		var px: Vector2 = h.pos * s
		if h.state == int(SimHostage.State.KIA):
			draw_line(px + Vector2(-5, -5), px + Vector2(5, 5), Color(1.0, 0.25, 0.2), 2.0)
			draw_line(px + Vector2(5, -5), px + Vector2(-5, 5), Color(1.0, 0.25, 0.2), 2.0)
		elif h.state == int(SimHostage.State.EXTRACTED):
			draw_rect(Rect2(px - Vector2(5, 5), Vector2(10, 10)), Color(0.3, 0.95, 0.45))
		else:
			draw_rect(Rect2(px - Vector2(5, 5), Vector2(10, 10)), Color(0.2, 0.85, 0.95))
	for ping in world.recon_pings:
		if int(ping.get("until_tick", 0)) < now or int(ping.get("floor", 0)) != view_floor:
			continue
		var raw_cell: Array = ping.get("cell", [0, 0])
		var pc := GridUtil.cell_center_px(Vector2i(int(raw_cell[0]), int(raw_cell[1])))
		var pulse := 4.0 + 2.0 * sin(float(now) * 0.2)
		draw_line(pc + Vector2(0, -pulse), pc + Vector2(pulse, 0), Color(1.0, 0.72, 0.2, 0.9), 1.4)
		draw_line(pc + Vector2(pulse, 0), pc + Vector2(0, pulse), Color(1.0, 0.72, 0.2, 0.9), 1.4)
		draw_line(pc + Vector2(0, pulse), pc + Vector2(-pulse, 0), Color(1.0, 0.72, 0.2, 0.9), 1.4)
		draw_line(pc + Vector2(-pulse, 0), pc + Vector2(0, -pulse), Color(1.0, 0.72, 0.2, 0.9), 1.4)


func _draw_ghosts() -> void:
	var s := float(SimConstants.GRID_CELL_SIZE_PX)
	for sample in ghost_samples:
		for op_snap in sample.get("ops", []):
			if int(op_snap.get("floor", 0)) == view_floor:
				draw_circle((op_snap["pos"] as Vector2) * s, 2.0, Color(0.35, 0.85, 1.0, 0.45))
	for gc in ghost_collisions:
		if gc.z != view_floor:
			continue
		var gp := GridUtil.cell_center_px(Vector2i(gc.x, gc.y))
		draw_line(gp + Vector2(-6, -6), gp + Vector2(6, 6), Color(1.0, 0.25, 0.25, 0.9), 2.0)
		draw_line(gp + Vector2(6, -6), gp + Vector2(-6, 6), Color(1.0, 0.25, 0.25, 0.9), 2.0)
