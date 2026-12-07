# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalPlanSchema
extends RefCounted


const SCHEMA_VERSION: int = 1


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


# --- Pre-play plan (REA-A1: Door Kickers, IDEAS-ONLY) -----------------------
# DK1's Daimaju rule, reimplemented from the public behaviour: the plan as
# drawn before the first Play is a durable artefact, not ephemeral UI state.
# A failed breach should cost the run, never the ten minutes of
# choreography. The snapshot is bound to one mission (mission_id +
# mission_sha256); a snapshot for any other mission, or any other revision
# of the same mission, is refused on load rather than restored onto the
# wrong map. Routes, waits and orders use the runtime shapes PlanningRoot
# already holds: routes are op_id -> Array[Vector2i]; waits/orders are
# op_id -> {node_key: value} where a node key is a Vector2i (floor 0) or a
# Vector3i(x, y, floor). The serialized form is plain JSON: op ids and node
# keys become strings, cells become [x, y] pairs, go-codes become strings.
# Nothing here touches the clock or the RNG: the snapshot is pure data, so
# a restored plan replays exactly. Single-floor missions restore verbatim;
# multi-floor segment state (_floor_segments) is not part of this snapshot.
const PREPLAY_PLAN_VERSION: int = 1
const PREPLAY_SAVE_PATH := "user://preplay_plan.json"


static func _node_key_string(k: Variant) -> String:
	if k is Vector3i:
		var v3 := k as Vector3i
		return "%d,%d,%d" % [v3.x, v3.y, v3.z]
	if k is Vector2i:
		var v2 := k as Vector2i
		return "%d,%d" % [v2.x, v2.y]
	return ""


static func _node_key_parse(s: String) -> Variant:
	var parts := s.split(",")
	if parts.size() != 2 and parts.size() != 3:
		return null
	for part in parts:
		if not part.is_valid_int():
			return null
	if parts.size() == 3:
		return Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))
	return Vector2i(int(parts[0]), int(parts[1]))


static func _json_safe_value(v: Variant) -> Variant:
	if v is StringName:
		return String(v)
	if v is String or v is int or v is float or v is bool:
		return v
	return String(v)


static func build_preplay_plan(mission_id: String, mission_sha256: String, routes: Dictionary, waits: Dictionary, orders: Dictionary) -> Dictionary:
	var ser_routes := {}
	for op_id in routes.keys():
		var cells_in: Variant = routes[op_id]
		if not (cells_in is Array):
			continue
		var cells: Array = []
		for c in (cells_in as Array):
			if c is Vector2i:
				var cv: Vector2i = c
				cells.append([cv.x, cv.y])
		ser_routes[String(int(op_id))] = cells
	var ser_waits := {}
	for op_id in waits.keys():
		var nodes_in: Variant = waits[op_id]
		if not (nodes_in is Dictionary):
			continue
		var nodes := {}
		for k in (nodes_in as Dictionary).keys():
			var key_str := _node_key_string(k)
			if key_str == "":
				continue
			nodes[key_str] = String((nodes_in as Dictionary)[k])
		ser_waits[String(int(op_id))] = nodes
	var ser_orders := {}
	for op_id in orders.keys():
		var nodes_in: Variant = orders[op_id]
		if not (nodes_in is Dictionary):
			continue
		var nodes := {}
		for k in (nodes_in as Dictionary).keys():
			var key_str := _node_key_string(k)
			if key_str == "":
				continue
			var order_in: Variant = (nodes_in as Dictionary)[k]
			if not (order_in is Dictionary):
				continue
			var ser_order := {}
			for field in (order_in as Dictionary).keys():
				ser_order[String(field)] = _json_safe_value((order_in as Dictionary)[field])
			nodes[key_str] = ser_order
		ser_orders[String(int(op_id))] = nodes
	return {
		"schema_version": PREPLAY_PLAN_VERSION,
		"mission_id": mission_id,
		"mission_sha256": mission_sha256,
		"routes": ser_routes,
		"waits": ser_waits,
		"orders": ser_orders,
	}


static func validate_preplay_plan(plan: Dictionary, mission_id: String, mission_sha256: String) -> Array[String]:
	var reasons: Array[String] = []
	if int(plan.get("schema_version", 0)) != PREPLAY_PLAN_VERSION:
		reasons.append("schema_version")
	if not _is_sha256(String(plan.get("mission_sha256", ""))):
		reasons.append("mission_sha256")
	if String(plan.get("mission_id", "")) != mission_id or String(plan.get("mission_sha256", "")) != mission_sha256:
		reasons.append("mission_mismatch")
	for section in ["routes", "waits", "orders"]:
		var sec_v: Variant = plan.get(section, null)
		if not (sec_v is Dictionary):
			reasons.append(section)
			continue
		var sec := sec_v as Dictionary
		for op_key in sec.keys():
			if not String(op_key).is_valid_int():
				reasons.append(section + "_op_key")
				continue
			var entry: Variant = sec[op_key]
			if section == "routes":
				if not (entry is Array):
					reasons.append("routes_shape")
					continue
				for pair in (entry as Array):
					if not (pair is Array) or (pair as Array).size() != 2:
						reasons.append("routes_shape")
						break
					var p := pair as Array
					if not (p[0] is int or p[0] is float) or not (p[1] is int or p[1] is float):
						reasons.append("routes_shape")
						break
			else:
				if not (entry is Dictionary):
					reasons.append(section + "_shape")
					continue
				for node_key in (entry as Dictionary).keys():
					if _node_key_parse(String(node_key)) == null:
						reasons.append(section + "_node_key")
						break
					var node_v: Variant = (entry as Dictionary)[node_key]
					if section == "waits" and (not (node_v is String) or String(node_v).is_empty()):
						reasons.append("waits_shape")
						break
					if section == "orders" and not (node_v is Dictionary):
						reasons.append("orders_shape")
						break
	return reasons


static func preplay_routes(plan: Dictionary) -> Dictionary:
	var out := {}
	var ser: Variant = plan.get("routes", {})
	if not (ser is Dictionary):
		return out
	for op_key in (ser as Dictionary).keys():
		if not String(op_key).is_valid_int():
			continue
		var cells_in: Variant = (ser as Dictionary)[op_key]
		if not (cells_in is Array):
			continue
		var cells: Array[Vector2i] = []
		for pair in (cells_in as Array):
			if (pair is Array) and (pair as Array).size() == 2:
				var p := pair as Array
				cells.append(Vector2i(int(p[0]), int(p[1])))
		out[int(String(op_key))] = cells
	return out


static func preplay_waits(plan: Dictionary) -> Dictionary:
	var out := {}
	var ser: Variant = plan.get("waits", {})
	if not (ser is Dictionary):
		return out
	for op_key in (ser as Dictionary).keys():
		if not String(op_key).is_valid_int():
			continue
		var nodes_in: Variant = (ser as Dictionary)[op_key]
		if not (nodes_in is Dictionary):
			continue
		var nodes := {}
		for node_key in (nodes_in as Dictionary).keys():
			var parsed: Variant = _node_key_parse(String(node_key))
			if parsed == null:
				continue
			nodes[parsed] = StringName(String((nodes_in as Dictionary)[node_key]))
		out[int(String(op_key))] = nodes
	return out


static func preplay_orders(plan: Dictionary) -> Dictionary:
	var out := {}
	var ser: Variant = plan.get("orders", {})
	if not (ser is Dictionary):
		return out
	for op_key in (ser as Dictionary).keys():
		if not String(op_key).is_valid_int():
			continue
		var nodes_in: Variant = (ser as Dictionary)[op_key]
		if not (nodes_in is Dictionary):
			continue
		var nodes := {}
		for node_key in (nodes_in as Dictionary).keys():
			var parsed: Variant = _node_key_parse(String(node_key))
			if parsed == null:
				continue
			var order_in: Variant = (nodes_in as Dictionary)[node_key]
			if order_in is Dictionary:
				nodes[parsed] = (order_in as Dictionary).duplicate(true)
		out[int(String(op_key))] = nodes
	return out


# Atomic write, mirroring ProgressionSave.save_to_path (M21): write to a
# temp file next to the target, then rename over it, so a crash or kill
# mid-write leaves either the old snapshot or the new one on disk — never a
# truncated file. A failed open fails loudly (returns false + logs) instead
# of silently dropping the snapshot.
static func save_preplay_plan(path: String, plan: Dictionary) -> bool:
	var tmp_path := path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		printerr("TacticalPlanSchema: could not open temp pre-play plan %s (error %d); nothing was written." % [tmp_path, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(plan))
	f.close()
	if DirAccess.rename_absolute(tmp_path, path) != OK:
		printerr("TacticalPlanSchema: could not rename temp pre-play plan %s over %s; the previous snapshot is untouched." % [tmp_path, path])
		return false
	return true


# Returns {} when there is no snapshot, it is unparsable, or it fails
# validation for this mission — "no restorable plan", never a partial one.
# A snapshot for another mission (or another revision of this one) is
# refused, not restored onto the wrong map.
static func load_preplay_plan(path: String, mission_id: String, mission_sha256: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		printerr("TacticalPlanSchema: could not open pre-play plan %s for reading (error %d); ignoring it." % [path, FileAccess.get_open_error()])
		return {}
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		printerr("TacticalPlanSchema: pre-play plan %s is not a JSON object; ignoring it." % path)
		return {}
	var plan := parsed as Dictionary
	var reasons := validate_preplay_plan(plan, mission_id, mission_sha256)
	if not reasons.is_empty():
		print("TacticalPlanSchema: ignoring pre-play plan snapshot (%s)." % ", ".join(PackedStringArray(reasons)))
		return {}
	return plan


static func clear_preplay_plan(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	if DirAccess.remove_absolute(path) != OK:
		printerr("TacticalPlanSchema: could not remove pre-play plan %s; the stale snapshot is still on disk." % path)
		return false
	return true
