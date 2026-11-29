# PHASE 1 IMPLEMENTATION BLUEPRINT — Replay Vault, Share Codes, Watch Mode & Scrub Unification (`CP-104`)

**Objective:** Complete Phase 2 of `WO-REPLAY-MANIFEST-PORTABILITY` (`CP-104A/B/C`):
1. Unify `PlanningRoot.scrub_replay_to_tick()` to replay through `ReplayPlayer.replay_into()` (closing the CP/cooldown/journal divergence).
2. Add `ReplayRecorder` (`scripts/planning/replay_recorder.gd`) and `ReplayStore` (`scripts/meta/replay_store.gd`) with atomic writes, truncated-file `.bak` quarantine without stderr `ERROR:`, and `TPREP1:` clipboard share codes.
3. Add `SAVE REPLAY` on `AarScreen` + dedicated `ReplaysScreen` (`scenes/replays.tscn`, `scripts/ui/replays_screen.gd`) + `REPLAYS` entry on `TitleScreen` + live `play_manifest()` playback on `PlanningRoot`.
4. Extend `tests/scene_smoke.gd` and `tests/replay_manifest_harness.gd`.

**Note:** Remember the 4-line Genesis header, ZERO `#` comments from line 5 onward in every `.gd` file, and ZERO untyped-to-typed `Array[T]` assignments.

---

## Step 1.1 — Create `scripts/planning/replay_recorder.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ReplayRecorder
extends RefCounted


static func capture(
	world: SimWorld,
	initial: MissionSnapshot,
	go_codes: Array,
	overrides: Array,
	map_id: String = "custom"
) -> ReplayManifest:
	if world == null or initial == null:
		return null
	if initial.captured_tick != 0 or world.tick < 1:
		return null
	var clean_id := ReplayManifest.safe_id(map_id)
	if clean_id.is_empty():
		clean_id = "op_replay"
	return ReplayManifest.create(world, initial, go_codes, overrides, clean_id)
```

---

## Step 1.2 — Create `scripts/meta/replay_store.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ReplayStore
extends RefCounted


const REPLAY_DIR := "user://replays"
const SHARE_PREFIX := "TPREP1:"


static func save_manifest(manifest: ReplayManifest, preferred_id: String = "", dir_path: String = REPLAY_DIR) -> Dictionary:
	if manifest == null:
		return {"ok": false, "id": "", "path": "", "reason": "null_manifest"}
	var verdict := ReplayPlayer.verify(manifest)
	if not bool(verdict.get("ok", false)):
		return {"ok": false, "id": "", "path": "", "reason": "verify_failed:" + String(verdict.get("reason", ""))}
	DirAccess.make_dir_recursive_absolute(dir_path)
	var base_id := ReplayManifest.safe_id(preferred_id)
	if base_id.is_empty():
		base_id = ReplayManifest.safe_id("%s_t%d_%s" % [
			manifest.map_id if not manifest.map_id.is_empty() else "op",
			manifest.terminal_tick,
			manifest.final_state_hash.substr(0, 6),
		])
	if base_id.is_empty():
		base_id = "replay_01"
	var tmp_path := dir_path + "/" + base_id + ".tmp"
	var final_path := dir_path + "/" + base_id + ".json"
	var payload := ReplayManifest.canonical(manifest.to_dict())
	if payload.length() > ReplayManifest.MAX_BYTES:
		return {"ok": false, "id": base_id, "path": "", "reason": "too_large"}
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "id": base_id, "path": "", "reason": "write_open_failed"}
	f.store_string(payload)
	f.close()
	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(final_path))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(final_path))
	if err != OK:
		var fw := FileAccess.open(final_path, FileAccess.WRITE)
		if fw == null:
			return {"ok": false, "id": base_id, "path": "", "reason": "rename_failed"}
		fw.store_string(payload)
		fw.close()
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	return {"ok": true, "id": base_id, "path": final_path, "reason": ""}


static func load_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "manifest": null, "reason": "missing_file"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "manifest": null, "reason": "read_open_failed"}
	var raw := f.get_as_text()
	f.close()
	return parse_and_validate_text(raw, path)


static func parse_and_validate_text(raw: String, quarantine_path: String = "") -> Dictionary:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty() or trimmed.length() > ReplayManifest.MAX_BYTES:
		_write_backup(quarantine_path, raw)
		return {"ok": false, "manifest": null, "reason": "size_out_of_bounds"}
	if not _looks_like_complete_json_object(trimmed):
		_write_backup(quarantine_path, raw)
		return {"ok": false, "manifest": null, "reason": "truncated_or_malformed_json"}
	var parsed: Variant = JSON.parse_string(trimmed)
	if typeof(parsed) != TYPE_DICTIONARY:
		_write_backup(quarantine_path, raw)
		return {"ok": false, "manifest": null, "reason": "json_not_dictionary"}
	var d: Dictionary = parsed as Dictionary
	var reasons := ReplayManifest.validate(d)
	if not reasons.is_empty():
		_write_backup(quarantine_path, raw)
		return {"ok": false, "manifest": null, "reason": ",".join(reasons)}
	var manifest := ReplayManifest.from_dict(d)
	if not manifest.integrity_ok():
		_write_backup(quarantine_path, raw)
		return {"ok": false, "manifest": null, "reason": "integrity_hash"}
	return {"ok": true, "manifest": manifest, "reason": ""}


static func list_manifests(dir_path: String = REPLAY_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var files := DirAccess.get_files_at(dir_path)
	var names: Array[String] = []
	for fn in files:
		var s := String(fn)
		if s.ends_with(".json"):
			names.append(s)
	names.sort()
	for fn in names:
		var full := dir_path + "/" + fn
		var res := load_manifest(full)
		var id := fn.get_basename()
		if bool(res.get("ok", false)):
			var m: ReplayManifest = res["manifest"]
			out.append({
				"id": id,
				"path": full,
				"map_id": m.map_id,
				"ticks": m.terminal_tick,
				"verified": true,
				"reason": "",
				"manifest": m,
			})
		else:
			out.append({
				"id": id,
				"path": full,
				"map_id": "CORRUPT",
				"ticks": 0,
				"verified": false,
				"reason": String(res.get("reason", "invalid")),
				"manifest": null,
			})
	return out


static func delete_manifest(id: String, dir_path: String = REPLAY_DIR) -> bool:
	var clean := ReplayManifest.safe_id(id)
	if clean.is_empty():
		return false
	var path := dir_path + "/" + clean + ".json"
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


static func encode_share_string(manifest: ReplayManifest) -> String:
	if manifest == null:
		return ""
	var raw := ReplayManifest.canonical(manifest.to_dict())
	if raw.is_empty() or raw.length() > ReplayManifest.MAX_BYTES:
		return ""
	return SHARE_PREFIX + Marshalls.raw_to_base64(raw.to_utf8_buffer())


static func decode_share_string(code: String) -> Dictionary:
	var trimmed := code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX):
		return {"ok": false, "manifest": null, "reason": "bad_prefix"}
	if trimmed.length() > ReplayManifest.MAX_BYTES * 2:
		return {"ok": false, "manifest": null, "reason": "oversized_code"}
	var b64 := trimmed.substr(SHARE_PREFIX.length())
	if not _is_valid_base64(b64):
		return {"ok": false, "manifest": null, "reason": "invalid_base64"}
	var bytes := Marshalls.base64_to_raw(b64)
	if bytes.is_empty():
		return {"ok": false, "manifest": null, "reason": "empty_payload"}
	return parse_and_validate_text(bytes.get_string_from_utf8(), "")


static func _write_backup(path: String, raw: String) -> void:
	if path.is_empty():
		return
	var bf := FileAccess.open(path + ".bak", FileAccess.WRITE)
	if bf != null:
		bf.store_string(raw)
		bf.close()


static func _looks_like_complete_json_object(s: String) -> bool:
	if not s.begins_with("{") or not s.ends_with("}"):
		return false
	var depth := 0
	var in_str := false
	var escaped := false
	for i in range(s.length()):
		var ch := s.substr(i, 1)
		if escaped:
			escaped = false
			continue
		if in_str:
			if ch == "\\":
				escaped = true
			elif ch == "\"":
				in_str = false
			continue
		if ch == "\"":
			in_str = true
		elif ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
			if depth < 0:
				return false
	return not in_str and depth == 0


static func _is_valid_base64(s: String) -> bool:
	if s.length() == 0 or (s.length() % 4) != 0:
		return false
	for i in range(s.length()):
		var ch := s.substr(i, 1)
		var is_alpha := (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z")
		var is_num := (ch >= "0" and ch <= "9")
		if not (is_alpha or is_num or ch == "+" or ch == "/" or ch == "="):
			return false
	return true
```

---

## Step 1.3 — Create `scenes/replays.tscn` & `scripts/ui/replays_screen.gd`

### `scenes/replays.tscn`
```ini
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/ui/replays_screen.gd" id="1"]

[node name="ReplaysScreen" type="Control"]
script = ExtResource("1")
```

### `scripts/ui/replays_screen.gd`
```gdscript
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
```

---

## Step 1.4 — Exact Edits to Existing Files

### Edit A: `scripts/ui/screen_router.gd`
- **BEFORE:**
```gdscript
enum Stage { SPLASH, TITLE, LOADING, PREP, IN_MISSION, AAR, CAMPAIGN, SETTINGS, HQ, CREDITS, MAP_EDITOR, TWO_PLAYER }
```
- **AFTER:**
```gdscript
enum Stage { SPLASH, TITLE, LOADING, PREP, IN_MISSION, AAR, CAMPAIGN, SETTINGS, HQ, CREDITS, MAP_EDITOR, TWO_PLAYER, REPLAYS }
```
- **BEFORE:**
```gdscript
		Stage.TWO_PLAYER:
			return "res://scenes/two_player.tscn"
	return ""
```
- **AFTER:**
```gdscript
		Stage.TWO_PLAYER:
			return "res://scenes/two_player.tscn"
		Stage.REPLAYS:
			return "res://scenes/replays.tscn"
	return ""
```

### Edit B: `scripts/ui/title_screen.gd`
- **BEFORE:**
```gdscript
	_add(col, &"map_editor", "MAP EDITOR", _on_map_editor)
	_add(col, &"hq_armory", "HQ & ARMORY", _on_hq)
```
- **AFTER:**
```gdscript
	_add(col, &"map_editor", "MAP EDITOR", _on_map_editor)
	_add(col, &"replays", "REPLAYS", _on_replays)
	_add(col, &"hq_armory", "HQ & ARMORY", _on_hq)
```
- **BEFORE:**
```gdscript
func _on_map_editor() -> void:
	ScreenRouter.goto_stage(ScreenRouter.Stage.MAP_EDITOR)
```
- **AFTER:**
```gdscript
func _on_map_editor() -> void:
	ScreenRouter.goto_stage(ScreenRouter.Stage.MAP_EDITOR)


func _on_replays() -> void:
	ScreenRouter.goto_stage(ScreenRouter.Stage.REPLAYS)
```

### Edit C: `scripts/ui/aar_screen.gd`
- **BEFORE:**
```gdscript
signal replay_requested
signal next_mission_requested(next_path: String)

var result: Dictionary = {}
var scrubber: HSlider = null
var scrub_label: Label = null
var _bg_rect: ColorRect = null
```
- **AFTER:**
```gdscript
signal replay_requested
signal save_replay_requested
signal next_mission_requested(next_path: String)

var result: Dictionary = {}
var scrubber: HSlider = null
var scrub_label: Label = null
var save_status_label: Label = null
var _bg_rect: ColorRect = null
```
- **BEFORE:**
```gdscript
	var replay := UiKit.button("REPLAY", _on_replay, settings)
	col.add_child(replay)
```
- **AFTER:**
```gdscript
	var replay := UiKit.button("REPLAY", _on_replay, settings)
	col.add_child(replay)
	var save_btn := UiKit.button("SAVE REPLAY", _on_save_replay, settings)
	save_btn.name = "SaveReplayButton"
	col.add_child(save_btn)
	save_status_label = UiKit.caption("", pal)
	save_status_label.name = "SaveReplayStatus"
	col.add_child(save_status_label)
```
- **BEFORE:**
```gdscript
func _on_replay() -> void:
	if not replay_requested.get_connections().is_empty():
		replay_requested.emit()
	else:
		ScreenRouter.goto_stage(ScreenRouter.Stage.LOADING)
```
- **AFTER:**
```gdscript
func set_save_status(msg: String) -> void:
	if save_status_label != null:
		save_status_label.text = msg


func _on_replay() -> void:
	if not replay_requested.get_connections().is_empty():
		replay_requested.emit()
	else:
		ScreenRouter.goto_stage(ScreenRouter.Stage.LOADING)


func _on_save_replay() -> void:
	save_replay_requested.emit()
```

### Edit D: `scripts/planning/planning_root.gd`
1. Add member fields next to `_recorded_max_tick`:
   - **BEFORE:**
   ```gdscript
   var _recorded_max_tick: int = 0
   ```
   - **AFTER:**
   ```gdscript
   var _recorded_max_tick: int = 0
   var _last_manifest: ReplayManifest = null
   var _active_replay_manifest: ReplayManifest = null
   var _replay_events: Array[Dictionary] = []
   ```
2. Check incoming `"replay_manifest"` inside `_load_selected_map()` and `_ready()`:
   In `_ready()` right after `_set_phase_controls(false)` and `print(...)`:
   - **BEFORE:**
   ```gdscript
   	_apply_turn_controllability()
   	_set_phase_controls(false)
   	print("[TacPlan] planning map=%s size=%dx%d floors=%d" % [map_source, map.width_cells, map.height_cells, map.floor_count])
   ```
   - **AFTER:**
   ```gdscript
   	_apply_turn_controllability()
   	_set_phase_controls(false)
   	var incoming_replay: Variant = ScreenRouter.get_param("replay_manifest", null)
   	ScreenRouter.clear_param("replay_manifest")
   	if typeof(incoming_replay) == TYPE_DICTIONARY:
   		var rep_m := ReplayManifest.from_dict(incoming_replay as Dictionary)
   		if rep_m.integrity_ok():
   			play_manifest(rep_m)
   	print("[TacPlan] planning map=%s size=%dx%d floors=%d" % [map_source, map.width_cells, map.height_cells, map.floor_count])
   ```
   Also make sure `_load_selected_map()` checks `"replay_manifest"` BEFORE clearing or falling back, without consuming it early! Wait: since `_ready()` loads `play_manifest(rep_m)` AFTER `_rebuild_world()`, `play_manifest()` restores `rep_m.initial_snapshot` which already contains `map` and `floor_maps`! Update `map = world.map`, `_active_floor = 0`, `renderer.setup(world.map_on_floor(0))`, and `_load_mission_targets()` inside `play_manifest(manifest)`:
   ```gdscript
   func play_manifest(manifest: ReplayManifest) -> void:
   	if manifest == null or world == null:
   		return
   	_active_replay_manifest = manifest
   	_replay_events = ReplayPlayer.manifest_events(manifest)
   	world.restore_from_data(manifest.initial_snapshot)
   	map = world.map
   	_load_mission_targets()
   	_initial_snapshot = MissionSnapshot.capture(world)
   	_recorded_max_tick = manifest.terminal_tick
   	_active_floor = 0
   	if controller != null:
   		controller.routing_enabled = false
   		controller.controllable_ops.clear()
   		controller.map = world.map_on_floor(0)
   	if renderer != null:
   		renderer.setup(world.map_on_floor(0))
   	if fog != null:
   		fog.setup(map)
   		fog.reset_fog()
   	_sync_tokens()
   	if squad_hud != null:
   		squad_hud.refresh(world)
   	SimClock.start_execution()
   	_set_phase_controls(true)
   	_set_status("REPLAY ✓ · WATCHING (%d ticks)" % manifest.terminal_tick)
   ```
3. Feed `_replay_events` at exact `world.tick == t - 1` inside `_physics_process()` BEFORE `world.step()`:
   - **BEFORE:**
   ```gdscript
   		if lockstep != null and lockstep.session_active:
   			lockstep.process_tick(world)
   		for code in _pending_go_codes:
   			world.schedule_go_code(code)
   		_pending_go_codes.clear()
   ```
   - **AFTER:**
   ```gdscript
   		if _active_replay_manifest != null:
   			for re in _replay_events:
   				if int(re.get("tick", 0)) == world.tick + 1:
   					if String(re.get("kind", "")) == ReplayManifest.GO_CODE_KIND:
   						world.schedule_go_code(StringName(String(re.get("code", ""))))
   					else:
   						world.apply_override(OverrideCommand.from_dict(re.get("data", {})))
   		else:
   			if lockstep != null and lockstep.session_active:
   				lockstep.process_tick(world)
   			for code in _pending_go_codes:
   				world.schedule_go_code(code)
   			_pending_go_codes.clear()
   ```
   And if `_active_replay_manifest != null and world.tick >= _active_replay_manifest.terminal_tick`: trigger `_show_result(...)` safely once (checking `_result_view == null`)!
4. Capture `_last_manifest` in `_show_result()` and connect `save_replay_requested`:
   - **BEFORE:**
   ```gdscript
   	_recorded_max_tick = world.tick
   	var grading := MissionGrading.new().grade(world, complete)
   ```
   - **AFTER:**
   ```gdscript
   	_recorded_max_tick = world.tick
   	_last_manifest = ReplayRecorder.capture(world, _initial_snapshot, _recorded_go_codes, _recorded_overrides, map_source.get_file().get_basename())
   	var grading := MissionGrading.new().grade(world, complete)
   ```
   - **BEFORE:**
   ```gdscript
   	_result_view.replay_requested.connect(_on_replay_requested)
   	_result_view.next_mission_requested.connect(_on_next_mission)
   ```
   - **AFTER:**
   ```gdscript
   	_result_view.replay_requested.connect(_on_replay_requested)
   	_result_view.save_replay_requested.connect(_on_save_replay_requested)
   	_result_view.next_mission_requested.connect(_on_next_mission)
   ```
   Add `_on_save_replay_requested()`:
   ```gdscript
   func _on_save_replay_requested() -> void:
   	if _result_view == null:
   		return
   	if _last_manifest == null:
   		_result_view.set_save_status("NOTHING TO SAVE")
   		return
   	var res := ReplayStore.save_manifest(_last_manifest)
   	if bool(res.get("ok", false)):
   		_result_view.set_save_status("SAVED: " + String(res.get("id", "")))
   	else:
   		_result_view.set_save_status("SAVE REJECTED: " + String(res.get("reason", "error")))
   ```
5. Unify `scrub_replay_to_tick(target_tick: int)`:
   - **BEFORE:**
   ```gdscript
   	world.restore_from_data(_initial_snapshot.data)
   	world.go_code_stream = _recorded_go_codes.duplicate(true)
   	world.override_stream.clear()
   	for oc in _recorded_overrides:
   		world.override_stream.append(OverrideCommand.from_dict(oc.to_dict()))
   	if fog != null:
   		fog.reset_fog()
   	if overlay != null:
   		overlay.reset()
   	if vfx != null:
   		vfx.clear()
   	var steps := clampi(target_tick, 0, _recorded_max_tick)
   	for i in range(steps):
   		world.step()
   ```
   - **AFTER:**
   ```gdscript
   	if fog != null:
   		fog.reset_fog()
   	if overlay != null:
   		overlay.reset()
   	if vfx != null:
   		vfx.clear()
   	var steps := clampi(target_tick, 0, _recorded_max_tick)
   	var evs := ReplayPlayer.events_for_scrub(_recorded_go_codes, _recorded_overrides)
   	ReplayPlayer.replay_into(world, _initial_snapshot.data, evs, steps)
   ```

### Edit E: `tests/scene_smoke.gd`
- **BEFORE:**
```gdscript
	"res://scenes/credits.tscn",
	"res://scenes/map_editor.tscn",
	"res://scenes/planning.tscn",
]
```
- **AFTER:**
```gdscript
	"res://scenes/credits.tscn",
	"res://scenes/map_editor.tscn",
	"res://scenes/replays.tscn",
	"res://scenes/planning.tscn",
]
```
- **BEFORE:**
```gdscript
	if inst is TitleScreen:
		var title := inst as TitleScreen
		_check(title.buttons.size() == 7, "title has 7 menu buttons")
		var enabled := 0
		for k in title.buttons.keys():
			var b: Button = title.buttons[k]
			_check(b.get_combined_minimum_size().y >= float(ThemeManager.TOUCH_MIN_STANDARD), "title button touch height " + String(k))
			if not b.disabled:
				enabled += 1
		_check(enabled == 7, "title enabled buttons = 7")
```
- **AFTER:**
```gdscript
	if inst is TitleScreen:
		var title := inst as TitleScreen
		_check(title.buttons.size() == 8, "title has 8 menu buttons")
		var enabled := 0
		for k in title.buttons.keys():
			var b: Button = title.buttons[k]
			_check(b.get_combined_minimum_size().y >= float(ThemeManager.TOUCH_MIN_STANDARD), "title button touch height " + String(k))
			if not b.disabled:
				enabled += 1
		_check(enabled == 8, "title enabled buttons = 8")
```

### Edit F: `tests/replay_manifest_harness.gd`
Add `_test_store_and_share_roundtrip()` testing `ReplayRecorder`, `ReplayStore.save_manifest()`, `ReplayStore.load_manifest()`, `.bak` quarantine on `"{\"truncated\":"` (using temporary path under `user://replays_test`), and `encode_share_string` / `decode_share_string`, then call it from `_run()` and clean up `user://replays_test`.

---

## Step 1.5 — Phase 1 Gates & Explicit Commit

1. Run **Recipe A** (`HYGIENE_COMMENTS=0`, `SIM_PURITY_BAD=0`).
2. Run **Recipe B** with `$ClassToken = "ReplayStore"`.
3. Run targeted: `C:\Godot\Godot_v4.0-stable_win64_console.exe --headless --path . --script res://tests/replay_manifest_harness.gd` and `res://tests/scene_smoke.tscn`.
4. Run full **Recipe C** (`18/18` suites + `verify_assets.py --game`).
5. Commit explicit paths ONLY:
   ```
   git add scripts/planning/replay_recorder.gd scripts/meta/replay_store.gd scripts/ui/replays_screen.gd scenes/replays.tscn scripts/ui/screen_router.gd scripts/ui/title_screen.gd scripts/ui/aar_screen.gd scripts/planning/planning_root.gd tests/scene_smoke.gd tests/replay_manifest_harness.gd
   git commit -m "feat(replay): ReplayVault, share codec, unified ReplayPlayer scrub and AAR save (CP-104)"
   ```
