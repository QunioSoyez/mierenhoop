extends "res://main/main.gd"
## The real main.gd for tests: without its Windows helpers, with its own
## settings file (never the real one) and with made-up screens, because Godot
## has none without a window. Not a test file itself. Call clear() before each
## test and when done.

const PATH := "user://test_main_settings.cfg"

var screens: Array[Rect2i] = [Rect2i(0, 0, 1920, 1020), Rect2i(-2400, 0, 2400, 1290)]


static func clear() -> void:
	for end: String in ["", ".tmp", ".bad"]:
		if FileAccess.file_exists(PATH + end):
			DirAccess.remove_absolute(PATH + end)


func _settings_path() -> String:
	return PATH


func _screens() -> Array[Rect2i]:
	return screens


func _screen_under(window: Rect2i) -> Rect2i:
	for s in screens:
		if s.has_point(window.get_center()):
			return s
	return screens[0]


func _primary() -> Rect2i:
	return screens[0]


func _tuck_root_window() -> void:
	pass


func _run_ps1(_script: String, _args: Array[String]) -> Dictionary:
	return {}
