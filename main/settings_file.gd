class_name SettingsFile
extends RefCounted
## Remembers the user's choices and the farm's place in settings.cfg (design §7).
## Only reads and writes: main.gd says what changed and calls update() every
## frame. Holds only what was in the file or has changed since, so a choice
## nobody made (like the size) keeps coming from its default.

const SECTION := "window"
const WAIT := 0.5  # seconds without another change before writing
## FarmActions choice -> its name in the file. &"shown" isn't saved: the farm
## always starts visible.
const KEYS := {
	&"px": "size", &"speed": "speed", &"frame_color": "frame_color",
	&"ant_color": "ant_color", &"on_top": "on_top", &"auto_care": "auto_care",
	&"panel_open": "panel_open"}

## The farm window's top-left corner in screen pixels, if has_position.
var position := Vector2i.ZERO
var has_position := false
var _path: String
var _values := {}  # name in the file -> value
var _changed := false
var _wait := 0.0
var _warned := false


func _init(path: String) -> void:
	_path = path


## Sets every good value in `actions` and leaves the others as they are.
func load_into(actions: FarmActions) -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := ConfigFile.new()
	var err := file.load(_path)
	# Godot reads plain garbage as a file without sections.
	if err == ERR_PARSE_ERROR or (err == OK and not file.has_section(SECTION) and _has_text()):
		_set_aside()
		return
	for what: StringName in KEYS:
		var value: Variant = file.get_value(SECTION, KEYS[what], "")  # never a good value
		if _is_good(what, value):
			_values[KEYS[what]] = value
			actions.call("set_" + what, value)
	var at: Variant = file.get_value(SECTION, "position", "")
	if at is Vector2i:
		position = at
		has_position = true


## A choice changed. A debug speed over 10x isn't kept: the last normal one is.
func note(what: StringName, value: Variant) -> void:
	if value is StringName:
		value = String(value)
	if not _is_good(what, value) or _values.get(KEYS[what]) == value:
		return
	_values[KEYS[what]] = value
	_mark()


func note_position(at: Vector2i) -> void:
	if has_position and at == position:
		return
	position = at
	has_position = true
	_mark()


## Every frame: writes once things have been quiet for WAIT seconds.
func update(delta: float) -> void:
	if not _changed:
		return
	_wait -= delta
	if _wait <= 0.0:
		save_now()


## Writes what's waiting, if anything. First to a .tmp, so a shutdown halfway
## can't damage the real file.
func save_now() -> void:
	if not _changed:
		return
	_changed = false
	var file := ConfigFile.new()
	for key: String in _values:
		file.set_value(SECTION, key, _values[key])
	if has_position:
		file.set_value(SECTION, "position", position)
	var err := file.save(_path + ".tmp")
	if err == OK:
		err = DirAccess.rename_absolute(_path + ".tmp", _path)
	if err != OK and not _warned:
		_warned = true
		push_warning("Couldn't save %s: %s." % [_path, error_string(err)])


func _mark() -> void:
	_changed = true
	_wait = WAIT


static func _is_good(what: StringName, value: Variant) -> bool:
	match what:
		&"px":
			return value is int and value in FarmActions.SIZES
		&"speed":
			return value is int and value in FarmActions.SPEEDS
		&"frame_color":
			return value is String and StringName(value) in FarmActions.FRAME_COLORS
		&"ant_color":
			return value is String and StringName(value) in FarmActions.ANT_COLORS
		&"on_top", &"auto_care", &"panel_open":
			return value is bool
	return false


func _has_text() -> bool:
	return not FileAccess.get_file_as_bytes(_path).is_empty()


func _set_aside() -> void:
	print("%s can't be read; kept as %s.bad, starting with the defaults." % [_path, _path.get_file()])
	DirAccess.rename_absolute(_path, _path + ".bad")
