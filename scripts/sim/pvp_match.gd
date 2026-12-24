# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PvpMatch
extends RefCounted


const PLAYING := -2
const DRAW := -1

var extraction := false
var winner := PLAYING
var reason := ""
var objectives: Array[Vector3i] = []
var exits: Array[Vector3i] = []
var reached: Array[Vector3i] = []
var carriers: Dictionary[int, int] = {}


func setup(floors: Array[GreyboxMap], is_extraction: bool) -> void:
	extraction = is_extraction
	winner = PLAYING
	reason = ""
	objectives.clear()
	exits.clear()
	reached.clear()
	carriers.clear()
	for fl in range(floors.size()):
		var fm := floors[fl]
		for obj in fm.objectives:
			_add_site(fm, fl, obj.get("cell", []), objectives)
		for zone in fm.extraction_zones:
			for raw in zone.get("cells", []):
				_add_site(fm, fl, raw, exits)


static func _add_site(fm: GreyboxMap, floor: int, raw: Variant, sites: Array[Vector3i]) -> void:
	var cell := MapEditorValidator.cell_of(raw)
	var location := Vector3i(cell.x, cell.y, floor)
	if fm.in_bounds(cell) and not sites.has(location):
		sites.append(location)


func step(world: SimWorld) -> void:
	if winner != PLAYING:
		return
	var alive := [0, 0]
	var extracted := [false, false]
	var breacher_at_exit := false
	for op in world.operatives:
		if not op.is_alive():
			carriers.erase(op.id)
			continue
		var side := op.faction_id
		alive[side] += 1
		var cell := GridUtil.cell_of(op.pos)
		var site := Vector3i(cell.x, cell.y, op.floor_idx)
		if extraction:
			# Each unit can copy the intel. Only that living unit can extract it.
			if objectives.has(site) and not carriers.has(op.id):
				carriers[op.id] = world.tick
				world.journal.append({"t": world.tick, "ev": &"intel_secured", "op": op.id, "faction_id": side})
			if exits.has(site) and carriers.has(op.id) and carriers[op.id] < world.tick:
				extracted[side] = true
		elif side == 0:
			if objectives.has(site) and not reached.has(site):
				reached.append(site)
			if exits.has(site):
				breacher_at_exit = true
	if alive[0] == 0 and alive[1] == 0:
		_finish(world, DRAW, "Both squads were eliminated.")
	elif extraction:
		if extracted[0] and extracted[1]:
			_finish(world, DRAW, "Both squads extracted intel on the same tick.")
		elif extracted[0] or extracted[1]:
			var side := 0 if extracted[0] else 1
			_finish(world, side, "P%d extracted the intel." % (side + 1))
		elif world.routes_settled():
			_finish(world, DRAW, "Neither squad extracted intel.")
	elif alive[0] == 0:
		_finish(world, 1, "P2 eliminated the breachers.")
	elif alive[1] == 0:
		_finish(world, 0, "P1 eliminated the defenders.")
	elif not objectives.is_empty() and reached.size() == objectives.size() and (exits.is_empty() or breacher_at_exit):
		_finish(world, 0, "P1 secured the objectives and completed the breach.")
	elif world.routes_settled():
		if objectives.is_empty():
			_finish(world, DRAW, "Both squads survived. This map has no defended objective.")
		else:
			_finish(world, 1, "P2 stopped the breach before P1 could complete the objectives.")


func _finish(world: SimWorld, side: int, message: String) -> void:
	winner = side
	reason = message
	world.journal.append({"t": world.tick, "ev": &"pvp_result", "winner": winner})


func to_dict() -> Dictionary:
	var sites := []
	for c in reached:
		sites.append([c.x, c.y, c.z])
	var copies := []
	var ids := carriers.keys()
	ids.sort()
	for id in ids:
		copies.append([id, carriers[id]])
	return {"extraction": extraction, "winner": winner, "reason": reason, "reached": sites, "carriers": copies}


static func from_dict(data: Dictionary, floors: Array[GreyboxMap]) -> PvpMatch:
	var match_state := PvpMatch.new()
	match_state.setup(floors, bool(data.get("extraction", false)))
	match_state.winner = int(data.get("winner", PLAYING))
	match_state.reason = String(data.get("reason", ""))
	for site in data.get("reached", []):
		match_state.reached.append(Vector3i(int(site[0]), int(site[1]), int(site[2])))
	for copy in data.get("carriers", []):
		match_state.carriers[int(copy[0])] = int(copy[1])
	return match_state
