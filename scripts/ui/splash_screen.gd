# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SplashScreen
extends Control


const SPLASH_SEC := 1.8


var _done := false
var _timer: Timer = null
var _fade_in: Tween = null


func _ready() -> void:
	var tm := ThemeManager.apply_saved()
	var settings := ThemeManager.load_settings()
	BusGraph.apply_volumes(settings)
	var pal := tm.palette()
	var col := UiKit.build_screen(self, pal)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(UiKit.spacer(520))
	col.add_child(UiKit.heading("TACPLAN", pal, 132))
	col.add_child(UiKit.heading("SHOOTER", pal, 72))
	col.add_child(UiKit.caption("C4I TACTICAL PLANNING TERMINAL", pal))
	col.add_child(UiKit.spacer(240))
	col.add_child(UiKit.caption("TAP TO SKIP", pal))
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SPLASH_SEC
	_timer.timeout.connect(_advance)
	add_child(_timer)
	_timer.start()
	print("[TacPlan] screen=splash theme=%d" % tm.current)
	# Fade in from the boot splash so the first scene never pops in from
	# black; the 1.8 s timer and tap-to-skip still bound the total time.
	modulate.a = 0.0
	_fade_in = create_tween()
	_fade_in.tween_property(self, "modulate:a", 1.0, 0.25)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_advance()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_advance()
	elif event is InputEventKey and (event as InputEventKey).pressed:
		_advance()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()


func _advance() -> void:
	if _done:
		return
	_done = true
	if _timer != null:
		_timer.stop()
	if _fade_in != null:
		_fade_in.kill()
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--autostart-op="):
			ScreenRouter.set_param("autostart_quick", true)
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.14)
	tw.tween_callback(Callable(ScreenRouter, "goto_stage").bind(ScreenRouter.Stage.TITLE))
