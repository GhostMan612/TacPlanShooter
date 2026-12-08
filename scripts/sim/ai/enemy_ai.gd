# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name EnemyAi
extends RefCounted

enum State { IDLE_GUARD, PATROL, INVESTIGATE_LKP, HOLD_AMBUSH, SUPPRESS_LKP, FLANK_ROUTE, TAKE_COVER, STUNNED, FALLBACK_RALLY, HOSTAGE_COERCE, SURRENDER }

const RELOAD_DURATION_TICKS := 36
const LOW_AMMO_THRESHOLD := 3
const PATROL_DWELL_TICKS := 24

var state := int(State.IDLE_GUARD)
var suppression := 0
var morale := 50
var stress: int = 0
var stepback_ticks: int = 0
var flanked_hit: bool = false
var archetype: StringName = &"patrol_sentry"
var doctrine: int = 1
var mag_size: int = 30
var ammo: int = 30
var reload_ticks_left: int = 0
var stun_ticks: int = 0
var grenade_cooldown: int = 0
var has_flashbang: bool = false
var has_frag: bool = false
var has_smoke: bool = false
var goap_goal: StringName = &""
var goap_plan: Array[StringName] = []
var goap_index: int = 0
var target_cell: Vector2i = Vector2i(-1, -1)
var peek_cell: Vector2i = Vector2i(-1, -1)
var spotted_by_drone_id: int = -1
var spotted_cell: Vector2i = Vector2i(-1, -1)
var heard_breach_cell: Vector2i = Vector2i(-1, -1)
var ally_suppressing: bool = false
var bound_goal_cell: Vector2i = Vector2i(-1, -1)
var last_callout_target: int = -1
var patrol_points: Array[Vector2i] = []
var patrol_index: int = 0
var patrol_dwell_ticks: int = 0


# REA wave 2 — fire-point search + ambush-on-nodes (OpenXcom AIModule
# setupAttack/findFirePoint + setupAmbush, IDEAS-ONLY, GPL-3.0; fresh
# reimplementation from the behavioral description, no upstream code).
# TacPlan mapping notes (the sim has no TU economy and no RMP node graph):
# - 1 cell of BFS cost = 1 TU-equivalent; FIRE_POINT_SHOT_COST_CELLS is
#   the TU-equivalent price of one snapshot (4 cells).
# - "Spotters" are live player operatives with a clear firing line to the
#   candidate cell within CombatSystem.ENGAGE_RANGE_CELLS.
# - The target's "view sector" is its facing +/- ENGAGE_HALF_ANGLE_DEG.
# - "Window / low-wall cover" has no map data in TacPlan, so it maps to a
#   solid neighbour toward the threat (low wall) or an open neighbour with
#   a firing line while the node itself is occluded (window peek).
# - "Reachable by the enemy too" (ambush) maps to GridPathfinder.find_path
#   from the target's cell with through_doors=true: the target can reach
#   the node on a planned route (breach allowed), not only by a bare walk.
# - The candidate shuffle uses the caller's seeded RNG (mission seed), so
#   the same seed replays the same choice; a null RNG falls back to a
#   deterministic cell-sorted order. No wall-clock, no unseeded RNG.
const FIRE_POINT_ACCEPT_SCORE := 70
const FIRE_POINT_FAST_PASS := 125
const FIRE_POINT_SHOT_COST_CELLS := 4
const AMBUSH_MAX_RANGE_CELLS := 10
const AMBUSH_COVER_BONUS := 25
const AMBUSH_FAST_PASS := 80
const FIRE_POINT_NO_CELL := Vector2i(-1, -1)


# Score one candidate firing tile: 100 - 10 per spotter that can see it
# + TU left after the move + 10 if outside the target's view sector.
static func score_fire_point(cell: Vector2i, move_cost: int, move_budget: int, target_pos: Vector2, target_facing_deg: float, spotters: Array, segs: Array) -> int:
	var score := 100
	score -= 10 * _spotters_on(cell, spotters, segs)
	score += maxi(0, move_budget - move_cost)
	if _outside_view_sector(cell, target_pos, target_facing_deg):
		score += 10
	return score


# Shuffled search over the move+shoot reachable set for the best tile
# with a firing line to the target. Returns {"cell": Vector2i, "score":
# int}; cell is (-1,-1) when nothing scores above FIRE_POINT_ACCEPT_SCORE.
# A candidate scoring >= FIRE_POINT_FAST_PASS returns immediately.
static func find_fire_point(map: GreyboxMap, origin_cell: Vector2i, target_pos: Vector2, target_facing_deg: float, move_budget: int, spotters: Array, segs: Array, rng: RandomNumberGenerator = null) -> Dictionary:
	var none := {"cell": FIRE_POINT_NO_CELL, "score": 0}
	var budget_after_shot := move_budget - FIRE_POINT_SHOT_COST_CELLS
	if map == null or budget_after_shot < 0:
		return none
	var reachable := GridPathfinder.reachable_set(map, origin_cell, budget_after_shot)
	if reachable.is_empty():
		return none
	var candidates: Array[Vector2i] = []
	for raw in reachable.keys():
		var cell: Vector2i = raw
		var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
		if CombatSystem.line_clear(center, target_pos, segs):
			candidates.append(cell)
	_shuffle_candidates(candidates, rng)
	var best_cell := FIRE_POINT_NO_CELL
	var best_score := 0
	for cell in candidates:
		var score := score_fire_point(cell, int(reachable[cell]), move_budget, target_pos, target_facing_deg, spotters, segs)
		if score >= FIRE_POINT_FAST_PASS:
			return {"cell": cell, "score": score}
		if score > best_score:
			best_score = score
			best_cell = cell
	if best_score > FIRE_POINT_ACCEPT_SCORE:
		return {"cell": best_cell, "score": best_score}
	return none


# Score one ambush node: 100 - move TU + 25 window/low-wall cover bonus.
static func score_ambush_node(cell: Vector2i, move_cost: int, target_pos: Vector2, map: GreyboxMap, segs: Array) -> int:
	var score := 100 - move_cost
	if _has_window_or_wall_cover(map, cell, target_pos, segs):
		score += AMBUSH_COVER_BONUS
	return score


# Score map nodes within AMBUSH_MAX_RANGE_CELLS of the unit and inside its
# reachable set. A node qualifies only if it is unseen by the target AND
# by every spotter, and the target can itself reach the node (so the
# ambusher sits somewhere the target can walk into). Returns
# {"cell": Vector2i, "score": int}; cell is (-1,-1) when no node qualifies.
# A node scoring >= AMBUSH_FAST_PASS returns immediately.
static func find_ambush_node(map: GreyboxMap, origin_cell: Vector2i, target_pos: Vector2, move_budget: int, spotters: Array, segs: Array, rng: RandomNumberGenerator = null) -> Dictionary:
	var none := {"cell": FIRE_POINT_NO_CELL, "score": 0}
	if map == null or move_budget < 0:
		return none
	var target_cell := GridUtil.cell_of(target_pos)
	var reachable := GridPathfinder.reachable_set(map, origin_cell, move_budget)
	if reachable.is_empty():
		return none
	var candidates: Array[Vector2i] = []
	for raw in reachable.keys():
		var cell: Vector2i = raw
		if absi(cell.x - origin_cell.x) + absi(cell.y - origin_cell.y) > AMBUSH_MAX_RANGE_CELLS:
			continue
		var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
		if CombatSystem.line_clear(target_pos, center, segs):
			continue
		if _spotters_on(cell, spotters, segs) > 0:
			continue
		if GridPathfinder.find_path(map, target_cell, cell, true).is_empty():
			continue
		candidates.append(cell)
	_shuffle_candidates(candidates, rng)
	var best_cell := FIRE_POINT_NO_CELL
	var best_score := 0
	for cell in candidates:
		var score := score_ambush_node(cell, int(reachable[cell]), target_pos, map, segs)
		if score >= AMBUSH_FAST_PASS:
			return {"cell": cell, "score": score}
		if score > best_score:
			best_score = score
			best_cell = cell
	if best_score > 0:
		return {"cell": best_cell, "score": best_score}
	return none


static func _spotters_on(cell: Vector2i, spotters: Array, segs: Array) -> int:
	var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	var count := 0
	for raw in spotters:
		var spos: Vector2 = raw
		if spos.distance_to(center) > CombatSystem.ENGAGE_RANGE_CELLS:
			continue
		if CombatSystem.line_clear(spos, center, segs):
			count += 1
	return count


static func _outside_view_sector(cell: Vector2i, target_pos: Vector2, target_facing_deg: float) -> bool:
	var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	var ang := CombatSystem.angle_to(target_pos, center)
	return absf(CombatSystem.angle_diff(ang, target_facing_deg)) > CombatSystem.ENGAGE_HALF_ANGLE_DEG


static func _has_window_or_wall_cover(map: GreyboxMap, cell: Vector2i, threat_pos: Vector2, segs: Array) -> bool:
	var center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	var to_threat := threat_pos - center
	var to_threat_n := to_threat.normalized() if to_threat.length_squared() > 0.0001 else Vector2.RIGHT
	var occluded := not CombatSystem.line_clear(center, threat_pos, segs)
	for d in GridPathfinder.ORTHO:
		var nb: Vector2i = cell + d
		if map.is_solid(nb):
			if Vector2(d).dot(to_threat_n) > 0.3:
				return true
		elif occluded:
			var ncenter := Vector2(float(nb.x) + 0.5, float(nb.y) + 0.5)
			if CombatSystem.line_clear(ncenter, threat_pos, segs):
				return true
	return false


static func _shuffle_candidates(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	if rng == null:
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
		return
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func configure(p_archetype: StringName, p_doctrine: int = 1) -> void:
	archetype = p_archetype if not String(p_archetype).is_empty() else &"patrol_sentry"
	doctrine = p_doctrine
	if archetype == &"heavy_gunner":
		mag_size = 60
	elif archetype == &"room_anchor" or archetype == &"tactical_flanker":
		mag_size = 30
	else:
		mag_size = 24
	ammo = mag_size
	var allow_kit: bool = p_doctrine != 0
	has_flashbang = allow_kit and (archetype == &"tactical_flanker" or archetype == &"room_anchor" or archetype == &"heavy_gunner" or archetype == &"hostage_guard" or archetype == &"tech_jammer")
	has_frag = allow_kit and (archetype == &"tactical_flanker" or archetype == &"room_anchor")
	has_smoke = allow_kit and (archetype == &"tech_jammer" or archetype == &"tactical_flanker")


func transition(s: int) -> void:
	state = s


func suppress_near_miss(ticks: int) -> void:
	suppression += ticks


func suppress_tick_down() -> void:
	if suppression > 0:
		suppression -= 1


func surrender_check() -> bool:
	return state == int(State.SUPPRESS_LKP) and suppression >= 80 and morale <= 20


func is_stunned() -> bool:
	return state == int(State.STUNNED)


func ai_tick() -> void:
	if state == int(State.SURRENDER):
		return
	if surrender_check():
		transition(int(State.SURRENDER))
	elif suppression >= 80:
		transition(int(State.SUPPRESS_LKP))
	elif state == int(State.STUNNED) and suppression > 0:
		transition(int(State.TAKE_COVER))
	elif state == int(State.SUPPRESS_LKP):
		transition(int(State.INVESTIGATE_LKP))
	elif state == int(State.IDLE_GUARD) and suppression > 0:
		transition(int(State.HOLD_AMBUSH))
	elif state == int(State.HOLD_AMBUSH) and suppression < 10:
		transition(int(State.IDLE_GUARD))


func to_dict() -> Dictionary:
	var plan_arr: Array = []
	for step_name in goap_plan:
		plan_arr.append(String(step_name))
	var out := {
		"state": state,
		"suppression": suppression,
		"morale": morale,
		"stress": stress,
		"stepback_ticks": stepback_ticks,
		"flanked_hit": flanked_hit,
		"archetype": String(archetype),
		"doctrine": doctrine,
		"mag_size": mag_size,
		"ammo": ammo,
		"reload_ticks_left": reload_ticks_left,
		"stun_ticks": stun_ticks,
		"grenade_cooldown": grenade_cooldown,
		"has_flashbang": has_flashbang,
		"has_frag": has_frag,
		"has_smoke": has_smoke,
		"goap_goal": String(goap_goal),
		"goap_plan": plan_arr,
		"goap_index": goap_index,
		"tcx": target_cell.x,
		"tcy": target_cell.y,
		"pcx": peek_cell.x,
		"pcy": peek_cell.y,
		"drone_id": spotted_by_drone_id,
		"scx": spotted_cell.x,
		"scy": spotted_cell.y,
		"hcx": heard_breach_cell.x,
		"hcy": heard_breach_cell.y,
		"ally_sup": ally_suppressing,
		"bcx": bound_goal_cell.x,
		"bcy": bound_goal_cell.y,
		"last_ct": last_callout_target,
	}
	if not patrol_points.is_empty():
		var pts: Array = []
		for p in patrol_points:
			pts.append([p.x, p.y])
		out["patrol_pts"] = pts
		out["patrol_idx"] = patrol_index
		out["patrol_dwell"] = patrol_dwell_ticks
	return out


static func from_dict(d: Dictionary) -> EnemyAi:
	var e := EnemyAi.new()
	e.state = int(d.get("state", int(State.IDLE_GUARD)))
	e.suppression = int(d.get("suppression", 0))
	e.morale = int(d.get("morale", 50))
	e.stress = int(d.get("stress", 0))
	e.stepback_ticks = int(d.get("stepback_ticks", 0))
	e.flanked_hit = bool(d.get("flanked_hit", false))
	e.archetype = StringName(String(d.get("archetype", "patrol_sentry")))
	e.doctrine = int(d.get("doctrine", 1))
	e.mag_size = int(d.get("mag_size", 30))
	e.ammo = int(d.get("ammo", 30))
	e.reload_ticks_left = int(d.get("reload_ticks_left", 0))
	e.stun_ticks = int(d.get("stun_ticks", 0))
	e.grenade_cooldown = int(d.get("grenade_cooldown", 0))
	e.has_flashbang = bool(d.get("has_flashbang", false))
	e.has_frag = bool(d.get("has_frag", false))
	e.has_smoke = bool(d.get("has_smoke", false))
	e.goap_goal = StringName(String(d.get("goap_goal", "")))
	for s in d.get("goap_plan", []):
		e.goap_plan.append(StringName(String(s)))
	e.goap_index = int(d.get("goap_index", 0))
	e.target_cell = Vector2i(int(d.get("tcx", -1)), int(d.get("tcy", -1)))
	e.peek_cell = Vector2i(int(d.get("pcx", -1)), int(d.get("pcy", -1)))
	e.spotted_by_drone_id = int(d.get("drone_id", -1))
	e.spotted_cell = Vector2i(int(d.get("scx", -1)), int(d.get("scy", -1)))
	e.heard_breach_cell = Vector2i(int(d.get("hcx", -1)), int(d.get("hcy", -1)))
	e.ally_suppressing = bool(d.get("ally_sup", false))
	e.bound_goal_cell = Vector2i(int(d.get("bcx", -1)), int(d.get("bcy", -1)))
	e.last_callout_target = int(d.get("last_ct", -1))
	for raw_pt in d.get("patrol_pts", []):
		if typeof(raw_pt) == TYPE_ARRAY and (raw_pt as Array).size() >= 2:
			e.patrol_points.append(Vector2i(int(raw_pt[0]), int(raw_pt[1])))
	e.patrol_index = int(d.get("patrol_idx", 0))
	e.patrol_dwell_ticks = int(d.get("patrol_dwell", 0))
	return e
