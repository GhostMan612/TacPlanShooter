# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ProgressionSave
extends RefCounted


const VERSION: int = 1
const SCHEMA_VERSION: int = 1
const SAVE_PATH := "user://progression.json"
const DEFAULT_UNLOCKS: Array[String] = [
	"weapon_smg_standard",
	"weapon_carbine_compact",
	"weapon_pistol_standard",
	"armor_light_iia",
	"armor_medium_ii",
	"tool_underdoor_cam",
	"tool_demolitions",
]


var profiles := []
var campaign_state := {}


func save_json() -> String:
	var parts: Array[String] = []
	for p in profiles:
		parts.append(JSON.stringify((p as UnitProfile).to_dict()))
	return "{\"version\":%d,\"profiles\":[%s],\"campaign\":%s}" % [
		VERSION,
		",".join(parts),
		JSON.stringify(campaign_state),
	]


func unlocked_items() -> Array[String]:
	var out: Array[String] = []
	for d in DEFAULT_UNLOCKS:
		out.append(d)
	var saved: Variant = campaign_state.get("unlocks", [])
	if typeof(saved) == TYPE_ARRAY:
		for entry in saved:
			var s := String(entry)
			if s != "" and not out.has(s):
				out.append(s)
	return out


func unlock_item(item: StringName, cost_rp: int) -> bool:
	var key := String(item)
	if unlocked_items().has(key):
		return true
	var rp := int(campaign_state.get("total_rp", 0))
	var cost := maxi(cost_rp, 0)
	if rp < cost:
		return false
	campaign_state["total_rp"] = rp - cost
	var arr: Array = []
	var prev: Variant = campaign_state.get("unlocks", [])
	if typeof(prev) == TYPE_ARRAY:
		for e in prev:
			arr.append(String(e))
	if not arr.has(key):
		arr.append(key)
	campaign_state["unlocks"] = arr
	return true


func train_operative_stat(op_id: int, codename: StringName, role: int, stat: StringName) -> bool:
	var target: UnitProfile = null
	for sp in profiles:
		var up := sp as UnitProfile
		if up != null and up.operative_id == op_id:
			target = up
			break
	if target == null:
		target = UnitProfile.new()
		target.operative_id = op_id
		target.codename = codename
		target.assign_role(role)
		profiles.append(target)
	var cost: int = target.next_training_cost(stat)
	if cost < 0:
		return false
	var rp: int = int(campaign_state.get("total_rp", 0))
	if rp < cost:
		return false
	campaign_state["total_rp"] = rp - cost
	target.training_tiers[stat] = target.stat_tier(stat) + 1
	return true


func save_to_disk() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(save_json())
		f.close()


static func load_from_string(raw: String) -> ProgressionSave:
	var s := ProgressionSave.new()
	s.load_json(raw)
	return s


static func load_from_disk() -> ProgressionSave:
	var s := ProgressionSave.new()
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var raw := f.get_as_text()
			f.close()
			if not s.load_json(raw):
				var bak := FileAccess.open(SAVE_PATH + ".bak", FileAccess.WRITE)
				if bak != null:
					bak.store_string(raw)
					bak.close()
				return ProgressionSave.new()
	return s


func load_json(json: String) -> bool:
	if json.is_empty():
		return false
	var j := JSON.new()
	if j.parse(json) != OK:
		return false
	var d: Dictionary = j.data
	if int(d.get("version", 0)) != VERSION:
		return false
	profiles.clear()
	for pd in d.get("profiles", []):
		profiles.append(UnitProfile.from_dict(pd))
	campaign_state = d.get("campaign", {}).duplicate(true)
	return true


func export_cloud_envelope(device_tag: String = "local", updated_unix: int = 0) -> String:
	var payload_str := save_json()
	var ts := updated_unix if updated_unix > 0 else int(Time.get_unix_time_from_system())
	var digest := payload_str.sha256_text()
	var env := {
		"format": "TPSAVE1",
		"schema_version": SCHEMA_VERSION,
		"device": ReplayManifest.safe_id(device_tag),
		"updated_unix": ts,
		"digest": digest,
		"payload": payload_str,
	}
	return JSON.stringify(env)


static func parse_cloud_envelope(raw: String) -> Dictionary:
	if raw.is_empty():
		return {}
	var j := JSON.new()
	if j.parse(raw) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	var env: Dictionary = j.data
	if String(env.get("format", "")) != "TPSAVE1":
		return {}
	var payload_str := String(env.get("payload", ""))
	if payload_str.is_empty() or payload_str.sha256_text() != String(env.get("digest", "")):
		return {}
	return env


static func import_cloud_envelope(raw: String) -> ProgressionSave:
	var env := parse_cloud_envelope(raw)
	if env.is_empty():
		return null
	var ps := ProgressionSave.new()
	if not ps.load_json(String(env["payload"])):
		return null
	return ps


static func resolve_cloud_conflict(local_raw: String, remote_raw: String) -> ProgressionSave:
	var a := import_cloud_envelope(local_raw)
	var b := import_cloud_envelope(remote_raw)
	if a == null:
		return b
	if b == null:
		return a
	var ea := parse_cloud_envelope(local_raw)
	var eb := parse_cloud_envelope(remote_raw)
	var winner := a
	var other := b
	if int(eb.get("updated_unix", 0)) > int(ea.get("updated_unix", 0)):
		winner = b
		other = a
	var rp_a := int(a.campaign_state.get("total_rp", 0))
	var rp_b := int(b.campaign_state.get("total_rp", 0))
	winner.campaign_state["total_rp"] = maxi(rp_a, rp_b)
	var merged_unlocks: Array = []
	for item in a.unlocked_items():
		if not merged_unlocks.has(item):
			merged_unlocks.append(item)
	for item2 in b.unlocked_items():
		if not merged_unlocks.has(item2):
			merged_unlocks.append(item2)
	winner.campaign_state["unlocks"] = merged_unlocks
	if winner.profiles.is_empty() and not other.profiles.is_empty():
		winner.profiles = other.profiles.duplicate(true)
	return winner
