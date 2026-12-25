# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# Dual-path simulation backend (CP-122 / CP-124): routes deterministic RNG
# batching, integer A*, fixed-point sweep-line LOS, Q16.16 math probes, and
# flat POD RenderSnapshot packing through native Rust TacPlanNativeSim when
# present, with bit-identical pure-GDScript fallback when absent or forced.
class_name SimBackend
extends RefCounted


const NATIVE_CLASS_NAME := &"TacPlanNativeSim"
const EXPECTED_ABI_VERSION := 2

static var _probed: bool = false
static var _native_inst: RefCounted = null
static var _force_gdscript: bool = false


static func _ensure_probe() -> void:
	if _probed:
		return
	_probed = true
	if OS.get_environment("TACPLAN_FORCE_GDSCRIPT") == "1":
		_force_gdscript = true
	if not ClassDB.class_exists(NATIVE_CLASS_NAME):
		return
	var raw: Variant = ClassDB.instantiate(NATIVE_CLASS_NAME)
	if raw is RefCounted:
		var inst := raw as RefCounted
		if int(inst.call(&"abi_version")) == EXPECTED_ABI_VERSION:
			_native_inst = inst


static func is_native_available() -> bool:
	_ensure_probe()
	return _native_inst != null


static func is_using_native() -> bool:
	_ensure_probe()
	return not _force_gdscript and _native_inst != null


static func set_force_gdscript(force: bool) -> void:
	_force_gdscript = force


static func native_abi_version() -> int:
	if not is_native_available():
		return 0
	return int(_native_inst.call(&"abi_version"))


static func rng_preview(seed_id: int, count: int) -> PackedInt64Array:
	if is_using_native():
		return _native_inst.call(&"rng_preview", seed_id, count) as PackedInt64Array
	var out := PackedInt64Array()
	var n := clampi(count, 0, 65536)
	out.resize(n)
	var rng := DeterministicRng.from_seed(seed_id)
	for i in range(n):
		out[i] = rng.next_u32()
	return out


static func rng_step_batch(rng: DeterministicRng, count: int) -> PackedInt64Array:
	var n := clampi(count, 0, 65536)
	if is_using_native():
		var res := _native_inst.call(&"rng_step_batch", rng.x, rng.y, rng.z, rng.w, rng.cursor, n) as PackedInt64Array
		if res.size() == n + 5:
			rng.x = int(res[n])
			rng.y = int(res[n + 1])
			rng.z = int(res[n + 2])
			rng.w = int(res[n + 3])
			rng.cursor = int(res[n + 4])
			return res.slice(0, n)
	var out := PackedInt64Array()
	out.resize(n)
	for i in range(n):
		out[i] = rng.next_u32()
	return out


@warning_ignore("integer_division")
static func find_path(map: GreyboxMap, start: Vector2i, goal: Vector2i, through_doors: bool = false) -> Array[Vector2i]:
	if is_using_native():
		var flags := map.get_packed_cell_flags()
		var flat := _native_inst.call(&"astar_find_path", map.width_cells, map.height_cells, flags, start, goal, through_doors) as PackedInt32Array
		var count := flat.size() / 2
		var path: Array[Vector2i] = []
		path.resize(count)
		for i in range(count):
			path[i] = Vector2i(flat[i * 2], flat[i * 2 + 1])
		return path
	return GridPathfinder._find_path_gd(map, start, goal, through_doors)


static func pack_segments(segments: Array) -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	flat.resize(segments.size() * 4)
	var idx := 0
	for s in segments:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		flat[idx] = a.x
		flat[idx + 1] = a.y
		flat[idx + 2] = b.x
		flat[idx + 3] = b.y
		idx += 4
	return flat


static func compute_polygon_flat(observer: Vector2, flat_segments: PackedFloat32Array, fallback_segments: Array, eps: float = 0.00001) -> PackedVector2Array:
	if is_using_native():
		var eps_bam := maxi(1, int(round(eps * 65536.0)))
		return _native_inst.call(&"visibility_polygon", observer, flat_segments, eps_bam) as PackedVector2Array
	return Visibility._compute_polygon_gd(observer, fallback_segments, eps)


static func compute_polygon_for_map(observer: Vector2, map: GreyboxMap, eps: float = 0.00001) -> PackedVector2Array:
	if is_using_native():
		var eps_bam := maxi(1, int(round(eps * 65536.0)))
		return _native_inst.call(&"visibility_polygon", observer, map.get_flat_wall_segments(), eps_bam) as PackedVector2Array
	return Visibility._compute_polygon_gd(observer, map.get_wall_segments(), eps)


static func compute_polygon(observer: Vector2, segments: Array, eps: float = 0.00001) -> PackedVector2Array:
	if is_using_native():
		var eps_bam := maxi(1, int(round(eps * 65536.0)))
		return _native_inst.call(&"visibility_polygon", observer, pack_segments(segments), eps_bam) as PackedVector2Array
	return Visibility._compute_polygon_gd(observer, segments, eps)


static func line_clear(a: Vector2, b: Vector2, map: GreyboxMap) -> bool:
	if is_using_native():
		return bool(_native_inst.call(&"visibility_line_clear", a, b, map.get_flat_wall_segments()))
	var d := b - a
	if d.length_squared() <= 0.000001:
		return true
	for s in map.get_wall_segments():
		var t := Visibility._ray_hit_t(a, d, s[0], s[1])
		if t > 0.0001 and t < 0.9999:
			return false
	return true


static func fp_vec_metrics(dx_q16: int, dy_q16: int) -> PackedInt32Array:
	if is_using_native():
		return _native_inst.call(&"fp_vec_metrics", dx_q16, dy_q16) as PackedInt32Array
	return FpMath.vec_metrics_q16(dx_q16, dy_q16)


static func fp_sin_cos_deg(deg_q16: int) -> PackedInt32Array:
	if is_using_native():
		return _native_inst.call(&"fp_sin_cos_deg", deg_q16) as PackedInt32Array
	var sc: Vector2i = FpMath.sin_cos_deg_q16(deg_q16)
	return PackedInt32Array([sc.x, sc.y])


static func fp_step_toward(px_q16: int, py_q16: int, tx_q16: int, ty_q16: int, step_q16: int) -> PackedInt32Array:
	if is_using_native():
		return _native_inst.call(&"fp_step_toward", px_q16, py_q16, tx_q16, ty_q16, step_q16) as PackedInt32Array
	return FpMath.step_toward_q16(px_q16, py_q16, tx_q16, ty_q16, step_q16)


static func fp_cone_check(
	ox_q16: int,
	oy_q16: int,
	tx_q16: int,
	ty_q16: int,
	facing_deg_q16: int,
	half_limit_deg_q16: int,
	max_range_q16: int
) -> bool:
	if is_using_native():
		return bool(_native_inst.call(&"fp_cone_check", ox_q16, oy_q16, tx_q16, ty_q16, facing_deg_q16, half_limit_deg_q16, max_range_q16))
	return FpMath.cone_check_q16(ox_q16, oy_q16, tx_q16, ty_q16, facing_deg_q16, half_limit_deg_q16, max_range_q16)


static func pack_render_snapshot(raw_records: PackedInt32Array, active_floor: int, local_faction: int) -> PackedInt32Array:
	if is_using_native():
		return _native_inst.call(&"pack_render_snapshot", raw_records, active_floor, local_faction) as PackedInt32Array
	return RenderSnapshot._pack_gd(raw_records, active_floor, local_faction)
