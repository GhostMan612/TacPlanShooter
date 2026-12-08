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

# REA wave 2 item 14 (Into the Breach, IDEAS-ONLY): telegraphed intent — the
# enemy's intended next action, exposed for the planning phase before the
# player commits. Populated by AiCoordinator.telegraphed_intents(); empty
# (&"" / -1) means no telegraphed attack. Round-trips in to_dict/from_dict.
var intended_kind: StringName = &""
var intended_target_op: int = -1
var intended_target_cell := Vector2i(-1, -1)
var intended_damage: int = 0
var intended_accuracy: float = 0.0
var intended_reaction_ticks: int = 0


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


# REA wave 2 item 14: record / clear the telegraphed next action.
func set_intent(kind: StringName, target_op: int, target_cell: Vector2i, damage: int, accuracy: float, reaction_ticks: int) -> void:
	intended_kind = kind
	intended_target_op = target_op
	intended_target_cell = target_cell
	intended_damage = damage
	intended_accuracy = accuracy
	intended_reaction_ticks = reaction_ticks


func clear_intent() -> void:
	intended_kind = &""
	intended_target_op = -1
	intended_target_cell = Vector2i(-1, -1)
	intended_damage = 0
	intended_accuracy = 0.0
	intended_reaction_ticks = 0


func has_intent() -> bool:
	return intended_kind != &"" and intended_target_cell != Vector2i(-1, -1)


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
		"ikind": String(intended_kind),
		"itop": intended_target_op,
		"itcx": intended_target_cell.x,
		"itcy": intended_target_cell.y,
		"idmg": intended_damage,
		"iacc": intended_accuracy,
		"irt": intended_reaction_ticks,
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
	e.intended_kind = StringName(String(d.get("ikind", "")))
	e.intended_target_op = int(d.get("itop", -1))
	e.intended_target_cell = Vector2i(int(d.get("itcx", -1)), int(d.get("itcy", -1)))
	e.intended_damage = int(d.get("idmg", 0))
	e.intended_accuracy = float(d.get("iacc", 0.0))
	e.intended_reaction_ticks = int(d.get("irt", 0))
	for raw_pt in d.get("patrol_pts", []):
		if typeof(raw_pt) == TYPE_ARRAY and (raw_pt as Array).size() >= 2:
			e.patrol_points.append(Vector2i(int(raw_pt[0]), int(raw_pt[1])))
	e.patrol_index = int(d.get("patrol_idx", 0))
	e.patrol_dwell_ticks = int(d.get("patrol_dwell", 0))
	return e
