# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ThemeRegistry
extends Object

const DEFAULT_ID: StringName = &"tactical_compound"
const REGISTRY_PATH := "res://addons/tacplanshooter_themes/registry.json"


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
	# m46: the builtin filter-override directory (filter/ under the
	# vendored themes addon) never existed, so only the user override
	# directory is consulted. _load_json_dict() returns {} for a missing
	# file, so a missing user override is a clean no-op.
	var ov := _load_json_dict(FILTER_USER_DIR + ReplayManifest.safe_id(target) + ".json")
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


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in _registry().get("themes", []):
		if typeof(entry) == TYPE_DICTIONARY:
			out.append(StringName(String((entry as Dictionary).get("id", ""))))
	if out.is_empty():
		out.append(DEFAULT_ID)
	return out


static func _entry(entries: Array, id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and String((entry as Dictionary).get("id", "")) == id:
			return entry as Dictionary
	return {}


static func _registry() -> Dictionary:
	var f := FileAccess.open(REGISTRY_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


static func _build(id: String, entry: Dictionary, textures: Dictionary) -> TilesetTheme:
	var t: Resource = ResourceLoader.load("res://scripts/tileset_theme.gd").new()
	t.theme_id = StringName(id)
	var floors: Array[Texture2D] = []
	for path in textures.get("floor", []):
		var tex := _tex(String(path))
		if tex != null:
			floors.append(tex)
	t.floor_tiles = floors
	t.floor_normal = _tex(String(textures.get("floor_normal", "")))
	t.wall_top_cap = _tex(String(textures.get("wall_top_cap", "")))
	var faces: Array[Texture2D] = []
	for path in textures.get("wall_face", []):
		var tex := _tex(String(path))
		if tex != null:
			faces.append(tex)
	t.wall_face_variants = faces
	t.wall_normal = _tex(String(textures.get("wall_normal", "")))
	t.wall_ao = _tex(String(textures.get("wall_ao", "")))
	var door_map: Dictionary = textures.get("doors", {})
	var resolved_doors := {}
	for key in door_map.keys():
		resolved_doors[StringName(String(key))] = _tex(String(door_map[key]))
	t.doors = resolved_doors
	t.props_atlas = _tex(String(textures.get("props_atlas", "")))
	var palette: Dictionary = entry.get("palette", {})
	var ambient := {}
	for key in palette.keys():
		var raw: Array = palette[key]
		ambient[String(key)] = Color(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))
	t.ambient_palette = ambient
	return t


static func _tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Texture2D
