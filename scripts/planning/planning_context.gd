# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PlanningContext
extends RefCounted


const OPERATIVE_COUNT := 2
const NODE_BUTTON_PX := 96
const GREYBOX_SOURCE := "greybox_default"
const ROUTE_HINT := "Hold unit & draw, or switch to TAP mode."

# Scene root and engine service references (typed as Node2D/Node to avoid
# any cyclic class_name dependency on the scene root).
var root_node: Node2D = null
var event_bus: Node = null
var tactical_audio: Node = null
var tactical_constants: TacticalConstants = TacticalConstants.new()

# Core map, simulation, camera, and visual layer objects.
var map: GreyboxMap = null
var map_source: String = ""
var world: SimWorld = null
var tm: ThemeManager = null
var renderer: MapRenderer = null
var prop_layer: PropLayer = null
var props: PropsPlacement = null
var fog: FogLayer = null
var overlay: TacticalOverlay = null
var vfx: TacticalVfx = null
var camera: MissionCamera = null
var view3d: WorldView3D = null
var controller: PlanningController = null
var fof_gizmo: FofConeGizmo = null
var tutorial: TutorialOverlay = null
var prep_flow: MissionPrepFlow = null
var tap_in: TapInController = null
var lockstep: LockstepSession = null
var squad_hud: SquadHud = null
var loupe: PipLoupe = null
var radial_menu: RadialMenu = null

# HUD controls owned by PlanningHudPresenter.
var hud_canvas: CanvasLayer = null
var tool_bar: HBoxContainer = null
var hud: HBoxContainer = null
var view_bar: VBoxContainer = null
var node_menu: PanelContainer = null
var aim_button: Button = null
var node_buttons: Dictionary = {}
var menu_button: Button = null
var mode_button: Button = null
var floor_button: Button = null
var auto_button: Button = null
var ghost_button: Button = null
var landmark_button: Button = null
var execute_button: Button = null
var alpha_button: Button = null
var bravo_button: Button = null
var charlie_button: Button = null
var delta_button: Button = null
var reset_button: Button = null
var view_button: Button = null
var yaw_ccw_button: Button = null
var yaw_cw_button: Button = null
var pitch_button: Button = null
var status_label: Label = null
var seed_label: Label = null
var cpu_label: Label = null

# Mission, deployment, authoring, multiplayer, and replay state.
var squads: SquadConfig = SquadConfig.new()
var spawn_cells: Array[Vector2i] = []
var mission_loadout: Array = []
var two_player_config: Dictionary = {}
var mission_seed: int = 0
var mission_difficulty: int = int(SimConstants.Difficulty.VETERAN)
var local_faction_id: int = 0
var plans: Dictionary = {}
var route_cells: Dictionary = {}
var floor_segments: Dictionary = {}
var route_waits: Dictionary = {}
var route_orders: Dictionary = {}
var invalid_routes: Dictionary = {}
var selected_op: int = -1
var selected_node: Vector2i = RoutePlanner.NO_CELL
var active_floor: int = 0
var landmark_idx: int = -1
var scan_mode: bool = false
var preview_dirty: bool = false
var checkpoints: Array[Vector3i] = []
var exits: Array[Vector3i] = []
var reached_checkpoints: Dictionary = {}
var lan_committed: bool = false
var pass_play_stage: int = 0
var plan_deadline_msec: int = 0
var plan_seconds_left: int = 0
var p1_salt: String = ""
var p1_commitment: String = ""
var execute_press_generation: int = 0
var execute_press_seen_generation: int = -1
var pending_go_codes: Array[StringName] = []
var pending_pass_codes: Array[Dictionary] = []
var initial_snapshot: MissionSnapshot = null
var last_manifest: ReplayManifest = null
var active_replay_manifest: ReplayManifest = null
var replay_events: Array[Dictionary] = []
var replay_cursor: int = 0
var vault_watch: bool = false
var result_view: AarScreen = null

# Cross-controller coordinator callbacks bound by the scene root on init.
var cb_set_status: Callable = Callable()
var cb_rebuild_world: Callable = Callable()
var cb_refresh_floor_visuals: Callable = Callable()
var cb_set_active_floor: Callable = Callable()
var cb_set_phase_controls: Callable = Callable()
var cb_refresh_seed_label: Callable = Callable()
var cb_refresh_command_points: Callable = Callable()
var cb_refresh_node_menu: Callable = Callable()
var cb_refresh_routes_3d: Callable = Callable()
var cb_sync_tokens: Callable = Callable()
var cb_update_fog: Callable = Callable()
var cb_follow_camera: Callable = Callable()
var cb_fit_and_center_camera: Callable = Callable()
var cb_begin_execution: Callable = Callable()
var cb_on_execute_pressed: Callable = Callable()
var cb_on_execute_button_pressed: Callable = Callable()
var cb_record_execute_press: Callable = Callable()
var cb_invalidate_execute_press: Callable = Callable()
var cb_on_reset_pressed: Callable = Callable()
var cb_go_back: Callable = Callable()
var cb_toggle_view3d: Callable = Callable()
var cb_toggle_input_mode: Callable = Callable()
var cb_cycle_floor: Callable = Callable()
var cb_cycle_landmark: Callable = Callable()
var cb_apply_auto_plan: Callable = Callable()
var cb_run_ghost_preview: Callable = Callable()
var cb_select_go_code: Callable = Callable()
var cb_assign_wait_go_code: Callable = Callable()
var cb_on_operative_selected: Callable = Callable()
var cb_apply_turn_controllability: Callable = Callable()
var cb_clear_route: Callable = Callable()
var cb_drop_kia_from_deployment: Callable = Callable()
var cb_start_plan_timer: Callable = Callable()
var cb_maybe_aar: Callable = Callable()
var cb_start_replay: Callable = Callable()
var cb_resolve_mission_seed: Callable = Callable()
var cb_configure_tokens: Callable = Callable()
var cb_haptic: Callable = Callable()
var cb_set_node_order: Callable = Callable()
var cb_toggle_aim: Callable = Callable()
var cb_clear_node: Callable = Callable()
var cb_dismiss_node_menu: Callable = Callable()
var cb_planning_floor_for_op: Callable = Callable()
var cb_planning_cell_for_op: Callable = Callable()
var cb_refresh_floor_routes_2d: Callable = Callable()


func viewport_size() -> Vector2:
	if root_node == null:
		return Vector2.ZERO
	return root_node.get_viewport_rect().size


func is_lan() -> bool:
	return String(two_player_config.get("transport", "")) == "lan"


func lan_side() -> int:
	return 1 if String(two_player_config.get("role", "host")) == "client" else 0


func is_2p() -> bool:
	return not two_player_config.is_empty()


func is_pvp() -> bool:
	return String(two_player_config.get("mode", "")) == "pvp"


func is_extraction() -> bool:
	return is_pvp() and two_player_config.get("submode", "") == "extraction"


func is_pass_play() -> bool:
	return String(two_player_config.get("transport", "")) == "pass_play"


func assigned_squad_for(op_id: int) -> StringName:
	if vault_watch:
		for squad in SquadConfig.SQUADS:
			if squads.members(squad).has(op_id):
				return squad
	if op_id >= 0 and op_id < mission_loadout.size():
		return StringName(String((mission_loadout[op_id] as Dictionary).get("squad", "red")))
	return SquadConfig.SQUADS[op_id % SquadConfig.SQUADS.size()]


func turn_ops(player_idx: int) -> Array[int]:
	var out: Array[int] = []
	if not is_2p():
		for i in range(spawn_cells.size()):
			out.append(i)
		return out
	for i in range(player_idx * 2, mini(player_idx * 2 + 2, spawn_cells.size())):
		out.append(i)
	return out


func plan_visible(op_id: int) -> bool:
	return not is_pvp() or turn_ops(local_faction_id).has(op_id)


func lan_input_blocked() -> bool:
	return is_lan() and active_replay_manifest == null and (lockstep == null or lockstep.sync_error != "" or lockstep.finishing() or not lockstep.is_peer_connected())


func planning_hint() -> String:
	if is_extraction():
		return "Copy intel at a checkpoint. Take that operative to an amber exit."
	if is_pvp():
		if local_faction_id == 1:
			return "P2 · Defend the checkpoints or eliminate the breachers."
		return "P1 · Secure the checkpoints and reach an exit, or eliminate the defenders."
	if checkpoints.is_empty() and exits.is_empty():
		return "Ground-floor practice. " + ROUTE_HINT
	var goal := "Reach the marked checkpoints. " if not checkpoints.is_empty() else ""
	if not exits.is_empty():
		goal += "Finish a route at an amber exit. "
	if map != null and map.floor_count > 1:
		goal = ("Multi-floor (%dF). Route to cyan stair tiles. " % map.floor_count) + goal
	return goal + ROUTE_HINT


func node_storage_key(cell: Vector2i) -> Variant:
	if map != null and map.floor_count > 1:
		return Vector3i(cell.x, cell.y, active_floor)
	return cell


static func key_cell(k: Variant) -> Vector2i:
	if k is Vector3i:
		return Vector2i((k as Vector3i).x, (k as Vector3i).y)
	return k as Vector2i


static func key_floor(k: Variant) -> int:
	if k is Vector3i:
		return (k as Vector3i).z
	return 0


static func cell_name(cell: Vector2i) -> String:
	return "%s%02d" % [MapRenderer.col_letter(cell.x), cell.y + 1]
