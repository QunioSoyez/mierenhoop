class_name OnTopSwitch
extends RefCounted
## Keeps Windows' "always on top" for the farm window in step with the user's
## choice (design §7). Godot's own switch freezes the window, so Godot's setting
## stays on and a direct Windows call makes the change. Whenever Godot makes the
## window again (Show) or restores it, it's back on top, so the choice is put
## back. One call at a time: two at once could finish in the wrong order.

var _start: Callable  # (hwnd: int, on: bool), starts the Windows call
var _busy: Callable  # () -> bool, true while it's still running
var _now := true  # what the window was last set to; Godot opens it on top


func _init(start: Callable, busy: Callable) -> void:
	_start = start
	_busy = busy


## Call every frame while the farm is shown.
func update(hwnd: int, want: bool) -> void:
	if want == _now or _busy.call():
		return
	_now = want
	_start.call(hwnd, want)


func godot_put_it_on_top() -> void:
	_now = true
