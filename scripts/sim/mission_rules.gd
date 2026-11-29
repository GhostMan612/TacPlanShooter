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
