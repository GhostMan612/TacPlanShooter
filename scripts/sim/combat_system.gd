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
# Interrupt duel (JA2-Stracciatella TeamTurns.cc, READ-ONLY idea-level
# reimplementation — no JA2 code is used here, only the behavioral spec
# in tacplan-rea/deep-open-source.md §C1/§C8). When an operative is about
# to fire, enemies who can see them duel on interrupt points; winners
# fire first, smallest duel margin first. TacPlan has no AP economy, so
# the MIN_APS_TO_INTERRUPT = 4 gate maps to "weapon ready with ammo"
# (can_fire); there is no turn handover in this tick sim, so the queue
# orders the winners' reaction shots ahead of the actor's shot and the
# actor fires after them. Movement interrupts are not covered: the only
# discrete "act" in this sim is firing.
const AUTOMATIC_INTERRUPT := 10
const INTERRUPT_MAX_POINTS := 9
const INTERRUPT_LOCKOUT_TICKS := 24
const INTERRUPT_LONG_RANGE_CELLS := 5.0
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
var hidden_interrupts := {}
var interrupted_this_tick := {}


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


static func _can_see(world: SimWorld, watcher: SimOperative, target: SimOperative, segs_by_floor: Dictionary) -> bool:
	var d := watcher.pos.distance_to(target.pos)
	if d > ENGAGE_RANGE_CELLS:
		return false
	if mode_of(watcher) != MODE_CLEAR and absf(angle_diff(angle_to(watcher.pos, target.pos), watcher.facing_deg)) > ENGAGE_HALF_ANGLE_DEG:
		return false
	if not segs_by_floor.has(watcher.floor_idx):
		segs_by_floor[watcher.floor_idx] = world.map_on_floor(watcher.floor_idx).get_wall_segments()
	return line_clear(watcher.pos, target.pos, segs_by_floor[watcher.floor_idx])


# True when no operative of `faction_id` currently has `o` as a sight
# target — the hidden-interrupt analog (JA2 gfHiddenInterrupt): the
# interrupt is real, but the other side has not seen the interrupter yet.
func _is_hidden_from_faction(world: SimWorld, o: SimOperative, faction_id: int) -> bool:
	for other in actors(world):
		if other.faction_id != faction_id or other.id == o.id:
			continue
		var seen: Dictionary = sight.get(other.id, {})
		if not seen.is_empty() and int(seen.get("target", -1)) == o.id:
			return false
	return true


# Duel points, JA2 CalcInterruptDuelPts adapted to TacPlan fields.
# Base is the operative's experience (firearms skill) plus the enemy
# morale modifier; then the spec's additive modifiers: +1 watched
# location (already tracking the actor), +1 opponent seen before,
# -1 shock (suppressed), -distance/10 at range, +1 cautious at long
# range while unseen, -2 running. Uncapped: callers cap at
# INTERRUPT_MAX_POINTS and test AUTOMATIC_INTERRUPT on the raw total.
func _duel_points(world: SimWorld, o: SimOperative, actor: SimOperative, dist: float) -> int:
	var pts := o.interrupt_base_points()
	if world.ai.enemies.has(o.id):
		var brain: EnemyAi = world.ai.enemies[o.id]
		pts += brain.duel_points_modifier()
		if brain.suppression > 0:
			pts -= 1
	elif world.ballistics.suppressed_ticks(o.id) > 0:
		pts -= 1
	var seen: Dictionary = sight.get(o.id, {})
	if not seen.is_empty() and int(seen.get("target", -1)) == actor.id:
		pts += 1
	var actor_seen: Dictionary = sight.get(actor.id, {})
	if not actor_seen.is_empty() and int(actor_seen.get("target", -1)) == o.id:
		pts += 1
	pts -= int(dist) / 10
	if o.stance == &"cautious" and dist > INTERRUPT_LONG_RANGE_CELLS and (actor_seen.is_empty() or int(actor_seen.get("target", -1)) != o.id):
		pts += 1
	if o.stance == &"blitz":
		pts -= 2
	return pts


# Eligibility checklist, JA2 StandardInterruptConditionsMet adapted:
# opposite faction, alive, weapon ready with ammo (the MIN_APS analog —
# TacPlan has no AP economy), not locked out by a recent interrupt, not
# already involved in an interrupt this tick, same floor, and can see
# the actor. Hearing-only interrupts are not modeled: there is no
# noise-propagation path into interrupts in this sim.
func _interrupt_eligible(world: SimWorld, o: SimOperative, actor: SimOperative, segs_by_floor: Dictionary) -> bool:
	if o.faction_id == actor.faction_id:
		return false
	if not o.is_alive() or o.interrupt_lockout_ticks > 0:
		return false
	if interrupted_this_tick.has(o.id):
		return false
	if not can_fire(world, o):
		return false
	if o.floor_idx != actor.floor_idx:
		return false
	return _can_see(world, o, actor, segs_by_floor)


static func _interrupt_before(a: Dictionary, b: Dictionary) -> bool:
	if bool(a["auto"]) != bool(b["auto"]):
		return bool(a["auto"])
	if int(a["margin"]) != int(b["margin"]):
		return int(a["margin"]) < int(b["margin"])
	return int(a["id"]) < int(b["id"])


func _actor_by_id(world: SimWorld, id: int) -> SimOperative:
	for o in actors(world):
		if o.id == id:
			return o
	return null


# Interrupt duel + margin-ordered queue, JA2 InterruptDuel /
# ResolveInterruptsVs / AddToIntList adapted. Every enemy who can see
# `actor` duels them; a raw total of AUTOMATIC_INTERRUPT or more wins
# outright, otherwise the interrupter must beat the actor's points.
# Winners are queued smallest margin first (closest duels interrupt
# first), the actor's own shot stays pending first in line, and each
# winner fires before the actor resumes. Returns false only when the
# actor can no longer act (killed by an interrupt).
func resolve_interrupts(world: SimWorld, actor: SimOperative, segs_by_floor: Dictionary) -> bool:
	if interrupted_this_tick.has(actor.id):
		return actor.is_alive()
	var winners: Array = []
	for other in actors(world):
		if not _interrupt_eligible(world, other, actor, segs_by_floor):
			continue
		var dist := other.pos.distance_to(actor.pos)
		var other_raw := _duel_points(world, other, actor, dist)
		var actor_raw := _duel_points(world, actor, other, dist)
		var other_pts := mini(other_raw, INTERRUPT_MAX_POINTS)
		var actor_pts := mini(actor_raw, INTERRUPT_MAX_POINTS)
		if other_raw >= AUTOMATIC_INTERRUPT or other_pts > actor_pts:
			winners.append({
				"id": other.id,
				"margin": other_pts - actor_pts,
				"auto": other_raw >= AUTOMATIC_INTERRUPT,
				"hidden": _is_hidden_from_faction(world, other, actor.faction_id),
			})
	if winners.is_empty():
		return actor.is_alive()
	var ordered: Array = []
	for w in winners:
		var at := 0
		while at < ordered.size() and _interrupt_before(ordered[at], w):
			at += 1
		ordered.insert(at, w)
	interrupted_this_tick[actor.id] = true
	for w in ordered:
		var interrupter := _actor_by_id(world, int(w["id"]))
		if interrupter == null or not interrupter.is_alive() or not can_fire(world, interrupter):
			continue
		interrupter.interrupt_lockout_ticks = INTERRUPT_LOCKOUT_TICKS
		interrupted_this_tick[interrupter.id] = true
		if bool(w["hidden"]):
			hidden_interrupts[interrupter.id] = {"actor": actor.id, "faction": actor.faction_id, "tick": world.tick}
		world.journal.append({"t": world.tick, "ev": &"interrupt", "op": interrupter.id, "target": actor.id, "margin": int(w["margin"]), "hidden": bool(w["hidden"])})
		_fire(world, interrupter, actor)
		if not actor.is_alive():
			return false
	return actor.is_alive()


# Hidden interrupts are revealed (JA2 DisplayHiddenInterrupt) once any
# operative of the interrupted side gains sight of the interrupter.
func _reveal_hidden_interrupts(world: SimWorld) -> void:
	for id in hidden_interrupts.keys():
		var rec: Dictionary = hidden_interrupts[id]
		var o := _actor_by_id(world, int(id))
		if o == null or not o.is_alive():
			hidden_interrupts.erase(id)
			continue
		if not _is_hidden_from_faction(world, o, int(rec["faction"])):
			world.journal.append({"t": world.tick, "ev": &"interrupt_revealed", "op": int(id)})
			hidden_interrupts.erase(id)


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
	interrupted_this_tick.clear()
	for o in actors(world):
		if o.interrupt_lockout_ticks > 0:
			o.interrupt_lockout_ticks -= 1
	_reveal_hidden_interrupts(world)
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
		if not resolve_interrupts(world, shooter, segs_by_floor):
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
	var hi_rows: Array = []
	var hi_ids: Array = hidden_interrupts.keys()
	hi_ids.sort()
	for id in hi_ids:
		var r: Dictionary = hidden_interrupts[id]
		hi_rows.append([int(id), int(r["actor"]), int(r["faction"]), int(r["tick"])])
	return {"sight": sight_rows, "calibers": cal_rows, "cooldowns": cd_rows, "hidden_interrupts": hi_rows}


static func from_dict(d: Dictionary) -> CombatSystem:
	var c := CombatSystem.new()
	for row in d.get("sight", []):
		c.sight[int(row[0])] = {"target": int(row[1]), "since": int(row[2])}
	for row in d.get("calibers", []):
		c.calibers[int(row[0])] = StringName(String(row[1]))
		c.reactions[int(row[0])] = int(row[2])
	for row in d.get("cooldowns", []):
		c.fire_cooldowns[int(row[0])] = int(row[1])
	for row in d.get("hidden_interrupts", []):
		c.hidden_interrupts[int(row[0])] = {"actor": int(row[1]), "faction": int(row[2]), "tick": int(row[3])}
	return c
