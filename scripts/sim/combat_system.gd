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
const SUPPRESS_BEATEN_ZONE_CELLS := 2.0
const ENEMY_MORALE_HIT := 30
const HIT_DAMAGE_SCALE := 10
const WOUNDED_HP := 50
const SUPPRESSED_ACCURACY_PENALTY := 0.25
const RANGE_ACCURACY_PENALTY := 0.03
const MIN_ACCURACY := 0.05
const MAX_ACCURACY := 0.95
const LOS_EPS := 0.000001
const FRIENDLY_CALIBER := &"5.56"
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
# M12: operative ids that have had a shot fired at them (hit or miss),
# mapped to the tick of the latest such shot. Escorts latch on this: once
# fired upon, an escort may return fire for the rest of the mission.
var fired_upon := {}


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
	if not MODES.has(o.mode_name):
		# m53: an unknown mode string never reaches here through the live
		# entry points (SET_MODE in SimWorld and _append_node in
		# RoutePlanner reject it loudly); this is the safety net for
		# restored/corrupt data, and it keeps the historical fallthrough
		# behaviour (unknown behaved like advance).
		return MODE_ADVANCE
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


# M12 — escort ROE ("return fire only"): an escort holds fire until a shot
# is fired at it. Suppression alone does not authorize fire — the old gate
# (fire only while `suppressed_ticks > 0`) let a single enemy miss switch an
# escort's fire on. The held escort keeps tracking its target (see
# resolve()), so its reaction time is already banked when it is engaged and
# it returns fire from the next tick.
func roe_holds_fire(o: SimOperative) -> bool:
	return mode_of(o) == MODE_ESCORT and not fired_upon.has(o.id)


func can_fire(world: SimWorld, o: SimOperative) -> bool:
	if not o.is_alive():
		return false
	if world.ai.enemies.has(o.id):
		var brain: EnemyAi = world.ai.enemies[o.id]
		if brain.is_stunned() or brain.state == int(EnemyAi.State.SURRENDER) or brain.reload_ticks_left > 0 or brain.ammo <= 0:
			return false
	elif o.reload_ticks_left > 0 or o.ammo <= 0:
		# M15: friendlies have the same ammo/reload gate as hostiles.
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
		if world.smoke_blocks_sight(shooter.pos, t.pos, shooter.floor_idx) or not line_clear(shooter.pos, t.pos, segs_by_floor[shooter.floor_idx]):
			continue
		if d < best_d or (d == best_d and best != null and t.id < best.id):
			best = t
			best_d = d
	return best


# M15: friendly reload cycle, mirroring the enemy one in
# AiCoordinator.step_world / _step_enemy_brain: when the magazine runs low
# a 36-tick reload starts, then the magazine refills. can_fire() blocks
# firing while a reload is running, exactly as for hostiles.
func _tick_friendly_reloads(world: SimWorld) -> void:
	for o in world.operatives:
		if not o.is_alive():
			continue
		if o.reload_ticks_left > 0:
			o.reload_ticks_left -= 1
			if o.reload_ticks_left == 0:
				o.ammo = o.mag_size
		elif o.ammo <= EnemyAi.LOW_AMMO_THRESHOLD:
			o.reload_ticks_left = EnemyAi.RELOAD_DURATION_TICKS


func resolve(world: SimWorld) -> void:
	_tick_friendly_reloads(world)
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
		if roe_holds_fire(shooter):
			# M12: the escort keeps its sight while held (no erase above),
			# so the reaction timer above is already satisfied when it is
			# fired upon and return fire is prompt.
			continue
		if fire_cooldowns.has(shooter.id):
			continue
		_fire(world, shooter, target)


func _fire(world: SimWorld, shooter: SimOperative, target: SimOperative) -> void:
	fire_cooldowns[shooter.id] = FIRE_INTERVAL_TICKS
	if world.ai.enemies.has(shooter.id):
		var shooter_brain: EnemyAi = world.ai.enemies[shooter.id]
		shooter_brain.ammo = maxi(shooter_brain.ammo - 1, 0)
	else:
		# M15: friendly ammunition is spent from the operative's own
		# magazine, not from thin air.
		shooter.ammo = maxi(shooter.ammo - 1, 0)
	var dist := shooter.pos.distance_to(target.pos)
	if world.ai.enemies.has(shooter.id) or mode_of(shooter) == MODE_CLEAR:
		shooter.facing_deg = angle_to(shooter.pos, target.pos)
	elif shooter.field_of_fire_deg < 0:
		# M15: a friendly shooter snaps to its target like a hostile does,
		# unless the player gave it an explicit field-of-fire bearing.
		shooter.facing_deg = angle_to(shooter.pos, target.pos)
	var acc := clampf(accuracy(shooter.stance, dist, world.ballistics.suppressed_ticks(shooter.id) > 0) + shooter.firearms_accuracy_bonus(), MIN_ACCURACY, MAX_ACCURACY)
	var hit := world.rng.next_float() < acc
	world.sound_event(GridUtil.cell_of(shooter.pos), &"gunshot_unsuppressed", shooter.floor_idx)
	world.ballistics.apply_suppression(target.id, maxi(world.ballistics.suppressed_ticks(target.id), SUPPRESS_TICKS))
	if world.ai.enemies.has(target.id):
		var brain: EnemyAi = world.ai.enemies[target.id]
		brain.suppress_near_miss(SUPPRESS_TICKS)
		target.facing_deg = angle_to(target.pos, shooter.pos)
	var dmg := hit_damage(caliber_of(shooter.id), target.armor_class) if hit else 0
	world.journal.append({"t": world.tick, "ev": &"shot", "op": shooter.id, "target": target.id, "hit": hit, "dmg": dmg})
	# M12: being shot at — hit or miss — authorizes an escort to return fire.
	fired_upon[target.id] = world.tick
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


# M13: suppression fire at a last-known position, resolved through _fire
# when a live operative is inside the beaten zone, so ammo, the accuracy
# roll, damage and the journal "shot" entry all happen. With nobody in the
# zone the shot is still real (cooldown, ammo, sound, journal) via
# _fire_blind. Every other operative in the zone is suppressed by the
# beaten-zone fire, as before. Returns false when the shooter cannot fire
# (stunned, surrendered, reloading, out of ammo) so the caller retries.
func suppression_fire(world: SimWorld, shooter: SimOperative, lkp_pos: Vector2, segs: Array) -> bool:
	if not can_fire(world, shooter):
		return false
	var target: SimOperative = null
	var best_d := INF
	for op in world.operatives:
		if not op.is_alive() or op.floor_idx != shooter.floor_idx:
			continue
		var d := op.pos.distance_to(lkp_pos)
		if d <= SUPPRESS_BEATEN_ZONE_CELLS and d < best_d and line_clear(shooter.pos, op.pos, segs):
			target = op
			best_d = d
	if target != null:
		_fire(world, shooter, target)
	else:
		_fire_blind(world, shooter, lkp_pos)
	for op in world.operatives:
		if op == target or not op.is_alive() or op.floor_idx != shooter.floor_idx:
			continue
		# PF-K (P-m12): pure threshold check — compare squared distances.
		if op.pos.distance_squared_to(lkp_pos) <= SUPPRESS_BEATEN_ZONE_CELLS * SUPPRESS_BEATEN_ZONE_CELLS and line_clear(shooter.pos, op.pos, segs):
			world.ballistics.apply_suppression(op.id, SUPPRESS_TICKS)
			# Beaten-zone fire counts as being shot at (M12).
			fired_upon[op.id] = world.tick
	return true


# M13: a shot with no operative target — same discipline as _fire (cooldown,
# ammo, sound, journal) but no accuracy roll and no damage to resolve.
func _fire_blind(world: SimWorld, shooter: SimOperative, pos: Vector2) -> void:
	fire_cooldowns[shooter.id] = FIRE_INTERVAL_TICKS
	if world.ai.enemies.has(shooter.id):
		var shooter_brain: EnemyAi = world.ai.enemies[shooter.id]
		shooter_brain.ammo = maxi(shooter_brain.ammo - 1, 0)
	else:
		shooter.ammo = maxi(shooter.ammo - 1, 0)
	shooter.facing_deg = angle_to(shooter.pos, pos)
	world.sound_event(GridUtil.cell_of(shooter.pos), &"gunshot_unsuppressed", shooter.floor_idx)
	world.journal.append({"t": world.tick, "ev": &"shot", "op": shooter.id, "target": -1, "hit": false, "dmg": 0})


# M13: anti-drone fire. _fire cannot take a SimDrone (it resolves operative
# damage), so this is the drone half of the same shot discipline — cooldown,
# ammo, facing, accuracy roll, sound and journal — with a hit destroying the
# drone and a miss leaving it flying. Returns false when the shooter cannot
# fire or the drone is already gone.
func engage_drone(world: SimWorld, shooter: SimOperative, drone: SimDrone) -> bool:
	if drone == null or drone.destroyed:
		return false
	if world.rules_revision >= 2 and (shooter.floor_idx != 0 or world.smoke_blocks_sight(shooter.pos, drone.pos, 0)):
		return false
	if not can_fire(world, shooter):
		return false
	fire_cooldowns[shooter.id] = FIRE_INTERVAL_TICKS
	if world.ai.enemies.has(shooter.id):
		var shooter_brain: EnemyAi = world.ai.enemies[shooter.id]
		shooter_brain.ammo = maxi(shooter_brain.ammo - 1, 0)
	else:
		shooter.ammo = maxi(shooter.ammo - 1, 0)
	shooter.facing_deg = angle_to(shooter.pos, drone.pos)
	var dist := shooter.pos.distance_to(drone.pos)
	var acc := clampf(accuracy(shooter.stance, dist, world.ballistics.suppressed_ticks(shooter.id) > 0) + shooter.firearms_accuracy_bonus(), MIN_ACCURACY, MAX_ACCURACY)
	var hit := world.rng.next_float() < acc
	world.sound_event(GridUtil.cell_of(shooter.pos), &"gunshot_unsuppressed", shooter.floor_idx)
	world.journal.append({"t": world.tick, "ev": &"shot", "op": shooter.id, "target": -1, "drone": drone.id, "hit": hit, "dmg": 0})
	if hit:
		drone.destroyed = true
		world.journal.append({"t": world.tick, "ev": &"drone_destroyed", "op": shooter.id, "drone": drone.id})
	return true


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
	var fired_rows: Array = []
	var fired_ids: Array = fired_upon.keys()
	fired_ids.sort()
	for id in fired_ids:
		fired_rows.append([int(id), int(fired_upon[id])])
	return {"sight": sight_rows, "calibers": cal_rows, "cooldowns": cd_rows, "fired_upon": fired_rows}


static func from_dict(d: Dictionary) -> CombatSystem:
	var c := CombatSystem.new()
	for row in d.get("sight", []):
		c.sight[int(row[0])] = {"target": int(row[1]), "since": int(row[2])}
	for row in d.get("calibers", []):
		c.calibers[int(row[0])] = StringName(String(row[1]))
		c.reactions[int(row[0])] = int(row[2])
	for row in d.get("cooldowns", []):
		c.fire_cooldowns[int(row[0])] = int(row[1])
	for row in d.get("fired_upon", []):
		c.fired_upon[int(row[0])] = int(row[1])
	return c
