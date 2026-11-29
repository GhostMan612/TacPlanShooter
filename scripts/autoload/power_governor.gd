# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PowerGovernor
extends RefCounted


const LOW_BATTERY_PCT := 30
const CRITICAL_BATTERY_PCT := 15
const MAX_HIGH_REFRESH_CAP := 120


static func compute_visual_budget(
	is_execution: bool,
	battery_pct: int,
	is_plugged: bool,
	battery_saver_pref: bool,
	high_refresh_pref: bool,
	display_hz: float = 60.0
) -> Dictionary:
	if not is_execution:
		return {"max_fps": SimConstants.PLANNING_FPS_CAP, "vfx_scale": 0.5, "tier": &"planning"}
	if battery_pct >= 0 and not is_plugged:
		if battery_pct < CRITICAL_BATTERY_PCT:
			return {"max_fps": 30, "vfx_scale": 0.35, "tier": &"critical_saver"}
		if battery_pct < LOW_BATTERY_PCT or battery_saver_pref:
			return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	elif battery_saver_pref:
		return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	if high_refresh_pref and (is_plugged or battery_pct < 0 or battery_pct >= 50):
		var hz_cap := clampi(int(round(display_hz)), SimConstants.EXECUTION_FPS_CAP, MAX_HIGH_REFRESH_CAP)
		return {"max_fps": hz_cap, "vfx_scale": 1.0, "tier": &"high_refresh"}
	return {"max_fps": SimConstants.EXECUTION_FPS_CAP, "vfx_scale": 1.0, "tier": &"nominal"}
