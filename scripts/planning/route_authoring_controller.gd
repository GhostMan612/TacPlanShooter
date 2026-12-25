# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name RouteAuthoringController
extends RefCounted


var _ctx: PlanningContext = null


func _init(ctx: PlanningContext = null) -> void:
	_ctx = ctx


func clear_route(op_id: int) -> void:
	for store in [_ctx.plans, _ctx.route_cells, _ctx.route_waits, _ctx.route_orders, _ctx.floor_segments, _ctx.invalid_routes]:
		store.erase(op_id)
	_ctx.preview_dirty = true


func find_segment_index(segs: Array, floor_idx: int) -> int:
	for i in range(segs.size()):
		if int(segs[i].get("floor", -1)) == floor_idx:
			return i
	return -1


func find_segment_on_floor(op_id: int, floor_idx: int) -> Dictionary:
	if not _ctx.floor_segments.has(op_id):
		return {}
	var segs: Array = _ctx.floor_segments[op_id]
	var idx := find_segment_index(segs, floor_idx)
	return segs[idx] if idx >= 0 else {}


func planning_cell_for_op(op_id: int, floor_idx: int) -> Vector2i:
	if _ctx.floor_segments.has(op_id):
		var seg := find_segment_on_floor(op_id, floor_idx)
		if not seg.is_empty():
			return seg["start"]
	if op_id >= 0 and op_id < _ctx.spawn_cells.size():
		return _ctx.spawn_cells[op_id]
	return Vector2i.ZERO


func planning_floor_for_op(op_id: int) -> int:
	if _ctx.floor_segments.has(op_id) and not find_segment_on_floor(op_id, _ctx.active_floor).is_empty():
		return _ctx.active_floor
	return 0


func marks_on_floor(op_id: int, floor_idx: int) -> Dictionary:
	var marks := {}
	var waits: Dictionary = _ctx.route_waits.get(op_id, {})
	for k in waits.keys():
		if PlanningContext.key_floor(k) == floor_idx:
			var c := PlanningContext.key_cell(k)
			marks[c] = String(waits[k]).substr(0, 1).to_upper()
	var orders: Dictionary = _ctx.route_orders.get(op_id, {})
	for k in orders.keys():
		if PlanningContext.key_floor(k) == floor_idx:
			var c := PlanningContext.key_cell(k)
			marks[c] = String(marks.get(c, "")) + "*"
	return marks


func erase_floor_node_attrs(op_id: int, from_floor: int) -> void:
	for dict_root in [_ctx.route_waits, _ctx.route_orders]:
		if not dict_root.has(op_id):
			continue
		var d: Dictionary = dict_root[op_id]
		for k in d.keys():
			if PlanningContext.key_floor(k) == from_floor:
				d.erase(k)


func refresh_routes_3d() -> void:
	if _ctx.view3d == null or _ctx.view3d.route_overlay == null:
		return
	var visible_routes := {}
	var teams := {}
	var waits := {}
	for id in range(_ctx.spawn_cells.size()):
		if not _ctx.plan_visible(id):
			continue
		var cells := current_leg_cells(id, _ctx.active_floor)
		if not cells.is_empty():
			cells.push_front(planning_cell_for_op(id, _ctx.active_floor))
			visible_routes[id] = cells
			teams[id] = _ctx.assigned_squad_for(id)
			for k in _ctx.route_waits.get(id, {}):
				if PlanningContext.key_floor(k) == _ctx.active_floor:
					waits[PlanningContext.key_cell(k)] = _ctx.route_waits[id][k]
	var modes := {}
	for op_id in _ctx.route_orders.keys():
		if not _ctx.plan_visible(op_id):
			continue
		var orders: Dictionary = _ctx.route_orders[op_id]
		for k in orders.keys():
			if PlanningContext.key_floor(k) != _ctx.active_floor:
				continue
			var order: Dictionary = orders[k]
			if order.has("mode"):
				var mode_name := StringName(String(order["mode"]))
				var short := String(SimConstants.POINT_MODE_SHORT.get(mode_name, String(mode_name).to_upper().substr(0, 3)))
				modes[PlanningContext.key_cell(k)] = short
	_ctx.view3d.route_overlay.set_routes(visible_routes, _ctx.active_floor, teams, modes, waits)


func refresh_floor_routes_2d() -> void:
	if _ctx.controller == null:
		return
	for i in range(_ctx.spawn_cells.size()):
		if _ctx.floor_segments.has(i):
			var seg := find_segment_on_floor(i, _ctx.active_floor)
			if seg.is_empty():
				_ctx.controller.show_route(i, PackedVector2Array())
				_ctx.controller.show_waits(i, {})
			else:
				_ctx.controller.show_route(i, RoutePlanner.path_points_px(seg["start"], current_leg_cells(i, _ctx.active_floor)))
				_ctx.controller.show_waits(i, marks_on_floor(i, _ctx.active_floor))
		elif _ctx.active_floor == 0 and _ctx.route_cells.has(i):
			_ctx.controller.show_route(i, RoutePlanner.path_points_px(_ctx.spawn_cells[i], current_leg_cells(i, 0)))
			_ctx.controller.show_waits(i, marks_on_floor(i, 0))
		else:
			_ctx.controller.show_route(i, PackedVector2Array())
			_ctx.controller.show_waits(i, {})
		_ctx.controller.route_line(i).visible = _ctx.plan_visible(i) and not _ctx.view3d.is_active()


func on_route_committed(op_id: int, waypoints: Array[Vector2i], extend: bool = false) -> void:
	if _ctx.lan_committed or _ctx.result_view != null or not _ctx.squad_hud.can_select(op_id):
		return
	if _ctx.tutorial != null:
		_ctx.tutorial.notify_route()
	if SimClock.phase != SimClock.Phase.PLANNING or op_id < 0 or op_id >= _ctx.spawn_cells.size():
		return
	var fmap := _ctx.world.map_on_floor(_ctx.active_floor) if _ctx.world != null else _ctx.map
	var segs: Array = _ctx.floor_segments.get(op_id, [])
	if segs.is_empty():
		segs = [{"floor": 0, "start": _ctx.spawn_cells[op_id], "cells": [], "stair_to_floor": -1, "stair_to_cell": Vector2i.ZERO}]
	var seg_idx := find_segment_index(segs, _ctx.active_floor)
	if seg_idx < 0:
		_ctx.cb_set_status.call("Route %s to a stairwell to reach F%d first." % [_ctx.squad_hud.callsign(op_id), _ctx.active_floor + 1])
		return
	while segs.size() > seg_idx + 1:
		var dropped: Dictionary = segs.pop_back()
		erase_floor_node_attrs(op_id, int(dropped.get("floor", 0)))
	var seg: Dictionary = segs[seg_idx]
	var start: Vector2i = seg["start"]
	var result := RoutePlanner.plan(fmap, start, waypoints)
	var cells: Array[Vector2i] = result["cells"]
	var blocked: Vector2i = result["blocked_at"]
	var took_stair := {}
	if _ctx.map != null and _ctx.map.floor_count > 1 and blocked == RoutePlanner.NO_CELL and not cells.is_empty():
		var stair := fmap.stair_at(_ctx.active_floor, cells[cells.size() - 1])
		if not stair.is_empty():
			took_stair = stair
	seg["cells"] = cells
	seg["stair_to_floor"] = int(took_stair.get("to_floor", -1)) if not took_stair.is_empty() else -1
	seg["stair_to_cell"] = Vector2i(int(took_stair["to_cell"][0]), int(took_stair["to_cell"][1])) if not took_stair.is_empty() else Vector2i.ZERO
	segs[seg_idx] = seg
	if not extend:
		erase_floor_node_attrs(op_id, _ctx.active_floor)
	if not took_stair.is_empty():
		segs.append({
			"floor": int(seg["stair_to_floor"]),
			"start": seg["stair_to_cell"],
			"cells": [],
			"stair_to_floor": -1,
			"stair_to_cell": Vector2i.ZERO,
		})
	if _ctx.map != null and _ctx.map.floor_count > 1:
		_ctx.floor_segments[op_id] = segs
	else:
		_ctx.floor_segments.erase(op_id)
		_ctx.route_cells[op_id] = cells
	_ctx.selected_node = RoutePlanner.NO_CELL
	_ctx.squad_hud.touch_operative(op_id)
	compile_route(op_id)
	if blocked != RoutePlanner.NO_CELL:
		_ctx.invalid_routes[op_id] = blocked
	else:
		_ctx.invalid_routes.erase(op_id)
	_ctx.cb_rebuild_world.call()
	_ctx.cb_refresh_floor_visuals.call()
	var who := _ctx.squad_hud.callsign(op_id)
	if blocked != RoutePlanner.NO_CELL:
		_ctx.cb_set_status.call("%s route blocked at %s. Redraw to continue." % [who, PlanningContext.cell_name(blocked)])
	elif not took_stair.is_empty():
		var next_f := int(seg["stair_to_floor"])
		_ctx.cb_set_active_floor.call(next_f)
		_ctx.cb_set_status.call("%s ascended stairs to F%d! Draw F%d route." % [who, next_f + 1, next_f + 1])
	else:
		var doors := (_ctx.plans[op_id] as Array).size() - (_ctx.route_cells[op_id] as Array).size()
		var action_note := " · %d door action%s" % [doors, "" if doors == 1 else "s"] if doors > 0 else ""
		_ctx.cb_set_status.call("%s route set · %d cells%s. Tap route cell for orders." % [who, (_ctx.route_cells[op_id] as Array).size(), action_note])


func on_operative_selected(op_id: int) -> void:
	if _ctx.active_replay_manifest != null or not _ctx.squad_hud.can_select(op_id):
		return
	_ctx.selected_op = op_id
	_ctx.selected_node = RoutePlanner.NO_CELL
	for token in _ctx.controller.tokens:
		token.set_selected(token.op_id == op_id)
	if SimClock.phase == SimClock.Phase.PLANNING:
		_ctx.cb_set_phase_controls.call(false)
	elif SimClock.phase == SimClock.Phase.EXECUTION and _ctx.tap_in != null:
		_ctx.tap_in.op_id = op_id
		_ctx.cb_haptic.call()
		if _ctx.tutorial != null:
			_ctx.tutorial.notify_tapin()
		_ctx.cb_refresh_command_points.call()
		if _ctx.world.has_suspended_plan(op_id):
			_ctx.cb_set_status.call("%s · Tap to redirect or REL AI to resume." % _ctx.squad_hud.callsign(op_id))
		else:
			_ctx.cb_set_status.call("TAP-IN %s · Tap a cell to redirect (1 CP)." % _ctx.squad_hud.callsign(op_id))


func on_execution_cell_tapped(cell: Vector2i) -> void:
	if _ctx.active_replay_manifest != null or SimClock.phase != SimClock.Phase.EXECUTION or _ctx.result_view != null or _ctx.world == null or _ctx.tap_in == null:
		return
	if _ctx.lan_input_blocked():
		_ctx.cb_set_status.call(_ctx.lockstep.sync_error if _ctx.lockstep != null and _ctx.lockstep.sync_error != "" else "LAN disconnected. Return to the lobby.")
		return
	var fmap := _ctx.world.map_on_floor(_ctx.active_floor)
	if not fmap.in_bounds(cell) or fmap.is_solid(cell):
		return
	var target_id := _ctx.tap_in.op_id if _ctx.tap_in.op_id >= 0 else (_ctx.selected_op if _ctx.selected_op >= 0 else 0)
	var target_op: SimOperative = null
	for o in _ctx.world.operatives:
		if o.id == target_id and o.faction_id == _ctx.local_faction_id:
			target_op = o
			break
	if target_op == null or target_op.floor_idx != _ctx.active_floor:
		return
	if not _ctx.squad_hud.can_select(target_id):
		return
	if _ctx.world.tapin_handoff_remaining(target_id) > 0:
		_ctx.cb_set_status.call("Radio handoff in progress.")
	elif _ctx.tap_in.ingest_cell_target(target_op, cell):
		_ctx.cb_set_status.call("TAP-IN queued: %s → %s" % [_ctx.squad_hud.callsign(target_op.id), PlanningContext.cell_name(cell)])
	elif not _ctx.world.can_reach_redirect(target_op, cell):
		_ctx.cb_set_status.call("No open path to %s. Tap a reachable cell." % PlanningContext.cell_name(cell))
	elif _ctx.world.tapin_points_for(target_id) <= 0:
		_ctx.cb_set_status.call("No Command Points left for Tap-In.")
	else:
		_ctx.cb_set_status.call("Tap-In on cooldown for %s." % _ctx.squad_hud.callsign(target_op.id))


func on_route_node_tapped(cell: Vector2i) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _ctx.result_view != null or _ctx.lan_committed:
		return
	var fmap := _ctx.world.map_on_floor(_ctx.active_floor) if _ctx.world != null else _ctx.map
	if not fmap.in_bounds(cell):
		return
	if _ctx.aim_button.button_pressed and _ctx.selected_node != RoutePlanner.NO_CELL:
		_ctx.fof_gizmo.snap_bearing_from_world(GridUtil.cell_center_px(cell))
		return
	if _ctx.scan_mode:
		var vis := int(TacticalScanner.Visibility.LIVE)
		if _ctx.world != null and _ctx.active_floor == 0 and _ctx.world.overlay_get(&"fog", cell) >= 255:
			vis = int(TacticalScanner.Visibility.UNSEEN)
		var report := TacticalScanner.inspect_cell(fmap, _ctx.world, _ctx.active_floor, cell, vis)
		var r_lines: Array[String] = report.get("lines", [])
		var summary := String(report.get("title", "SCAN"))
		if not r_lines.is_empty():
			summary += " | " + r_lines[0]
		_ctx.cb_set_status.call("SCAN: " + summary)
		return
	if _ctx.controller != null and (_ctx.controller.tap_to_cell_mode or _ctx.view3d.is_active()):
		for i in range(_ctx.spawn_cells.size()):
			if not _ctx.squad_hud.can_select(i):
				continue
			if planning_cell_for_op(i, _ctx.active_floor) == cell:
				if not find_segment_on_floor(i, _ctx.active_floor).is_empty() or _ctx.active_floor == 0:
					_ctx.squad_hud.touch_operative(i)
					_ctx.selected_node = cell if has_route_node(i, cell) else RoutePlanner.NO_CELL
					_ctx.cb_set_phase_controls.call(false)
					if _ctx.selected_node != RoutePlanner.NO_CELL:
						show_selected_node()
					return
		var tap_op := _ctx.selected_op if _ctx.selected_op >= 0 else 0
		if tap_op < 0 or tap_op >= _ctx.spawn_cells.size():
			tap_op = 0
		var other_op := -1
		for i in range(_ctx.spawn_cells.size()):
			if i != tap_op and _ctx.squad_hud.can_select(i) and has_route_node(i, cell):
				other_op = i
				break
		if other_op >= 0:
			_ctx.squad_hud.touch_operative(other_op)
			_ctx.selected_node = cell
			_ctx.cb_set_phase_controls.call(false)
			show_selected_node()
			return
		if not has_route_node(tap_op, cell) and not fmap.is_solid(cell):
			var leg := current_leg_cells(tap_op, _ctx.active_floor)
			var tail := leg[leg.size() - 1] if not leg.is_empty() else planning_cell_for_op(tap_op, _ctx.active_floor)
			# M18: planning-phase tap extension — the extended waypoints are
			# committed via RoutePlanner.plan, which injects a breach action
			# for solid door cells, so the extension may route through a
			# closed door (through_doors=true).
			var step_path := GridPathfinder.find_path(fmap, tail, cell, true)
			if step_path.size() >= 2:
				var wps: Array[Vector2i] = []
				for c in leg:
					wps.append(c)
				for idx in range(1, step_path.size()):
					wps.append(step_path[idx])
				on_route_committed(tap_op, wps, true)
				return
	_ctx.selected_node = RoutePlanner.NO_CELL
	if has_route_node(_ctx.selected_op, cell):
		_ctx.selected_node = cell
	else:
		for op_id in range(_ctx.spawn_cells.size()):
			if _ctx.squad_hud.can_select(op_id) and has_route_node(op_id, cell):
				_ctx.squad_hud.touch_operative(op_id)
				_ctx.selected_node = cell
				break
	_ctx.cb_set_phase_controls.call(false)
	if _ctx.selected_node != RoutePlanner.NO_CELL:
		show_selected_node()


func current_leg_cells(op_id: int, floor_idx: int) -> Array[Vector2i]:
	if _ctx.floor_segments.has(op_id):
		var seg := find_segment_on_floor(op_id, floor_idx)
		var out: Array[Vector2i] = []
		if not seg.is_empty():
			for c in seg.get("cells", []):
				out.append(c as Vector2i)
		return out
	var out2: Array[Vector2i] = []
	if floor_idx == 0 and _ctx.route_cells.has(op_id):
		for c in _ctx.route_cells[op_id]:
			out2.append(c as Vector2i)
	return out2


func has_route_node(op_id: int, cell: Vector2i) -> bool:
	if _ctx.floor_segments.has(op_id):
		var seg := find_segment_on_floor(op_id, _ctx.active_floor)
		if seg.is_empty():
			return false
		var leg: Array = seg.get("cells", [])
		return not leg.is_empty() and (cell == seg["start"] or leg.has(cell))
	if _ctx.active_floor != 0 or not _ctx.route_cells.has(op_id):
		return false
	var cells: Array[Vector2i] = _ctx.route_cells[op_id]
	return not cells.is_empty() and (cell == _ctx.spawn_cells[op_id] or cells.has(cell))


func show_selected_node() -> void:
	var summary := node_summary(_ctx.selected_op, _ctx.selected_node)
	var detail := "Set orders below or a WAIT code." if summary.is_empty() else summary
	_ctx.cb_set_status.call("%s · %s · %s" % [_ctx.squad_hud.callsign(_ctx.selected_op), PlanningContext.cell_name(_ctx.selected_node), detail])
	refresh_node_menu()


func node_order(op_id: int, cell: Vector2i) -> Dictionary:
	var orders: Dictionary = _ctx.route_orders.get(op_id, {})
	var k3 := Vector3i(cell.x, cell.y, _ctx.active_floor)
	if orders.has(k3):
		return orders[k3]
	if _ctx.active_floor == 0 and orders.has(cell):
		return orders[cell]
	return {}


func node_summary(op_id: int, cell: Vector2i) -> String:
	var parts := PackedStringArray()
	var order := node_order(op_id, cell)
	if order.has("stance"):
		parts.append(String(order["stance"]).to_upper())
	if order.has("mode"):
		parts.append(String(order["mode"]).to_upper())
	if order.has("fof"):
		parts.append(facing_label(int(order["fof"])))
	var waits: Dictionary = _ctx.route_waits.get(op_id, {})
	var w_val: Variant = RoutePlanner._node_entry(waits, cell, _ctx.active_floor, false)
	if w_val != null:
		parts.append("WAIT " + String(w_val).to_upper())
	if order.has("action"):
		parts.append(action_label(int(order["action"])))
	return " · ".join(parts)


static func facing_label(bearing: int) -> String:
	if bearing < 0:
		return "FACE FREE"
	if bearing == 0:
		return "FACE E"
	if bearing == 90:
		return "FACE S"
	if bearing == 180:
		return "FACE W"
	if bearing == 270:
		return "FACE N"
	return "FACE %d" % bearing


static func action_label(kind: int) -> String:
	if kind == int(AgentCommand.ActionKind.FLASHBANG):
		return "FLASHBANG"
	if kind == int(AgentCommand.ActionKind.FRAG):
		return "FRAG"
	if kind == int(AgentCommand.ActionKind.TEAR_GAS):
		return "GAS"
	if kind == int(AgentCommand.ActionKind.LOCKPICK):
		return "LOCKPICK"
	if kind == int(AgentCommand.ActionKind.UNDERDOOR_CAM):
		return "CAM"
	if kind == int(AgentCommand.ActionKind.SMOKE):
		return "SMOKE"
	return "ACTION"


func toggle_aim() -> void:
	refresh_node_menu()
	if _ctx.aim_button.button_pressed:
		_ctx.cb_set_status.call("Tap a map cell to set the field of fire. Tap AIM again to cancel.")
	else:
		show_selected_node()


func on_bearing_selected(deg: int) -> void:
	_ctx.aim_button.set_pressed_no_signal(false)
	if node_order(_ctx.selected_op, _ctx.selected_node).get("fof", -1) != deg:
		set_node_order("fof", deg)
	else:
		show_selected_node()


func dismiss_node_menu() -> void:
	_ctx.selected_node = RoutePlanner.NO_CELL
	_ctx.cb_set_phase_controls.call(false)
	_ctx.cb_set_status.call(_ctx.planning_hint())


func set_node_order(key: String, value: Variant) -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _ctx.result_view != null or _ctx.selected_node == RoutePlanner.NO_CELL or _ctx.lan_committed:
		return
	var orders: Dictionary = _ctx.route_orders.get(_ctx.selected_op, {})
	var k: Variant = _ctx.node_storage_key(_ctx.selected_node)
	var order: Dictionary = orders.get(k, {})
	if order.has(key) and order[key] == value:
		order.erase(key)
	else:
		order[key] = value
	if order.is_empty():
		orders.erase(k)
	else:
		orders[k] = order
	_ctx.route_orders[_ctx.selected_op] = orders
	compile_route(_ctx.selected_op)
	refresh_routes_3d()
	_ctx.cb_rebuild_world.call()
	show_selected_node()


func clear_node() -> void:
	if SimClock.phase != SimClock.Phase.PLANNING or _ctx.selected_node == RoutePlanner.NO_CELL or _ctx.result_view != null or _ctx.lan_committed:
		return
	var k: Variant = _ctx.node_storage_key(_ctx.selected_node)
	var orders: Dictionary = _ctx.route_orders.get(_ctx.selected_op, {})
	orders.erase(k)
	if _ctx.active_floor == 0:
		orders.erase(_ctx.selected_node)
	_ctx.route_orders[_ctx.selected_op] = orders
	var waits: Dictionary = _ctx.route_waits.get(_ctx.selected_op, {})
	waits.erase(k)
	if _ctx.active_floor == 0:
		waits.erase(_ctx.selected_node)
	_ctx.route_waits[_ctx.selected_op] = waits
	compile_route(_ctx.selected_op)
	refresh_routes_3d()
	_ctx.cb_rebuild_world.call()
	show_selected_node()


func refresh_node_menu() -> void:
	if _ctx.node_menu == null:
		return
	var menu_open := SimClock.phase == SimClock.Phase.PLANNING and _ctx.result_view == null and _ctx.selected_node != RoutePlanner.NO_CELL
	_ctx.node_menu.visible = menu_open
	var aiming := menu_open and _ctx.aim_button.button_pressed
	for row in _ctx.node_menu.get_child(0).get_children():
		if row != _ctx.aim_button.get_parent():
			row.visible = not aiming
	_ctx.aim_button.text = "CANCEL AIM" if aiming else "AIM"
	if not menu_open:
		_ctx.aim_button.set_pressed_no_signal(false)
		if _ctx.fof_gizmo != null:
			_ctx.fof_gizmo.set_target(RoutePlanner.NO_CELL, -1)
		return
	var order := node_order(_ctx.selected_op, _ctx.selected_node)
	if _ctx.fof_gizmo != null:
		_ctx.fof_gizmo.set_target(_ctx.selected_node, int(order.get("fof", -1)))
		_ctx.fof_gizmo.visible = not _ctx.view3d.is_active()
	for key in _ctx.node_buttons:
		var entry: Array = _ctx.node_buttons[key]
		var b: Button = entry[2]
		b.set_pressed_no_signal(order.has(String(entry[0])) and order[String(entry[0])] == entry[1])


func compile_route(op_id: int) -> void:
	_ctx.preview_dirty = true
	_ctx.overlay.set_ghost_preview({})
	var waits: Dictionary = _ctx.route_waits.get(op_id, {})
	var orders: Dictionary = _ctx.route_orders.get(op_id, {})
	if _ctx.floor_segments.has(op_id):
		var segs: Array = _ctx.floor_segments[op_id]
		var all_cells: Array[Vector2i] = []
		for seg in segs:
			for c in seg.get("cells", []):
				all_cells.append(c as Vector2i)
		_ctx.route_cells[op_id] = all_cells
		_ctx.plans[op_id] = RoutePlanner.compile_multi_floor(_ctx.world.floor_maps, segs, waits, orders)
	else:
		var cells: Array[Vector2i] = _ctx.route_cells[op_id]
		_ctx.plans[op_id] = RoutePlanner.compile_commands(_ctx.map, _ctx.spawn_cells[op_id], cells, waits, orders)
	_ctx.controller.show_waits(op_id, marks_on_floor(op_id, _ctx.active_floor))


func assign_wait_go_code(code: StringName) -> void:
	if _ctx.selected_node == RoutePlanner.NO_CELL:
		return
	var waits: Dictionary = _ctx.route_waits.get(_ctx.selected_op, {})
	var previous: Variant = RoutePlanner._node_entry(waits, _ctx.selected_node, _ctx.active_floor, true)
	if previous != code:
		waits[_ctx.node_storage_key(_ctx.selected_node)] = code
	_ctx.route_waits[_ctx.selected_op] = waits
	compile_route(_ctx.selected_op)
	refresh_routes_3d()
	_ctx.cb_rebuild_world.call()
	show_selected_node()


func run_ghost_preview() -> Dictionary:
	if _ctx.map == null or _ctx.spawn_cells.is_empty() or _ctx.lan_committed or _ctx.active_replay_manifest != null or _ctx.result_view != null or SimClock.phase != SimClock.Phase.PLANNING:
		return {}
	var allowed: Array[int] = []
	if _ctx.is_pvp():
		allowed = _ctx.turn_ops(_ctx.local_faction_id)
	var seed_val := int(_ctx.cb_resolve_mission_seed.call())
	var res := GhostPreviewSim.simulate(_ctx.map, _ctx.spawn_cells, _ctx.plans, seed_val, allowed)
	if _ctx.view3d != null and _ctx.view3d.is_active():
		_ctx.cb_toggle_view3d.call()
	if _ctx.overlay != null:
		_ctx.overlay.set_ghost_preview(res)
	var collisions: Array = res.get("collisions", [])
	var suffix := "s" if collisions.size() != 1 else ""
	_ctx.cb_set_status.call("GHOST: %.1fs -> %d collision%s" % [float(res["total_ticks"]) * SimWorld.DT, collisions.size(), suffix])
	return res


func apply_auto_plan() -> int:
	if _ctx.world == null or _ctx.map == null or SimClock.phase != SimClock.Phase.PLANNING or _ctx.result_view != null or _ctx.lan_committed:
		return 0
	if _ctx.active_floor != 0:
		_ctx.cb_set_status.call("AUTO-PLAN stages F1 routes. Switch to F1 first.")
		return 0
	var allowed := _ctx.turn_ops(_ctx.pass_play_stage if _ctx.is_pass_play() else _ctx.lan_side())
	var fmap := _ctx.world.map_on_floor(0)
	var generated := AutoPlanner.build_default_plan(fmap, _ctx.spawn_cells, allowed)
	if generated.is_empty():
		_ctx.cb_set_status.call("AUTO-PLAN: no valid objective route found.")
		return 0
	var count := 0
	_ctx.selected_node = RoutePlanner.NO_CELL
	for k in generated.keys():
		var op_id := int(k)
		var entry: Dictionary = generated[k]
		var cells: Array[Vector2i] = []
		for c in entry.get("cells", []):
			cells.append(c as Vector2i)
		var has_upper := false
		if _ctx.floor_segments.has(op_id):
			for seg_value in _ctx.floor_segments[op_id]:
				var seg: Dictionary = seg_value
				if int(seg.get("floor", 0)) > 0 or int(seg.get("stair_to_floor", -1)) >= 0:
					has_upper = true
					break
		if has_upper:
			continue
		_ctx.route_waits[op_id] = (entry.get("waits", {}) as Dictionary).duplicate()
		_ctx.route_orders[op_id] = (entry.get("orders", {}) as Dictionary).duplicate(true)
		_ctx.invalid_routes.erase(op_id)
		if _ctx.map.floor_count > 1:
			_ctx.floor_segments[op_id] = [{
				"floor": 0,
				"start": _ctx.spawn_cells[op_id],
				"cells": cells,
				"stair_to_floor": -1,
				"stair_to_cell": Vector2i.ZERO,
			}]
		else:
			_ctx.floor_segments.erase(op_id)
			_ctx.route_cells[op_id] = cells
		compile_route(op_id)
		count += 1
	_ctx.cb_rebuild_world.call()
	_ctx.cb_refresh_floor_visuals.call()
	_ctx.cb_set_phase_controls.call(false)
	if count == 0:
		_ctx.cb_set_status.call("AUTO-PLAN skipped operatives with upstairs routes.")
	else:
		_ctx.cb_set_status.call("AUTO-PLAN: %d route%s staged (ALPHA breach sync)." % [count, "" if count == 1 else "s"])
	return count


func cycle_landmark(step: int = 1) -> Dictionary:
	if _ctx.map == null:
		return {}
	var lms := LandmarkCycler.collect_landmarks(_ctx.map, _ctx.mission_difficulty)
	if lms.is_empty():
		return {}
	_ctx.landmark_idx = posmod(_ctx.landmark_idx + step, lms.size())
	var lm: Dictionary = lms[_ctx.landmark_idx]
	var target_floor := int(lm.get("floor", 0))
	if target_floor != _ctx.active_floor:
		_ctx.cb_set_active_floor.call(target_floor)
	var cell: Vector2i = lm["cell"] as Vector2i
	if _ctx.camera != null:
		_ctx.camera.manual_override = true
		_ctx.camera.position = GridUtil.cell_center_px(cell)
		_ctx.camera.clamp_to_limits()
	if _ctx.view3d != null and _ctx.view3d.camera != null:
		_ctx.view3d.camera.focus(TouchRaycaster3D.cell_center(cell, _ctx.active_floor))
	if _ctx.landmark_button != null:
		_ctx.landmark_button.text = "LM %d/%d" % [_ctx.landmark_idx + 1, lms.size()]
	_ctx.cb_set_status.call("LM %d/%d · %s (%s)" % [_ctx.landmark_idx + 1, lms.size(), String(lm.get("label", "LANDMARK")), PlanningContext.cell_name(cell)])
	return lm
