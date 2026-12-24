# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MultiplayerSetup
extends RefCounted


const WEAPONS := {"weapon_smg_standard": "9mm", "weapon_carbine_compact": "5.56", "weapon_rifle_ap": "7.62"}
const ARMOR := {"armor_light_iia": "light", "armor_medium_ii": "medium", "armor_heavy_iii_iv": "heavy", "armor_shield": "shield"}
const TOOLS := {"tool_demolitions": 0, "tool_underdoor_cam": 2, "tool_heartbeat_sensor": 4, "tool_electronics": 0}


static func team_size(mode: String) -> int:
	return 2 if mode in ["pvp", "coop"] else 0


static func _kit(slot: int, profile: UnitProfile) -> Dictionary:
	var items := ["weapon_carbine_compact", "armor_light_iia", "tool_demolitions"]
	if slot == 1:
		items = ["weapon_smg_standard", "armor_medium_ii", "tool_heartbeat_sensor"]
	var skills := {}
	for stat in UnitProfile.TRAINABLE_STATS:
		skills[String(stat)] = profile.effective_stat(stat) if profile != null else 60
	if profile != null:
		for item in profile.equipped:
			for i in range(3):
				if [WEAPONS, ARMOR, TOOLS][i].has(String(item)):
					items[i] = String(item)
	return {"items": items, "skills": skills}


static func team(mode: String, profiles: Array = [], offset: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ready := {}
	for profile: UnitProfile in profiles:
		if profile.status != &"kia":
			ready[profile.operative_id] = profile
	var ids := ready.keys()
	ids.sort()
	for i in range(team_size(mode)):
		var idx := i + offset
		var member: UnitProfile = ready[ids[idx]] if idx < ids.size() else null
		out.append(_kit(i, member))
	return out


static func valid_team(data: Variant, mode: String, standardized: bool) -> bool:
	if not data is Array or data.is_empty() or data.size() != team_size(mode):
		return false
	for i in range(data.size()):
		var kit: Variant = data[i]
		if not kit is Dictionary or kit.size() != 2 or not kit.get("items") is Array or not kit.get("skills") is Dictionary:
			return false
		if kit.items.size() != 3 or kit.skills.size() != UnitProfile.TRAINABLE_STATS.size():
			return false
		var profile := UnitProfile.new()
		for j in range(3):
			var item: Variant = kit.items[j]
			if not item is String or not [WEAPONS, ARMOR, TOOLS][j].has(item):
				return false
			profile.equip(StringName(item))
		for stat in UnitProfile.TRAINABLE_STATS:
			var value: Variant = kit.skills.get(String(stat))
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or value != int(value) or not [60, 70, 80, 90].has(int(value)):
				return false
			if standardized and int(value) != 60:
				return false
		if standardized and (profile.loadout_points() > ArmoryCatalog.STANDARDIZED_LOADOUT_POINTS or kit.items != _kit(i, null).items):
			return false
	return true


static func loadout(teams: Array, mode: String, standardized: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if teams.size() != 2:
		return out
	for side in teams:
		if not valid_team(side, mode, standardized):
			return []
		for kit in side:
			var skills := {}
			for stat in UnitProfile.TRAINABLE_STATS:
				skills[String(stat)] = int(kit.skills[String(stat)])
			if kit.items[2] == "tool_electronics":
				skills["electronics"] = mini(100, skills.stealth + 20)
			out.append({
				"squad": String(SquadConfig.SQUADS[out.size()]),
				"caliber": WEAPONS[kit.items[0]],
				"armor_class": ARMOR[kit.items[1]],
				"heartbeat_radius": TOOLS[kit.items[2]],
				"skills": skills,
			})
	return out


static func map_problem(map: GreyboxMap, mode: String, extraction: bool) -> String:
	var need := 2 * team_size(mode)
	if need == 0 or map == null or spawn_cells(map, mode, extraction).size() != need:
		return "Choose a map with an insertion zone and room for %d operatives." % need
	if extraction:
		var floors: Array[GreyboxMap] = []
		for f in range(map.floor_count):
			floors.append(map.slice_map(f))
		var rules := PvpMatch.new()
		rules.setup(floors, true)
		if rules.objectives.is_empty() or rules.exits.is_empty():
			return "Extraction requires a map with a checkpoint and an exit."
	return ""


static func spawn_cells(map: GreyboxMap, mode: String, extraction: bool) -> Array[Vector2i]:
	var count := 2 * team_size(mode)
	var candidates: Array[Vector2i] = []
	for zone in map.insertion_zones:
		for raw in zone.get("cells", []):
			var cell := MapEditorValidator.cell_of(raw)
			if not map.is_solid(cell) and not candidates.has(cell):
				candidates.append(cell)
	if candidates.is_empty():
		return []
	# Walk the connected floor once, allowing doors that the route can breach.
	var cells: Array[Vector2i] = [candidates[0]]
	var seen := {cells[0]: true}
	var at := 0
	while at < cells.size():
		var cell := cells[at]
		at += 1
		for direction in GridPathfinder.ORTHO:
			var next := cell + direction
			if not seen.has(next) and map.in_bounds(next) and (not map.is_solid(next) or map.door_cells.has(next)):
				seen[next] = true
				cells.append(next)
	var spawns: Array[Vector2i] = []
	var assault_size := count if mode == "coop" else 2
	for cell in candidates + cells:
		if seen.has(cell) and not map.is_solid(cell) and not spawns.has(cell):
			spawns.append(cell)
			if spawns.size() == assault_size:
				break
	if spawns.size() < assault_size or mode == "coop":
		return spawns
	if not extraction:
		for zone in map.defender_zones:
			for raw in zone.get("cells", []):
				var defender := MapEditorValidator.cell_of(raw)
				if seen.has(defender) and not map.is_solid(defender) and not spawns.has(defender):
					spawns.append(defender)
					if spawns.size() == count:
						return spawns
		for enemy in map.ai_spawns:
			var defender := MapEditorValidator.cell_of(enemy)
			if seen.has(defender) and not map.is_solid(defender) and not spawns.has(defender):
				spawns.append(defender)
				if spawns.size() == count:
					return spawns
	var excluded := {}
	for objective in map.objectives:
		excluded[MapEditorValidator.cell_of(objective)] = true
	for zone in map.extraction_zones:
		for raw in zone.get("cells", []):
			excluded[MapEditorValidator.cell_of(raw)] = true
	var across := Vector2i(map.width_cells - 1, map.height_cells - 1) - spawns[0]
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := a.distance_squared_to(across)
		var db := b.distance_squared_to(across)
		return a < b if da == db else da < db
	)
	for cell in cells:
		if not excluded.has(cell) and not spawns.has(cell) and not map.is_solid(cell):
			spawns.append(cell)
			if spawns.size() == count:
				break
	return spawns
