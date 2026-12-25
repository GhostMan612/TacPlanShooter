# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SquadConfig
extends RefCounted


const SQUADS: Array[StringName] = [&"red", &"blue", &"green", &"gold"]


var _members: Dictionary = {}
var _leader: Dictionary = {}
var _leader_leadership: Dictionary = {}


func add_member(squad: StringName, op_id: int) -> void:
	var arr: Array = _members.get(squad, [])
	if not arr.has(op_id):
		arr.append(op_id)
		_members[squad] = arr
		if not _leader.has(squad):
			_leader[squad] = op_id


func members(squad: StringName) -> Array:
	var arr: Array = _members.get(squad, [])
	return arr


func is_leader(squad: StringName, op_id: int) -> bool:
	return _leader.get(squad, -1) == op_id


func promote(squad: StringName, op_id: int) -> void:
	if members(squad).has(op_id):
		_leader[squad] = op_id


func set_leader_leadership(squad: StringName, leadership_stat: int) -> void:
	_leader_leadership[squad] = clampi(leadership_stat, 0, 100)


func leadership_modifier(squad: StringName) -> float:
	if not _leader_leadership.has(squad):
		return 1.0
	return clampf(1.0 - float(int(_leader_leadership[squad]) - 50) * 0.005, 0.70, 1.15)


func scaled_cooldown_ticks(squad: StringName, base_ticks: int) -> int:
	return maxi(15, int(round(float(base_ticks) * leadership_modifier(squad))))


func to_dict() -> Dictionary:
	var result := {}
	for squad in SQUADS:
		if members(squad).is_empty():
			continue
		var entry := {"members": members(squad).duplicate(), "leader": int(_leader[squad])}
		if _leader_leadership.has(squad):
			entry["leadership"] = int(_leader_leadership[squad])
		result[String(squad)] = entry
	return result


static func from_dict(data: Dictionary) -> SquadConfig:
	var result := SquadConfig.new()
	for squad in SQUADS:
		var entry: Variant = data.get(String(squad))
		if not entry is Dictionary or not entry.get("members") is Array:
			continue
		for id in entry.members:
			result.add_member(squad, int(id))
		result.promote(squad, int(entry.get("leader", -1)))
		if entry.has("leadership"):
			result.set_leader_leadership(squad, int(entry.leadership))
	return result


func clear() -> void:
	_members.clear()
	_leader.clear()
	_leader_leadership.clear()
