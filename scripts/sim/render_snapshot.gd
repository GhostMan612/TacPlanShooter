# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# Flat POD RenderSnapshot buffer (CP-124): zero-Dictionary-boxing per-frame
# actor snapshot shared between SimWorld, TacPlanNativeSim, WorldView3D,
# FogLayer, and MapRenderer/OperativeToken.
class_name RenderSnapshot
extends RefCounted


const STRIDE: int = 8

const KIND_OPERATIVE: int = 0
const KIND_ENEMY: int = 1
const KIND_HOSTAGE: int = 2
const KIND_DRONE: int = 3

const OFF_KIND: int = 0
const OFF_ID: int = 1
const OFF_FACTION: int = 2
const OFF_FLOOR: int = 3
const OFF_PX_Q16: int = 4
const OFF_PY_Q16: int = 5
const OFF_FACING_Q16: int = 6
const OFF_FLAGS: int = 7

const FLAG_ALIVE: int = 1 << 0
const FLAG_DONE: int = 1 << 1
const FLAG_HALTED: int = 1 << 2
const FLAG_BLOCKED: int = 1 << 3
const FLAG_EXTRACTED: int = 1 << 4
const FLAG_WOUNDED: int = 1 << 5
const FLAG_FOG_ORIGIN: int = 1 << 6
const FLAG_LEAD_FOCUS: int = 1 << 7


static func capture(world: SimWorld, active_floor: int, local_faction: int) -> PackedInt32Array:
	if world == null:
		return PackedInt32Array()
	return SimBackend.pack_render_snapshot(world.fill_raw_render_records(), active_floor, local_faction)


@warning_ignore("integer_division")
static func _pack_gd(raw: PackedInt32Array, active_floor: int, local_faction: int) -> PackedInt32Array:
	var count: int = raw.size() / STRIDE
	var out := PackedInt32Array()
	out.resize(count * STRIDE)
	var lead_assigned: bool = false
	var mask_clear: int = ~(FLAG_FOG_ORIGIN | FLAG_LEAD_FOCUS)
	for i in range(count):
		var base: int = i * STRIDE
		var kind: int = raw[base + OFF_KIND]
		var id: int = raw[base + OFF_ID]
		var faction: int = raw[base + OFF_FACTION]
		var floor_idx: int = raw[base + OFF_FLOOR]
		var px_q16: int = raw[base + OFF_PX_Q16]
		var py_q16: int = raw[base + OFF_PY_Q16]
		var raw_facing: int = raw[base + OFF_FACING_Q16]
		var norm_facing: int = ((raw_facing % FpMath.FULL_CIRCLE_DEG_Q16) + FpMath.FULL_CIRCLE_DEG_Q16) % FpMath.FULL_CIRCLE_DEG_Q16
		var flags: int = raw[base + OFF_FLAGS] & mask_clear
		var alive: bool = (flags & FLAG_ALIVE) != 0
		if kind == KIND_OPERATIVE and alive and faction == local_faction and floor_idx == active_floor:
			flags |= FLAG_FOG_ORIGIN
			if not lead_assigned:
				flags |= FLAG_LEAD_FOCUS
				lead_assigned = true
		elif kind == KIND_DRONE and alive and faction == local_faction and active_floor == 0:
			flags |= FLAG_FOG_ORIGIN
		out[base + OFF_KIND] = kind
		out[base + OFF_ID] = id
		out[base + OFF_FACTION] = faction
		out[base + OFF_FLOOR] = floor_idx
		out[base + OFF_PX_Q16] = px_q16
		out[base + OFF_PY_Q16] = py_q16
		out[base + OFF_FACING_Q16] = norm_facing
		out[base + OFF_FLAGS] = flags
	return out


@warning_ignore("integer_division")
static func record_count(buf: PackedInt32Array) -> int:
	return buf.size() / STRIDE


static func pos_at(buf: PackedInt32Array, idx: int) -> Vector2:
	var base: int = idx * STRIDE
	return Vector2(float(buf[base + OFF_PX_Q16]) / 65536.0, float(buf[base + OFF_PY_Q16]) / 65536.0)


static func facing_deg_at(buf: PackedInt32Array, idx: int) -> float:
	return float(buf[idx * STRIDE + OFF_FACING_Q16]) / 65536.0


static func flags_at(buf: PackedInt32Array, idx: int) -> int:
	return buf[idx * STRIDE + OFF_FLAGS]


static func fog_origins(buf: PackedInt32Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var n: int = record_count(buf)
	for i in range(n):
		var base: int = i * STRIDE
		if (buf[base + OFF_FLAGS] & FLAG_FOG_ORIGIN) != 0:
			out.append(Vector2(float(buf[base + OFF_PX_Q16]) / 65536.0, float(buf[base + OFF_PY_Q16]) / 65536.0))
	return out


static func lead_focus_index(buf: PackedInt32Array) -> int:
	var n: int = record_count(buf)
	for i in range(n):
		if (buf[i * STRIDE + OFF_FLAGS] & FLAG_LEAD_FOCUS) != 0:
			return i
	return -1


static func find_record(buf: PackedInt32Array, kind: int, id: int) -> int:
	var n: int = record_count(buf)
	for i in range(n):
		var base: int = i * STRIDE
		if buf[base + OFF_KIND] == kind and buf[base + OFF_ID] == id:
			return i
	return -1
