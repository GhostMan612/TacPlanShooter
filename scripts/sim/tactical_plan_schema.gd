# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalPlanSchema
extends RefCounted


const SCHEMA_VERSION: int = 1

# R6 (1998) go-codes Alpha–Delta: four codes, reusable, team- or
# phase-scoped. Ideas-only reimplementation of the behavioural spec.
const GO_CODES: Array[StringName] = [&"alpha", &"bravo", &"charlie", &"delta"]


# Validates one waypoint order dict (the `orders` map consumed by
# RoutePlanner._append_node): mode and speed are orthogonal fields, the
# go-code must be one of the four, and the action must be a known
# ActionKind. Returns the list of offending keys (empty = valid).
# Waits (hold-at-waypoint) live in the separate `waits` map, not here.
static func validate_waypoint_order(order: Dictionary) -> Array[String]:
	var reasons: Array[String] = []
	if order.has("mode"):
		var mode_name := StringName(String(order["mode"]))
		if mode_name != &"" and not CombatSystem.MODES.has(mode_name):
			reasons.append("mode")
	if order.has("speed"):
		var speed_name := StringName(String(order["speed"]))
		if speed_name != &"" and not AgentCommand.SPEEDS.has(speed_name):
			reasons.append("speed")
	if order.has("go_code"):
		var code := StringName(String(order["go_code"]))
		if code != &"" and not GO_CODES.has(code):
			reasons.append("go_code")
	if order.has("action"):
		var ak := int(order["action"])
		if ak < int(AgentCommand.ActionKind.NONE) or ak > int(AgentCommand.ActionKind.SMOKE):
			reasons.append("action")
	return reasons


static func default_difficulty_profile(difficulty: int) -> Dictionary:
	var idx: int = clampi(difficulty, 0, SimConstants.REACTION_MULTIPLIERS.size() - 1)
	var accuracy_table: Array[float] = [0.75, 1.0, 1.2]
	var patrol_table: Array[float] = [0.8, 1.0, 1.25]
	return {
		"difficulty": idx,
		"reaction_multiplier": float(SimConstants.REACTION_MULTIPLIERS[idx]),
		"goap_cadence_ticks": int(SimConstants.GOAP_CADENCE[idx]),
		"accuracy_scalar": float(accuracy_table[idx]),
		"patrol_density_scalar": float(patrol_table[idx]),
	}


static func resolve_difficulty(base_difficulty: int, override_dict: Dictionary = {}) -> Dictionary:
	var profile := default_difficulty_profile(base_difficulty)
	if override_dict.has("reaction_multiplier"):
		profile["reaction_multiplier"] = clampf(float(override_dict["reaction_multiplier"]), 0.25, 4.0)
	if override_dict.has("goap_cadence_ticks"):
		profile["goap_cadence_ticks"] = clampi(int(override_dict["goap_cadence_ticks"]), 1, 120)
	if override_dict.has("accuracy_scalar"):
		profile["accuracy_scalar"] = clampf(float(override_dict["accuracy_scalar"]), 0.1, 3.0)
	if override_dict.has("patrol_density_scalar"):
		profile["patrol_density_scalar"] = clampf(float(override_dict["patrol_density_scalar"]), 0.25, 3.0)
	return profile


static func build_plan(
	mission_id: String,
	mission_sha256: String,
	constants: TacticalConstants,
	rng: DeterministicRng,
	squads: Array,
	difficulty_override: Dictionary = {}
) -> Dictionary:
	var c := constants if constants != null else TacticalConstants.new()
	var r := rng if rng != null else DeterministicRng.from_seed(1)
	var plan := {
		"schema_version": SCHEMA_VERSION,
		"mission_id": mission_id,
		"mission_sha256": mission_sha256,
		"constants_sha256": c.canonical_sha256(),
		"rng_seed": r.to_state(),
		"squads": squads.duplicate(true),
		"difficulty_override": difficulty_override.duplicate(true),
	}
	return plan


static func canonical_digest(plan: Dictionary) -> String:
	return ReplayManifest.canonical(plan).sha256_text()


static func _is_sha256(value: String) -> bool:
	if value.length() != 64:
		return false
	for i in value.length():
		var ch := value.substr(i, 1).to_lower()
		if not ((ch >= "0" and ch <= "9") or (ch >= "a" and ch <= "f")):
			return false
	return true


static func validate_plan(plan: Dictionary) -> Array[String]:
	var reasons: Array[String] = []
	if int(plan.get("schema_version", 0)) != SCHEMA_VERSION:
		reasons.append("schema_version")
	if ReplayManifest.safe_id(String(plan.get("mission_id", ""))) == "":
		reasons.append("mission_id")
	if not _is_sha256(String(plan.get("mission_sha256", ""))):
		reasons.append("mission_sha256")
	if not _is_sha256(String(plan.get("constants_sha256", ""))):
		reasons.append("constants_sha256")
	var seed_v: Variant = plan.get("rng_seed", null)
	if not (seed_v is Dictionary):
		reasons.append("rng_seed")
	else:
		var sd := seed_v as Dictionary
		for key in ["x", "y", "z", "w", "cursor"]:
			if not sd.has(key):
				reasons.append("rng_seed_%s" % key)
	var squads_v: Variant = plan.get("squads", null)
	if not (squads_v is Array):
		reasons.append("squads")
	else:
		var squads := squads_v as Array
		for i in squads.size():
			var sq: Variant = squads[i]
			if not (sq is Dictionary):
				reasons.append("squad_shape:%d" % i)
				continue
			var sqd := sq as Dictionary
			if String(sqd.get("squad_id", "")) == "":
				reasons.append("squad_id:%d" % i)
			if not (sqd.get("operatives", null) is Array):
				reasons.append("squad_operatives:%d" % i)
	return reasons


static func verify_lockstep_match(local_handshake: Dictionary, remote_handshake: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	if String(local_handshake.get("mission_sha256", "")) != String(remote_handshake.get("mission_sha256", "")):
		reasons.append("mission_sha256_mismatch")
	if String(local_handshake.get("constants_sha256", "")) != String(remote_handshake.get("constants_sha256", "")):
		reasons.append("constants_sha256_mismatch")
	var local_seed := ReplayManifest.canonical(local_handshake.get("rng_seed", {}))
	var remote_seed := ReplayManifest.canonical(remote_handshake.get("rng_seed", {}))
	if local_seed != remote_seed:
		reasons.append("rng_seed_mismatch")
	return {
		"ok": reasons.is_empty(),
		"reasons": reasons,
	}
