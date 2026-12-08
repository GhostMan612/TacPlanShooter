# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name RuleTableLoader
extends RefCounted


# REA wave 2 item 17 (OpenXcom §A5, IDEAS-ONLY — GPL-3.0; fresh
# reimplementation from the behavioral description, never upstream code):
# one generic loader serves many rule tables. Later mods/overrides apply
# entry-by-entry (upsert); {"id": ..., "delete": true} removes an entry;
# typos throw — fail loudly on unknown keys.
#
# A table is Dictionary[id -> entry] where every entry carries its own
# "id". apply_overrides(base, allowed_keys, overrides, allow_new) returns
# {"ok": bool, "table": Dictionary, "errors": Array[String]}:
# - an unknown key in any override entry is an error; that entry is
#   skipped, ok is false, and the error is also push_error'd (loud in the
#   editor and in CI logs) — a typo is never a silent no-op.
# - an override for an id not in the base is an error unless allow_new.
# - "delete": true removes the entry; extra keys besides id/delete on a
#   delete entry are an error, and deleting an unknown id is an error.
# - "id" itself is the key and is never upserted as a field.
# The base table is never mutated: the result is a deep copy. Value types
# are NOT checked — the loader guards keys; per-table value validation is
# the caller's job (see ArmoryCatalog).
static func apply_overrides(base: Dictionary, allowed_keys: Array, overrides: Array, allow_new: bool = false) -> Dictionary:
	var table := _deep_copy_table(base)
	var errors: Array[String] = []
	for raw in overrides:
		if not (raw is Dictionary):
			errors.append("override entry is not a Dictionary: %s" % str(raw))
			continue
		errors.append_array(_apply_one(table, allowed_keys, raw as Dictionary, allow_new))
	for e in errors:
		push_error("[RuleTableLoader] %s" % e)
	return {"ok": errors.is_empty(), "table": table, "errors": errors}


static func _apply_one(table: Dictionary, allowed_keys: Array, entry: Dictionary, allow_new: bool) -> Array[String]:
	var entry_errors: Array[String] = []
	if not entry.has("id"):
		entry_errors.append("override entry has no 'id': %s" % str(entry))
		return entry_errors
	var id := StringName(String(entry["id"]))
	var is_delete := bool(entry.get("delete", false))
	if is_delete:
		for key in entry.keys():
			if String(key) != "id" and String(key) != "delete":
				entry_errors.append("delete entry for '%s' carries extra key '%s'" % [String(id), String(key)])
		if not table.has(id):
			entry_errors.append("delete targets unknown id '%s'" % String(id))
		elif entry_errors.is_empty():
			table.erase(id)
		return entry_errors
	for key in entry.keys():
		if String(key) == "id":
			continue
		if not allowed_keys.has(StringName(String(key))):
			entry_errors.append("unknown key '%s' in override for '%s'" % [String(key), String(id)])
	if not table.has(id) and not allow_new:
		entry_errors.append("override targets unknown id '%s' (typo? new ids need allow_new=true)" % String(id))
	if not entry_errors.is_empty():
		return entry_errors
	var target: Dictionary
	if table.has(id):
		target = table[id]
	else:
		target = {"id": String(id)}
		table[id] = target
	for key in entry.keys():
		if String(key) == "id":
			continue
		var v: Variant = entry[key]
		if v is Dictionary or v is Array:
			target[StringName(String(key))] = v.duplicate(true)
		else:
			target[StringName(String(key))] = v
	return entry_errors


static func _deep_copy_table(base: Dictionary) -> Dictionary:
	var out := {}
	for key in base.keys():
		var v: Variant = base[key]
		if v is Dictionary or v is Array:
			out[key] = v.duplicate(true)
		else:
			out[key] = v
	return out
