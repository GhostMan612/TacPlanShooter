# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name UiKit
extends RefCounted


const SIDE_MARGIN := 56
const TOP_MARGIN := 120
const BOTTOM_MARGIN := 72


static func build_screen(screen: Control, pal: Dictionary) -> VBoxContainer:
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_PASS
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.unique_name_in_owner = true
	bg.color = pal["bg"]
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bg)
	bg.owner = screen
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", SIDE_MARGIN)
	margin.add_theme_constant_override("margin_right", SIDE_MARGIN)
	margin.add_theme_constant_override("margin_top", TOP_MARGIN)
	margin.add_theme_constant_override("margin_bottom", BOTTOM_MARGIN)
	screen.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	return col


static func heading(text: String, pal: Dictionary, font_px: int = 72) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_px)
	l.add_theme_color_override("font_color", pal["accent"])
	return l


static func caption(text: String, pal: Dictionary, muted: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", pal["muted"] if muted else pal["ink"])
	return l


static func _default_a11y_name(text: String) -> String:
	var cleaned := text.replace("\n", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	return cleaned


static func set_accessibility(ctrl: Control, a11y_name: String, a11y_desc: String = "") -> void:
	if ctrl == null:
		return
	ctrl.accessibility_name = _default_a11y_name(a11y_name)
	if not a11y_desc.is_empty():
		ctrl.accessibility_description = a11y_desc


static func button(text: String, on_press: Callable, settings: Dictionary, a11y_desc: String = "") -> Button:
	var b := Button.new()
	b.text = text
	set_accessibility(b, text, a11y_desc)
	b.custom_minimum_size = Vector2(0, ThemeManager.touch_min(bool(settings.get("large_touch", false))))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	if bool(settings.get("haptics", false)):
		b.pressed.connect(Callable(Input, "vibrate_handheld").bind(12))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


static func spacer(height_px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height_px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func is_back_event(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel")


static func classify_axis_swipe(delta: Vector2, deadzone_px: float = 8.0) -> Vector2i:
	if absf(delta.x) <= deadzone_px and absf(delta.y) <= deadzone_px:
		return Vector2i.ZERO
	if absf(delta.x) >= absf(delta.y):
		return Vector2i(1 if delta.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if delta.y > 0.0 else -1)


static func safe_area_margins(viewport_size: Vector2) -> Dictionary:
	var zero := {"top": 0.0, "bottom": 0.0, "left": 0.0, "right": 0.0}
	if DisplayServer.get_name() == "headless":
		return zero
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if win_sz.x <= 0 or win_sz.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return zero
	var sx: float = viewport_size.x / float(win_sz.x)
	var sy: float = viewport_size.y / float(win_sz.y)
	return {
		"top": clampf(float(safe.position.y) * sy, 0.0, 64.0),
		"bottom": clampf(float(win_sz.y - (safe.position.y + safe.size.y)) * sy, 0.0, 64.0),
		"left": clampf(float(safe.position.x) * sx, 0.0, 64.0),
		"right": clampf(float(win_sz.x - (safe.position.x + safe.size.x)) * sx, 0.0, 64.0),
	}


static func foldable_content_margins(viewport_size: Vector2) -> Dictionary:
	var safe := safe_area_margins(viewport_size)
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var extra_side := 0.0
	if aspect > 0.72 and viewport_size.x > 920.0:
		extra_side = maxf(0.0, (viewport_size.x - 920.0) * 0.5)
	return {
		"left": maxi(SIDE_MARGIN, int(round(extra_side + float(safe["left"])))),
		"right": maxi(SIDE_MARGIN, int(round(extra_side + float(safe["right"])))),
		"top": TOP_MARGIN + int(round(float(safe["top"]))),
		"bottom": BOTTOM_MARGIN + int(round(float(safe["bottom"]))),
	}
