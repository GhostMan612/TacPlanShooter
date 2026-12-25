# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree

var _initialized := false
var _ok := true


func _init() -> void:
	call_deferred("_ensure_initialized")


func _ensure_initialized() -> void:
	if not _initialized:
		_run_checks()


# Records a named check: a failure flips the harness result and prints
# the failing label, so a red run names the check instead of just FAIL.
func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		print("[HARNESS] ui_audio_smoke FAIL check: " + label)


# NOTE: intentionally NOT named _initialize -- that overrides
# MainLoop._initialize(), which the engine calls during startup init,
# before the tree is live; `root.add_child(ta)` then leaves ta outside
# the tree and _play_path no-ops (CI 47480761746: inside_tree=false).
# The deferred call above runs during iteration, when the tree is live.
func _run_checks() -> void:
	if _initialized:
		return
	_initialized = true
	_ok = true
	BusGraph.ensure_buses()
	# PR-K (m1): the committed layout (project.godot [audio]) names the
	# canonical SFX / Music / UI buses, with RadioComms / StressHeartbeat
	# as SFX sub-buses and Ambient as the BP-08 duck/filter bus. The old
	# runtime-only "BGM" / "TacticalSFX" names must not come back.
	_check(String(ProjectSettings.get_setting("audio/buses/default_bus_layout")) == "res://default_bus_layout.tres", "default bus layout is res://default_bus_layout.tres")
	_check(AudioServer.get_bus_index(&"Music") >= 0, "Music bus exists")
	_check(AudioServer.get_bus_index(&"SFX") >= 0, "SFX bus exists")
	_check(AudioServer.get_bus_index(&"UI") >= 0, "UI bus exists")
	_check(AudioServer.get_bus_index(&"BGM") < 0, "old BGM bus gone")
	_check(AudioServer.get_bus_index(&"TacticalSFX") < 0, "old TacticalSFX bus gone")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"Music")) == &"Master", "Music sends to Master")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"SFX")) == &"Master", "SFX sends to Master")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"UI")) == &"Master", "UI sends to Master")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"RadioComms")) == &"SFX", "RadioComms sends to SFX")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"StressHeartbeat")) == &"SFX", "StressHeartbeat sends to SFX")
	var tm := ThemeManager.new()
	tm.set_theme(ThemeManager.Style.NIGHT_OPS)
	_check(tm.current == ThemeManager.Style.NIGHT_OPS, "theme NIGHT_OPS")
	_check(int(IconRegistry.count()) > 0, "icons resolve")
	var ar := AiArchetypes.by_name(&"heavy_gunner")
	_check(int(ar["reaction_ticks"]) == 22, "heavy_gunner reaction 22")
	var sr := ScreenRouter.new()
	_check(sr.stage == ScreenRouter.Stage.SPLASH, "router starts SPLASH")
	var ta_script := load("res://scripts/audio/tactical_audio.gd") as GDScript
	_check(ta_script != null, "tactical_audio loads")
	if ta_script != null:
		var ta: Node = ta_script.new()
		ta._setup_buses()
		var amb := AudioServer.get_bus_index(&"Ambient")
		_check(amb >= 0 and AudioServer.get_bus_effect_count(amb) >= 1, "Ambient bus has lowpass")
		BusGraph.set_linear(&"Ambient", 0.25)
		ta._duck_ambient(0.45)
		_check(is_equal_approx(ta._duck_factor, 0.45), "duck factor 0.45")
		var duck := _ambient_gain(amb)
		_check(is_equal_approx(duck, 0.25 * 0.45), "ducking scales the user's Ambient level")
		ta._duck_ambient(0.45)
		_check(is_equal_approx(_ambient_gain(amb), duck), "a second breach extends ducking without stacking")
		BusGraph.set_linear(&"Ambient", 0.5)
		ta._on_operative_damaged(0, 40)
		_check(ta._heartbeat_time_left > 0.0, "heartbeat starts")
		ta._unduck()
		_check(is_equal_approx(ta._duck_factor, 1.0), "unduck restores 1.0")
		_check(is_equal_approx(_ambient_gain(amb), 0.5), "unduck respects the latest volume selection")
		# PR-K (m1): one-shot samples play through an AudioStreamRandomizer
		# with the handbook random_pitch = 1.12, one stream per Randomizer.
		var rz: AudioStream = ta._randomized_stream("res://assets/audio/sfx_gun_loud.wav")
		_check(rz is AudioStreamRandomizer, "gun plays through Randomizer")
		if rz is AudioStreamRandomizer:
			_check(is_equal_approx(rz.random_pitch, 1.12), "random_pitch 1.12")
			_check(rz.streams_count == 1, "randomizer has 1 stream")
			_check(rz.get_stream(0) != null, "randomizer stream loads")
		# PR-K (m1): UI clicks route to the UI bus, gunshots to SFX, and
		# both play through a Randomizer. Needs the tree: _play_path is a
		# no-op until the node is inside it (see _run_checks note above).
		root.add_child(ta)
		await process_frame
		var bgm := ta.bgm as AdaptiveBgm
		_check(bgm != null and bgm._players.size() == AdaptiveBgm.TRACKS.size(), "all music cues have players")
		for player in bgm._players:
			_check(player.stream is AudioStreamWAV and player.bus == &"Music", "loaded music cue on Music bus")
			var music := player.stream as AudioStreamWAV
			_check(music != null and music.loop_mode == AudioStreamWAV.LOOP_FORWARD and music.loop_end > music.loop_begin, "music loops until the next cue")
			if DisplayServer.get_name() == "headless":
				_check(not player.playing, "headless music never starts a voice")
		ta.play_blip()
		ta.play_gun(true)
		if not (ta._sfx_pool.has(&"UI") and ta._sfx_pool.has(&"SFX")):
			print("[HARNESS] ui_audio_smoke debug inside_tree=%s blip_exists=%s gun_exists=%s pools=%s" % [ta.is_inside_tree(), ResourceLoader.exists("res://assets/audio/sfx_ui_blip_01.wav"), ResourceLoader.exists("res://assets/audio/sfx_gun_loud.wav"), ta._sfx_pool.keys()])
		_check(ta._sfx_pool.has(&"UI") and ta._sfx_pool.has(&"SFX"), "UI and SFX pools created")
		if ta._sfx_pool.has(&"UI"):
			var ui_pool: Array = ta._sfx_pool[&"UI"]
			var ui_ok := false
			for p in ui_pool:
				if p.bus == "UI" and p.stream is AudioStreamRandomizer:
					ui_ok = true
			_check(ui_pool.size() == 3 and ui_ok, "blip on UI bus via Randomizer")
		if ta._sfx_pool.has(&"SFX"):
			var sfx_pool: Array = ta._sfx_pool[&"SFX"]
			var sfx_ok := false
			for p in sfx_pool:
				if p.bus == "SFX" and p.stream is AudioStreamRandomizer:
					sfx_ok = true
					_check(p.playing == (DisplayServer.get_name() != "headless"), "SFX playback follows display mode")
			_check(sfx_pool.size() == 3 and sfx_ok, "gun on SFX bus via Randomizer")
		ta.queue_free()
		await process_frame
	var ok := _ok
	print("[HARNESS] ui_audio_smoke %s" % ("PASS" if ok else "FAIL"))
	# m34: exit non-zero on failure, like every other harness. Bare quit()
	# used to exit 0 even on FAIL, leaving ci_gate.sh's grep as the only
	# guard. The RESULT line is what the hardened ci_gate.sh requires for
	# bare-"PASS" gates (M23): without it a harness killed mid-run passes.
	print("[HARNESS] RESULT %s failures=%d" % ["PASS" if ok else "FAIL", 0 if ok else 1])
	quit(1 if not ok else 0)


func _ambient_gain(index: int) -> float:
	var gain_db := AudioServer.get_bus_volume_db(index)
	for i in range(AudioServer.get_bus_effect_count(index)):
		var amp := AudioServer.get_bus_effect(index, i) as AudioEffectAmplify
		if amp != null:
			gain_db += amp.volume_db
	return db_to_linear(gain_db)
