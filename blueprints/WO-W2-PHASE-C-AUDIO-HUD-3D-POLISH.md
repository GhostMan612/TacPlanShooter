# Work Order: Wave 2 Phase C — Audio Budgets, Touch HUD & 3D Polish (`CP-107`)

> **Master Plan:** [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md)
> **Prerequisite:** `Phase B` (`CP-106`) PASSED.
> **Gate:** `CP-107` · **Required Marker:** `[W2_PHASE_C] RESULT PASS failures=0`
> **Layer Rules:** Audio/UI/3D helpers never mutate `SimWorld` (`CP-052` CQS). Zero `#` comments below line 4 (`HYGIENE_COMMENTS=0`). Godot `4.0.4` syntax only.

---

## 1. Deliverables Summary

1. **Create** `scripts/audio/voice_budget_router.gd` (`class_name VoiceBudgetRouter extends RefCounted`) — `ESSENTIAL_MAX_VOICES = 8` vs `NON_ESSENTIAL_MAX_VOICES = 12` voice budgeting, non-repeating 5-variant ring selector, deterministic radio pitch jitter `[0.96, 1.04]`, and `EVNT` animation-keyframe audio table mapped to verified `res://assets/audio/*.wav` assets.
2. **Edit** `scripts/audio/tactical_audio.gd` — integrate `VoiceBudgetRouter` for pitch jitter, non-repeat variant cycling, voice admission, and `play_anim_event(event_id)`.
3. **Create** `scripts/ui/hud_layout_profile.gd` (`class_name HudLayoutProfile extends RefCounted`) — zoom-clamped waypoint scales (`[1.0, 2.5]`), connector stroke widths (`[2.5, 6.0]`), inactive-floor dimmed tinting, plus customizable touch ergonomics (`hud_hand_side`, `hud_button_scale`, `hud_opacity`).
4. **Edit** `scripts/ui/theme_manager.gd` and `scripts/ui/settings_screen.gd` — persist and expose `"LEFT-HANDED HUD"`, `"HUD SCALE"`, and `"HUD OPACITY"`.
5. **Create** `scripts/ui/combat_status_strip.gd` (`class_name CombatStatusStrip extends PanelContainer`) — collapsible `[A]` / `[E]` live portrait unit badge strip (strictly fog-filtered so hidden enemies never appear).
6. **Edit** `scripts/view3d/tactical_camera_3d.gd` and `scripts/view3d/room_ecosystem_3d.gd` — add `set_smooth_focus(point)` damped tracking (preserving instant `focus()`), per-room prop culling (`apply_room_culling()`), and emissive brightmap helper (`make_brightmap_material()`).
7. **Create** `tests/rea_wave2_phase_c_harness.gd` — full verification suite for `CP-107`.
8. **Edit** `.github/workflows/headless-ci.yml` and `blueprints/CHECKPOINTS.md`.

---

## 2. Step C1 — Create `C:/TacPlan Shooter/scripts/audio/voice_budget_router.gd`

```gdscript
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


static func next_pitch_scale(step_idx: int) -> float:
	var table: Array[float] = [0.96, 1.0, 1.03, 0.98, 1.04, 0.97, 1.02]
	return table[posmod(step_idx, table.size())]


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


static func resolve_anim_event(event_id: StringName) -> Dictionary:
	match event_id:
		&"footstep_light":
			return {"path": "res://assets/audio/sfx_dirt_debris.wav", "bus": &"TacticalSFX", "essential": false, "dur_ms": 180}
		&"footstep_heavy":
			return {"path": "res://assets/audio/sfx_dirt_debris.wav", "bus": &"TacticalSFX", "essential": false, "dur_ms": 220}
		&"pin_pull":
			return {"path": "res://assets/audio/sfx_ui_blip_01.wav", "bus": &"TacticalSFX", "essential": true, "dur_ms": 200}
		&"mag_out":
			return {"path": "res://assets/audio/sfx_door_locked.wav", "bus": &"TacticalSFX", "essential": false, "dur_ms": 200}
		&"mag_in":
			return {"path": "res://assets/audio/sfx_ui_blip_02.wav", "bus": &"TacticalSFX", "essential": true, "dur_ms": 200}
		&"door_charge_set":
			return {"path": "res://assets/audio/sfx_breach_c4.wav", "bus": &"TacticalSFX", "essential": true, "dur_ms": 900}
		&"switch_flip":
			return {"path": "res://assets/audio/sfx_ui_blip_03.wav", "bus": &"RadioComms", "essential": true, "dur_ms": 180}
		_:
			return {}
```

---

## 3. Step C2 — Edit `C:/TacPlan Shooter/scripts/audio/tactical_audio.gd`

**Target (fields):**
```gdscript
var bgm: Node = null
var _sfx_pool: Dictionary = {}
var _sfx_cursor: Dictionary = {}
```

**Replacement:**
```gdscript
var bgm: Node = null
var _sfx_pool: Dictionary = {}
var _sfx_cursor: Dictionary = {}
var _budget := VoiceBudgetRouter.new()
var _pitch_step: int = 0
```

**Target (`_play_path` + end of file):**
```gdscript
func _play_path(path: String, bus_name: StringName) -> void:
	if not is_inside_tree() or not ResourceLoader.exists(path):
		return
	var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream == null:
		return
	if not _sfx_pool.has(bus_name):
		var arr: Array[AudioStreamPlayer] = []
		for i in range(SFX_POOL_SLOTS):
			var p := AudioStreamPlayer.new()
			p.bus = String(bus_name)
			add_child(p)
			arr.append(p)
		_sfx_pool[bus_name] = arr
		_sfx_cursor[bus_name] = 0
	var pool: Array[AudioStreamPlayer] = _sfx_pool[bus_name]
	var idx: int = int(_sfx_cursor[bus_name]) % SFX_POOL_SLOTS
	var pl := pool[idx]
	_sfx_cursor[bus_name] = idx + 1
	pl.stream = stream
	pl.play()
```

**Replacement:**
```gdscript
func play_anim_event(event_id: StringName) -> bool:
	var spec := VoiceBudgetRouter.resolve_anim_event(event_id)
	if spec.is_empty():
		return false
	var essential := bool(spec.get("essential", false))
	var dur_ms := int(spec.get("dur_ms", 250))
	if not _budget.request_voice(Time.get_ticks_msec(), dur_ms, essential):
		return false
	_play_path(String(spec["path"]), spec["bus"] as StringName, essential)
	return true


func _play_path(path: String, bus_name: StringName, essential: bool = true) -> void:
	if not is_inside_tree() or not ResourceLoader.exists(path):
		return
	if not _budget.request_voice(Time.get_ticks_msec(), 300, essential):
		return
	var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream == null:
		return
	if not _sfx_pool.has(bus_name):
		var arr: Array[AudioStreamPlayer] = []
		for i in range(SFX_POOL_SLOTS):
			var p := AudioStreamPlayer.new()
			p.bus = String(bus_name)
			add_child(p)
			arr.append(p)
		_sfx_pool[bus_name] = arr
		_sfx_cursor[bus_name] = 0
	var pool: Array[AudioStreamPlayer] = _sfx_pool[bus_name]
	var idx: int = _budget.next_variant_index(bus_name, SFX_POOL_SLOTS, _pitch_step) - 1
	var pl := pool[posmod(idx, SFX_POOL_SLOTS)]
	_sfx_cursor[bus_name] = int(_sfx_cursor[bus_name]) + 1
	_pitch_step += 1
	if bus_name == &"RadioComms":
		pl.pitch_scale = VoiceBudgetRouter.next_pitch_scale(_pitch_step)
	else:
		pl.pitch_scale = 1.0
	pl.stream = stream
	pl.play()
```

---

## 4. Step C3 — Create `C:/TacPlan Shooter/scripts/ui/hud_layout_profile.gd`

```gdscript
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
```

---

## 5. Step C4 — Extend `ThemeManager` & `SettingsScreen` for Touch HUD Customization

### 5.1 Edit `C:/TacPlan Shooter/scripts/ui/theme_manager.gd`

**Target:**
```gdscript
static func default_settings() -> Dictionary:
	return {
		"theme": int(Style.DARK_TACTICAL),
		"large_touch": false,
		"master": 0.8,
		"bgm": 0.6,
		"sfx": 0.8,
		"radio": 0.7,
		"haptics": true,
	}
```

**Replacement:**
```gdscript
static func default_settings() -> Dictionary:
	return {
		"theme": int(Style.DARK_TACTICAL),
		"large_touch": false,
		"master": 0.8,
		"bgm": 0.6,
		"sfx": 0.8,
		"radio": 0.7,
		"haptics": true,
		"hud_hand_side": "right",
		"hud_button_scale": 1.0,
		"hud_opacity": 0.92,
	}
```

**Target (`load_settings` clamping):**
```gdscript
	out["large_touch"] = bool(out["large_touch"])
	out["haptics"] = bool(out["haptics"])
	for k in ["master", "bgm", "sfx", "radio"]:
		out[k] = clampf(float(out[k]), 0.0, 1.0)
	return out
```

**Replacement:**
```gdscript
	out["large_touch"] = bool(out["large_touch"])
	out["haptics"] = bool(out["haptics"])
	out["hud_hand_side"] = "left" if String(out.get("hud_hand_side", "right")) == "left" else "right"
	out["hud_button_scale"] = clampf(float(out.get("hud_button_scale", 1.0)), HudLayoutProfile.MIN_HUD_SCALE, HudLayoutProfile.MAX_HUD_SCALE)
	out["hud_opacity"] = clampf(float(out.get("hud_opacity", 0.92)), HudLayoutProfile.MIN_HUD_OPACITY, HudLayoutProfile.MAX_HUD_OPACITY)
	for k in ["master", "bgm", "sfx", "radio"]:
		out[k] = clampf(float(out[k]), 0.0, 1.0)
	return out
```

### 5.2 Edit `C:/TacPlan Shooter/scripts/ui/settings_screen.gd`

**Target:**
```gdscript
	var haptics := CheckButton.new()
	haptics.name = "Haptics"
	haptics.text = "HAPTIC FEEDBACK"
	haptics.custom_minimum_size = Vector2(0, ThemeManager.touch_min(theme_manager.accessible_scaling))
	haptics.button_pressed = bool(settings.get("haptics", true))
	haptics.toggled.connect(_on_haptics)
	col.add_child(haptics)
	col.add_child(UiKit.caption("Frame caps: %d FPS while planning, %d FPS during execution." % [SimConstants.PLANNING_FPS_CAP, SimConstants.EXECUTION_FPS_CAP], pal))
```

**Replacement:**
```gdscript
	var haptics := CheckButton.new()
	haptics.name = "Haptics"
	haptics.text = "HAPTIC FEEDBACK"
	haptics.custom_minimum_size = Vector2(0, ThemeManager.touch_min(theme_manager.accessible_scaling))
	haptics.button_pressed = bool(settings.get("haptics", true))
	haptics.toggled.connect(_on_haptics)
	col.add_child(haptics)
	var left_hud := CheckButton.new()
	left_hud.name = "LeftHandHud"
	left_hud.text = "LEFT-HANDED HUD DOCK"
	left_hud.custom_minimum_size = Vector2(0, ThemeManager.touch_min(theme_manager.accessible_scaling))
	left_hud.button_pressed = String(settings.get("hud_hand_side", "right")) == "left"
	left_hud.toggled.connect(_on_left_hand_hud)
	col.add_child(left_hud)
	col.add_child(UiKit.caption("HUD SCALE", pal, false))
	var hud_scale_sl := HSlider.new()
	hud_scale_sl.name = "HudScale"
	hud_scale_sl.min_value = HudLayoutProfile.MIN_HUD_SCALE
	hud_scale_sl.max_value = HudLayoutProfile.MAX_HUD_SCALE
	hud_scale_sl.step = 0.05
	hud_scale_sl.value = float(settings.get("hud_button_scale", 1.0))
	hud_scale_sl.custom_minimum_size = Vector2(0, 96)
	hud_scale_sl.value_changed.connect(_on_hud_scale)
	col.add_child(hud_scale_sl)
	col.add_child(UiKit.caption("HUD OPACITY", pal, false))
	var hud_op_sl := HSlider.new()
	hud_op_sl.name = "HudOpacity"
	hud_op_sl.min_value = HudLayoutProfile.MIN_HUD_OPACITY
	hud_op_sl.max_value = HudLayoutProfile.MAX_HUD_OPACITY
	hud_op_sl.step = 0.05
	hud_op_sl.value = float(settings.get("hud_opacity", 0.92))
	hud_op_sl.custom_minimum_size = Vector2(0, 96)
	hud_op_sl.value_changed.connect(_on_hud_opacity)
	col.add_child(hud_op_sl)
	col.add_child(UiKit.caption("Frame caps: %d FPS while planning, %d FPS during execution." % [SimConstants.PLANNING_FPS_CAP, SimConstants.EXECUTION_FPS_CAP], pal))
```

**Target (`_on_haptics` & `_persist`):**
```gdscript
func _on_haptics(on: bool) -> void:
	settings["haptics"] = on
	_persist()


func _persist() -> void:
	var s := ThemeManager.load_settings()
	for k in VOLUME_KEYS:
		s[k] = settings.get(k, s[k])
	s["haptics"] = bool(settings.get("haptics", true))
	ThemeManager.save_settings(s)
```

**Replacement:**
```gdscript
func _on_haptics(on: bool) -> void:
	settings["haptics"] = on
	_persist()


func _on_left_hand_hud(on: bool) -> void:
	settings["hud_hand_side"] = "left" if on else "right"
	_persist()


func _on_hud_scale(val: float) -> void:
	settings["hud_button_scale"] = clampf(val, HudLayoutProfile.MIN_HUD_SCALE, HudLayoutProfile.MAX_HUD_SCALE)
	_persist()


func _on_hud_opacity(val: float) -> void:
	settings["hud_opacity"] = clampf(val, HudLayoutProfile.MIN_HUD_OPACITY, HudLayoutProfile.MAX_HUD_OPACITY)
	_persist()


func _persist() -> void:
	var s := ThemeManager.load_settings()
	for k in VOLUME_KEYS:
		s[k] = settings.get(k, s[k])
	s["haptics"] = bool(settings.get("haptics", true))
	s["hud_hand_side"] = String(settings.get("hud_hand_side", "right"))
	s["hud_button_scale"] = float(settings.get("hud_button_scale", 1.0))
	s["hud_opacity"] = float(settings.get("hud_opacity", 0.92))
	ThemeManager.save_settings(s)
```

---

## 6. Step C5 — Create `C:/TacPlan Shooter/scripts/ui/combat_status_strip.gd`

```gdscript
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
		lines.append("[A%d] HP:%d STR:%d ROE:%d" % [o.id + 1, o.hp, o.stress, o.active_roe()])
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
```

---

## 7. Step C6 — Extend 3D Camera Spring & Room Culling

### 7.1 Edit `C:/TacPlan Shooter/scripts/view3d/tactical_camera_3d.gd`

**Target:**
```gdscript
var _hud: CanvasLayer = null
var _hud_buttons: Dictionary = {}
var _shake_amount: float = 0.0
```

**Replacement:**
```gdscript
var _hud: CanvasLayer = null
var _hud_buttons: Dictionary = {}
var _shake_amount: float = 0.0
var _smooth_target: Vector3 = Vector3.ZERO
var _has_smooth_target: bool = false
```

**Target (`_process`):**
```gdscript
	_current_pitch = lerpf(_current_pitch, -want_pitch, k)
	_current_distance = lerpf(_current_distance, distance, k)
	_shake_amount = maxf(0.0, _shake_amount - delta * 1.6)
	_apply()
```

**Replacement:**
```gdscript
	_current_pitch = lerpf(_current_pitch, -want_pitch, k)
	_current_distance = lerpf(_current_distance, distance, k)
	if _has_smooth_target:
		focus_point = focus_point.lerp(_smooth_target, clampf(k * 1.2, 0.0, 1.0))
		if focus_point.distance_to(_smooth_target) < 0.01:
			focus_point = _smooth_target
			_has_smooth_target = false
	_shake_amount = maxf(0.0, _shake_amount - delta * 1.6)
	_apply()
```

**Target (`focus`):**
```gdscript
func focus(point: Vector3) -> void:
	focus_point = point
```

**Replacement:**
```gdscript
func focus(point: Vector3) -> void:
	_has_smooth_target = false
	focus_point = point


func set_smooth_focus(point: Vector3) -> void:
	_smooth_target = point
	_has_smooth_target = true
```

### 7.2 Edit `C:/TacPlan Shooter/scripts/view3d/room_ecosystem_3d.gd`

**Target (`build` + `_populate`):**
```gdscript
			rooms[center] = {"archetype": archetype, "cells": cells}
			_populate(m, floor, cells, archetype)
```

**Replacement:**
```gdscript
			var spawned_props := _populate(m, floor, cells, archetype)
			rooms[center] = {"archetype": archetype, "cells": cells, "props": spawned_props, "floor": floor}
```

**Target (`_populate` signature & tail):**
```gdscript
func _populate(m: GreyboxMap, floor: int, cells: Array, archetype: int) -> void:
	var count := 0
	for c in cells:
```

**Replacement:**
```gdscript
func _populate(_m: GreyboxMap, floor: int, cells: Array, archetype: int) -> Array[MeshInstance3D]:
	var count := 0
	var spawned: Array[MeshInstance3D] = []
	for c in cells:
```

**Target (`_populate` tail):**
```gdscript
		inst.position = cell_to_world(c, floor) + Vector3(0.0, inst.scale.y * 0.5, 0.0)
		add_child(inst)
		count += 1
	prop_count += count
```

**Replacement:**
```gdscript
		inst.position = cell_to_world(c, floor) + Vector3(0.0, inst.scale.y * 0.5, 0.0)
		add_child(inst)
		spawned.append(inst)
		count += 1
	prop_count += count
	return spawned


func apply_room_culling(focus_world: Vector3, cull_radius_units: float = 42.0) -> int:
	var visible_props := 0
	for center_key in rooms.keys():
		var room_center := center_key as Vector2
		var room_dict: Dictionary = rooms[center_key]
		var fl := int(room_dict.get("floor", 0))
		var rw := Vector3(room_center.x * CELL_UNITS, float(fl) * FLOOR_RISE, room_center.y * CELL_UNITS)
		var show := Vector2(rw.x - focus_world.x, rw.z - focus_world.z).length() <= cull_radius_units
		for p in room_dict.get("props", []):
			var mi := p as MeshInstance3D
			if mi != null:
				mi.visible = show
				if show:
					visible_props += 1
	return visible_props


static func make_brightmap_material(albedo: Color, glow: Color, energy: float = 1.2) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = glow
	mat.emission_energy_multiplier = clampf(energy, 0.1, 4.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return mat
```

---

## 8. Step C7 — Create `C:/TacPlan Shooter/tests/rea_wave2_phase_c_harness.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[W2_PHASE_C] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_voice_budget_and_events()
	_test_hud_profile_and_status_strip()
	_test_room_culling_and_brightmap()
	print("[W2_PHASE_C] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_voice_budget_and_events() -> void:
	var router := VoiceBudgetRouter.new()
	var prev := router.next_variant_index(&"foot", 5, 0)
	var repeated := false
	for step_i in range(1, 20):
		var cur := router.next_variant_index(&"foot", 5, step_i)
		if cur == prev:
			repeated = true
		prev = cur
	_check(not repeated, "5-variant foley avoids immediate repeat")
	var admitted := 0
	for _i in range(25):
		if router.request_voice(1000, 500, false):
			admitted += 1
	_check(admitted == VoiceBudgetRouter.NON_ESSENTIAL_MAX_VOICES, "non-essential voice budget caps at 12")
	var ess_ok := router.request_voice(1000, 500, true)
	_check(ess_ok, "essential voice stays admitted when non-essential full")
	for ev in [&"footstep_light", &"pin_pull", &"mag_in", &"door_charge_set", &"switch_flip"]:
		var spec := VoiceBudgetRouter.resolve_anim_event(ev)
		_check(not spec.is_empty() and ResourceLoader.exists(String(spec["path"])), "anim event WAV exists: " + String(ev))


func _test_hud_profile_and_status_strip() -> void:
	_check(HudLayoutProfile.waypoint_scale(10.0) == 1.0, "waypoint scale lower clamp 1.0")
	_check(HudLayoutProfile.waypoint_scale(0.1) == 2.5, "waypoint scale upper clamp 2.5")
	_check(HudLayoutProfile.connector_width_px(0.1, 3.0) == 6.0, "connector width clamp 6.0")
	var dim := HudLayoutProfile.floor_tint(Color(1.0, 1.0, 1.0, 1.0), 1, 0)
	_check(dim.a < 0.5, "inactive floor tint dims cleanly")
	var prof := HudLayoutProfile.from_settings({"hud_hand_side": "left", "hud_button_scale": 1.2, "hud_opacity": 0.8})
	var dock := prof.dock_rect(Vector2(1080, 1920), 220, 80, 16.0, 24.0)
	_check(dock.position.x == 16.0, "left-hand HUD anchors on left edge")
	var m := GreyboxMap.build_default()
	var w := SimWorld.new()
	w.setup(m, 333)
	var cmds: Array[AgentCommand] = []
	w.add_operative(0, Vector2i(2, 6), cmds, 0)
	w.add_enemy(50, Vector2i(12, 6), &"patrol_sentry", 180.0, 0)
	w.overlay_set(&"fog", Vector2i(12, 6), 255)
	var strip_hidden := CombatStatusStrip.build_summary(w, 0)
	_check(int(strip_hidden["visible_enemies"]) == 0, "status strip hides fogged enemy")
	w.overlay_set(&"fog", Vector2i(12, 6), 0)
	var strip_vis := CombatStatusStrip.build_summary(w, 0)
	_check(int(strip_vis["visible_enemies"]) == 1, "status strip reveals clear-sight enemy")


func _test_room_culling_and_brightmap() -> void:
	var m := GreyboxMap.build_default()
	var eco := RoomEcosystem3D.new()
	eco.build(m, 0)
	var near_vis := eco.apply_room_culling(Vector3(6.0, 0.0, 8.0), 100.0)
	var culled_vis := eco.apply_room_culling(Vector3(500.0, 0.0, 500.0), 10.0)
	_check(near_vis >= culled_vis and culled_vis == 0, "room culling hides distant room props")
	var bmat := RoomEcosystem3D.make_brightmap_material(Color(0.1, 0.1, 0.1), Color(0.2, 0.9, 0.7), 1.4)
	_check(bmat.emission_enabled and bmat.emission_energy_multiplier >= 1.3, "brightmap emissive material enabled")
	eco.free()
```

---

## 9. Step C8 — CI & Checkpoint Wiring

1. Append to `.github/workflows/headless-ci.yml`:
```yaml
      - name: Wave 2 Phase C harness
        if: ${{ !cancelled() }}
        run: |
          timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/rea_wave2_phase_c_harness.gd 2>&1 | tee w2_phase_c.log || true
          bash tools/ci_gate.sh w2_phase_c.log "[W2_PHASE_C] RESULT PASS failures=0"
```
2. Update `CP-107` in `blueprints/CHECKPOINTS.md` after passing the Phase C harness + full regression battery.
