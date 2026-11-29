# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name CustomMapIo
extends RefCounted


const SHARE_PREFIX := "TPS1:"
const SHARE_PREFIX_V2 := "TPS2:"
const PACK_PREFIX_V2 := "TPSP2:"
const MAX_SHARE_BYTES := 262144
const MAX_PACK_MAPS := 16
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
