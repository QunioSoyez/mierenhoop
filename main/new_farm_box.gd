class_name NewFarmBox
extends Window
## "Start a new farm?" (design §6: New farm asks first). A small on-top window
## over the farm, made like Duizendpoot's rename box. Cancel is chosen at first,
## so Enter and Esc both keep the colony.

signal confirmed

var cancel_button: Button
var new_button: Button
var _panel: PanelContainer


func _init() -> void:
	title = "New farm"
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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)
	var l := Label.new()
	l.text = "Start a new farm?\nThe current colony will be gone."
	box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	new_button = _button(row, "New farm", func() -> void:
		hide()
		confirmed.emit())
	cancel_button = _button(row, "Cancel", hide)
	close_requested.connect(hide)
	window_input.connect(_on_window_input)


## Opens over the middle of `farm_rect` (screen pixels), fully on its screen.
func open(farm_rect: Rect2i) -> void:
	size = Vector2i(_panel.get_combined_minimum_size().ceil())
	var at := farm_rect.position + (farm_rect.size - size) / 2
	var area := DisplayServer.screen_get_usable_rect(
			DisplayServer.get_screen_from_rect(Rect2(farm_rect)))
	if area.has_area():
		at = at.clamp(area.position, (area.end - size).max(area.position))
	position = at
	show()
	grab_focus()
	cancel_button.grab_focus()


func _button(row: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(90, 0)
	b.pressed.connect(on_press)
	row.add_child(b)
	return b


func _on_window_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide()
