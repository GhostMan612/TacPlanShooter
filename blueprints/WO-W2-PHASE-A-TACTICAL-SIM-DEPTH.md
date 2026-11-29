# Work Order: Wave 2 Phase A — Tactical Simulation Depth (`CP-105`)

> **Master Plan:** [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md)
> **Gate:** `CP-105` · **Required Marker:** `[W2_PHASE_A] RESULT PASS failures=0`
> **Layer Rules:** All new files in `scripts/sim/` MUST be pure `RefCounted` (`D-018` — zero `Node`, `Engine`, `FileAccess`, `DisplayServer`, `SimClock`, `EventBus`, or `TacticalAudio` references). Zero `#` comments below line 4 (`HYGIENE_COMMENTS=0`). Godot `4.0.4` syntax only.

---

## 1. Deliverables Summary

1. **Create** `scripts/sim/victory_conditions.gd` (`class_name VictoryConditions extends RefCounted`) — declarative victory/defeat evaluation + configurable `180`-tick hold timer and `360`-tick defeat grace timer.
2. **Create** `scripts/sim/morale_engine.gd` (`class_name MoraleEngine extends RefCounted`) — deterministic 3-faction stress/morale engine (`SimOperative`, `EnemyAi`, `HostageAi`), skill-scaled calm-down interval, retreat-vs-surrender break rule, and paired `move_roe` / `escort_roe` matrix.
3. **Create** `scripts/sim/acoustic_portal_graph.gd` (`class_name AcousticPortalGraph extends RefCounted`) — `MAX_PORTAL_DEPTH = 4` room/door BFS sound attenuation, directional movement noise (`1.0 / 1.15 / 1.25`), tiered AI think cadence (`3 / 6 / 30` ticks), and `45`-tick post-grenade step-back constant.
4. **Edit** `scripts/sim/sim_operative.gd` — add `stress`, `stress_calm_cd`, `move_roe`, `escort_roe`, `escorting_hostage`, `active_roe()` + snapshot round-trip.
5. **Edit** `scripts/sim/ai/enemy_ai.gd` — add `stress`, `stepback_ticks`, `flanked_hit` + snapshot round-trip.
6. **Edit** `scripts/sim/greybox_map.gd` — add `victory_rules`, `defeat_rules` + snapshot/slice round-trip.
7. **Edit** `scripts/sim/sim_world.gd` — add `victory: VictoryConditions`, step it at end of `step()`, and include in `snapshot_data()` / `restore_from_data()`.
8. **Edit** `scripts/meta/mission_grading.gd` — add `grade_detailed(...)` static scoring helper (`S`/`A`/`B`/`C`/`F`) keeping existing `letter_for()` and `grade()` untouched.
9. **Create** `tests/rea_wave2_phase_a_harness.gd` — full verification suite for `CP-105`.
10. **Edit** `.github/workflows/headless-ci.yml` and `blueprints/CHECKPOINTS.md`.

---

## 2. Step A1 — Create `C:/TacPlan Shooter/scripts/sim/victory_conditions.gd`

Write the exact file contents (UTF-8 without BOM):

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name VictoryConditions
extends RefCounted


const DEFAULT_WIN_HOLD_TICKS := 180
const DEFAULT_DEFEAT_GRACE_TICKS := 360

var status: StringName = &"ongoing"
var reason: StringName = &""
var win_hold_counter: int = 0
var defeat_grace_counter: int = 0
var resolved_tick: int = -1


func reset() -> void:
	status = &"ongoing"
	reason = &""
	win_hold_counter = 0
	defeat_grace_counter = 0
	resolved_tick = -1


func step(world: SimWorld) -> Dictionary:
	if world == null or status != &"ongoing":
		return to_dict()
	var eval := evaluate(world)
	var candidate: StringName = eval["status"]
	if candidate == &"defeat":
		win_hold_counter = 0
		var need_grace := int(eval.get("grace_ticks", 0))
		defeat_grace_counter += 1
		if defeat_grace_counter >= maxi(1, need_grace):
			status = &"defeat"
			reason = eval["reason"]
			resolved_tick = world.tick
			world.journal.append({"t": world.tick, "ev": &"mission_defeat", "reason": String(reason)})
		return to_dict()
	defeat_grace_counter = 0
	if candidate == &"victory":
		var need_hold := int(eval.get("hold_ticks", 0))
		win_hold_counter += 1
		if win_hold_counter >= maxi(1, need_hold):
			status = &"victory"
			reason = eval["reason"]
			resolved_tick = world.tick
			world.journal.append({"t": world.tick, "ev": &"mission_victory", "reason": String(reason)})
		return to_dict()
	win_hold_counter = 0
	return to_dict()


func evaluate(world: SimWorld) -> Dictionary:
	if world == null or world.map == null:
		return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	var ops_alive := 0
	var ops_kia := 0
	var all_finished := not world.operatives.is_empty()
	for o in world.operatives:
		if o.is_alive():
			ops_alive += 1
		else:
			ops_kia += 1
		all_finished = all_finished and (o.done or o.halted or not o.is_alive())
	var enemies_alive := 0
	for op in world.enemy_actors.values():
		var e: SimOperative = op
		if e != null and e.is_alive() and not world.ai.is_surrendered(e.id):
			enemies_alive += 1
	var hostages_kia := 0
	var hostages_extracted := 0
	var hostages_total := world.ai.hostages.size()
	for hid in world.ai.hostages.keys():
		var h: HostageAi = world.ai.hostages[hid]
		if h != null and h.state == int(HostageAi.State.EXTRACTED):
			hostages_extracted += 1
	var defeat_rules: Array = world.map.defeat_rules
	if defeat_rules.is_empty():
		if not world.operatives.is_empty() and ops_alive == 0:
			return {"status": &"defeat", "reason": &"squad_wiped", "hold_ticks": 0, "grace_ticks": 0}
	else:
		for raw_rule in defeat_rules:
			if typeof(raw_rule) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = raw_rule
			var kind := String(r.get("kind", ""))
			var grace := clampi(int(r.get("grace_ticks", 0)), 0, 1800)
			if kind == "squad_wiped" and not world.operatives.is_empty() and ops_alive == 0:
				return {"status": &"defeat", "reason": &"squad_wiped", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "max_operative_kia" and ops_kia > int(r.get("limit", 0)):
				return {"status": &"defeat", "reason": &"max_operative_kia", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "max_hostage_kia" and hostages_kia > int(r.get("limit", 0)):
				return {"status": &"defeat", "reason": &"max_hostage_kia", "hold_ticks": 0, "grace_ticks": grace}
			elif kind == "tick_limit" and world.tick > int(r.get("max_ticks", 7200)):
				return {"status": &"defeat", "reason": &"tick_limit", "hold_ticks": 0, "grace_ticks": grace}
	var victory_rules: Array = world.map.victory_rules
	if victory_rules.is_empty():
		var objectives_left := _count_unreached_objectives(world)
		if all_finished and world.pending.is_empty() and world.entities.is_empty() and objectives_left == 0:
			return {"status": &"victory", "reason": &"objectives_complete", "hold_ticks": 0, "grace_ticks": 0}
		return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	var max_hold := 0
	for raw_rule in victory_rules:
		if typeof(raw_rule) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = raw_rule
		var kind := String(r.get("kind", ""))
		var hold := clampi(int(r.get("hold_ticks", 0)), 0, 1800)
		if bool(r.get("use_hold_timer", false)) and hold <= 0:
			hold = DEFAULT_WIN_HOLD_TICKS
		max_hold = maxi(max_hold, hold)
		if kind == "secure_objectives":
			if _count_unreached_objectives(world) > 0:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
		elif kind == "eliminate_threats":
			if enemies_alive > 0:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
		elif kind == "extract_hostages":
			if hostages_total > 0 and hostages_extracted < hostages_total:
				return {"status": &"ongoing", "reason": &"", "hold_ticks": 0, "grace_ticks": 0}
	return {"status": &"victory", "reason": &"rules_satisfied", "hold_ticks": max_hold, "grace_ticks": 0}


static func _count_unreached_objectives(world: SimWorld) -> int:
	var left := 0
	for fl in range(world.floor_maps.size()):
		var fm: GreyboxMap = world.floor_maps[fl]
		for obj in fm.objectives:
			var cell := CpuCommander._cell_from_entry(obj)
			if fm.in_bounds(cell) and not world._has_ops_at_floor(cell, fl):
				left += 1
	return left


func to_dict() -> Dictionary:
	return {
		"status": String(status),
		"reason": String(reason),
		"win_hold_counter": win_hold_counter,
		"defeat_grace_counter": defeat_grace_counter,
		"resolved_tick": resolved_tick,
	}


static func from_dict(d: Dictionary) -> VictoryConditions:
	var v := VictoryConditions.new()
	v.status = StringName(String(d.get("status", "ongoing")))
	v.reason = StringName(String(d.get("reason", "")))
	v.win_hold_counter = int(d.get("win_hold_counter", 0))
	v.defeat_grace_counter = int(d.get("defeat_grace_counter", 0))
	v.resolved_tick = int(d.get("resolved_tick", -1))
	return v
```

---

## 3. Step A2 — Create `C:/TacPlan Shooter/scripts/sim/morale_engine.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MoraleEngine
extends RefCounted


enum RoeMode { RECON = 0, INFILTRATE = 1, ASSAULT = 2 }
enum BreakOutcome { HOLD = 0, RETREAT = 1, SURRENDER = 2 }

const MAX_STRESS := 100
const GUNSHOT_STRESS_TICKS := 300
const CALM_SLOW_TICKS := 1800
const CALM_FAST_TICKS := 300
const ENEMY_BREAK_SPLIT_DELTA := 25


static func compute_operative_stress(
	is_wounded: bool,
	squad_kia: int,
	living_teammates: int,
	leadership_stat: int,
	baseline: int = 0
) -> int:
	var total := baseline
	if is_wounded:
		total += 10
	total += maxi(0, squad_kia) * 5
	if living_teammates > 0:
		total -= 10
	total -= int(round(float(clampi(leadership_stat, 0, 100)) * 0.25))
	return clampi(total, 0, MAX_STRESS)


static func calm_down_interval_ticks(self_control_stat: int) -> int:
	var t := clampf(float(self_control_stat) / 100.0, 0.0, 1.0)
	return int(round(lerpf(float(CALM_SLOW_TICKS), float(CALM_FAST_TICKS), t)))


static func should_operative_engage(roe_mode: int, enemy_alert: int, under_fire: bool) -> bool:
	if roe_mode == int(RoeMode.RECON):
		return under_fire
	if roe_mode == int(RoeMode.INFILTRATE):
		return under_fire or enemy_alert >= int(ThreatBlackboard.Alert.ALERTED)
	return true


static func roe_speed_multiplier(roe_mode: int) -> float:
	if roe_mode == int(RoeMode.RECON):
		return 0.90
	if roe_mode == int(RoeMode.INFILTRATE):
		return 1.0
	return 1.05


static func compute_enemy_stress(
	is_wounded: bool,
	allies_kia: int,
	visible_ops: int,
	has_nearby_ally: bool,
	out_of_ammo: bool,
	flanked_hit: bool
) -> int:
	var total := 0
	if is_wounded:
		total += 10
	total += maxi(0, allies_kia) * 15
	total += maxi(0, visible_ops) * 10
	if has_nearby_ally:
		total -= 10
	if out_of_ammo:
		total += 30
	if flanked_hit:
		total += 10
	return clampi(total, 0, MAX_STRESS)


static func resolve_enemy_break(stress: int, morale: int, suppression: int) -> int:
	if suppression >= 80 and morale <= 20:
		return int(BreakOutcome.SURRENDER)
	var delta := stress - morale
	if delta <= 0:
		return int(BreakOutcome.HOLD)
	if delta <= ENEMY_BREAK_SPLIT_DELTA:
		return int(BreakOutcome.RETREAT)
	return int(BreakOutcome.SURRENDER)


static func compute_hostage_stress(
	gunshot_ticks_left: int,
	is_wounded: bool,
	visible_captors: int,
	visible_ops: int,
	is_escorted: bool
) -> int:
	var total := 0
	if gunshot_ticks_left > 0:
		total += 20
	if is_wounded:
		total += 10
	total += maxi(0, visible_captors) * 10
	total -= maxi(0, visible_ops) * 15
	if is_escorted:
		total -= 30
	return clampi(total, 0, MAX_STRESS)
```

---

## 4. Step A3 — Create `C:/TacPlan Shooter/scripts/sim/acoustic_portal_graph.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AcousticPortalGraph
extends RefCounted


const MAX_PORTAL_DEPTH := 4
const OPEN_DOOR_GAIN := 0.85
const CLOSED_DOOR_GAIN := 0.45
const GRENADE_STEPBACK_TICKS := 45
const THINK_TICKS_COMBAT_LOS := 3
const THINK_TICKS_ALERT := 6
const THINK_TICKS_IDLE := 30


static func ai_think_interval_ticks(alert_state: int, in_los: bool) -> int:
	if alert_state >= int(ThreatBlackboard.Alert.COMBAT) and in_los:
		return THINK_TICKS_COMBAT_LOS
	if alert_state >= int(ThreatBlackboard.Alert.ALERTED):
		return THINK_TICKS_ALERT
	return THINK_TICKS_IDLE


static func directional_movement_noise_mult(move_vec: Vector2, facing_deg: float) -> float:
	if move_vec.length_squared() <= 0.0001:
		return 1.0
	var dir := move_vec.normalized()
	var fwd := Vector2(cos(deg_to_rad(facing_deg)), sin(deg_to_rad(facing_deg)))
	var d := dir.dot(fwd)
	if d >= 0.35:
		return 1.0
	if d <= -0.35:
		return 1.25
	return 1.15


static func attenuated_radius(
	map: GreyboxMap,
	source_cell: Vector2i,
	listener_cell: Vector2i,
	base_radius: float
) -> Dictionary:
	var empty := {"reachable": false, "hops": MAX_PORTAL_DEPTH + 1, "closed_doors": 0, "effective_radius": 0.0}
	if map == null or not map.in_bounds(source_cell) or not map.in_bounds(listener_cell):
		return empty
	var best_gain := {}
	var best_closed := {}
	var queue: Array[Vector2i] = [source_cell]
	best_gain[source_cell] = 1.0
	best_closed[source_cell] = 0
	var max_cells := clampi(int(ceilf(base_radius * 2.5)), 4, 48)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == listener_cell:
			var g := float(best_gain[cur])
			var c_count := int(best_closed[cur])
			return {
				"reachable": true,
				"hops": c_count,
				"closed_doors": c_count,
				"effective_radius": base_radius * g,
			}
		var cur_doors := int(best_closed[cur])
		var cur_g := float(best_gain[cur])
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not map.in_bounds(nxt):
				continue
			if Vector2(nxt - source_cell).length() > float(max_cells):
				continue
			var is_door := map.door_cells.has(nxt)
			if not is_door and map.is_solid(nxt):
				continue
			var next_doors := cur_doors
			var next_g := cur_g
			if is_door:
				var closed := not bool(map.door_open.get(nxt, false))
				if closed:
					next_doors += 1
					next_g *= CLOSED_DOOR_GAIN
				else:
					next_g *= OPEN_DOOR_GAIN
			if next_doors > MAX_PORTAL_DEPTH:
				continue
			if not best_gain.has(nxt) or next_g > float(best_gain[nxt]):
				best_gain[nxt] = next_g
				best_closed[nxt] = next_doors
				queue.append(nxt)
	return empty
```

---

## 5. Step A4 — Edit Existing Simulation & Meta Files

### 5.1 Edit `C:/TacPlan Shooter/scripts/sim/sim_operative.gd`

**Target:**
```gdscript
var health: StringName = &"healthy"
var mode_name: StringName = &""
var heartbeat_radius: int = 0
var faction_id: int = 0
var owner_peer_id: int = -1
```

**Replacement:**
```gdscript
var health: StringName = &"healthy"
var mode_name: StringName = &""
var heartbeat_radius: int = 0
var faction_id: int = 0
var owner_peer_id: int = -1
var stress: int = 0
var stress_calm_cd: int = 0
var move_roe: int = 2
var escort_roe: int = 1
var escorting_hostage: bool = false


func active_roe() -> int:
	return escort_roe if escorting_hostage else move_roe
```

**Target (`to_dict` tail):**
```gdscript
		"faction_id": faction_id,
		"owner_peer_id": owner_peer_id,
		"queue": queue.to_dict() if queue != null else {},
	}
```

**Replacement:**
```gdscript
		"faction_id": faction_id,
		"owner_peer_id": owner_peer_id,
		"stress": stress,
		"stress_calm_cd": stress_calm_cd,
		"move_roe": move_roe,
		"escort_roe": escort_roe,
		"escorting_hostage": escorting_hostage,
		"queue": queue.to_dict() if queue != null else {},
	}
```

**Target (`from_dict` tail):**
```gdscript
	o.faction_id = int(d.get("faction_id", 0))
	o.owner_peer_id = int(d.get("owner_peer_id", -1))
	o.queue = CommandQueue.from_dict(d.get("queue", {}))
	return o
```

**Replacement:**
```gdscript
	o.faction_id = int(d.get("faction_id", 0))
	o.owner_peer_id = int(d.get("owner_peer_id", -1))
	o.stress = int(d.get("stress", 0))
	o.stress_calm_cd = int(d.get("stress_calm_cd", 0))
	o.move_roe = int(d.get("move_roe", 2))
	o.escort_roe = int(d.get("escort_roe", 1))
	o.escorting_hostage = bool(d.get("escorting_hostage", false))
	o.queue = CommandQueue.from_dict(d.get("queue", {}))
	return o
```

### 5.2 Edit `C:/TacPlan Shooter/scripts/sim/ai/enemy_ai.gd`

**Target:**
```gdscript
var state := int(State.IDLE_GUARD)
var suppression := 0
var morale := 50
```

**Replacement:**
```gdscript
var state := int(State.IDLE_GUARD)
var suppression := 0
var morale := 50
var stress: int = 0
var stepback_ticks: int = 0
var flanked_hit: bool = false
```

**Target (`to_dict` header):**
```gdscript
	return {
		"state": state,
		"suppression": suppression,
		"morale": morale,
```

**Replacement:**
```gdscript
	return {
		"state": state,
		"suppression": suppression,
		"morale": morale,
		"stress": stress,
		"stepback_ticks": stepback_ticks,
		"flanked_hit": flanked_hit,
```

**Target (`from_dict` header):**
```gdscript
	e.state = int(d.get("state", int(State.IDLE_GUARD)))
	e.suppression = int(d.get("suppression", 0))
	e.morale = int(d.get("morale", 50))
```

**Replacement:**
```gdscript
	e.state = int(d.get("state", int(State.IDLE_GUARD)))
	e.suppression = int(d.get("suppression", 0))
	e.morale = int(d.get("morale", 50))
	e.stress = int(d.get("stress", 0))
	e.stepback_ticks = int(d.get("stepback_ticks", 0))
	e.flanked_hit = bool(d.get("flanked_hit", false))
```

### 5.3 Edit `C:/TacPlan Shooter/scripts/sim/greybox_map.gd`

**Target:**
```gdscript
var jammer_nodes := []
var stair_links := []
var floor_slices := []
```

**Replacement:**
```gdscript
var jammer_nodes := []
var stair_links := []
var floor_slices := []
var victory_rules := []
var defeat_rules := []
```

**Target (`to_slice_dict` tail):**
```gdscript
		"jammer_nodes": jammer_nodes.duplicate(true),
		"stair_links": stair_links.duplicate(true),
	}
```

**Replacement:**
```gdscript
		"jammer_nodes": jammer_nodes.duplicate(true),
		"stair_links": stair_links.duplicate(true),
		"victory_rules": victory_rules.duplicate(true),
		"defeat_rules": defeat_rules.duplicate(true),
	}
```

**Target (`from_dict` tail):**
```gdscript
	m.stair_links = (d.get("stair_links", []) as Array).duplicate(true)
	m.floor_slices = (d.get("floor_slices", []) as Array).duplicate(true)
	return m
```

**Replacement:**
```gdscript
	m.stair_links = (d.get("stair_links", []) as Array).duplicate(true)
	m.floor_slices = (d.get("floor_slices", []) as Array).duplicate(true)
	m.victory_rules = (d.get("victory_rules", []) as Array).duplicate(true)
	m.defeat_rules = (d.get("defeat_rules", []) as Array).duplicate(true)
	return m
```

### 5.4 Edit `C:/TacPlan Shooter/scripts/sim/sim_world.gd`

**Target (fields):**
```gdscript
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
```

**Replacement:**
```gdscript
var door_system := DoorSystem.new()
var ballistics := BallisticsSuppression.new()
var victory := VictoryConditions.new()
```

**Target (`setup` end):**
```gdscript
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
```

**Replacement:**
```gdscript
	combat = CombatSystem.new()
	door_system = DoorSystem.new()
	ballistics = BallisticsSuppression.new()
	victory = VictoryConditions.new()
```

**Target (`step` end):**
```gdscript
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
```

**Replacement:**
```gdscript
	for o in operatives:
		_step_operative(o)
	combat.resolve(self)
	victory.step(self)
```

**Target (`snapshot_data` tail):**
```gdscript
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
	}
```

**Replacement:**
```gdscript
		"fatal_funnels": fatal_funnel_history.duplicate(true),
		"funnel_visited": _funnel_visited_arr(),
		"victory": victory.to_dict(),
	}
```

**Target (`restore_from_data` tail):**
```gdscript
	ballistics = BallisticsSuppression.new()
	ballistics.suppression = _pairs_to_int_dict(d.get("suppression", []))
```

**Replacement:**
```gdscript
	ballistics = BallisticsSuppression.new()
	ballistics.suppression = _pairs_to_int_dict(d.get("suppression", []))
	victory = VictoryConditions.from_dict(d.get("victory", {}))
```

### 5.5 Edit `C:/TacPlan Shooter/scripts/meta/mission_grading.gd`

**Target:**
```gdscript
	return {"rp": rp, "xp": rp}
```

**Replacement:**
```gdscript
	return {"rp": rp, "xp": rp}


static func grade_detailed(
	objectives_done: bool,
	ops_kia: int,
	hostages_kia: int,
	unspotted: bool,
	elapsed_ticks: int,
	par_ticks: int
) -> Dictionary:
	if not objectives_done:
		return {"grade": "F", "score": 0, "rp_bonus": 0}
	var score := 60
	if ops_kia == 0:
		score += 20
	else:
		score -= mini(40, ops_kia * 15)
	if hostages_kia == 0:
		score += 10
	else:
		score -= mini(40, hostages_kia * 20)
	if unspotted:
		score += 5
	if par_ticks > 0 and elapsed_ticks <= par_ticks:
		score += 5
	score = clampi(score, 0, 100)
	var letter := "C"
	if score >= 95 and ops_kia == 0 and hostages_kia == 0:
		letter = "S"
	elif score >= 80:
		letter = "A"
	elif score >= 65:
		letter = "B"
	var rp_bonus := 50 + int(score / 2)
	return {"grade": letter, "score": score, "rp_bonus": rp_bonus}
```

---

## 6. Step A5 — Create `C:/TacPlan Shooter/tests/rea_wave2_phase_a_harness.gd`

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
	print("[W2_PHASE_A] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_victory_hold_and_grace()
	_test_morale_and_roe()
	_test_acoustic_portals_and_cadence()
	_test_grading_and_snapshot_determinism()
	print("[W2_PHASE_A] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_victory_hold_and_grace() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [2, 2], "floor": 0}]
	m.victory_rules = [{"kind": "secure_objectives", "use_hold_timer": true}]
	m.defeat_rules = [{"kind": "squad_wiped", "grace_ticks": 5}]
	var w := SimWorld.new()
	w.setup(m, 101)
	var empty_cmds: Array[AgentCommand] = []
	w.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
	for _i in range(179):
		w.step()
	_check(w.victory.status == &"ongoing", "victory holds before 180 ticks")
	w.step()
	_check(w.victory.status == &"victory", "victory seals at tick 180 hold")

	var w2 := SimWorld.new()
	w2.setup(m, 102)
	var op := w2.add_operative(0, Vector2i(2, 2), empty_cmds, 0)
	op.hp = 0
	op.health = &"kia"
	for _j in range(4):
		w2.step()
	_check(w2.victory.status == &"ongoing", "defeat respects grace period before expiry")
	w2.step()
	_check(w2.victory.status == &"defeat", "defeat completes after grace period")


func _test_morale_and_roe() -> void:
	var op_stress := MoraleEngine.compute_operative_stress(true, 2, 3, 80, 10)
	_check(op_stress == 0, "operative leadership and squad presence stabilize stress")
	var calm_lo := MoraleEngine.calm_down_interval_ticks(0)
	var calm_hi := MoraleEngine.calm_down_interval_ticks(100)
	_check(calm_lo == 1800 and calm_hi == 300, "self-control scales calm-down 30s to 5s")
	_check(not MoraleEngine.should_operative_engage(int(MoraleEngine.RoeMode.RECON), int(ThreatBlackboard.Alert.ALERTED), false), "recon holds fire when not shot at")
	_check(MoraleEngine.should_operative_engage(int(MoraleEngine.RoeMode.INFILTRATE), int(ThreatBlackboard.Alert.ALERTED), false), "infiltrate engages alerted threat")
	_check(MoraleEngine.resolve_enemy_break(70, 50, 0) == int(MoraleEngine.BreakOutcome.RETREAT), "enemy break delta <= 25 retreats")
	_check(MoraleEngine.resolve_enemy_break(80, 50, 0) == int(MoraleEngine.BreakOutcome.SURRENDER), "enemy break delta > 25 surrenders")
	var hs := MoraleEngine.compute_hostage_stress(MoraleEngine.GUNSHOT_STRESS_TICKS, false, 1, 0, false)
	var hs_escorted := MoraleEngine.compute_hostage_stress(0, false, 0, 2, true)
	_check(hs == 30 and hs_escorted == 0, "hostage stress spikes on gunshots and clears under escort")


func _test_acoustic_portals_and_cadence() -> void:
	var m := GreyboxMap.build_default()
	var through_closed := AcousticPortalGraph.attenuated_radius(m, Vector2i(6, 6), Vector2i(10, 6), 10.0)
	_check(bool(through_closed["reachable"]) and int(through_closed["closed_doors"]) == 1, "portal traversal counts closed door")
	_check(float(through_closed["effective_radius"]) < 5.0, "closed door attenuates radius below half")
	m.open_door(Vector2i(8, 6))
	var through_open := AcousticPortalGraph.attenuated_radius(m, Vector2i(6, 6), Vector2i(10, 6), 10.0)
	_check(float(through_open["effective_radius"]) > float(through_closed["effective_radius"]), "opened door passes stronger sound than closed")
	_check(AcousticPortalGraph.directional_movement_noise_mult(Vector2(-1, 0), 0.0) > AcousticPortalGraph.directional_movement_noise_mult(Vector2(1, 0), 0.0), "backpedal noisier than forward")
	_check(AcousticPortalGraph.ai_think_interval_ticks(int(ThreatBlackboard.Alert.COMBAT), true) == 3, "combat LOS cadence 3 ticks")
	_check(AcousticPortalGraph.ai_think_interval_ticks(int(ThreatBlackboard.Alert.UNAWARE), false) == 30, "unaware cadence 30 ticks")


func _test_grading_and_snapshot_determinism() -> void:
	var g := MissionGrading.grade_detailed(true, 0, 0, true, 120, 180)
	_check(String(g["grade"]) == "S" and int(g["score"]) == 100, "detailed S grade reaches 100")
	var gf := MissionGrading.grade_detailed(false, 0, 0, true, 120, 180)
	_check(String(gf["grade"]) == "F", "incomplete objective gets grade F")
	var m := GreyboxMap.build_default()
	m.victory_rules = [{"kind": "secure_objectives", "use_hold_timer": true}]
	var w1 := SimWorld.new()
	w1.setup(m, 777)
	var cmds: Array[AgentCommand] = []
	var op1 := w1.add_operative(0, Vector2i(2, 6), cmds, 0)
	op1.stress = 12
	op1.move_roe = int(MoraleEngine.RoeMode.INFILTRATE)
	for _k in range(10):
		w1.step()
	var snap := w1.snapshot_data()
	var w2 := SimWorld.new()
	w2.setup(m, 1)
	w2.restore_from_data(snap)
	_check(w1.state_hash() == w2.state_hash(), "wave 2 phase a snapshot hash parity")
```

---

## 7. Step A6 — CI & Checkpoint Wiring

1. Append to `.github/workflows/headless-ci.yml`:
```yaml
      - name: Wave 2 Phase A harness
        if: ${{ !cancelled() }}
        run: |
          timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/rea_wave2_phase_a_harness.gd 2>&1 | tee w2_phase_a.log || true
          bash tools/ci_gate.sh w2_phase_a.log "[W2_PHASE_A] RESULT PASS failures=0"
```
2. Add `CP-105` row to `blueprints/CHECKPOINTS.md` and run the full Section 5 verification battery from `MASTER-PLAN-REA-WAVE2.md` before marking `CP-105` PASSED.
