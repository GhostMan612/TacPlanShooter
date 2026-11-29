# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name HudLayoutProfile
extends RefCounted


const MIN_WAYPOINT_SCALE := 1.0
const MAX_WAYPOINT_SCALE := 2.5
const MIN_CONNECTOR_PX := 2.5
const MAX_CONNECTOR_PX := 6.0
const MIN_HUD_SCALE := 0.85
const MAX_HUD_SCALE := 1.35
const MIN_HUD_OPACITY := 0.55
const MAX_HUD_OPACITY := 1.0

var hand_side: String = "right"
var button_scale: float = 1.0
var opacity: float = 0.92


static func from_settings(settings: Dictionary) -> HudLayoutProfile:
	var p := HudLayoutProfile.new()
	var hs := String(settings.get("hud_hand_side", "right"))
	p.hand_side = "left" if hs == "left" else "right"
	p.button_scale = clampf(float(settings.get("hud_button_scale", 1.0)), MIN_HUD_SCALE, MAX_HUD_SCALE)
	p.opacity = clampf(float(settings.get("hud_opacity", 0.92)), MIN_HUD_OPACITY, MAX_HUD_OPACITY)
	return p


static func waypoint_scale(camera_zoom: float) -> float:
	return clampf(1.0 / maxf(camera_zoom, 0.05), MIN_WAYPOINT_SCALE, MAX_WAYPOINT_SCALE)


static func connector_width_px(camera_zoom: float, base_px: float = 3.0) -> float:
	return clampf(base_px / maxf(camera_zoom, 0.05), MIN_CONNECTOR_PX, MAX_CONNECTOR_PX)


static func floor_tint(color: Color, floor_idx: int, active_floor: int) -> Color:
	if floor_idx == active_floor:
		return color
	return Color(color.r * 0.65, color.g * 0.65, color.b * 0.65, color.a * 0.32)


func dock_rect(viewport_size: Vector2, bar_width: float, bar_height: float, margin_px: float = 12.0, bottom_inset: float = 0.0) -> Rect2:
	var w := clampf(bar_width * button_scale, 120.0, maxf(120.0, viewport_size.x - margin_px * 2.0))
	var h := clampf(bar_height * button_scale, 44.0, 220.0)
	var x := margin_px if hand_side == "left" else maxf(margin_px, viewport_size.x - margin_px - w)
	var y := maxf(margin_px, viewport_size.y - bottom_inset - margin_px - h)
	return Rect2(Vector2(x, y), Vector2(w, h))
