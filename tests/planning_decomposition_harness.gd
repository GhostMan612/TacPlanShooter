# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const MAX_PLANNING_ROOT_LINES := 550
const GENESIS_HEADER := "# ============================================================\n# As Above, So Below. As Within, So Without.\n# The Future Dictates the Past and the Past is Always Present.\n# ============================================================"
const MODULAR_SCRIPTS: Array[String] = [
	"res://scripts/planning/planning_context.gd",
	"res://scripts/planning/mission_bootstrapper.gd",
	"res://scripts/planning/route_authoring_controller.gd",
	"res://scripts/planning/planning_hud_presenter.gd",
	"res://scripts/planning/multiplayer_match_coordinator.gd",
	"res://scripts/planning/replay_playback_controller.gd",
]
const FORBIDDEN_MARKERS: Array[String] = ["TODO", "FIXME", "HACK", "XXX"]

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_file_hygiene_and_dag()
	await _check_live_planning_lifecycle()
	print("[GT2_SPLIT] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check_file_hygiene_and_dag() -> void:
	var root_src := FileAccess.get_file_as_string("res://scripts/planning/planning_root.gd").replace("\r\n", "\n")
	var line_count := root_src.split("\n").size()
	_check(line_count <= MAX_PLANNING_ROOT_LINES, "planning_root.gd line count %d <= %d" % [line_count, MAX_PLANNING_ROOT_LINES])
	_check(root_src.begins_with(GENESIS_HEADER), "planning_root.gd has Genesis header")
	for path in MODULAR_SCRIPTS:
		_check(FileAccess.file_exists(path), "exists: " + path)
		var src := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		_check(src.begins_with(GENESIS_HEADER), "Genesis header: " + path)
		_check(src.find("PlanningRoot") == -1, "zero cycle to PlanningRoot: " + path)
		var has_stub := false
		for marker in FORBIDDEN_MARKERS:
			if src.find(marker) != -1:
				has_stub = true
		_check(not has_stub, "no TODO/FIXME/HACK/XXX stubs: " + path)
		var scr := load(path) as GDScript
		_check(scr != null and scr.can_instantiate() and scr.new() != null, "zero-arg constructible: " + path)


func _check_live_planning_lifecycle() -> void:
	ScreenRouter.clear_param("map_json")
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.clear_param("two_player_config")
	ScreenRouter.clear_param("replay_manifest")
	ScreenRouter.set_param("map_path", "res://data/maps/op01_glass_house.json")
	ScreenRouter.set_param("mission_seed", 4242)
	var packed := load("res://scenes/planning.tscn") as PackedScene
	_check(packed != null, "planning.tscn loads")
	if packed == null:
		return
	var board := packed.instantiate() as Node2D
	board.set_physics_process(false)
	root.add_child(board)
	await process_frame
	var controllers_ok: bool = board.get("_ctx") != null and board.get("_bootstrapper") != null and board.get("_authoring") != null and board.get("_hud_presenter") != null and board.get("_mp") != null and board.get("_replay") != null
	_check(controllers_ok, "all 5 controllers and PlanningContext live")
	var staged := int(board.call("apply_auto_plan"))
	_check(staged >= 1, "apply_auto_plan stages routes (%d)" % staged)
	var ghost: Dictionary = board.call("run_ghost_preview") as Dictionary
	_check(int(ghost.get("total_ticks", 0)) > 0, "run_ghost_preview returns simulation result")
	var lm: Dictionary = board.call("cycle_landmark", 1) as Dictionary
	_check(not lm.is_empty(), "cycle_landmark resolves a map landmark")
	var route_cells: Dictionary = board.get("route_cells") as Dictionary
	var cells: Array = route_cells.get(0, [])
	_check(not cells.is_empty(), "op 0 has compiled route cells")
	if not cells.is_empty():
		board.set("_selected_op", 0)
		board.set("_selected_node", cells[0] as Vector2i)
		board.call("_set_node_order", "stance", &"cautious")
		var order: Dictionary = board.call("node_order", 0, cells[0] as Vector2i) as Dictionary
		_check(order.get("stance") == &"cautious", "_set_node_order persists through RouteAuthoringController")
	board.call("_begin_execution")
	for _i in range(10):
		board.call("_physics_process", SimWorld.DT)
	var world: SimWorld = board.get("world") as SimWorld
	_check(world.tick == 10, "10 execution ticks stepped cleanly (tick=%d)" % world.tick)
	board.call("_show_result", false, "Decomposition lifecycle probe", world.operatives.size())
	_check(board.get("_result_view") != null and board.get("_last_manifest") != null, "_show_result builds AarScreen and captures manifest")
	board.call("scrub_replay_to_tick", 5)
	_check(world.tick == 5, "scrub_replay_to_tick restores tick 5 (tick=%d)" % world.tick)
	board.call("_on_reset_pressed")
	var clock: Node = root.get_node_or_null("/root/SimClock")
	_check(board.get("_result_view") == null and clock != null and int(clock.get("phase")) == 0, "_on_reset_pressed returns cleanly to PLANNING")
	board.queue_free()
	await process_frame


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[GT2_SPLIT] %s %s" % ["OK" if ok else "FAIL", what])
