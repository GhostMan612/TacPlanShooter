# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name LockstepSession
extends Node


const PORT: int = 7600
const HASH_SYNC_EVERY: int = 60
const PROTOCOL_VERSION := 2
const DELAY := SimConstants.LOCKSTEP_INPUT_DELAY_TICKS
const SYNC_TIMEOUT_MSEC := 10000
const MAX_PLAN_BYTES := 262144
const MAX_PACKET_BYTES := MAX_PLAN_BYTES * 2 + 1024


var peer: ENetMultiplayerPeer = null
var local_faction_id: int = 0
var pending_inputs: Array[Dictionary] = []
var received_packets: Array[Dictionary] = []
var last_sync_hash: String = ""
var session_active := false
var state: StringName = &"IDLE"
var local_handshake: Dictionary = {}
var remote_handshake: Dictionary = {}
var handshake_verified := false
var handshake_error: String = ""
var sync_error := ""
var _remote_id := 0
var _local_ops: Array[int] = []
var _remote_ops: Array[int] = []
var _local_frames: Dictionary = {}
var _remote_frames: Dictionary = {}
var _remote_next_tick := DELAY
var _frame_deadline := -1
var _local_result := {}
var _remote_result := {}
var _finish_deadline := -1
var _ack_sent := false
var result_confirmed := false
var _commit := CommitReveal.new()
var _plan := ""
var _salt := ""
var _remote_commitment := ""
var _revealed := false
var verified_peer_plan := ""
var _reveal_deadline := 0
var _commit_deadline := 0
var peer_preview := ""


func state_text() -> String:
	return String(state).to_upper()


static func is_whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and absf(float(value)) <= 2147483647.0 and value == int(value)


static func _hex(value: Variant, size: int) -> bool:
	if not value is String or value.length() != size:
		return false
	for i in range(size):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true


func build_handshake(mission_sha256: String, constants_sha256: String, rng_seed: Dictionary, match_seed: int = 0, mode: String = "", rules: Dictionary = {}) -> Dictionary:
	return {
		"kind": "lockstep_handshake",
		"protocol_version": PROTOCOL_VERSION,
		"mode": mode,
		"rules": rules.duplicate(true),
		"match_seed": match_seed,
		"mission_sha256": mission_sha256,
		"constants_sha256": constants_sha256,
		"rng_seed": rng_seed.duplicate(true),
	}


func send_handshake(mission_sha256: String, constants_sha256: String, rng_seed: Dictionary, match_seed: int = 0, mode: String = "", rules: Dictionary = {}) -> Dictionary:
	local_handshake = build_handshake(mission_sha256, constants_sha256, rng_seed, match_seed, mode, rules)
	handshake_verified = false
	handshake_error = ""
	send_packet(local_handshake)
	if not remote_handshake.is_empty():
		verify_remote_handshake(remote_handshake)
	return local_handshake


func verify_remote_handshake(remote: Dictionary) -> bool:
	remote_handshake = remote.duplicate(true)
	if not is_whole(remote.get("protocol_version")) or remote.protocol_version != PROTOCOL_VERSION:
		handshake_verified = false
		handshake_error = "protocol_version_mismatch"
		return false
	if local_handshake.is_empty():
		handshake_verified = false
		handshake_error = "local_handshake_missing"
		return false
	var check := TacticalPlanSchema.verify_lockstep_match(local_handshake, remote_handshake)
	handshake_verified = bool(check["ok"])
	if handshake_verified:
		handshake_error = ""
	else:
		var reasons: Array = check["reasons"]
		handshake_error = ",".join(PackedStringArray(reasons))
	return handshake_verified


func host(faction_id: int) -> void:
	host_on_port(faction_id, PORT)


func host_on_port(faction_id: int, port: int = PORT, bind_ip: String = "*") -> int:
	close_session()
	local_faction_id = faction_id
	peer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	var err: int = peer.create_server(port, 1)
	if err == OK:
		_open(&"HOSTING")
	return err


func connect_client(address: String) -> void:
	connect_on_port(address, PORT)


func connect_on_port(address: String, port: int = PORT) -> int:
	close_session()
	local_faction_id = 1
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_client(address, port)
	if err == OK:
		_open(&"CONNECTING")
	return err


func _open(initial_state: StringName) -> void:
	# This session consumes raw JSON. SceneMultiplayer would drain the same
	# ENet queue as RPC traffic before the lobby or planning board can poll.
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	session_active = true
	state = initial_state


func _on_peer_connected(id: int) -> void:
	_remote_id = id
	state = &"CONNECTED"


func _on_peer_disconnected(_id: int) -> void:
	_remote_id = 0
	state = &"DISCONNECTED"
	handshake_verified = false
	local_handshake.clear()
	remote_handshake.clear()
	handshake_error = ""
	received_packets.clear()
	if _ack_sent and sync_error.is_empty():
		# A peer may close the result screen immediately after receiving our
		# acknowledgement. Its matching terminal report is already verified.
		result_confirmed = true
		return
	_clear_plans()
	if not _local_ops.is_empty():
		sync_error = "Peer disconnected. Return to the lobby."


func close_session() -> void:
	if peer != null:
		peer.close()
	peer = null
	session_active = false
	state = &"IDLE"
	_remote_id = 0
	pending_inputs.clear()
	received_packets.clear()
	local_handshake.clear()
	remote_handshake.clear()
	handshake_verified = false
	handshake_error = ""
	_local_ops.clear()
	_remote_ops.clear()
	_local_frames.clear()
	_remote_frames.clear()
	_remote_next_tick = DELAY
	_frame_deadline = -1
	_local_result.clear()
	_remote_result.clear()
	_finish_deadline = -1
	_ack_sent = false
	result_confirmed = false
	_clear_plans()
	last_sync_hash = ""
	sync_error = ""


func is_peer_connected() -> bool:
	if not session_active or peer == null or _remote_id == 0:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func send_packet(payload: Dictionary) -> bool:
	if not is_peer_connected():
		return false
	peer.set_target_peer(_remote_id)
	return peer.put_packet(JSON.stringify(payload, "", true, true).to_utf8_buffer()) == OK


func assign_operators(local: Array[int], remote: Array[int]) -> void:
	_local_ops = local.duplicate()
	_remote_ops = remote.duplicate()
	if is_peer_connected() and peer.get_unique_id() == MultiplayerPeer.TARGET_PEER_SERVER:
		peer.refuse_new_connections = true


func _clear_plans() -> void:
	_plan = ""
	_salt = ""
	_remote_commitment = ""
	_revealed = false
	_reveal_deadline = 0
	_commit_deadline = 0
	verified_peer_plan = ""
	peer_preview = ""


func set_commit_deadline(planning_ends_msec: int) -> void:
	_commit_deadline = planning_ends_msec + SYNC_TIMEOUT_MSEC


func _shares_routes() -> bool:
	return handshake_verified and String(local_handshake.get("mode", "")).begins_with("coop:")


func share_preview(plan_json: String) -> bool:
	if not _shares_routes() or not _plan.is_empty() or sync_error != "" or not _valid_plan_size(plan_json):
		return false
	return send_packet({"kind": "plan_preview", "plans": plan_json})


static func _valid_plan_size(text: Variant) -> bool:
	return text is String and not text.is_empty() and text.to_utf8_buffer().size() <= MAX_PLAN_BYTES


func submit_plan(plan_json: String) -> bool:
	if not handshake_verified or sync_error != "" or not _plan.is_empty() or not _valid_plan_size(plan_json):
		return false
	_salt = CommitReveal.new_salt()
	if not send_packet({"kind": "plan_commit", "hash": _commit.commit(plan_json, _salt)}):
		return false
	_plan = plan_json
	_reveal_when_ready()
	return true


func _reveal_when_ready() -> void:
	if _revealed or _plan.is_empty() or _remote_commitment.is_empty():
		return
	_revealed = send_packet({"kind": "plan_reveal", "plans": _plan, "salt": _salt})
	_reveal_deadline = Time.get_ticks_msec() + SYNC_TIMEOUT_MSEC
	if not _revealed:
		sync_error = "Could not reveal the plan. Return to the lobby."


func _receive_plan(packet: Dictionary) -> void:
	if packet.kind == "plan_commit":
		var digest: Variant = packet.get("hash")
		if not _remote_commitment.is_empty() or not _hex(digest, 64):
			sync_error = "Invalid plan commitment. Return to the lobby."
			return
		_remote_commitment = digest
		_reveal_when_ready()
		return
	var plans: Variant = packet.get("plans")
	var salt: Variant = packet.get("salt")
	if not _revealed or not verified_peer_plan.is_empty() or not _valid_plan_size(plans) or not _hex(salt, 32) or not _commit.verify(plans, salt, _remote_commitment):
		sync_error = "Plan verification failed. Return to the lobby."
		return
	verified_peer_plan = plans


func queue_override(command: OverrideCommand) -> bool:
	if command == null or not handshake_verified or not _local_ops.has(command.op_id) or sync_error != "" or not pending_inputs.is_empty():
		return false
	var data := command.to_dict()
	if not _valid_override(data):
		return false
	pending_inputs.append(data)
	return true


func cancel_unsent_redirect(op_id: int) -> bool:
	if pending_inputs.is_empty() or pending_inputs[0].op_id != op_id or not pending_inputs[0].use_slot:
		return false
	pending_inputs.clear()
	return true


func has_outgoing_override(op_id: int, release: bool) -> bool:
	for data in pending_inputs:
		if data.op_id == op_id and data.get("release_ai", false) == release:
			return true
	for frame in _local_frames.values():
		for data in frame.inputs:
			if data.op_id == op_id and data.get("release_ai", false) == release:
				return true
	return false


func ready_for_tick(world: SimWorld, go_codes: Array[StringName]) -> bool:
	if not handshake_verified or not is_peer_connected() or sync_error != "" or verified_peer_plan.is_empty():
		return false
	if finishing():
		return false
	if not _remote_result.is_empty() and world.tick >= _remote_result.tick:
		sync_error = "Different match end ticks. Return to the lobby."
		return false
	# Even an empty frame commits the peer to no commands for that tick.
	# A stalled physics frame must never submit its inputs a second time.
	var target := world.tick + DELAY
	if not _local_frames.has(target):
		var frame := {"kind": "input_frame", "tick": target, "inputs": pending_inputs.duplicate(true), "codes": go_codes.duplicate()}
		for command in frame.inputs:
			command["tick"] = target
		if world.tick % HASH_SYNC_EVERY == 0:
			last_sync_hash = world.state_hash()
			frame["state_hash"] = last_sync_hash
		if not send_packet(frame):
			sync_error = "Unable to send inputs. Return to the lobby."
			return false
		_local_frames[target] = frame
		pending_inputs.clear()
		go_codes.clear()
	# Compare both initial worlds before granting tick one.
	var required := maxi(DELAY, world.tick + 1)
	if not _remote_frames.has(required):
		if _frame_deadline < 0:
			_frame_deadline = Time.get_ticks_msec() + SYNC_TIMEOUT_MSEC
		elif Time.get_ticks_msec() >= _frame_deadline:
			sync_error = "Peer timed out at tick %d. Return to the lobby." % world.tick
		return false
	_frame_deadline = -1
	if _local_frames[required].get("state_hash", "") != _remote_frames[required].get("state_hash", ""):
		sync_error = "Simulation mismatch at tick %d. Return to the lobby." % (required - DELAY)
		return false
	return true


func process_tick(world: SimWorld) -> void:
	var tick := world.tick + 1
	if tick < DELAY or not _local_frames.has(tick) or not _remote_frames.has(tick):
		return
	# Derive faction from host/client order. Co-op shares go-codes.
	var frames := [_local_frames[tick], _remote_frames[tick]]
	if peer.get_unique_id() != MultiplayerPeer.TARGET_PEER_SERVER:
		frames.reverse()
	var pvp := String(local_handshake.get("mode", "")).begins_with("pvp:")
	for side in range(frames.size()):
		var frame: Dictionary = frames[side]
		for code in frame.codes:
			world.schedule_go_code(StringName(code), side if pvp else -1)
		for data in frame.inputs:
			var command := OverrideCommand.from_dict(data)
			command.tick = tick
			world.apply_override(command)
	_local_frames.erase(tick)
	_remote_frames.erase(tick)


func finishing() -> bool:
	return not _local_result.is_empty()


func submit_result(manifest: ReplayManifest) -> void:
	if finishing() or manifest == null or not sync_error.is_empty():
		return
	_local_result = {
		"kind": "match_end",
		"tick": manifest.terminal_tick,
		"state_hash": manifest.final_state_hash,
		"journal_digest": manifest.journal_digest,
	}
	_finish_deadline = Time.get_ticks_msec() + SYNC_TIMEOUT_MSEC
	if not send_packet(_local_result):
		sync_error = "Could not send the match result. Return to the lobby."
		return
	_acknowledge_result()


func _receive_result(packet: Dictionary) -> void:
	if not is_whole(packet.get("tick")) or packet.tick < 1 or not _hex(packet.get("state_hash"), 64) or not _hex(packet.get("journal_digest"), 64):
		sync_error = "Invalid match result. Return to the lobby."
		return
	if packet.kind == "match_end" and _remote_result.is_empty():
		_remote_result = packet
		_acknowledge_result()
	elif packet.kind == "match_ack" and _ack_sent and not result_confirmed and _matches_result(packet):
		result_confirmed = true
	else:
		sync_error = "Unexpected match result. Return to the lobby."


func _matches_result(packet: Dictionary) -> bool:
	return _local_result.tick == packet.tick and _local_result.state_hash == packet.state_hash and _local_result.journal_digest == packet.journal_digest


func _acknowledge_result() -> void:
	if _local_result.is_empty() or _remote_result.is_empty():
		return
	if not _matches_result(_remote_result):
		sync_error = "Match result mismatch. Return to the lobby."
		return
	var ack := _local_result.duplicate()
	ack.kind = "match_ack"
	_ack_sent = send_packet(ack)
	if _ack_sent:
		peer.host.flush()
	else:
		sync_error = "Could not confirm the match result. Return to the lobby."


static func _valid_override(data: Dictionary) -> bool:
	if not is_whole(data.get("op_id")) or not is_whole(data.get("tick")):
		return false
	for field in ["move_dir_x", "move_dir_y", "aim_deg"]:
		var number: Variant = data.get(field)
		if typeof(number) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(number)):
			return false
	if absf(float(data.aim_deg)) > 360.0 or not data.get("use_slot") is bool or not data.get("fire_pressed") is bool:
		return false
	if not data.get("release_ai", false) is bool or not data.get("preserve_plan", false) is bool:
		return false
	if data.get("preserve_plan", false) != data.use_slot:
		return false
	if data.has("target_floor") and (not is_whole(data.target_floor) or int(data.target_floor) < -1 or int(data.target_floor) >= 0 and not data.use_slot):
		return false
	if data.get("release_ai", false):
		return not data.use_slot and not data.fire_pressed and data.move_dir_x == 0 and data.move_dir_y == 0
	if data.use_slot:
		return is_whole(data.move_dir_x) and is_whole(data.move_dir_y) and data.move_dir_x >= 0 and data.move_dir_y >= 0
	return Vector2(data.move_dir_x, data.move_dir_y).length_squared() <= 1.0001


func _receive_frame(frame: Dictionary) -> void:
	if not is_whole(frame.get("tick")) or frame.tick != _remote_next_tick or _remote_frames.size() >= DELAY * 3:
		sync_error = "Invalid input frame. Return to the lobby."
		return
	var tick := int(frame.tick)
	if not frame.get("inputs") is Array or frame.inputs.size() > 1 or not frame.get("codes") is Array or frame.codes.size() > SimConstants.GO_CODES.size():
		sync_error = "Invalid input frame. Return to the lobby."
		return
	var expected_hash := (tick - DELAY) % HASH_SYNC_EVERY == 0
	if expected_hash != frame.has("state_hash") or (expected_hash and not _hex(frame.state_hash, 64)):
		sync_error = "Invalid state checksum. Return to the lobby."
		return
	for data in frame.inputs:
		if not data is Dictionary or not _valid_override(data) or not _remote_ops.has(int(data.op_id)) or data.tick != tick:
			sync_error = "Invalid peer operative. Return to the lobby."
			return
	for code in frame.codes:
		if not code is String or code.length() > 7 or not SimConstants.GO_CODES.has(StringName(code)) or frame.codes.count(code) != 1:
			sync_error = "Invalid peer go-code. Return to the lobby."
			return
	_remote_frames[tick] = frame
	_remote_next_tick += 1


func poll() -> void:
	if not session_active or peer == null:
		return
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		peer.poll()
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		if state != &"DISCONNECTED":
			_on_peer_disconnected(_remote_id)
		return
	while peer.get_available_packet_count() > 0:
		var source := peer.get_packet_peer()
		var data := peer.get_packet()
		if source != _remote_id or data.is_empty() or data.size() > MAX_PACKET_BYTES:
			continue
		var json := JSON.new()
		if json.parse(data.get_string_from_utf8()) != OK or not json.data is Dictionary:
			continue
		var dict: Dictionary = json.data
		if not dict.get("kind") is String:
			continue
		var kind: String = dict.kind
		if kind == "lockstep_handshake" and _local_ops.is_empty():
			verify_remote_handshake(dict)
			received_packets.append(dict)
		elif not handshake_verified or sync_error != "":
			continue
		elif _local_ops.is_empty():
			# Leave any following gameplay packets queued until the board owns
			# the session and has assigned both players' operator IDs.
			if kind in ["match_start", "match_ready", "match_confirm", "match_cancel"]:
				received_packets.append(dict)
				return
		elif kind == "input_frame" and not verified_peer_plan.is_empty():
			_receive_frame(dict)
		elif kind in ["match_end", "match_ack"] and not verified_peer_plan.is_empty():
			_receive_result(dict)
		elif kind == "plan_preview" and _shares_routes() and _remote_commitment.is_empty() and _valid_plan_size(dict.get("plans")):
			peer_preview = dict.plans
		elif kind in ["plan_commit", "plan_reveal"]:
			_receive_plan(dict)
	if sync_error != "":
		return
	if _commit_deadline > 0 and _remote_commitment.is_empty() and Time.get_ticks_msec() >= _commit_deadline:
		sync_error = "Peer planning timed out. Return to the lobby."
	elif _revealed and verified_peer_plan.is_empty() and Time.get_ticks_msec() >= _reveal_deadline:
		sync_error = "Plan exchange timed out. Return to the lobby."
	elif finishing() and not result_confirmed and Time.get_ticks_msec() >= _finish_deadline:
		sync_error = "Match confirmation timed out. Return to the lobby."
