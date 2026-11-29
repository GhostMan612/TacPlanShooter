# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name AdaptiveBgm
extends Node


signal track_changed(name: StringName)
signal cue_changed(cue_state: int, track_name: StringName)


enum CueState {
	PLANNING = 0,
	STEALTH_INGRESS = 1,
	CONTACT_ACTION = 2,
	MISSION_PERFECT = 3,
	MISSION_FAIL = 4,
}

const TRACKS: Array[StringName] = [
	&"bgm_stealth_pad",
	&"bgm_caution_pulse",
	&"bgm_combat_alert",
	&"bgm_mission_perfect",
	&"bgm_mission_fail",
]

const SILENT_DB: float = -80.0
const FADE_DURATION_SEC: float = 0.8

var track: int = 0
var cue: int = int(CueState.PLANNING)
var _players: Array[AudioStreamPlayer] = []
var _weights: PackedFloat32Array = PackedFloat32Array()
var _bus := "BGM"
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
			p.stream = ResourceLoader.load(path, "AudioStream") as AudioStream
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
			_players[i].play()
	track_changed.emit(TRACKS[track])
	cue_changed.emit(cue, TRACKS[track])


func set_cue(cue_state: int, instant: bool = false) -> void:
	_play(cue_state, instant)


func current_weight(cue_state: int) -> float:
	_ensure_players()
	if cue_state < 0 or cue_state >= _weights.size():
		return 0.0
	return _weights[cue_state]


func set_state(state: int) -> void:
	set_cue(state, true)


func on_alert() -> void:
	set_cue(int(CueState.CONTACT_ACTION), true)


func on_caution() -> void:
	set_cue(int(CueState.STEALTH_INGRESS), true)


func on_stealth() -> void:
	set_cue(int(CueState.PLANNING), true)


func _on_plan_committed() -> void:
	set_cue(int(CueState.STEALTH_INGRESS), false)


func _on_breach_detonated(_world_pos: Vector2) -> void:
	set_cue(int(CueState.CONTACT_ACTION), false)


func _on_mission_completed(grade: StringName) -> void:
	if grade == &"S" or grade == &"A":
		set_cue(int(CueState.MISSION_PERFECT), false)
	elif grade == &"F":
		set_cue(int(CueState.MISSION_FAIL), false)
	else:
		set_cue(int(CueState.PLANNING), false)
