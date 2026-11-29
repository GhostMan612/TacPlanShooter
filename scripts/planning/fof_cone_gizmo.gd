# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name FofConeGizmo
extends Node2D


signal bearing_selected(deg: int)


const RADIUS_PX: float = 34.0
const HALF_ARC_RAD: float = deg_to_rad(30.0)


var active_cell: Vector2i = RoutePlanner.NO_CELL
var bearing_deg: int = -1
var cone_color: Color = Color(0.25, 0.85, 1.0, 0.35)


func set_target(cell: Vector2i, p_bearing_deg: int) -> void:
	active_cell = cell
	bearing_deg = p_bearing_deg
	visible = cell != RoutePlanner.NO_CELL
	position = GridUtil.cell_center_px(cell) if visible else Vector2.ZERO
	queue_redraw()


func snap_bearing_from_world(world_px: Vector2) -> int:
	if active_cell == RoutePlanner.NO_CELL:
		return -1
	var delta := world_px - position
	if delta.length() < 8.0:
		return -1
	var deg := int(round(fposmod(rad_to_deg(delta.angle()), 360.0) / 15.0) * 15.0) % 360
	bearing_deg = deg
	queue_redraw()
	bearing_selected.emit(deg)
	return deg


func _draw() -> void:
	if not visible or active_cell == RoutePlanner.NO_CELL or bearing_deg < 0:
		return
	var rad := deg_to_rad(float(bearing_deg))
	var pts := PackedVector2Array([Vector2.ZERO])
	var steps := 12
	for i in range(steps + 1):
		var a := rad - HALF_ARC_RAD + (2.0 * HALF_ARC_RAD) * float(i) / float(steps)
		pts.append(Vector2(cos(a), sin(a)) * RADIUS_PX)
	draw_colored_polygon(pts, cone_color)
	draw_line(Vector2.ZERO, Vector2(cos(rad), sin(rad)) * RADIUS_PX, Color(cone_color.r, cone_color.g, cone_color.b, 0.9), 1.6, false)
