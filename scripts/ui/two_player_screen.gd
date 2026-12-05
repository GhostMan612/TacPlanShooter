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
		"desc": "P1 commands Red 1 and P2 commands Blue 1 in a joint assault against GOAP CPU Defenders.",
	},
	{
		"key": "pvp",
		"submode": "extraction",
		"label": "PVP: EXTRACTION SKIRMISH",
		"desc": "Blind-planning extraction contest. Both sides race to secure the objective and reach extraction with equal RP budgets.",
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


func _send_lobby_handshake() -> void:
	if session == null or not session.session_active or not session.is_peer_connected():
		return
	session.send_handshake(_match_mission_sha256(), _match_constants_sha256(), _match_rng_state())
	_last_handshake_send_msec = Time.get_ticks_msec()
	_refresh_commit_label()


func _on_peer_connected(_peer_id: int) -> void:
	_send_lobby_handshake()


func _refresh_commit_label() -> void:
	if commit_label == null:
		return
	if session == null or not session.session_active:
		commit_label.text = "COMMIT-REVEAL: WAITING FOR PEER — host or join a LAN session."
	elif session.handshake_verified:
		commit_label.text = "COMMIT-REVEAL: HASH VERIFIED — mission, constants and seed match. DEPLOY ready."
	elif session.handshake_error != "" and session.handshake_error != "local_handshake_missing":
		commit_label.text = "COMMIT-REVEAL: HASH MISMATCH — %s. Check both sides picked the same map and mode." % session.handshake_error
	elif not session.local_handshake.is_empty():
		var short := String(session.local_handshake.get("mission_sha256", ""))
		commit_label.text = "COMMIT-REVEAL: PLANS LOCKED [%s] — waiting for peer hash..." % short.substr(0, 10)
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
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_send_lobby_handshake)
	var col := UiKit.build_screen(self, pal)
	col.add_child(UiKit.button("< BACK", _go_back, settings))
	col.add_child(UiKit.heading("2-PLAYER OPS", pal, 60))
	col.add_child(UiKit.caption("Blind SHA-256 Commit-Reveal planning + 60 Hz deterministic execution.", pal))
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
	col.add_child(UiKit.caption("P1 plans and locks a salted SHA-256 commitment. Routes hide automatically before handing the phone to P2.", pal))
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
	if not is_inside_tree():
		return
	if status_label != null and session != null:
		status_label.text = "LAN STATE: " + session.state_text()
	_refresh_commit_label()
	if session == null or not session.session_active:
		return
	if multiplayer == null or multiplayer.multiplayer_peer != session.peer:
		return
	session.poll()
	while not session.received_packets.is_empty():
		var pkt: Dictionary = session.received_packets.pop_front()
		if String(pkt.get("kind", "")) == "match_start":
			var m_path := String(pkt.get("map_path", selected_map_path()))
			var m_json := String(pkt.get("map_json", ""))
			var m_mode := String(pkt.get("mode", selected_mode_key()))
			# Pre-PR hosts always sent 2026; keep it as the fallback for
			# their packets. Current hosts send the match seed.
			var m_seed := int(pkt.get("seed", 2026))
			_host_match_seed = m_seed
			var target_ip := host_ip_input.text.strip_edges() if host_ip_input != null else "127.0.0.1"
			session.close_session()
			ScreenRouter.clear_param("mission_loadout")
			if not m_json.is_empty():
				ScreenRouter.set_param("map_json", m_json)
			else:
				ScreenRouter.clear_param("map_json")
			ScreenRouter.set_param("map_path", m_path)
			ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.TWO_PLAYER))
			var cfg := _match_config()
			cfg["transport"] = "lan"
			cfg["role"] = "client"
			cfg["host_ip"] = target_ip
			cfg["mode"] = m_mode
			cfg["seed"] = m_seed
			cfg["plan_timer"] = int(pkt.get("plan_timer", selected_plan_timer()))
			cfg["equal_rp"] = bool(pkt.get("equal_rp", equal_rp))
			cfg["mission_sha256"] = String(pkt.get("mission_sha256", ""))
			ScreenRouter.set_param("two_player_config", cfg)
			ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)
			return
	if session != null and session.session_active and session.is_peer_connected() and not session.handshake_verified:
		if session.local_handshake.is_empty():
			_send_lobby_handshake()
		elif Time.get_ticks_msec() - _last_handshake_send_msec > 2000:
			_send_lobby_handshake()


func _cycle_mode() -> void:
	mode_index = (mode_index + 1) % MODES.size()
	_refresh_labels()


func _cycle_map() -> void:
	var entries := available_map_entries()
	if entries.is_empty():
		map_index = 0
	else:
		map_index = (map_index + 1) % entries.size()
	_refresh_labels()


func _cycle_timer() -> void:
	timer_index = (timer_index + 1) % PLAN_TIMERS.size()
	_refresh_labels()


func _toggle_fair_play() -> void:
	equal_rp = not equal_rp
	_refresh_labels()


func selected_plan_timer() -> int:
	return PLAN_TIMERS[clampi(timer_index, 0, PLAN_TIMERS.size() - 1)]


func _refresh_labels() -> void:
	var m: Dictionary = MODES[mode_index]
	if mode_button != null:
		mode_button.text = "MODE: " + String(m["label"])
	if mode_caption != null:
		mode_caption.text = String(m["desc"])
	if map_button != null:
		var entry := selected_map_entry()
		map_button.text = "MAP: " + String(entry.get("label", "OP-01"))
	if timer_button != null:
		timer_button.text = "BLIND PLAN TIMER: %ds" % selected_plan_timer()
	if fair_button != null:
		fair_button.text = "EQUAL RP BUDGET: %s" % ("ON" if equal_rp else "OFF")


func _match_config() -> Dictionary:
	var m: Dictionary = MODES[mode_index]
	return {
		"plan_timer": selected_plan_timer(),
		"equal_rp": equal_rp,
		"submode": String(m.get("submode", "")),
	}


func start_pass_and_play() -> void:
	if session != null:
		session.close_session()
	ScreenRouter.clear_param("mission_loadout")
	_prepare_selected_map_param()
	ScreenRouter.set_param("map_path", selected_map_path())
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.TWO_PLAYER))
	var cfg := _match_config()
	cfg["transport"] = "pass_play"
	cfg["mode"] = selected_mode_key()
	cfg["seed"] = _ensure_match_seed()
	ScreenRouter.set_param("two_player_config", cfg)
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


func start_lan_host() -> void:
	if session == null:
		return
	var err: int = session.host_on_port(0, LockstepSession.PORT)
	if err == OK:
		_lan_role = "host"
		if lan_launch_button != null:
			lan_launch_button.visible = true
		if status_label != null:
			status_label.text = "Hosting UDP %d on %s. Have P2 join or tap LAUNCH LAN BOARD." % [LockstepSession.PORT, detect_lan_ip()]
	else:
		if status_label != null:
			status_label.text = "UDP port %d busy (code %d). Use Pass & Play or retry." % [LockstepSession.PORT, err]


func join_lan_host() -> void:
	if session == null:
		return
	var addr := host_ip_input.text.strip_edges() if host_ip_input != null else "127.0.0.1"
	if addr == "":
		addr = "127.0.0.1"
	var err: int = session.connect_on_port(addr, LockstepSession.PORT)
	if err == OK:
		_lan_role = "client"
		if lan_launch_button != null:
			lan_launch_button.visible = true
		if status_label != null:
			status_label.text = "Connecting to %s:%d... waiting for host launch." % [addr, LockstepSession.PORT]
	else:
		if status_label != null:
			status_label.text = "Could not open client socket to %s (code %d)." % [addr, err]


func launch_lan_match() -> void:
	var role := _lan_role if _lan_role != "" else "host"
	var addr := host_ip_input.text.strip_edges() if host_ip_input != null else "127.0.0.1"
	var inline_json := _prepare_selected_map_param()
	if session != null:
		if role == "host":
			session.send_packet({
				"kind": "match_start",
				"map_path": selected_map_path(),
				"map_json": inline_json,
				"mode": selected_mode_key(),
				"seed": _ensure_match_seed(),
				"mission_sha256": _match_mission_sha256(),
				"plan_timer": selected_plan_timer(),
				"equal_rp": equal_rp,
			})
		session.close_session()
	ScreenRouter.clear_param("mission_loadout")
	ScreenRouter.set_param("map_path", selected_map_path())
	ScreenRouter.set_param("return_stage", int(ScreenRouter.Stage.TWO_PLAYER))
	var cfg := _match_config()
	cfg["transport"] = "lan"
	cfg["role"] = role
	cfg["host_ip"] = addr
	cfg["mode"] = selected_mode_key()
	# PR-C (M9): a client that already received the host's match_start
	# uses the host's seed, not its own — otherwise the two sides would
	# run different dice. (The _process handler normally launches the
	# client on receipt; this covers a LAUNCH tap racing the packet.)
	cfg["seed"] = _host_match_seed if role == "client" and _host_match_seed > 0 else _ensure_match_seed()
	cfg["mission_sha256"] = _match_mission_sha256()
	ScreenRouter.set_param("two_player_config", cfg)
	ScreenRouter.goto_stage(ScreenRouter.Stage.IN_MISSION)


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
