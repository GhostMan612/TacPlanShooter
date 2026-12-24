# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TwoPlayerScreen
extends Control


const MODES: Array[Dictionary] = [
	{
		"key": "pvp",
		"label": "ASYMMETRIC PVP  (BREACH VS DEFEND)",
		"desc": "P1 commands 2 Breachers (Red/Blue) from Insertion. P2 commands 2 Defenders (Green/Gold) inside the structure.",
	},
	{
		"key": "coop",
		"label": "CO-OP ASSAULT  (2-PLAYER BREACH)",
		"desc": "P1 commands Red and Blue. P2 commands Green and Gold. Plan together and use shared go-codes against the defenders.",
	},
	{
		"key": "pvp",
		"submode": "extraction",
		"label": "PVP: EXTRACTION SKIRMISH",
		"desc": "Start at opposite edges. Copy intel at a checkpoint, then take that operative to an amber exit. First extraction wins.",
	},
]


var settings: Dictionary = {}
const PLAN_TIMERS: Array[int] = [60, 90, 120]


var mode_index: int = 0
var map_index: int = 0
var timer_index: int = 1
var equal_rp: bool = true
var timer_button: Button = null
var fair_button: Button = null
var session: LockstepSession = null
var host_ip_input: LineEdit = null
var status_label: Label = null
var mode_button: Button = null
var mode_caption: Label = null
var map_button: Button = null
var lan_launch_button: Button = null
var _lan_role: String = ""
var _match_seed: int = 0
var _host_match_seed: int = 0
var commit_label: Label = null
var _last_handshake_send_msec: int = 0
var _pending_launch: Dictionary = {}
var _launch_deadline := 0
var _map_error := ""
var _launch_controls: Array[Button] = []
var _cached_map_json: String = ""
var _cached_map_seed: int = -1


# PR-C (M9): one random seed per match, picked once per lobby visit and
# shared by every config the lobby emits — the match_start packet, the
# host/client cfgs, and the procedural map. Picking it per call would let
# the packet and the cfg disagree.
func _ensure_match_seed() -> int:
	if _match_seed <= 0:
		_match_seed = DeterministicRng.random_seed()
	return _match_seed


static func detect_lan_ip() -> String:
	for addr in IP.get_local_addresses():
		var s := String(addr)
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
	return "127.0.0.1"


func selected_mode_key() -> String:
	return String(MODES[mode_index]["key"])


func available_map_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in CampaignScreen.MISSION_PATHS:
		var info := CampaignScreen.describe(p)
		out.append({
			"kind": "builtin",
			"path": p,
			"label": "%s  %s  (%dF)" % [String(info["code"]), String(info["title"]).to_upper(), int(info["floors"])],
		})
	for cp in CustomMapIo.list_custom_maps():
		var file_name := String(cp).get_file().get_basename().replace("_", " ").to_upper()
		out.append({
			"kind": "custom",
			"path": cp,
			"label": "CUSTOM  %s" % file_name,
		})
	out.append({
		"kind": "procedural",
		"path": "",
		"label": "PROCEDURAL SKIRMISH (SEED %d)" % _ensure_match_seed(),
	})
	return out


func selected_map_entry() -> Dictionary:
	var entries := available_map_entries()
	if entries.is_empty():
		return {"kind": "builtin", "path": CampaignScreen.MISSION_PATHS[0], "label": "OP-01"}
	return entries[map_index % entries.size()]


func selected_map_path() -> String:
	var entry := selected_map_entry()
	var p := String(entry.get("path", ""))
	if not p.is_empty():
		return p
	return CampaignScreen.MISSION_PATHS[0]


func _selected_map_json() -> String:
	if String(selected_map_entry().get("kind", "")) != "procedural":
		return ""
	var seed := _ensure_match_seed()
	if _cached_map_json == "" or _cached_map_seed != seed:
		var gen := ProceduralMapGenerator.generate(seed, 20, 14, 5)
		_cached_map_json = JSON.stringify(gen.to_dict())
		_cached_map_seed = seed
	return _cached_map_json


func _match_mission_sha256() -> String:
	var entry := selected_map_entry()
	if String(entry.get("kind", "")) == "procedural":
		return _selected_map_json().sha256_text()
	var path := String(entry.get("path", ""))
	if path != "" and FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path).sha256_text()
	return path.sha256_text()


func _match_constants_sha256() -> String:
	return TacticalConstants.new().canonical_sha256()


func _match_rng_state() -> Dictionary:
	return DeterministicRng.from_seed(_ensure_match_seed()).to_state()


func _match_mode_id() -> String:
	return selected_mode_key() + ":" + String(MODES[mode_index].get("submode", ""))


func _send_lobby_handshake() -> void:
	if session == null or not session.session_active or not session.is_peer_connected():
		return
	if _lan_role == "client" and _host_match_seed == 0:
		return
	session.send_handshake(_match_mission_sha256(), _match_constants_sha256(), _match_rng_state(), _match_seed, _match_mode_id(), _match_config())
	_last_handshake_send_msec = Time.get_ticks_msec()
	_refresh_commit_label()


func _accept_host_seed(packet: Dictionary) -> void:
	if not LockstepSession.is_whole(packet.get("protocol_version")) or packet.protocol_version != LockstepSession.PROTOCOL_VERSION or not LockstepSession.is_whole(packet.get("match_seed")):
		return
	var seed_value := int(packet.get("match_seed", 0))
	if seed_value < 1 or seed_value > 2147483647:
		return
	var rules: Variant = packet.get("rules")
	if not rules is Dictionary or not rules.get("equal_rp") is bool or not LockstepSession.is_whole(rules.get("plan_timer")):
		return
	var timer := PLAN_TIMERS.find(int(rules.plan_timer))
	if timer < 0:
		return
	timer_index = timer
	equal_rp = rules.equal_rp
	_host_match_seed = seed_value
	_match_seed = seed_value
	_refresh_labels()
	_send_lobby_handshake()


func _refresh_commit_label() -> void:
	var host_controls_rules := _lan_role == "client" and session != null and session.is_peer_connected()
	if timer_button != null:
		timer_button.disabled = host_controls_rules or not _pending_launch.is_empty()
	if fair_button != null:
		fair_button.disabled = host_controls_rules or not _pending_launch.is_empty()
	if lan_launch_button != null:
		lan_launch_button.disabled = _lan_role != "host" or session == null or not session.handshake_verified or not _pending_launch.is_empty() or _map_error != ""
	if commit_label == null:
		return
	if _map_error != "":
		commit_label.text = _map_error
	elif session == null or not session.session_active:
		commit_label.text = "COMMIT-REVEAL: WAITING FOR PEER — host or join a LAN session."
	elif session.state == &"DISCONNECTED":
		commit_label.text = "LAN disconnected. Rejoin the host or start a new session."
	elif not _pending_launch.is_empty():
		commit_label.text = "Waiting for the other device to confirm launch."
	elif session.handshake_verified:
		commit_label.text = "COMMIT-REVEAL: VERIFIED — " + ("Host can launch." if _lan_role == "host" else "Waiting for host launch.")
	elif session.handshake_error == "protocol_version_mismatch":
		commit_label.text = "LAN VERSION MISMATCH — use the same game version on both devices."
	elif session.handshake_error != "" and session.handshake_error != "local_handshake_missing":
		commit_label.text = "COMMIT-REVEAL: HASH MISMATCH — %s. Check both sides picked the same map and mode." % session.handshake_error
	elif not session.local_handshake.is_empty():
		var short := String(session.local_handshake.get("mission_sha256", ""))
		commit_label.text = "Checking map [%s], mode and seed with the other player." % short.substr(0, 10)
	else:
		commit_label.text = "COMMIT-REVEAL: WAITING FOR PEER — connected, exchanging hashes..."


func _prepare_selected_map_param() -> String:
	var entry := selected_map_entry()
	if String(entry.get("kind", "")) == "procedural":
		var j := _selected_map_json()
		ScreenRouter.set_param("map_json", j)
		return j
	ScreenRouter.clear_param("map_json")
	return ""


func _ready() -> void:
	var tm := ThemeManager.apply_saved()
	settings = ThemeManager.load_settings()
	var pal := tm.palette()
	session = LockstepSession.new()
	add_child(session)
	var col := UiKit.build_screen(self, pal)
	col.add_child(UiKit.button("< BACK", _go_back, settings))
	col.add_child(UiKit.heading("2-PLAYER OPS", pal, 60))
	col.add_child(UiKit.caption("Share routes in co-op, or lock plans privately in PvP. The LAN host sets the timer and equipment rules.", pal))
	col.add_child(UiKit.heading("MATCH CONFIG", pal, 36))
	mode_button = UiKit.button("", _cycle_mode, settings)
	mode_button.name = "ModeButton"
	mode_button.add_theme_font_size_override("font_size", 24)
	mode_button.clip_text = true
	col.add_child(mode_button)
	mode_caption = UiKit.caption("", pal)
	col.add_child(mode_caption)
	map_button = UiKit.button("", _cycle_map, settings)
	map_button.name = "MapButton"
	map_button.add_theme_font_size_override("font_size", 24)
	map_button.clip_text = true
	col.add_child(map_button)
	timer_button = UiKit.button("", _cycle_timer, settings)
	timer_button.name = "TimerButton"
	timer_button.add_theme_font_size_override("font_size", 24)
	col.add_child(timer_button)
	fair_button = UiKit.button("", _toggle_fair_play, settings)
	fair_button.name = "FairPlayButton"
	fair_button.add_theme_font_size_override("font_size", 24)
	col.add_child(fair_button)
	col.add_child(UiKit.heading("PASS & PLAY  (1 PHONE)", pal, 36))
	col.add_child(UiKit.caption("P1 plans first. In PvP the routes hide at handoff. During execution, tap TO P1 or TO P2 to switch squads.", pal))
	var pass_btn := UiKit.button("START PASS & PLAY MATCH", start_pass_and_play, settings)
	pass_btn.name = "StartPassPlayButton"
	col.add_child(pass_btn)
	col.add_child(UiKit.heading("LAN WI-FI LOCKSTEP  (UDP 7600)", pal, 36))
	col.add_child(UiKit.caption("Device LAN IP: %s  ·  Port %d" % [detect_lan_ip(), LockstepSession.PORT], pal, false))
	host_ip_input = LineEdit.new()
	host_ip_input.name = "HostIpInput"
	host_ip_input.text = detect_lan_ip()
	host_ip_input.placeholder_text = "Host IPv4 (e.g. 192.168.1.10)"
	host_ip_input.custom_minimum_size = Vector2(0, 64)
	host_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(host_ip_input)
	var lan_row := HBoxContainer.new()
	lan_row.add_theme_constant_override("separation", 10)
	var host_btn := UiKit.button("HOST LAN", start_lan_host, settings)
	host_btn.name = "HostLanButton"
	host_btn.add_theme_font_size_override("font_size", 24)
	lan_row.add_child(host_btn)
	var join_btn := UiKit.button("JOIN HOST", join_lan_host, settings)
	join_btn.name = "JoinLanButton"
	join_btn.add_theme_font_size_override("font_size", 24)
	lan_row.add_child(join_btn)
	_launch_controls = [mode_button, map_button, timer_button, fair_button, pass_btn, host_btn, join_btn]
	col.add_child(lan_row)
	lan_launch_button = UiKit.button("LAUNCH LAN BOARD", launch_lan_match, settings)
	lan_launch_button.name = "LaunchLanButton"
	lan_launch_button.visible = false
	col.add_child(lan_launch_button)
	status_label = UiKit.caption("Ready. Choose Pass & Play or open a LAN UDP 7600 session.", pal, false)
	status_label.name = "LobbyStatus"
	col.add_child(status_label)
	commit_label = UiKit.caption("COMMIT-REVEAL: WAITING FOR PEER — host or join a LAN session.", pal, false)
	commit_label.name = "CommitRevealStatus"
	col.add_child(commit_label)
	_refresh_labels()
	print("[TacPlan] screen=two_player modes=%d" % MODES.size())


func _process(_delta: float) -> void:
	if not is_inside_tree() or session == null or not session.session_active:
		return
	session.poll()
	if status_label != null:
		if session.state != &"HOSTING":
			status_label.text = "LAN STATE: " + session.state_text()
	if not _pending_launch.is_empty() and (not session.handshake_verified or Time.get_ticks_msec() >= _launch_deadline):
		if _lan_role == "host" and session.is_peer_connected():
			session.send_packet({"kind": "match_cancel", "launch_id": _pending_launch.launch_id})
		_set_pending_launch({})
		if session.handshake_verified:
			session.close_session()
			status_label.text = "Launch timed out. Reconnect both devices."
			return
	while not session.received_packets.is_empty():
		var pkt: Dictionary = session.received_packets.pop_front()
		if _lan_role == "host" and pkt.kind == "match_ready" and not _pending_launch.is_empty():
			if pkt.get("launch_id") is String and pkt.launch_id == _pending_launch.launch_id and _can_start_match(_pending_launch):
				if not MultiplayerSetup.valid_team(pkt.get("team"), selected_mode_key(), equal_rp):
					session.close_session()
					_set_pending_launch({})
					status_label.text = "Invalid guest equipment. Reconnect both devices."
					return
				if session.send_packet({"kind": "match_confirm", "launch_id": pkt.launch_id}):
					_enter_lan_board([_pending_launch.team, pkt.team])
				return
		elif _lan_role == "client" and pkt.kind == "lockstep_handshake":
			_accept_host_seed(pkt)
		elif _lan_role == "client" and pkt.kind == "match_start" and _pending_launch.is_empty():
			if _can_start_match(pkt) and pkt.get("launch_id") is String and not pkt.launch_id.is_empty():
				var team := _local_team()
				if session.send_packet({"kind": "match_ready", "launch_id": pkt.launch_id, "team": team}):
					# A configuration change may have crossed the launch request.
					# Wait for the host to accept this exact ready message.
					pkt["guest_team"] = team
					_set_pending_launch(pkt)
					return
			_send_lobby_handshake()
		elif _lan_role == "client" and not _pending_launch.is_empty() and pkt.get("launch_id") is String and pkt.launch_id == _pending_launch.launch_id:
			if pkt.kind == "match_cancel":
				_set_pending_launch({})
			elif pkt.kind == "match_confirm" and _can_start_match(_pending_launch):
				_enter_lan_board([_pending_launch.team, _pending_launch.guest_team])
				return
	if _lan_role == "host" and session.is_peer_connected() and not session.handshake_verified:
		if session.local_handshake.is_empty() or Time.get_ticks_msec() - _last_handshake_send_msec > 2000:
			_send_lobby_handshake()
	_refresh_commit_label()


func _cycle_mode() -> void:
	if not _pending_launch.is_empty():
		return
	mode_index = (mode_index + 1) % MODES.size()
	_refresh_labels()
	_send_lobby_handshake()


func _cycle_map() -> void:
	if not _pending_launch.is_empty():
		return
	var entries := available_map_entries()
	if entries.is_empty():
		map_index = 0
	else:
		map_index = (map_index + 1) % entries.size()
	_refresh_labels()
	_send_lobby_handshake()


func _cycle_timer() -> void:
	if timer_button.disabled:
		return
	timer_index = (timer_index + 1) % PLAN_TIMERS.size()
	_refresh_labels()
	_send_lobby_handshake()


func _toggle_fair_play() -> void:
	if fair_button.disabled:
		return
	equal_rp = not equal_rp
	_refresh_labels()
	_send_lobby_handshake()


func selected_plan_timer() -> int:
	return PLAN_TIMERS[clampi(timer_index, 0, PLAN_TIMERS.size() - 1)]


func _refresh_labels() -> void:
	_map_error = ""
	var m: Dictionary = MODES[mode_index]
	if mode_button != null:
		mode_button.text = "MODE: " + String(m["label"])
	if mode_caption != null:
		mode_caption.text = String(m["desc"])
		mode_caption.text += " Both sides use matching kits (3 of 12 points each)." if equal_rp else " Open roster uses your first available units, training and equipped kit."
	if map_button != null:
		var entry := selected_map_entry()
		map_button.text = "MAP: " + String(entry.get("label", "OP-01"))
	if timer_button != null:
		timer_button.visible = selected_mode_key() == "pvp"
		timer_button.text = "BLIND PLAN TIMER: %ds" % selected_plan_timer()
	if fair_button != null:
		fair_button.text = "EQUAL RP BUDGET: ON" if equal_rp else "OPEN ROSTER · EQUAL RP OFF"
	_refresh_commit_label()


func _match_config() -> Dictionary:
	var m: Dictionary = MODES[mode_index]
	return {
		"plan_timer": selected_plan_timer(),
		"equal_rp": equal_rp,
		"submode": String(m.get("submode", "")),
	}


func _local_team(offset: int = 0) -> Array[Dictionary]:
	var profiles: Array = [] if equal_rp else ProgressionSave.load_from_disk().profiles
	return MultiplayerSetup.team(selected_mode_key(), profiles, offset)


func _map_supported() -> bool:
	var json := _selected_map_json()
	if json.is_empty() and FileAccess.file_exists(selected_map_path()):
		json = FileAccess.get_file_as_string(selected_map_path())
	var map := MapLoader.load_from_string(json) if not json.is_empty() else null
	_map_error = MultiplayerSetup.map_problem(map, selected_mode_key(), _match_config().submode == "extraction")
	_refresh_commit_label()
	return _map_error == ""


func start_pass_and_play() -> void:
	if not _pending_launch.is_empty() or not _map_supported():
		return
	if session != null:
		session.close_session()
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.clear_param("mission_difficulty")
	_prepare_selected_map_param()
	ScreenRouter.set_param("map_path", selected_map_path())
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.TWO_PLAYER))
	var cfg := _match_config()
	cfg["transport"] = "pass_play"
	cfg["mode"] = selected_mode_key()
	cfg["seed"] = _ensure_match_seed()
	cfg["teams"] = [_local_team(), _local_team(MultiplayerSetup.team_size(selected_mode_key()))]
	ScreenRouter.set_param("two_player_config", cfg)
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


func start_lan_host() -> void:
	if session == null:
		return
	_set_pending_launch({})
	var err: int = session.host_on_port(0, LockstepSession.PORT)
	if err == OK:
		_lan_role = "host"
		if lan_launch_button != null:
			lan_launch_button.visible = true
			lan_launch_button.disabled = true
		if status_label != null:
			status_label.text = "Hosting UDP %d on %s. Waiting for P2." % [LockstepSession.PORT, detect_lan_ip()]
	else:
		if status_label != null:
			status_label.text = "UDP port %d busy (code %d). Use Pass & Play or retry." % [LockstepSession.PORT, err]


func join_lan_host() -> void:
	if session == null:
		return
	_set_pending_launch({})
	var addr := host_ip_input.text.strip_edges() if host_ip_input != null else "127.0.0.1"
	if addr == "":
		addr = "127.0.0.1"
	var err: int = session.connect_on_port(addr, LockstepSession.PORT)
	if err == OK:
		_lan_role = "client"
		_host_match_seed = 0
		if lan_launch_button != null:
			lan_launch_button.visible = false
		if status_label != null:
			status_label.text = "Connecting to %s:%d... waiting for host launch." % [addr, LockstepSession.PORT]
	else:
		if status_label != null:
			status_label.text = "Could not open client socket to %s (code %d)." % [addr, err]


func launch_lan_match() -> void:
	if _lan_role != "host" or session == null or not _pending_launch.is_empty():
		return
	var packet := session.local_handshake.duplicate(true)
	packet["kind"] = "match_start"
	packet["launch_id"] = str(Time.get_ticks_usec())
	packet["team"] = _local_team()
	if not _can_start_match(packet):
		_send_lobby_handshake()
		return
	if session.send_packet(packet):
		_set_pending_launch(packet)


func _set_pending_launch(packet: Dictionary) -> void:
	_pending_launch = packet
	_launch_deadline = Time.get_ticks_msec() + LockstepSession.SYNC_TIMEOUT_MSEC
	for button in _launch_controls:
		if button != null:
			button.disabled = not packet.is_empty()
	_refresh_commit_label()


func _can_start_match(packet: Dictionary) -> bool:
	if session == null or not session.is_peer_connected() or not session.handshake_verified:
		return false
	if not LockstepSession.is_whole(packet.get("protocol_version")) or packet.protocol_version != LockstepSession.PROTOCOL_VERSION:
		return false
	if not MultiplayerSetup.valid_team(packet.get("team"), selected_mode_key(), equal_rp):
		return false
	var current := session.build_handshake(_match_mission_sha256(), _match_constants_sha256(), _match_rng_state(), _match_seed, _match_mode_id(), _match_config())
	return TacticalPlanSchema.verify_lockstep_match(current, packet).ok and TacticalPlanSchema.verify_lockstep_match(current, session.remote_handshake).ok and _map_supported()


func _enter_lan_board(teams: Array) -> void:
	# Keep the verified, ordered connection alive during the scene change.
	# Closing here could drop match_start and leave the client in the lobby.
	session.reparent(get_tree().root)
	ScreenRouter.set_param("lan_session", session)
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.clear_param("mission_difficulty")
	_prepare_selected_map_param()
	ScreenRouter.set_param("map_path", selected_map_path())
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.TWO_PLAYER))
	var cfg := _match_config()
	cfg["transport"] = "lan"
	cfg["role"] = _lan_role
	cfg["mode"] = selected_mode_key()
	cfg["seed"] = _match_seed
	cfg["teams"] = teams
	ScreenRouter.set_param("two_player_config", cfg)
	if not ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION):
		ScreenRouter.clear_param("lan_session")
		ScreenRouter.clear_param("two_player_config")
		session.reparent(self)
		session.close_session()
		_set_pending_launch({})
		status_label.text = "Could not open the planning board."


func _go_back() -> void:
	if session != null:
		session.close_session()
	ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if UiKit.is_back_event(event):
		_go_back()
