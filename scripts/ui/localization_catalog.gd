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
