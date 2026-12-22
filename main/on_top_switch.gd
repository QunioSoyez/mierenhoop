class_name OnTopSwitch
extends RefCounted
## Keeps the farm window where it belongs among other windows (design §7): on
## top, a regular window, or right behind a full-screen app. Godot's own switch
## freezes the window, so Godot's setting stays on and the Windows extension
## makes the change. The control panel goes along with the farm. Whenever Godot
## makes the window again (Show) or restores it, it's back on top, so the choice
## is put back.

enum { REGULAR = 0, ON_TOP = -1 }  # any other number is the window it's behind

var _windows: RefCounted  # MierWin
var _now: int = ON_TOP  # Godot opens it on top


func _init(windows: RefCounted) -> void:
	_windows = windows


## Call every frame while the farm is shown. `app`: the full-screen window to be
## behind, or 0; only used while `on_top`.
func update(hwnd: int, on_top: bool, app := 0) -> void:
	var want: int = REGULAR
	if on_top:
		want = app if app != 0 else ON_TOP
	if want == _now:
		return
	_now = want
	if want == ON_TOP or want == REGULAR:
		_windows.set_on_top(hwnd, on_top)
	else:
		_windows.put_behind(hwnd, app)


func godot_put_it_on_top() -> void:
	_now = ON_TOP
