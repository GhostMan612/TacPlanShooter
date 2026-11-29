# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name CustomMapIo
extends RefCounted


const SHARE_PREFIX := "TPS1:"
const MAX_SHARE_BYTES := 262144
const MAX_MAP_DIM := 128
const CUSTOM_DIR := "user://custom_maps"


static func encode_share_code(map: GreyboxMap) -> String:
	if map == null:
		return ""
	if map.width_cells < 1 or map.height_cells < 1 or map.width_cells > MAX_MAP_DIM or map.height_cells > MAX_MAP_DIM:
		return ""
	var raw_json := JSON.stringify(map.to_dict())
	if raw_json.length() > MAX_SHARE_BYTES:
		return ""
	var b64 := Marshalls.raw_to_base64(raw_json.to_utf8_buffer())
	return SHARE_PREFIX + b64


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
