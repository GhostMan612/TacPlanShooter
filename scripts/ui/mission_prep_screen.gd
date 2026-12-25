# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MissionPrepScreen
extends Control


const TAB_NAMES: Array[String] = ["BRIEF", "INTEL", "ROSTER", "KIT", "SQUAD"]
const WEAPON_OPTIONS: Array[Dictionary] = [
	{"id": "weapon_smg_standard", "label": "SMG 9MM", "caliber": "9mm"},
	{"id": "weapon_carbine_compact", "label": "CARBINE 5.56", "caliber": "5.56"},
	{"id": "weapon_rifle_ap", "label": "AP RIFLE 7.62", "caliber": "7.62"},
]
const ARMOR_OPTIONS: Array[Dictionary] = [
	{"id": "armor_light_iia", "label": "LIGHT IIA", "armor_class": "light"},
	{"id": "armor_medium_ii", "label": "MEDIUM II", "armor_class": "medium"},
	{"id": "armor_heavy_iii_iv", "label": "HEAVY III-IV", "armor_class": "heavy"},
	{"id": "armor_shield", "label": "SHIELD", "armor_class": "shield"},
]
const TOOL_OPTIONS: Array[Dictionary] = [
	{"id": "tool_demolitions", "label": "DEMOLITIONS", "heartbeat_radius": 0, "electronics_bonus": 0},
	{"id": "tool_underdoor_cam", "label": "UNDERDOOR CAM", "heartbeat_radius": 2, "electronics_bonus": 0},
	{"id": "tool_heartbeat_sensor", "label": "HEARTBEAT SENSOR", "heartbeat_radius": 4, "electronics_bonus": 0},
	{"id": "tool_electronics", "label": "ELECTRONICS KIT", "heartbeat_radius": 0, "electronics_bonus": 20},
]
const DIFFICULTY_LABELS: Array[String] = ["RECRUIT (0.85X RP)", "VETERAN (1.0X RP)", "TIER ONE (1.35X RP)"]


var settings: Dictionary = {}
var difficulty: int = int(SimConstants.Difficulty.VETERAN)
var map_path: String = ScreenRouter.DEFAULT_MAP_PATH
var map: GreyboxMap = null
var info: Dictionary = {}
var intel: Dictionary = {}
var roster: Array[UnitProfile] = []
var unlocked: Array[String] = []
var selected_ids: Array[int] = [0, 1]
var kit_choices: Dictionary = {}
var squad_choices: Dictionary = {}
var leader_ids: Dictionary = {}


const REINSTATE_COST_RP: int = 25
const SKILL_BAR_LABELS: Dictionary = {&"firearms": "AIM", &"demolitions": "DEMO", &"stealth": "STLTH", &"leadership": "LEAD"}
var active_tab: int = 0
var tab_buttons: Array[Button] = []
var body_box: VBoxContainer = null
var deploy_button: Button = null
var _pal: Dictionary = {}


func _ready() -> void:
	var tm := ThemeManager.apply_saved()
	settings = ThemeManager.load_settings()
	_pal = tm.palette()
	var p_param: Variant = ScreenRouter.get_param("map_path", ScreenRouter.DEFAULT_MAP_PATH)
	if typeof(p_param) == TYPE_STRING and String(p_param) != "":
		map_path = String(p_param)
	if FileAccess.file_exists(map_path):
		map = MapLoader.load_from_json(map_path)
	if map == null or map.width_cells <= 0:
		map = GreyboxMap.build_default()
	info = CampaignScreen.describe(map_path)
	intel = MissionPrepPanels.intel_summary(map)
	var ps := ProgressionSave.load_from_disk()
	unlocked = ps.unlocked_items()
	var base_roster := ArmoryScreen.default_roster()
	var by_id: Dictionary = {}
	for sp in ps.profiles:
		var up := sp as UnitProfile
		if up != null:
			by_id[up.operative_id] = up
	roster.clear()
	for b in base_roster:
		roster.append(by_id.get(b.operative_id, b))
	_prune_dead_selection()
	for idx in range(roster.size()):
		var base := MissionPrepPanels.default_unit_kit(idx)
		kit_choices[idx] = {
			"weapon_idx": 1 if idx % 2 == 0 else 0,
			"armor_idx": 0,
			"tool_idx": 0 if idx % 2 == 0 else 1,
		}
		squad_choices[idx] = String(base["squad"])
	_build_shell()
	_refresh_tab()
	print("[TacPlan] screen=prep map=%s tabs=%d" % [String(info.get("code", "OP-01")), TAB_NAMES.size()])


func _build_shell() -> void:
	var col := UiKit.build_screen(self, _pal)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	var back_btn := UiKit.button("< BACK", _go_back, settings)
	back_btn.add_theme_font_size_override("font_size", 22)
	top_row.add_child(back_btn)
	var quick_btn := UiKit.button("QUICK DEPLOY >", quick_deploy, settings)
	quick_btn.name = "QuickDeployButton"
	quick_btn.add_theme_font_size_override("font_size", 22)
	top_row.add_child(quick_btn)
	col.add_child(top_row)
	col.add_child(UiKit.heading("%s · %s" % [String(info.get("code", "OP-01")), String(info.get("title", "OPERATION")).to_upper()], _pal, 44))
	var fl := int(info.get("floors", 1))
	col.add_child(UiKit.caption("%s · %d floor%s · +%d RP reward" % [
		String(info.get("lighting", "TACTICAL")).to_upper(),
		fl,
		"" if fl == 1 else "s",
		int(info.get("rp", 0)),
	], _pal))
	var tab_row := HBoxContainer.new()
	tab_row.name = "PrepTabs"
	tab_row.add_theme_constant_override("separation", 6)
	tab_buttons.clear()
	for i in range(TAB_NAMES.size()):
		var b := UiKit.button(TAB_NAMES[i], _select_tab.bind(i), settings)
		b.name = "PrepTab_" + TAB_NAMES[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.clip_text = true
		tab_row.add_child(b)
		tab_buttons.append(b)
	col.add_child(tab_row)
	body_box = VBoxContainer.new()
	body_box.name = "PrepBody"
	body_box.add_theme_constant_override("separation", 10)
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(body_box)
	col.add_child(UiKit.spacer(12))
	deploy_button = UiKit.button("DEPLOY TO PLANNING", deploy_to_planning, settings)
	deploy_button.name = "DeployButton"
	col.add_child(deploy_button)


func _select_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, TAB_NAMES.size() - 1)
	_refresh_tab()


func _refresh_tab() -> void:
	for i in range(tab_buttons.size()):
		tab_buttons[i].set_pressed_no_signal(i == active_tab)
	if deploy_button != null:
		deploy_button.disabled = selected_ids.size() < 2
		deploy_button.text = "REINSTATE OPS IN ROSTER" if deploy_button.disabled else "DEPLOY TO PLANNING  (%d OPS)" % selected_ids.size()
	if body_box == null:
		return
	for child in body_box.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = false
		child.name = "Retiring_" + str(child.get_instance_id())
		child.queue_free()
	match active_tab:
		0:
			_populate_brief()
		1:
			_populate_intel()
		2:
			_populate_roster()
		3:
			_populate_kit()
		4:
			_populate_squad()


func _populate_brief() -> void:
	body_box.add_child(UiKit.heading("SITUATION BRIEFING", _pal, 32))
	var objs := int(intel.get("objectives", 0))
	var exts := int(intel.get("extractions", 0))
	var fls := int(intel.get("floors", 1))
	var txt := "Objectives: %d checkpoint%s.\nExtraction zones: %d.\nStructure: %d floor%s (%dx%d grid)." % [
		objs,
		"" if objs == 1 else "s",
		exts,
		fls,
		"" if fls == 1 else "s",
		map.width_cells,
		map.height_cells,
	]
	if fls > 1:
		txt += "\nUse cyan stairwell tiles to transition between F1 and upper floors during planning."
	body_box.add_child(UiKit.caption(txt, _pal, false))
	var diff_btn := UiKit.button("DIFFICULTY: " + DIFFICULTY_LABELS[clampi(difficulty, 0, 2)], cycle_difficulty, settings)
	diff_btn.name = "DifficultyButton"
	diff_btn.custom_minimum_size = Vector2(0, 56)
	diff_btn.add_theme_font_size_override("font_size", 20)
	body_box.add_child(diff_btn)
	body_box.add_child(UiKit.caption("ROE: Plan synchronized GO-Codes (Alpha-Delta) and node stances/actions before EXECUTE.", _pal))


func cycle_difficulty() -> void:
	difficulty = (difficulty + 1) % DIFFICULTY_LABELS.size()
	_refresh_tab.call_deferred()


func _populate_intel() -> void:
	body_box.add_child(UiKit.heading("THREAT & FLOOR INTEL", _pal, 32))
	var counts: Dictionary = intel.get("archetypes", {})
	var force_lines := PackedStringArray()
	for k in counts.keys():
		force_lines.append("%s x%d" % [String(k), int(counts[k])])
	var force_str := ", ".join(force_lines) if not force_lines.is_empty() else "NONE DETECTED"
	var chokes: Array = intel.get("chokepoints", [])
	var choke_str := ", ".join(PackedStringArray(chokes)) if not chokes.is_empty() else "NONE MARKED"
	var summary := "Confirmed Hostiles: %d (%s)\nHostages: %d · Jammers: %d\nBreach Doors: %d\nFatal Funnels: %s" % [
		int(intel.get("enemies", 0)),
		force_str,
		int(intel.get("hostages", 0)),
		int(intel.get("jammers", 0)),
		int(intel.get("doors", 0)),
		choke_str,
	]
	body_box.add_child(UiKit.caption(summary, _pal, false))


func _populate_roster() -> void:
	body_box.add_child(UiKit.heading("SELECT SQUAD (2 TO 4 OPS)", _pal, 32))
	for i in range(roster.size()):
		var prof := roster[i]
		var card := VBoxContainer.new()
		card.name = "RosterCard_%d" % i
		card.add_theme_constant_override("separation", 4)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_box.add_child(card)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_child(head)
		var initials := Label.new()
		initials.text = String(prof.codename).substr(0, 2).to_upper()
		initials.add_theme_font_size_override("font_size", 28)
		initials.add_theme_color_override("font_color", _pal["accent"])
		head.add_child(initials)
		var name_l := Label.new()
		name_l.text = "%s  ·  %s" % [String(prof.codename).to_upper(), ArmoryScreen.role_name(prof.role)]
		name_l.add_theme_font_size_override("font_size", 20)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_l)
		var health_l := Label.new()
		health_l.name = "RosterHealth_%d" % i
		health_l.text = prof.status_label()
		health_l.add_theme_font_size_override("font_size", 20)
		health_l.add_theme_color_override("font_color", _pal["accent"] if String(prof.status) == "healthy" else _pal["muted"])
		head.add_child(health_l)
		for stat in UnitProfile.TRAINABLE_STATS:
			var val := prof.effective_stat(stat, 50)
			var tier := prof.stat_tier(stat)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_child(row)
			var sl := Label.new()
			sl.text = "%s %d · T%d" % [String(SKILL_BAR_LABELS.get(stat, "STAT")), val, tier]
			sl.add_theme_font_size_override("font_size", 16)
			sl.custom_minimum_size = Vector2(140, 0)
			row.add_child(sl)
			var bar := ProgressBar.new()
			bar.name = "RosterBar_%d_%s" % [i, String(stat)]
			bar.min_value = 0.0
			bar.max_value = 100.0
			bar.value = float(val)
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 18)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(bar)
		var detail := Label.new()
		detail.text = "XP %d  ·  %d ribbon%s" % [prof.xp, prof.mission_ribbons.size(), "" if prof.mission_ribbons.size() == 1 else "s"]
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(detail)
		if String(prof.status) == "kia":
			var rb := UiKit.button("REINSTATE %s  (%d RP)" % [String(prof.codename).to_upper(), REINSTATE_COST_RP], _on_reinstate_pressed.bind(i), settings)
			rb.name = "RosterReinstate_%d" % i
			rb.custom_minimum_size = Vector2(0, 54)
			rb.add_theme_font_size_override("font_size", 18)
			rb.clip_text = true
			card.add_child(rb)
		var active := selected_ids.has(i)
		var mark := "[ACTIVE] " if active else "[BENCH]  "
		var toggle_label := "%s%s  (%s)" % [mark, String(prof.codename).to_upper(), ArmoryScreen.role_name(prof.role)]
		if String(prof.status) == "kia":
			toggle_label = "[KIA — UNAVAILABLE]  %s  (%s)" % [String(prof.codename).to_upper(), ArmoryScreen.role_name(prof.role)]
		var b := UiKit.button(toggle_label, _toggle_operative.bind(i), settings)
		b.name = "RosterToggle_%d" % i
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.clip_text = true
		b.disabled = String(prof.status) == "kia"
		card.add_child(b)


func _prune_dead_selection() -> void:
	var kept: Array[int] = []
	for idx in selected_ids:
		if idx >= 0 and idx < roster.size() and String(roster[idx].status) != "kia":
			kept.append(idx)
	for idx in range(roster.size()):
		if kept.size() >= 2:
			break
		if not kept.has(idx) and String(roster[idx].status) != "kia":
			kept.append(idx)
	kept.sort()
	selected_ids = kept


func reinstate_operative(idx: int) -> bool:
	if idx < 0 or idx >= roster.size():
		return false
	var prof := roster[idx]
	if String(prof.status) != "kia":
		return false
	var ps := ProgressionSave.load_from_disk()
	if not ps.spend_rp(REINSTATE_COST_RP):
		return false
	var target: UnitProfile = null
	for sp in ps.profiles:
		var up := sp as UnitProfile
		if up != null and up.operative_id == prof.operative_id:
			target = up
			break
	if target == null:
		target = prof.duplicate()
		ps.profiles.append(target)
	target.status = &"healthy"
	if not ps.save_to_disk():
		return false
	prof.status = &"healthy"
	_prune_dead_selection()
	return true


func _on_reinstate_pressed(idx: int) -> void:
	if reinstate_operative(idx):
		_refresh_tab.call_deferred()


func toggle_operative(idx: int) -> bool:
	if idx < 0 or idx >= roster.size():
		return false
	if String(roster[idx].status) == "kia":
		return false
	if selected_ids.has(idx):
		if selected_ids.size() <= 2:
			return false
		selected_ids.erase(idx)
		return true
	if selected_ids.size() >= 4:
		return false
	selected_ids.append(idx)
	selected_ids.sort()
	return true


func _toggle_operative(idx: int) -> void:
	toggle_operative(idx)
	_refresh_tab.call_deferred()


func _populate_kit() -> void:
	body_box.add_child(UiKit.heading("WEAPONS, ARMOR & GEAR", _pal, 32))
	var ps := ProgressionSave.load_from_disk()
	var rp := int(ps.campaign_state.get("total_rp", 0))
	var rp_label := UiKit.caption("AVAILABLE RP: %d — unlocks below spend the shared HQ Armory balance and persist." % rp, _pal, false)
	rp_label.name = "PrepRpLabel"
	body_box.add_child(rp_label)
	for idx in selected_ids:
		var prof := roster[idx]
		var kc: Dictionary = kit_choices.get(idx, {"weapon_idx": 0, "armor_idx": 0, "tool_idx": 0})
		var w_opt: Dictionary = WEAPON_OPTIONS[int(kc["weapon_idx"]) % WEAPON_OPTIONS.size()]
		var a_opt: Dictionary = ARMOR_OPTIONS[int(kc["armor_idx"]) % ARMOR_OPTIONS.size()]
		var t_opt: Dictionary = TOOL_OPTIONS[int(kc["tool_idx"]) % TOOL_OPTIONS.size()]
		body_box.add_child(UiKit.caption("%s · %s" % [String(prof.codename).to_upper(), ArmoryScreen.role_name(prof.role)], _pal, false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var wb := UiKit.button(String(w_opt["label"]), _cycle_kit.bind(idx, "weapon_idx", WEAPON_OPTIONS, false), settings)
		wb.custom_minimum_size = Vector2(0, 54)
		wb.add_theme_font_size_override("font_size", 18)
		wb.clip_text = true
		row.add_child(wb)
		var ab := UiKit.button(String(a_opt["label"]), _cycle_kit.bind(idx, "armor_idx", ARMOR_OPTIONS, false), settings)
		ab.custom_minimum_size = Vector2(0, 54)
		ab.add_theme_font_size_override("font_size", 18)
		ab.clip_text = true
		row.add_child(ab)
		var tb := UiKit.button(String(t_opt["label"]), _cycle_kit.bind(idx, "tool_idx", TOOL_OPTIONS, true), settings)
		tb.custom_minimum_size = Vector2(0, 54)
		tb.add_theme_font_size_override("font_size", 18)
		tb.clip_text = true
		row.add_child(tb)
		body_box.add_child(row)
	_add_kit_unlocks(rp)


func _add_kit_unlocks(rp: int) -> void:
	var seen: Dictionary = {}
	for group in [WEAPON_OPTIONS, ARMOR_OPTIONS, TOOL_OPTIONS]:
		for opt in group:
			var item_id := String(opt["id"])
			if seen.has(item_id):
				continue
			seen[item_id] = true
			if unlocked.has(item_id):
				continue
			var cost := kit_unlock_cost(item_id)
			var label := String(opt["label"])
			var ub := UiKit.button("UNLOCK %s  (%d RP)" % [label, cost], _on_kit_unlock_pressed.bind(item_id), settings)
			ub.name = "KitUnlock_" + item_id
			ub.custom_minimum_size = Vector2(0, 54)
			ub.add_theme_font_size_override("font_size", 18)
			ub.clip_text = true
			ub.disabled = rp < cost
			body_box.add_child(ub)


func kit_unlock_cost(item_id: String) -> int:
	return ArmoryScreen.unlock_cost(StringName(item_id))


func unlock_kit_item(item_id: String) -> bool:
	var ps := ProgressionSave.load_from_disk()
	if ps.unlocked_items().has(item_id):
		return true
	if not ps.unlock_item(StringName(item_id), kit_unlock_cost(item_id)):
		return false
	if not ps.save_to_disk():
		return false
	unlocked = ps.unlocked_items()
	return true


func _on_kit_unlock_pressed(item_id: String) -> void:
	if unlock_kit_item(item_id):
		_refresh_tab.call_deferred()


func _cycle_kit(op_idx: int, field: String, options: Array[Dictionary], allow_locked: bool) -> void:
	var kc: Dictionary = kit_choices.get(op_idx, {"weapon_idx": 0, "armor_idx": 0, "tool_idx": 0})
	var cur := int(kc.get(field, 0))
	for step in range(1, options.size() + 1):
		var cand := (cur + step) % options.size()
		var item_id := String(options[cand]["id"])
		if allow_locked or unlocked.has(item_id):
			kc[field] = cand
			break
	kit_choices[op_idx] = kc
	_refresh_tab.call_deferred()


func _populate_squad() -> void:
	body_box.add_child(UiKit.heading("FIRETEAM ASSIGNMENTS", _pal, 32))
	var sc := SquadConfig.new()
	for idx in selected_ids:
		sc.add_member(StringName(String(squad_choices.get(idx, "red"))), idx)
	var per_sq := {}
	for idx in selected_ids:
		var prof := roster[idx]
		var sq := String(squad_choices.get(idx, "red"))
		var nth := int(per_sq.get(sq, 0)) + 1
		per_sq[sq] = nth
		var prefix := "Y" if sq == "gold" else sq.substr(0, 1).to_upper()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_box.add_child(row)
		var b := UiKit.button("%s  ->  %s (%s%d)" % [String(prof.codename).to_upper(), sq.to_upper(), prefix, nth], _cycle_squad.bind(idx), settings)
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.clip_text = true
		row.add_child(b)
		var is_leader := _squad_leader_idx(sq) == idx
		var lb := UiKit.button("LEADER ★" if is_leader else "MAKE LEADER", _promote_leader.bind(idx), settings)
		lb.name = "SquadLeader_%d" % idx
		lb.custom_minimum_size = Vector2(0, 56)
		lb.add_theme_font_size_override("font_size", 18)
		lb.clip_text = true
		row.add_child(lb)
	for sqn in SquadConfig.SQUADS:
		var members := sc.members(sqn)
		if members.is_empty():
			continue
		var lid := _squad_leader_idx(String(sqn))
		if lid < 0:
			continue
		sc.promote(sqn, lid)
		var lp := roster[lid]
		var lead_stat := lp.effective_stat(&"leadership", 50)
		sc.set_leader_leadership(sqn, lead_stat)
		body_box.add_child(UiKit.caption("%s LEADER %s · LEAD %d · TAP-IN COOLDOWN x%.2f" % [String(sqn).to_upper(), String(lp.codename).to_upper(), lead_stat, sc.leadership_modifier(sqn)], _pal, false))


func _squad_leader_idx(sq: String) -> int:
	var stored := int(leader_ids.get(sq, -1))
	if stored >= 0 and selected_ids.has(stored) and String(squad_choices.get(stored, "")) == sq:
		return stored
	for idx in selected_ids:
		if String(squad_choices.get(idx, "")) == sq:
			leader_ids[sq] = idx
			return idx
	return -1


func _promote_leader(op_idx: int) -> void:
	if op_idx < 0 or op_idx >= roster.size():
		return
	leader_ids[String(squad_choices.get(op_idx, "red"))] = op_idx
	_refresh_tab.call_deferred()


func _cycle_squad(op_idx: int) -> void:
	var old_sq := String(squad_choices.get(op_idx, "red"))
	var cur := StringName(old_sq)
	var i := SquadConfig.SQUADS.find(cur)
	var next_sq := SquadConfig.SQUADS[(i + 1) % SquadConfig.SQUADS.size()]
	squad_choices[op_idx] = String(next_sq)
	if int(leader_ids.get(old_sq, -1)) == op_idx:
		leader_ids.erase(old_sq)
	_refresh_tab.call_deferred()


func build_loadout() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var state := ProgressionSave.load_from_disk().campaign_state
	var hb_extra := SquadDoctrine.extra_heartbeat_radius(state)
	var aim_extra := SquadDoctrine.bonus_firearms_stat(state)
	var cp_bonus := SquadDoctrine.bonus_tapin_cp(state)
	for idx in selected_ids:
		var prof := roster[idx]
		if prof.status == &"kia":
			continue
		var kc: Dictionary = kit_choices.get(idx, {"weapon_idx": 0, "armor_idx": 0, "tool_idx": 0})
		var w_opt: Dictionary = WEAPON_OPTIONS[int(kc["weapon_idx"]) % WEAPON_OPTIONS.size()]
		var a_opt: Dictionary = ARMOR_OPTIONS[int(kc["armor_idx"]) % ARMOR_OPTIONS.size()]
		var t_opt: Dictionary = TOOL_OPTIONS[int(kc["tool_idx"]) % TOOL_OPTIONS.size()]
		out.append({
			"roster_id": idx,
			"operative_id": prof.operative_id,
			"codename": String(prof.codename).to_upper(),
			"squad": String(squad_choices.get(idx, "red")),
			"caliber": String(w_opt["caliber"]),
			"armor_class": String(a_opt["armor_class"]),
			"heartbeat_radius": int(t_opt["heartbeat_radius"]) + hb_extra,
			"skills": {
				"firearms": clampi(prof.effective_stat(&"firearms", 50) + aim_extra, 0, 100),
				"demolitions": prof.effective_stat(&"demolitions", 50),
				"electronics": clampi(prof.effective_stat(&"electronics", 50) + int(t_opt.get("electronics_bonus", 0)), 0, 100),
				"stealth": prof.effective_stat(&"stealth", 50),
				"leadership": prof.effective_stat(&"leadership", 50),
			},
			"cp_bonus": cp_bonus,
			"leader": _squad_leader_idx(String(squad_choices.get(idx, "red"))) == idx,
		})
	return out


func deploy_to_planning() -> void:
	var deployment := build_loadout()
	if deployment.size() < 2:
		_select_tab(2)
		return
	ScreenRouter.clear_param("two_player_config")
	ScreenRouter.set_param("map_path", map_path)
	ScreenRouter.set_param("mission_loadout", deployment)
	ScreenRouter.set_param("mission_difficulty", difficulty)
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.CAMPAIGN))
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


func quick_deploy() -> void:
	if selected_ids.size() >= 2:
		deploy_to_planning()
		return
	# A depleted roster can still earn reinstatement RP in a quick operation.
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.clear_param("two_player_config")
	ScreenRouter.set_param("map_path", map_path)
	ScreenRouter.set_param("mission_difficulty", difficulty)
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.CAMPAIGN))
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


func _go_back() -> void:
	var target := int(ScreenRouter.get_param("return_stage", int(ScreenRouter.Stage.CAMPAIGN)))
	ScreenRouter.goto_stage(target)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.is_back_event(event):
		_go_back()
