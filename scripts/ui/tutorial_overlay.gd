# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TutorialOverlay
extends CanvasLayer


signal tutorial_closed

const STEPS: Array[String] = [
	"Select R1. Tap a destination in 2.5D or hold the unit and draw in 2D.",
	"Tap a waypoint and assign Go-Code ALPHA to sync your entry.",
	"Try MAP, EYE, or the rotation arrows to inspect the building.",
	"Tap EXECUTE, then hit ALPHA when your team stacks up.",
	"Select an operative and tap a cell to redirect. REL AI resumes the plan.",
]
const SETTINGS_PATH := "user://settings.json"


var step: int = 0
var active: bool = false
var _panel: PanelContainer = null
var _label: Label = null
var _skip_button: Button = null
var _settings: Dictionary = {}


func _ready() -> void:
	layer = 12
	_settings = _load_settings()
	active = not bool(_settings.get("tutorial_completed", false))
	if active:
		_build()
		_set_step(0)


func _load_settings() -> Dictionary:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return {}
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func _save_settings() -> void:
	_settings["tutorial_completed"] = true
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_settings))
		f.close()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "TutorialCallout"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.12, 0.82)
	sb.set_corner_radius_all(10)
	sb.border_color = Color(0.18, 0.83, 0.75, 0.8)
	sb.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var row := HBoxContainer.new()
	_panel.add_child(row)
	_label = Label.new()
	_label.name = "TutorialText"
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color(0.88, 0.95, 1.0))
	row.add_child(_label)
	var skip := Button.new()
	skip.name = "TutorialSkip"
	skip.text = "SKIP"
	skip.custom_minimum_size = Vector2(116.0, 80.0)
	skip.add_theme_font_size_override("font_size", 22)
	skip.pressed.connect(skip_tutorial)
	_skip_button = skip
	row.add_child(skip)
	place(Rect2(8.0, 140.0, get_viewport().get_visible_rect().size.x - 16.0, 90.0))


func place(rect: Rect2) -> void:
	if _panel != null:
		_panel.position = rect.position
		_panel.size = rect.size


func _set_step(next_step: int) -> void:
	step = clampi(next_step, 0, STEPS.size() - 1)
	if _label != null:
		_label.text = "TUTORIAL %d/5  |  %s" % [step + 1, STEPS[step]]


func notify_route() -> void:
	if active and step == 0:
		_set_step(1)


func notify_gocode() -> void:
	if active and step == 1:
		_set_step(2)


func notify_camera() -> void:
	if active and step == 2:
		_set_step(3)


func notify_execution() -> void:
	if active and step == 3:
		_set_step(4)


func notify_tapin() -> void:
	if active and step == 4:
		_finish()


func notify_mission_end() -> void:
	if active:
		_finish()


func _finish() -> void:
	active = false
	_save_settings()
	if _panel != null:
		_panel.visible = false
	if _skip_button != null:
		_skip_button.visible = false
	tutorial_closed.emit()


func skip_tutorial() -> void:
	_finish()
