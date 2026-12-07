# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name VoiceBudgetRouter
extends RefCounted


const ESSENTIAL_MAX_VOICES := 8
const NON_ESSENTIAL_MAX_VOICES := 12

var _last_variant: Dictionary = {}
var _active_essential: Array[int] = []
var _active_non_essential: Array[int] = []


func next_variant_index(bank_key: StringName, variant_count: int, seed_step: int = 0) -> int:
	if variant_count <= 1:
		return 1
	var prev := int(_last_variant.get(bank_key, 0))
	var candidate := posmod(prev + 1 + posmod(seed_step, variant_count - 1), variant_count) + 1
	if candidate == prev:
		candidate = (prev % variant_count) + 1
	_last_variant[bank_key] = candidate
	return candidate


func request_voice(now_msec: int, duration_msec: int, essential: bool) -> bool:
	_prune_expired(now_msec)
	var exp := now_msec + clampi(duration_msec, 40, 8000)
	if essential:
		if _active_essential.size() >= ESSENTIAL_MAX_VOICES:
			_active_essential.pop_front()
		_active_essential.append(exp)
		return true
	if _active_essential.size() + _active_non_essential.size() >= ESSENTIAL_MAX_VOICES + NON_ESSENTIAL_MAX_VOICES:
		return false
	if _active_non_essential.size() >= NON_ESSENTIAL_MAX_VOICES:
		return false
	_active_non_essential.append(exp)
	return true


func _prune_expired(now_msec: int) -> void:
	var keep_e: Array[int] = []
	for t in _active_essential:
		if t > now_msec:
			keep_e.append(t)
	_active_essential = keep_e
	var keep_n: Array[int] = []
	for t2 in _active_non_essential:
		if t2 > now_msec:
			keep_n.append(t2)
	_active_non_essential = keep_n


func active_counts(now_msec: int) -> Dictionary:
	_prune_expired(now_msec)
	return {"essential": _active_essential.size(), "non_essential": _active_non_essential.size()}


# S11+S12: resolve_anim_event() deleted — it had no live caller since PR-J
# removed play_anim_event, and no animation system emits footstep/mag/pin
# events (verified: zero prod callers on main 4c6787fc; only the Phase C
# harness exercised the table). The events it mapped are dead, not
# unwired-to-a-player: footsteps have no emitter to wire. If animation
# events return, re-add the table with a real emitter, not a lookup.
