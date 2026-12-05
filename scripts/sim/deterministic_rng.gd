# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# DeterministicRng is the sim's single RNG (PR-C, M10). Every sim draw —
# combat hit rolls, procedural map generation, and the lockstep handshake
# seed — goes through this xorshift, so the handshake state and the world
# RNG state are the same object. RandomNumberGenerator must not be used
# for sim draws; the one remaining instance is TacticalAudio's cosmetic
# blip/squelch picker, which cannot affect sim state.
class_name DeterministicRng
extends RefCounted


const U32_MASK: int = 0xFFFFFFFF
const U32_DIVISOR: float = 4294967296.0

var x: int = 123456789
var y: int = 362436069
var z: int = 521288629
var w: int = 88675123
var cursor: int = 0


static func _mix32(v: int) -> int:
	var n: int = (v + 0x9E3779B9) & U32_MASK
	n = ((n ^ (n >> 16)) * 0x85EBCA6B) & U32_MASK
	n = ((n ^ (n >> 13)) * 0xC2B2AE35) & U32_MASK
	return (n ^ (n >> 16)) & U32_MASK


static func from_seed(seed_id: int) -> DeterministicRng:
	var rng := DeterministicRng.new()
	var s: int = seed_id & U32_MASK
	rng.x = _mix32(s)
	rng.y = _mix32(rng.x ^ 0xA5A5A5A5)
	rng.z = _mix32(rng.y ^ 0x5A5A5A5A)
	rng.w = _mix32(rng.z ^ 0x3C3C3C3C)
	if (rng.x | rng.y | rng.z | rng.w) == 0:
		rng.w = 1
	rng.cursor = 0
	return rng


# The single bootstrap-entropy call site in the game (PR-C, M9). A
# throwaway RandomNumberGenerator, seeded from the wall clock by
# randomize(), picks mission seeds ONLY. It never draws for the sim: every
# sim draw goes through a DeterministicRng instance seeded from the picked
# seed, so a stored seed still reproduces the mission exactly.
static func random_seed() -> int:
	var picker := RandomNumberGenerator.new()
	picker.randomize()
	return picker.randi_range(1, 2147483647)


static func from_state(d: Dictionary) -> DeterministicRng:
	var rng := DeterministicRng.new()
	rng.x = int(d.get("x", 123456789)) & U32_MASK
	rng.y = int(d.get("y", 362436069)) & U32_MASK
	rng.z = int(d.get("z", 521288629)) & U32_MASK
	rng.w = int(d.get("w", 88675123)) & U32_MASK
	if (rng.x | rng.y | rng.z | rng.w) == 0:
		rng.w = 1
	rng.cursor = maxi(0, int(d.get("cursor", 0)))
	return rng


func to_state() -> Dictionary:
	return {
		"x": x,
		"y": y,
		"z": z,
		"w": w,
		"cursor": cursor,
	}


func next_u32() -> int:
	var t: int = (x ^ ((x << 11) & U32_MASK)) & U32_MASK
	x = y
	y = z
	z = w
	w = (w ^ (w >> 19) ^ t ^ (t >> 8)) & U32_MASK
	cursor += 1
	return w


func next_int(bound: int) -> int:
	if bound <= 0:
		return 0
	return next_u32() % bound


func next_range(min_val: int, max_val: int) -> int:
	if max_val <= min_val:
		return min_val
	return min_val + next_int(max_val - min_val + 1)


func next_float() -> float:
	return float(next_u32()) / U32_DIVISOR


func state_sha256() -> String:
	return ReplayManifest.canonical(to_state()).sha256_text()
