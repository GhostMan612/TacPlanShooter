# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AcousticPortalGraph
extends RefCounted


const MAX_PORTAL_DEPTH := 4
const OPEN_DOOR_GAIN := 0.85
const CLOSED_DOOR_GAIN := 0.45
const GRENADE_STEPBACK_TICKS := 45
const THINK_TICKS_COMBAT_LOS := 3
const THINK_TICKS_ALERT := 6
const THINK_TICKS_IDLE := 30
const DIR_NOISE_THRESHOLD_Q16 := 22938


static func ai_think_interval_ticks(alert_state: int, in_los: bool) -> int:
	if alert_state >= int(ThreatBlackboard.Alert.COMBAT) and in_los:
		return THINK_TICKS_COMBAT_LOS
	if alert_state >= int(ThreatBlackboard.Alert.ALERTED):
		return THINK_TICKS_ALERT
	return THINK_TICKS_IDLE


static func directional_movement_noise_mult(move_vec: Vector2, facing_deg: float) -> float:
	var mv_q16: Vector2i = FpMath.vec_to_q16(move_vec)
	if FpMath.vec_len_sq_q16(mv_q16) <= 6:
		return 1.0
	var dir_q16: Vector2i = FpMath.vec_norm_q16(mv_q16)
	var sc: Vector2i = FpMath.sin_cos_deg_q16(FpMath.to_q16(facing_deg))
	var fwd_q16: Vector2i = Vector2i(sc.y, sc.x)
	var d_q16: int = FpMath.dot_q16(dir_q16, fwd_q16)
	if d_q16 >= DIR_NOISE_THRESHOLD_Q16:
		return 1.0
	if d_q16 <= -DIR_NOISE_THRESHOLD_Q16:
		return 1.25
	return 1.15


static func attenuated_radius(
	map: GreyboxMap,
	source_cell: Vector2i,
	listener_cell: Vector2i,
	base_radius: float
) -> Dictionary:
	var empty := {"reachable": false, "hops": MAX_PORTAL_DEPTH + 1, "closed_doors": 0, "effective_radius": 0.0}
	if map == null or not map.in_bounds(source_cell) or not map.in_bounds(listener_cell):
		return empty
	var best_gain := {}
	var best_closed := {}
	var queue: Array[Vector2i] = [source_cell]
	best_gain[source_cell] = 1.0
	best_closed[source_cell] = 0
	var max_cells := clampi(int(ceilf(base_radius * 2.5)), 4, 48)
	var max_cells_sq: int = max_cells * max_cells
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == listener_cell:
			var g := float(best_gain[cur])
			var c_count := int(best_closed[cur])
			return {
				"reachable": true,
				"hops": c_count,
				"closed_doors": c_count,
				"effective_radius": base_radius * g,
			}
		var cur_doors := int(best_closed[cur])
		var cur_g := float(best_gain[cur])
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not map.in_bounds(nxt):
				continue
			var off: Vector2i = nxt - source_cell
			if off.x * off.x + off.y * off.y > max_cells_sq:
				continue
			var is_door := map.door_cells.has(nxt)
			if not is_door and map.is_solid(nxt):
				continue
			var next_doors := cur_doors
			var next_g := cur_g
			if is_door:
				var closed := not bool(map.door_open.get(nxt, false))
				if closed:
					next_doors += 1
					next_g *= CLOSED_DOOR_GAIN
				else:
					next_g *= OPEN_DOOR_GAIN
			if next_doors > MAX_PORTAL_DEPTH:
				continue
			if not best_gain.has(nxt) or next_g > float(best_gain[nxt]):
				best_gain[nxt] = next_g
				best_closed[nxt] = next_doors
				queue.append(nxt)
	return empty
