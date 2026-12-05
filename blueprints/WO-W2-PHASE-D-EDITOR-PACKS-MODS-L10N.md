# Work Order: Wave 2 Phase D — Editor Thumbnails, `TPS2:` Share Packs, `filter/` Overrides, Seeding & Localization (`CP-108`)

> **Master Plan:** [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md)
> **Prerequisite:** `Phase C` (`CP-107`) PASSED.
> **Gate:** `CP-108` · **Required Marker:** `[W2_PHASE_D] RESULT PASS failures=0`
> **Layer Rules:** Reject malformed JSON with `JSON.new().parse()` (never `JSON.parse_string()` on hostile data) so `ci_gate.sh` sees zero `ERROR:` lines. Enforce zip-bomb `orig_len <= 262144` BEFORE `decompress()`. Concise explanatory comments are allowed per RULES.md §3.2 (Decision D-COMMENTS-01). Godot `4.7.2` syntax.

---

## 1. Deliverables Summary

1. **Create** `scripts/editor/map_thumbnail_renderer.gd` (`class_name MapThumbnailRenderer extends RefCounted`) — headless-safe CPU `Image` floorplan PNG generator (`cell_px = 4`, RGBA8) saving `<slug>.png` beside `<slug>.json`.
2. **Edit** `scripts/editor/custom_map_io.gd` and `scripts/editor/map_editor_screen.gd` — auto-save PNG thumbnails; add `"TPS2:"` (4-byte uncompressed length header + deflate + Base64) and `"TPSP2:"` multi-map campaign pack codecs with strict zip-bomb shield while keeping `"TPS1:"` 100% supported.
3. **Edit** `scripts/tileset_theme_registry.gd` — layer optional partial JSON overrides from `res://addons/tacplanshooter_themes/filter/<id>.json` and `user://theme_overrides/<id>.json` over base theme definitions.
4. **Create** `scripts/meta/seed_manager.gd` (`class_name SeedManager extends RefCounted`) — synchronous idempotent `seed_v1` starter custom map + PNG seeder (zero restart required).
5. **Create** `data/locales/en.json` and `scripts/ui/localization_catalog.gd` (`class_name LocalizationCatalog extends RefCounted`) — lightweight external JSON localization table with `en` fallback and `{token}` interpolation.
6. **Create** `tests/rea_wave2_phase_d_harness.gd` — full verification suite for `CP-108`.
7. **Edit** `.github/workflows/headless-ci.yml` and `blueprints/CHECKPOINTS.md`.

---

## 2. Step D1 — Create `C:/TacPlan Shooter/scripts/editor/map_thumbnail_renderer.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MapThumbnailRenderer
extends RefCounted


const MIN_PX := 32
const MAX_PX := 512


static func render_image(map: GreyboxMap, cell_px: int = 4) -> Image:
	if map == null or map.width_cells <= 0 or map.height_cells <= 0:
		return Image.create(MIN_PX, MIN_PX, false, Image.FORMAT_RGBA8)
	var step := clampi(cell_px, 2, 16)
	var w := clampi(map.width_cells * step, 4, MAX_PX)
	var h := clampi(map.height_cells * step, 4, MAX_PX)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color("#0B0F14")
	var floor_col := Color("#162231")
	var wall_col := Color("#475569")
	var door_col := Color("#F59E0B")
	var spawn_col := Color("#2DD4BF")
	var enemy_col := Color("#EF4444")
	var hostage_col := Color("#FACC15")
	var obj_col := Color("#22C55E")
	var switch_col := Color("#38BDF8")
	img.fill(bg)
	for y in range(map.height_cells):
		for x in range(map.width_cells):
			var c := Vector2i(x, y)
			var col := floor_col
			if map.door_cells.has(c):
				col = door_col
			elif map.solid_cells.has(c):
				col = wall_col
			img.fill_rect(Rect2i(x * step, y * step, step, step), col)
	for z in map.insertion_zones:
		for c_entry in z.get("cells", []):
			_paint_marker(img, map, CpuCommander._cell_from_entry(c_entry), step, spawn_col)
	for entry in map.ai_spawns:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, enemy_col)
	for entry in map.hostage_spawns:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, hostage_col)
	for entry in map.objectives:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, obj_col)
	for entry in map.switches:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, switch_col)
	return img


static func _paint_marker(img: Image, map: GreyboxMap, cell: Vector2i, step: int, col: Color) -> void:
	if not map.in_bounds(cell):
		return
	img.fill_rect(Rect2i(cell.x * step, cell.y * step, step, step), col)


static func thumbnail_path_for(map_json_path: String) -> String:
	if map_json_path.is_empty():
		return ""
	return map_json_path.get_basename() + ".png"


static func save_png_for_map(map_json_path: String, map: GreyboxMap, cell_px: int = 4) -> String:
	var png_path := thumbnail_path_for(map_json_path)
	if png_path.is_empty() or map == null:
		return ""
	var parent := png_path.get_base_dir()
	if not parent.is_empty():
		DirAccess.make_dir_recursive_absolute(parent)
	var img := render_image(map, cell_px)
	var buf := img.save_png_to_buffer()
	if buf.is_empty():
		return ""
	var f := FileAccess.open(png_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(buf)
	f.close()
	return png_path


static func load_texture_for_map(map_json_path: String) -> ImageTexture:
	var png_path := thumbnail_path_for(map_json_path)
	if png_path.is_empty() or not FileAccess.file_exists(png_path):
		return null
	var f := FileAccess.open(png_path, FileAccess.READ)
	if f == null:
		return null
	var buf := f.get_buffer(f.get_length())
	f.close()
	if buf.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(buf) != OK:
		return null
	return ImageTexture.create_from_image(img)
```

---

## 3. Step D2 — Upgrade `CustomMapIo` (`TPS2:` / `TPSP2:` + Thumbnails) & `MapEditorScreen`

### 3.1 Edit `C:/TacPlan Shooter/scripts/editor/custom_map_io.gd`

**Target:**
```gdscript
const SHARE_PREFIX := "TPS1:"
const MAX_SHARE_BYTES := 262144
const MAX_MAP_DIM := 128
const CUSTOM_DIR := "user://custom_maps"
```

**Replacement:**
```gdscript
const SHARE_PREFIX := "TPS1:"
const SHARE_PREFIX_V2 := "TPS2:"
const PACK_PREFIX_V2 := "TPSP2:"
const MAX_SHARE_BYTES := 262144
const MAX_PACK_MAPS := 16
const MAX_MAP_DIM := 128
const CUSTOM_DIR := "user://custom_maps"
```

**Target (`encode_share_code` through `save_named_map`):**
```gdscript
static func decode_share_code(code: String) -> GreyboxMap:
	var trimmed := code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX):
		return null
	if trimmed.length() > MAX_SHARE_BYTES:
		return null
	var payload := trimmed.substr(SHARE_PREFIX.length())
	if payload.is_empty() or not _is_valid_base64(payload):
		return null
	var raw := Marshalls.base64_to_raw(payload)
	if raw.is_empty() or raw.size() > MAX_SHARE_BYTES:
		return null
	var text := raw.get_string_from_utf8()
	if text.is_empty():
		return null
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	var parsed: Variant = j.data
	if typeof(parsed) != TYPE_DICTIONARY or not MapEditorValidator.has_import_shape(parsed):
		return null
	var loaded := MapLoader.from_data(parsed as Dictionary)
	if loaded.width_cells < 1 or loaded.height_cells < 1:
		return null
	if loaded.width_cells > MAX_MAP_DIM or loaded.height_cells > MAX_MAP_DIM:
		return null
	return loaded


static func list_custom_maps(dir_path: String = CUSTOM_DIR) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var files := DirAccess.get_files_at(dir_path)
	var sorted: Array[String] = []
	for f in files:
		if String(f).ends_with(".json"):
			sorted.append(dir_path + "/" + String(f))
	sorted.sort()
	return sorted


static func save_named_map(slug: String, map: GreyboxMap, dir_path: String = CUSTOM_DIR) -> String:
	if map == null:
		return ""
	DirAccess.make_dir_recursive_absolute(dir_path)
	var clean := ReplayManifest.safe_id(slug)
	if clean.is_empty():
		clean = "custom_map"
	var path := dir_path + "/" + clean + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(map.to_dict()))
	f.close()
	return path
```

**Replacement:**
```gdscript
static func encode_share_code_v2(map: GreyboxMap) -> String:
	if map == null:
		return ""
	if map.width_cells < 1 or map.height_cells < 1 or map.width_cells > MAX_MAP_DIM or map.height_cells > MAX_MAP_DIM:
		return ""
	var raw_bytes := JSON.stringify(map.to_dict()).to_utf8_buffer()
	if raw_bytes.is_empty() or raw_bytes.size() > MAX_SHARE_BYTES:
		return ""
	return SHARE_PREFIX_V2 + _deflate_pack_bytes(raw_bytes)


static func encode_mission_pack(maps: Array, pack_title: String = "Custom Pack") -> String:
	if maps.is_empty() or maps.size() > MAX_PACK_MAPS:
		return ""
	var items: Array = []
	for entry in maps:
		var gm := entry as GreyboxMap
		if gm == null or gm.width_cells < 1 or gm.height_cells < 1 or gm.width_cells > MAX_MAP_DIM or gm.height_cells > MAX_MAP_DIM:
			return ""
		items.append(gm.to_dict())
	var payload := {"schema": 2, "title": pack_title.left(64), "maps": items}
	var raw_bytes := JSON.stringify(payload).to_utf8_buffer()
	if raw_bytes.is_empty() or raw_bytes.size() > MAX_SHARE_BYTES:
		return ""
	return PACK_PREFIX_V2 + _deflate_pack_bytes(raw_bytes)


static func decode_mission_pack(code: String) -> Dictionary:
	var trimmed := code.strip_edges()
	if not trimmed.begins_with(PACK_PREFIX_V2) or trimmed.length() > MAX_SHARE_BYTES:
		return {}
	var text := _inflate_unpack_text(trimmed.substr(PACK_PREFIX_V2.length()))
	if text.is_empty():
		return {}
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = j.data
	if int(d.get("schema", 0)) != 2:
		return {}
	var raw_maps: Variant = d.get("maps", [])
	if typeof(raw_maps) != TYPE_ARRAY or (raw_maps as Array).is_empty() or (raw_maps as Array).size() > MAX_PACK_MAPS:
		return {}
	var loaded: Array[GreyboxMap] = []
	for rm in (raw_maps as Array):
		if typeof(rm) != TYPE_DICTIONARY or not MapEditorValidator.has_import_shape(rm):
			return {}
		var gm := MapLoader.from_data(rm as Dictionary)
		if gm.width_cells < 1 or gm.height_cells < 1 or gm.width_cells > MAX_MAP_DIM or gm.height_cells > MAX_MAP_DIM:
			return {}
		loaded.append(gm)
	return {"title": String(d.get("title", "Custom Pack")), "maps": loaded}


static func decode_share_code(code: String) -> GreyboxMap:
	var trimmed := code.strip_edges()
	if trimmed.length() > MAX_SHARE_BYTES:
		return null
	var text := ""
	if trimmed.begins_with(SHARE_PREFIX_V2):
		text = _inflate_unpack_text(trimmed.substr(SHARE_PREFIX_V2.length()))
	elif trimmed.begins_with(SHARE_PREFIX):
		var payload := trimmed.substr(SHARE_PREFIX.length())
		if payload.is_empty() or not _is_valid_base64(payload):
			return null
		var raw := Marshalls.base64_to_raw(payload)
		if raw.is_empty() or raw.size() > MAX_SHARE_BYTES:
			return null
		text = raw.get_string_from_utf8()
	else:
		return null
	if text.is_empty():
		return null
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	var parsed: Variant = j.data
	if typeof(parsed) != TYPE_DICTIONARY or not MapEditorValidator.has_import_shape(parsed):
		return null
	var loaded := MapLoader.from_data(parsed as Dictionary)
	if loaded.width_cells < 1 or loaded.height_cells < 1:
		return null
	if loaded.width_cells > MAX_MAP_DIM or loaded.height_cells > MAX_MAP_DIM:
		return null
	return loaded


static func _deflate_pack_bytes(raw_bytes: PackedByteArray) -> String:
	var n := raw_bytes.size()
	var header := PackedByteArray([(n >> 24) & 0xFF, (n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF])
	var comp := raw_bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var packet := PackedByteArray()
	packet.append_array(header)
	packet.append_array(comp)
	return Marshalls.raw_to_base64(packet)


static func _inflate_unpack_text(payload: String) -> String:
	if payload.is_empty() or not _is_valid_base64(payload):
		return ""
	var packet := Marshalls.base64_to_raw(payload)
	if packet.size() < 5 or packet.size() > MAX_SHARE_BYTES:
		return ""
	var orig_len := (int(packet[0]) << 24) | (int(packet[1]) << 16) | (int(packet[2]) << 8) | int(packet[3])
	if orig_len <= 0 or orig_len > MAX_SHARE_BYTES:
		return ""
	var decompressed := packet.slice(4).decompress(orig_len, FileAccess.COMPRESSION_DEFLATE)
	if decompressed.size() != orig_len:
		return ""
	return decompressed.get_string_from_utf8()


static func list_custom_maps(dir_path: String = CUSTOM_DIR) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var files := DirAccess.get_files_at(dir_path)
	var sorted: Array[String] = []
	for f in files:
		if String(f).ends_with(".json"):
			sorted.append(dir_path + "/" + String(f))
	sorted.sort()
	return sorted


static func save_named_map(slug: String, map: GreyboxMap, dir_path: String = CUSTOM_DIR) -> String:
	if map == null:
		return ""
	DirAccess.make_dir_recursive_absolute(dir_path)
	var clean := ReplayManifest.safe_id(slug)
	if clean.is_empty():
		clean = "custom_map"
	var path := dir_path + "/" + clean + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(map.to_dict()))
	f.close()
	MapThumbnailRenderer.save_png_for_map(path, map)
	return path
```

### 3.2 Edit `C:/TacPlan Shooter/scripts/editor/map_editor_screen.gd`

**Target (`export_map`):**
```gdscript
	f.store_string(state.to_json())
	f.close()
	_set_status("EXPORTED: " + EXPORT_PATH)
	return true
```

**Replacement:**
```gdscript
	f.store_string(state.to_json())
	f.close()
	MapThumbnailRenderer.save_png_for_map(EXPORT_PATH, state.map)
	_set_status("EXPORTED: " + EXPORT_PATH)
	return true
```

---

## 4. Step D3 — Extend `C:/TacPlan Shooter/scripts/tileset_theme_registry.gd` with `filter/` Partial Override Layering

**Target (`for_id` through `_registry`):**
```gdscript
static func for_id(id: StringName) -> Resource:
	var data := _registry()
	var entries: Array = data.get("themes", [])
	var target := String(id)
	var selected := _entry(entries, target)
	if selected.is_empty():
		target = String(DEFAULT_ID)
		selected = _entry(entries, target)
	return _build(target, selected, data.get("textures", {}))
```

**Replacement:**
```gdscript
const FILTER_BUILTIN_DIR := "res://addons/tacplanshooter_themes/filter/"
const FILTER_USER_DIR := "user://theme_overrides/"


static func for_id(id: StringName) -> Resource:
	var data := _registry()
	var entries: Array = data.get("themes", [])
	var target := String(id)
	var selected := _entry(entries, target)
	if selected.is_empty():
		target = String(DEFAULT_ID)
		selected = _entry(entries, target)
	var merged_textures := (data.get("textures", {}) as Dictionary).duplicate(true)
	var merged_entry := selected.duplicate(true)
	for base_dir in [FILTER_BUILTIN_DIR, FILTER_USER_DIR]:
		var ov := _load_json_dict(base_dir + ReplayManifest.safe_id(target) + ".json")
		if not ov.is_empty():
			_merge_override_dict(merged_entry, merged_textures, ov)
	return _build(target, merged_entry, merged_textures)


static func apply_override_dict(base_entry: Dictionary, base_textures: Dictionary, override_data: Dictionary) -> Dictionary:
	var entry_copy := base_entry.duplicate(true)
	var tex_copy := base_textures.duplicate(true)
	_merge_override_dict(entry_copy, tex_copy, override_data)
	return {"entry": entry_copy, "textures": tex_copy}


static func _merge_override_dict(entry: Dictionary, textures: Dictionary, ov: Dictionary) -> void:
	if ov.has("palette") and typeof(ov["palette"]) == TYPE_DICTIONARY:
		var pal: Dictionary = entry.get("palette", {}).duplicate(true)
		var ov_pal: Dictionary = ov["palette"]
		for k in ov_pal.keys():
			pal[k] = ov_pal[k]
		entry["palette"] = pal
	if ov.has("textures") and typeof(ov["textures"]) == TYPE_DICTIONARY:
		var ov_tex: Dictionary = ov["textures"]
		for tk in ov_tex.keys():
			textures[tk] = ov_tex[tk]


static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data as Dictionary
```

---

## 5. Step D4 — Create `C:/TacPlan Shooter/scripts/meta/seed_manager.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SeedManager
extends RefCounted


const CURRENT_SEED_VERSION := 1


static func ensure_seeded(target_dir: String = CustomMapIo.CUSTOM_DIR, force_version: int = CURRENT_SEED_VERSION) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(target_dir)
	var marker_path := target_dir + "/.seed_version"
	var installed := 0
	if FileAccess.file_exists(marker_path):
		var rf := FileAccess.open(marker_path, FileAccess.READ)
		if rf != null:
			installed = int(rf.get_as_text().strip_edges())
			rf.close()
	if installed >= force_version:
		return {"seeded": false, "version": installed, "created": [] as Array[String]}
	var created: Array[String] = []
	var specs := [
		{"slug": "starter_killhouse", "seed": 202601, "w": 16, "h": 12, "rooms": 4},
		{"slug": "starter_twin_vault", "seed": 202602, "w": 20, "h": 14, "rooms": 5},
	]
	for sp in specs:
		var slug := String(sp["slug"])
		var dest := target_dir + "/" + slug + ".json"
		if FileAccess.file_exists(dest):
			continue
		var gm := ProceduralMapGenerator.generate(int(sp["seed"]), int(sp["w"]), int(sp["h"]), int(sp["rooms"]))
		var saved := CustomMapIo.save_named_map(slug, gm, target_dir)
		if not saved.is_empty():
			created.append(saved)
	var wf := FileAccess.open(marker_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string(str(force_version))
		wf.close()
	return {"seeded": true, "version": force_version, "created": created}
```

---

## 6. Step D5 — Create `C:/TacPlan Shooter/data/locales/en.json` & `scripts/ui/localization_catalog.gd`

### 6.1 Create `C:/TacPlan Shooter/data/locales/en.json`

```json
{
  "hud.execute": "EXECUTE",
  "hud.reset": "RESET",
  "hud.scan_mode": "SCAN",
  "hud.status_template": "[A] {allies} ACTIVE | [E] {enemies} CONTACT",
  "scanner.unseen": "UNEXPLORED SECTOR",
  "grade.summary": "GRADE {letter} · SCORE {score}"
}
```

### 6.2 Create `C:/TacPlan Shooter/scripts/ui/localization_catalog.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name LocalizationCatalog
extends RefCounted


const DEFAULT_LOCALE := "en"
const BASE_DIR := "res://data/locales/"

var locale: String = DEFAULT_LOCALE
var _primary: Dictionary = {}
var _fallback: Dictionary = {}


static func load_for_locale(loc: String = DEFAULT_LOCALE) -> LocalizationCatalog:
	var cat := LocalizationCatalog.new()
	var clean := ReplayManifest.safe_id(loc)
	cat.locale = clean if not clean.is_empty() else DEFAULT_LOCALE
	cat._fallback = _read_locale_dict(BASE_DIR + DEFAULT_LOCALE + ".json")
	if cat.locale != DEFAULT_LOCALE:
		cat._primary = _read_locale_dict(BASE_DIR + cat.locale + ".json")
	else:
		cat._primary = cat._fallback
	return cat


static func from_dicts(primary_dict: Dictionary, fallback_dict: Dictionary, loc: String = DEFAULT_LOCALE) -> LocalizationCatalog:
	var cat := LocalizationCatalog.new()
	cat.locale = loc
	cat._primary = primary_dict.duplicate(true)
	cat._fallback = fallback_dict.duplicate(true)
	return cat


func tr_key(key: String, params: Dictionary = {}) -> String:
	var template := key
	if _primary.has(key):
		template = String(_primary[key])
	elif _fallback.has(key):
		template = String(_fallback[key])
	for pkey in params.keys():
		template = template.replace("{" + String(pkey) + "}", String(params[pkey]))
	return template


static func _read_locale_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data as Dictionary
```

---

## 7. Step D6 — Create `C:/TacPlan Shooter/tests/rea_wave2_phase_d_harness.gd`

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
	print("[W2_PHASE_D] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_thumbnail_renderer_and_save()
	_test_tps2_and_pack_codec()
	_test_theme_filter_merge_and_seed_and_l10n()
	print("[W2_PHASE_D] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_thumbnail_renderer_and_save() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [12, 6], "floor": 0}]
	var img := MapThumbnailRenderer.render_image(m, 4)
	_check(img.get_width() == 64 and img.get_height() == 48, "thumbnail dimensions 64x48 at 4px per cell")
	var test_dir := "user://w2_d_test_maps"
	var saved_path := CustomMapIo.save_named_map("phase_d_sample", m, test_dir)
	var png_path := MapThumbnailRenderer.thumbnail_path_for(saved_path)
	_check(not saved_path.is_empty() and FileAccess.file_exists(png_path), "save_named_map writes companion png")
	var tex := MapThumbnailRenderer.load_texture_for_map(saved_path)
	_check(tex != null and tex.get_width() == 64, "companion thumbnail reloads as ImageTexture")


func _test_tps2_and_pack_codec() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [12, 6], "floor": 0}]
	var v1 := CustomMapIo.encode_share_code(m)
	var v2 := CustomMapIo.encode_share_code_v2(m)
	_check(v1.begins_with("TPS1:") and v2.begins_with("TPS2:"), "TPS1 and TPS2 headers present")
	_check(v2.length() < v1.length(), "TPS2 compressed payload smaller than TPS1")
	var dec1 := CustomMapIo.decode_share_code(v1)
	var dec2 := CustomMapIo.decode_share_code(v2)
	_check(dec1 != null and dec2 != null and dec1.width_cells == dec2.width_cells, "both TPS1 and TPS2 decode identically")
	var bomb_hdr := PackedByteArray([0x05, 0xF5, 0xE0, 0xFF, 0x78, 0x9C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01])
	var bomb_code := "TPS2:" + Marshalls.raw_to_base64(bomb_hdr)
	_check(CustomMapIo.decode_share_code(bomb_code) == null, "zip-bomb length header rejected cleanly")
	var pack_code := CustomMapIo.encode_mission_pack([m, GreyboxMap.build_default()], "Two Stage Pack")
	var pack_out := CustomMapIo.decode_mission_pack(pack_code)
	_check(pack_code.begins_with("TPSP2:") and (pack_out.get("maps", []) as Array).size() == 2, "TPSP2 campaign pack roundtrips 2 maps")


func _test_theme_filter_merge_and_seed_and_l10n() -> void:
	var merged := ThemeRegistry.apply_override_dict(
		{"palette": {"bg": [0.1, 0.1, 0.1, 1.0], "ink": [1.0, 1.0, 1.0, 1.0]}},
		{"floor_normal": "base.png"},
		{"palette": {"bg": [0.2, 0.2, 0.2, 1.0]}}
	)
	var pal: Dictionary = merged["entry"]["palette"]
	_check(absf(float(pal["bg"][0]) - 0.2) < 0.001 and pal.has("ink"), "filter partial override preserves unspecified keys")
	var seed_dir := "user://w2_d_seed_test"
	var s1 := SeedManager.ensure_seeded(seed_dir, 999)
	var s2 := SeedManager.ensure_seeded(seed_dir, 999)
	_check(bool(s1["seeded"]) and (s1["created"] as Array).size() >= 2 and not bool(s2["seeded"]), "seed_vN runs once synchronously and skips repeat")
	var cat := LocalizationCatalog.load_for_locale("es")
	_check(cat.tr_key("grade.summary", {"letter": "S", "score": "100"}) == "GRADE S · SCORE 100", "locale catalog falls back to en and formats tokens")
```

---

## 8. Step D7 — CI & Checkpoint Wiring

1. Append to `.github/workflows/headless-ci.yml`:
```yaml
      - name: Wave 2 Phase D harness
        if: ${{ !cancelled() }}
        run: |
          timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/rea_wave2_phase_d_harness.gd 2>&1 | tee w2_phase_d.log || true
          bash tools/ci_gate.sh w2_phase_d.log "[W2_PHASE_D] RESULT PASS failures=0"
```
2. Update `CP-108` in `blueprints/CHECKPOINTS.md` after passing the Phase D harness + full regression battery.
