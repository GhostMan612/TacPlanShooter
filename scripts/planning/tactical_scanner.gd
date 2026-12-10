# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalScanner
extends RefCounted


enum Visibility { UNSEEN = 0, MEMORY = 1, LIVE = 2 }


static func inspect_cell(
	map: GreyboxMap,
	world: SimWorld,
	floor_idx: int,
	cell: Vector2i,
	cell_visibility: int = int(Visibility.LIVE)
) -> Dictionary:
	var empty := {"valid": false, "title": "OUT OF BOUNDS", "category": &"void", "lines": [] as Array[String], "threat_level": 0}
	if map == null or not map.in_bounds(cell):
		return empty
	var lines: Array[String] = []
	var coord_tag := "F%d (%d, %d)" % [floor_idx + 1, cell.x, cell.y]
	if cell_visibility == int(Visibility.UNSEEN):
		var static_title := "PERIMETER STRUCTURE" if map.is_solid(cell) else "UNEXPLORED SECTOR"
		lines.append(coord_tag + " · NO VISUAL LOCK")
		return {"valid": true, "title": static_title, "category": &"unseen", "lines": lines, "threat_level": 0}
	if cell_visibility == int(Visibility.LIVE) and world != null:
		for eid in world.enemy_actors.keys():
			var e: SimOperative = world.enemy_actors[eid]
			if e != null and e.is_alive() and e.floor_idx == floor_idx and GridUtil.cell_of(e.pos) == cell:
				var brain: EnemyAi = world.ai.enemies.get(e.id, null)
				var arch := String(brain.archetype).to_upper() if brain != null else "HOSTILE"
				var alert_idx := world.ai.blackboard.alert_of(e.id)
				var alert_str := "COMBAT" if alert_idx >= int(ThreatBlackboard.Alert.COMBAT) else ("ALERTED" if alert_idx == int(ThreatBlackboard.Alert.ALERTED) else "UNAWARE")
				lines.append("%s · HP %d · %s" % [coord_tag, e.hp, alert_str])
				if brain != null:
					lines.append("MORALE %d · STRESS %d · SUPP %d" % [brain.morale, brain.stress, brain.suppression])
				return {"valid": true, "title": "HOSTILE: " + arch, "category": &"hostile", "lines": lines, "threat_level": 2}
		if world.special_objects != null and world.special_objects.has_object(floor_idx, cell):
			var so := world.special_objects.get_object(floor_idx, cell)
			var so_kind := String(so.get("kind", "computer")).to_upper()
			var status_str := "COMPLETE" if bool(so.get("completed", false)) else ("DETONATED" if bool(so.get("detonated", false)) else "PROGRESS %d/%d" % [int(so.get("progress_ticks", 0)), int(so.get("required_ticks", 90))])
			var fuse_str := ""
			if int(so.get("fuse_ticks", 0)) > 0 and not bool(so.get("completed", false)):
				fuse_str = " · FUSE %.1fs" % (float(int(so.get("fuse_left", 0))) * SimWorld.DT)
			lines.append("%s · %s%s" % [coord_tag, status_str, fuse_str])
			return {"valid": true, "title": "SPECIAL OBJECT: " + so_kind, "category": &"special_object", "lines": lines, "threat_level": 1}
		if world.switch_system.has_switch(floor_idx, cell):
			var sw := world.switch_system.get_switch(floor_idx, cell)
			lines.append("%s · KIND %s · STATE %s" % [coord_tag, String(sw.get("kind", "mag_lock")).to_upper(), "ACTIVE" if bool(sw.get("active", false)) else "LOCKED"])
			return {"valid": true, "title": "CONTROL SWITCH", "category": &"switch", "lines": lines, "threat_level": 1}
	if map.door_cells.has(cell):
		var st := String(map.door_state(cell))
		lines.append(coord_tag + " · DOOR STATUS: " + st)
		return {"valid": true, "title": "ACCESS PORTAL", "category": &"door", "lines": lines, "threat_level": 1}
	if map.solid_cells.has(cell):
		var mat := StringName(map.wall_materials.get(cell, &"concrete"))
		var breachable := TacticalGridLayers.BREACHABLE_MATERIALS.has(mat) or TacticalGridLayers.GLASS_MATERIALS.has(mat)
		lines.append("%s · MATERIAL: %s (%s)" % [coord_tag, String(mat).to_upper(), "BREACHABLE" if breachable else "REINFORCED"])
		return {"valid": true, "title": "STRUCTURAL WALL", "category": &"wall", "lines": lines, "threat_level": 0}
	for obj in map.objectives:
		if CpuCommander._cell_from_entry(obj) == cell:
			lines.append(coord_tag + " · MISSION TARGET CELL")
			return {"valid": true, "title": "PRIMARY OBJECTIVE", "category": &"objective", "lines": lines, "threat_level": 1}
	lines.append(coord_tag + " · CLEAR FLOOR")
	if world != null and floor_idx == 0 and world.overlay_get(&"gas", cell) > 0:
		lines.append("HAZARD: CHEMICAL GAS PRESENT")
	return {"valid": true, "title": "TACTICAL FLOOR", "category": &"floor", "lines": lines, "threat_level": 0}
