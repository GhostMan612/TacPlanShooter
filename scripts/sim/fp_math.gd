# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# Pure 64-bit integer Q16.16 fixed-point and 15-step BAM16 CORDIC math
# (CP-124). Bit-for-bit identical to native/tacplan-sim/src/fp32.rs so
# x86_64 native Rust and arm64/GDScript peers produce identical hashes.
class_name FpMath
extends RefCounted


const SHIFT: int = 16
const ONE: int = 65536
const HALF: int = 32768
const FULL_CIRCLE_DEG_Q16: int = 360 * 65536
const HALF_CIRCLE_DEG_Q16: int = 180 * 65536
const CORDIC_GAIN_Q16: int = 39797
const CORDIC_ATAN_BAM16: Array[int] = [
	8192, 4836, 2555, 1297, 651, 326, 163, 81, 41, 20, 10, 5, 3, 1, 1,
]


static func to_q16(v: float) -> int:
	return int(round(v * 65536.0))


static func from_q16(raw: int) -> float:
	return float(raw) / 65536.0


static func vec_to_q16(v: Vector2) -> Vector2i:
	return Vector2i(int(round(v.x * 65536.0)), int(round(v.y * 65536.0)))


static func vec_from_q16(q: Vector2i) -> Vector2:
	return Vector2(float(q.x) / 65536.0, float(q.y) / 65536.0)


static func mul_q16(a: int, b: int) -> int:
	return (a * b) >> SHIFT


@warning_ignore("integer_division")
static func div_q16(a: int, b: int) -> int:
	if b == 0:
		return 0
	return (a << SHIFT) / b


@warning_ignore("integer_division")
static func mul_div_i64(a: int, b: int, den: int) -> int:
	if den == 0:
		return 0
	return (a * b) / den


@warning_ignore("integer_division")
static func isqrt_i64(n: int) -> int:
	if n <= 0:
		return 0
	if n < 2:
		return n
	var bits: int = 0
	var tmp: int = n
	while tmp > 0:
		tmp >>= 1
		bits += 1
	var x0: int = 1 << ((bits + 1) >> 1)
	while true:
		var x1: int = (x0 + (n / x0)) >> 1
		if x1 >= x0:
			return x0
		x0 = x1
	return x0


static func sqrt_q16(raw_q16: int) -> int:
	if raw_q16 <= 0:
		return 0
	return isqrt_i64(raw_q16 << SHIFT)


static func sqrt_int_to_q16(n_int: int) -> int:
	if n_int <= 0:
		return 0
	return isqrt_i64(n_int << 32)


static func dot_q16(a: Vector2i, b: Vector2i) -> int:
	return (a.x * b.x + a.y * b.y) >> SHIFT


static func vec_len_sq_q16(v: Vector2i) -> int:
	return (v.x * v.x + v.y * v.y) >> SHIFT


static func vec_len_q16(v: Vector2i) -> int:
	var sum_sq: int = v.x * v.x + v.y * v.y
	if sum_sq <= 0:
		return 0
	return isqrt_i64(sum_sq)


static func dist_q16(a: Vector2, b: Vector2) -> int:
	return vec_len_q16(vec_to_q16(b) - vec_to_q16(a))


static func vec_norm_q16(v: Vector2i) -> Vector2i:
	var l: int = vec_len_q16(v)
	if l <= 0:
		return Vector2i.ZERO
	return Vector2i(div_q16(v.x, l), div_q16(v.y, l))


static func sin_cos_bam(angle_bam: int) -> Vector2i:
	var bam: int = angle_bam & 0xFFFF
	if bam == 0:
		return Vector2i(0, ONE)
	if bam == 16384:
		return Vector2i(ONE, 0)
	if bam == 32768:
		return Vector2i(0, -ONE)
	if bam == 49152:
		return Vector2i(-ONE, 0)
	var quad: int = bam >> 14
	var local: int = bam & 0x3FFF
	var z: int = local if (quad == 0 or quad == 2) else (16384 - local)
	var x: int = CORDIC_GAIN_Q16
	var y: int = 0
	for k in range(15):
		var dx: int = x >> k
		var dy: int = y >> k
		var atan_step: int = CORDIC_ATAN_BAM16[k]
		if z >= 0:
			x -= dy
			y += dx
			z -= atan_step
		else:
			x += dy
			y -= dx
			z += atan_step
	var cx: int = clampi(x, 0, ONE)
	var sy: int = clampi(y, 0, ONE)
	if quad == 0:
		return Vector2i(sy, cx)
	if quad == 1:
		return Vector2i(sy, -cx)
	if quad == 2:
		return Vector2i(-sy, -cx)
	return Vector2i(-sy, cx)


static func atan2_bam_i32(dy_q16: int, dx_q16: int) -> int:
	if dx_q16 == 0:
		if dy_q16 > 0:
			return 16384
		if dy_q16 < 0:
			return -16384
		return 0
	if dy_q16 == 0:
		return 0 if dx_q16 >= 0 else 32768
	var rx: int = dx_q16
	var ry: int = dy_q16
	var base: int = 0
	if rx < 0:
		rx = -rx
		ry = -ry
		base = 32768 if dy_q16 >= 0 else -32768
	while absi(rx) > (1 << 22) or absi(ry) > (1 << 22):
		rx >>= 1
		ry >>= 1
	var z: int = 0
	for k in range(15):
		var dx: int = rx >> k
		var dy: int = ry >> k
		var atan_step: int = CORDIC_ATAN_BAM16[k]
		if ry > 0:
			rx += dy
			ry -= dx
			z += atan_step
		elif ry < 0:
			rx -= dy
			ry += dx
			z -= atan_step
		else:
			break
	var total: int = base + z
	if total > 32768:
		total -= 65536
	elif total < -32768:
		total += 65536
	return total


static func atan2_deg_q16(dy_q16: int, dx_q16: int) -> int:
	return atan2_bam_i32(dy_q16, dx_q16) * 360


@warning_ignore("integer_division")
static func deg_q16_to_bam(deg_q16: int) -> int:
	var wrapped: int = ((deg_q16 % FULL_CIRCLE_DEG_Q16) + FULL_CIRCLE_DEG_Q16) % FULL_CIRCLE_DEG_Q16
	return ((wrapped + 180) / 360) & 0xFFFF


static func sin_cos_deg_q16(deg_q16: int) -> Vector2i:
	return sin_cos_bam(deg_q16_to_bam(deg_q16))


static func angle_diff_deg_q16(a_q16: int, b_q16: int) -> int:
	return ((((a_q16 - b_q16 + HALF_CIRCLE_DEG_Q16) % FULL_CIRCLE_DEG_Q16) + FULL_CIRCLE_DEG_Q16) % FULL_CIRCLE_DEG_Q16) - HALF_CIRCLE_DEG_Q16


static func abs_angle_diff_deg_q16(a_q16: int, b_q16: int) -> int:
	return absi(angle_diff_deg_q16(a_q16, b_q16))


static func angle_to_deg_q16(from: Vector2, to: Vector2) -> int:
	var d: Vector2i = vec_to_q16(to) - vec_to_q16(from)
	return atan2_deg_q16(d.y, d.x)


static func angle_to_deg(from: Vector2, to: Vector2) -> float:
	return from_q16(angle_to_deg_q16(from, to))


static func angle_to_deg_int(from: Vector2, to: Vector2) -> int:
	return int(round(angle_to_deg(from, to)))


static func vec_metrics_q16(dx_q16: int, dy_q16: int) -> PackedInt32Array:
	var v: Vector2i = Vector2i(dx_q16, dy_q16)
	var l: int = vec_len_q16(v)
	var n: Vector2i = vec_norm_q16(v)
	var deg: int = atan2_deg_q16(dy_q16, dx_q16)
	return PackedInt32Array([l, n.x, n.y, deg])


static func step_toward_q16(px: int, py: int, tx: int, ty: int, step_q16: int) -> PackedInt32Array:
	var dx: int = tx - px
	var dy: int = ty - py
	var dist: int = vec_len_q16(Vector2i(dx, dy))
	if dist <= 0:
		return PackedInt32Array([tx, ty, step_q16, 0, 1])
	var deg: int = atan2_deg_q16(dy, dx)
	if dist <= step_q16:
		return PackedInt32Array([tx, ty, step_q16 - dist, deg, 1])
	var nx: int = px + mul_div_i64(dx, step_q16, dist)
	var ny: int = py + mul_div_i64(dy, step_q16, dist)
	return PackedInt32Array([nx, ny, 0, deg, 0])


static func cone_check_q16(
	ox: int,
	oy: int,
	tx: int,
	ty: int,
	facing_deg_q16: int,
	half_limit_deg_q16: int,
	max_range_q16: int
) -> bool:
	var dx: int = tx - ox
	var dy: int = ty - oy
	var v: Vector2i = Vector2i(dx, dy)
	if vec_len_sq_q16(v) <= 6:
		return true
	var dist: int = vec_len_q16(v)
	if dist > max_range_q16:
		return false
	var bearing: int = atan2_deg_q16(dy, dx)
	return abs_angle_diff_deg_q16(bearing, facing_deg_q16) <= half_limit_deg_q16


static func cone_check(
	observer: Vector2,
	target: Vector2,
	facing_deg: float,
	half_limit_deg: float,
	max_range: float
) -> bool:
	var o: Vector2i = vec_to_q16(observer)
	var t: Vector2i = vec_to_q16(target)
	return cone_check_q16(
		o.x,
		o.y,
		t.x,
		t.y,
		to_q16(facing_deg),
		to_q16(half_limit_deg),
		to_q16(max_range)
	)
