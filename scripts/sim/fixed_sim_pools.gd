# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name FixedSimPools
extends RefCounted


const DEFAULT_MAX_PROJECTILES: int = 128
const DEFAULT_MAX_VFX: int = 360

var max_projectiles: int = DEFAULT_MAX_PROJECTILES
var max_vfx: int = DEFAULT_MAX_VFX
var projectiles: Array[Dictionary] = []
var vfx: Array[Dictionary] = []


func _init(p_max_projectiles: int = DEFAULT_MAX_PROJECTILES, p_max_vfx: int = DEFAULT_MAX_VFX) -> void:
	max_projectiles = maxi(1, p_max_projectiles)
	max_vfx = maxi(1, p_max_vfx)
	_allocate()


static func from_constants(constants: TacticalConstants) -> FixedSimPools:
	if constants == null:
		return FixedSimPools.new()
	return FixedSimPools.new(constants.max_projectiles, constants.max_vfx)


func _allocate() -> void:
	projectiles.clear()
	projectiles.resize(max_projectiles)
	for i in range(max_projectiles):
		projectiles[i] = {
			"active": false,
			"owner_id": -1,
			"x": 0.0,
			"y": 0.0,
			"vx": 0.0,
			"vy": 0.0,
			"caliber": &"",
			"ttl_ticks": 0,
		}
	vfx.clear()
	vfx.resize(max_vfx)
	for i in range(max_vfx):
		vfx[i] = {
			"active": false,
			"kind": &"",
			"x": 0.0,
			"y": 0.0,
			"ttl_ticks": 0,
			"max_ticks": 0,
		}


func clear() -> void:
	for i in range(max_projectiles):
		projectiles[i]["active"] = false
		projectiles[i]["ttl_ticks"] = 0
	for i in range(max_vfx):
		vfx[i]["active"] = false
		vfx[i]["ttl_ticks"] = 0


func spawn_projectile(owner_id: int, pos: Vector2, vel: Vector2, caliber: StringName, ttl_ticks: int) -> int:
	if ttl_ticks <= 0:
		return -1
	for i in range(max_projectiles):
		if not bool(projectiles[i]["active"]):
			var slot: Dictionary = projectiles[i]
			slot["active"] = true
			slot["owner_id"] = owner_id
			slot["x"] = pos.x
			slot["y"] = pos.y
			slot["vx"] = vel.x
			slot["vy"] = vel.y
			slot["caliber"] = caliber
			slot["ttl_ticks"] = ttl_ticks
			return i
	return -1


func spawn_vfx(kind: StringName, pos: Vector2, ttl_ticks: int) -> int:
	if ttl_ticks <= 0:
		return -1
	for i in range(max_vfx):
		if not bool(vfx[i]["active"]):
			var slot: Dictionary = vfx[i]
			slot["active"] = true
			slot["kind"] = kind
			slot["x"] = pos.x
			slot["y"] = pos.y
			slot["ttl_ticks"] = ttl_ticks
			slot["max_ticks"] = ttl_ticks
			return i
	return -1


func step_ticks(ticks: int = 1) -> void:
	if ticks <= 0:
		return
	var dt: float = float(ticks) / 60.0
	for i in range(max_projectiles):
		var p: Dictionary = projectiles[i]
		if not bool(p["active"]):
			continue
		p["x"] = float(p["x"]) + float(p["vx"]) * dt
		p["y"] = float(p["y"]) + float(p["vy"]) * dt
		var rem_p: int = int(p["ttl_ticks"]) - ticks
		if rem_p <= 0:
			p["active"] = false
			p["ttl_ticks"] = 0
		else:
			p["ttl_ticks"] = rem_p
	for i in range(max_vfx):
		var e: Dictionary = vfx[i]
		if not bool(e["active"]):
			continue
		var rem_e: int = int(e["ttl_ticks"]) - ticks
		if rem_e <= 0:
			e["active"] = false
			e["ttl_ticks"] = 0
		else:
			e["ttl_ticks"] = rem_e


func active_projectile_count() -> int:
	var count: int = 0
	for i in range(max_projectiles):
		if bool(projectiles[i]["active"]):
			count += 1
	return count


func active_vfx_count() -> int:
	var count: int = 0
	for i in range(max_vfx):
		if bool(vfx[i]["active"]):
			count += 1
	return count


func state_digest() -> String:
	var active_p: Array = []
	for i in range(max_projectiles):
		var p: Dictionary = projectiles[i]
		if bool(p["active"]):
			active_p.append([
				i,
				int(p["owner_id"]),
				snappedf(float(p["x"]), 0.001),
				snappedf(float(p["y"]), 0.001),
				String(p["caliber"]),
				int(p["ttl_ticks"]),
			])
	var active_v: Array = []
	for i in range(max_vfx):
		var e: Dictionary = vfx[i]
		if bool(e["active"]):
			active_v.append([
				i,
				String(e["kind"]),
				snappedf(float(e["x"]), 0.001),
				snappedf(float(e["y"]), 0.001),
				int(e["ttl_ticks"]),
			])
	return ReplayManifest.canonical({"projectiles": active_p, "vfx": active_v}).sha256_text()
