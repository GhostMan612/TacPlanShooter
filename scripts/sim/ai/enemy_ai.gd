# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name EnemyAi
extends RefCounted

enum State { IDLE_GUARD, PATROL, INVESTIGATE_LKP, HOLD_AMBUSH, SUPPRESS_LKP, FLANK_ROUTE, TAKE_COVER, STUNNED, FALLBACK_RALLY, HOSTAGE_COERCE, SURRENDER }

# AI mode selection (REA, OpenXcom ideas-only): the four OpenXcom modes
# (Patrol/Ambush/Combat/Escape) as one tunable odds table, reimplemented
# from the observed behaviour of AIModule::evaluateAIMode — a weighted
# draw, not an if/else tree. The x1.1 current-mode term is hysteresis:
# it keeps the mode sticky so the brain does not flicker between modes
# on successive evaluations. No OpenXcom source was used.
enum AiMode { PATROL, AMBUSH, COMBAT, ESCAPE }

const MODE_ODDS_PATROL := 30.0
const MODE_ODDS_PATROL_VISIBLE := 15.0
const MODE_ODDS_AMBUSH := 12.0
const MODE_ODDS_COMBAT := 20.0
const MODE_ODDS_ESCAPE := 15.0
const MODE_HYSTERESIS_MULT := 1.1
const MODE_MORALE_LOW := 33
const MODE_MORALE_MID := 66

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
var ai_mode: int = int(AiMode.PATROL)
var ai_mode_evaluated: bool = false
var last_mode_odds: Dictionary = {}
var last_mode_signature: String = ""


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


# --- Weighted-odds mode selection (OpenXcom ideas-only) ---

static func morale_band(morale: int) -> int:
	if morale < MODE_MORALE_LOW:
		return 2
	if morale < MODE_MORALE_MID:
		return 1
	return 0


# Pure odds-table evaluation. `facts` is the coordinator's fact dict
# (target_visible, lkp_known, in_cover, under_suppression); `spotted`
# is true while a drone has this unit spotted. Adaptations from the
# observed OpenXcom behaviour: morale stands in for the health fraction
# (no HP fraction lives on the brain), doctrine stands in for
# aggression (0 RECRUIT cautious / 1 VETERAN / 2 TIER_ONE aggressive),
# and "ambush lined up" is in-cover with a known LKP. Spotter-count
# scaling has no TacPlan counterpart and is omitted.
static func mode_odds(facts: Dictionary, current_mode: int, morale: int, doctrine: int, spotted: bool) -> Dictionary:
	var target_visible: bool = bool(facts.get("target_visible", false))
	var lkp_known: bool = bool(facts.get("lkp_known", false))
	var in_cover: bool = bool(facts.get("in_cover", false))
	var under_suppression: bool = bool(facts.get("under_suppression", false))
	var patrol: float = MODE_ODDS_PATROL_VISIBLE if target_visible else MODE_ODDS_PATROL
	if spotted or under_suppression:
		patrol = 0.0
	var ambush: float = MODE_ODDS_AMBUSH
	if in_cover and lkp_known:
		ambush *= 1.7
	else:
		ambush = 0.0
	var combat: float = MODE_ODDS_COMBAT
	if lkp_known or target_visible:
		combat *= 1.2
	var escape: float = MODE_ODDS_ESCAPE
	var band: int = morale_band(morale)
	if band == 2:
		escape *= 1.7
		combat *= 0.6
		ambush *= 0.75
	elif band == 1:
		escape *= 1.4
		combat *= 0.8
		ambush *= 0.8
	if doctrine == 0:
		escape *= 1.4
		combat *= 0.7
	elif doctrine == 1:
		ambush *= 1.1
	elif doctrine == 2:
		combat *= 1.4
		escape *= 0.7
	var odds := {
		int(AiMode.PATROL): patrol,
		int(AiMode.AMBUSH): ambush,
		int(AiMode.COMBAT): combat,
		int(AiMode.ESCAPE): escape,
	}
	# Hysteresis: the current mode keeps a x1.1 term so a near-tie does
	# not flip the mode on the next evaluation. A zeroed mode stays
	# zeroed — hysteresis never resurrects one.
	odds[current_mode] = float(odds.get(current_mode, 0.0)) * MODE_HYSTERESIS_MULT
	return odds


static func mode_odds_total(odds: Dictionary) -> float:
	var total := 0.0
	for v in odds.values():
		total += float(v)
	return total


# Weighted draw over the fixed mode order. `roll` is in [0, total);
# the caller draws it from the sim RNG. Falls back to `fallback_mode`
# when the table is empty (all odds zeroed).
static func draw_mode(odds: Dictionary, roll: float, fallback_mode: int) -> int:
	var order: Array[int] = [int(AiMode.PATROL), int(AiMode.AMBUSH), int(AiMode.COMBAT), int(AiMode.ESCAPE)]
	var acc := 0.0
	for mode in order:
		acc += float(odds.get(mode, 0.0))
		if roll < acc:
			return mode
	return fallback_mode


# Mode-relevant input signature: the coordinator re-evaluates only when
# this changes (or on a replan/urgent tick), so the draw is sparse and
# the sim RNG stream stays stable between evaluations.
static func mode_eval_signature(facts: Dictionary, morale: int, doctrine: int, spotted: bool) -> String:
	return "%d|%d|%d|%d|%d|%d|%d" % [
		1 if bool(facts.get("target_visible", false)) else 0,
		1 if bool(facts.get("lkp_known", false)) else 0,
		1 if bool(facts.get("in_cover", false)) else 0,
		1 if bool(facts.get("under_suppression", false)) else 0,
		morale_band(morale),
		doctrine,
		1 if spotted else 0,
	]


# Maps a mode onto the TacPlan state it owns. States driven by other
# systems (stun, surrender, suppression fire, flanking, hostage) are
# not owned by the mode table and are never forced by it.
static func mode_state(mode: int, under_suppression: bool) -> int:
	if mode == int(AiMode.PATROL):
		return int(State.PATROL)
	if mode == int(AiMode.AMBUSH):
		return int(State.HOLD_AMBUSH)
	if mode == int(AiMode.COMBAT):
		return int(State.SUPPRESS_LKP) if under_suppression else int(State.INVESTIGATE_LKP)
	return int(State.FALLBACK_RALLY)


static func is_mode_owned_state(state: int) -> bool:
	return state == int(State.IDLE_GUARD) or state == int(State.PATROL) or state == int(State.HOLD_AMBUSH) or state == int(State.INVESTIGATE_LKP) or state == int(State.FALLBACK_RALLY)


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
		"ai_mode": ai_mode,
		"ai_mode_eval": ai_mode_evaluated,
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
	e.ai_mode = clampi(int(d.get("ai_mode", int(AiMode.PATROL))), int(AiMode.PATROL), int(AiMode.ESCAPE))
	e.ai_mode_evaluated = bool(d.get("ai_mode_eval", false))
	for raw_pt in d.get("patrol_pts", []):
		if typeof(raw_pt) == TYPE_ARRAY and (raw_pt as Array).size() >= 2:
			e.patrol_points.append(Vector2i(int(raw_pt[0]), int(raw_pt[1])))
	e.patrol_index = int(d.get("patrol_idx", 0))
	e.patrol_dwell_ticks = int(d.get("patrol_dwell", 0))
	return e
