# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimOperative
extends RefCounted

const ARMOR_ACOUSTIC_MULTIPLIERS := {
	&"light": 0.85,
	&"light_iia": 0.85,
	&"medium": 1.0,
	&"medium_ii": 1.0,
	&"heavy": 1.35,
	&"heavy_iii_iv": 1.35,
	&"shield": 1.45,
}


var id: int = -1
var pos := Vector2.ZERO
var floor_idx: int = 0
var facing_deg := 0.0
var stance := &"normal"
var hp := 100
var queue: CommandQueue = null
var cooldown_ticks := 0
# M15: friendly magazine — parity with the hostile one on EnemyAi
# (mag_size / ammo / reload_ticks_left). 30-round magazines; the reload
# cycle is ticked by CombatSystem.resolve().
var ammo: int = 30
var mag_size: int = 30
var reload_ticks_left: int = 0
var field_of_fire_deg := -1
var active_path := PackedVector2Array()
var path_index := 0
var wait_code := &""
var pending_go_code := &""
var done := false
var move_carry := 0.0
var halted := false
var move_blocked_from := 0
var skills: Dictionary = {}
var armor_class: StringName = &"light"
var health: StringName = &"healthy"
var mode_name: StringName = &""
var heartbeat_radius: int = 0
var faction_id: int = 0
var owner_peer_id: int = -1
var stress: int = 0
var stress_calm_cd: int = 0
# Reserve-mode ledger (OpenXcom, GPL-3.0, IDEAS-ONLY). TacPlan's sim is
# real-time (ticks), not turn-based TU, so there is no per-turn TU pool to
# spend from in the live sim: this ledger is the PLANNING ledger. The route
# planner resets it per plan (tu_now = tu_max) and spends it as it compiles
# legs; a leg that would dip below the reserved cost is refused/flagged.
# `tu_now` is NOT consumed by live movement or auto-fire.
var tu_max: int = SimConstants.TU_MAX_DEFAULT
var tu_now: int = SimConstants.TU_MAX_DEFAULT
var reserve_mode: int = SimConstants.ReserveMode.NONE
var reserve_kneel: bool = false


func set_pending_go_code(code: StringName) -> void:
	pending_go_code = code
	wait_code = code


func clear_pending_go_code() -> void:
	pending_go_code = &""
	wait_code = &""


func get_display_status() -> String:
	if not is_alive():
		return "KIA"
	if pending_go_code != &"":
		return "WAIT " + String(pending_go_code).substr(0, 1).to_upper()
	var m: StringName = mode_name if mode_name != &"" else &"engage"
	return String(m).to_upper()


func speed_cells_per_sec() -> float:
	return SimConstants.BASE_SPEED_CELLS_PER_SEC * float(SimConstants.STANCE_SPEED_MULTIPLIERS.get(stance, 1.0))


func acoustic_multiplier() -> float:
	var base: float = float(SimConstants.STANCE_ACOUSTIC_RADIUS_MULTIPLIERS.get(stance, 1.0))
	var armor: float = float(ARMOR_ACOUSTIC_MULTIPLIERS.get(armor_class, 1.0))
	var wound: float = 1.15 if health == &"wounded" else 1.0
	return base * armor * wound


func firearms_accuracy_bonus() -> float:
	if not skills.has(&"firearms"):
		return 0.0
	return clampf(float(int(skills[&"firearms"]) - 50) * 0.002, -0.06, 0.10)


func demolitions_fuse_ticks(base_fuse: int) -> int:
	if not skills.has(&"demolitions"):
		return base_fuse
	var mult: float = clampf(1.0 - float(int(skills[&"demolitions"]) - 50) * 0.006, 0.65, 1.10)
	return maxi(6, int(round(float(base_fuse) * mult)))


# TU cost of reserving `mode` (fire-mode cost + kneel cost when the kneel
# toggle is on). The kneel toggle reserves the kneel cost on top of the
# fire-mode cost, as in OpenXcom's _kneelReserved.
func reserved_tu_cost_for(mode: int) -> int:
	var cost := SimConstants.reserve_fire_cost_tu(mode, tu_max)
	if reserve_kneel:
		cost += SimConstants.TU_COST_KNEEL
	return cost


# Reserved cost of the operative's EFFECTIVE mode: the chosen mode, walked
# down the autoshot -> snapshot -> aimed -> none fallback chain until the
# reserved cost fits in the TU the operative still has. Terminates at NONE
# (cost 0), so an operative with almost no TU left reserves nothing rather
# than reserving a shot they cannot afford.
func effective_reserve_mode() -> int:
	var mode := reserve_mode
	while mode != SimConstants.ReserveMode.NONE:
		if reserved_tu_cost_for(mode) <= tu_now:
			return mode
		mode = SimConstants.fallback_reserve_mode(mode)
	return SimConstants.ReserveMode.NONE


func reserved_tu_cost() -> int:
	return reserved_tu_cost_for(effective_reserve_mode())


func reserve_available_tu() -> int:
	return tu_now - reserved_tu_cost()


# True when spending `cost` TU would leave the reserved cost intact.
func can_afford_tu(cost: int) -> bool:
	return int(cost) >= 0 and tu_now - int(cost) >= reserved_tu_cost()


# Planning-ledger spend: deduct `cost` TU when it does not eat into the
# reserve; false (no deduction) otherwise. The single atomic guard for
# every TU spend, as in OpenXcom's checkReservedTU.
func spend_tu(cost: int) -> bool:
	if not can_afford_tu(cost):
		return false
	tu_now -= int(cost)
	return true


func reset_tu_ledger() -> void:
	tu_now = tu_max


func to_dict() -> Dictionary:
	var path_arr: Array = []
	for p in active_path:
		path_arr.append({"x": p.x, "y": p.y})
	return {
		"id": id,
		"px": pos.x,
		"py": pos.y,
		"floor": floor_idx,
		"facing": facing_deg,
		"stance": String(stance),
		"hp": hp,
		"cooldown": cooldown_ticks,
		"fof": field_of_fire_deg,
		"path": path_arr,
		"path_index": path_index,
		"wait": String(wait_code),
		"pending_go_code": String(pending_go_code),
		"done": done,
		"carry": move_carry,
		"halted": halted,
		"blocked": move_blocked_from,
		"skills": _skills_list(),
		"armor_class": String(armor_class),
		"health": String(health),
		"mode_name": String(mode_name),
		"heartbeat_radius": heartbeat_radius,
		"faction_id": faction_id,
		"owner_peer_id": owner_peer_id,
		"stress": stress,
		"stress_calm_cd": stress_calm_cd,
		"tu_max": tu_max,
		"tu_now": tu_now,
		"reserve_mode": reserve_mode,
		"reserve_kneel": reserve_kneel,
		"ammo": ammo,
		"mag_size": mag_size,
		"reload": reload_ticks_left,
		"queue": queue.to_dict() if queue != null else {},
	}


static func from_dict(d: Dictionary) -> SimOperative:
	var o := SimOperative.new()
	o.id = int(d.get("id", -1))
	o.pos = Vector2(float(d.get("px", 0.0)), float(d.get("py", 0.0)))
	o.floor_idx = int(d.get("floor", 0))
	o.facing_deg = float(d.get("facing", 0.0))
	o.stance = StringName(String(d.get("stance", "normal")))
	o.hp = int(d.get("hp", 100))
	o.cooldown_ticks = int(d.get("cooldown", 0))
	o.field_of_fire_deg = int(d.get("fof", -1))
	var path_arr: Array = d.get("path", [])
	var p := PackedVector2Array()
	for pd in path_arr:
		p.append(Vector2(float(pd.get("x", 0.0)), float(pd.get("y", 0.0))))
	o.active_path = p
	o.path_index = int(d.get("path_index", 0))
	o.pending_go_code = StringName(String(d.get("pending_go_code", d.get("wait", ""))))
	o.wait_code = o.pending_go_code
	o.done = bool(d.get("done", false))
	o.move_carry = float(d.get("carry", 0.0))
	o.halted = bool(d.get("halted", false))
	o.move_blocked_from = int(d.get("blocked", 0))
	for pair in d.get("skills", []):
		o.skills[StringName(String(pair[0]))] = int(pair[1])
	o.armor_class = StringName(String(d.get("armor_class", "light")))
	o.health = StringName(String(d.get("health", "healthy")))
	o.mode_name = StringName(String(d.get("mode_name", "")))
	o.heartbeat_radius = int(d.get("heartbeat_radius", 0))
	o.faction_id = int(d.get("faction_id", 0))
	o.owner_peer_id = int(d.get("owner_peer_id", -1))
	o.stress = int(d.get("stress", 0))
	o.stress_calm_cd = int(d.get("stress_calm_cd", 0))
	o.tu_max = int(d.get("tu_max", SimConstants.TU_MAX_DEFAULT))
	o.tu_now = int(d.get("tu_now", o.tu_max))
	o.reserve_mode = int(d.get("reserve_mode", SimConstants.ReserveMode.NONE))
	o.reserve_kneel = bool(d.get("reserve_kneel", false))
	o.ammo = int(d.get("ammo", 30))
	o.mag_size = int(d.get("mag_size", 30))
	o.reload_ticks_left = int(d.get("reload", 0))
	o.queue = CommandQueue.from_dict(d.get("queue", {}))
	return o


func is_alive() -> bool:
	return hp > 0 and health != &"kia"


func _skills_list() -> Array:
	var arr := []
	for k in skills.keys():
		arr.append([String(k), int(skills[k])])
	arr.sort()
	return arr
