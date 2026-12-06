# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PowerGovernor
extends RefCounted


const LOW_BATTERY_PCT := 30
const CRITICAL_BATTERY_PCT := 15
const MAX_HIGH_REFRESH_CAP := 120
# PF-G (P-M9): thermal scale, shared with ThermalSource (autoload).
# 0 NORMAL, 1 ELEVATED, 2 WARNING, 3 CRITICAL. The stage-1 proxy only
# ever reports WARNING (it has no OS signal to distinguish CRITICAL);
# CRITICAL is reserved for the stage-2 Android PowerManager signal.
const THERMAL_WARNING := 2


# PF-G: thermal_state is the ThermalSource state (0 NORMAL by default,
# so every existing call site keeps its exact behaviour). The thermal
# tier is 30 FPS with reduced VFX; the caller additionally applies
# get_viewport().scaling_3d_scale = 0.75 (see SimClock._apply_fps_cap).
static func compute_visual_budget(
	is_execution: bool,
	battery_pct: int,
	is_plugged: bool,
	battery_saver_pref: bool,
	high_refresh_pref: bool,
	display_hz: float = 60.0,
	thermal_state: int = 0
) -> Dictionary:
	if not is_execution:
		return {"max_fps": SimConstants.PLANNING_FPS_CAP, "vfx_scale": 0.5, "tier": &"planning"}
	if battery_pct >= 0 and not is_plugged and battery_pct < CRITICAL_BATTERY_PCT:
		return {"max_fps": 30, "vfx_scale": 0.35, "tier": &"critical_saver"}
	# PF-G: thermal outranks eco / high_refresh / nominal and loses only
	# to critical_saver above (already 30 FPS) and the planning cap
	# (already 30 FPS). A plugged phone at 120 FPS with the high-refresh
	# pref is exactly the heat-soak case: no battery signal moves there,
	# so thermal must win over high_refresh.
	if thermal_state >= THERMAL_WARNING:
		return {"max_fps": 30, "vfx_scale": 0.35, "tier": &"thermal"}
	if battery_pct >= 0 and not is_plugged:
		if battery_pct < LOW_BATTERY_PCT or battery_saver_pref:
			return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	elif battery_saver_pref:
		return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	if high_refresh_pref and (is_plugged or battery_pct < 0 or battery_pct >= 50):
		var hz_cap := clampi(int(round(display_hz)), SimConstants.EXECUTION_FPS_CAP, MAX_HIGH_REFRESH_CAP)
		return {"max_fps": hz_cap, "vfx_scale": 1.0, "tier": &"high_refresh"}
	return {"max_fps": SimConstants.EXECUTION_FPS_CAP, "vfx_scale": 1.0, "tier": &"nominal"}
