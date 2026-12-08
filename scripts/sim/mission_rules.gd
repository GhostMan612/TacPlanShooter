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
		"enemies_arrested": 0,
		"enemies_kia": 0,
		"surrender_kills": 0,
		"uncuffed_surrendered": 0,
		"unsecured_object_items": 0,
	}
	if world == null:
		return out
	out["hostages_total"] = world.hostages.size()
	for h in world.hostages:
		if h.is_dead():
			out["hostages_kia"] = int(out["hostages_kia"]) + 1
		elif h.state == int(SimHostage.State.EXTRACTED):
			out["hostages_extracted"] = int(out["hostages_extracted"]) + 1
	for eid in world.ai.enemies.keys():
		var brain: EnemyAi = world.ai.enemies[eid]
		var surrendered := brain.state == int(EnemyAi.State.SURRENDER)
		if surrendered:
			out["enemies_surrendered"] = int(out["enemies_surrendered"]) + 1
			if not world.secured_enemies.has(eid):
				out["uncuffed_surrendered"] = int(out["uncuffed_surrendered"]) + 1
		var actor: SimOperative = world.enemy_actors.get(eid)
		if actor != null and not actor.is_alive():
			out["enemies_kia"] = int(out["enemies_kia"]) + 1
			# Killing a surrendering suspect is a mission fail (SWAT 4
			# ROE). The brain keeps its SURRENDER state after death, so
			# the check reads the state at evaluate time.
			if surrendered:
				out["surrender_kills"] = int(out["surrender_kills"]) + 1
	out["enemies_secured"] = world.secured_enemies.size()
	out["enemies_arrested"] = world.secured_enemies.size()
	out["unsecured_object_items"] = world.special_objects.incomplete_count() if world.special_objects != null else 0
	if int(out["hostages_kia"]) > 0:
		out["failed"] = true
		out["reason"] = "ROE VIOLATION: Hostage casualty."
	elif int(out["surrender_kills"]) > 0:
		out["failed"] = true
		out["reason"] = "ROE VIOLATION: Surrendering suspect killed."
	return out
