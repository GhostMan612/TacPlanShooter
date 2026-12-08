# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name CombatSystem
extends RefCounted


const ENGAGE_RANGE_CELLS := 10.0
const ENGAGE_HALF_ANGLE_DEG := 60.0
const FRIENDLY_REACTION_TICKS := 12
const FIRE_INTERVAL_TICKS := 12
const SUPPRESS_TICKS := 45
const ENEMY_MORALE_HIT := 30
const HIT_DAMAGE_SCALE := 10
const WOUNDED_HP := 50
const SUPPRESSED_ACCURACY_PENALTY := 0.25
const RANGE_ACCURACY_PENALTY := 0.03
const MIN_ACCURACY := 0.05
const MAX_ACCURACY := 0.95
const LOS_EPS := 0.000001
const FRIENDLY_CALIBER := &"5.56"
# Flood-fill explosion (REA wave 2, item 9 — OpenApoc §D3, IDEAS-ONLY,
# GPL-3.0; fresh reimplementation from the behavioral description, never
# upstream code). An explosion is a frontier that expands one step per
# tick: power depletes by DEPLETION per step, so the depletion rate IS the
# radius. Damage is dealt when the frontier first visits a cell, falling
# with distance — never a flat radial blast, never a raycast.
const EXPLOSION_MAX_ACTIVE := 8
const FRAG_EXPLOSION_POWER := 105
const FRAG_EXPLOSION_DEPLETION := 40
const EXPLOSION_FALL_DAMAGE := 20
const EXPLOSION_PART_HP := {
	&"drywall": 20,
	&"concrete": 60,
	&"default": 30,
}
const ENEMY_CALIBERS := {
	&"patrol_sentry": &"9mm",
	&"room_anchor": &"5.56",
	&"tactical_flanker": &"5.56",
	&"heavy_gunner": &"7.62",
	&"tech_jammer": &"9mm",
	&"hostage_guard": &"9mm",
}
const ARMOR_KEYS := {
	&"light": &"light_iia",
	&"medium": &"medium_ii",
	&"heavy": &"heavy_iii_iv",
	&"shield": &"shield",
}
const MODE_CLEAR := &"clear"
const MODE_ENGAGE := &"engage"
const MODE_ADVANCE := &"advance"
const MODE_ESCORT := &"escort"
const MODES: Array[StringName] = [&"clear", &"engage", &"advance", &"escort"]
const STANCE_ACCURACY := {
	&"cautious": 0.75,
	&"normal": 0.6,
	&"blitz": 0.4,
}


var fire_cooldowns := {}
var sight := {}
var calibers := {}
var reactions := {}
var explosions: Array[Dictionary] = []


static func armor_key(armor_class: StringName) -> StringName:
	return StringName(ARMOR_KEYS.get(armor_class, armor_class))


static func hit_damage(caliber: StringName, armor_class: StringName) -> int:
	return BallisticsSuppression.new().damage_for(caliber, armor_key(armor_class)) * HIT_DAMAGE_SCALE


static func angle_to(from: Vector2, to: Vector2) -> float:
	return rad_to_deg((to - from).angle())


static func angle_diff(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0


static func accuracy(stance: StringName, distance: float, suppressed: bool) -> float:
	var acc := float(STANCE_ACCURACY.get(stance, 0.6)) - RANGE_ACCURACY_PENALTY * distance
	if suppressed:
		acc -= SUPPRESSED_ACCURACY_PENALTY
	return clampf(acc, MIN_ACCURACY, MAX_ACCURACY)


static func line_clear(a: Vector2, b: Vector2, segs: Array) -> bool:
	var d := b - a
	for s in segs:
		var t := Visibility._ray_hit_t(a, d, s[0], s[1])
		if t > LOS_EPS and t < 1.0 - LOS_EPS:
			return false
	return true


static func mode_of(o: SimOperative) -> StringName:
	if o.mode_name == &"":
		return MODE_ENGAGE
	return o.mode_name


func holds_position(o: SimOperative) -> bool:
	var m := mode_of(o)
	return (m == MODE_ENGAGE or m == MODE_CLEAR) and sight.has(o.id)


func register_enemy(id: int, archetype: StringName) -> void:
	calibers[id] = StringName(ENEMY_CALIBERS.get(archetype, &"9mm"))
	reactions[id] = int(AiArchetypes.by_name(archetype)["reaction_ticks"])


func caliber_of(id: int) -> StringName:
	return StringName(calibers.get(id, FRIENDLY_CALIBER))


func reaction_of(id: int) -> int:
	return int(reactions.get(id, FRIENDLY_REACTION_TICKS))


func reaction_for_world(world: SimWorld, id: int) -> int:
	var base: int = reaction_of(id)
	if world != null and world.ai.enemies.has(id):
		var brain: EnemyAi = world.ai.enemies[id]
		var doc_scaled: int = SquadTactics.scaled_reaction_ticks(base, brain.doctrine)
		var diff_mult: float = SimConstants.REACTION_MULTIPLIERS[clampi(world.difficulty, 0, 2)]
		return maxi(2, int(roundf(float(doc_scaled) * diff_mult)))
	return base


func actors(world: SimWorld) -> Array[SimOperative]:
	var out: Array[SimOperative] = []
	for o in world.operatives:
		out.append(o)
	var ids: Array = world.enemy_actors.keys()
	ids.sort()
	for id in ids:
		out.append(world.enemy_actors[id])
	return out


func can_fire(world: SimWorld, o: SimOperative) -> bool:
	if not o.is_alive():
		return false
	if world.ai.enemies.has(o.id):
		var brain: EnemyAi = world.ai.enemies[o.id]
		if brain.is_stunned() or brain.state == int(EnemyAi.State.SURRENDER) or brain.reload_ticks_left > 0 or brain.ammo <= 0:
			return false
	if mode_of(o) == MODE_ESCORT and world.ballistics.suppressed_ticks(o.id) <= 0:
		return false
	return true


func pick_target(shooter: SimOperative, all: Array[SimOperative], world: SimWorld, segs_by_floor: Dictionary) -> SimOperative:
	var best: SimOperative = null
	var best_d := INF
	for t in all:
		if t.faction_id == shooter.faction_id or not t.is_alive() or t.floor_idx != shooter.floor_idx:
			continue
		var d := shooter.pos.distance_to(t.pos)
		if d > ENGAGE_RANGE_CELLS:
			continue
		if mode_of(shooter) != MODE_CLEAR and absf(angle_diff(angle_to(shooter.pos, t.pos), shooter.facing_deg)) > ENGAGE_HALF_ANGLE_DEG:
			continue
		if not segs_by_floor.has(shooter.floor_idx):
			segs_by_floor[shooter.floor_idx] = world.map_on_floor(shooter.floor_idx).get_wall_segments()
		if not line_clear(shooter.pos, t.pos, segs_by_floor[shooter.floor_idx]):
			continue
		if d < best_d or (d == best_d and best != null and t.id < best.id):
			best = t
			best_d = d
	return best


func resolve(world: SimWorld) -> void:
	for id in fire_cooldowns.keys():
		var left := int(fire_cooldowns[id]) - 1
		if left <= 0:
			fire_cooldowns.erase(id)
		else:
			fire_cooldowns[id] = left
	for id in world.ballistics.suppression.keys():
		var s := int(world.ballistics.suppression[id]) - 1
		if s <= 0:
			world.ballistics.suppression.erase(id)
		else:
			world.ballistics.suppression[id] = s
	var all := actors(world)
	var segs_by_floor: Dictionary = {}
	for shooter in all:
		if not can_fire(world, shooter):
			sight.erase(shooter.id)
			continue
		var target := pick_target(shooter, all, world, segs_by_floor)
		if target == null:
			sight.erase(shooter.id)
			continue
		var seen: Dictionary = sight.get(shooter.id, {})
		if seen.is_empty() or int(seen["target"]) != target.id:
			sight[shooter.id] = {"target": target.id, "since": world.tick}
			continue
		if world.tick - int(seen["since"]) < reaction_for_world(world, shooter.id):
			continue
		if fire_cooldowns.has(shooter.id):
			continue
		_fire(world, shooter, target)


func _fire(world: SimWorld, shooter: SimOperative, target: SimOperative) -> void:
	fire_cooldowns[shooter.id] = FIRE_INTERVAL_TICKS
	if world.ai.enemies.has(shooter.id):
		var shooter_brain: EnemyAi = world.ai.enemies[shooter.id]
		shooter_brain.ammo = maxi(shooter_brain.ammo - 1, 0)
	var dist := shooter.pos.distance_to(target.pos)
	if world.ai.enemies.has(shooter.id) or mode_of(shooter) == MODE_CLEAR:
		shooter.facing_deg = angle_to(shooter.pos, target.pos)
	var acc := clampf(accuracy(shooter.stance, dist, world.ballistics.suppressed_ticks(shooter.id) > 0) + shooter.firearms_accuracy_bonus(), MIN_ACCURACY, MAX_ACCURACY)
	var hit := world.rng.randf() < acc
	world.sound_event(GridUtil.cell_of(shooter.pos), &"gunshot_unsuppressed")
	world.ballistics.apply_suppression(target.id, maxi(world.ballistics.suppressed_ticks(target.id), SUPPRESS_TICKS))
	if world.ai.enemies.has(target.id):
		var brain: EnemyAi = world.ai.enemies[target.id]
		brain.suppress_near_miss(SUPPRESS_TICKS)
		target.facing_deg = angle_to(target.pos, shooter.pos)
	var dmg := hit_damage(caliber_of(shooter.id), target.armor_class) if hit else 0
	world.journal.append({"t": world.tick, "ev": &"shot", "op": shooter.id, "target": target.id, "hit": hit, "dmg": dmg})
	if not hit:
		return
	target.hp = maxi(target.hp - dmg, 0)
	if world.ai.enemies.has(target.id):
		var hurt: EnemyAi = world.ai.enemies[target.id]
		hurt.morale = maxi(hurt.morale - ENEMY_MORALE_HIT, 0)
	if target.hp == 0:
		target.health = &"kia"
		target.active_path = PackedVector2Array()
		world.journal.append({"t": world.tick, "ev": &"kia", "op": target.id, "by": shooter.id})
	elif target.hp <= WOUNDED_HP:
		target.health = &"wounded"


# Flood-fill explosion (REA wave 2, item 9 — OpenApoc §D3, IDEAS-ONLY).
# The explosion lives as one Dictionary per active blast:
#   ox/oy/floor: origin cell + floor. power/depletion: initial power and
#   the per-step depletion (depletion IS the radius). safe_op: the
#   thrower, excluded from blast damage (TacPlan's pre-existing FRAG
#   friendly-fire guard). frontier: Array of [x, y, power] cells the blast
#   stands on this tick. visited: Dictionary Vector2i -> power at visit
#   (a cell is damaged at most once per explosion). visited_count /
#   parts_destroyed / units_hit: journal counters.
# Determinism: no RNG anywhere; frontier order is insertion order with
# GridPathfinder.ORTHO neighbours, so two runs with the same seed produce
# the same frontier, the same damage and the same journal.
func start_explosion(world: SimWorld, origin: Vector2i, floor_idx: int, power: int, depletion: int, safe_op_id: int = -1) -> int:
	if explosions.size() >= EXPLOSION_MAX_ACTIVE:
		return -1
	var fmap := world.map_on_floor(floor_idx)
	if fmap == null or not fmap.in_bounds(origin) or fmap.is_solid(origin):
		return -1
	var p := maxi(power, 1)
	var ex := {
		"ox": origin.x,
		"oy": origin.y,
		"floor": floor_idx,
		"power": p,
		"depletion": maxi(depletion, 1),
		"safe_op": safe_op_id,
		"frontier": [[origin.x, origin.y, p]],
		"visited": {origin: p},
		"visited_count": 0,
		"parts_destroyed": 0,
		"units_hit": 0,
	}
	explosions.append(ex)
	world.journal.append({"t": world.tick, "ev": &"explosion_started", "cx": origin.x, "cy": origin.y, "floor": floor_idx, "power": p, "depletion": maxi(depletion, 1)})
	return explosions.size() - 1


func tick_explosions(world: SimWorld) -> void:
	var keep: Array[Dictionary] = []
	for ex in explosions:
		if _tick_explosion(world, ex):
			keep.append(ex)
	explosions = keep


func _tick_explosion(world: SimWorld, ex: Dictionary) -> bool:
	var fmap: GreyboxMap = world.map_on_floor(int(ex["floor"]))
	var frontier: Array = ex["frontier"]
	var visited: Dictionary = ex["visited"]
	var depletion: int = int(ex["depletion"])
	var next_frontier: Array = []
	for fcell in frontier:
		var cell := Vector2i(int(fcell[0]), int(fcell[1]))
		var cell_power: int = int(fcell[2])
		# Damage the cell the frontier stands on (the origin on tick 1).
		_damage_explosion_cell(world, ex, cell, cell_power)
		for d in GridPathfinder.ORTHO:
			var nb := cell + d
			if not fmap.in_bounds(nb) or visited.has(nb):
				continue
			var nb_power := cell_power - depletion
			if nb_power <= 0:
				continue
			visited[nb] = nb_power
			if fmap.is_solid(nb):
				# A solid part takes the blast; the flood only pours
				# through once the part is destroyed — the explosion is
				# intrinsically chained through breached walls.
				if world.damage_map_part(nb, int(ex["floor"]), nb_power):
					ex["parts_destroyed"] = int(ex["parts_destroyed"]) + 1
					next_frontier.append([nb.x, nb.y, nb_power])
			else:
				next_frontier.append([nb.x, nb.y, nb_power])
	ex["frontier"] = next_frontier
	if next_frontier.is_empty():
		world.journal.append({"t": world.tick, "ev": &"explosion_ended", "cx": int(ex["ox"]), "cy": int(ex["oy"]), "floor": int(ex["floor"]), "visited": int(ex["visited_count"]), "parts": int(ex["parts_destroyed"]), "units_hit": int(ex["units_hit"])})
		return false
	return true


func _damage_explosion_cell(world: SimWorld, ex: Dictionary, cell: Vector2i, power: int) -> void:
	var floor_idx: int = int(ex["floor"])
	ex["visited_count"] = int(ex["visited_count"]) + 1
	world.overlay_set(&"damage", cell, 255)
	var fmap := world.map_on_floor(floor_idx)
	if fmap.is_solid(cell):
		return
	# Ground swaps to a destroyed-ground tile, never deleted: the cell
	# stays walkable; only its rendered state changes.
	world.mark_ground_destroyed(cell, floor_idx)
	for op in actors(world):
		if op.id == int(ex["safe_op"]) or not op.is_alive() or op.floor_idx != floor_idx:
			continue
		if GridUtil.cell_of(op.pos) != cell:
			continue
		_apply_explosion_hit(world, ex, op, power)
	for h in world.hostages:
		if not h.is_alive() or h.floor_idx != floor_idx:
			continue
		if GridUtil.cell_of(h.pos) != cell:
			continue
		h.hp = maxi(h.hp - power, 0)
		h.duck_ticks = maxi(h.duck_ticks, 90)
		ex["units_hit"] = int(ex["units_hit"]) + 1
		world.journal.append({"t": world.tick, "ev": &"explosion_hit", "hostage": h.id, "cx": cell.x, "cy": cell.y, "dmg": power, "hp": h.hp})
		if h.hp == 0:
			h.state = int(SimHostage.State.KIA)
			world.journal.append({"t": world.tick, "ev": &"hostage_kia", "hostage": h.id, "by": int(ex["safe_op"])})


func _apply_explosion_hit(world: SimWorld, ex: Dictionary, op: SimOperative, power: int) -> void:
	op.hp = maxi(op.hp - power, 0)
	ex["units_hit"] = int(ex["units_hit"]) + 1
	var cell := GridUtil.cell_of(op.pos)
	world.journal.append({"t": world.tick, "ev": &"explosion_hit", "op": op.id, "cx": cell.x, "cy": cell.y, "dmg": power, "hp": op.hp})
	if op.hp == 0:
		op.health = &"kia"
		op.active_path = PackedVector2Array()
		world.journal.append({"t": world.tick, "ev": &"kia", "op": op.id, "by": int(ex["safe_op"])})
	elif op.hp <= WOUNDED_HP:
		op.health = &"wounded"


func _explosions_arr() -> Array:
	var out: Array = []
	for ex in explosions:
		var frows: Array = []
		for f in (ex["frontier"] as Array):
			frows.append([int(f[0]), int(f[1]), int(f[2])])
		var vrows: Array = []
		var vkeys: Array = (ex["visited"] as Dictionary).keys()
		vkeys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		for k in vkeys:
			vrows.append([int(k.x), int(k.y), int((ex["visited"] as Dictionary)[k])])
		out.append({
			"ox": int(ex["ox"]),
			"oy": int(ex["oy"]),
			"floor": int(ex["floor"]),
			"power": int(ex["power"]),
			"depletion": int(ex["depletion"]),
			"safe_op": int(ex["safe_op"]),
			"frontier": frows,
			"visited": vrows,
			"visited_count": int(ex["visited_count"]),
			"parts_destroyed": int(ex["parts_destroyed"]),
			"units_hit": int(ex["units_hit"]),
		})
	return out


func to_dict() -> Dictionary:
	var sight_rows: Array = []
	var ids: Array = sight.keys()
	ids.sort()
	for id in ids:
		var s: Dictionary = sight[id]
		sight_rows.append([int(id), int(s["target"]), int(s["since"])])
	var cal_rows: Array = []
	var cal_ids: Array = calibers.keys()
	cal_ids.sort()
	for id in cal_ids:
		cal_rows.append([int(id), String(calibers[id]), int(reactions.get(id, FRIENDLY_REACTION_TICKS))])
	var cd_rows: Array = []
	var cd_ids: Array = fire_cooldowns.keys()
	cd_ids.sort()
	for id in cd_ids:
		cd_rows.append([int(id), int(fire_cooldowns[id])])
	return {"sight": sight_rows, "calibers": cal_rows, "cooldowns": cd_rows, "explosions": _explosions_arr()}


static func from_dict(d: Dictionary) -> CombatSystem:
	var c := CombatSystem.new()
	for row in d.get("sight", []):
		c.sight[int(row[0])] = {"target": int(row[1]), "since": int(row[2])}
	for row in d.get("calibers", []):
		c.calibers[int(row[0])] = StringName(String(row[1]))
		c.reactions[int(row[0])] = int(row[2])
	for row in d.get("cooldowns", []):
		c.fire_cooldowns[int(row[0])] = int(row[1])
	for erow in d.get("explosions", []):
		var ex := {
			"ox": int(erow.get("ox", 0)),
			"oy": int(erow.get("oy", 0)),
			"floor": int(erow.get("floor", 0)),
			"power": int(erow.get("power", 1)),
			"depletion": int(erow.get("depletion", 1)),
			"safe_op": int(erow.get("safe_op", -1)),
			"frontier": [],
			"visited": {},
			"visited_count": int(erow.get("visited_count", 0)),
			"parts_destroyed": int(erow.get("parts_destroyed", 0)),
			"units_hit": int(erow.get("units_hit", 0)),
		}
		for f in erow.get("frontier", []):
			(ex["frontier"] as Array).append([int(f[0]), int(f[1]), int(f[2])])
		for v in erow.get("visited", []):
			(ex["visited"] as Dictionary)[Vector2i(int(v[0]), int(v[1]))] = int(v[2])
		c.explosions.append(ex)
	return c
