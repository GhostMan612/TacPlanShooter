# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ReplaysScreen
extends Control


var settings: Dictionary = {}
var entries: Array[Dictionary] = []
var status_label: Label = null
var _pal: Dictionary = {}
var _list_box: VBoxContainer = null


func _ready() -> void:
	var tm := ThemeManager.apply_saved()
	settings = ThemeManager.load_settings()
	_pal = tm.palette()
	var col := UiKit.build_screen(self, _pal)
	col.add_child(UiKit.button("< BACK", _go_back, settings))
	col.add_child(UiKit.heading("REPLAY VAULT", _pal, 60))
	col.add_child(UiKit.caption("Deterministic hash-verified mission recordings (60 Hz input streams).", _pal))
	var import_btn := UiKit.button("IMPORT FROM CLIPBOARD", import_clipboard_replay, settings)
	import_btn.name = "ImportReplayButton"
	col.add_child(import_btn)
	status_label = UiKit.caption("Select a replay to watch or share.", _pal, false)
	status_label.name = "ReplayStatus"
	col.add_child(status_label)
	_list_box = VBoxContainer.new()
	_list_box.name = "ReplayList"
	_list_box.add_theme_constant_override("separation", 10)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_list_box)
	refresh_list()
	print("[TacPlan] screen=replays count=%d" % entries.size())


func refresh_list() -> void:
	entries = ReplayStore.list_manifests()
	if _list_box == null:
		return
	for child in _list_box.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = false
		child.name = "Retiring_" + str(child.get_instance_id())
		child.queue_free()
	if entries.is_empty():
		_list_box.add_child(UiKit.caption("No saved replays yet. Complete an operation and tap SAVE REPLAY in AAR.", _pal))
		return
	for entry in entries:
		_list_box.add_child(_entry_card(entry))


func _entry_card(entry: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var id := String(entry.get("id", ""))
	var verified := bool(entry.get("verified", false))
	var title := Label.new()
	title.text = "%s  [%s]" % [id.to_upper(), "VERIFIED" if verified else "INVALID"]
	title.add_theme_color_override("font_color", _pal["accent"] if verified else _pal["red"])
	box.add_child(title)
	var ticks := int(entry.get("ticks", 0))
	var meta := Label.new()
	meta.text = "Map: %s  ·  %d ticks (%.1fs)" % [String(entry.get("map_id", "?")), ticks, float(ticks) * SimWorld.DT]
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(meta)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var watch_btn := UiKit.button("WATCH", _on_watch.bind(entry), settings)
	watch_btn.name = "Watch_" + id
	watch_btn.disabled = not verified
	row.add_child(watch_btn)
	var copy_btn := UiKit.button("COPY CODE", _on_copy.bind(entry), settings)
	copy_btn.name = "Copy_" + id
	copy_btn.disabled = not verified
	row.add_child(copy_btn)
	var del_btn := UiKit.button("DELETE", _on_delete.bind(id), settings)
	del_btn.name = "Delete_" + id
	row.add_child(del_btn)
	box.add_child(row)
	return card


func _on_watch(entry: Dictionary) -> void:
	var m: ReplayManifest = entry.get("manifest", null)
	if m == null:
		return
	var verdict := ReplayPlayer.verify(m)
	if not bool(verdict.get("ok", false)):
		if status_label != null:
			status_label.text = "VERIFICATION REJECTED: " + String(verdict.get("reason", "mismatch"))
		return
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.clear_param("two_player_config")
	ScreenRouter.set_param("replay_manifest", m.to_dict())
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.REPLAYS))
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


func _on_copy(entry: Dictionary) -> void:
	var m: ReplayManifest = entry.get("manifest", null)
	if m == null:
		return
	var code := ReplayStore.encode_share_string(m)
	if code.is_empty():
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(code)
	if status_label != null:
		status_label.text = "Copied replay share code (%d chars)." % code.length()


func _on_delete(id: String) -> void:
	if ReplayStore.delete_manifest(id):
		if status_label != null:
			status_label.text = "Deleted replay: " + id
		refresh_list.call_deferred()


func import_clipboard_replay(override_code: String = "") -> bool:
	var raw := override_code
	if raw.is_empty() and DisplayServer.get_name() != "headless":
		raw = DisplayServer.clipboard_get()
	var res := ReplayStore.decode_share_string(raw)
	if not bool(res.get("ok", false)):
		if status_label != null:
			status_label.text = "IMPORT REJECTED: " + String(res.get("reason", "invalid"))
		return false
	var saved := ReplayStore.save_manifest(res["manifest"] as ReplayManifest)
	if not bool(saved.get("ok", false)):
		if status_label != null:
			status_label.text = "SAVE REJECTED: " + String(saved.get("reason", "verify"))
		return false
	if status_label != null:
		status_label.text = "Imported verified replay: " + String(saved.get("id", ""))
	refresh_list.call_deferred()
	return true


func _go_back() -> void:
	ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.is_back_event(event):
		_go_back()
