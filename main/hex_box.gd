class_name HexBox
extends SmallBox
## Asks for a frame color as a hex code (design §6). Enter = OK, Esc = Cancel.
## A code that isn't one changes nothing: the box says so and stays open.

signal picked(color: StringName)  # &"#rrggbb"

var field: LineEdit
var problem: Label
var ok_button: Button
var cancel_button: Button


func _ready() -> void:
	super()
	title = "Custom hex"
	text_label.text = "Frame color code:"
	field = LineEdit.new()
	field.custom_minimum_size.x = 250  # wide enough for the message below it
	field.keep_editing_on_text_submit = true  # to fix a bad code
	field.text_submitted.connect(func(_text: String) -> void: _try())
	add_above_buttons(field)
	problem = Label.new()
	problem.add_theme_color_override("font_color", Color("#ff8a7a"))
	add_above_buttons(problem)
	ok_button = _button("OK", _try)
	cancel_button = _button("Cancel", hide)
	_first = field


## Opens with the code of `color`, a preset or a custom one, ready to type over.
func ask(color: StringName, farm_rect: Rect2i) -> void:
	field.text = "#" + Shades.ramp(&"frame", color)[2].to_html(false)
	problem.text = ""
	open(farm_rect)
	field.edit()
	field.select_all()


func _try() -> void:
	var color := FarmActions.hex_color(field.text)
	if color == &"":
		problem.text = "Use 6 digits, like #2f9a4e"
		field.edit()
		return
	hide()
	picked.emit(color)
