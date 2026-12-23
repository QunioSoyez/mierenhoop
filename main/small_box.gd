class_name SmallBox
extends Window
## A small on-top message window over the farm, made like Duizendpoot's rename
## box: a line or more of text and a row of buttons. Esc closes it. Enter does too
## when the button that changes nothing is chosen at first; HexBox starts in its
## text field instead.

var text_label: Label
var _panel: PanelContainer
var _row: HBoxContainer
var _box: VBoxContainer
var _first: Control  # chosen when it opens


func _init() -> void:
	borderless = true
	transparent = true
	transparent_bg = true
	always_on_top = true  # set once at start; never flipped through Godot
	unresizable = true
	visible = false


func _ready() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#262626")
	sb.border_color = Color("#5a5a5a")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	_panel.add_child(_box)
	text_label = Label.new()
	_box.add_child(text_label)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_END
	_row.add_theme_constant_override("separation", 8)
	_box.add_child(_row)
	close_requested.connect(hide)
	window_input.connect(_on_window_input)


## Opens over the middle of `farm_rect` (screen pixels), fully on its screen.
func open(farm_rect: Rect2i) -> void:
	size = Vector2i(_panel.get_combined_minimum_size().ceil())
	position = WindowPlace.over(farm_rect, size, DisplayServer.screen_get_usable_rect(
			DisplayServer.get_screen_from_rect(Rect2(farm_rect))))
	show()
	grab_focus()
	_first.grab_focus()


func add_above_buttons(c: Control) -> void:
	_box.add_child(c)
	_box.move_child(_row, -1)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(90, 0)
	b.pressed.connect(on_press)
	_row.add_child(b)
	return b


func _on_window_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide()
