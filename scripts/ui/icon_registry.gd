# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name IconRegistry
extends RefCounted


# PR-I: the registry lists exactly the icons that ship and are used.
# The other 33 top-level SVGs (roe/role/action/equipment/objective/item)
# had no prod call site — IconRegistry was test-only — so they were
# deleted with the assets/icons/svg/ set. Wiring the rest would need new
# UI surfaces (prep roster, objectives, armory); restore from git history
# if a future PR wires one. The 7 names below are the live set: 3 stances
# on SquadHud operative buttons, 4 go-codes on RadialMenu.
const ICONS: Array[StringName] = [
	&"stance_blitz", &"stance_normal", &"stance_cautious",
	&"code_alpha", &"code_bravo", &"code_charlie", &"code_delta",
]


static func is_icon(name: StringName) -> bool:
	for i in ICONS:
		if i == name:
			return true
	return false


static func count() -> int:
	return ICONS.size()


static func icon(name: StringName) -> Texture2D:
	if not is_icon(name):
		return null
	# PR-I: single path. The svg/ fallback (m45) was removed with the
	# assets/icons/svg/ directory it pointed at; all 7 ICONS resolve here.
	var p := "res://assets/icons/" + str(name) + ".svg"
	if not ResourceLoader.exists(p):
		return null
	return ResourceLoader.load(p, "Texture2D") as Texture2D
