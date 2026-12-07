# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends Node


const DUCK_SECONDS: float = 3.0
const RANDOM_PITCH: float = 1.12
const ADAPTIVE_BGM_SCRIPT := preload("res://scripts/audio/adaptive_bgm.gd")
const BUS_GRAPH_SCRIPT := preload("res://scripts/audio/bus_graph.gd")
const HEARTBEAT_INTERVAL_SEC: float = 1.2
const SFX_POOL_SLOTS: int = 3
var _duck_until: int = -1
var _duck_factor: float = 1.0
var _ambient_bus_idx: int = -1
var _heartbeat_hp_peak: float = 1.0
var _heartbeat_time_left: float = 0.0
var _heartbeat_pulse_cd: float = 0.0
var _rng := RandomNumberGenerator.new()
var _randomizers: Dictionary = {}
var bgm: Node = null
var _sfx_pool: Dictionary = {}
var _sfx_cursor: Dictionary = {}
var _budget := VoiceBudgetRouter.new()
var _pitch_step: int = 0


func _ready() -> void:
	_rng.seed = 9001
	_setup_buses()
	bgm = ADAPTIVE_BGM_SCRIPT.new()
	bgm.name = "AdaptiveBgm"
	add_child(bgm)
	var eb := get_node_or_null("/root/EventBus")
	if eb != null:
		eb.operative_damaged.connect(_on_operative_damaged)
		eb.breach_detonated.connect(_on_breach)
		eb.go_code_issued.connect(_on_go_code)
		eb.go_code_released.connect(_on_go_code_released)


func _setup_buses() -> void:
	BUS_GRAPH_SCRIPT.ensure_buses()
	_ambient_bus_idx = AudioServer.get_bus_index(&"Ambient")
	if _ambient_bus_idx >= 0 and AudioServer.get_bus_effect_count(_ambient_bus_idx) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 18000.0
		AudioServer.add_bus_effect(_ambient_bus_idx, lp)


func _on_go_code(_code: StringName) -> void:
	_play_squelch(&"ui_squelch")


func _on_go_code_released(_code: StringName, _squads: Array, _message: String) -> void:
	_play_path("res://assets/audio/sfx_gocode_chime.wav", &"RadioComms")
	_play_squelch(&"ui_squelch")


func play_blip(sound_name: StringName = &"") -> void:
	var key := String(sound_name)
	if key == "" or not ResourceLoader.exists("res://assets/audio/" + key + ".wav"):
		# PF-J: blip_02..04 were byte-identical to blip_01 (the
		# placeholder generator's -gen block reads MakeWav's sample
		# counter, not the loop index, so the per-variant pitch never
		# varied) and are deduped to this canonical copy. The random
		# pick was meaningless; pitch variation comes from the
		# AudioStreamRandomizer in _play_path.
		key = "sfx_ui_blip_01"
	# PR-K (m1): UI clicks route to the named UI bus.
	_play_path("res://assets/audio/" + key + ".wav", &"UI")


func _on_breach(_pos: Vector2) -> void:
	_duck_ambient(0.251)
	# PR-K (m1): breach routes to the named SFX bus.
	_play_path("res://assets/audio/sfx_breach_c4.wav", &"SFX")
	_play_squelch(&"ui_squelch_strong")


func play_gun(loud: bool) -> void:
	# PR-K (m1): gunfire routes to the named SFX bus.
	_play_path("res://assets/audio/sfx_gun_loud.wav" if loud else "res://assets/audio/sfx_gun_suppressed.wav", &"SFX")


func play_flashbang() -> void:
	# S11+S12: flashbang detonation. Wired from PlanningRoot
	# _emit_audio_events on the sim's entity_effect/FLASHBANG journal
	# entry — the same pattern as play_gun on "shot". Routes to the named
	# SFX bus, through the Randomizer in _play_path.
	_play_path("res://assets/audio/sfx_flashbang.wav", &"SFX")


func _duck_ambient(factor: float) -> void:
	_duck_factor = clampf(factor, 0.05, 1.0)
	_duck_until = Time.get_ticks_msec() + int(DUCK_SECONDS * 1000.0)
	if _ambient_bus_idx >= 0:
		AudioServer.set_bus_volume_db(_ambient_bus_idx, linear_to_db(_duck_factor))


func _unduck() -> void:
	_duck_factor = 1.0
	_duck_until = -1
	if _ambient_bus_idx >= 0:
		AudioServer.set_bus_volume_db(_ambient_bus_idx, 0.0)


func _on_operative_damaged(_op_id: int, remaining_hp: int) -> void:
	var h: float = clampf(float(remaining_hp) / 100.0, 0.0, 1.0)
	if h > 0.0 and h < _heartbeat_hp_peak:
		_heartbeat_hp_peak = h
		_heartbeat_time_left = 12.0
		_heartbeat_pulse_cd = 0.0
		_play_squelch(&"ui_heartbeat")


func _physics_process(delta: float) -> void:
	if _duck_until >= 0 and Time.get_ticks_msec() >= _duck_until:
		_unduck()
	if _heartbeat_time_left > 0.0:
		_heartbeat_time_left = maxf(0.0, _heartbeat_time_left - delta)
		_heartbeat_pulse_cd -= delta
		if _heartbeat_pulse_cd <= 0.0:
			_heartbeat_pulse_cd = HEARTBEAT_INTERVAL_SEC
			_play_squelch(&"ui_heartbeat")
		if _heartbeat_time_left <= 0.0:
			_heartbeat_hp_peak = 1.0
	if _ambient_bus_idx >= 0:
		var lp: AudioEffectLowPassFilter = null
		var nfx := AudioServer.get_bus_effect_count(_ambient_bus_idx)
		for i in range(nfx):
			var e := AudioServer.get_bus_effect(_ambient_bus_idx, i)
			if e is AudioEffectLowPassFilter:
				lp = e as AudioEffectLowPassFilter
				break
		if lp != null:
			lp.cutoff_hz = 18000.0 if _heartbeat_time_left <= 0.0 else 850.0


func _play_squelch(kind: StringName) -> void:
	var path := ""
	if kind == &"ui_squelch":
		# PF-J: squelch_02..08 were byte-identical to squelch_01 (same
		# generator quirk as the blips — see play_blip) and are deduped
		# to this canonical copy.
		path = "res://assets/audio/sfx_ui_squelch_01.wav"
	elif kind == &"ui_squelch_strong":
		path = "res://assets/audio/sfx_ui_squelch_strong.wav"
	elif kind == &"ui_heartbeat":
		path = "res://assets/audio/sfx_ui_heartbeat.wav"
	else:
		path = "res://assets/audio/" + String(kind) + ".wav"
	var bus := &"StressHeartbeat" if kind == &"ui_heartbeat" else &"RadioComms"
	_play_path(path, bus)


# PR-K (m1): every one-shot SFX/UI sample plays through an
# AudioStreamRandomizer (handbook Pack 2 §2.6, random_pitch = 1.12), so a
# repeated gunshot / blip / squelch never sounds identical twice. One
# stream per Randomizer (no new samples invented); the Randomizer owns
# pitch variation, so _play_path leaves pitch_scale at 1.0. Randomness
# here is presentation-only: it uses Godot's own audio randomizer, never
# the sim RNG (PR-C), and never mutates game state.
func _randomized_stream(path: String) -> AudioStream:
	if _randomizers.has(path):
		return _randomizers[path]
	var base := ResourceLoader.load(path, "AudioStream") as AudioStream
	if base == null:
		return null
	var rz := AudioStreamRandomizer.new()
	rz.random_pitch = RANDOM_PITCH
	rz.random_volume_offset_db = 0.0
	rz.add_stream(-1, base)
	_randomizers[path] = rz
	return rz


func _play_path(path: String, bus_name: StringName, essential: bool = true) -> void:
	if not is_inside_tree() or not ResourceLoader.exists(path):
		return
	if not _budget.request_voice(Time.get_ticks_msec(), 300, essential):
		return
	var stream := _randomized_stream(path)
	if stream == null:
		return
	if not _sfx_pool.has(bus_name):
		var arr: Array[AudioStreamPlayer] = []
		for i in range(SFX_POOL_SLOTS):
			var p := AudioStreamPlayer.new()
			p.bus = String(bus_name)
			add_child(p)
			arr.append(p)
		_sfx_pool[bus_name] = arr
		_sfx_cursor[bus_name] = 0
	var pool: Array[AudioStreamPlayer] = _sfx_pool[bus_name]
	var idx: int = _budget.next_variant_index(bus_name, SFX_POOL_SLOTS, _pitch_step) - 1
	var pl := pool[posmod(idx, SFX_POOL_SLOTS)]
	_sfx_cursor[bus_name] = int(_sfx_cursor[bus_name]) + 1
	_pitch_step += 1
	# PR-K (m1): pitch variation lives in the AudioStreamRandomizer now;
	# the player itself stays at unity so the two never stack. (The old
	# RadioComms ±4% pitch table, VoiceBudgetRouter.next_pitch_scale, is
	# deleted with this change.)
	pl.pitch_scale = 1.0
	pl.stream = stream
	pl.play()
