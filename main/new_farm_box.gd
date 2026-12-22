class_name NewFarmBox
extends SmallBox
## "Start a new farm?" (design §6: New farm asks first). Cancel is chosen at
## first, so Enter and Esc both keep the colony.

signal confirmed

var cancel_button: Button
var new_button: Button


func _ready() -> void:
	super()
	title = "New farm"
	text_label.text = "Start a new farm?\nThe current colony will be replaced."
	new_button = _button("New farm", func() -> void:
		hide()
		confirmed.emit())
	cancel_button = _button("Cancel", hide)
	_first = cancel_button
