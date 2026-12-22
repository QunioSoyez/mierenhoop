class_name FullScreenWatch
extends RefCounted
## Decides when the farm, while it's always on top, belongs behind another app
## that is full-screen on its monitor (design §7). It only looks and decides:
## main.gd has OnTopSwitch move the window. The farm comes back when the app
## ends, is minimized or leaves full-screen, and when a normal window or the farm
## itself is used on that monitor. Using another monitor changes nothing.

const EVERY := 1.0  # seconds between looks

## The full-screen window the farm belongs behind, or 0.
var app := 0
var _windows: RefCounted  # MierWin
var _wait := 0.0


func _init(windows: RefCounted) -> void:
	_windows = windows


## Every frame while the farm is shown and always on top.
func update(delta: float, hwnd: int) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	var front: Dictionary = _windows.front_window(hwnd)
	if front.full_screen:
		app = front.id
	elif app != 0 and (front.same_monitor or not _windows.is_full_screen(app, hwnd)):
		app = 0


## The farm was called up, hidden or minimized, or isn't on top any more. Waits
## before the next look, so the farm has time to become the window in use.
func stop() -> void:
	app = 0
	_wait = EVERY
