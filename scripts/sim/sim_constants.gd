# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimConstants
extends Object

const GRID_CELL_SIZE_PX: int = 16
const BASE_SPEED_CELLS_PER_SEC: float = 4.0
const PLANNING_FPS_CAP: int = 30
const EXECUTION_FPS_CAP: int = 60

enum Difficulty { RECRUIT, VETERAN, TIER_ONE }
const REACTION_MULTIPLIERS: Array[float] = [1.35, 1.0, 0.8]
const GOAP_CADENCE: Array[int] = [24, 12, 8]

const STANCE_SPEED_MULTIPLIERS: Dictionary = {
	&"blitz": 1.6,
	&"normal": 1.0,
	&"cautious": 0.5,
}

const STANCE_ACOUSTIC_RADIUS_MULTIPLIERS: Dictionary = {
	&"blitz": 1.5,
	&"normal": 1.0,
	&"cautious": 0.35,
}

const GO_CODES: Array[StringName] = [&"alpha", &"bravo", &"charlie", &"delta"]

enum PointMode { CLEAR, ENGAGE, ADVANCE, ESCORT }

const POINT_MODES: Array[StringName] = [&"clear", &"engage", &"advance", &"escort"]
const POINT_MODE_SHORT: Dictionary = {
	&"clear": &"CLR",
	&"engage": &"ENG",
	&"advance": &"ADV",
	&"escort": &"ESC",
}

const LOS_VERTEX_EPSILON_RAD: float = 0.00001
const TAPIN_HANDOFF_TICKS: int = 30
const TAPIN_MAX_BURST_TICKS: int = 600
const TAPIN_COOLDOWN_TICKS: int = 480
const TAPIN_UNIT_COOLDOWN_TICKS: int = 720
const TAPIN_COMMAND_POINTS_MAX: int = 4
const LOCKSTEP_INPUT_DELAY_TICKS: int = 3
const ACTION_FUSE_TICKS: int = 45
const ACTION_COOLDOWN_TICKS: int = 60
const ACTION_MAX_RANGE_CELLS: int = 6
const ACTION_ENTITY_LIFE_TICKS: int = 30
const FRAG_DAMAGE: int = 25
const FRAG_RADIUS_CELLS: int = 2


# Reserve-mode enum (OpenXcom, GPL-3.0, IDEAS-ONLY). Fresh reimplementation
# from the observed behaviour; no upstream code. Reservation is a MODE, not
# a number: the operative picks one reserved action type — snapshot /
# autoshot / aimed / none — plus an optional "reserve TU to kneel" toggle.
# Every TU spend is then checked against the reserved cost of that mode.
# Costs are PERCENTAGES of max TU by default, not flat — operatives with
# different TU pools stay proportionally balanced without per-unit tables.
# The percentages below are TacPlan-chosen (25/35/50), not upstream values.
enum ReserveMode { NONE, SNAPSHOT, AUTOSHOT, AIMED }

const TU_MAX_DEFAULT: int = 100
const TU_COST_PER_CELL: int = 4
const TU_COST_DOOR_OPEN: int = 8
const TU_COST_KNEEL: int = 8
const TU_COST_STAND: int = 4

# Fire-mode costs as percentages of max TU, keyed by ReserveMode.
const RESERVE_FIRE_COST_PCT: Dictionary = {0: 0, 1: 25, 2: 35, 3: 50}

# Aliens reserve differently: AI units don't pick a mode, they reserve a
# PERCENTAGE of max TU — snapshot 33%, autoshot 40%, aimed 50%.
const ALIEN_RESERVE_PCT: Dictionary = {1: 33, 2: 40, 3: 50}


# TU cost of reserving `mode` for an operative with `tu_max` TU.
static func reserve_fire_cost_tu(mode: int, tu_max: int) -> int:
	var pct := int(RESERVE_FIRE_COST_PCT.get(mode, 0))
	return int(round(float(tu_max) * float(pct) / 100.0))


# TU cost an alien reserves for `mode` (percentage of its max TU).
static func alien_reserve_cost_tu(mode: int, tu_max: int) -> int:
	var pct := int(ALIEN_RESERVE_PCT.get(mode, 0))
	return int(round(float(tu_max) * float(pct) / 100.0))


# Fallback chain (OpenXcom: autoshot -> snapshot -> aimed -> none). When a
# mode cannot be reserved, fall to the next mode in the chain. The chain is
# capability-shaped — a weapon that cannot autoshot falls back to snapshot,
# then to aimed — not cost-ordered: aimed costs MORE than snapshot, so the
# affordability walk in SimOperative skips it when it cannot be afforded
# and terminates at NONE.
static func fallback_reserve_mode(mode: int) -> int:
	match mode:
		ReserveMode.AUTOSHOT:
			return ReserveMode.SNAPSHOT
		ReserveMode.SNAPSHOT:
			return ReserveMode.AIMED
		ReserveMode.AIMED:
			return ReserveMode.NONE
	return ReserveMode.NONE
