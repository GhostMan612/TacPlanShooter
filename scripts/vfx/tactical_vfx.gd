# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalVfx
extends Node2D


const MAX_VFX: int = 360
const MAX_DECALS: int = 64

var _effects: Array[Dictionary] = []
var _active_count: int = 0
var _decals: Array[Dictionary] = []
var _decal_cursor: int = 0
var _decal_count: int = 0


func _init() -> void:
	_allocate_pool()


func _allocate_pool() -> void:
	_effects.clear()
	_effects.resize(MAX_VFX)
	for i in range(MAX_VFX):
		_effects[i] = {
			"active": false,
			"kind": &"",
			"pos": Vector2.ZERO,
			"to": Vector2.ZERO,
			"color": Color.WHITE,
			"r0": 0.0,
			"r1": 0.0,
			"age": 0.0,
			"life": 0.01,
		}
	_active_count = 0
	_decals.clear()
	_decals.resize(MAX_DECALS)
	for i in range(MAX_DECALS):
		_decals[i] = {
			"active": false,
			"pos": Vector2.ZERO,
			"radius": 14.0,
		}
	_decal_cursor = 0
	_decal_count = 0


func _process(delta: float) -> void:
	if _active_count <= 0:
		return
	var remaining: int = 0
	for i in range(MAX_VFX):
		var e: Dictionary = _effects[i]
		if not bool(e["active"]):
			continue
		var age: float = float(e["age"]) + delta
		if age >= float(e["life"]):
			e["active"] = false
		else:
			e["age"] = age
			remaining += 1
	_active_count = remaining
	queue_redraw()


func clear() -> void:
	for i in range(MAX_VFX):
		_effects[i]["active"] = false
	_active_count = 0
	_decals.clear()
	_decals.resize(MAX_DECALS)
	for i in range(MAX_DECALS):
		_decals[i] = {
			"active": false,
			"pos": Vector2.ZERO,
			"radius": 14.0,
		}
	_decal_cursor = 0
	_decal_count = 0
	queue_redraw()


func active_count() -> int:
	return _active_count


func decal_count() -> int:
	return _decal_count


func spawn_scorch_decal(position: Vector2, radius: float = 14.0) -> void:
	var slot: Dictionary = _decals[_decal_cursor]
	if not bool(slot["active"]):
		_decal_count += 1
	slot["active"] = true
	slot["pos"] = position
	slot["radius"] = clampf(radius, 6.0, 28.0)
	_decal_cursor = (_decal_cursor + 1) % MAX_DECALS
	queue_redraw()


func _push(kind: StringName, pos: Vector2, extra: Dictionary, life: float) -> void:
	for i in range(MAX_VFX):
		var slot: Dictionary = _effects[i]
		if not bool(slot["active"]):
			slot["active"] = true
			slot["kind"] = kind
			slot["pos"] = pos
			slot["to"] = extra.get("to", Vector2.ZERO)
			slot["color"] = extra.get("color", Color.WHITE)
			slot["r0"] = float(extra.get("r0", 0.0))
			slot["r1"] = float(extra.get("r1", 0.0))
			slot["age"] = 0.0
			slot["life"] = maxf(life, 0.01)
			_active_count += 1
			queue_redraw()
			return


func spawn_muzzle_flash(position: Vector2) -> void:
	_push(&"muzzle", position, {}, 0.12)


func spawn_bullet_tracer(from: Vector2, to: Vector2) -> void:
	_push(&"tracer", from, {"to": to}, 0.16)


func spawn_breach_shockwave(center: Vector2) -> void:
	spawn_scorch_decal(center, 14.0)
	_push(&"ring", center, {"color": Color(1.0, 0.62, 0.18), "r0": 3.0, "r1": 28.0}, 0.45)


func spawn_flashbang_bloom(center: Vector2) -> void:
	_push(&"bloom", center, {"color": Color(1.0, 0.98, 0.86), "r0": 6.0, "r1": 34.0}, 0.40)


func spawn_stun_ring(center: Vector2) -> void:
	_push(&"ring", center, {"color": Color(0.95, 0.9, 0.35), "r0": 4.0, "r1": 22.0}, 0.35)


func spawn_tear_gas_cloud(center: Vector2) -> void:
	_push(&"bloom", center, {"color": Color(0.55, 0.92, 0.45), "r0": 14.0, "r1": 32.0}, 1.40)


func spawn_acoustic_ring(center: Vector2, radius: float) -> void:
	_push(&"ring", center, {"color": Color(1.0, 0.72, 0.2), "r0": 4.0, "r1": maxf(radius, 14.0)}, 0.40)


func spawn_grid_scanlines() -> void:
	_push(&"scan", Vector2.ZERO, {}, 0.35)


func _draw() -> void:
	if _decal_count <= 0 and _active_count <= 0:
		return
	if _decal_count > 0:
		for i in range(MAX_DECALS):
			var d: Dictionary = _decals[i]
			if not bool(d["active"]):
				continue
			var dpos: Vector2 = d["pos"]
			var drad: float = float(d["radius"])
			draw_circle(dpos, drad, Color(0.06, 0.05, 0.05, 0.42))
			draw_arc(dpos, drad * 0.72, 0.0, TAU, 20, Color(0.28, 0.16, 0.08, 0.28), 1.5)
	if _active_count <= 0:
		return
	for i in range(MAX_VFX):
		var e: Dictionary = _effects[i]
		if not bool(e["active"]):
			continue
		var t: float = clampf(float(e["age"]) / maxf(float(e["life"]), 0.01), 0.0, 1.0)
		var a: float = 1.0 - t
		var k: StringName = e["kind"]
		var pos: Vector2 = e["pos"]
		if k == &"muzzle":
			draw_circle(pos, 5.5 * a + 1.5, Color(1.0, 0.88, 0.42, 0.9 * a))
		elif k == &"tracer":
			draw_line(pos, e["to"], Color(1.0, 0.82, 0.32, 0.85 * a), 1.4, false)
		elif k == &"bloom":
			var c: Color = e["color"]
			var rad: float = lerpf(float(e["r0"]), float(e["r1"]), t)
			draw_circle(pos, rad, Color(c.r, c.g, c.b, 0.42 * a))
		elif k == &"ring":
			var rc: Color = e["color"]
			var rrad: float = lerpf(float(e["r0"]), float(e["r1"]), t)
			draw_arc(pos, rrad, 0.0, TAU, 28, Color(rc.r, rc.g, rc.b, 0.85 * a), 1.8)
