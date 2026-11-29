# PHASE 3 IMPLEMENTATION BLUEPRINT — CQB Door Sandbox (`LOCKPICK`, `UNDERDOOR_CAM`, `SMOKE`) & Planning `GHOST` Preview (`CP-106`)

**Objective:** Give players authentic stealth vs. dynamic CQB door options (`LOCKPICK`, `UNDERDOOR_CAM`, `SMOKE`) and a zero-risk `GHOST` dry-run simulator on the Planning Board that reveals squad timing and friendly `collision_halt` hazards before committing.

---

## Step 3.1 — Extend `scripts/sim/agent_command.gd` & `scripts/sim/door_system.gd`

### Edit `scripts/sim/agent_command.gd`
- **BEFORE:**
```gdscript
enum ActionKind { NONE, FLASHBANG, FRAG, TEAR_GAS, BREACH_CHARGE }
```
- **AFTER:**
```gdscript
enum ActionKind { NONE, FLASHBANG, FRAG, TEAR_GAS, BREACH_CHARGE, LOCKPICK, UNDERDOOR_CAM, SMOKE }
```

### Edit `scripts/sim/door_system.gd`
Append before end of file:
```gdscript
func unlock_quietly(cell: Vector2i) -> bool:
	var st := state(cell)
	if st == int(State.BARRICADED):
		return false
	doors[cell] = {"state": int(State.OPEN), "lock_level": 0}
	return true
```

---

## Step 3.2 — Update `scripts/sim/sim_world.gd` & `scripts/planning/route_planner.gd`

### Edit `scripts/sim/sim_world.gd`
1. Add `var recon_pings: Array[Dictionary] = []` near `journal` (clear `recon_pings.clear()` in `setup()`).
2. Serialize `recon_pings` in `snapshot_data()` ONLY when `not recon_pings.is_empty()` (`snap_out["recon_pings"] = recon_pings.duplicate(true)`) and restore in `restore_from_data()`:
   ```gdscript
   	recon_pings.clear()
   	for rp in d.get("recon_pings", []):
   		recon_pings.append((rp as Dictionary).duplicate(true))
   ```
3. In `_step_action(o: SimOperative, cmd: AgentCommand)`:
   - **BEFORE:**
   ```gdscript
   	var is_door := fmap.door_cells.has(target)
   	var valid := fmap.in_bounds(target) and in_range
   	if cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE:
   		valid = valid and is_door
   	else:
   		valid = valid and not fmap.is_solid(target)
   ```
   - **AFTER:**
   ```gdscript
   	var is_door := fmap.door_cells.has(target)
   	var is_door_tool := (
   		cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE
   		or cmd.action_kind == AgentCommand.ActionKind.LOCKPICK
   		or cmd.action_kind == AgentCommand.ActionKind.UNDERDOOR_CAM
   	)
   	var valid := fmap.in_bounds(target) and in_range
   	if is_door_tool:
   		valid = valid and is_door
   	else:
   		valid = valid and not fmap.is_solid(target)
   ```
   - And in the execution branch right below `BREACH_CHARGE`:
   - **BEFORE:**
   ```gdscript
   	if cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE:
   		pending.append({
   			"due": tick + fuse,
   			"cx": int(target.x),
   			"cy": int(target.y),
   			"floor": o.floor_idx,
   			"op": o.id,
   		})
   ```
   - **AFTER:**
   ```gdscript
   	if cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE:
   		pending.append({
   			"due": tick + fuse,
   			"cx": int(target.x),
   			"cy": int(target.y),
   			"floor": o.floor_idx,
   			"op": o.id,
   			"quiet": false,
   		})
   	elif cmd.action_kind == AgentCommand.ActionKind.LOCKPICK:
   		pending.append({
   			"due": tick + 45,
   			"cx": int(target.x),
   			"cy": int(target.y),
   			"floor": o.floor_idx,
   			"op": o.id,
   			"quiet": true,
   		})
   	elif cmd.action_kind == AgentCommand.ActionKind.UNDERDOOR_CAM:
   		var cam_e := SimEntity.new()
   		cam_e.id = entity_seq
   		cam_e.kind = int(AgentCommand.ActionKind.UNDERDOOR_CAM)
   		cam_e.op_id = o.id
   		cam_e.pos = target_center
   		cam_e.floor_idx = o.floor_idx
   		cam_e.spawned_tick = tick
   		cam_e.due_tick = tick + 18
   		entities.append(cam_e)
   		entity_seq += 1
   		journal.append({"t": tick, "ev": &"entity_spawned", "id": cam_e.id, "op": o.id, "kind": cam_e.kind, "tx": int(target.x), "ty": int(target.y), "floor": o.floor_idx})
   ```
4. In `_process_pending()`: handle `"quiet"`:
   - **BEFORE:**
   ```gdscript
   			map_on_floor(fl).open_door(cell)
   			sound_event(cell, &"door_breach")
   			journal.append({"t": tick, "ev": &"breach_opened", "cx": cell.x, "cy": cell.y, "floor": fl})
   ```
   - **AFTER:**
   ```gdscript
   			map_on_floor(fl).open_door(cell)
   			if bool(e.get("quiet", false)):
   				door_system.unlock_quietly(cell)
   				journal.append({"t": tick, "ev": &"door_lockpicked", "cx": cell.x, "cy": cell.y, "floor": fl})
   			else:
   				door_system.breach(cell, &"c4")
   				sound_event(cell, &"door_breach")
   				journal.append({"t": tick, "ev": &"breach_opened", "cx": cell.x, "cy": cell.y, "floor": fl})
   ```
5. In `_apply_entity_effect(e: SimEntity)`: handle `SMOKE` and `UNDERDOOR_CAM`:
   - **BEFORE:**
   ```gdscript
   	if e.kind == int(AgentCommand.ActionKind.TEAR_GAS):
   		ai.influence.add_smoke_zone(GridUtil.cell_of(e.pos), 2, tick + 240)
   		return
   ```
   - **AFTER:**
   ```gdscript
   	if e.kind == int(AgentCommand.ActionKind.TEAR_GAS) or e.kind == int(AgentCommand.ActionKind.SMOKE):
   		var origin := GridUtil.cell_of(e.pos)
   		ai.influence.add_smoke_zone(origin, 2, tick + 240)
   		spread_gas(origin, 2, 12)
   		return
   	if e.kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM):
   		for eid_raw in enemy_actors.keys():
   			var enemy: SimOperative = enemy_actors[eid_raw]
   			if enemy != null and enemy.is_alive() and enemy.floor_idx == e.floor_idx:
   				if enemy.pos.distance_to(e.pos) <= 5.5:
   					var ec := GridUtil.cell_of(enemy.pos)
   					recon_pings.append({"cell": [ec.x, ec.y], "floor": e.floor_idx, "until_tick": tick + 360, "id": enemy.id})
   		journal.append({"t": tick, "ev": &"underdoor_recon", "op": e.op_id, "pings": recon_pings.size()})
   		return
   ```

### Edit `scripts/planning/route_planner.gd`
Update `_append_node` and add `action_target_for` so `LOCKPICK` / `UNDERDOOR_CAM` target the upcoming closed door cell, and skip duplicate automatic `BREACH_CHARGE` when `LOCKPICK` was already queued for that door:
- **BEFORE:**
```gdscript
	if order.has("action") and int(order["action"]) != int(AgentCommand.ActionKind.NONE):
		var throw := AgentCommand.new()
		throw.command_type = AgentCommand.CommandType.PERFORM_ACTION
		throw.action_kind = order["action"]
		throw.target_cell = action_target(m, cell, cells, index)
		throw.target_floor = floor_idx
		commands.append(throw)
```
- **AFTER:**
```gdscript
	if order.has("action") and int(order["action"]) != int(AgentCommand.ActionKind.NONE):
		var ak := int(order["action"])
		var throw := AgentCommand.new()
		throw.command_type = AgentCommand.CommandType.PERFORM_ACTION
		throw.action_kind = ak
		throw.target_cell = action_target_for(m, cell, cells, index, ak)
		throw.target_floor = floor_idx
		commands.append(throw)
```
Add helper right after `action_target`:
```gdscript
static func action_target_for(m: GreyboxMap, cell: Vector2i, cells: Array[Vector2i], index: int, kind: int) -> Vector2i:
	if kind == int(AgentCommand.ActionKind.LOCKPICK) or kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM) or kind == int(AgentCommand.ActionKind.BREACH_CHARGE):
		var last_d := mini(index + ACTION_LOOKAHEAD_CELLS, cells.size() - 1)
		for j in range(index + 1, last_d + 1):
			var c := cells[j]
			if m.in_bounds(c) and m.door_cells.has(c):
				return c
		if m.door_cells.has(cell):
			return cell
	return action_target(m, cell, cells, index)
```
And in `compile_commands`, track `door_actions[cmd.target_cell] = true` whenever `_append_node` adds a `LOCKPICK` or `BREACH_CHARGE` command, OR suppress `BREACH_CHARGE` if `i > 0` already enqueued a `LOCKPICK` targeting `cell`:
- **BEFORE:**
```gdscript
	for i in range(cells.size()):
		var cell := cells[i]
		if m.door_cells.has(cell) and m.is_solid(cell) and not door_actions.has(cell):
			var action := AgentCommand.new()
```
- **AFTER:**
```gdscript
	for cmd0 in commands:
		if cmd0.command_type == AgentCommand.CommandType.PERFORM_ACTION and (cmd0.action_kind == AgentCommand.ActionKind.LOCKPICK or cmd0.action_kind == AgentCommand.ActionKind.BREACH_CHARGE):
			door_actions[cmd0.target_cell] = true
	for i in range(cells.size()):
		var cell := cells[i]
		for prev_cmd in commands:
			if prev_cmd.command_type == AgentCommand.CommandType.PERFORM_ACTION and (prev_cmd.action_kind == AgentCommand.ActionKind.LOCKPICK or prev_cmd.action_kind == AgentCommand.ActionKind.BREACH_CHARGE):
				door_actions[prev_cmd.target_cell] = true
		if m.door_cells.has(cell) and m.is_solid(cell) and not door_actions.has(cell):
			var action := AgentCommand.new()
```

---

## Step 3.3 — Create `scripts/planning/ghost_preview_sim.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GhostPreviewSim
extends RefCounted


const SAMPLE_INTERVAL_TICKS: int = 12
const MAX_PREVIEW_TICKS: int = 600


static func simulate(map: GreyboxMap, spawn_cells: Array[Vector2i], plans: Dictionary, seed_val: int = 1337) -> Dictionary:
	var result := {
		"samples": [],
		"collisions": [],
		"total_ticks": 0,
		"all_done": false,
	}
	if map == null or spawn_cells.is_empty():
		return result
	var w := SimWorld.new()
	w.setup(map, seed_val)
	for op_id in range(spawn_cells.size()):
		var cmds: Array[AgentCommand] = []
		if plans.has(op_id):
			for c in plans[op_id]:
				cmds.append(AgentCommand.from_dict((c as AgentCommand).to_dict()))
		w.add_operative(op_id, spawn_cells[op_id], cmds, 0)
	var samples: Array = []
	var collisions: Array[Vector2i] = []
	var recorded_halt := {}
	for _t in range(MAX_PREVIEW_TICKS):
		var waiting_codes: Dictionary = {}
		var all_waiting_or_done := true
		for op in w.operatives:
			if op.is_alive() and not op.done and not op.halted:
				if op.wait_code != &"":
					waiting_codes[op.wait_code] = true
				else:
					all_waiting_or_done = false
		if all_waiting_or_done and not waiting_codes.is_empty():
			for code in waiting_codes.keys():
				w.issue_go_code(StringName(code))
		w.step()
		for op in w.operatives:
			if op.halted and not recorded_halt.has(op.id):
				recorded_halt[op.id] = true
				collisions.append(GridUtil.cell_of(op.pos))
		if (w.tick % SAMPLE_INTERVAL_TICKS) == 0:
			var ops_snap: Array = []
			for op in w.operatives:
				ops_snap.append({"id": op.id, "pos": op.pos, "floor": op.floor_idx, "halted": op.halted})
			samples.append({"tick": w.tick, "ops": ops_snap})
		var finished := w.all_done() and w.pending.is_empty() and w.entities.is_empty()
		var halted_all := true
		for op in w.operatives:
			if not op.done and not op.halted and op.is_alive():
				halted_all = false
				break
		if finished or halted_all:
			break
	result["samples"] = samples
	result["collisions"] = collisions
	result["total_ticks"] = w.tick
	result["all_done"] = w.all_done()
	return result
```

---

## Step 3.4 — Wire NodeMenu + Ghost Button + Overlay Rendering

1. In `scripts/planning/tactical_overlay.gd`:
   - Add `var ghost_samples: Array = []`, `var ghost_collisions: Array[Vector2i] = []` (cleared in `reset()`, updated by `set_ghost_preview(preview: Dictionary)`).
   - In `_draw()`:
     - When `world.recon_pings` has entries with `int(p.get("until_tick", 0)) >= now` and `int(p.get("floor", 0)) == view_floor`, draw pulsing amber sonar diamonds at `GridUtil.cell_center_px(Vector2i(p["cell"][0], p["cell"][1]))`.
     - Draw `ghost_samples` dots (`Color(0.35, 0.85, 1.0, 0.45)`) and `ghost_collisions` warning crosses (`Color(1.0, 0.25, 0.25, 0.9)`) whenever `SimClock.phase == SimClock.Phase.PLANNING`.
2. In `scripts/planning/planning_root.gd`:
   - In `_action_label`: add `LOCKPICK`, `CAM`, `SMOKE` labels (`LOCKPICK`, `CAM`, `SMOKE`).
   - In `_build_node_menu`: update the `ACTION` row to:
     `["ACTION", "action", [["FLASH", AgentCommand.ActionKind.FLASHBANG], ["FRAG", AgentCommand.ActionKind.FRAG], ["GAS", AgentCommand.ActionKind.TEAR_GAS], ["LOCKPICK", AgentCommand.ActionKind.LOCKPICK], ["CAM", AgentCommand.ActionKind.UNDERDOOR_CAM], ["SMOKE", AgentCommand.ActionKind.SMOKE]]]`
   - Add `func run_ghost_preview() -> Dictionary`: calls `GhostPreviewSim.simulate(map, spawn_cells, plans)`, pushes result to `overlay.set_ghost_preview(res)`, and sets status `"GHOST: %.1fs · %d collision%s" % [float(res["total_ticks"]) * SimWorld.DT, (res["collisions"] as Array).size(), ...]`. Add a `"GHOST"` button in `_setup_hud` / `_place_hud` next to `AUTO` (or in `bottom_row` / top bar without exceeding `720px` width: if `_floor_button` is visible, adjust top buttons widths slightly to `118` / `102` so `< MENU | DRAW | F1/N | AUTO | GHOST | CP` all fit within `720px` cleanly with zero overlap!).
     Verify math on `720px`:
     `margin = 8` -> `row_w = 704`, `CP` at `vp.x - 104` (`x = 616`):
     `_menu_button`: `8..122` (`w=114`), `_mode_button`: `128..236` (`w=108`), `_floor_button`: `242..330` (`w=88` when visible), `_auto_button`: `336..440` (`w=104`), `_ghost_button`: `446..560` (`w=114`) < `616`! Zero overlap on `720x1604`!

---

## Step 3.5 — Create `tests/cqb_tools_ghost_harness.gd` & Wire CI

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
	print("[CQB_TOOLS] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run() -> void:
	_test_lockpick_is_silent()
	_test_underdoor_cam_reveals_opposite_room()
	_test_smoke_blocks_sight_and_sets_gas()
	_test_ghost_preview_detects_collision()
	print("[CQB_TOOLS] RESULT %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _door_map() -> GreyboxMap:
	var m := GreyboxMap.new()
	m.width_cells = 14
	m.height_cells = 10
	for x in range(14):
		m.solid_cells[Vector2i(x, 0)] = true
		m.solid_cells[Vector2i(x, 9)] = true
	for y in range(10):
		m.solid_cells[Vector2i(0, y)] = true
		m.solid_cells[Vector2i(13, y)] = true
		m.solid_cells[Vector2i(6, y)] = true
	m.door_cells[Vector2i(6, 5)] = true
	m.door_open[Vector2i(6, 5)] = false
	m.door_states[Vector2i(6, 5)] = &"CLOSED"
	return m


func _test_lockpick_is_silent() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 601)
	w.door_system.add_door(Vector2i(6, 5))
	var orders := {Vector2i(5, 5): {"action": AgentCommand.ActionKind.LOCKPICK}}
	var cells: Array[Vector2i] = [Vector2i(5, 5), Vector2i(6, 5), Vector2i(8, 5)]
	var cmds := RoutePlanner.compile_commands(m, Vector2i(4, 5), cells, {}, orders, 0)
	var op := w.add_operative(0, Vector2i(4, 5), cmds, 0)
	for _t in range(160):
		w.step()
	var picked := false
	for e in w.journal:
		if StringName(e.get("ev", "")) == &"door_lockpicked":
			picked = true
	_check("lockpick_silent", picked and w.ai.blackboard.acoustic.is_empty() and GridUtil.cell_of(op.pos) == Vector2i(8, 5))


func _test_underdoor_cam_reveals_opposite_room() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 602)
	w.add_enemy(10, Vector2i(8, 5), &"guard", 180.0)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.UNDERDOOR_CAM
	cmd.target_cell = Vector2i(6, 5)
	w.add_operative(0, Vector2i(5, 5), [cmd], 0)
	for _t in range(40):
		w.step()
	_check("underdoor_cam_recon", not w.recon_pings.is_empty() and int(w.recon_pings[0]["id"]) == 10)


func _test_smoke_blocks_sight_and_sets_gas() -> void:
	var m := _door_map()
	var w := SimWorld.new()
	w.setup(m, 603)
	var cmd := AgentCommand.new()
	cmd.command_type = AgentCommand.CommandType.PERFORM_ACTION
	cmd.action_kind = AgentCommand.ActionKind.SMOKE
	cmd.target_cell = Vector2i(5, 5)
	w.add_operative(0, Vector2i(4, 5), [cmd], 0)
	for _t in range(25):
		w.step()
	_check("smoke_concealment", w.ai.influence.is_smoked(Vector2i(5, 5)) and w.overlay_get(&"gas", Vector2i(5, 5)) > 0)


func _test_ghost_preview_detects_collision() -> void:
	var m := GreyboxMap.build_default()
	var c0 := AgentCommand.new()
	c0.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c0.target_cell = Vector2i(6, 4)
	var c1 := AgentCommand.new()
	c1.command_type = AgentCommand.CommandType.MOVE_TO_CELL
	c1.target_cell = Vector2i(6, 4)
	var plans := {0: [c0], 1: [c1]}
	var preview := GhostPreviewSim.simulate(m, [Vector2i(2, 4), Vector2i(6, 6)], plans)
	_check("ghost_collision_detect", not (preview["collisions"] as Array).is_empty() and int(preview["total_ticks"]) > 0)
```

Also append `CQB tools and ghost preview harness` to `.github/workflows/headless-ci.yml` (`bash tools/ci_gate.sh cqb_tools.log "[CQB_TOOLS] RESULT PASS"`).

---

## Step 3.6 — Phase 3 Gates & Explicit Commit
1. Recipe A (`HYGIENE_COMMENTS=0`, `SIM_PURITY_BAD=0`).
2. Recipe B (`$ClassToken = "GhostPreviewSim"`).
3. Recipe C (`20/20` headless suites + `verify_assets.py --game`).
4. Explicit commit:
   ```
   git add scripts/sim/agent_command.gd scripts/sim/door_system.gd scripts/sim/sim_world.gd scripts/planning/route_planner.gd scripts/planning/ghost_preview_sim.gd scripts/planning/tactical_overlay.gd scripts/planning/planning_root.gd tests/cqb_tools_ghost_harness.gd .github/workflows/headless-ci.yml
   git commit -m "feat(sandbox,planning): lockpick, underdoor cam, smoke and GhostPreviewSim (CP-106)"
   ```
