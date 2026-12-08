# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name ArmoryCatalog
extends RefCounted


const STANDARDIZED_LOADOUT_POINTS: int = 12


const WEAPONS: Array[StringName] = [&"weapon_smg_standard", &"weapon_smg_suppressed", &"weapon_carbine_compact", &"weapon_rifle_ap", &"weapon_shotgun_breach", &"weapon_pistol_standard", &"weapon_pistol_suppressed"]


const ATTACHMENTS: Array[StringName] = [&"attachment_suppressor", &"attachment_optic", &"attachment_laser", &"attachment_ap_ammo", &"attachment_subsonic_ammo"]


const ARMOR_TIERS: Array[StringName] = [&"armor_light_iia", &"armor_medium_ii", &"armor_heavy_iii_iv", &"armor_shield"]


const TACTICAL_TOOLS: Array[StringName] = [&"tool_underdoor_cam", &"tool_lockpick", &"tool_electronics", &"tool_demolitions", &"tool_heartbeat_sensor", &"tool_ifak", &"tool_jammer"]


const DRONES: Array[StringName] = [&"drone_ground_recon", &"drone_micro_uav", &"drone_utility"]


const VEHICLES: Array[StringName] = [&"vehicle_raid_van", &"vehicle_apc", &"vehicle_extraction_suv"]


var unlocked: Dictionary = {}

# REA wave 2 item 17 (OpenXcom §A5, IDEAS-ONLY): rule tables built from
# the const lists above. Each table is id -> entry; an entry starts as
# {"id": id} and mods add fields through RuleTableLoader (see
# apply_overrides). Allowed keys per table live in
# SimConstants.RULE_TABLE_ALLOWED_KEYS. tables caches the working copy
# per category; table_for returns a duplicate, never the live table.
var tables := {}


func table_for(category: StringName) -> Dictionary:
	if tables.has(category):
		return (tables[category] as Dictionary).duplicate(true)
	var table := {}
	for id in _ids_for(category):
		table[id] = {"id": String(id)}
	tables[category] = table
	return table.duplicate(true)


# Apply mod overrides entry-by-entry (upsert; {"id": ..., "delete": true}
# removes an entry) via RuleTableLoader. Returns the loader result
# {"ok", "table", "errors"}; on ok the working table is replaced, on
# failure the previous table stands and errors name the bad entries.
func apply_overrides(category: StringName, overrides: Array, allow_new: bool = false) -> Dictionary:
	var base := table_for(category)
	var allowed: Array = SimConstants.RULE_TABLE_ALLOWED_KEYS.get(category, [])
	var result := RuleTableLoader.apply_overrides(base, allowed, overrides, allow_new)
	if bool(result["ok"]):
		tables[category] = result["table"]
	return result


static func _ids_for(category: StringName) -> Array[StringName]:
	match category:
		&"weapons":
			return WEAPONS
		&"attachments":
			return ATTACHMENTS
		&"armor":
			return ARMOR_TIERS
		&"tools":
			return TACTICAL_TOOLS
		&"drones":
			return DRONES
		&"vehicles":
			return VEHICLES
	return []


func is_unlocked(item: StringName) -> bool:
	return unlocked.has(item)


func unlock(item: StringName) -> void:
	unlocked[item] = true
