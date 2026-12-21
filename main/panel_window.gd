class_name PanelWindow
extends Window
## The control panel's window (design §6.1), tied to the farm window: it slides
## out beside the farm and stays flush with it. main.gd opens and closes it
## (FarmActions.panel_open), calls update() every frame, and says when the farm
## hides, shows, changes size or has been dropped after a drag.
## The window doesn't change size while sliding; the picture slides inside it.

## Shown again: Godot made a new window, on top.
signal put_up
## Pressed on anything but a button; the farm window does the dragging.
signal drag_started
signal menu_asked

const SLIDE := 0.2  # seconds
const TOP := 11  # the farm's art row beside the panel's top

var view := PanelView.new()
var buttons := PanelButtons.new()
## (farm: Rect2i) -> Rect2i, the usable part of the screen it's on.
var screen_under: Callable = WindowPlace.screen_under
var _farm: Window
var _actions: FarmActions
var _side := 1  # 1 = right of the farm, -1 = left
var _out := 0.0  # 0 = tucked in, 1 = all the way out


func _init(farm: Window, actions: FarmActions) -> void:
	_farm = farm
	_actions = actions
	title = "Mierenhoop panel"
	visible = false
	borderless = true
	transparent = true
	transparent_bg = true
	unresizable = true
	transient = true  # tied to the farm; Godot refuses always_on_top with it
	initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	view.actions = actions
	view.buttons = buttons
	add_child(view)
	window_input.connect(_on_input)
	close_requested.connect(actions.set_panel_open.bind(false))
	_resize()


## Slides out or back in, as FarmActions.panel_open says.
func open_or_close() -> void:
	if _actions.panel_open and not visible and _farm.visible:
		_settle()
		_put_up()


## Every frame: slides and keeps up with the farm.
func update(delta: float) -> void:
	if not visible:
		return
	_out = move_toward(_out, 1.0 if _actions.panel_open else 0.0, delta / SLIDE)
	if _out == 0.0 and not _actions.panel_open:
		_put_away()
		return
	buttons.cancel_if_let_go(self)
	if size != PanelView.SIZE * _actions.px:
		_resize()  # Windows may resize it on a monitor with another scale
	_follow()


## The farm just changed size (and place).
func change_size() -> void:
	_resize()
	if visible:
		_settle()


## Picks the side again, after a drag. The farm stays where it was dropped.
func pick_side() -> void:
	_side = WindowPlace.beside(_farm_rect(), size.x, screen_under.call(_farm_rect()))
	view.set_left(_side == -1)
	_follow()


## Before the farm hides: Windows takes a tied window along when its owner goes.
func farm_hiding() -> void:
	_put_away()


## After the farm is shown again.
func farm_shown() -> void:
	if _actions.panel_open:
		_out = 1.0
		_settle()
		_put_up()


func _farm_rect() -> Rect2i:
	return Rect2i(_farm.position, _farm.size)


func _resize() -> void:
	size = PanelView.SIZE * _actions.px
	view.scale = Vector2(_actions.px, _actions.px)


## Moves the farm over if neither side has room, then sits down beside it.
func _settle() -> void:
	var at := WindowPlace.make_room(_farm_rect(), size.x, screen_under.call(_farm_rect()))
	if _farm.position != at:
		_farm.position = at
	pick_side()


func _follow() -> void:
	view.position.x = roundf(-_side * (1.0 - _out) * size.x)
	if _farm.mode != Window.MODE_WINDOWED:
		return
	var at := _farm.position + Vector2i(_farm.size.x if _side == 1 else -size.x, TOP * _actions.px)
	if position != at:
		position = at


## Godot only makes the farm this window's owner in Windows' eyes (no taskbar
## button, always in front of the farm, minimizes with it) for an "exclusive"
## window, and that also blocks clicks on the farm. So: exclusive while the
## window is made, then off for Godot but still owned for Windows. Needed every
## time (window test, Dec 20, 2026).
func _put_up() -> void:
	exclusive = true
	show()
	exclusive = false
	DisplayServer.window_set_exclusive(get_window_id(), true)
	put_up.emit()


func _put_away() -> void:
	buttons.cancel()
	_out = 0.0
	hide()


func _on_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	var at := mb.position - view.position  # it may still be sliding
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if not mb.pressed:
			_clicked(buttons.release(at, _actions.px))
		elif not buttons.press(at, _actions.px):
			drag_started.emit()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		menu_asked.emit()


func _clicked(name: StringName) -> void:
	match name:
		&"":
			pass
		&"auto_care":
			_actions.set_auto_care(not _actions.auto_care)
		&"feed", &"clean":
			_actions.ask(name)
		_:
			_actions.set_speed(PanelButtons.SPEED[name])
