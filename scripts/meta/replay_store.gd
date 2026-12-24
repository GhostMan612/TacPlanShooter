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
	_normalize_parsed_numbers(d)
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


static func _normalize_parsed_numbers(d: Dictionary) -> void:
	var events: Variant = d.get("input_stream", null)
	if not (events is Array):
		return
	for item in events:
		if not (item is Dictionary):
			continue
		var ev := item as Dictionary
		ev["tick"] = int(ev.get("tick", 0))
		ev["seq"] = int(ev.get("seq", 0))
		var data: Variant = ev.get("data", null)
		if data is Dictionary:
			var od := data as Dictionary
			od["tick"] = int(od.get("tick", 0))
			od["op_id"] = int(od.get("op_id", -1))
			if od.has("target_floor"):
				od["target_floor"] = int(od.target_floor)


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
