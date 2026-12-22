extends "res://main/main.gd"
## The real main.gd for tests: with a pretend Windows extension, its own
## settings and save files (never the real ones) and with made-up screens, because Godot
## has none without a window. Not a test file itself. Call clear() before each
## test and when done.

const PATH := "user://test_main_settings.cfg"
const SAVE := "user://test_main_save.json"
const PREVIOUS := "user://test_main_previous-farm.json"

const PretendWindows := preload("res://test/pretend_windows.gd")

var pretend: RefCounted = PretendWindows.new()  # null = no extension
var release := false
var ended := false
var screens: Array[Rect2i] = [Rect2i(0, 0, 1920, 1020), Rect2i(-2400, 0, 2400, 1290)]


static func clear() -> void:
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("test_main_"):
			DirAccess.remove_absolute("user://" + f)


func _settings_path() -> String:
	return PATH


func _save_path() -> String:
	return SAVE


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


## Never the real one: on Windows it would reach the registry and a running farm.
func _make_windows_help() -> RefCounted:
	return pretend


func _is_release() -> bool:
	return release


func _end() -> void:
	ended = true
