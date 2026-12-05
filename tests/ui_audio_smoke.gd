# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree

var _initialized := false


func _init() -> void:
	call_deferred("_ensure_initialized")


func _ensure_initialized() -> void:
	if not _initialized:
		_initialize()


func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	BusGraph.ensure_buses()
	# PR-K (m1): the committed layout (project.godot [audio]) names the
	# canonical SFX / Music / UI buses, with RadioComms / StressHeartbeat
	# as SFX sub-buses and Ambient as the BP-08 duck/filter bus. The old
	# runtime-only "BGM" / "TacticalSFX" names must not come back.
	var ok: bool = String(ProjectSettings.get_setting("audio/buses/default_bus_layout")) == "res://default_bus_layout.tres"
	ok = ok and AudioServer.get_bus_index(&"Music") >= 0
	ok = ok and AudioServer.get_bus_index(&"SFX") >= 0
	ok = ok and AudioServer.get_bus_index(&"UI") >= 0
	ok = ok and AudioServer.get_bus_index(&"BGM") < 0
	ok = ok and AudioServer.get_bus_index(&"TacticalSFX") < 0
	ok = ok and AudioServer.get_bus_send(AudioServer.get_bus_index(&"Music")) == &"Master"
	ok = ok and AudioServer.get_bus_send(AudioServer.get_bus_index(&"SFX")) == &"Master"
	ok = ok and AudioServer.get_bus_send(AudioServer.get_bus_index(&"UI")) == &"Master"
	ok = ok and AudioServer.get_bus_send(AudioServer.get_bus_index(&"RadioComms")) == &"SFX"
	ok = ok and AudioServer.get_bus_send(AudioServer.get_bus_index(&"StressHeartbeat")) == &"SFX"
	var tm := ThemeManager.new()
	tm.set_theme(ThemeManager.Style.NIGHT_OPS)
	ok = ok and tm.current == ThemeManager.Style.NIGHT_OPS
	ok = ok and int(IconRegistry.count()) > 0
	var ar := AiArchetypes.by_name(&"heavy_gunner")
	ok = ok and int(ar["reaction_ticks"]) == 22
	var sr := ScreenRouter.new()
	ok = ok and sr.stage == ScreenRouter.Stage.SPLASH
	var ta_script := load("res://scripts/audio/tactical_audio.gd") as GDScript
	ok = ok and ta_script != null
	if ta_script != null:
		var ta: Node = ta_script.new()
		ta._setup_buses()
		var amb := AudioServer.get_bus_index(&"Ambient")
		ok = ok and amb >= 0 and AudioServer.get_bus_effect_count(amb) >= 1
		ta._duck_ambient(0.45)
		ok = ok and is_equal_approx(ta._duck_factor, 0.45)
		ta._on_operative_damaged(0, 40)
		ok = ok and ta._heartbeat_time_left > 0.0
		ta._unduck()
		ok = ok and is_equal_approx(ta._duck_factor, 1.0)
		# PR-K (m1): one-shot samples play through an AudioStreamRandomizer
		# with the handbook random_pitch = 1.12, one stream per Randomizer.
		var rz: AudioStream = ta._randomized_stream("res://assets/audio/sfx_gun_loud.wav")
		ok = ok and rz is AudioStreamRandomizer
		if rz is AudioStreamRandomizer:
			ok = ok and is_equal_approx(rz.random_pitch, 1.12)
			ok = ok and rz.streams_count == 1
			ok = ok and rz.get_stream(0) != null
		# PR-K (m1): UI clicks route to the UI bus, gunshots to SFX, and
		# both play through a Randomizer. Needs the tree: _play_path is a
		# no-op until the node is inside it.
		root.add_child(ta)
		ta.play_blip()
		ta.play_gun(true)
		ok = ok and ta._sfx_pool.has(&"UI") and ta._sfx_pool.has(&"SFX")
		if ta._sfx_pool.has(&"UI"):
			var ui_pool: Array = ta._sfx_pool[&"UI"]
			ok = ok and ui_pool.size() > 0 and ui_pool[0].bus == "UI" and ui_pool[0].stream is AudioStreamRandomizer
		if ta._sfx_pool.has(&"SFX"):
			var sfx_pool: Array = ta._sfx_pool[&"SFX"]
			ok = ok and sfx_pool.size() > 0 and sfx_pool[0].bus == "SFX" and sfx_pool[0].stream is AudioStreamRandomizer
		ta.free()
	print("[HARNESS] ui_audio_smoke %s" % ("PASS" if ok else "FAIL"))
	# m34: exit non-zero on failure, like every other harness. Bare quit()
	# used to exit 0 even on FAIL, leaving ci_gate.sh's grep as the only
	# guard. The RESULT line is what the hardened ci_gate.sh requires for
	# bare-"PASS" gates (M23): without it a harness killed mid-run passes.
	print("[HARNESS] RESULT %s failures=%d" % ["PASS" if ok else "FAIL", 0 if ok else 1])
	quit(1 if not ok else 0)
