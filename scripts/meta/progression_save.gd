# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ProgressionSave
extends RefCounted


const VERSION: int = 1
const SCHEMA_VERSION: int = 1
const SAVE_PATH := "user://progression.json"
const MAX_BACKUP_GENERATIONS: int = 3
# Portable save transfer (REA wave 2, item 12 — Door Kickers 2 mobile
# reference, IDEAS-ONLY). DK2 ships PC<->mobile save transfer; TacPlan's
# answer is a versioned JSON envelope written to a device-agnostic
# user:// path — no absolute device paths, no live services, no cloud
# account. The envelope reuses the existing TPSAVE1 cloud format and adds
# the strict checks import_cloud_envelope() does not do (schema version +
# mission id); see export_portable_envelope() / import_portable_string().
const PORTABLE_FORMAT := "TPSAVE1"
const PORTABLE_EXPORT_PATH := "user://progression_export.json"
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
# Set by load_json on failure; "" on success. Values: "empty", "parse_error",
# "wrong_shape", "unsupported_version", "io_error". Callers can read this
# after a failed load instead of guessing why the save came back empty.
var last_load_error := ""
# True when this instance is the product of a failed load of an existing
# on-disk file. Such an instance is deliberately read-only: save_to_disk()
# refuses to overwrite the file it could not read, so a corrupt or
# newer-version save is never destroyed by the act of loading it. A fresh
# ProgressionSave.new() has this false and saves normally.
var load_failed := false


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


func spend_rp(amount: int) -> bool:
	var cost := maxi(amount, 0)
	var rp := int(campaign_state.get("total_rp", 0))
	if rp < cost:
		return false
	campaign_state["total_rp"] = rp - cost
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


# Atomic write (M21): write to a temp file next to the target, then rename
# over it, so a crash or kill mid-write leaves either the old save or the
# new save on disk — never a truncated file. A failed open fails loudly
# (returns false + logs) instead of silently dropping the save.
# Returns false without touching the target when this instance came from a
# failed load (see load_failed): the unreadable file is preserved until the
# player (or a future migrator/repair flow) explicitly discards it via
# discard_failed_load().
func save_to_disk() -> bool:
	return save_to_path(SAVE_PATH)


func save_to_path(path: String) -> bool:
	if load_failed:
		printerr("ProgressionSave: refusing to save to %s: this save came from a failed load (%s). The on-disk file is preserved; call discard_failed_load() to start fresh." % [path, last_load_error])
		return false
	var tmp_path := path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		printerr("ProgressionSave: could not open temp save file %s (error %d); nothing was written." % [tmp_path, FileAccess.get_open_error()])
		return false
	f.store_string(save_json())
	f.close()
	if DirAccess.rename_absolute(tmp_path, path) != OK:
		printerr("ProgressionSave: could not rename temp save %s over %s; the previous save is untouched." % [tmp_path, path])
		return false
	return true


static func load_from_string(raw: String) -> ProgressionSave:
	var s := ProgressionSave.new()
	s.load_json(raw)
	return s


static func load_from_disk() -> ProgressionSave:
	return load_from_path(SAVE_PATH)


# A failed load never wipes progression (M21): the raw payload is preserved
# in a versioned backup (see _write_versioned_backup), the failure is logged
# with its reason in last_load_error, and the returned save is flagged
# load_failed so save_to_disk() will not overwrite the file it could not read.
# Callers keep using the returned object exactly as before; an empty save
# here means "no usable save", not "the player has no progression".
static func load_from_path(path: String) -> ProgressionSave:
	var s := ProgressionSave.new()
	if not FileAccess.file_exists(path):
		return s
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		s.last_load_error = "io_error"
		s.load_failed = true
		printerr("ProgressionSave: could not open %s for reading (error %d); returning an empty save and refusing to overwrite the file." % [path, FileAccess.get_open_error()])
		return s
	var raw := f.get_as_text()
	f.close()
	if s.load_json(raw):
		return s
	_write_versioned_backup(path, raw)
	s.load_failed = true
	printerr("ProgressionSave: failed to load %s (%s); preserved the payload in a versioned backup and returning an empty save. The on-disk file was NOT overwritten." % [path, s.last_load_error])
	return s


# Explicit recovery after a failed load. Deletes the unreadable original file
# (its payload already lives in a versioned backup) and clears the
# load_failed guard so this instance can save again. Nothing calls this yet:
# it is the hook a future repair dialog / migrator uses. Deliberately NOT
# called automatically — silently discarding a player's save is the bug
# this PR removes.
func discard_failed_load(path: String = SAVE_PATH) -> bool:
	if not load_failed:
		return false
	if FileAccess.file_exists(path):
		if DirAccess.remove_absolute(path) != OK:
			printerr("ProgressionSave: could not remove unreadable save %s; the load_failed guard stays set." % path)
			return false
	load_failed = false
	last_load_error = ""
	return true


func load_json(json: String) -> bool:
	if json.is_empty():
		last_load_error = "empty"
		return false
	var j := JSON.new()
	if j.parse(json) != OK:
		last_load_error = "parse_error"
		return false
	# m61: valid JSON with the wrong shape (e.g. [1, 2], "x") must return
	# false, not raise a runtime type error on the cast below.
	if typeof(j.data) != TYPE_DICTIONARY:
		last_load_error = "wrong_shape"
		return false
	var d: Dictionary = j.data
	var file_version := int(d.get("version", 0))
	if file_version != VERSION:
		# M21: never reject-and-wipe. Try the migration hook; if no migrator
		# exists for this version, refuse the file and let load_from_path
		# preserve it (backup + load_failed guard) for a future migrator.
		if not _migrate(d, file_version):
			last_load_error = "unsupported_version"
			return false
	# Validate the whole document into locals first: a failed load must not
	# half-apply (the old code cleared profiles before iterating them).
	var profiles_raw: Variant = d.get("profiles", [])
	if typeof(profiles_raw) != TYPE_ARRAY:
		last_load_error = "wrong_shape"
		return false
	var campaign_raw: Variant = d.get("campaign", {})
	if typeof(campaign_raw) != TYPE_DICTIONARY:
		last_load_error = "wrong_shape"
		return false
	var new_profiles := []
	for pd in profiles_raw:
		if typeof(pd) != TYPE_DICTIONARY:
			last_load_error = "wrong_shape"
			return false
		new_profiles.append(UnitProfile.from_dict(pd))
	profiles = new_profiles
	campaign_state = (campaign_raw as Dictionary).duplicate(true)
	last_load_error = ""
	return true


# Migration hook (M21). When a future VERSION ships, add a branch here that
# rewrites `d` in place from `from_version` into the current schema and
# returns true; load_json then proceeds with the migrated document. Versions
# with no branch return false, which makes load_json refuse the file while
# load_from_path preserves it — a newer save is never silently downgraded
# or wiped by an older build.
static func _migrate(_d: Dictionary, _from_version: int) -> bool:
	return false


static func _backup_path(path: String, generation: int) -> String:
	return "%s.bak.%d" % [path, generation]


# Versioned backups (M21). .bak.1 always holds the most recent failed
# payload; older failures rotate to .bak.2 / .bak.3 and only the oldest
# generation is ever dropped. No failed load ever overwrites a previous
# backup. A legacy single `.bak` written by older builds is folded into
# the oldest free generation slot instead of being overwritten.
static func _write_versioned_backup(path: String, raw: String) -> void:
	for gen in range(MAX_BACKUP_GENERATIONS, 0, -1):
		var src := _backup_path(path, gen)
		if not FileAccess.file_exists(src):
			continue
		if gen >= MAX_BACKUP_GENERATIONS:
			DirAccess.remove_absolute(src)
		else:
			DirAccess.rename_absolute(src, _backup_path(path, gen + 1))
	var legacy := path + ".bak"
	if FileAccess.file_exists(legacy):
		for gen in range(2, MAX_BACKUP_GENERATIONS + 1):
			if not FileAccess.file_exists(_backup_path(path, gen)):
				DirAccess.rename_absolute(legacy, _backup_path(path, gen))
				break
	var bak := FileAccess.open(_backup_path(path, 1), FileAccess.WRITE)
	if bak == null:
		printerr("ProgressionSave: could not write backup %s (error %d); the failed payload was NOT preserved." % [_backup_path(path, 1), FileAccess.get_open_error()])
		return
	bak.store_string(raw)
	bak.close()


func export_cloud_envelope(device_tag: String = "local", updated_unix: int = 0) -> String:
	var payload_str := save_json()
	var ts := updated_unix if updated_unix > 0 else int(Time.get_unix_time_from_system())
	var digest := payload_str.sha256_text()
	var env := {
		"format": PORTABLE_FORMAT,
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
	if String(env.get("format", "")) != PORTABLE_FORMAT:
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


func export_portable_envelope(device_tag: String = "local", mission_id: String = "", updated_unix: int = 0) -> String:
	# Portable transfer envelope (REA wave 2, item 12). Same TPSAVE1
	# shape as the cloud envelope, plus the mission id the save belongs
	# to ("" when the caller does not track one — the mission check is
	# then skipped on import, never faked). The digest covers the payload
	# so a truncated or edited file is rejected, not half-loaded.
	var payload_str := save_json()
	var ts := updated_unix if updated_unix > 0 else int(Time.get_unix_time_from_system())
	var digest := payload_str.sha256_text()
	var env := {
		"format": PORTABLE_FORMAT,
		"schema_version": SCHEMA_VERSION,
		"device": ReplayManifest.safe_id(device_tag),
		"updated_unix": ts,
		"digest": digest,
		"mission_id": mission_id,
		"payload": payload_str,
	}
	return JSON.stringify(env)


func export_portable_to_file(path: String = PORTABLE_EXPORT_PATH, device_tag: String = "local", mission_id: String = "") -> bool:
	# Writes the portable envelope to a device-agnostic user:// path
	# with the same atomic temp+rename pattern as save_to_path, and the
	# same load_failed guard: a save that came from a failed load is
	# never exported over (its payload is unreadable by definition).
	if load_failed:
		printerr("ProgressionSave: refusing portable export: this save came from a failed load (%s)." % last_load_error)
		return false
	var tmp_path := path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		printerr("ProgressionSave: could not open temp portable export %s (error %d); nothing was written." % [tmp_path, FileAccess.get_open_error()])
		return false
	f.store_string(export_portable_envelope(device_tag, mission_id))
	f.close()
	if DirAccess.rename_absolute(tmp_path, path) != OK:
		printerr("ProgressionSave: could not rename temp portable export %s over %s; the previous export is untouched." % [tmp_path, path])
		return false
	return true


static func import_portable_string(raw: String, expected_mission_id: String = "") -> ProgressionSave:
	# Strict portable import. Rejects: empty/unparseable input, wrong
	# format, schema_version != SCHEMA_VERSION, digest mismatch, a
	# payload that does not load, and — when both sides carry a mission
	# id — a mission-id mismatch (a transfer from a different mission
	# context is refused, never merged). Returns null on any failure;
	# never touches the live save — the caller decides what to do with
	# the returned object.
	if raw.is_empty():
		return null
	var env := parse_cloud_envelope(raw)
	if env.is_empty():
		return null
	if int(env.get("schema_version", 0)) != SCHEMA_VERSION:
		return null
	var file_mission := String(env.get("mission_id", ""))
	if not file_mission.is_empty() and not expected_mission_id.is_empty() and file_mission != expected_mission_id:
		return null
	var ps := ProgressionSave.new()
	if not ps.load_json(String(env["payload"])):
		return null
	return ps


static func import_portable_from_file(path: String = PORTABLE_EXPORT_PATH, expected_mission_id: String = "") -> ProgressionSave:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var raw := f.get_as_text()
	f.close()
	return import_portable_string(raw, expected_mission_id)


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
