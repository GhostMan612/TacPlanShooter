# PHASE 2 IMPLEMENTATION BLUEPRINT — Hostage Rescue, Escort, Custody & Declarative Mission Rules (`CP-105`)

**Objective:** Turn static `hostage_spawns` and surrendered enemies into live deterministic simulation actors with Rules-of-Engagement (ROE) failure detection, extraction scoring, tactical overlay rendering, and an automated CI harness (`CP-105`).

**Critical Invariants to Preserve:**
- Keep `snapshot_data()` byte-identical when `hostages.is_empty()` and `secured_enemies.is_empty()` by omitting those keys when empty (and clearing both at the top of `restore_from_data()`), so all existing determinism & replay hashes remain unchanged.
- Keep `meta_progression_harness.gd` (`rp == 75` / `rp == 25`) unchanged by applying hostage/custody RP bonuses only when `world.hostages` or `world.secured_enemies` is non-empty.
- Keep `scene_smoke.gd` (`[start, checkpoint, exit_cell]` on `op01_glass_house`) passing by making **any Hostage KIA an instant ROE failure**, while hostage extraction grants `+20 RP` per extracted hostage rather than blocking `op01` when hostages stay behind on non-extraction test runs.

---

## Step 2.1 — Create `scripts/sim/sim_hostage.gd` (Pure `RefCounted`)

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SimHostage
extends RefCounted


enum State { CAPTIVE, FOLLOWING, EXTRACTED, KIA }


var id: int = -1
var pos: Vector2 = Vector2.ZERO
var floor_idx: int = 0
var state: int = int(State.CAPTIVE)
var escort_op_id: int = -1
var duck_ticks: int = 0
var hp: int = 100


func is_alive() -> bool:
	return hp > 0 and state != int(State.KIA)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"px": pos.x,
		"py": pos.y,
		"floor": floor_idx,
		"state": state,
		"escort_op_id": escort_op_id,
		"duck_ticks": duck_ticks,
		"hp": hp,
	}


static func from_dict(d: Dictionary) -> SimHostage:
	var h := SimHostage.new()
	h.id = int(d.get("id", -1))
	h.pos = Vector2(float(d.get("px", 0.0)), float(d.get("py", 0.0)))
	h.floor_idx = int(d.get("floor", 0))
	h.state = int(d.get("state", int(State.CAPTIVE)))
	h.escort_op_id = int(d.get("escort_op_id", -1))
	h.duck_ticks = int(d.get("duck_ticks", 0))
	h.hp = int(d.get("hp", 100))
	return h
```

---

## Step 2.2 — Create `scripts/sim/mission_rules.gd` (Pure `RefCounted`)

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MissionRules
extends RefCounted


static func evaluate(world: SimWorld) -> Dictionary:
	var out := {
		"failed": false,
		"reason": "",
		"hostages_total": 0,
		"hostages_extracted": 0,
		"hostages_kia": 0,
		"enemies_surrendered": 0,
		"enemies_secured": 0,
	}
	if world == null:
		return out
	out["hostages_total"] = world.hostages.size()
	for h in world.hostages:
		if h.state == int(SimHostage.State.KIA) or not h.is_alive():
			out["hostages_kia"] = int(out["hostages_kia"]) + 1
		elif h.state == int(SimHostage.State.EXTRACTED):
			out["hostages_extracted"] = int(out["hostages_extracted"]) + 1
	for eid in world.ai.enemies.keys():
		var brain: EnemyAi = world.ai.enemies[eid]
		if brain.state == int(EnemyAi.State.SURRENDER):
			out["enemies_surrendered"] = int(out["enemies_surrendered"]) + 1
	out["enemies_secured"] = world.secured_enemies.size()
	if int(out["hostages_kia"]) > 0:
		out["failed"] = true
		out["reason"] = "ROE VIOLATION: Hostage casualty."
	return out
```

---

## Step 2.3 — Edit `scripts/sim/sim_world.gd`

### A. Add `hostages` and `secured_enemies` fields
- **BEFORE:**
```gdscript
var operatives: Array[SimOperative] = []
var enemy_actors: Dictionary = {}
```
- **AFTER:**
```gdscript
var operatives: Array[SimOperative] = []
var enemy_actors: Dictionary = {}
var hostages: Array[SimHostage] = []
var secured_enemies: Dictionary = {}
```

### B. Reset inside `setup()`
- **BEFORE:**
```gdscript
	operatives.clear()
	pending.clear()
```
- **AFTER:**
```gdscript
	operatives.clear()
	hostages.clear()
	secured_enemies.clear()
	pending.clear()
```

### C. Add `add_hostage()`, `_step_hostages()`, and `_step_custody()`
Add after `add_enemy(...)`:
```gdscript
func add_hostage(id: int, spawn_cell: Vector2i, p_floor: int = 0) -> SimHostage:
	var h := SimHostage.new()
	h.id = id
	h.pos = Vector2(spawn_cell) + Vector2(0.5, 0.5)
	h.floor_idx = p_floor
	h.state = int(SimHostage.State.CAPTIVE)
	hostages.append(h)
	return h
```

In `step()`:
- **BEFORE:**
```gdscript
	ai.step_world(self)
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
```
- **AFTER:**
```gdscript
	ai.step_world(self)
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
	_step_hostages()
	_step_custody()
```

Add implementations:
```gdscript
func _step_hostages() -> void:
	if hostages.is_empty():
		return
	var segs_by_floor: Dictionary = {}
	for h in hostages:
		if not h.is_alive() or h.state == int(SimHostage.State.EXTRACTED):
			continue
		if h.duck_ticks > 0:
			h.duck_ticks -= 1
			continue
		var fmap := map_on_floor(h.floor_idx)
		if not segs_by_floor.has(h.floor_idx):
			segs_by_floor[h.floor_idx] = fmap.get_wall_segments()
		var segs: Array = segs_by_floor[h.floor_idx]
		if h.state == int(SimHostage.State.CAPTIVE):
			for op in operatives:
				if op.faction_id != 0 or not op.is_alive() or op.floor_idx != h.floor_idx:
					continue
				if op.pos.distance_to(h.pos) <= 1.5 and CombatSystem.line_clear(op.pos, h.pos, segs):
					h.state = int(SimHostage.State.FOLLOWING)
					h.escort_op_id = op.id
					journal.append({"t": tick, "ev": &"hostage_rescued", "hostage": h.id, "op": op.id})
					break
		elif h.state == int(SimHostage.State.FOLLOWING):
			var escort := _find_operative_by_id(h.escort_op_id)
			if escort == null or not escort.is_alive():
				h.state = int(SimHostage.State.CAPTIVE)
				h.escort_op_id = -1
				continue
			if escort.floor_idx != h.floor_idx:
				h.floor_idx = escort.floor_idx
				h.pos = escort.pos
			else:
				var delta := escort.pos - h.pos
				var dist := delta.length()
				if dist > 0.85:
					var step_len := minf(dist - 0.85, 3.4 * DT)
					var cand := h.pos + (delta / dist) * step_len
					var ccell := GridUtil.cell_of(cand)
					var fm2 := map_on_floor(h.floor_idx)
					if fm2.in_bounds(ccell) and not fm2.is_solid(ccell):
						h.pos = cand
			var hcell := GridUtil.cell_of(h.pos)
			if _is_extraction_cell(map_on_floor(h.floor_idx), hcell):
				h.state = int(SimHostage.State.EXTRACTED)
				journal.append({"t": tick, "ev": &"hostage_extracted", "hostage": h.id})


func _find_operative_by_id(op_id: int) -> SimOperative:
	for o in operatives:
		if o.id == op_id:
			return o
	return null


static func _is_extraction_cell(fmap: GreyboxMap, c: Vector2i) -> bool:
	if fmap == null:
		return false
	for z in fmap.extraction_zones:
		for raw in z.get("cells", []):
			if MapEditorValidator.cell_of(raw) == c:
				return true
	return false


func _step_custody() -> void:
	for eid_raw in enemy_actors.keys():
		var eid := int(eid_raw)
		if secured_enemies.has(eid) or not ai.enemies.has(eid):
			continue
		var brain: EnemyAi = ai.enemies[eid]
		if brain.state != int(EnemyAi.State.SURRENDER):
			continue
		var e: SimOperative = enemy_actors[eid_raw]
		if e == null or not e.is_alive():
			continue
		for op in operatives:
			if op.faction_id == 0 and op.is_alive() and op.floor_idx == e.floor_idx and op.pos.distance_to(e.pos) <= 1.5:
				secured_enemies[eid] = true
				journal.append({"t": tick, "ev": &"enemy_secured", "op": eid, "by": op.id})
				break
```

### D. Blast Ducking & Frag Hostage Casualty inside `_process_pending` and `_apply_entity_effect`
In `_process_pending()` right after `sound_event(cell, &"door_breach")`:
```gdscript
			var blast_pos := Vector2(cell) + Vector2(0.5, 0.5)
			for h in hostages:
				if h.is_alive() and h.floor_idx == fl and h.pos.distance_to(blast_pos) <= 3.5:
					h.duck_ticks = maxi(h.duck_ticks, 90)
```
In `_apply_entity_effect(e: SimEntity)`:
1. In `FLASHBANG` block after `journal.append(...)`:
```gdscript
		for h in hostages:
			if h.is_alive() and h.floor_idx == e.floor_idx and h.pos.distance_to(e.pos) <= 3.5:
				h.duck_ticks = maxi(h.duck_ticks, 90)
```
2. In `FRAG` block after operative damage loop:
```gdscript
	for h in hostages:
		if not h.is_alive() or h.floor_idx != e.floor_idx:
			continue
		if h.pos.distance_to(e.pos) <= float(SimConstants.FRAG_RADIUS_CELLS):
			h.hp = maxi(h.hp - SimConstants.FRAG_DAMAGE, 0)
			h.duck_ticks = maxi(h.duck_ticks, 90)
			if h.hp == 0:
				h.state = int(SimHostage.State.KIA)
				journal.append({"t": tick, "ev": &"hostage_kia", "hostage": h.id, "by": e.op_id})
```

### E. Backwards-Compatible Snapshot Serialization
In `snapshot_data()`:
```gdscript
	var snap_out := {
		"tick": tick,
		"rng_seed": rng.seed,
		"rng_state": rng.state,
		"go_issued": issued_arr,
		"map": map.to_dict(),
		"floor_maps": extra_floors,
		"pending": pending_arr,
		"entities": entities_arr,
		"override_stream": _overrides_arr(),
		"operatives": ops_arr,
		"enemy_actors": enemies_arr,
		"ai": ai.to_dict(),
		"combat": combat.to_dict(),
		"drones": drones_arr,
		"vehicles": vehicles_arr,
		"door_system": door_system.to_array(),
		"suppression": _int_dict_pairs(ballistics.suppression),
		"journal": journal.duplicate(true),
		"entity_seq": entity_seq,
		"go_code_stream": go_code_stream.duplicate(true),
		"tapin_points": tapin_points,
		"tapin_player_cooldown": tapin_player_cooldown,
		"tapin_unit_cooldowns": _int_dict_pairs(tapin_unit_cooldowns),
		"tapin_bursts": _int_dict_pairs(tapin_bursts),
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
	}
	if not hostages.is_empty():
		var h_arr: Array = []
		for h in hostages:
			h_arr.append(h.to_dict())
		snap_out["hostages"] = h_arr
	if not secured_enemies.is_empty():
		snap_out["secured_enemies"] = _int_dict_pairs(secured_enemies)
	return snap_out
```
In `restore_from_data(d: Dictionary)`:
```gdscript
	hostages.clear()
	for hd in d.get("hostages", []):
		hostages.append(SimHostage.from_dict(hd))
	secured_enemies.clear()
	for sp_row in d.get("secured_enemies", []):
		secured_enemies[int(sp_row[0])] = true
```

---

## Step 2.4 — Edit `scripts/meta/mission_grading.gd`

- **BEFORE:**
```gdscript
const RP_OBJECTIVE := 50
const RP_ZERO_CASUALTIES := 25
```
- **AFTER:**
```gdscript
const RP_OBJECTIVE := 50
const RP_ZERO_CASUALTIES := 25
const RP_HOSTAGE_EXTRACTED := 20
const RP_ENEMY_SECURED := 15
const RP_HOSTAGE_KIA_PENALTY := 50
```
- **BEFORE:**
```gdscript
	if zero_casualties:
		rp += RP_ZERO_CASUALTIES
	rp += speed_bonus
	return {"rp": rp, "xp": rp}
```
- **AFTER:**
```gdscript
	if zero_casualties:
		rp += RP_ZERO_CASUALTIES
	rp += speed_bonus
	var rules := MissionRules.evaluate(world)
	rp += int(rules.get("hostages_extracted", 0)) * RP_HOSTAGE_EXTRACTED
	rp += int(rules.get("enemies_secured", 0)) * RP_ENEMY_SECURED
	rp -= int(rules.get("hostages_kia", 0)) * RP_HOSTAGE_KIA_PENALTY
	rp = maxi(rp, 0)
	return {"rp": rp, "xp": rp}
```

---

## Step 2.5 — Edit `scripts/planning/planning_root.gd` & `scripts/planning/tactical_overlay.gd`

1. In `PlanningRoot._populate_world()`: spawn hostages from `fm.hostage_spawns`:
   ```gdscript
   	var hid := 0
   	for fl in range(world.floor_maps.size()):
   		var fm := world.floor_maps[fl]
   		for entry in fm.hostage_spawns:
   			var hcell := MapEditorValidator.cell_of(entry)
   			if fm.in_bounds(hcell) and not fm.is_solid(hcell):
   				world.add_hostage(hid, hcell, fl)
   				hid += 1
   ```
2. In `PlanningRoot._maybe_aar()` (non-PvP branch, right after `var mission := world.check_mission()`):
   - Evaluate `var rules := MissionRules.evaluate(world)`.
   - If `bool(rules.get("failed", false))`: immediately call `_show_result(false, String(rules.get("reason", "ROE violation.")), alive, true)` and `return`!
3. In `TacticalOverlay._draw()`: draw hostages on `view_floor` as cyan/gold squares (`Color(0.2, 0.85, 0.95)` when `CAPTIVE`/`FOLLOWING`, `Color(0.3, 0.95, 0.45)` when `EXTRACTED`, or red `X` when `KIA`).

---

## Step 2.6 — Create `tests/hostage_roe_harness.gd` & Wire CI

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[HOSTAGE_ROE] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_rescue_escort_and_extract()
	_test_frag_roe_failure_and_grading()
	_test_surrender_custody()
	_test_snapshot_roundtrip_and_backcompat()
	print("[HOSTAGE_ROE] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _box_with_exit() -> GreyboxMap:
	var m := GreyboxMap.new()
	m.width_cells = 14
	m.height_cells = 10
	for x in range(14):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, 9)] = true
	for y in range(10):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(13, y)] = true
	m.extraction_zones.append({"cells": [[10, 5]]})
	return m


func _move(c: Vector2i) -> AgentCommand:
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	cmd.target_cell = c
	return cmd


func _frag(c: Vector2i) -> AgentCommand:
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.FRAG
	cmd.target_cell = c
	return cmd


func _test_rescue_escort_and_extract() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 501)
	w.add_hostage(0, Vector2i(5, 5), 0)
	w.add_operative(0, Vector2i(3, 5), [_move(Vector2i(5, 5)), _move(Vector2i(11, 5))])
	var saw_following := false
	for _t in range(260):
		w.step()
		if w.hostages[0].state == int(SimHostage.State.FOLLOWING):
			saw_following = true
		if w.hostages[0].state == int(SimHostage.State.EXTRACTED):
			break
	var rules := MissionRules.evaluate(w)
	_check("rescue_escort_extract", saw_following and w.hostages[0].state == int(SimHostage.State.EXTRACTED) and not bool(rules["failed"]) and int(rules["hostages_extracted"]) == 1)


func _test_frag_roe_failure_and_grading() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 502)
	w.add_hostage(0, Vector2i(5, 5), 0)
	w.add_operative(0, Vector2i(3, 5), [_frag(Vector2i(5, 5))])
	for _t in range(120):
		w.step()
	var rules := MissionRules.evaluate(w)
	var rp_res := MissionGrading.new().grade(w, false)
	_check("frag_roe_failure", bool(rules["failed"]) and w.hostages[0].state == int(SimHostage.State.KIA) and int(rp_res["rp"]) == 0)


func _test_surrender_custody() -> void:
	var w := SimWorld.new()
	w.setup(_box_with_exit(), 503)
	w.add_enemy(10, Vector2i(6, 5), &"guard", 0.0)
	(w.ai.enemies[10] as EnemyAi).transition(int(EnemyAi.State.SURRENDER))
	w.add_operative(0, Vector2i(4, 5), [_move(Vector2i(6, 5))])
	for _t in range(100):
		w.step()
	var rules := MissionRules.evaluate(w)
	_check("surrender_custody", w.secured_enemies.has(10) and int(rules["enemies_secured"]) == 1)


func _test_snapshot_roundtrip_and_backcompat() -> void:
	var base := SimWorld.new()
	base.setup(_box_with_exit(), 504)
	var snap_empty := base.snapshot_data()
	var backcompat_ok := not snap_empty.has("hostages") and not snap_empty.has("secured_enemies")

	base.add_hostage(0, Vector2i(5, 5), 0)
	base.secured_enemies[10] = true
	var snap_full := MissionSnapshot.capture(base)
	var w2 := SimWorld.new()
	w2.restore_from_data(snap_full.data)
	_check("snapshot_roundtrip_backcompat", backcompat_ok and w2.state_hash() == base.state_hash() and w2.hostages.size() == 1 and w2.secured_enemies.has(10))
```

Also append `Hostage ROE harness` to `.github/workflows/headless-ci.yml` (`bash tools/ci_gate.sh hostage_roe.log "[HOSTAGE_ROE] RESULT PASS"`).

---

## Step 2.7 — Phase 2 Gates & Explicit Commit
1. Recipe A (`HYGIENE_COMMENTS=0`, `SIM_PURITY_BAD=0`).
2. Recipe B (`$ClassToken = "SimHostage"`).
3. Recipe C (`19/19` headless suites incl. `hostage_roe_harness.gd` + `verify_assets.py --game`).
4. Explicit commit:
   ```
   git add scripts/sim/sim_hostage.gd scripts/sim/mission_rules.gd scripts/sim/sim_world.gd scripts/meta/mission_grading.gd scripts/planning/planning_root.gd scripts/planning/tactical_overlay.gd tests/hostage_roe_harness.gd .github/workflows/headless-ci.yml
   git commit -m "feat(sim,roe): live hostage rescue, custody, MissionRules and grading (CP-105)"
   ```
