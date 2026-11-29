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
