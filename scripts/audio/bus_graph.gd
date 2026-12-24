# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name BusGraph
extends RefCounted


# PR-K (m1): canonical named buses per the Godot 4 handbook (Pack 2 §2.6)
# and BP-08 (Master -> [Ambient, SFX, UI]). Music / SFX / UI are the
# routing targets; RadioComms / StressHeartbeat are sub-buses of SFX and
# Ambient is the BP-08 duck/filter bus (see TacticalAudio._setup_buses).
# The committed layout is res://default_bus_layout.tres, named by
# project.godot [audio] buses/default_bus_layout; ensure_buses() only
# rebuilds this graph at runtime when the layout did not load (e.g. a
# --script harness run) and always enforces the same send map. The old
# runtime-only "BGM" / "TacticalSFX" names are gone: BGM players route to
# Music, gunfire/breach route to SFX.
const BUSES: Array[StringName] = [&"Music", &"SFX", &"UI", &"RadioComms", &"StressHeartbeat", &"Ambient"]
const SENDS: Dictionary = {
	&"Music": &"Master",
	&"SFX": &"Master",
	&"UI": &"Master",
	&"RadioComms": &"SFX",
	&"StressHeartbeat": &"SFX",
	&"Ambient": &"Master",
}


static func start_playback(player: AudioStreamPlayer) -> void:
	# The headless dummy mixer can retain voices across immediate shutdown.
	# Still load the real streams and configure their buses for smoke tests.
	if DisplayServer.get_name() != "headless":
		player.play()


static func ensure_buses() -> void:
	for n in BUSES:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, String(n))
	for n in BUSES:
		var idx := AudioServer.get_bus_index(n)
		if idx >= 0:
			var send: StringName = SENDS[n]
			AudioServer.set_bus_send(idx, send)


static func set_linear(bus: StringName, value: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var v := clampf(value, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))


static func apply_volumes(settings: Dictionary) -> void:
	ensure_buses()
	set_linear(&"Master", float(settings.get("master", 0.8)))
	set_linear(&"Music", float(settings.get("bgm", 0.6)))
	set_linear(&"SFX", float(settings.get("sfx", 0.8)))
	set_linear(&"UI", float(settings.get("ui", settings.get("sfx", 0.8))))
	set_linear(&"Ambient", float(settings.get("sfx", 0.8)))
	set_linear(&"StressHeartbeat", float(settings.get("sfx", 0.8)))
	set_linear(&"RadioComms", float(settings.get("radio", 0.7)))
