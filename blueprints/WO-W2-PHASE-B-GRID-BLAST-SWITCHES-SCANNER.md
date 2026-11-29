# Work Order: Wave 2 Phase B — Unified Grid Blast Pipeline, Switch Grid & `SCAN` Inspector (`CP-106`)

> **Master Plan:** [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md)
> **Prerequisite:** `Phase A` (`CP-105`) PASSED.
> **Gate:** `CP-106` · **Required Marker:** `[W2_PHASE_B] RESULT PASS failures=0`
> **Layer Rules:** `scripts/sim/*` scripts MUST stay pure `RefCounted` (`D-018`). `TacticalScanner` is read-only (`CP-052` CQS — zero mutations). Zero `#` comments below line 4 (`HYGIENE_COMMENTS=0`). Godot `4.0.4` syntax only.

---

## 1. Deliverables Summary

1. **Edit** `scripts/sim/tactical_grid_layers.gd` — add `compute_range_map(map, origin, radius, respect_los)` returning a single-source `PackedByteArray`, `cells_in_range_map()`, `assess_blast_preview()` (computing friendly/enemy/hostage/destructible-wall counts from the exact same `range_map`), and `apply_range_structural_damage()` enforcing the interior-only border guard (`1 <= x <= width - 2` and `1 <= y <= height - 2`).
2. **Create** `scripts/sim/switch_system.gd` (`class_name SwitchSystem extends RefCounted`) — deterministic sorted power/mag-lock/alarm/laser-gate switch grid wired to `DoorSystem` and `GreyboxMap`, auto-triggered or explicitly toggled by operatives, and serialized into `SimWorld.snapshot_data()` / `restore_from_data()`.
3. **Edit** `scripts/sim/greybox_map.gd` and `scripts/sim/sim_world.gd` — store `switches` in `GreyboxMap` and `switch_system: SwitchSystem` in `SimWorld` (plus trigger switch interaction when operatives reach a switch cell during `_step_move`).
4. **Create** `scripts/planning/tactical_scanner.gd` (`class_name TacticalScanner extends RefCounted`) — fog-gated `SCAN` tactical recon inspector for Observation Mode (`UNSEEN` never leaks hidden enemies; `LIVE_VISIBLE` reveals archetype, alert state, morale/stress, switch links, door lock/breach data, and hazard intensity).
5. **Edit** `scripts/planning/planning_root.gd` — add optional non-intrusive `SCAN` inspection mode (`_scan_mode: bool`) activated without disturbing existing `DRAW` / `TAP` buttons or sim state.
6. **Create** `tests/rea_wave2_phase_b_harness.gd` — full verification suite for `CP-106`.
7. **Edit** `.github/workflows/headless-ci.yml` and `blueprints/CHECKPOINTS.md`.

---

## 2. Step B1 — Extend `C:/TacPlan Shooter/scripts/sim/tactical_grid_layers.gd`

Apply this edit at the bottom of `scripts/sim/tactical_grid_layers.gd` (preserving all existing Wave 1 methods):

**Target:**
```gdscript
func canonical_state_hash() -> String:
	var payload := {
		"w": width,
		"h": height,
		"semantic_tiles": Array(semantic_tiles),
		"autotile_indices": Array(autotile_indices),
		"gas_density": Array(gas_density),
		"breach_damage": Array(breach_damage),
		"rubble_flags": Array(rubble_flags),
		"occupant_id": Array(occupant_id),
	}
	return ReplayManifest.canonical(payload).sha256_text()
```

**Replacement:**
```gdscript
func canonical_state_hash() -> String:
	var payload := {
		"w": width,
		"h": height,
		"semantic_tiles": Array(semantic_tiles),
		"autotile_indices": Array(autotile_indices),
		"gas_density": Array(gas_density),
		"breach_damage": Array(breach_damage),
		"rubble_flags": Array(rubble_flags),
		"occupant_id": Array(occupant_id),
	}
	return ReplayManifest.canonical(payload).sha256_text()


static func compute_range_map(
	map: GreyboxMap,
	origin: Vector2i,
	radius: int,
	respect_los: bool = true
) -> PackedByteArray:
	var out := PackedByteArray()
	if map == null or map.width_cells <= 0 or map.height_cells <= 0 or radius < 0:
		return out
	var w := map.width_cells
	var h := map.height_cells
	out.resize(w * h)
	out.fill(0)
	if not map.in_bounds(origin):
		return out
	var segs: Array = map.get_wall_segments() if respect_los else []
	var origin_center := Vector2(origin) + Vector2(0.5, 0.5)
	var r_sq := radius * radius
	var max_span := float(radius + 1)
	var y_min := maxi(0, origin.y - radius)
	var y_max := mini(h - 1, origin.y + radius)
	var x_min := maxi(0, origin.x - radius)
	var x_max := mini(w - 1, origin.x + radius)
	for y in range(y_min, y_max + 1):
		for x in range(x_min, x_max + 1):
			var dx := x - origin.x
			var dy := y - origin.y
			var d_sq := dx * dx + dy * dy
			if d_sq > r_sq:
				continue
			var cell := Vector2i(x, y)
			if respect_los and cell != origin:
				var target_center := Vector2(cell) + Vector2(0.5, 0.5)
				if not _blast_ray_reaches(origin_center, target_center, segs, cell, map):
					continue
			var dist := sqrt(float(d_sq))
			var weight := clampi(int(round((1.0 - dist / max_span) * 255.0)), 1, 255)
			out[y * w + x] = weight
	return out


static func _blast_ray_reaches(
	origin_center: Vector2,
	target_center: Vector2,
	segs: Array,
	target_cell: Vector2i,
	map: GreyboxMap
) -> bool:
	if not map.is_solid(target_cell) and not map.door_cells.has(target_cell):
		return CombatSystem.line_clear(origin_center, target_center, segs)
	var dir := (origin_center - target_center).normalized()
	var face_point := target_center + dir * 0.52
	return CombatSystem.line_clear(origin_center, face_point, segs)


static func cells_in_range_map(range_map: PackedByteArray, w: int, min_weight: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if w <= 0 or range_map.is_empty():
		return out
	var h := int(range_map.size() / w)
	for y in range(h):
		for x in range(w):
			if int(range_map[y * w + x]) >= min_weight:
				out.append(Vector2i(x, y))
	return out


func assess_blast_preview(
	map: GreyboxMap,
	origin: Vector2i,
	radius: int,
	friendly_cells: Array[Vector2i],
	enemy_cells: Array[Vector2i],
	hostage_cells: Array[Vector2i],
	respect_los: bool = true
) -> Dictionary:
	var rmap := compute_range_map(map, origin, radius, respect_los)
	var affected := cells_in_range_map(rmap, width, 1)
	var lookup := {}
	for c in affected:
		lookup[c] = true
	var f_hits := 0
	for fc in friendly_cells:
		if lookup.has(fc):
			f_hits += 1
	var e_hits := 0
	for ec in enemy_cells:
		if lookup.has(ec):
			e_hits += 1
	var h_hits := 0
	for hc in hostage_cells:
		if lookup.has(hc):
			h_hits += 1
	var walls: Array[Vector2i] = []
	for c in affected:
		if c.x >= 1 and c.x <= width - 2 and c.y >= 1 and c.y <= height - 2:
			var t := tile_at(c.x, c.y)
			if t == int(TileType.WALL_BREACHABLE) or t == int(TileType.WINDOW_GLASS):
				walls.append(c)
	return {
		"range_map": rmap,
		"affected_cells": affected,
		"friendly_hits": f_hits,
		"enemy_hits": e_hits,
		"hostage_hits": h_hits,
		"destructible_walls": walls,
	}


func apply_range_structural_damage(
	map: GreyboxMap,
	range_map: PackedByteArray,
	power: int,
	constants: TacticalConstants = null
) -> Array[Vector2i]:
	var breached: Array[Vector2i] = []
	if width <= 2 or height <= 2 or power <= 0 or range_map.size() != width * height:
		return breached
	var wall_threshold: int = constants.breach_damage_wall_threshold if constants != null else 3
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var idx := cell_idx(x, y)
			if int(range_map[idx]) <= 0:
				continue
			var tile_type := int(semantic_tiles[idx])
			if tile_type != int(TileType.WALL_BREACHABLE) and tile_type != int(TileType.WINDOW_GLASS):
				continue
			breach_damage[idx] += power
			var needed := 1 if tile_type == int(TileType.WINDOW_GLASS) else wall_threshold
			if breach_damage[idx] >= needed:
				semantic_tiles[idx] = int(TileType.FLOOR)
				rubble_flags[idx] = 1
				var cell := Vector2i(x, y)
				if map != null:
					map.solid_cells.erase(cell)
					map.wall_materials.erase(cell)
				recompute_autotile_3x3(x, y)
				breached.append(cell)
	return breached
```

---

## 3. Step B2 — Create `C:/TacPlan Shooter/scripts/sim/switch_system.gd`

Write the exact file contents:

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SwitchSystem
extends RefCounted


const KIND_MAG_LOCK := &"mag_lock"
const KIND_POWER_GRID := &"power_grid"
const KIND_ALARM_CUT := &"alarm_cut"
const KIND_LASER_GATE := &"laser_gate"

var switches: Dictionary = {}


static func key_of(floor_idx: int, cell: Vector2i) -> String:
	return "%d:%d,%d" % [floor_idx, cell.x, cell.y]


func clear() -> void:
	switches.clear()


func register_switch(
	id: StringName,
	floor_idx: int,
	cell: Vector2i,
	kind: StringName = KIND_MAG_LOCK,
	linked_cells: Array[Vector2i] = [],
	active: bool = false
) -> void:
	var k := key_of(floor_idx, cell)
	var links: Array[Vector2i] = []
	for lc in linked_cells:
		links.append(lc)
	switches[k] = {
		"id": id if id != &"" else StringName("sw_%d_%d_%d" % [floor_idx, cell.x, cell.y]),
		"floor": floor_idx,
		"cell": cell,
		"kind": kind if kind != &"" else KIND_MAG_LOCK,
		"active": active,
		"linked": links,
	}


func load_from_map(map: GreyboxMap, floor_idx: int = 0) -> void:
	if map == null:
		return
	for raw in map.switches:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var sc: Vector2i = CpuCommander._cell_from_entry(entry)
		if not map.in_bounds(sc):
			continue
		var links: Array[Vector2i] = []
		for lc in entry.get("linked_doors", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		register_switch(
			StringName(String(entry.get("id", ""))),
			int(entry.get("floor", floor_idx)),
			sc,
			StringName(String(entry.get("kind", "mag_lock"))),
			links,
			bool(entry.get("active", false))
		)


func has_switch(floor_idx: int, cell: Vector2i) -> bool:
	return switches.has(key_of(floor_idx, cell))


func get_switch(floor_idx: int, cell: Vector2i) -> Dictionary:
	var k := key_of(floor_idx, cell)
	if not switches.has(k):
		return {}
	return (switches[k] as Dictionary).duplicate(true)


func toggle_at(floor_idx: int, cell: Vector2i, map: GreyboxMap, doors: DoorSystem) -> Dictionary:
	var k := key_of(floor_idx, cell)
	if not switches.has(k):
		return {"changed": false}
	var entry: Dictionary = switches[k]
	var next_active := not bool(entry.get("active", false))
	entry["active"] = next_active
	switches[k] = entry
	var toggled_doors: Array[Vector2i] = []
	var links: Array = entry.get("linked", [])
	for raw_cell in links:
		var dc := raw_cell as Vector2i
		if map != null and map.door_cells.has(dc):
			if next_active:
				map.open_door(dc)
				if doors != null:
					doors.open(dc)
			else:
				map.door_open[dc] = false
				map.door_states[dc] = &"LOCKED"
				if doors != null:
					doors.doors[dc] = {"state": int(DoorSystem.State.LOCKED), "lock_level": 1}
			toggled_doors.append(dc)
	return {
		"changed": true,
		"id": String(entry["id"]),
		"kind": String(entry["kind"]),
		"active": next_active,
		"floor": floor_idx,
		"cx": cell.x,
		"cy": cell.y,
		"doors_count": toggled_doors.size(),
	}


func to_array() -> Array:
	var keys: Array = switches.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		var e: Dictionary = switches[k]
		var c := e["cell"] as Vector2i
		var links_arr: Array = []
		for lc in e.get("linked", []):
			var lcv := lc as Vector2i
			links_arr.append([lcv.x, lcv.y])
		out.append({
			"id": String(e["id"]),
			"floor": int(e["floor"]),
			"cx": c.x,
			"cy": c.y,
			"kind": String(e["kind"]),
			"active": bool(e["active"]),
			"linked": links_arr,
		})
	return out


static func from_array(arr: Array) -> SwitchSystem:
	var sys := SwitchSystem.new()
	for raw in arr:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw
		var links: Array[Vector2i] = []
		for lc in e.get("linked", []):
			if typeof(lc) == TYPE_ARRAY and (lc as Array).size() >= 2:
				links.append(Vector2i(int(lc[0]), int(lc[1])))
		sys.register_switch(
			StringName(String(e.get("id", ""))),
			int(e.get("floor", 0)),
			Vector2i(int(e.get("cx", 0)), int(e.get("cy", 0))),
			StringName(String(e.get("kind", "mag_lock"))),
			links,
			bool(e.get("active", false))
		)
	return sys
```

---

## 4. Step B3 — Wire `switches` and `SwitchSystem` into `GreyboxMap` & `SimWorld`

### 4.1 Edit `C:/TacPlan Shooter/scripts/sim/greybox_map.gd`

**Target:**
```gdscript
var victory_rules := []
var defeat_rules := []
```

**Replacement:**
```gdscript
var victory_rules := []
var defeat_rules := []
var switches := []
```

**Target (`to_slice_dict` tail):**
```gdscript
		"victory_rules": victory_rules.duplicate(true),
		"defeat_rules": defeat_rules.duplicate(true),
	}
```

**Replacement:**
```gdscript
		"victory_rules": victory_rules.duplicate(true),
		"defeat_rules": defeat_rules.duplicate(true),
		"switches": switches.duplicate(true),
	}
```

**Target (`from_dict` tail):**
```gdscript
	m.victory_rules = (d.get("victory_rules", []) as Array).duplicate(true)
	m.defeat_rules = (d.get("defeat_rules", []) as Array).duplicate(true)
	return m
```

**Replacement:**
```gdscript
	m.victory_rules = (d.get("victory_rules", []) as Array).duplicate(true)
	m.defeat_rules = (d.get("defeat_rules", []) as Array).duplicate(true)
	m.switches = (d.get("switches", []) as Array).duplicate(true)
	return m
```

### 4.2 Edit `C:/TacPlan Shooter/scripts/sim/sim_world.gd`

**Target (fields):**
```gdscript
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
var victory := VictoryConditions.new()
var drones: Array[SimDrone] = []
var vehicles: Array[SimVehicle] = []
```

**Replacement:**
```gdscript
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
var victory := VictoryConditions.new()
var switch_system := SwitchSystem.new()
var _switch_visited: Dictionary = {}
var drones: Array[SimDrone] = []
var vehicles: Array[SimVehicle] = []
```

**Target (`setup` end):**
```gdscript
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
	victory = VictoryConditions.new()
```

**Replacement:**
```gdscript
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
	victory = VictoryConditions.new()
	switch_system = SwitchSystem.new()
	_switch_visited.clear()
	for fl in range(floor_maps.size()):
		switch_system.load_from_map(floor_maps[fl], fl)
```

**Target (`_step_move` choke-point check near `_check_collision(o)`):**
```gdscript
					if not _funnel_visited.has(fk):
						_funnel_visited[fk] = true
						record_funnel_encounter(cp_cell, o.id)
		_check_collision(o)
```

**Replacement:**
```gdscript
					if not _funnel_visited.has(fk):
						_funnel_visited[fk] = true
						record_funnel_encounter(cp_cell, o.id)
		var sw_cell := GridUtil.cell_of(o.pos)
		if switch_system.has_switch(o.floor_idx, sw_cell):
			var sk := "%d:%s" % [o.id, SwitchSystem.key_of(o.floor_idx, sw_cell)]
			if not _switch_visited.has(sk):
				_switch_visited[sk] = true
				var res := switch_system.toggle_at(o.floor_idx, sw_cell, fmap, door_system)
				if bool(res.get("changed", false)):
					journal.append({"t": tick, "ev": &"switch_toggled", "op": o.id, "id": String(res["id"]), "active": bool(res["active"])})
		_check_collision(o)
```

**Target (`snapshot_data`):**
```gdscript
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
		"victory": victory.to_dict(),
	}
```

**Replacement:**
```gdscript
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
		"victory": victory.to_dict(),
		"switch_system": switch_system.to_array(),
		"switch_visited": _sorted_keys_arr(_switch_visited),
	}


static func _sorted_keys_arr(dict: Dictionary) -> Array:
	var keys: Array = dict.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append(String(k))
	return out
```

**Target (`restore_from_data`):**
```gdscript
	ballistics = BallisticsSuppression.new()
	ballistics.suppression = _pairs_to_int_dict(d.get("suppression", []))
	victory = VictoryConditions.from_dict(d.get("victory", {}))
```

**Replacement:**
```gdscript
	ballistics = BallisticsSuppression.new()
	ballistics.suppression = _pairs_to_int_dict(d.get("suppression", []))
	victory = VictoryConditions.from_dict(d.get("victory", {}))
	switch_system = SwitchSystem.from_array(d.get("switch_system", []))
	_switch_visited.clear()
	for sk in d.get("switch_visited", []):
		_switch_visited[String(sk)] = true
```

---

## 5. Step B4 — Create `C:/TacPlan Shooter/scripts/planning/tactical_scanner.gd`

```gdscript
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
```

---

## 6. Step B5 — Wire Optional `SCAN` Inspector into `C:/TacPlan Shooter/scripts/planning/planning_root.gd`

**Target (variables near top of `planning_root.gd`):**
```gdscript
var _twist_touches: Dictionary = {}
var _twist_active: bool = false
```

**Replacement:**
```gdscript
var _twist_touches: Dictionary = {}
var _twist_active: bool = false
var _scan_mode: bool = false
```

**Target (`_on_route_node_tapped` start):**
```gdscript
func _on_route_node_tapped(cell: Vector2i) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _result_view != null:
		return
	var fmap := world.map_on_floor(_active_floor) if world != null else map
	if not fmap.in_bounds(cell):
		return
```

**Replacement:**
```gdscript
func _on_route_node_tapped(cell: Vector2i) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _result_view != null:
		return
	var fmap := world.map_on_floor(_active_floor) if world != null else map
	if not fmap.in_bounds(cell):
		return
	if _scan_mode:
		var vis := int(TacticalScanner.Visibility.LIVE)
		if world != null and _active_floor == 0 and world.overlay_get(&"fog", cell) >= 255:
			vis = int(TacticalScanner.Visibility.UNSEEN)
		var report := TacticalScanner.inspect_cell(fmap, world, _active_floor, cell, vis)
		var r_lines: Array[String] = report.get("lines", [])
		var summary := String(report.get("title", "SCAN"))
		if not r_lines.is_empty():
			summary += " · " + r_lines[0]
		_set_status("SCAN: " + summary)
		return
```

---

## 7. Step B6 — Create `C:/TacPlan Shooter/tests/rea_wave2_phase_b_harness.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[W2_PHASE_B] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_unified_range_map_and_perimeter_guard()
	_test_switch_system_and_snapshot_parity()
	_test_tactical_scanner_fog_safety()
	print("[W2_PHASE_B] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_unified_range_map_and_perimeter_guard() -> void:
	var m := GreyboxMap.build_default()
	m.wall_materials[Vector2i(8, 3)] = &"drywall"
	m.wall_materials[Vector2i(1, 0)] = &"drywall"
	var grid := TacticalGridLayers.from_map(m)
	var f_cells: Array[Vector2i] = [Vector2i(5, 3)]
	var e_cells: Array[Vector2i] = [Vector2i(7, 3)]
	var h_cells: Array[Vector2i] = [Vector2i(11, 3)]
	var preview := grid.assess_blast_preview(m, Vector2i(6, 3), 2, f_cells, e_cells, h_cells, true)
	_check(int(preview["friendly_hits"]) == 1 and int(preview["enemy_hits"]) == 1 and int(preview["hostage_hits"]) == 0, "blast preview respects center wall occlusion for hostage behind wall")
	var rmap: PackedByteArray = preview["range_map"]
	var breached := grid.apply_range_structural_damage(m, rmap, 5)
	_check(breached.has(Vector2i(8, 3)), "interior drywall converts to rubble")
	_check(not breached.has(Vector2i(1, 0)) and grid.tile_at(1, 0) == int(TacticalGridLayers.TileType.WALL_INDESTRUCTIBLE), "perimeter wall protected against breach")
	var blast_huge := grid.apply_breach_blast(m, 1, 1, 2, 999)
	_check(not blast_huge.has(Vector2i(0, 1)) and not blast_huge.has(Vector2i(1, 0)), "legacy apply_breach_blast preserves perimeter borders")


func _test_switch_system_and_snapshot_parity() -> void:
	var m := GreyboxMap.build_default()
	m.door_open[Vector2i(8, 6)] = false
	m.door_states[Vector2i(8, 6)] = &"LOCKED"
	m.switches = [{"id": "gate_ctrl", "floor": 0, "cell": [3, 6], "kind": "mag_lock", "linked_doors": [[8, 6]], "active": false}]
	var w1 := SimWorld.new()
	w1.setup(m, 555)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	cmd.target_cell = Vector2i(4, 6)
	var cmds: Array[AgentCommand] = [cmd]
	w1.add_operative(0, Vector2i(2, 6), cmds, 0)
	for _i in range(40):
		w1.step()
	_check(bool(m.door_open[Vector2i(8, 6)]) == false, "source blueprint untouched")
	_check(bool(w1.map.door_open.get(Vector2i(8, 6), false)), "switch opened linked mag-locked door")
	_check(w1.door_system.is_passable(Vector2i(8, 6)), "door_system updated passable")
	var snap := w1.snapshot_data()
	var w2 := SimWorld.new()
	w2.setup(m, 1)
	w2.restore_from_data(snap)
	_check(w1.state_hash() == w2.state_hash(), "switch system snapshot hash matches")


func _test_tactical_scanner_fog_safety() -> void:
	var m := GreyboxMap.build_default()
	m.switches = [{"id": "sw_a", "floor": 0, "cell": [4, 4], "kind": "power_grid", "linked_doors": [], "active": false}]
	var w := SimWorld.new()
	w.setup(m, 99)
	w.add_enemy(99, Vector2i(11, 5), &"room_anchor", 180.0, 0)
	var unseen := TacticalScanner.inspect_cell(m, w, 0, Vector2i(11, 5), int(TacticalScanner.Visibility.UNSEEN))
	_check(String(unseen["category"]) == "unseen" and String(unseen["title"]).find("HOSTILE") == -1, "scanner hides enemies in unseen cells")
	var live_enemy := TacticalScanner.inspect_cell(m, w, 0, Vector2i(11, 5), int(TacticalScanner.Visibility.LIVE))
	_check(String(live_enemy["category"]) == "hostile" and int(live_enemy["threat_level"]) == 2, "scanner exposes visible hostile intel")
	var live_sw := TacticalScanner.inspect_cell(m, w, 0, Vector2i(4, 4), int(TacticalScanner.Visibility.LIVE))
	_check(String(live_sw["category"]) == "switch", "scanner inspects switch entity")
```

---

## 8. Step B7 — CI & Checkpoint Wiring

1. Append to `.github/workflows/headless-ci.yml`:
```yaml
      - name: Wave 2 Phase B harness
        if: ${{ !cancelled() }}
        run: |
          timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/rea_wave2_phase_b_harness.gd 2>&1 | tee w2_phase_b.log || true
          bash tools/ci_gate.sh w2_phase_b.log "[W2_PHASE_B] RESULT PASS failures=0"
```
2. Update `CP-106` in `blueprints/CHECKPOINTS.md` only after running the Phase B harness + full regression battery.
