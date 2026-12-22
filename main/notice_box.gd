class_name NoticeBox
extends SmallBox
## Tells the user something, with an OK button (design §7). The farm runs on
## behind it.

const FOLDER := "%APPDATA%\\Mierenhoop"

var ok_button: Button


func _ready() -> void:
	super()
	title = "Mierenhoop"
	ok_button = _button("OK", hide)
	_first = ok_button


func say(text: String, farm_rect: Rect2i) -> void:
	text_label.text = text
	open(farm_rect)


## What to say after `save` was read, or "" when there's nothing to tell.
## `loaded` = it gave a farm.
static func about_save(save: SaveFile, loaded: bool) -> String:
	var text := ""
	if not loaded:
		match save.problem:
			&"":
				return ""
			&"size":
				text = "Your saved farm has a different soil size,\nso it can't be used.\n"
			&"newer":
				text = "Your saved farm was made by a newer version of Mierenhoop.\n"
			_:
				text = "Your farm couldn't be loaded.\n"
		text += "A new one has been started.\n"
		if save.can_save:
			return text + "%s kept in:\n%s" % [
					"The damaged files were" if save.problem == &"damaged" else "The old save was", FOLDER]
	elif save.can_save:
		return ""
	else:
		text = "The last save was damaged, so your farm was\nloaded from the backup.\n"
	return text + "The old file couldn't be moved aside, so this farm\nwon't be saved until you start Mierenhoop again.\nThe file is in:\n" + FOLDER
