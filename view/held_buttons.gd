class_name HeldButtons
extends RefCounted
## Buttons drawn in a window (BaseButtons on the farm, PanelButtons on the
## control panel). A click is a press and a release on the same button.
## Buttons are rects in art pixels; positions come in window pixels at `px`
## per art pixel.

## The button held down right now (&"" for none), drawn pressed.
var pressed: StringName = &""
var _rects: Dictionary  # name -> Rect2i


func _init(rects: Dictionary) -> void:
	_rects = rects


## Which button in `rects` is under `pos`, or &"".
static func find(rects: Dictionary, pos: Vector2, px: int) -> StringName:
	for name: StringName in rects:
		if Rect2(rects[name]).has_point(pos / float(px)):
			return name
	return &""


## Left button down at `pos`. True if it's on a button (so the window doesn't
## start a drag).
func press(pos: Vector2, px: int) -> bool:
	pressed = find(_rects, pos, px)
	return pressed != &""


## Left button up at `pos`: the button clicked, or &"" if it was let go
## somewhere else (or nothing was pressed).
func release(pos: Vector2, px: int) -> StringName:
	var was := pressed
	pressed = &""
	if was != &"" and find(_rects, pos, px) == was:
		return was
	return &""


## Lets go without a click (the button came up outside the window).
func cancel() -> void:
	pressed = &""


## Every frame: cancels if the button came up outside `w`, where its release
## doesn't arrive as an input event.
func cancel_if_let_go(w: Window) -> void:
	if pressed == &"" or DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT:
		return
	if not Rect2i(w.position, w.size).has_point(DisplayServer.mouse_get_position()):
		cancel()
