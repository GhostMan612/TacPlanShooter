# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AarScreen
extends Control


signal retry_requested
signal leave_requested
signal scrub_requested(tick: int)
signal replay_requested
signal save_replay_requested
signal next_mission_requested(next_path: String)

var result: Dictionary = {}
var scrubber: HSlider = null
var scrub_label: Label = null
var save_status_label: Label = null
var _bg_rect: ColorRect = null


func _ready() -> void:
	var tm := ThemeManager.apply_saved()
	var settings := ThemeManager.load_settings()
	var pal := tm.palette()
	var col := UiKit.build_screen(self, pal)
	_bg_rect = get_node_or_null("%Background") as ColorRect
	if _bg_rect != null:
		var c: Color = pal["bg"]
		_bg_rect.color = Color(c.r, c.g, c.b, 0.72)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var heading := "NO OPERATION RESULT"
	var replaying := bool(result.get("replay", false))
	if replaying:
		heading = "REPLAY COMPLETE" if bool(result.get("replay_verified", false)) else "REPLAY MISMATCH"
	elif result.has("winner"):
		var winner := int(result.winner)
		var side := int(result.local_side)
		if winner == PvpMatch.DRAW:
			heading = "DRAW"
		elif side >= 0:
			heading = "VICTORY" if winner == side else "DEFEAT"
		else:
			heading = "P%d WINS" % (winner + 1)
	elif not result.is_empty():
		heading = "OPERATION COMPLETE" if bool(result["completed"]) else "OPERATION FAILED"
		if bool(result["practice"]):
			heading = "PRACTICE COMPLETE" if bool(result["completed"]) else "PRACTICE FAILED"
	var title := UiKit.heading(heading, pal, 52)
	title.name = "ResultTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	if result.is_empty():
		col.add_child(UiKit.button("< MENU", _leave, settings))
		return
	var grade_str := String(result.get("grade", ""))
	var rp_val := int(result.get("rp", 0))
	# PR-G (M22): the heading shows RP actually banked, not RP merely
	# computed — on a failed mission only the partial credit is banked,
	# and on a practice / two-player mission nothing is banked at all.
	var rp_banked := int(result.get("rp_banked", rp_val))
	var rp_forfeited := int(result.get("rp_forfeited", 0))
	if not replaying and (grade_str != "" or rp_val > 0):
		col.add_child(UiKit.heading("GRADE %s · +%d RP" % [grade_str if grade_str != "" else "B", rp_banked], pal, 32))
	if result.get("save_failed", false):
		col.add_child(UiKit.caption("Could not save campaign progress. Your previous save is unchanged.", pal))
	if not replaying and not result.get("two_player", false) and result.has("rp_banked") and (not bool(result.get("completed", false)) or rp_forfeited > 0):
		col.add_child(UiKit.caption("BANKED +%d RP · FORFEITED %d RP" % [rp_banked, rp_forfeited], pal, false))
	var xp_recipients := int(result.get("xp_recipients", 0))
	if xp_recipients > 0:
		col.add_child(UiKit.caption("SQUAD XP +%d SPLIT %d WAYS" % [int(result.get("xp_pool", rp_banked)), xp_recipients], pal, false))
	col.add_child(UiKit.caption(String(result["reason"]), pal, false))
	var summary := "%d/%d checkpoints reached · %d/%d operatives standing · %.1f s" % [
		int(result["reached"]), int(result["checkpoints"]), int(result["alive"]),
		int(result["operatives"]), float(result["ticks"]) * SimWorld.DT,
	]
	if result.has("survivors"):
		summary = "Standing: P1 %d/2 · P2 %d/2 · %.1f s" % [result.survivors[0], result.survivors[1], float(result.ticks) * SimWorld.DT]
	col.add_child(UiKit.caption(summary, pal))
	if result.has("seed"):
		# PR-C (M9): the mission seed, so a run can be reproduced exactly.
		col.add_child(UiKit.caption("MISSION SEED %d · same seed, same dice" % int(result["seed"]), pal))
	var next_path := String(result.get("next_map_path", ""))
	if next_path != "" and bool(result.get("completed", false)):
		col.add_child(UiKit.button("NEXT OPERATION", _on_next, settings))
	if bool(result.get("can_replan", true)):
		col.add_child(UiKit.button("REPLAN", _retry, settings))
	col.add_child(UiKit.button("RETURN", _leave, settings))
	col.add_child(UiKit.heading("TIMELINE", pal, 28))
	var timeline_txt := "\n".join(PackedStringArray(_timeline_lines()))
	col.add_child(UiKit.caption(timeline_txt, pal, false))
	var max_tick := maxi(1, int(result.get("ticks", 0)))
	scrub_label = UiKit.caption("SCRUB TICK %d / %d" % [max_tick, max_tick], pal)
	scrub_label.name = "ScrubTickLabel"
	col.add_child(scrub_label)
	scrubber = HSlider.new()
	scrubber.name = "ReplayScrubber"
	scrubber.min_value = 0.0
	scrubber.max_value = float(max_tick)
	scrubber.step = 1.0
	scrubber.value = float(max_tick)
	scrubber.custom_minimum_size = Vector2(0.0, float(ThemeManager.touch_min(tm.accessible_scaling)) * 0.5)
	scrubber.value_changed.connect(_on_scrub_changed)
	col.add_child(scrubber)
	var replay := UiKit.button("REPLAY", _on_replay, settings)
	col.add_child(replay)
	var save_btn := UiKit.button("SAVE REPLAY", _on_save_replay, settings)
	save_btn.name = "SaveReplayButton"
	col.add_child(save_btn)
	save_status_label = UiKit.caption("", pal)
	save_status_label.name = "SaveReplayStatus"
	col.add_child(save_status_label)


func _timeline_lines() -> Array[String]:
	var out: Array[String] = []
	if result.is_empty():
		return out
	var journal: Array = result.get("journal", [])
	for e in journal:
		var ev := String(e.get("ev", ""))
		var t_sec := float(e.get("t", 0)) * SimWorld.DT
		if ev == "go_issued":
			out.append("t=%.1fs · GO-CODE %s" % [t_sec, String(e.get("code", "")).to_upper()])
		elif ev == "breach_opened":
			out.append("t=%.1fs · BREACH (%d,%d)" % [t_sec, int(e.get("cx", 0)), int(e.get("cy", 0))])
		elif ev == "shot" and bool(e.get("hit", false)):
			out.append("t=%.1fs · HIT op%d -> op%d (-%d HP)" % [t_sec, int(e.get("op", 0)), int(e.get("target", 0)), int(e.get("dmg", 0))])
		elif ev == "kia":
			out.append("t=%.1fs · KIA op%d" % [t_sec, int(e.get("op", 0))])
		elif ev == "funnel_hit":
			out.append("t=%.1fs · FUNNEL op%d" % [t_sec, int(e.get("op", 0))])
		elif ev == "ai_callout":
			out.append("t=%.1fs · AI %s" % [t_sec, String(e.get("callout", ""))])
		elif ev == "stairs_used":
			out.append("t=%.1fs · STAIRS -> F%d (%d,%d)" % [t_sec, int(e.get("floor", 0)) + 1, int(e.get("cx", 0)), int(e.get("cy", 0))])
		elif ev == "special_object_complete":
			out.append("t=%.1fs · %s COMPLETE (%d,%d)" % [t_sec, String(e.get("kind", "OBJECT")).to_upper(), int(e.get("cx", 0)), int(e.get("cy", 0))])
		elif ev == "bomb_detonated":
			out.append("t=%.1fs · BOMB DETONATED (%d,%d)" % [t_sec, int(e.get("cx", 0)), int(e.get("cy", 0))])
		if out.size() >= 10:
			break
	var ops := int(result["operatives"])
	var alive := int(result["alive"])
	var t := float(result["ticks"]) * SimWorld.DT
	out.append("Reached checkpoints: %d/%d at t=%.1fs" % [int(result["reached"]), int(result["checkpoints"]), t])
	out.append("Operatives standing: %d/%d (alive)" % [alive, ops])
	return out


func _on_scrub_changed(val: float) -> void:
	var tick_val := int(round(val))
	var max_tick := int(result.get("ticks", 0))
	if scrub_label != null:
		scrub_label.text = "SCRUB TICK %d / %d" % [tick_val, max_tick]
	if _bg_rect != null:
		_bg_rect.color.a = 0.16
	scrub_requested.emit(tick_val)


func _on_next() -> void:
	var np := String(result.get("next_map_path", ""))
	if np != "":
		next_mission_requested.emit(np)


func set_save_status(msg: String) -> void:
	if save_status_label != null:
		save_status_label.text = msg


func _on_replay() -> void:
	if not replay_requested.get_connections().is_empty():
		replay_requested.emit()
	else:
		# PR-J (M6): the LOADING route was removed (routed dead-end: no
		# progress driver, no exit). Fall back to TITLE, as _leave does
		# when there is no result to show.
		ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)


func _on_save_replay() -> void:
	save_replay_requested.emit()


func _retry() -> void:
	retry_requested.emit()


func _leave() -> void:
	if not result.is_empty():
		leave_requested.emit()
	else:
		ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)
