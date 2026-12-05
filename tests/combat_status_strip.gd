# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name CombatStatusStrip
extends PanelContainer


var expanded: bool = false
var _toggle_button: Button = null
var _details_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	add_child(col)
	_toggle_button = Button.new()
	_toggle_button.text = "[A] 0 OK | [E] 0 CONTACT"
	_toggle_button.pressed.connect(_on_toggle)
	col.add_child(_toggle_button)
	_details_label = Label.new()
	_details_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_label.visible = expanded
	col.add_child(_details_label)


func _on_toggle() -> void:
	expanded = not expanded
	if _details_label != null:
		_details_label.visible = expanded


static func build_summary(world: SimWorld, active_floor: int = 0, fog_checks: Dictionary = {}) -> Dictionary:
	if world == null:
		return {"header": "[A] 0 OK | [E] 0 CONTACT", "lines": [] as Array[String], "allies": 0, "visible_enemies": 0}
	var lines: Array[String] = []
	var allies := 0
	for o in world.operatives:
		if not o.is_alive():
			continue
		allies += 1
		# m54: the numeric ROE is gone; the strip shows the live string mode.
		lines.append("[A%d] HP:%d STR:%d ROE:%s" % [o.id + 1, o.hp, o.stress, String(CombatSystem.mode_of(o))])
	var visible_enemies := 0
	var enemy_ids: Array = world.enemy_actors.keys()
	enemy_ids.sort()
	for eid in enemy_ids:
		var e: SimOperative = world.enemy_actors[eid]
		if e == null or not e.is_alive():
			continue
		var cell := GridUtil.cell_of(e.pos)
		var is_visible := false
		if not fog_checks.is_empty():
			is_visible = bool(fog_checks.get(cell, false)) and e.floor_idx == active_floor
		else:
			is_visible = e.floor_idx == active_floor and world.overlay_get(&"fog", cell) == 0
		if is_visible:
			visible_enemies += 1
			var brain: EnemyAi = world.ai.enemies.get(e.id, null)
			var morale_val := brain.morale if brain != null else 50
			lines.append("[E%d] HP:%d MOR:%d" % [e.id, e.hp, morale_val])
	return {
		"header": "[A] %d ACTIVE | [E] %d CONTACT" % [allies, visible_enemies],
		"lines": lines,
		"allies": allies,
		"visible_enemies": visible_enemies,
	}


func refresh(world: SimWorld, active_floor: int = 0, fog_checks: Dictionary = {}) -> void:
	var summary := build_summary(world, active_floor, fog_checks)
	if _toggle_button != null:
		_toggle_button.text = String(summary["header"])
	if _details_label != null:
		var lines: Array[String] = summary["lines"]
		_details_label.text = "\n".join(lines)
		_details_label.visible = expanded and not lines.is_empty()
