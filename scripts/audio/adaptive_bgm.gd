# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AdaptiveBgm
extends Node


enum CueState {
	PLANNING = 0,
	STEALTH_INGRESS = 1,
	CONTACT_ACTION = 2,
	# PR-J (m44): MISSION_PERFECT / MISSION_FAIL removed with their tracks
	# (bgm_mission_perfect / bgm_mission_fail do not exist). Mission end
	# returns to PLANNING; real victory/defeat stingers need real audio (PR-K).
}

const TRACKS: Array[StringName] = [
	&"bgm_stealth_pad",
	&"bgm_caution_pulse",
	&"bgm_combat_alert",
]

const SILENT_DB: float = -80.0
const FADE_DURATION_SEC: float = 0.8

var track: int = 0
var cue: int = int(CueState.PLANNING)
var _players: Array[AudioStreamPlayer] = []
var _weights: PackedFloat32Array = PackedFloat32Array()
# PR-K (m1): BGM players route to the named Music bus (BusGraph/layout).
# The old runtime-only "BGM" bus is gone; the "bgm" settings slider now
# drives Music (BusGraph.apply_volumes).
var _bus := "Music"
var _built := false


func _ready() -> void:
	_ensure_players()
	_bind_event_bus()
	set_cue(int(CueState.PLANNING), true)


func _ensure_players() -> void:
	if _built:
		return
	_built = true
	_weights.resize(TRACKS.size())
	for i in range(TRACKS.size()):
		var n: StringName = TRACKS[i]
		var p := AudioStreamPlayer.new()
		p.name = String(n)
		p.bus = _bus
		var path := "res://assets/audio/" + String(n) + ".wav"
		if ResourceLoader.exists(path):
			# The shipped WAVs have no loop markers. Keep cue-specific changes
			# local to this player, including when the same sample is cached.
			var music := ResourceLoader.load(path, "AudioStreamWAV", ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
			if music != null and music.loop_mode == AudioStreamWAV.LOOP_DISABLED:
				music.loop_begin = 0
				music.loop_end = roundi(music.get_length() * music.mix_rate)
				music.loop_mode = AudioStreamWAV.LOOP_FORWARD
			p.stream = music
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
		_weights[i] = 0.0


func _bind_event_bus() -> void:
	var bus := get_node_or_null("/root/EventBus")
	if bus == null:
		return
	if bus.has_signal("plan_committed") and not bus.is_connected("plan_committed", _on_plan_committed):
		bus.connect("plan_committed", _on_plan_committed)
	if bus.has_signal("breach_detonated") and not bus.is_connected("breach_detonated", _on_breach_detonated):
		bus.connect("breach_detonated", _on_breach_detonated)
	if bus.has_signal("mission_completed") and not bus.is_connected("mission_completed", _on_mission_completed):
		bus.connect("mission_completed", _on_mission_completed)
	if bus.has_signal("phase_changed") and not bus.is_connected("phase_changed", _on_phase_changed):
		bus.connect("phase_changed", _on_phase_changed)


func _on_phase_changed(phase: int) -> void:
	# Leaving execution (including replay and reset) always ends combat music.
	var clock := get_node_or_null("/root/SimClock")
	if clock != null and phase == clock.Phase.PLANNING:
		set_cue(int(CueState.PLANNING))


func _process(delta: float) -> void:
	if not _built or _players.is_empty():
		return
	var step: float = delta / maxf(FADE_DURATION_SEC, 0.01)
	for i in range(_players.size()):
		var target: float = 1.0 if i == track else 0.0
		var cur: float = _weights[i]
		if cur < target:
			cur = minf(target, cur + step)
		elif cur > target:
			cur = maxf(target, cur - step)
		_weights[i] = cur
		_players[i].volume_db = lerpf(SILENT_DB, 0.0, cur)
		if i != track and cur == 0.0 and _players[i].playing:
			_players[i].stop()


func _play(idx: int, instant: bool = false) -> void:
	_ensure_players()
	if _players.is_empty():
		return
	var clamped: int = clampi(idx, 0, _players.size() - 1)
	track = clamped
	cue = clamped
	for i in range(_players.size()):
		if instant or not is_inside_tree():
			_weights[i] = 1.0 if i == track else 0.0
			_players[i].volume_db = 0.0 if i == track else SILENT_DB
		if i == track and is_inside_tree() and _players[i].stream != null and not _players[i].playing:
			BusGraph.start_playback(_players[i])


func set_cue(cue_state: int, instant: bool = false) -> void:
	_play(cue_state, instant)


func current_weight(cue_state: int) -> float:
	_ensure_players()
	if cue_state < 0 or cue_state >= _weights.size():
		return 0.0
	return _weights[cue_state]


func _on_plan_committed() -> void:
	set_cue(int(CueState.STEALTH_INGRESS), false)


func _on_breach_detonated(_world_pos: Vector2) -> void:
	set_cue(int(CueState.CONTACT_ACTION), false)


func _on_mission_completed(_grade: StringName) -> void:
	# PR-J (M7/m44): no victory/defeat tracks exist, so every grade returns
	# to the planning loop. The grade stays on the signal for PR-K stingers.
	set_cue(int(CueState.PLANNING), false)
